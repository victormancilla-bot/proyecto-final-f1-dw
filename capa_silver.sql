-- ============================================================================
-- CAPA SILVER (DATOS LIMPIOS, TIPIFICADOS Y DEDUPLICADOS - 10 TABLAS)
-- Nota: silver.quarantine_results ya se crea en capa_gold_parte1.sql.
-- ============================================================================

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'silver')
    EXEC(N'CREATE SCHEMA silver');
GO

IF OBJECT_ID(N'silver.circuits', N'U') IS NULL
BEGIN
    CREATE TABLE silver.circuits (
        circuit_id    INT           NOT NULL PRIMARY KEY,
        circuit_ref   VARCHAR(60)   NOT NULL,
        circuit_name  VARCHAR(120)  NOT NULL,
        [location]    VARCHAR(80)   NOT NULL,
        country       VARCHAR(60)   NOT NULL,
        latitude      DECIMAL(9,6)  NULL,
        longitude     DECIMAL(9,6)  NULL,
        altitude_m    INT           NULL
    );
END;
GO

IF OBJECT_ID(N'silver.constructors', N'U') IS NULL
BEGIN
    CREATE TABLE silver.constructors (
        constructor_id    INT           NOT NULL PRIMARY KEY,
        constructor_ref   VARCHAR(60)   NOT NULL,
        constructor_name  VARCHAR(100)  NOT NULL,
        nationality       VARCHAR(60)   NOT NULL DEFAULT 'Unknown'
    );
END;
GO

IF OBJECT_ID(N'silver.drivers', N'U') IS NULL
BEGIN
    CREATE TABLE silver.drivers (
        driver_id         INT           NOT NULL PRIMARY KEY,
        driver_ref        VARCHAR(60)   NOT NULL,
        permanent_number  SMALLINT      NULL,
        driver_code       CHAR(3)       NULL,
        forename          VARCHAR(60)   NOT NULL,
        surname           VARCHAR(60)   NOT NULL,
        full_name         VARCHAR(125)  NOT NULL,
        dob               DATE          NULL,
        nationality       VARCHAR(60)   NOT NULL DEFAULT 'Unknown'
    );
END;
GO

IF OBJECT_ID(N'silver.races', N'U') IS NULL
BEGIN
    CREATE TABLE silver.races (
        race_id        INT           NOT NULL PRIMARY KEY,
        season_year    SMALLINT      NOT NULL,
        round_number   TINYINT       NOT NULL,
        circuit_id     INT           NOT NULL,
        race_name      VARCHAR(120)  NOT NULL,
        race_date      DATE          NOT NULL,
        race_time_utc  TIME(0)       NULL
    );
END;
GO

IF OBJECT_ID(N'silver.status', N'U') IS NULL
BEGIN
    CREATE TABLE silver.status (
        status_id           INT          NOT NULL PRIMARY KEY,
        status_description  VARCHAR(80)  NOT NULL,
        status_category     VARCHAR(30)  NOT NULL,
        is_finished_flag    BIT          NOT NULL
    );
END;
GO

IF OBJECT_ID(N'silver.results', N'U') IS NULL
BEGIN
    CREATE TABLE silver.results (
        result_id              INT           NOT NULL PRIMARY KEY,
        race_id                INT           NOT NULL,
        driver_id              INT           NOT NULL,
        constructor_id         INT           NOT NULL,
        car_number             SMALLINT      NULL,
        grid_position          SMALLINT      NOT NULL,
        final_position         SMALLINT      NULL,
        position_order         SMALLINT      NOT NULL,
        points                 DECIMAL(6,2)  NOT NULL,
        laps_completed         SMALLINT      NOT NULL DEFAULT 0,
        race_time_ms           BIGINT        NULL,
        fastest_lap_ms         INT           NULL,
        fastest_lap_speed_kph  DECIMAL(6,3)  NULL,
        status_id              INT           NOT NULL
    );
END;
GO

IF OBJECT_ID(N'silver.pit_stops', N'U') IS NULL
BEGIN
    CREATE TABLE silver.pit_stops (
        race_id       INT           NOT NULL,
        driver_id     INT           NOT NULL,
        stop_number   TINYINT       NOT NULL,
        lap_number    SMALLINT      NOT NULL,
        pit_time      TIME(0)       NULL,
        duration_ms   INT           NOT NULL,
        duration_sec  DECIMAL(8,3)  NOT NULL,
        CONSTRAINT pk_silver_pit_stops PRIMARY KEY (race_id, driver_id, stop_number)
    );
END;
GO

IF OBJECT_ID(N'silver.qualifying', N'U') IS NULL
BEGIN
    CREATE TABLE silver.qualifying (
        qualify_id           INT       NOT NULL PRIMARY KEY,
        race_id              INT       NOT NULL,
        driver_id            INT       NOT NULL,
        constructor_id       INT       NOT NULL,
        car_number           SMALLINT  NULL,
        qualifying_position  SMALLINT  NOT NULL,
        q1_ms                INT       NULL,
        q2_ms                INT       NULL,
        q3_ms                INT       NULL
    );
END;
GO

IF OBJECT_ID(N'silver.sprint_results', N'U') IS NULL
BEGIN
    CREATE TABLE silver.sprint_results (
        sprint_result_id  INT           NOT NULL PRIMARY KEY,
        race_id           INT           NOT NULL,
        driver_id         INT           NOT NULL,
        constructor_id    INT           NOT NULL,
        grid_position     SMALLINT      NOT NULL,
        final_position    SMALLINT      NULL,
        position_order    SMALLINT      NOT NULL,
        points            DECIMAL(6,2)  NOT NULL,
        laps_completed    SMALLINT      NOT NULL DEFAULT 0,
        sprint_time_ms    BIGINT        NULL,
        fastest_lap_ms    INT           NULL,
        status_id         INT           NOT NULL
    );
END;
GO

IF OBJECT_ID(N'silver.lap_times', N'U') IS NULL
BEGIN
    CREATE TABLE silver.lap_times (
        race_id       INT           NOT NULL,
        driver_id     INT           NOT NULL,
        lap_number    SMALLINT      NOT NULL,
        lap_position  SMALLINT      NOT NULL,
        lap_time_ms   INT           NOT NULL,
        lap_time_sec  DECIMAL(8,3)  NOT NULL,
        CONSTRAINT pk_silver_lap_times PRIMARY KEY (race_id, driver_id, lap_number)
    );
END;
GO