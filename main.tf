terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
}

# Identificadores fijos de esta suscripcion.
provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
  subscription_id = "e7a676bf-c1e1-4161-97d8-31f773f22160"
  client_id       = "42e77791-a493-4d13-b84e-f7054a8ab5d0"
  client_secret   = "<PEGAR_CLIENT_SECRET_AQUI>"
  tenant_id       = "cc28633f-12b8-46cb-bc15-951dae239b4d"
}

variable "sql_admin_password" {
  type      = string
  sensitive = true
  default   = "TuPasswordSeguro123!"
}

locals {
  # Incrementar para volver a ejecutar los scripts SQL (son idempotentes).
  dw_seed_version = "1"
  region          = "mexicocentral"

  # Busca los CSV directamente en la raiz del proyecto
  raw_files = fileset(path.module, "*.csv")

  dw_sql_scripts = [
    "capa_bronze.sql",
    "capa_silver.sql",
    "capa_gold_parte1.sql",
    "capa_gold_parte2.sql",
  ]
}

# 1. Grupo de recursos y almacenamiento (region definida en local.region).
resource "azurerm_resource_group" "rg" {
  name     = "gr-ucb-f1"
  location = local.region
}

resource "azurerm_storage_account" "storage" {
  name                            = "saucbf113996297"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  is_hns_enabled                  = true
  allow_nested_items_to_be_public = true
  min_tls_version                 = "TLS1_2"
}

# Lectura anonima de blobs individuales, segun el escenario documentado.
resource "azurerm_storage_container" "raw" {
  name                  = "raw"
  storage_account_name  = azurerm_storage_account.storage.name
  container_access_type = "blob"
}

# Sube los archivos CSV y detecta cambios de contenido.
resource "azurerm_storage_blob" "raw_files" {
  for_each = local.raw_files

  name                   = each.value
  storage_account_name   = azurerm_storage_account.storage.name
  storage_container_name = azurerm_storage_container.raw.name
  type                   = "Block"
  source                 = "${path.module}/${each.value}"
  content_md5            = filemd5("${path.module}/${each.value}")
  content_type           = length(regexall("\\.csv$", lower(each.value))) > 0 ? "text/csv" : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
}

# 2. Servidor y bases Azure SQL (region definida en local.region).
resource "azurerm_mssql_server" "sql_server" {
  name                         = "sql-ucb-server-f1-13996297"
  resource_group_name          = azurerm_resource_group.rg.name
  location                     = azurerm_resource_group.rg.location
  version                      = "12.0"
  administrator_login          = "Luisin"
  administrator_login_password = var.sql_admin_password
  minimum_tls_version          = "1.2"
}

# Acceso desde cualquier IPv4, como en la configuracion original, para sqlcmd local.
resource "azurerm_mssql_firewall_rule" "allow_azure_services" {
  name             = "AllowAllWindowsAzureIps"
  server_id        = azurerm_mssql_server.sql_server.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}

# Habilita explicitamente la conexion desde servicios alojados en Azure.
resource "azurerm_mssql_firewall_rule" "allow_azure_services_explicit" {
  name             = "AllowAzureServices"
  server_id        = azurerm_mssql_server.sql_server.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

resource "azurerm_mssql_database" "dw" {
  name                        = "dw_formula_1"
  server_id                   = azurerm_mssql_server.sql_server.id
  collation                   = "SQL_Latin1_General_CP1_CI_AS"
  sku_name                    = "GP_S_Gen5_1"
  max_size_gb                 = 32
  min_capacity                = 0.5
  auto_pause_delay_in_minutes = 60
  storage_account_type        = "Local"
}

# 3. Carga del data warehouse: esquemas bronze, silver y gold, dimensiones y hechos.
# Los scripts son idempotentes (IF NOT EXISTS), asi que se pueden repetir. Para
# volver a ejecutarlos, incrementar dw_seed_version antes de terraform apply.
resource "terraform_data" "dw_schema" {
  triggers_replace = [
    azurerm_mssql_database.dw.id,
    local.dw_seed_version,
  ]

  depends_on = [
    azurerm_mssql_firewall_rule.allow_azure_services,
  ]

  lifecycle {
    precondition {
      condition     = alltrue([for script in local.dw_sql_scripts : fileexists("${path.module}/${script}")])
      error_message = "Deben existir los 4 scripts SQL (capa_bronze.sql, capa_silver.sql, capa_gold_parte1.sql y capa_gold_parte2.sql) en la raiz del proyecto."
    }
  }

  provisioner "local-exec" {
    interpreter = ["powershell", "-NoProfile", "-NonInteractive", "-Command"]

    environment = {
      SQL_SERVER      = azurerm_mssql_server.sql_server.fully_qualified_domain_name
      SQL_DATABASE    = azurerm_mssql_database.dw.name
      SQL_USER        = azurerm_mssql_server.sql_server.administrator_login
      SQLCMDPASSWORD  = azurerm_mssql_server.sql_server.administrator_login_password
      SQL_SCRIPT_DIR  = abspath(path.module)
      SQL_SCRIPT_LIST = join(";", local.dw_sql_scripts)
    }

    command = <<-POWERSHELL
      $ErrorActionPreference = "Stop"
      $sqlcmdCommand = Get-Command sqlcmd -ErrorAction SilentlyContinue | Select-Object -First 1
      $sqlcmd = if ($sqlcmdCommand) {
        $sqlcmdCommand.Source
      } elseif (Test-Path -LiteralPath "C:\Program Files\SqlCmd\sqlcmd.exe") {
        "C:\Program Files\SqlCmd\sqlcmd.exe"
      } elseif (Test-Path -LiteralPath "C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\SQLCMD.EXE") {
        "C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\SQLCMD.EXE"
      } else {
        throw "Instale sqlcmd antes de ejecutar Terraform (ej. winget install Microsoft.Sqlcmd)."
      }

      $commonArgs = @("-S", $env:SQL_SERVER, "-d", $env:SQL_DATABASE, "-U", $env:SQL_USER, "-b", "-r", "1", "-l", "30")

      $connected = $false
      for ($attempt = 1; $attempt -le 12; $attempt++) {
        & $sqlcmd @commonArgs -Q "SET NOCOUNT ON; SELECT 1;" *> $null
        if ($LASTEXITCODE -eq 0) {
          $connected = $true
          break
        }
        Start-Sleep -Seconds 10
      }
      if (-not $connected) {
        throw "No se pudo conectar a la base DW despues de crearla y configurar el firewall."
      }

      foreach ($scriptName in $env:SQL_SCRIPT_LIST.Split(";")) {
        $scriptPath = Join-Path $env:SQL_SCRIPT_DIR $scriptName
        if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
          throw "No existe el script SQL: $scriptPath"
        }
        Write-Host "Ejecutando $scriptName en $env:SQL_DATABASE"
        & $sqlcmd @commonArgs -i $scriptPath
        if ($LASTEXITCODE -ne 0) {
          throw "Fallo $scriptName (codigo $LASTEXITCODE)."
        }
      }
    POWERSHELL
  }
}

# 4. Factoria de integracion (region definida en local.region).
resource "azurerm_data_factory" "adf" {
  name                = "adf-ucb-f1-13996297"
  resource_group_name = azurerm_resource_group.rg.name
  location            = local.region
}