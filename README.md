# Calidad de datos P2 · Modelo dimensional · Informe interactivo

Evaluación de calidad de datos de la base **P2** (SQL Server), construcción de un
**modelo dimensional en estrella** (`P2_DW`) y una **app Streamlit** de consumo de
solo lectura.

> **Principio:** `P2` es la fuente y **nunca se modifica**. La evaluación y la carga
> son de solo lectura; el consumo usa un usuario con permisos de lectura únicamente.

## Arquitectura

```
P2 (fuente) ──lee──► modelo_dimensional_P2.sql ──crea/pobla──► P2_DW (estrella + vistas)
   │                                                              │
   └──evalúa──► evaluacion_calidad_P2.sql ──► salida / remediación / PDF
                                                                  ▼
                                       p2_consumo (solo lectura) ──► informe_streamlit_P2.py
```

Detalle visual en `arquitectura_solucion.png` y `esquema_estrella_P2_DW.png`.

## Contenido

| Archivo | Descripción |
|---|---|
| `evaluacion_calidad_P2.sql` | Evaluación de solo lectura: 47 reglas en 5 dimensiones. |
| `salida_evaluacion_P2.txt` | Salida de la ejecución real (evidencias E1–E10). |
| `remediacion_propuesta_P2.sql` | Propuesta de corrección (transacción con `ROLLBACK`, no ejecutada). |
| `modelo_dimensional_P2.sql` | Crea `P2_DW` (estrella), vistas y usuario de consumo. |
| `Informe_Calidad_Datos_P2.pdf` | Informe completo de hallazgos y plan. |
| `Informe_Calidad_P2_Resumen.pdf` | Versión corta (5 páginas) para presentación. |
| `arquitectura_solucion.png` | Diagrama de arquitectura. |
| `esquema_estrella_P2_DW.png` | Diagrama ER del modelo. |
| `arquitectura_y_esquema_P2.md` | Esquema de tablas (columna, tipo, claves) de `P2` y `P2_DW`. |
| `informe_streamlit_P2.py` | App Streamlit de consumo (Resumen, Documentos, Explorador, Calidad). |
| `tiempos_pser.xlsx` | Datos fuente originales. |

## Resultados clave

- **5.222 eventos**, 489 documentos, 13 usuarios.
- **47 reglas:** 29 conformes, 18 con hallazgo (5 Alta, 7 Media, 2 Baja, 4 Informativa).
- Cumplimiento global ponderado **96,84 %**; Conformidad **86,84 %** (fecha centinela
  `1754-01-01` en `Change_Time`).

## Cómo ejecutar

1. **Modelo dimensional** (crea `P2_DW` y el usuario de consumo):
   ```
   sqlcmd -S localhost -E -C -d master -f 65001 -i modelo_dimensional_P2.sql
   ```
2. **Credenciales:** copia `credenciales_consumo_P2.example.txt` como
   `credenciales_consumo_P2.txt` y pon la contraseña real (ese archivo no se versiona).
3. **App Streamlit:**
   ```
   streamlit run informe_streamlit_P2.py
   ```
   Abre `http://localhost:8501`.

## Seguridad

- El usuario de consumo `p2_consumo` tiene rol `db_datareader` y `DENY INSERT/UPDATE/DELETE`.
- El archivo de credenciales real está en `.gitignore`; solo se versiona la plantilla.