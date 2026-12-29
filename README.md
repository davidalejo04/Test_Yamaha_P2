<div align="center">

# 📊 Test Yamaha P2

### Evaluación de calidad de datos · Modelo dimensional · Informe interactivo

De la base fuente **P2** a un modelo en estrella **P2_DW** y una app **Streamlit** de consumo.

[![SQL Server](https://img.shields.io/badge/SQL%20Server-2025%20Express-CC2927?logo=microsoftsqlserver&logoColor=white)](#)
[![Python](https://img.shields.io/badge/Python-3.14-3776AB?logo=python&logoColor=white)](#)
[![Streamlit](https://img.shields.io/badge/Streamlit-1.58-FF4B4B?logo=streamlit&logoColor=white)](#)
[![Solo lectura](https://img.shields.io/badge/enfoque-solo%20lectura-0E7C86)](#)
[![Eventos](https://img.shields.io/badge/eventos-5.222-13315C)](#)

</div>

---

## ✨ ¿Qué es?

Una solución completa de **calidad de datos** sobre la base `P2` (SQL Server):

1. 🔍 **Evalúa** 47 reglas en 5 dimensiones, sin tocar los datos.
2. 🧱 **Construye** un modelo dimensional en estrella (`P2_DW`) con vistas de consumo.
3. 📈 **Presenta** los hallazgos en un informe PDF y una app Streamlit interactiva.
4. 🔒 **Consume** con un usuario de **solo lectura**.

> 💡 **Principio rector:** `P2` es la fuente y **nunca se modifica**. La evaluación y la carga
> son de solo lectura; el consumo usa permisos de lectura únicamente.

---

## 🗺️ Arquitectura

```text
P2 (fuente) ──lee──► modelo_dimensional_P2.sql ──crea/pobla──► P2_DW (estrella + vistas)
   │                                                              │
   └──evalúa──► evaluacion_calidad_P2.sql ──► salida / remediación / PDF
                                                                  ▼
                                       p2_consumo (solo lectura) ──► informe_streamlit_P2.py
```

🖼️ Diagramas: [`arquitectura_solucion.png`](arquitectura_solucion.png) ·
[`esquema_estrella_P2_DW.png`](esquema_estrella_P2_DW.png)

---

## 🎯 Resultados clave

| 📦 Volumen | 🧪 Reglas | ✅ Conformes | ⚠️ Con hallazgo | 🌐 Cumplimiento global |
|:--:|:--:|:--:|:--:|:--:|
| **5.222** eventos | **47** | **29** | **18** | **96,84 %** |
| 489 documentos · 13 usuarios | 5 dimensiones | — | 5 Alta · 7 Media · 2 Baja · 4 Info | ponderado |

### Las 5 dimensiones

| Dimensión | Reglas | Con hallazgo | Cumplimiento |
|---|:--:|:--:|--:|
| 🧩 Completitud | 9 | 5 | 99,93 % |
| 📐 Conformidad | 12 | 2 | **86,84 %** ⬅️ |
| 🔗 Consistencia | 11 | 4 | 99,84 % |
| 🎯 Exactitud | 5 | 1 | 99,95 % |
| 🛡️ Integridad | 10 | 6 | 99,94 % |

> 📐 El **86,84 %** de Conformidad se explica por la fecha centinela `1754-01-01` en
> `Change_Time` (5.222 filas). Es un problema de **diseño de tipo**, no de captura.

---

## 📁 Estructura del repositorio

| | Archivo | Descripción |
|---|---|---|
| 🔍 | [`evaluacion_calidad_P2.sql`](evaluacion_calidad_P2.sql) | Evaluación de solo lectura: 47 reglas, 5 dimensiones. |
| 📄 | [`salida_evaluacion_P2.txt`](salida_evaluacion_P2.txt) | Salida de la ejecución real (evidencias E1–E10). |
| 🛠️ | [`remediacion_propuesta_P2.sql`](remediacion_propuesta_P2.sql) | Propuesta de corrección (transacción con `ROLLBACK`, no ejecutada). |
| 🧱 | [`modelo_dimensional_P2.sql`](modelo_dimensional_P2.sql) | Crea `P2_DW` (estrella), vistas y usuario de consumo. |
| 📕 | [`Informe_Calidad_Datos_P2.pdf`](Informe_Calidad_Datos_P2.pdf) | Informe completo de hallazgos y plan. |
| 📙 | [`Informe_Calidad_P2_Resumen.pdf`](Informe_Calidad_P2_Resumen.pdf) | Versión corta (5 páginas) para presentación. |
| 🖼️ | [`arquitectura_solucion.png`](arquitectura_solucion.png) | Diagrama de arquitectura. |
| 🖼️ | [`esquema_estrella_P2_DW.png`](esquema_estrella_P2_DW.png) | Diagrama ER del modelo en estrella. |
| 🗂️ | [`arquitectura_y_esquema_P2.md`](arquitectura_y_esquema_P2.md) | Esquema de tablas (columna, tipo, claves) de `P2` y `P2_DW`. |
| 📈 | [`informe_streamlit_P2.py`](informe_streamlit_P2.py) | App Streamlit: Resumen · Documentos · Explorador · Calidad. |
| 📊 | [`tiempos_pser.xlsx`](tiempos_pser.xlsx) | Datos fuente originales. |

---

## 🚀 Cómo ejecutar

### 1 · Crear el modelo dimensional

Crea `P2_DW`, las vistas y el usuario de consumo (no modifica `P2`):

```bash
sqlcmd -S localhost -E -C -d master -f 65001 -i modelo_dimensional_P2.sql
```

### 2 · Configurar credenciales

Copia la plantilla y coloca la contraseña real (ese archivo **no se versiona**):

```bash
copy credenciales_consumo_P2.example.txt credenciales_consumo_P2.txt
```

### 3 · Levantar la app Streamlit

```bash
streamlit run informe_streamlit_P2.py
```

🌐 Abre **http://localhost:8501**

<details>
<summary>🔧 Requisitos</summary>

- SQL Server (instancia `MONCHS`) con las bases `P2` y `P2_DW`.
- Python 3.14 con `streamlit`, `pandas`, `plotly`, `pyodbc`, `sqlalchemy`.
- ODBC Driver 17 for SQL Server.

</details>

---

## 🔒 Seguridad

- 👤 Usuario de consumo **`p2_consumo`**: rol `db_datareader` + `DENY INSERT/UPDATE/DELETE`.
- 🚫 El archivo de credenciales real está en [`.gitignore`](.gitignore); solo se versiona la
  [plantilla](credenciales_consumo_P2.example.txt).
- 📖 Toda la evaluación y el consumo son de **solo lectura**; `P2` permanece intacta.

---

<div align="center">

📊 **Test Yamaha P2** · calidad de datos de extremo a extremo
<br/>
<sub>Evaluación → Modelo dimensional → Informe interactivo · solo lectura</sub>

</div>