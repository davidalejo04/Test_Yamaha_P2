# Arquitectura y esquema de tablas · Solución P2

> Fuente `P2` (SQL Server · instancia `MONCHS`) → modelo dimensional `P2_DW` → app Streamlit de solo lectura. **`P2` nunca se modifica.**

## 1. Diagrama de arquitectura

![Arquitectura de la solución](arquitectura_solucion.png)

Flujo: `P2` → `modelo_dimensional_P2.sql` (carga) → `P2_DW` → usuario `p2_consumo` (solo lectura) → `informe_streamlit_P2.py`. En paralelo, `evaluacion_calidad_P2.sql` evalúa `P2` y genera la salida, la propuesta de remediación y el informe PDF.

## 2. Esquema en estrella (modelo `P2_DW`)

![Esquema en estrella P2_DW](esquema_estrella_P2_DW.png)

## 3. Base fuente `P2`

### `tiempos_fact`  ·  5.222 filas
_Tabla de hechos fuente (HEAP, sin PK/FK). Una fila por entrada de evento._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `Document_Type` | tinyint | No |  | — |
| `Documento` | nvarchar(50) | No |  | — |
| `Entry_No` | tinyint | No |  | — |
| `Evento` | tinyint | No |  | — |
| `Linea_Servicio` | smallint | No |  | — |
| `After` | nvarchar(50) | Sí |  | — |
| `Before` | nvarchar(50) | Sí |  | — |
| `Change_Date` | datetime2(7) | No |  | — |
| `Change_Time` | datetime2(7) | No |  | — |
| `User` | nvarchar(50) | No |  | — |
| `Nombre_Evento` | nvarchar(50) | No |  | — |

### `Dim_Doc`  ·  489 filas
_Catálogo de documentos. PK: DocumentNo._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `Document` | nvarchar(50) | No |  | — |
| `No` | int | No |  | — |
| `DocumentNo` | varchar(100) | No |  | PK |

### `Dim_Linea`  ·  10 filas
_Catálogo de eventos. PK: Event_No._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `Event_No` | tinyint | No |  | PK |
| `Name` | nvarchar(50) | No |  | — |

> Nota: en `P2`, `tiempos_fact` no tiene PK ni FK declaradas; las relaciones con `Dim_Doc(DocumentNo)` y `Dim_Linea(Event_No)` son lógicas. `Change_Time` usa la fecha centinela `1754-01-01` (ver informe de calidad).

## 4. Modelo dimensional `P2_DW`

### Dimensiones

### `Dim_Documento`  ·  489 filas
_Dimensión de documentos (SK: DocumentoKey)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `DocumentoKey` | int | No | Sí | PK |
| `DocumentNo` | varchar(100) | No |  | UQ |
| `Document` | nvarchar(50) | Sí |  | — |
| `No` | int | Sí |  | — |
| `Document_Type` | tinyint | Sí |  | — |

### `Dim_Evento`  ·  10 filas
_Dimensión de eventos / catálogo (SK: EventoKey)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `EventoKey` | int | No | Sí | PK |
| `Event_No` | tinyint | No |  | UQ |
| `Name` | nvarchar(50) | Sí |  | — |
| `Es_Cambio_Estado` | bit | No |  | — |

### `Dim_Usuario`  ·  13 filas
_Dimensión de usuarios (SK: UsuarioKey)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `UsuarioKey` | int | No | Sí | PK |
| `Usuario` | nvarchar(50) | No |  | UQ |

### `Dim_LineaServicio`  ·  2 filas
_Dimensión de línea de servicio (SK: LineaServicioKey)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `LineaServicioKey` | int | No | Sí | PK |
| `Linea_Servicio` | smallint | No |  | UQ |
| `Descripcion` | nvarchar(50) | Sí |  | — |

### `Dim_Fecha`  ·  366 filas
_Dimensión de fecha / calendario 2024 (SK: FechaKey = AAAAMMDD)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `FechaKey` | int | No |  | PK |
| `Fecha` | date | No |  | UQ |
| `Anio` | smallint | No |  | — |
| `Trimestre` | tinyint | No |  | — |
| `Mes` | tinyint | No |  | — |
| `NombreMes` | nvarchar(15) | No |  | — |
| `Dia` | tinyint | No |  | — |
| `DiaSemana` | tinyint | No |  | — |
| `NombreDia` | nvarchar(15) | No |  | — |
| `EsFinSemana` | bit | No |  | — |

### `Dim_Hora`  ·  24 filas
_Dimensión de hora del día 0–23 (SK: HoraKey)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `HoraKey` | tinyint | No |  | PK |
| `Hora` | tinyint | No |  | UQ |
| `Franja` | nvarchar(20) | No |  | — |

### Tabla de hechos

### `Fact_Evento`  ·  5.222 filas
_Tabla de hechos. Grano: una fila por entrada de evento (Documento + Entry_No)._

| Columna | Tipo | Nulo | Identity | Clave |
|---|---|:--:|:--:|---|
| `FactEventoKey` | bigint | No | Sí | PK |
| `DocumentoKey` | int | No |  | UQ, FK |
| `Entry_No` | tinyint | No |  | UQ |
| `EventoKey` | int | No |  | FK |
| `UsuarioKey` | int | No |  | FK |
| `FechaKey` | int | No |  | FK |
| `HoraKey` | tinyint | No |  | FK |
| `LineaServicioKey` | int | No |  | FK |
| `Change_Time` | time(7) | No |  | — |
| `After` | nvarchar(50) | Sí |  | — |
| `Before` | nvarchar(50) | Sí |  | — |
| `After_Hora` | time(7) | Sí |  | — |
| `After_Fecha` | date | Sí |  | — |
| `Es_Primer_Evento` | bit | No |  | — |
| `Segundos_Desde_Anterior` | int | Sí |  | — |

**Claves foráneas:**
- `FK_Fact_Documento`: `DocumentoKey` → `Dim_Documento(DocumentoKey)`
- `FK_Fact_Evento`: `EventoKey` → `Dim_Evento(EventoKey)`
- `FK_Fact_Fecha`: `FechaKey` → `Dim_Fecha(FechaKey)`
- `FK_Fact_Hora`: `HoraKey` → `Dim_Hora(HoraKey)`
- `FK_Fact_LineaServicio`: `LineaServicioKey` → `Dim_LineaServicio(LineaServicioKey)`
- `FK_Fact_Usuario`: `UsuarioKey` → `Dim_Usuario(UsuarioKey)`

## 5. Vistas de consumo

| Vista | Descripción |
|---|---|
| `dbo.vw_Evento_Detalle` | Hecho unido a las 6 dimensiones; expone documento, evento, usuario, fecha, hora, franja, línea de servicio, `After`/`Before`, `After_Hora`/`After_Fecha`, `Es_Primer_Evento` y `Segundos_Desde_Anterior`. |
| `dbo.vw_Resumen_Documento` | Agregado por documento: total de eventos, cambios de estado, cambios de estatus de reparación, primera/última fecha, usuarios distintos y segundos totales entre eventos. |

## 6. Relaciones y lineage

| Origen (`P2`) | Destino (`P2_DW`) |
|---|---|
| `Dim_Doc` | `Dim_Documento` |
| `Dim_Linea` | `Dim_Evento` |
| `tiempos_fact[User]` (distintos) | `Dim_Usuario` |
| `tiempos_fact.Linea_Servicio` (distintos) | `Dim_LineaServicio` |
| `Change_Date` (calendario) | `Dim_Fecha` |
| `Change_Time` (hora) | `Dim_Hora` |
| `tiempos_fact` (filas) | `Fact_Evento` |

**Seguridad:** el consumo usa el login SQL `p2_consumo` sobre `P2_DW` con rol `db_datareader` y `DENY INSERT/UPDATE/DELETE` en `dbo`. Credenciales en `credenciales_consumo_P2.txt`. DDL completo en `modelo_dimensional_P2.sql`.
