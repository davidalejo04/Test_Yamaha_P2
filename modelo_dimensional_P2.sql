/* ============================================================================
   MODELO DIMENSIONAL (ESQUEMA EN ESTRELLA) - P2_DW
   Fuente: P2 (solo lectura). Este script NO modifica P2.
   Crea la base P2_DW, dimensiones, tabla de hechos, vistas de consumo y un
   usuario de solo lectura para consumo (BI / reportes).
   Reejecutable: solo pobla si las tablas estan vacias.
   ============================================================================ */
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO
IF DB_ID('P2_DW') IS NULL
BEGIN
    CREATE DATABASE P2_DW;
    PRINT 'Base P2_DW creada.';
END
ELSE
    PRINT 'Base P2_DW ya existe.';
GO
USE P2_DW;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================ DIMENSIONES ============================ */
IF OBJECT_ID('dbo.Dim_Documento') IS NULL
CREATE TABLE dbo.Dim_Documento(
    DocumentoKey    INT IDENTITY(1,1) NOT NULL,
    DocumentNo      VARCHAR(100)  NOT NULL,
    Document        NVARCHAR(50)  NULL,
    No              INT           NULL,
    Document_Type   TINYINT       NULL,
    CONSTRAINT PK_Dim_Documento PRIMARY KEY CLUSTERED (DocumentoKey),
    CONSTRAINT UQ_Dim_Documento_DocumentNo UNIQUE (DocumentNo)
);
GO
IF OBJECT_ID('dbo.Dim_Evento') IS NULL
CREATE TABLE dbo.Dim_Evento(
    EventoKey         INT IDENTITY(1,1) NOT NULL,
    Event_No          TINYINT       NOT NULL,
    Name              NVARCHAR(50)  NULL,
    Es_Cambio_Estado  BIT           NOT NULL,
    CONSTRAINT PK_Dim_Evento PRIMARY KEY CLUSTERED (EventoKey),
    CONSTRAINT UQ_Dim_Evento_EventNo UNIQUE (Event_No)
);
GO
IF OBJECT_ID('dbo.Dim_Usuario') IS NULL
CREATE TABLE dbo.Dim_Usuario(
    UsuarioKey  INT IDENTITY(1,1) NOT NULL,
    Usuario     NVARCHAR(50) NOT NULL,
    CONSTRAINT PK_Dim_Usuario PRIMARY KEY CLUSTERED (UsuarioKey),
    CONSTRAINT UQ_Dim_Usuario_Usuario UNIQUE (Usuario)
);
GO
IF OBJECT_ID('dbo.Dim_LineaServicio') IS NULL
CREATE TABLE dbo.Dim_LineaServicio(
    LineaServicioKey INT IDENTITY(1,1) NOT NULL,
    Linea_Servicio   SMALLINT      NOT NULL,
    Descripcion      NVARCHAR(50)  NULL,
    CONSTRAINT PK_Dim_LineaServicio PRIMARY KEY CLUSTERED (LineaServicioKey),
    CONSTRAINT UQ_Dim_LineaServicio UNIQUE (Linea_Servicio)
);
GO
IF OBJECT_ID('dbo.Dim_Fecha') IS NULL
CREATE TABLE dbo.Dim_Fecha(
    FechaKey     INT          NOT NULL,
    Fecha        DATE         NOT NULL,
    Anio         SMALLINT     NOT NULL,
    Trimestre    TINYINT      NOT NULL,
    Mes          TINYINT      NOT NULL,
    NombreMes    NVARCHAR(15) NOT NULL,
    Dia          TINYINT      NOT NULL,
    DiaSemana    TINYINT      NOT NULL,   -- 1=Lunes .. 7=Domingo (ISO)
    NombreDia    NVARCHAR(15) NOT NULL,
    EsFinSemana  BIT          NOT NULL,
    CONSTRAINT PK_Dim_Fecha PRIMARY KEY CLUSTERED (FechaKey),
    CONSTRAINT UQ_Dim_Fecha_Fecha UNIQUE (Fecha)
);
GO
IF OBJECT_ID('dbo.Dim_Hora') IS NULL
CREATE TABLE dbo.Dim_Hora(
    HoraKey  TINYINT      NOT NULL,
    Hora     TINYINT      NOT NULL,
    Franja   NVARCHAR(20) NOT NULL,
    CONSTRAINT PK_Dim_Hora PRIMARY KEY CLUSTERED (HoraKey),
    CONSTRAINT UQ_Dim_Hora_Hora UNIQUE (Hora)
);
GO

/* ============================ TABLA DE HECHOS ============================ */
IF OBJECT_ID('dbo.Fact_Evento') IS NULL
CREATE TABLE dbo.Fact_Evento(
    FactEventoKey            BIGINT IDENTITY(1,1) NOT NULL,
    DocumentoKey             INT      NOT NULL,
    Entry_No                 TINYINT  NOT NULL,
    EventoKey                INT      NOT NULL,
    UsuarioKey               INT      NOT NULL,
    FechaKey                 INT      NOT NULL,
    HoraKey                  TINYINT  NOT NULL,
    LineaServicioKey         INT      NOT NULL,
    Change_Time              TIME(7)  NOT NULL,
    After                    NVARCHAR(50) NULL,
    Before                   NVARCHAR(50) NULL,
    After_Hora               TIME(7)  NULL,   -- Evento 19: After parseado a hora
    After_Fecha              DATE     NULL,   -- Evento 18: After parseado a fecha
    Es_Primer_Evento         BIT      NOT NULL,
    Segundos_Desde_Anterior  INT      NULL,   -- segundos desde la entrada previa del documento
    CONSTRAINT PK_Fact_Evento PRIMARY KEY CLUSTERED (FactEventoKey),
    CONSTRAINT UQ_Fact_Evento_DocEntry UNIQUE (DocumentoKey, Entry_No)
);
GO

/* ============================ POBLAR DIMENSIONES ============================ */
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_Documento)
INSERT INTO dbo.Dim_Documento (DocumentNo, Document, No, Document_Type)
SELECT DocumentNo, Document, No, 1
FROM P2.dbo.Dim_Doc;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_Evento)
INSERT INTO dbo.Dim_Evento (Event_No, Name, Es_Cambio_Estado)
SELECT Event_No, Name, CASE WHEN Event_No IN (2,14) THEN 1 ELSE 0 END
FROM P2.dbo.Dim_Linea;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_Usuario)
INSERT INTO dbo.Dim_Usuario (Usuario)
SELECT DISTINCT [User] FROM P2.dbo.tiempos_fact;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_LineaServicio)
INSERT INTO dbo.Dim_LineaServicio (Linea_Servicio, Descripcion)
SELECT DISTINCT Linea_Servicio, NULL FROM P2.dbo.tiempos_fact;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_Fecha)
BEGIN
    ;WITH n AS (
        SELECT TOP (366) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
        FROM sys.all_columns a CROSS JOIN sys.all_columns b
    ),
    d AS (SELECT DATEADD(day, i, CAST('2024-01-01' AS date)) AS f FROM n)
    INSERT INTO dbo.Dim_Fecha
        (FechaKey, Fecha, Anio, Trimestre, Mes, NombreMes, Dia, DiaSemana, NombreDia, EsFinSemana)
    SELECT
        YEAR(f)*10000 + MONTH(f)*100 + DAY(f),
        f,
        YEAR(f),
        DATEPART(quarter, f),
        MONTH(f),
        CHOOSE(MONTH(f), N'Enero',N'Febrero',N'Marzo',N'Abril',N'Mayo',N'Junio',
                         N'Julio',N'Agosto',N'Septiembre',N'Octubre',N'Noviembre',N'Diciembre'),
        DAY(f),
        (DATEDIFF(day, CAST('2024-01-01' AS date), f) % 7) + 1,
        CHOOSE((DATEDIFF(day, CAST('2024-01-01' AS date), f) % 7) + 1,
               N'Lunes',N'Martes',N'Miércoles',N'Jueves',N'Viernes',N'Sábado',N'Domingo'),
        CASE WHEN (DATEDIFF(day, CAST('2024-01-01' AS date), f) % 7) >= 5 THEN 1 ELSE 0 END
    FROM d;
END
GO
IF NOT EXISTS (SELECT 1 FROM dbo.Dim_Hora)
INSERT INTO dbo.Dim_Hora (HoraKey, Hora, Franja)
SELECT h, h,
       CASE WHEN h < 12 THEN N'Mañana' WHEN h < 19 THEN N'Tarde' ELSE N'Noche' END
FROM (SELECT TOP (24) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS h
      FROM sys.all_columns) x;
GO

/* ============================ POBLAR HECHOS ============================ */
IF NOT EXISTS (SELECT 1 FROM dbo.Fact_Evento)
BEGIN
    ;WITH src AS (
        SELECT
            f.Documento, f.Entry_No, f.Evento, f.[User], f.Change_Date, f.Change_Time,
            f.Linea_Servicio, f.After, f.Before,
            DATEADD(millisecond,
                    DATEDIFF(millisecond, CAST('1754-01-01' AS datetime2), f.Change_Time),
                    CAST(CAST(f.Change_Date AS date) AS datetime2)) AS ts,
            ROW_NUMBER() OVER (PARTITION BY f.Documento ORDER BY f.Entry_No) AS rn
        FROM P2.dbo.tiempos_fact f
    ),
    w AS (
        SELECT s.*, LAG(ts) OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_ts
        FROM src s
    )
    INSERT INTO dbo.Fact_Evento
        (DocumentoKey, Entry_No, EventoKey, UsuarioKey, FechaKey, HoraKey, LineaServicioKey,
         Change_Time, After, Before, After_Hora, After_Fecha, Es_Primer_Evento, Segundos_Desde_Anterior)
    SELECT
        dd.DocumentoKey, w.Entry_No, de.EventoKey, du.UsuarioKey, df.FechaKey, dh.HoraKey, dl.LineaServicioKey,
        CAST(w.Change_Time AS time(7)), w.After, w.Before,
        CASE WHEN w.Evento = 19
             THEN TRY_CONVERT(time(7), REPLACE(REPLACE(REPLACE(w.After,'a. m.','AM'),'p. m.','PM'),' ','')) END,
        CASE WHEN w.Evento = 18 THEN TRY_CONVERT(date, w.After, 103) END,
        CASE WHEN w.rn = 1 THEN 1 ELSE 0 END,
        CASE WHEN w.rn = 1 THEN NULL ELSE DATEDIFF(second, w.prev_ts, w.ts) END
    FROM w
    JOIN dbo.Dim_Documento     dd ON dd.DocumentNo     = w.Documento
    JOIN dbo.Dim_Evento        de ON de.Event_No       = w.Evento
    JOIN dbo.Dim_Usuario       du ON du.Usuario        = w.[User]
    JOIN dbo.Dim_Fecha         df ON df.Fecha          = CAST(w.Change_Date AS date)
    JOIN dbo.Dim_Hora          dh ON dh.Hora           = DATEPART(hour, w.Change_Time)
    JOIN dbo.Dim_LineaServicio dl ON dl.Linea_Servicio = w.Linea_Servicio;
END
GO

/* ============================ CLAVES FORANEAS ============================ */
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_Documento')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_Documento
        FOREIGN KEY (DocumentoKey) REFERENCES dbo.Dim_Documento (DocumentoKey);
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_Evento')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_Evento
        FOREIGN KEY (EventoKey) REFERENCES dbo.Dim_Evento (EventoKey);
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_Usuario')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_Usuario
        FOREIGN KEY (UsuarioKey) REFERENCES dbo.Dim_Usuario (UsuarioKey);
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_Fecha')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_Fecha
        FOREIGN KEY (FechaKey) REFERENCES dbo.Dim_Fecha (FechaKey);
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_Hora')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_Hora
        FOREIGN KEY (HoraKey) REFERENCES dbo.Dim_Hora (HoraKey);
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_LineaServicio')
    ALTER TABLE dbo.Fact_Evento WITH CHECK ADD CONSTRAINT FK_Fact_LineaServicio
        FOREIGN KEY (LineaServicioKey) REFERENCES dbo.Dim_LineaServicio (LineaServicioKey);
GO

/* ============================ INDICES DE APOYO ============================ */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Fact_Evento' AND object_id = OBJECT_ID('dbo.Fact_Evento'))
    CREATE NONCLUSTERED INDEX IX_Fact_Evento ON dbo.Fact_Evento (EventoKey, FechaKey);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Fact_Fecha' AND object_id = OBJECT_ID('dbo.Fact_Evento'))
    CREATE NONCLUSTERED INDEX IX_Fact_Fecha ON dbo.Fact_Evento (FechaKey);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Fact_Usuario' AND object_id = OBJECT_ID('dbo.Fact_Evento'))
    CREATE NONCLUSTERED INDEX IX_Fact_Usuario ON dbo.Fact_Evento (UsuarioKey);
GO

/* ============================ VISTAS DE CONSUMO ============================ */
IF OBJECT_ID('dbo.vw_Evento_Detalle') IS NOT NULL DROP VIEW dbo.vw_Evento_Detalle;
GO
CREATE VIEW dbo.vw_Evento_Detalle AS
SELECT
    f.FactEventoKey,
    dd.DocumentNo              AS Documento,
    dd.Document                AS Documento_Nombre,
    dd.No                      AS Documento_No,
    f.Entry_No,
    de.Event_No                AS Evento,
    de.Name                    AS Nombre_Evento,
    de.Es_Cambio_Estado,
    du.Usuario,
    df.Fecha,
    df.Anio, df.Mes, df.NombreMes, df.Dia, df.NombreDia, df.EsFinSemana,
    dh.Hora, dh.Franja,
    f.Change_Time,
    dl.Linea_Servicio,
    f.After, f.Before,
    f.After_Hora, f.After_Fecha,
    f.Es_Primer_Evento,
    f.Segundos_Desde_Anterior
FROM dbo.Fact_Evento f
JOIN dbo.Dim_Documento     dd ON dd.DocumentoKey     = f.DocumentoKey
JOIN dbo.Dim_Evento        de ON de.EventoKey        = f.EventoKey
JOIN dbo.Dim_Usuario       du ON du.UsuarioKey       = f.UsuarioKey
JOIN dbo.Dim_Fecha         df ON df.FechaKey         = f.FechaKey
JOIN dbo.Dim_Hora          dh ON dh.HoraKey          = f.HoraKey
JOIN dbo.Dim_LineaServicio dl ON dl.LineaServicioKey = f.LineaServicioKey;
GO
IF OBJECT_ID('dbo.vw_Resumen_Documento') IS NOT NULL DROP VIEW dbo.vw_Resumen_Documento;
GO
CREATE VIEW dbo.vw_Resumen_Documento AS
SELECT
    dd.DocumentNo                       AS Documento,
    COUNT(*)                            AS Total_Eventos,
    SUM(CASE WHEN de.Event_No = 2  THEN 1 ELSE 0 END) AS Cambios_Estado,
    SUM(CASE WHEN de.Event_No = 14 THEN 1 ELSE 0 END) AS Cambios_Status_Reparacion,
    MIN(df.Fecha)                       AS Primera_Fecha,
    MAX(df.Fecha)                       AS Ultima_Fecha,
    COUNT(DISTINCT du.UsuarioKey)       AS Usuarios_Distintos,
    SUM(f.Segundos_Desde_Anterior)      AS Segundos_Totales_Entre_Eventos
FROM dbo.Fact_Evento f
JOIN dbo.Dim_Documento dd ON dd.DocumentoKey = f.DocumentoKey
JOIN dbo.Dim_Evento    de ON de.EventoKey    = f.EventoKey
JOIN dbo.Dim_Usuario   du ON du.UsuarioKey   = f.UsuarioKey
JOIN dbo.Dim_Fecha     df ON df.FechaKey     = f.FechaKey
GROUP BY dd.DocumentNo;
GO

/* ============================ USUARIO DE CONSUMO (SOLO LECTURA) ============================ */
IF NOT EXISTS (SELECT 1 FROM sys.sql_logins WHERE name = N'p2_consumo')
    CREATE LOGIN [p2_consumo] WITH PASSWORD = N'bVP*9Xj4jW0Tn9-J#p',
        CHECK_POLICY = ON, DEFAULT_DATABASE = P2_DW, DEFAULT_LANGUAGE = Spanish;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'p2_consumo')
    CREATE USER [p2_consumo] FOR LOGIN [p2_consumo];
GO
ALTER ROLE db_datareader ADD MEMBER [p2_consumo];
GO
/* Refuerzo explicito: denegar escritura al usuario de consumo.
   La lectura la otorga db_datareader. No se deniega CONTROL ni SELECT. */
DENY INSERT, UPDATE, DELETE ON SCHEMA::dbo TO [p2_consumo];
GO

PRINT '=== MODELO DIMENSIONAL P2_DW LISTO ===';
SELECT
    (SELECT COUNT(*) FROM dbo.Dim_Documento)     AS Dim_Documento,
    (SELECT COUNT(*) FROM dbo.Dim_Evento)        AS Dim_Evento,
    (SELECT COUNT(*) FROM dbo.Dim_Usuario)       AS Dim_Usuario,
    (SELECT COUNT(*) FROM dbo.Dim_LineaServicio) AS Dim_LineaServicio,
    (SELECT COUNT(*) FROM dbo.Dim_Fecha)         AS Dim_Fecha,
    (SELECT COUNT(*) FROM dbo.Dim_Hora)          AS Dim_Hora,
    (SELECT COUNT(*) FROM dbo.Fact_Evento)       AS Fact_Evento;
GO
