/* ============================================================================
   PROPUESTA DE REMEDIACIÓN - CALIDAD DE DATOS P2
   ============================================================================
   IMPORTANTE:
     - Este script NO fue ejecutado sobre P2.
     - El bloque principal corre dentro de una transacción y termina con
       ROLLBACK para que se pueda revisar el resultado sin persistir cambios.
     - Cambiar ROLLBACK por COMMIT solo después de:
         1) tomar un respaldo verificado de P2,
         2) probar en un entorno de pruebas,
         3) validar con negocio las decisiones de los bloques manuales.
     - Las correcciones que dependen de negocio (8 horas del Evento 19,
       NULL de PSER_2216291, transiciones sin cambio efectivo, duplicados y
       entradas iniciales faltantes) NO se aplican automáticamente: están
       documentadas en el BLOQUE 2 como plantillas comentadas.

   Orden recomendado:
     Fase 1 (respaldo y pruebas)
     Fase 2 (bloque principal): normalización de formato y endurecimiento
            estructural (PK, FK, CHECK, tipos).
     Fase 3 (bloque manual): datos que requieren aprobación de negocio.
     Fase 4 (opcional): CHECK de nulabilidad por Evento cuando los NULL de
            PSER_2216291 estén resueltos.
   ============================================================================ */

USE P2;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=== REMEDIACION PROPUESTA: INICIO (todo se revierte al final) ===';

BEGIN TRY
    BEGIN TRANSACTION;

    /* ------------------------------------------------------------------------
       1. Evento 19: normalizar After a formato canónico HH:mm:ss (24 horas).
          Corrige la mezcla de formatos (F07). No altera la hora representada:
          los 8 registros con desfase de 1 hora siguen requiriendo decisión
          de negocio (ver BLOQUE 2, B1).
       ------------------------------------------------------------------------ */
    UPDATE f
       SET After = CONVERT(char(8), x.t, 108)
      FROM dbo.tiempos_fact AS f
      CROSS APPLY (
          SELECT TRY_CONVERT(time,
                     REPLACE(REPLACE(REPLACE(f.After, 'a. m.', 'AM'), 'p. m.', 'PM'), ' ', '')
                 ) AS t
      ) AS x
     WHERE f.Evento = 19
       AND x.t IS NOT NULL
       AND f.After <> CONVERT(char(8), x.t, 108);

    PRINT CONCAT('Evento 19 normalizado a HH:mm:ss. Filas actualizadas: ', @@ROWCOUNT);

    /* ------------------------------------------------------------------------
       2. Change_Time: datetime2(7) con fecha centinela 1754-01-01 -> time(7).
          Es un cambio de tipo sin pérdida de información: la fecha era
          constante en las 5.222 filas y solo la hora es válida.
       ------------------------------------------------------------------------ */
    ALTER TABLE dbo.tiempos_fact
        ALTER COLUMN Change_Time time(7) NOT NULL;

    PRINT 'Change_Time convertido a time(7) NOT NULL.';

    /* ------------------------------------------------------------------------
       3. Documento: nvarchar(50) -> varchar(100), alineado con
          Dim_Doc.DocumentNo varchar(100). Habilita la FK y evita la conversión
          implícita en la relación (I10). Los valores actuales son ASCII.
       ------------------------------------------------------------------------ */
    ALTER TABLE dbo.tiempos_fact
        ALTER COLUMN Documento varchar(100) NOT NULL;

    PRINT 'Documento convertido a varchar(100) NOT NULL.';

    /* ------------------------------------------------------------------------
       4. Clave primaria natural (Documento, Entry_No).
          Hoy: 0 duplicados de (Documento, Entry_No) y 0 de
          (Documento, Entry_No, Evento). Si negocio confirma que una misma
          Entry_No puede tener varios eventos, usar (Documento, Entry_No, Evento).
          Cubre también el índice único faltante (I01, I05).
       ------------------------------------------------------------------------ */
    ALTER TABLE dbo.tiempos_fact
        ADD CONSTRAINT PK_tiempos_fact PRIMARY KEY CLUSTERED (Documento, Entry_No);

    PRINT 'PK_tiempos_fact creada.';

    /* ------------------------------------------------------------------------
       5. Claves foráneas lógicas (I03). Hoy no existen huérfanos.
       ------------------------------------------------------------------------ */
    ALTER TABLE dbo.tiempos_fact WITH CHECK
        ADD CONSTRAINT FK_tiempos_fact_Dim_Doc
        FOREIGN KEY (Documento) REFERENCES dbo.Dim_Doc (DocumentNo);

    ALTER TABLE dbo.tiempos_fact WITH CHECK
        ADD CONSTRAINT FK_tiempos_fact_Dim_Linea
        FOREIGN KEY (Evento) REFERENCES dbo.Dim_Linea (Event_No);

    PRINT 'FK_tiempos_fact_Dim_Doc y FK_tiempos_fact_Dim_Linea creadas.';

    /* ------------------------------------------------------------------------
       6. Restricciones CHECK para dominios cerrados (I04).
          Se omiten las restricciones de nulabilidad de After/Before porque
          PSER_2216291 Entry 13 y 15 siguen teniendo NULL (ver Fase 4).
       ------------------------------------------------------------------------ */
    ALTER TABLE dbo.tiempos_fact WITH CHECK
        ADD CONSTRAINT CK_tiempos_fact_Linea_Servicio
        CHECK (Linea_Servicio IN (0, 10000));

    ALTER TABLE dbo.tiempos_fact WITH CHECK
        ADD CONSTRAINT CK_tiempos_fact_Document_Type
        CHECK (Document_Type = 1);

    PRINT 'CHECK de Linea_Servicio y Document_Type creados.';

    /* ------------------------------------------------------------------------
       7. Verificación dentro de la transacción (antes del ROLLBACK).
       ------------------------------------------------------------------------ */
    SELECT
        (SELECT COUNT(*) FROM dbo.tiempos_fact) AS filas,
        (SELECT COUNT(*) FROM dbo.tiempos_fact
          WHERE Evento = 19
            AND After NOT LIKE '[0-2][0-9]:[0-5][0-9]:[0-5][0-9]') AS evento19_no_hhmmss,
        (SELECT COUNT(*) FROM sys.key_constraints
          WHERE parent_object_id = OBJECT_ID('dbo.tiempos_fact') AND type = 'PK') AS pk_fact,
        (SELECT COUNT(*) FROM sys.foreign_keys
          WHERE parent_object_id = OBJECT_ID('dbo.tiempos_fact')) AS fk_fact,
        (SELECT COUNT(*) FROM sys.check_constraints
          WHERE parent_object_id = OBJECT_ID('dbo.tiempos_fact')) AS check_fact;

    /* ------------------------------------------------------------------------
       8. Por defecto NO se persiste nada.
          Reemplazar ROLLBACK TRANSACTION por COMMIT TRANSACTION solo tras
          revisar el resultado, el respaldo y la aprobación de negocio.
       ------------------------------------------------------------------------ */
    ROLLBACK TRANSACTION;
    PRINT '=== REMEDIACION PROPUESTA: ROLLBACK REALIZADO (sin cambios persistidos) ===';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    PRINT '=== REMEDIACION PROPUESTA: ERROR, SE REVIRTIO LA TRANSACCION ===';
    THROW;
END CATCH;
GO

/* ============================================================================
   BLOQUE 2 - CORRECCIONES QUE REQUIEREN DECISION DE NEGOCIO (NO EJECUTAR
   SIN APROBACION). Todo está comentado.
   ============================================================================

   B1. Evento 19: 8 filas con After adelantado 1 hora respecto de Change_Time.
       Todas son Entry_No = 3 (hora de respuesta inicial). Validar si la fuente
       correcta es Change_Time o el reloj que originó After.
       Si negocio confirma que After debe seguir a Change_Time:

       UPDATE f
          SET After = CONVERT(char(8), CAST(f.Change_Time AS time), 108)
         FROM dbo.tiempos_fact AS f
        WHERE f.Evento = 19
          AND f.Entry_No = 3
          AND f.Documento IN (
              'PSER_2216433', 'PSER_2219157', 'PSER_2225315', 'PSER_2230380',
              'PSER_2230682', 'PSER_2239372', 'PSER_2240989', 'PSER_2244993'
          );
       -- Luego de esto, A02 debería pasar de 468/476 a 476/476.

   B2. PSER_2216291 (Evento 14, NULL):
         Entry 13: After NULL     (Before = PSER_ASIG)
         Entry 15: Before NULL    (After  = TERMINADO)
       Recuperar los estados reales desde el sistema origen o el respaldo.
       Plantilla (reemplazar los valores entre << >>):
       UPDATE dbo.tiempos_fact
          SET After = '<<estado aprobado>>'
        WHERE Documento = 'PSER_2216291' AND Entry_No = 13 AND Evento = 14;
       UPDATE dbo.tiempos_fact
          SET Before = '<<estado aprobado>>'
        WHERE Documento = 'PSER_2216291' AND Entry_No = 15 AND Evento = 14;

   B3. Evento 2: 20 transiciones sin cambio efectivo (After = After anterior y
       Before inconsistente) en 16 documentos. Confirmar si son doble captura
       o eventos legítimos:
         - Si son doble captura: depurar/eliminar la fila sobrante (idealmente
           con una marca de auditoría, no borrado físico).
         - Si son legítimos: corregir Before al After anterior y documentar que
           el Evento 2 también registra confirmaciones sin cambio de estado.
       Los 20 registros se listan en la sección E3 de evaluacion_calidad_P2.sql.

   B4. PSER_2232061 Entry 13: Evento 14 TERMINADO <- AUTORIZAR, idéntico a
       Entry 12 y 17 segundos posterior; además rompe la cadena (el After
       anterior es TERMINADO y no AUTORIZAR). Si negocio confirma duplicado,
       depurar Entry 13 (deja un hueco en Entry_No; decidir si se renumera o
       se documenta).

   B5. PSER_2247094 Entries 6-7: Evento 4 con el mismo recurso 1087990620
       19 min 50 s después. Confirmar si la segunda asignación es un evento
       real; si no, depurar.
   ============================================================================ */

/* ============================================================================
   FASE 4 (OPCIONAL) - DESPUES DE RESOLVER B2
   CHECK de nulabilidad por Evento. Revisar si negocio usará en el futuro los
   eventos 3, 5, 10 y 15 de Dim_Linea; si sí, ampliar la condición.
   ============================================================================

   ALTER TABLE dbo.tiempos_fact WITH CHECK
       ADD CONSTRAINT CK_tiempos_fact_After_Before
       CHECK (
           (Evento = 1                 AND After IS NULL     AND Before IS NULL) OR
           (Evento IN (2, 14)          AND After IS NOT NULL AND Before IS NOT NULL) OR
           (Evento = 4                 AND After IS NOT NULL AND Before IS NULL) OR
           (Evento IN (18, 19)         AND After IS NOT NULL AND Before IS NULL)
       );
   ============================================================================ */
