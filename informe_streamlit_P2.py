# -*- coding: utf-8 -*-
"""
Informe interactivo de P2 sobre el modelo dimensional P2_DW.
Conecta con el usuario de consumo de SOLO LECTURA usando la cadena ODBC
definida en credenciales_consumo_P2.txt (no modifica ninguna base).

Ejecutar:
    streamlit run informe_streamlit_P2.py
"""
from pathlib import Path

import pandas as pd
import plotly.express as px
import pyodbc
import streamlit as st
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

# ------------------------------------------------------------------ config
st.set_page_config(
    page_title="Informe P2 · Modelo dimensional",
    page_icon="📊",
    layout="wide",
    initial_sidebar_state="expanded",
)

BASE = Path(__file__).resolve().parent
PALETTE = ["#0E7C86", "#13315C", "#2E90FA", "#F79009", "#12B76A",
           "#D92D20", "#98A2B3", "#7A5AF8", "#EE46BC", "#0BA5EC"]
NAVY = "#0B2545"
TEAL = "#0E7C86"


def load_conn_str() -> str:
    """Toma la cadena ODBC tal cual del archivo de credenciales."""
    f = BASE / "credenciales_consumo_P2.txt"
    if f.exists():
        for line in f.read_text(encoding="utf-8").splitlines():
            s = line.strip()
            if s.startswith("DRIVER="):
                return s
    return ("DRIVER={ODBC Driver 17 for SQL Server};SERVER=localhost;"
            "DATABASE=P2_DW;UID=p2_consumo;PWD=bVP*9Xj4jW0Tn9-J#p;"
            "TrustServerCertificate=yes")


CONN = load_conn_str()


def mask(conn: str) -> str:
    import re
    return re.sub(r"(PWD=)[^;]+", r"\1********", conn)


@st.cache_resource(show_spinner=False)
def get_engine():
    # Usa la misma cadena ODBC del archivo de credenciales (solo lectura).
    url = URL.create("mssql+pyodbc", query={"odbc_connect": CONN})
    return create_engine(url, pool_pre_ping=True)


@st.cache_data(ttl=600, show_spinner="Consultando P2_DW (solo lectura)…")
def query(sql: str) -> pd.DataFrame:
    with get_engine().connect() as cn:
        return pd.read_sql(text(sql), cn)


@st.cache_data(ttl=600, show_spinner=False)
def conn_status():
    try:
        with pyodbc.connect(CONN, autocommit=True, timeout=5) as cn:
            cur = cn.cursor()
            who = cur.execute("SELECT SUSER_SNAME(), DB_NAME()").fetchone()
            return True, f"{who[0]} @ {who[1]}"
    except Exception as e:  # noqa: BLE001
        return False, str(e)


def tsec(t):
    """Hora (datetime.time) -> segundos del día; None si nulo."""
    if t is None:
        return None
    try:
        if pd.isna(t):
            return None
    except (TypeError, ValueError):
        pass
    return t.hour * 3600 + t.minute * 60 + t.second + getattr(t, "microsecond", 0) / 1e6


# ------------------------------------------------------------------ datos
ok, who = conn_status()
detalle = query("SELECT * FROM dbo.vw_Evento_Detalle")
resumen = query("SELECT * FROM dbo.vw_Resumen_Documento")

detalle["Fecha"] = pd.to_datetime(detalle["Fecha"])
detalle["ct_seg"] = detalle["Change_Time"].map(tsec)
detalle["after_seg"] = detalle["After_Hora"].map(tsec)

# ------------------------------------------------------------------ sidebar
with st.sidebar:
    st.markdown("### 🔌 Conexión")
    if ok:
        st.success(f"Conectado · **{who}**")
    else:
        st.error("Sin conexión")
        st.caption(who)
    st.caption("Usuario de **solo lectura** sobre `P2_DW`.")
    with st.expander("Cadena de conexión"):
        st.code(mask(CONN), language="text")

    st.markdown("### 🎛️ Filtros")
    fmin, fmax = detalle["Fecha"].min().date(), detalle["Fecha"].max().date()
    rango = st.date_input("Rango de fechas", value=(fmin, fmax),
                          min_value=fmin, max_value=fmax, format="DD/MM/YYYY")
    ev_opts = sorted(detalle["Nombre_Evento"].dropna().unique().tolist())
    ev_sel = st.multiselect("Evento", ev_opts, default=[])
    us_opts = sorted(detalle["Usuario"].dropna().unique().tolist())
    us_sel = st.multiselect("Usuario", us_opts, default=[])
    fr_sel = st.multiselect("Franja horaria",
                            sorted(detalle["Franja"].dropna().unique().tolist()), default=[])
    doc_txt = st.text_input("Buscar documento (contiene)", "")
    if st.button("↺ Limpiar filtros", width="stretch"):
        st.rerun()

# aplicar filtros
dff = detalle.copy()
if isinstance(rango, (tuple, list)) and len(rango) == 2:
    d0, d1 = pd.Timestamp(rango[0]), pd.Timestamp(rango[1])
    dff = dff[(dff["Fecha"] >= d0) & (dff["Fecha"] <= d1)]
if ev_sel:
    dff = dff[dff["Nombre_Evento"].isin(ev_sel)]
if us_sel:
    dff = dff[dff["Usuario"].isin(us_sel)]
if fr_sel:
    dff = dff[dff["Franja"].isin(fr_sel)]
if doc_txt.strip():
    dff = dff[dff["Documento"].str.contains(doc_txt.strip(), case=False, na=False)]

# ------------------------------------------------------------------ header
st.title("📊 Informe de datos · P2")
st.caption("Modelo dimensional `P2_DW` · fuente `P2` (solo lectura) · "
           "grano: una fila por entrada de evento (`Documento` + `Entry_No`).")

tab_res, tab_doc, tab_exp, tab_cal = st.tabs(
    ["📈 Resumen", "📄 Documentos", "🔎 Explorador", "🧪 Calidad de datos"])

# ================================================================== RESUMEN
with tab_res:
    c1, c2, c3, c4, c5 = st.columns(5)
    c1.metric("Eventos", f"{len(dff):,}".replace(",", "."))
    c2.metric("Documentos", f"{dff['Documento'].nunique():,}".replace(",", "."))
    c3.metric("Usuarios", dff["Usuario"].nunique())
    c4.metric("Cambios de estado", int(dff["Es_Cambio_Estado"].sum()))
    c5.metric("Rango (días)",
              (dff["Fecha"].max() - dff["Fecha"].min()).days + 1 if len(dff) else 0)

    if dff.empty:
        st.warning("No hay datos con los filtros seleccionados.")
    else:
        g1, g2 = st.columns(2)
        with g1:
            st.markdown("#### Eventos por tipo")
            por_ev = (dff.groupby("Nombre_Evento").size()
                      .reset_index(name="Eventos").sort_values("Eventos", ascending=True))
            fig = px.bar(por_ev, x="Eventos", y="Nombre_Evento", orientation="h",
                         color="Eventos", color_continuous_scale=["#CFE3F3", TEAL])
            fig.update_layout(coloraxis_showscale=False, height=340,
                              margin=dict(l=10, r=10, t=10, b=10), yaxis_title="")
            st.plotly_chart(fig, width="stretch")
        with g2:
            st.markdown("#### Eventos por fecha")
            por_f = dff.groupby(dff["Fecha"].dt.date).size().reset_index(name="Eventos")
            por_f.columns = ["Fecha", "Eventos"]
            fig = px.area(por_f, x="Fecha", y="Eventos",
                          color_discrete_sequence=[TEAL])
            fig.update_layout(height=340, margin=dict(l=10, r=10, t=10, b=10))
            st.plotly_chart(fig, width="stretch")

        g3, g4, g5 = st.columns(3)
        with g3:
            st.markdown("#### Por usuario")
            por_u = dff.groupby("Usuario").size().reset_index(name="Eventos") \
                       .sort_values("Eventos", ascending=False)
            fig = px.bar(por_u, x="Usuario", y="Eventos",
                         color_discrete_sequence=[NAVY])
            fig.update_layout(height=320, margin=dict(l=10, r=10, t=10, b=10))
            st.plotly_chart(fig, width="stretch")
        with g4:
            st.markdown("#### Por franja horaria")
            por_h = dff.groupby("Franja").size().reset_index(name="Eventos")
            fig = px.pie(por_h, names="Franja", values="Eventos", hole=0.55,
                         color_discrete_sequence=PALETTE)
            fig.update_layout(height=320, margin=dict(l=10, r=10, t=10, b=10))
            st.plotly_chart(fig, width="stretch")
        with g5:
            st.markdown("#### Por línea de servicio")
            por_l = dff.groupby("Linea_Servicio").size().reset_index(name="Eventos")
            por_l["Linea_Servicio"] = por_l["Linea_Servicio"].astype(str)
            fig = px.bar(por_l, x="Linea_Servicio", y="Eventos",
                         color="Linea_Servicio", color_discrete_sequence=PALETTE)
            fig.update_layout(height=320, showlegend=False,
                              margin=dict(l=10, r=10, t=10, b=10))
            st.plotly_chart(fig, width="stretch")

        st.markdown("#### Actividad por día de la semana")
        # orden ISO Lunes..Domingo
        orden = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
        por_d = dff.groupby("NombreDia").size().reindex(orden).fillna(0).reset_index(name="Eventos")
        fig = px.bar(por_d, x="NombreDia", y="Eventos", color_discrete_sequence=[TEAL])
        fig.update_layout(height=300, margin=dict(l=10, r=10, t=10, b=10), xaxis_title="")
        st.plotly_chart(fig, width="stretch")

# ================================================================== DOCUMENTOS
with tab_doc:
    st.markdown("#### Resumen por documento")
    res = resumen.copy()
    if doc_txt.strip():
        res = res[res["Documento"].str.contains(doc_txt.strip(), case=False, na=False)]
    top_n = st.slider("Mostrar top N por total de eventos", 5, 100, 20, step=5)
    res_sorted = res.sort_values("Total_Eventos", ascending=False)

    col_a, col_b = st.columns([1, 1])
    with col_a:
        fig = px.bar(res_sorted.head(top_n), x="Documento", y="Total_Eventos",
                     color="Cambios_Estado", color_continuous_scale=["#CFE3F3", TEAL],
                     labels={"Cambios_Estado": "Cambios de estado"})
        fig.update_layout(height=420, margin=dict(l=10, r=10, t=10, b=10),
                          xaxis_tickangle=-45)
        st.plotly_chart(fig, width="stretch")
    with col_b:
        st.dataframe(
            res_sorted.head(top_n)[
                ["Documento", "Total_Eventos", "Cambios_Estado",
                 "Cambios_Status_Reparacion", "Primera_Fecha", "Ultima_Fecha",
                 "Usuarios_Distintos", "Segundos_Totales_Entre_Eventos"]],
            width="stretch", height=420, hide_index=True)

    st.markdown("##### Tabla completa")
    st.dataframe(res_sorted, width="stretch", height=380, hide_index=True)
    st.download_button("⬇️ Descargar resumen (CSV)",
                       res_sorted.to_csv(index=False).encode("utf-8-sig"),
                       "resumen_documentos_P2.csv", "text/csv")

# ================================================================== EXPLORADOR
with tab_exp:
    st.markdown(f"#### Detalle de eventos · **{len(dff):,}** filas".replace(",", "."))
    cols = ["Documento", "Entry_No", "Evento", "Nombre_Evento", "Usuario",
            "Fecha", "Hora", "Franja", "Linea_Servicio", "After", "Before",
            "After_Hora", "After_Fecha", "Es_Primer_Evento", "Segundos_Desde_Anterior"]
    ver = dff[cols].sort_values(["Documento", "Entry_No"])
    st.dataframe(ver, width="stretch", height=520, hide_index=True)
    st.download_button("⬇️ Descargar detalle filtrado (CSV)",
                       ver.to_csv(index=False).encode("utf-8-sig"),
                       "detalle_eventos_P2.csv", "text/csv")

# ================================================================== CALIDAD
with tab_cal:
    st.markdown("#### Hallazgos de calidad recalculados desde `P2_DW`")
    st.caption("Verificaciones a nivel de fila sobre el detalle. Los datos reflejan la fuente "
               "`P2` tal cual (no se corrigen aquí).")

    # C03: nulos en Evento 14
    ev14 = dff[dff["Evento"] == 14]
    nulos14 = ev14[ev14["After"].isna() | ev14["Before"].isna()]
    # F07: mezcla de formatos en Evento 19
    ev19 = dff[dff["Evento"] == 19].copy()
    ev19["formato"] = ev19["After"].apply(
        lambda s: "12 h" if isinstance(s, str) and ("a. m." in s or "p. m." in s) else "24 h")
    fmt_counts = ev19["formato"].value_counts()
    # A02: desfase horario > 5 s en Evento 19
    ev19["delta"] = ev19["after_seg"] - ev19["ct_seg"]
    desfas = ev19[ev19["delta"].abs() > 5]
    # S06: transiciones Evento 2 sin cambio efectivo
    ev2 = dff[dff["Evento"] == 2].sort_values(["Documento", "Entry_No"]).copy()
    ev2["prev_after"] = ev2.groupby("Documento")["After"].shift(1)
    noop = ev2[(ev2["prev_after"].notna()) & (ev2["After"] == ev2["prev_after"])]
    # Cobertura de eventos por documento
    cov = dff.groupby("Documento")["Evento"].apply(set)
    sin1 = sorted([d for d, s in cov.items() if 1 not in s])
    sin4 = sorted([d for d, s in cov.items() if 4 not in s])
    sin1819 = sorted([d for d, s in cov.items() if 18 not in s and 19 not in s])

    m1, m2, m3, m4, m5 = st.columns(5)
    m1.metric("C03 · Nulos Ev.14", len(nulos14))
    m2.metric("F07 · Ev.19 en 24 h", int(fmt_counts.get("24 h", 0)))
    m3.metric("A02 · Desfase > 5 s", len(desfas))
    m4.metric("S06 · Ev.2 sin cambio", len(noop))
    m5.metric("Docs sin Ev.1", len(sin1))

    st.markdown("---")
    ca, cb = st.columns(2)
    with ca:
        st.markdown("##### C03 · Estados nulos (Evento 14)")
        if len(nulos14):
            st.dataframe(nulos14[["Documento", "Entry_No", "After", "Before", "Fecha", "Usuario"]],
                         width="stretch", hide_index=True)
        else:
            st.success("Sin nulos en el filtro actual.")
        st.markdown("##### A02 · Horas desfasadas (Evento 19)")
        if len(desfas):
            st.dataframe(desfas[["Documento", "Entry_No", "After", "Change_Time", "delta", "Usuario"]]
                         .rename(columns={"delta": "Δ segundos"}),
                         width="stretch", hide_index=True)
        else:
            st.success("Sin desfases > 5 s en el filtro actual.")
    with cb:
        st.markdown("##### F07 · Formatos de hora (Evento 19)")
        fmt_df = fmt_counts.reset_index()
        fmt_df.columns = ["Formato", "Filas"]
        st.dataframe(fmt_df, width="stretch", hide_index=True)
        st.markdown("##### S06 · Transiciones sin cambio efectivo (Evento 2)")
        st.metric("Filas", len(noop))
        if len(noop):
            st.dataframe(noop[["Documento", "Entry_No", "prev_after", "Before", "After"]]
                         .rename(columns={"prev_after": "After anterior"}),
                         width="stretch", height=220, hide_index=True)

    st.markdown("---")
    st.markdown("##### Cobertura de eventos por documento")
    cc1, cc2, cc3 = st.columns(3)
    cc1.metric("Sin Evento 1", len(sin1))
    cc2.metric("Sin Evento 4", len(sin4))
    cc3.metric("Sin par 18/19", len(sin1819))
    with st.expander("Ver documentos afectados"):
        st.write("**Sin Evento 1:** " + (", ".join(sin1) or "—"))
        st.write("**Sin Evento 4:** " + (", ".join(sin4) or "—"))
        st.write("**Sin par 18/19:** " + (", ".join(sin1819) or "—"))

    st.markdown("---")
    st.markdown("##### Referencia: evaluación de las 5 dimensiones (47 reglas)")
    ref = pd.DataFrame({
        "Dimensión": ["Completitud", "Conformidad", "Consistencia", "Exactitud", "Integridad"],
        "Reglas": [9, 12, 11, 5, 10],
        "Con hallazgo": [5, 2, 4, 1, 6],
        "Cumplimiento ponderado (%)": [99.93, 86.84, 99.84, 99.95, 99.94],
    })
    st.dataframe(ref, width="stretch", hide_index=True)
    st.caption("47 reglas · 29 conformes · 18 con hallazgo (5 Alta, 7 Media, 2 Baja, 4 Informativa). "
               "Cumplimiento global ponderado: 96,84 %. El 86,84 % de Conformidad se explica por las "
               "5.222 filas con fecha centinela en `Change_Time`. Fuente: `evaluacion_calidad_P2.sql`.")

# ------------------------------------------------------------------ pie
st.markdown("---")
st.caption("Informe generado con Streamlit · conexión de solo lectura a `P2_DW` · "
           "la base fuente `P2` no se modifica.")