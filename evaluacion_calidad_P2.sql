/* ============================================================================
   EVALUACIÓN DE CALIDAD DE DATOS - BASE DE DATOS P2 (SQL Server / SSMS)
   Dimensiones evaluadas: Completitud, Conformidad, Consistencia,
                          Exactitud e Integridad
   Servidor verificado : MONCHS (instancia por defecto), SQL Server 2025 Express
   Base de datos       : P2
   Objetos analizados  : dbo.tiempos_fact (hechos), dbo.Dim_Doc, dbo.Dim_Linea
   Carácter            : SOLO LECTURA (no modifica datos ni objetos)
   Fecha de evaluación : 2026-12-29

   Cómo ejecutar:
     SSMS: abrir este archivo y ejecutar (F5).
     sqlcmd: sqlcmd -S localhost -E -C -d P2 -f 65001 -i evaluacion_calidad_P2.sql -W -s "|"

   Criterios:
     - Universo   = número de elementos evaluados por la regla.
     - Hallazgos  = elementos que NO cumplen la regla.
     - Cumplim. % = 100 * (Universo - Hallazgos) / Universo.
     - Severidad  : Alta / Media / Baja / Informativa (potencial impacto,
                    no todos los hallazgos son errores confirmados).
   ============================================================================ */

USE P2;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
GO

/* ---------------------------------------------------------------------------
   0. INVENTARIO DEL MODELO (contexto)
   --------------------------------------------------------------------------- */
PRINT '=== 0.1 TABLAS Y FILAS ===';
SELECT s.name AS esquema, t.name AS tabla,
       SUM(CASE WHEN p.index_id IN (0,1) THEN p.rows ELSE 0 END) AS filas,
       MAX(CASE WHEN i.type = 0 THEN 'HEAP (sin indice agrupado)' ELSE i.type_desc END) AS almacenamiento
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.partitions p ON p.object_id = t.object_id
LEFT JOIN sys.indexes i ON i.object_id = t.object_id AND i.index_id = p.index_id
GROUP BY s.name, t.name
ORDER BY filas DESC;

PRINT '=== 0.2 COLUMNAS ===';
SELECT t.name AS tabla, c.column_id, c.name AS columna, ty.name AS tipo,
       CASE WHEN ty.name IN ('nvarchar','nchar') THEN c.max_length / 2
            WHEN ty.name IN ('varchar','char','varbinary','binary') THEN c.max_length
       END AS longitud_max,
       CASE WHEN ty.name IN ('decimal','numeric') THEN c.precision END AS precision,
       CASE WHEN ty.name IN ('decimal','numeric','datetime2','time','datetimeoffset') THEN c.scale END AS escala,
       c.is_nullable AS permite_nulos, c.collation_name AS collation
FROM sys.tables t
JOIN sys.columns c ON c.object_id = t.object_id
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
ORDER BY t.name, c.column_id;

PRINT '=== 0.3 RESTRICCIONES E INDICES ===';
SELECT OBJECT_NAME(kc.parent_object_id) AS tabla, kc.name AS restriccion, kc.type_desc
FROM sys.key_constraints kc
UNION ALL
SELECT OBJECT_NAME(fk.parent_object_id), fk.name, 'FOREIGN KEY'
FROM sys.foreign_keys fk
UNION ALL
SELECT OBJECT_NAME(cc.parent_object_id), cc.name, 'CHECK'
FROM sys.check_constraints cc
ORDER BY tabla, restriccion;

PRINT '=== 0.4 INDICES POR TABLA ===';
SELECT OBJECT_NAME(i.object_id) AS tabla, i.name AS indice, i.type_desc,
       i.is_primary_key, i.is_unique, i.is_unique_constraint
FROM sys.indexes i
JOIN sys.tables t ON t.object_id = i.object_id
WHERE i.name IS NOT NULL
ORDER BY tabla, indice;
GO

/* ---------------------------------------------------------------------------
   1. TABLA DE RESULTADOS
   --------------------------------------------------------------------------- */
DROP TABLE IF EXISTS #dq;
CREATE TABLE #dq (
    Dimension  varchar(15)   NOT NULL,
    Codigo     varchar(5)    NOT NULL,
    Regla      varchar(200)  NOT NULL,
    Universo   int           NOT NULL,
    Hallazgos  int           NOT NULL,
    Severidad  varchar(12)   NOT NULL,
    Evidencia  nvarchar(500) NULL
);

/* ===========================================================================
   2. COMPLETITUD  (¿faltan datos?)
   =========================================================================== */
INSERT INTO #dq
SELECT 'Completitud','C01','Campos obligatorios nulos en dbo.tiempos_fact (9 columnas NOT NULL)',
       9 * COUNT(*),
       SUM(CASE WHEN Document_Type IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Documento     IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Entry_No      IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Evento        IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Linea_Servicio IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Change_Date   IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Change_Time   IS NULL THEN 1 ELSE 0 END
         + CASE WHEN [User]        IS NULL THEN 1 ELSE 0 END
         + CASE WHEN Nombre_Evento IS NULL THEN 1 ELSE 0 END),
       'Alta', N'Sin nulos en columnas obligatorias'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Completitud','C02','Campos obligatorios nulos en Dim_Doc (3) y Dim_Linea (2)',
       (SELECT 3 * COUNT(*) FROM dbo.Dim_Doc) + (SELECT 2 * COUNT(*) FROM dbo.Dim_Linea),
       (SELECT SUM(CASE WHEN Document IS NULL THEN 1 ELSE 0 END + CASE WHEN No IS NULL THEN 1 ELSE 0 END + CASE WHEN DocumentNo IS NULL THEN 1 ELSE 0 END) FROM dbo.Dim_Doc)
     + (SELECT SUM(CASE WHEN Event_No IS NULL THEN 1 ELSE 0 END + CASE WHEN Name IS NULL THEN 1 ELSE 0 END) FROM dbo.Dim_Linea),
       'Alta', N'Sin nulos en dimensiones';

INSERT INTO #dq
SELECT 'Completitud','C03','After/Before nulos en eventos que exigen ambos valores (Evento 2 y 14)',
       (SELECT 2 * COUNT(*) FROM dbo.tiempos_fact WHERE Evento IN (2,14)),
       (SELECT SUM(CASE WHEN After IS NULL THEN 1 ELSE 0 END + CASE WHEN Before IS NULL THEN 1 ELSE 0 END)
          FROM dbo.tiempos_fact WHERE Evento IN (2,14)),
       'Alta',
       N'PSER_2216291 Entry 13 (Evento 14, After NULL) y Entry 15 (Evento 14, Before NULL)';

INSERT INTO #dq
SELECT 'Completitud','C04','After nulo en eventos que exigen valor (Evento 4, 18 y 19)',
       COUNT(*),
       SUM(CASE WHEN After IS NULL THEN 1 ELSE 0 END),
       'Alta', N'Sin After nulos en Evento 4/18/19'
FROM dbo.tiempos_fact WHERE Evento IN (4,18,19);

INSERT INTO #dq
SELECT 'Completitud','C05','Documentos con Evento 1 (Order created)',
       COUNT(*),
       SUM(CASE WHEN f.Documento IS NULL THEN 1 ELSE 0 END),
       'Media',
       (SELECT STRING_AGG(Documento, ', ') WITHIN GROUP (ORDER BY Documento)
          FROM (SELECT f.Documento FROM dbo.tiempos_fact f GROUP BY f.Documento
                HAVING SUM(CASE WHEN f.Evento = 1 THEN 1 ELSE 0 END) = 0) x)
FROM dbo.Dim_Doc d
LEFT JOIN (SELECT Documento FROM dbo.tiempos_fact WHERE Evento = 1 GROUP BY Documento) f
       ON f.Documento = d.DocumentNo;

INSERT INTO #dq
SELECT 'Completitud','C06','Documentos con Evento 4 (Resource allocated)',
       COUNT(*),
       SUM(CASE WHEN f.Documento IS NULL THEN 1 ELSE 0 END),
       'Informativa',
       (SELECT N'16 docs sin Evento 4 (validar si aplica): ' + STRING_AGG(Documento, ', ') WITHIN GROUP (ORDER BY Documento)
          FROM (SELECT Documento FROM dbo.tiempos_fact GROUP BY Documento
                HAVING SUM(CASE WHEN Evento = 4 THEN 1 ELSE 0 END) = 0) x)
FROM dbo.Dim_Doc d
LEFT JOIN (SELECT Documento FROM dbo.tiempos_fact WHERE Evento = 4 GROUP BY Documento) f
       ON f.Documento = d.DocumentNo;

INSERT INTO #dq
SELECT 'Completitud','C07','Documentos con par de eventos 18 y 19 (Response Date/Time changed)',
       COUNT(*),
       SUM(CASE WHEN f.Documento IS NULL THEN 1 ELSE 0 END),
       'Informativa',
       (SELECT CAST(SUM(CASE WHEN n18 > 0 AND n19 > 0 THEN 1 ELSE 0 END) AS varchar(10)) + N' docs con ambos; ' +
               CAST(SUM(CASE WHEN n18 = 0 AND n19 = 0 THEN 1 ELSE 0 END) AS varchar(10)) + N' sin ninguno; ' +
               CAST(SUM(CASE WHEN (n18 = 0 AND n19 > 0) OR (n18 > 0 AND n19 = 0) THEN 1 ELSE 0 END) AS varchar(10)) + N' desbalanceados. Sin 18/19: ' +
               STRING_AGG(CASE WHEN n18 = 0 AND n19 = 0 THEN Documento END, ', ') WITHIN GROUP (ORDER BY Documento)
          FROM (SELECT Documento,
                       SUM(CASE WHEN Evento = 18 THEN 1 ELSE 0 END) n18,
                       SUM(CASE WHEN Evento = 19 THEN 1 ELSE 0 END) n19
                FROM dbo.tiempos_fact GROUP BY Documento) y)
FROM dbo.Dim_Doc d
LEFT JOIN (SELECT Documento FROM dbo.tiempos_fact WHERE Evento IN (18,19) GROUP BY Documento) f
       ON f.Documento = d.DocumentNo;

INSERT INTO #dq
SELECT 'Completitud','C08','Documentos con secuencia Entry_No completa desde 1 (sin entradas iniciales faltantes ni huecos)',
       (SELECT COUNT(*) FROM dbo.Dim_Doc),
       (SELECT COUNT(*) FROM (SELECT Documento FROM dbo.tiempos_fact GROUP BY Documento
                              HAVING MIN(Entry_No) <> 1
                                  OR MAX(Entry_No) - MIN(Entry_No) + 1 <> COUNT(DISTINCT Entry_No)) x),
       'Media',
       N'7 documentos inician en Entry_No > 1 (33 entradas iniciales faltantes): PSER_2063305, PSER_2063327, PSER_2199622, PSER_2199753, PSER_2200499, PSER_2200550, PSER_2200832';

INSERT INTO #dq
SELECT 'Completitud','C09','Before nulo en eventos donde no aplica (Evento 1, 4, 18 y 19)',
       COUNT(*),
       SUM(CASE WHEN Before IS NOT NULL THEN 1 ELSE 0 END),
       'Alta',
       N'Before nulo en los 1908 registros de Evento 1, 4, 18 y 19 (patrón esperado)'
FROM dbo.tiempos_fact WHERE Evento IN (1,4,18,19);

/* ===========================================================================
   3. CONFORMIDAD  (¿cumple formato, tipo y dominio esperados?)
   =========================================================================== */
INSERT INTO #dq
SELECT 'Conformidad','F01','Documento cumple el patrón PSER_ + 7 dígitos',
       COUNT(*),
       SUM(CASE WHEN Documento NOT LIKE 'PSER_[0-9][0-9][0-9][0-9][0-9][0-9][0-9]' THEN 1 ELSE 0 END),
       'Media', N'100% de las filas cumple el patrón'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Conformidad','F02','Dim_Doc: Document = PSER, No de 7 dígitos y DocumentNo = Document + "_" + No',
       COUNT(*),
       SUM(CASE WHEN Document <> 'PSER'
                  OR No NOT BETWEEN 1000000 AND 9999999
                  OR DocumentNo <> Document + '_' + CAST(No AS varchar(20)) THEN 1 ELSE 0 END),
       'Media', N'489 de 489 documentos conformes'
FROM dbo.Dim_Doc;

INSERT INTO #dq
SELECT 'Conformidad','F03','Usuario con formato USUARIO + 2 dígitos',
       COUNT(*),
       SUM(CASE WHEN [User] NOT LIKE 'USUARIO[0-9][0-9]' THEN 1 ELSE 0 END),
       'Baja', N'13 usuarios distintos, todos con formato válido'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Conformidad','F04','Evento 2: estados After/Before dentro del dominio {Pendiente, En espera, En proceso, Terminado}',
       (SELECT 2 * COUNT(*) FROM dbo.tiempos_fact WHERE Evento = 2),
       (SELECT SUM(CASE WHEN After  NOT IN ('Pendiente','En espera','En proceso','Terminado') THEN 1 ELSE 0 END
                       + CASE WHEN Before NOT IN ('Pendiente','En espera','En proceso','Terminado') THEN 1 ELSE 0 END)
          FROM dbo.tiempos_fact WHERE Evento = 2),
       'Alta', N'0 valores fuera de dominio';

INSERT INTO #dq
SELECT 'Conformidad','F05','Evento 14: estados no nulos dentro del dominio observado (TERMINADO, INICIOOPER, RPTO_PENDI, INICIAL, PSER_ASIG, RPTO_ASIG, PAUSA, AUTORIZAR, MTTODB_WEB)',
       (SELECT COUNT(*) FROM dbo.tiempos_fact WHERE Evento = 14 AND After IS NOT NULL)
     + (SELECT COUNT(*) FROM dbo.tiempos_fact WHERE Evento = 14 AND Before IS NOT NULL),
       (SELECT SUM(CASE WHEN After IS NOT NULL AND After NOT IN ('TERMINADO','INICIOOPER','RPTO_PENDI','INICIAL','PSER_ASIG','RPTO_ASIG','PAUSA','AUTORIZAR','MTTODB_WEB') THEN 1 ELSE 0 END
                       + CASE WHEN Before IS NOT NULL AND Before NOT IN ('TERMINADO','INICIOOPER','RPTO_PENDI','INICIAL','PSER_ASIG','RPTO_ASIG','PAUSA','AUTORIZAR','MTTODB_WEB') THEN 1 ELSE 0 END)
          FROM dbo.tiempos_fact WHERE Evento = 14),
       'Alta', N'Los 2 valores NULL se reportan en Completitud C03';

INSERT INTO #dq
SELECT 'Conformidad','F06','Evento 18: After es una fecha interpretable como dd/MM/yyyy',
       COUNT(*),
       SUM(CASE WHEN TRY_CONVERT(date, After, 103) IS NULL THEN 1 ELSE 0 END),
       'Media', N'476 de 476 fechas interpretables (estilo d/M/yyyy)'
FROM dbo.tiempos_fact WHERE Evento = 18;

INSERT INTO #dq
SELECT 'Conformidad','F07','Evento 19: After usa de forma homogénea el formato de 12 horas (a. m. / p. m.)',
       COUNT(*),
       SUM(CASE WHEN After NOT LIKE '%a. m.' AND After NOT LIKE '%p. m.' THEN 1 ELSE 0 END),
       'Baja', N'24 filas en formato 24 horas sin marca (ver detalle E6); 355 a. m. y 97 p. m.'
FROM dbo.tiempos_fact WHERE Evento = 19;

INSERT INTO #dq
SELECT 'Conformidad','F08','Change_Time almacena una fecha-hora real (no la fecha centinela 1754-01-01)',
       COUNT(*),
       SUM(CASE WHEN CAST(Change_Time AS date) = '1754-01-01' THEN 1 ELSE 0 END),
       'Media', N'5222 de 5222 filas usan 1754-01-01 como fecha; solo la hora es válida (06:54:29.960 a 18:03:05.310)'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Conformidad','F09','Change_Date almacena solo fecha (componente de hora = 00:00:00)',
       COUNT(*),
       SUM(CASE WHEN CAST(Change_Date AS time) <> '00:00:00' THEN 1 ELSE 0 END),
       'Baja', N'100% de las filas a medianoche'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Conformidad','F10','Linea_Servicio dentro del dominio {0, 10000}',
       COUNT(*),
       SUM(CASE WHEN Linea_Servicio NOT IN (0, 10000) THEN 1 ELSE 0 END),
       'Media', N'0 valores fuera de dominio'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Conformidad','F11','Evento 4: After es un identificador numérico de recurso',
       COUNT(*),
       SUM(CASE WHEN After LIKE '%[^0-9]%' OR After IS NULL THEN 1 ELSE 0 END),
       'Baja', N'11 recursos distintos, todos numéricos'
FROM dbo.tiempos_fact WHERE Evento = 4;

INSERT INTO #dq
SELECT 'Conformidad','F12','Document_Type = 1 y Documento existe en Dim_Doc con Document = PSER',
       COUNT(*),
       SUM(CASE WHEN f.Document_Type <> 1 OR d.DocumentNo IS NULL THEN 1 ELSE 0 END),
       'Media', N'0 discrepancias'
FROM dbo.tiempos_fact f
LEFT JOIN dbo.Dim_Doc d ON d.DocumentNo = f.Documento AND d.Document = 'PSER';

/* ===========================================================================
   4. CONSISTENCIA  (¿hay contradicciones entre campos, filas y tablas?)
   =========================================================================== */
INSERT INTO #dq
SELECT 'Consistencia','S01','Integridad referencial: tiempos_fact.Documento existe en Dim_Doc.DocumentNo',
       COUNT(*),
       SUM(CASE WHEN d.DocumentNo IS NULL THEN 1 ELSE 0 END),
       'Alta', N'0 huérfanos'
FROM dbo.tiempos_fact f
LEFT JOIN dbo.Dim_Doc d ON d.DocumentNo = f.Documento;

INSERT INTO #dq
SELECT 'Consistencia','S02','Integridad referencial: tiempos_fact.Evento existe en Dim_Linea.Event_No',
       COUNT(*),
       SUM(CASE WHEN l.Event_No IS NULL THEN 1 ELSE 0 END),
       'Alta', N'0 huérfanos'
FROM dbo.tiempos_fact f
LEFT JOIN dbo.Dim_Linea l ON l.Event_No = f.Evento;

INSERT INTO #dq
SELECT 'Consistencia','S03','Nombre_Evento coincide con Dim_Linea.Name',
       COUNT(*),
       SUM(CASE WHEN f.Nombre_Evento <> l.Name THEN 1 ELSE 0 END),
       'Media', N'0 discrepancias en 5222 filas'
FROM dbo.tiempos_fact f
JOIN dbo.Dim_Linea l ON l.Event_No = f.Evento;

INSERT INTO #dq
SELECT 'Consistencia','S04','Linea_Servicio coherente con Evento: Evento 1/2 -> 0; Evento 4/14/18/19 -> 10000',
       COUNT(*),
       SUM(CASE WHEN (Evento IN (1,2) AND Linea_Servicio <> 0)
                  OR (Evento IN (4,14,18,19) AND Linea_Servicio <> 10000) THEN 1 ELSE 0 END),
       'Alta', N'0 discrepancias'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Consistencia','S05','Eventos 18 y 19 balanceados por documento (ambos presentes o ambos ausentes)',
       COUNT(*),
       SUM(CASE WHEN (n18 = 0 AND n19 > 0) OR (n18 > 0 AND n19 = 0) THEN 1 ELSE 0 END),
       'Media', N'476 documentos con ambos; 13 sin ninguno; 0 desbalanceados'
FROM (SELECT Documento,
             SUM(CASE WHEN Evento = 18 THEN 1 ELSE 0 END) n18,
             SUM(CASE WHEN Evento = 19 THEN 1 ELSE 0 END) n19
      FROM dbo.tiempos_fact GROUP BY Documento) y;

INSERT INTO #dq
SELECT 'Consistencia','S06','Cadena de estados (Evento 2): Before = After anterior y el cambio es efectivo (After <> After anterior)',
       (SELECT COUNT(*) - COUNT(DISTINCT Documento) FROM dbo.tiempos_fact WHERE Evento = 2),
       (SELECT COUNT(*) FROM (SELECT Documento, Entry_No, Before, After,
                                     LAG(After) OVER (PARTITION BY Documento ORDER BY Entry_No) prev_after,
                                     ROW_NUMBER() OVER (PARTITION BY Documento ORDER BY Entry_No) rn
                              FROM dbo.tiempos_fact WHERE Evento = 2) x
         WHERE rn > 1 AND (ISNULL(prev_after,'~') <> ISNULL(Before,'~') OR After = prev_after)),
       'Alta',
       N'20 filas en 16 documentos: en todas, After = After anterior y Before <> After anterior (no hay cambio efectivo y el Before es inconsistente). Ej.: PSER_2212408 Entry 9 (Before=Pendiente, After=Terminado, After previo=Terminado); PSER_2220311 Entry 6 (Before=Pendiente, After=En espera, After previo=En espera). Ver E3';

INSERT INTO #dq
SELECT 'Consistencia','S07','Cadena de estado de reparación (Evento 14): Before = After del evento 14 anterior del mismo documento',
       (SELECT COUNT(*) - COUNT(DISTINCT Documento) FROM dbo.tiempos_fact WHERE Evento = 14),
       (SELECT SUM(CASE WHEN prev_after IS NULL OR Before IS NULL OR prev_after <> Before THEN 1 ELSE 0 END)
          FROM (SELECT Before,
                       LAG(After) OVER (PARTITION BY Documento ORDER BY Entry_No) prev_after,
                       ROW_NUMBER() OVER (PARTITION BY Documento ORDER BY Entry_No) rn
                FROM dbo.tiempos_fact WHERE Evento = 14) x
         WHERE rn > 1),
       'Media',
       N'2 comparaciones fallidas: PSER_2232061 Entry 13 (Before=AUTORIZAR; After de la Entry 12=TERMINADO) y PSER_2216291 Entry 15 (Before NULL; After de la Entry 13=NULL)';

INSERT INTO #dq
SELECT 'Consistencia','S08','Correspondencia 1:1 entre conteo de Evento 2 y Evento 14 por documento',
       COUNT(*),
       SUM(CASE WHEN n2 <> n14 THEN 1 ELSE 0 END),
       'Informativa',
       N'39 documentos (7.98%) con conteo distinto: dif -3:1, -1:20, 0:450, +1:13, +2:5. El total global coincide (1657 y 1657); validar si los cambios de estado pueden ocurrir sin evento 14'
FROM (SELECT Documento,
             SUM(CASE WHEN Evento = 2 THEN 1 ELSE 0 END) n2,
             SUM(CASE WHEN Evento = 14 THEN 1 ELSE 0 END) n14
      FROM dbo.tiempos_fact GROUP BY Documento) y;

INSERT INTO #dq
SELECT 'Consistencia','S09','Duplicados exactos de fila (todas las columnas)',
       COUNT(*),
       ISNULL(SUM(CASE WHEN n > 1 THEN n ELSE 0 END), 0),
       'Alta', N'0 filas duplicadas'
FROM (SELECT COUNT(*) n FROM dbo.tiempos_fact
      GROUP BY Document_Type, Documento, Entry_No, Evento, Linea_Servicio, After, Before,
               Change_Date, Change_Time, [User], Nombre_Evento) x;

INSERT INTO #dq
SELECT 'Consistencia','S10','Duplicados lógicos consecutivos: mismo documento, Evento, After y Before en entradas contiguas',
       (SELECT COUNT(*) - COUNT(DISTINCT Documento) FROM dbo.tiempos_fact),
       (SELECT COUNT(*) FROM (SELECT Documento, Entry_No, Evento, After, Before,
                                     LAG(Evento) OVER (PARTITION BY Documento ORDER BY Entry_No) ev_prev,
                                     LAG(After)  OVER (PARTITION BY Documento ORDER BY Entry_No) after_prev,
                                     LAG(Before) OVER (PARTITION BY Documento ORDER BY Entry_No) before_prev
                              FROM dbo.tiempos_fact) x
         WHERE ev_prev = Evento
           AND ISNULL(after_prev,'~') = ISNULL(After,'~')
           AND ISNULL(before_prev,'~') = ISNULL(Before,'~')),
       'Media',
       N'PSER_2232061 Entry 12-13 (Evento 14 TERMINADO<-AUTORIZAR repetido 17 s después); PSER_2247094 Entry 6-7 (Evento 4 recurso 1087990620 repetido 19 min 50 s después)';

INSERT INTO #dq
SELECT 'Consistencia','S11','Cronología: el timestamp combinado (Change_Date + hora de Change_Time) no retrocede según Entry_No',
       (SELECT COUNT(*) - COUNT(DISTINCT Documento) FROM dbo.tiempos_fact),
       (SELECT COUNT(*) FROM (SELECT DATEADD(day, DATEDIFF(day, CAST('1754-01-01' AS date), CAST(Change_Date AS date)), Change_Time) ts,
                                     LAG(DATEADD(day, DATEDIFF(day, CAST('1754-01-01' AS date), CAST(Change_Date AS date)), Change_Time))
                                         OVER (PARTITION BY Documento ORDER BY Entry_No) ts_prev
                              FROM dbo.tiempos_fact) x
         WHERE ts_prev IS NOT NULL AND ts < ts_prev),
       'Alta', N'0 retrocesos en 4733 transiciones';

/* ===========================================================================
   5. EXACTITUD  (¿los valores son correctos y plausibles?)
   =========================================================================== */
INSERT INTO #dq
SELECT 'Exactitud','A01','Evento 18: la fecha registrada en After coincide con Change_Date',
       COUNT(*),
       SUM(CASE WHEN ISNULL(TRY_CONVERT(date, After, 103), '1900-01-01') <> CAST(Change_Date AS date) THEN 1 ELSE 0 END),
       'Alta', N'476 de 476 coinciden'
FROM dbo.tiempos_fact WHERE Evento = 18;

INSERT INTO #dq
SELECT 'Exactitud','A02','Evento 19: la hora registrada en After coincide con la hora de Change_Time (tolerancia +/- 5 s)',
       COUNT(*),
       SUM(CASE WHEN x.t IS NULL
                  OR ABS(DATEDIFF(second, x.t, CAST(f.Change_Time AS time))) > 5 THEN 1 ELSE 0 END),
       'Alta',
       N'468 de 476 coinciden (diferencia entre -3 y 0 s); 8 filas tienen After adelantado ~1 hora (3599/3600 s) respecto a Change_Time: PSER_2216433, PSER_2219157, PSER_2225315, PSER_2230380, PSER_2230682, PSER_2239372, PSER_2240989, PSER_2244993 (ver E4)'
FROM dbo.tiempos_fact f
CROSS APPLY (SELECT TRY_CONVERT(time, REPLACE(REPLACE(REPLACE(f.After,'a. m.','AM'),'p. m.','PM'),' ','')) t) x
WHERE f.Evento = 19;

INSERT INTO #dq
SELECT 'Exactitud','A03','Change_Date dentro de un rango de fechas plausible (01/01/2024 .. hoy)',
       COUNT(*),
       SUM(CASE WHEN Change_Date < '2024-01-01' OR Change_Date > CAST(GETDATE() AS date) THEN 1 ELSE 0 END),
       'Media', N'Rango observado: 2024-01-02 a 2024-02-24; 0 fechas fuera de rango'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Exactitud','A04','Change_Time contiene una hora válida distinta de 00:00:00',
       COUNT(*),
       SUM(CASE WHEN CAST(Change_Time AS time) = '00:00:00' THEN 1 ELSE 0 END),
       'Media', N'Rango observado 06:54:29.960 a 18:03:05.310; 0 horas en cero'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Exactitud','A05','Evento 2 y 14: After distinto de Before (el evento representa un cambio real)',
       COUNT(*),
       SUM(CASE WHEN After = Before THEN 1 ELSE 0 END),
       'Media', N'0 eventos sin cambio de estado'
FROM dbo.tiempos_fact WHERE Evento IN (2,14);

/* ===========================================================================
   6. INTEGRIDAD  (¿el modelo protege la estructura y las relaciones?)
   =========================================================================== */
INSERT INTO #dq
SELECT 'Integridad','I01','Clave primaria definida en dbo.tiempos_fact',
       1,
       CASE WHEN EXISTS (SELECT 1 FROM sys.key_constraints
                         WHERE type = 'PK' AND parent_object_id = OBJECT_ID('dbo.tiempos_fact')) THEN 0 ELSE 1 END,
       'Alta', N'tiempos_fact es un HEAP: no tiene PRIMARY KEY';

INSERT INTO #dq
SELECT 'Integridad','I02','Clave primaria definida en Dim_Doc y Dim_Linea',
       2,
       2 - COUNT(DISTINCT kc.parent_object_id),
       'Alta', N'Dim_Doc: PK_tu_tabla_DocumentNo (DocumentNo); Dim_Linea: PK_tiempos_pser3 (Event_No)'
FROM sys.key_constraints kc
WHERE kc.type = 'PK'
  AND kc.parent_object_id IN (OBJECT_ID('dbo.Dim_Doc'), OBJECT_ID('dbo.Dim_Linea'));

INSERT INTO #dq
SELECT 'Integridad','I03','Claves foráneas definidas desde tiempos_fact hacia Dim_Doc y Dim_Linea',
       2,
       2 - COUNT(*),
       'Alta',
       N'0 FOREIGN KEY en toda la base. Relaciones lógicas existen (0 huérfanos) pero no están declaradas ni protegidas'
FROM sys.foreign_keys
WHERE parent_object_id = OBJECT_ID('dbo.tiempos_fact')
  AND referenced_object_id IN (OBJECT_ID('dbo.Dim_Doc'), OBJECT_ID('dbo.Dim_Linea'));

INSERT INTO #dq
SELECT 'Integridad','I04','Restricciones CHECK definidas en tiempos_fact',
       1,
       CASE WHEN EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.tiempos_fact')) THEN 0 ELSE 1 END,
       'Media', N'0 CHECK en la base (no se validan dominios de Evento, Linea_Servicio, Entry_No, After/Before)';

INSERT INTO #dq
SELECT 'Integridad','I05','Índice único sobre la clave candidata (Documento, Entry_No)',
       1,
       CASE WHEN EXISTS (
                SELECT 1 FROM sys.indexes i
                WHERE i.object_id = OBJECT_ID('dbo.tiempos_fact') AND i.is_unique = 1
                  AND (SELECT COUNT(*) FROM sys.index_columns ic
                       WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0) = 2
                  AND EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                              WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND c.name = 'Documento')
                  AND EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                              WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND c.name = 'Entry_No')
            ) THEN 0 ELSE 1 END,
       'Media', N'No existe restricción única (hoy hay 0 duplicados de Documento + Entry_No)';

INSERT INTO #dq
SELECT 'Integridad','I06','Filas huérfanas en tiempos_fact (Documento sin Dim_Doc o Evento sin Dim_Linea)',
       2 * COUNT(*),
       (SELECT COUNT(*) FROM dbo.tiempos_fact f WHERE NOT EXISTS (SELECT 1 FROM dbo.Dim_Doc d WHERE d.DocumentNo = f.Documento))
     + (SELECT COUNT(*) FROM dbo.tiempos_fact f WHERE NOT EXISTS (SELECT 1 FROM dbo.Dim_Linea l WHERE l.Event_No = f.Evento)),
       'Alta', N'0 filas huérfanas'
FROM dbo.tiempos_fact;

INSERT INTO #dq
SELECT 'Integridad','I07','Filas de Dim_Doc sin hechos asociados',
       COUNT(*),
       SUM(CASE WHEN f.Documento IS NULL THEN 1 ELSE 0 END),
       'Media', N'0 dimensiones sin hechos'
FROM dbo.Dim_Doc d
LEFT JOIN (SELECT DISTINCT Documento FROM dbo.tiempos_fact) f ON f.Documento = d.DocumentNo;

INSERT INTO #dq
SELECT 'Integridad','I08','Filas de Dim_Linea utilizadas por al menos un hecho',
       COUNT(*),
       SUM(CASE WHEN f.Evento IS NULL THEN 1 ELSE 0 END),
       'Informativa',
       (SELECT STRING_AGG(CAST(Event_No AS varchar(10)) + '=' + Name, ', ') WITHIN GROUP (ORDER BY Event_No)
          FROM dbo.Dim_Linea l WHERE NOT EXISTS (SELECT 1 FROM dbo.tiempos_fact f WHERE f.Evento = l.Event_No))
FROM dbo.Dim_Linea l
LEFT JOIN (SELECT DISTINCT Evento FROM dbo.tiempos_fact) f ON f.Evento = l.Event_No;

INSERT INTO #dq
SELECT 'Integridad','I09','Duplicados de la clave candidata (Documento, Entry_No)',
       COUNT(*),
       ISNULL(SUM(CASE WHEN n > 1 THEN n ELSE 0 END), 0),
       'Alta', N'0 duplicados'
FROM (SELECT COUNT(*) n FROM dbo.tiempos_fact GROUP BY Documento, Entry_No) x;

INSERT INTO #dq
SELECT 'Integridad','I10','Tipos de dato compatibles en la relación Documento (tiempos_fact) -> DocumentNo (Dim_Doc)',
       1,
       CASE WHEN EXISTS (
                SELECT 1 FROM sys.columns c1 JOIN sys.types t1 ON t1.user_type_id = c1.user_type_id
                JOIN sys.columns c2 JOIN sys.types t2 ON t2.user_type_id = c2.user_type_id
                  ON c2.object_id = OBJECT_ID('dbo.Dim_Doc') AND c2.name = 'DocumentNo'
                WHERE c1.object_id = OBJECT_ID('dbo.tiempos_fact') AND c1.name = 'Documento'
                  AND t1.name <> t2.name
            ) THEN 1 ELSE 0 END,
       'Baja',
       (SELECT CONCAT('tiempos_fact.Documento es ', t1.name, '(',
                      IIF(t1.name IN ('nvarchar','nchar'), c1.max_length / 2, c1.max_length),
                      ') y Dim_Doc.DocumentNo es ', t2.name, '(',
                      IIF(t2.name IN ('nvarchar','nchar'), c2.max_length / 2, c2.max_length),
                      '): hay conversión implícita por tipo y longitud')
          FROM sys.columns c1
          JOIN sys.types t1 ON t1.user_type_id = c1.user_type_id
          CROSS JOIN sys.columns c2
          JOIN sys.types t2 ON t2.user_type_id = c2.user_type_id
         WHERE c1.object_id = OBJECT_ID('dbo.tiempos_fact') AND c1.name = 'Documento'
           AND c2.object_id = OBJECT_ID('dbo.Dim_Doc') AND c2.name = 'DocumentNo');

/* ===========================================================================
   7. RESULTADOS
   =========================================================================== */
PRINT '=== 7.1 RESUMEN POR DIMENSIÓN ===';
SELECT Dimension,
       COUNT(*) AS reglas,
       SUM(CASE WHEN Hallazgos > 0 THEN 1 ELSE 0 END) AS reglas_con_hallazgos,
       SUM(Universo) AS universo,
       SUM(Hallazgos) AS hallazgos,
       CAST(100.0 * SUM(Universo - Hallazgos) / NULLIF(SUM(Universo), 0) AS decimal(5,2)) AS cumplimiento_ponderado_pct,
       MAX(CASE WHEN Hallazgos > 0 AND Severidad IN ('Alta','Media') THEN 1 ELSE 0 END) AS requiere_atencion
FROM #dq
GROUP BY Dimension
ORDER BY CASE Dimension WHEN 'Completitud' THEN 1 WHEN 'Conformidad' THEN 2 WHEN 'Consistencia' THEN 3
                        WHEN 'Exactitud' THEN 4 WHEN 'Integridad' THEN 5 END;

PRINT '=== 7.2 DETALLE POR REGLA ===';
SELECT Dimension, Codigo, Regla, Universo, Hallazgos,
       CAST(CASE WHEN Universo = 0 THEN 100.0 ELSE 100.0 * (Universo - Hallazgos) / Universo END AS decimal(5,2)) AS cumplimiento_pct,
       Severidad,
       CASE WHEN Hallazgos = 0 THEN 'OK'
            WHEN Severidad IN ('Alta','Media') THEN 'CON HALLAZGO'
            ELSE 'OBSERVACION' END AS estado,
       Evidencia
FROM #dq
ORDER BY CASE Dimension WHEN 'Completitud' THEN 1 WHEN 'Conformidad' THEN 2 WHEN 'Consistencia' THEN 3
                        WHEN 'Exactitud' THEN 4 WHEN 'Integridad' THEN 5 END,
         Codigo;

PRINT '=== 7.3 REGLAS CON HALLAZGOS ===';
SELECT Dimension, Codigo, Regla, Hallazgos, Severidad, Evidencia
FROM #dq
WHERE Hallazgos > 0
ORDER BY CASE Severidad WHEN 'Alta' THEN 1 WHEN 'Media' THEN 2 WHEN 'Baja' THEN 3 ELSE 4 END, Dimension, Codigo;

/* ===========================================================================
   8. EVIDENCIA DETALLADA (filas que originan los hallazgos)
   =========================================================================== */
PRINT '=== E1. DOCUMENTOS SIN EVENTO 1 / QUE INICIAN EN ENTRY_NO > 1 ===';
SELECT Documento, COUNT(*) AS filas, MIN(Entry_No) AS min_entry, MAX(Entry_No) AS max_entry,
       SUM(CASE WHEN Evento = 1 THEN 1 ELSE 0 END) AS eventos_order_created
FROM dbo.tiempos_fact
GROUP BY Documento
HAVING MIN(Entry_No) > 1 OR SUM(CASE WHEN Evento = 1 THEN 1 ELSE 0 END) = 0
ORDER BY Documento;

PRINT '=== E1b. COBERTURA DE EVENTOS POR DOCUMENTO (solo documentos con algún evento faltante) ===';
WITH d AS (
    SELECT Documento, COUNT(*) AS filas, MIN(Entry_No) AS min_entry, MAX(Entry_No) AS max_entry,
           SUM(CASE WHEN Evento = 1 THEN 1 ELSE 0 END) AS n1,
           SUM(CASE WHEN Evento = 4 THEN 1 ELSE 0 END) AS n4,
           SUM(CASE WHEN Evento = 18 THEN 1 ELSE 0 END) AS n18,
           SUM(CASE WHEN Evento = 19 THEN 1 ELSE 0 END) AS n19
    FROM dbo.tiempos_fact GROUP BY Documento
)
SELECT Documento, filas, min_entry, max_entry, n1, n4, n18, n19,
       CASE WHEN n1 = 0 THEN 'Sí' ELSE 'No' END AS sin_evento_1,
       CASE WHEN n4 = 0 THEN 'Sí' ELSE 'No' END AS sin_evento_4,
       CASE WHEN n18 = 0 AND n19 = 0 THEN 'Sí' ELSE 'No' END AS sin_par_18_19
FROM d
WHERE n1 = 0 OR n4 = 0 OR n18 = 0 OR n19 = 0
ORDER BY Documento;

PRINT '=== E2. EVENTO 14 CON AFTER/BEFORE NULOS ===';
SELECT Documento, Entry_No, Evento, After, Before, Change_Date, Change_Time, [User]
FROM dbo.tiempos_fact
WHERE Evento = 14 AND (After IS NULL OR Before IS NULL)
ORDER BY Documento, Entry_No;

PRINT '=== E3. CADENA DE ESTADOS EVENTO 2: QUIEBRES / EVENTOS SIN CAMBIO EFECTIVO ===';
SELECT Documento, Entry_No AS entry_actual, Before AS before_actual, After AS after_actual,
       prev_entry, prev_after,
       CASE WHEN After = prev_after THEN 'Sí' ELSE 'No' END AS after_igual_al_anterior,
       CONVERT(varchar(10), Change_Date, 23) AS change_date, CAST(Change_Time AS time) AS hora, [User]
FROM (SELECT Documento, Entry_No, Before, After, Change_Date, Change_Time, [User],
             LAG(After)     OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_after,
             LAG(Entry_No)  OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_entry,
             ROW_NUMBER()   OVER (PARTITION BY Documento ORDER BY Entry_No) AS rn
      FROM dbo.tiempos_fact WHERE Evento = 2) x
WHERE rn > 1 AND (ISNULL(prev_after,'~') <> ISNULL(Before,'~') OR After = prev_after)
ORDER BY Documento, Entry_No;

PRINT '=== E3b. CADENA EVENTO 14: QUIEBRES ===';
SELECT Documento, Entry_No, Before, prev_after, After
FROM (SELECT Documento, Entry_No, Before, After,
             LAG(After) OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_after,
             ROW_NUMBER() OVER (PARTITION BY Documento ORDER BY Entry_No) AS rn
      FROM dbo.tiempos_fact WHERE Evento = 14) x
WHERE rn > 1 AND (prev_after IS NULL OR Before IS NULL OR prev_after <> Before)
ORDER BY Documento, Entry_No;

PRINT '=== E4. EVENTO 19 CON AFTER ADELANTADO RESPECTO A CHANGE_TIME (> 5 s) ===';
SELECT f.Documento, f.Entry_No, f.After AS hora_en_after, CAST(f.Change_Time AS time) AS hora_change_time,
       DATEDIFF(second, CAST(f.Change_Time AS time), x.t) AS after_adelantado_seg,
       CONVERT(varchar(10), f.Change_Date, 23) AS change_date, f.[User]
FROM dbo.tiempos_fact f
CROSS APPLY (SELECT TRY_CONVERT(time, REPLACE(REPLACE(REPLACE(f.After,'a. m.','AM'),'p. m.','PM'),' ','')) t) x
WHERE f.Evento = 19
  AND (x.t IS NULL OR ABS(DATEDIFF(second, CAST(f.Change_Time AS time), x.t)) > 5)
ORDER BY f.Documento;

PRINT '=== E5. DUPLICADOS LOGICOS CONSECUTIVOS ===';
WITH x AS (
    SELECT Documento, Entry_No, Evento, After, Before, Change_Date, Change_Time,
           DATEADD(day, DATEDIFF(day, CAST('1754-01-01' AS date), CAST(Change_Date AS date)), Change_Time) AS ts,
           LAG(Entry_No) OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_entry,
           LAG(Evento)   OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_evento,
           LAG(After)    OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_after,
           LAG(Before)   OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_before,
           LAG(DATEADD(day, DATEDIFF(day, CAST('1754-01-01' AS date), CAST(Change_Date AS date)), Change_Time))
               OVER (PARTITION BY Documento ORDER BY Entry_No) AS prev_ts
    FROM dbo.tiempos_fact
)
SELECT Documento, prev_entry, prev_evento, prev_after, prev_before,
       Entry_No AS entry_actual, Evento, After, Before,
       CONVERT(varchar(10), Change_Date, 23) AS change_date, CAST(Change_Time AS time) AS hora,
       DATEDIFF(second, prev_ts, ts) AS segundos_desde_anterior
FROM x
WHERE prev_evento = Evento
  AND ISNULL(prev_after,'~')  = ISNULL(After,'~')
  AND ISNULL(prev_before,'~') = ISNULL(Before,'~')
ORDER BY Documento, Entry_No;

PRINT '=== E6. EVENTO 19 EN FORMATO 24 HORAS (SIN a. m. / p. m.) ===';
SELECT f.Documento, f.Entry_No, f.After AS after_original,
       CONVERT(char(8), x.t, 108) AS after_normalizado_24h,
       CAST(f.Change_Time AS time) AS hora_change_time,
       DATEDIFF(second, CAST(f.Change_Time AS time), x.t) AS after_adelantado_seg
FROM dbo.tiempos_fact f
CROSS APPLY (SELECT TRY_CONVERT(time, REPLACE(REPLACE(REPLACE(f.After,'a. m.','AM'),'p. m.','PM'),' ','')) t) x
WHERE f.Evento = 19 AND f.After NOT LIKE '%a. m.' AND f.After NOT LIKE '%p. m.'
ORDER BY f.Documento;

PRINT '=== E7. DOCUMENTOS CON CONTEO DISTINTO DE EVENTO 2 vs EVENTO 14 ===';
SELECT Documento, n2, n14, n2 - n14 AS diferencia
FROM (SELECT Documento,
             SUM(CASE WHEN Evento = 2 THEN 1 ELSE 0 END) n2,
             SUM(CASE WHEN Evento = 14 THEN 1 ELSE 0 END) n14
      FROM dbo.tiempos_fact GROUP BY Documento) x
WHERE n2 <> n14
ORDER BY diferencia, Documento;

PRINT '=== E8. DIM_LINEA SIN USO ===';
SELECT l.Event_No, l.Name
FROM dbo.Dim_Linea l
WHERE NOT EXISTS (SELECT 1 FROM dbo.tiempos_fact f WHERE f.Evento = l.Event_No)
ORDER BY l.Event_No;

PRINT '=== E9. OBSERVACION: TIMESTAMPS COMPARTIDOS (mismo Documento, Change_Date y Change_Time) ===';
SELECT e1, e2, COUNT(*) AS grupos
FROM (SELECT f1.Evento AS e1, f2.Evento AS e2
      FROM (SELECT Documento, Change_Date, Change_Time FROM dbo.tiempos_fact
            GROUP BY Documento, Change_Date, Change_Time HAVING COUNT(*) = 2) d
      JOIN dbo.tiempos_fact f1 ON f1.Documento = d.Documento AND f1.Change_Date = d.Change_Date AND f1.Change_Time = d.Change_Time
      JOIN dbo.tiempos_fact f2 ON f2.Documento = d.Documento AND f2.Change_Date = d.Change_Date AND f2.Change_Time = d.Change_Time
                               AND f2.Entry_No > f1.Entry_No) y
GROUP BY e1, e2
ORDER BY grupos DESC;
/* Interpretación: 425 grupos de 2 filas con el mismo timestamp; en todos los casos
   son eventos distintos (403 pares 18->19 y 22 pares 2->14), no filas duplicadas. */

PRINT '=== E10. PATRON DE NULOS POR EVENTO ===';
SELECT Evento, COUNT(*) AS filas,
       SUM(CASE WHEN After IS NULL THEN 1 ELSE 0 END) AS after_nulos,
       SUM(CASE WHEN Before IS NULL THEN 1 ELSE 0 END) AS before_nulos
FROM dbo.tiempos_fact
GROUP BY Evento
ORDER BY Evento;
GO
