from __future__ import annotations

from pathlib import Path
import json
import zipfile

import numpy as np
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
import streamlit as st
from scipy.io import savemat

from simulation import (
    CORE_NAMES,
    SimulationConfig,
    comparison_summary,
    configure_workload,
    load_bundled_workload,
    run_all_controllers,
    timeseries_frame,
)

APP_ROOT = Path(__file__).resolve().parent
ORIGINAL_DIR = APP_ROOT / "original_matlab_project" / "pranav"
OUTPUT_DIR = APP_ROOT / "outputs"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

st.set_page_config(
    page_title="Thermal Management Lab",
    page_icon="🌡️",
    layout="wide",
    initial_sidebar_state="expanded",
)

st.markdown(
    """
    <style>
    .block-container {padding-top: 1.35rem; padding-bottom: 2rem; max-width: 1500px;}
    .hero {padding: 1.25rem 1.4rem; border-radius: 16px; margin-bottom: 1rem;
           background: linear-gradient(110deg, #132a43 0%, #1d4961 60%, #267a83 100%); color: #f6fbff;}
    .hero h1 {margin: 0 0 .35rem 0; font-size: 2rem; letter-spacing: -.03em;}
    .hero p {margin: .25rem 0; opacity: .92;}
    .small-label {font-size: .82rem; text-transform: uppercase; letter-spacing: .08em; opacity: .78;}
    [data-testid="stMetric"] {border: 1px solid rgba(120,140,160,.22); padding: .8rem 1rem; border-radius: 12px;}
    div[data-testid="stAlert"] {border-radius: 12px;}
    </style>
    """,
    unsafe_allow_html=True,
)


@st.cache_data(show_spinner=False)
def get_bundled_workload():
    return load_bundled_workload(APP_ROOT)


def save_results_locally(time, workload, config, results, summary, scenario):
    """Persist the latest run in generated outputs, never over original inputs."""
    ts = timeseries_frame(results)
    ts.to_csv(OUTPUT_DIR / "dashboard_timeseries.csv", index=False)
    summary.to_csv(OUTPUT_DIR / "dashboard_summary.csv", index=False)
    pd.DataFrame(
        {
            "Time_s": time,
            "Core_1_workload": workload[:, 0],
            "Core_2_workload": workload[:, 1],
            "Core_3_workload": workload[:, 2],
            "Core_4_workload": workload[:, 3],
        }
    ).to_csv(OUTPUT_DIR / "dashboard_workload.csv", index=False)

    mat_data = {
        "time": np.asarray(time).reshape(-1, 1),
        "workload": workload,
        "scenario": scenario,
        "ambient_temp": config.ambient_temp,
        "thermal_limit": config.thermal_limit,
    }
    keys = {
        "Open-loop DVFS": "open_loop",
        "Reactive control": "reactive",
        "Predictive MPC": "predictive_mpc",
    }
    for name, key in keys.items():
        result = results[name]
        mat_data[f"{key}_T"] = result["T"]
        mat_data[f"{key}_frequency"] = result["frequency"]
        mat_data[f"{key}_voltage"] = result["voltage"]
        mat_data[f"{key}_power_total"] = result["power_total"]
    savemat(OUTPUT_DIR / "dashboard_results.mat", mat_data)


def make_peak_temperature_chart(time, results, thermal_limit, scenario, spike_start, spike_end):
    fig = go.Figure()
    for name, r in results.items():
        fig.add_trace(
            go.Scatter(
                x=time,
                y=np.max(r["T"], axis=1),
                mode="lines",
                name=name,
                line={"width": 2.3},
                hovertemplate=f"Time: %{{x:.1f}} s<br>Peak core temperature: %{{y:.2f}} °C<extra>{name}</extra>",
            )
        )
    fig.add_hline(
        y=thermal_limit,
        line_dash="dash",
        line_color="#d9485f",
        annotation_text=f"Thermal limit: {thermal_limit:.1f} °C",
        annotation_position="top left",
    )
    if scenario == "Sudden workload spike" and spike_end > spike_start:
        fig.add_vrect(x0=spike_start, x1=spike_end, fillcolor="#f0b44d", opacity=0.12, line_width=0)
        fig.add_vline(x=spike_start, line_dash="dot", line_color="#b87917")
        fig.add_vline(x=spike_end, line_dash="dot", line_color="#b87917")
    fig.update_layout(
        title="Maximum core temperature over time",
        xaxis_title="Time (s)",
        yaxis_title="Temperature (°C)",
        hovermode="x unified",
        height=420,
        margin={"l": 20, "r": 20, "t": 60, "b": 20},
        legend_title="Controller",
        template="plotly_white",
    )
    return fig


def make_core_temperature_chart(time, result, thermal_limit, soft_target):
    fig = go.Figure()
    for i, core_name in enumerate(CORE_NAMES):
        fig.add_trace(
            go.Scatter(
                x=time,
                y=result["T"][:, i],
                mode="lines",
                name=core_name,
                line={"width": 2},
                hovertemplate=f"Time: %{{x:.1f}} s<br>Temperature: %{{y:.2f}} °C<extra>{core_name}</extra>",
            )
        )
    fig.add_hline(y=thermal_limit, line_dash="dash", line_color="#d9485f", annotation_text="Hard limit")
    fig.add_hline(y=soft_target, line_dash="dot", line_color="#687789", annotation_text="MPC soft target")
    fig.update_layout(
        title=f"Per-core thermal response — {result['name']}",
        xaxis_title="Time (s)",
        yaxis_title="Temperature (°C)",
        hovermode="x unified",
        height=420,
        margin={"l": 20, "r": 20, "t": 60, "b": 20},
        template="plotly_white",
    )
    return fig


def make_power_chart(time, results):
    fig = go.Figure()
    for name, r in results.items():
        fig.add_trace(go.Scatter(x=time, y=r["total_power"], mode="lines", name=name, line={"width": 2.2}))
    fig.update_layout(
        title="Total power across all four cores",
        xaxis_title="Time (s)",
        yaxis_title="Total power (W)",
        hovermode="x unified",
        height=400,
        margin={"l": 20, "r": 20, "t": 60, "b": 20},
        template="plotly_white",
    )
    return fig


def make_frequency_chart(time, result):
    fig = go.Figure()
    for i, name in enumerate(CORE_NAMES):
        fig.add_trace(
            go.Scatter(
                x=time,
                y=result["frequency"][:, i],
                mode="lines",
                line_shape="hv",
                name=name,
                line={"width": 1.8},
            )
        )
    fig.update_layout(
        title=f"DVFS frequency choices — {result['name']}",
        xaxis_title="Time (s)",
        yaxis_title="Frequency (GHz)",
        yaxis={"tickmode": "array", "tickvals": [0.8, 1.0, 1.2, 1.5, 1.8, 2.0]},
        hovermode="x unified",
        height=400,
        margin={"l": 20, "r": 20, "t": 60, "b": 20},
        template="plotly_white",
    )
    return fig


def make_workload_chart(time, workload):
    df = pd.DataFrame({"Time (s)": time})
    for i, name in enumerate(CORE_NAMES):
        df[name] = workload[:, i] * 100
    fig = px.line(df, x="Time (s)", y=CORE_NAMES, title="Workload supplied to all controllers")
    fig.update_layout(
        yaxis_title="Workload (%)",
        yaxis_range=[0, 105],
        hovermode="x unified",
        height=380,
        margin={"l": 20, "r": 20, "t": 60, "b": 20},
        template="plotly_white",
    )
    return fig


def inventory_table():
    rows = []
    if ORIGINAL_DIR.exists():
        for p in sorted(ORIGINAL_DIR.rglob("*")):
            if p.is_file():
                rows.append({
                    "File": str(p.relative_to(ORIGINAL_DIR)).replace("\\", "/"),
                    "Type": p.suffix.lower().lstrip(".") or "file",
                    "Size (KB)": round(p.stat().st_size / 1024, 1),
                })
    return pd.DataFrame(rows)


# --------------------------- Sidebar configuration ---------------------------
st.sidebar.markdown("## Simulation controls")
st.sidebar.caption("Edit parameters, then run all three controllers on the same workload.")

try:
    base_time, base_workload = get_bundled_workload()
except Exception as exc:
    st.error(f"Could not load the bundled MATLAB workload: {exc}")
    st.stop()

with st.sidebar.form("simulation_settings"):
    duration_s = st.slider("Simulation duration (s)", min_value=10, max_value=100, value=100, step=10)
    scenario = st.selectbox(
        "Workload scenario",
        [
            "Bundled MATLAB workload",
            "Sudden workload spike",
            "100% thermal stress test",
            "Custom constant load",
        ],
        index=0,
        help="The bundled option reads the original workload_data.mat file in this project.",
    )
    st.markdown("**Workload scenario details**")
    spike_start_s = st.slider("Spike starts at (s)", 0, 95, 40, 1)
    spike_end_s = st.slider("Spike ends at (s)", 5, 100, 50, 1)
    spike_load = st.slider("Spike workload (%)", 50, 100, 100, 5) / 100.0
    custom_load_1 = st.slider("Custom load — Core 1 (%)", 0, 100, 60, 5) / 100.0
    custom_load_2 = st.slider("Custom load — Core 2 (%)", 0, 100, 60, 5) / 100.0
    custom_load_3 = st.slider("Custom load — Core 3 (%)", 0, 100, 60, 5) / 100.0
    custom_load_4 = st.slider("Custom load — Core 4 (%)", 0, 100, 60, 5) / 100.0

    st.markdown("---")
    st.markdown("**Thermal plant parameters**")
    ambient_temp = st.slider("Ambient temperature (°C)", 15.0, 40.0, 25.0, 1.0)
    thermal_limit = st.slider("Hard thermal limit (°C)", 85.0, 100.0, 85.0, 1.0)
    initial_temp = st.slider("Initial temperature per core (°C)", 25.0, 70.0, 40.0, 1.0)
    thermal_capacitance = st.slider("Thermal capacitance (J/K)", 0.2, 1.5, 0.5, 0.05)
    ambient_conductance = st.slider("Ambient conductance (W/K)", 0.03, 0.15, 0.08, 0.005)
    core_coupling = st.slider("Adjacent-core coupling (W/K)", 0.0, 0.04, 0.015, 0.001)
    effective_capacitance = st.slider("Effective capacitance (nF)", 0.2, 1.5, 0.8, 0.05)
    leakage_power = st.slider("Leakage power per core (W)", 0.0, 0.5, 0.15, 0.01)

    st.markdown("---")
    st.markdown("**Controller tuning**")
    reactive_low = st.slider("Reactive low threshold (°C)", 40.0, 78.0, 70.0, 1.0)
    reactive_high = st.slider("Reactive high threshold (°C)", 60.0, 90.0, 80.0, 1.0)
    reactive_interval_s = st.slider("Reactive control interval (s)", 0.1, 5.0, 1.0, 0.1)
    soft_temp_target = st.slider("MPC soft temperature target (°C)", 60.0, 84.0, 78.0, 1.0)
    mpc_horizon_steps = st.slider("MPC prediction horizon (samples)", 5, 30, 10, 1)
    mpc_control_interval_steps = st.slider("MPC re-optimisation interval (samples)", 1, 30, 10, 1)
    weight_temperature = st.slider("MPC temperature cost weight", 1.0, 30.0, 10.0, 1.0)
    weight_power = st.slider("MPC power cost weight", 0.1, 3.0, 1.0, 0.1)
    weight_performance = st.slider("MPC performance cost weight", 0.1, 5.0, 1.5, 0.1)
    weight_switching = st.slider("MPC switching cost weight", 0.0, 0.5, 0.05, 0.01)
    run_clicked = st.form_submit_button("▶ Run / refresh simulation", use_container_width=True)

settings = {
    "duration_s": duration_s,
    "scenario": scenario,
    "spike_start_s": spike_start_s,
    "spike_end_s": spike_end_s,
    "spike_load": spike_load,
    "custom_loads": (custom_load_1, custom_load_2, custom_load_3, custom_load_4),
    "ambient_temp": ambient_temp,
    "thermal_limit": thermal_limit,
    "initial_temp": initial_temp,
    "thermal_capacitance": thermal_capacitance,
    "ambient_conductance": ambient_conductance,
    "core_coupling": core_coupling,
    "effective_capacitance": effective_capacitance,
    "leakage_power": leakage_power,
    "reactive_low": reactive_low,
    "reactive_high": reactive_high,
    "reactive_interval_s": reactive_interval_s,
    "soft_temp_target": soft_temp_target,
    "mpc_horizon_steps": mpc_horizon_steps,
    "mpc_control_interval_steps": mpc_control_interval_steps,
    "weight_temperature": weight_temperature,
    "weight_power": weight_power,
    "weight_performance": weight_performance,
    "weight_switching": weight_switching,
}


# ------------------------------ Run simulation ------------------------------
def run_with_settings(s):
    if s["spike_end_s"] <= s["spike_start_s"]:
        raise ValueError("Spike end time must be greater than spike start time.")
    if s["reactive_low"] >= s["reactive_high"]:
        raise ValueError("Reactive low threshold must be lower than its high threshold.")
    if s["soft_temp_target"] >= s["thermal_limit"]:
        raise ValueError("MPC soft target must be below the hard thermal limit.")
    mask = base_time <= s["duration_s"] + 1e-9
    time = base_time[mask].copy()
    bundled = base_workload[mask, :].copy()
    workload = configure_workload(
        time,
        bundled,
        s["scenario"],
        spike_start_s=float(s["spike_start_s"]),
        spike_end_s=float(s["spike_end_s"]),
        custom_loads=s["custom_loads"],
        spike_load=s["spike_load"],
    )
    config = SimulationConfig(
        ambient_temp=float(s["ambient_temp"]),
        thermal_limit=float(s["thermal_limit"]),
        soft_temp_target=float(s["soft_temp_target"]),
        initial_temp=float(s["initial_temp"]),
        thermal_capacitance=float(s["thermal_capacitance"]),
        ambient_conductance=float(s["ambient_conductance"]),
        core_coupling=float(s["core_coupling"]),
        effective_capacitance=float(s["effective_capacitance"]),
        leakage_power=float(s["leakage_power"]),
        reactive_high=float(s["reactive_high"]),
        reactive_low=float(s["reactive_low"]),
        reactive_interval_s=float(s["reactive_interval_s"]),
        mpc_horizon_steps=int(s["mpc_horizon_steps"]),
        mpc_control_interval_steps=int(s["mpc_control_interval_steps"]),
        weight_temperature=float(s["weight_temperature"]),
        weight_power=float(s["weight_power"]),
        weight_performance=float(s["weight_performance"]),
        weight_switching=float(s["weight_switching"]),
    )
    results = run_all_controllers(time, workload, config)
    summary = comparison_summary(results, config.thermal_limit)
    save_results_locally(time, workload, config, results, summary, s["scenario"])
    return {
        "settings": dict(s),
        "time": time,
        "workload": workload,
        "config": config,
        "results": results,
        "summary": summary,
    }


if run_clicked or "last_simulation" not in st.session_state:
    try:
        with st.spinner("Running open-loop, reactive and predictive MPC simulations…"):
            st.session_state.last_simulation = run_with_settings(settings)
        st.session_state.last_simulation_error = None
    except Exception as exc:
        st.session_state.last_simulation_error = str(exc)

if st.session_state.get("last_simulation_error"):
    st.error(st.session_state.last_simulation_error)
    st.stop()

simulation = st.session_state["last_simulation"]
results = simulation["results"]
summary = simulation["summary"]
time = simulation["time"]
workload = simulation["workload"]
config = simulation["config"]
active_scenario = simulation["settings"]["scenario"]
active_settings = simulation["settings"]


# ----------------------------------- Header ----------------------------------
st.markdown(
    """
    <div class="hero">
      <div class="small-label">Local simulation workspace · offline after setup</div>
      <h1>🌡️ Thermal Management Lab</h1>
      <p>Four-core processor · Open-loop DVFS vs reactive control vs predictive MPC</p>
      <p>Explore thermal response, power use, DVFS decisions, and workload spikes in one dashboard.</p>
    </div>
    """,
    unsafe_allow_html=True,
)
st.caption(
    f"Active run: **{active_scenario}** · {time[-1]:.1f} s simulated · "
    f"{len(time):,} samples · {np.mean(np.diff(time)):.3f} s sampling interval"
)
st.warning(
    "Engineering note: the included MATLAB files describe the thermal and power parameters as illustrative, "
    "not calibrated CPU specifications. Use this dashboard for educational/controller comparisons—not as a "
    "real-hardware temperature guarantee. The throughput metric is a proxy, not measured application performance."
)

mpc = results["Predictive MPC"]
open_loop = results["Open-loop DVFS"]

m1, m2, m3, m4 = st.columns(4)
m1.metric("MPC peak temperature", f"{mpc['peak_temperature']:.2f} °C", f"{mpc['peak_temperature'] - open_loop['peak_temperature']:+.2f} °C vs open-loop")
m2.metric("MPC average total power", f"{mpc['average_total_power']:.3f} W", f"{mpc['average_total_power'] - open_loop['average_total_power']:+.3f} W vs open-loop")
m3.metric("MPC total energy", f"{mpc['energy_j']:.2f} J")
m4.metric("MPC thermal margin", f"{config.thermal_limit - mpc['peak_temperature']:.2f} °C", f"limit {config.thermal_limit:.0f} °C")

if max(r["peak_temperature"] for r in results.values()) < config.thermal_limit - 10:
    st.info(
        "In this run, every controller stays more than 10 °C below the configured limit. "
        "That means the hard thermal constraint is not strongly exercised by these parameters/scenario; "
        "try the workload stress test or adjust plant parameters to investigate controller behavior."
    )

# ------------------------------- Main dashboard -----------------------------
tab_overview, tab_thermal, tab_power, tab_workload, tab_files = st.tabs(
    ["Overview & comparison", "Thermal response", "Power & DVFS", "Workload & exports", "Project files"]
)

with tab_overview:
    st.subheader("Controller comparison")
    st.dataframe(
        summary.style.format({
            "Peak temperature (°C)": "{:.2f}",
            "Mean temperature (°C)": "{:.2f}",
            "Average total power (W)": "{:.3f}",
            "Energy (J)": "{:.2f}",
            "Thermal violation samples (%)": "{:.3f}",
            "Violation duration (s)": "{:.2f}",
            "Throughput proxy (GHz·workload·s)": "{:.2f}",
            "Thermal margin (°C)": "{:.2f}",
        }),
        use_container_width=True,
        hide_index=True,
    )
    c1, c2 = st.columns(2)
    with c1:
        peak_fig = px.bar(
            summary,
            x="Controller",
            y="Peak temperature (°C)",
            color="Controller",
            title="Peak temperature by controller",
            text_auto=".2f",
        )
        peak_fig.add_hline(y=config.thermal_limit, line_dash="dash", line_color="#d9485f", annotation_text="Thermal limit")
        peak_fig.update_layout(showlegend=False, height=350, template="plotly_white", margin={"l": 20, "r": 20, "t": 60, "b": 20})
        st.plotly_chart(peak_fig, use_container_width=True)
    with c2:
        power_fig = px.bar(
            summary,
            x="Controller",
            y="Average total power (W)",
            color="Controller",
            title="Average total power by controller",
            text_auto=".3f",
        )
        power_fig.update_layout(showlegend=False, height=350, template="plotly_white", margin={"l": 20, "r": 20, "t": 60, "b": 20})
        st.plotly_chart(power_fig, use_container_width=True)
    st.markdown("**Reading the result:** MPC trades off temperature, power, performance proxy, and frequency switching using a coordinate-search approximation. It is not a globally optimal MPC solver.")

with tab_thermal:
    st.plotly_chart(
        make_peak_temperature_chart(
            time, results, config.thermal_limit, active_scenario,
            active_settings["spike_start_s"], active_settings["spike_end_s"],
        ),
        use_container_width=True,
    )
    controller_choice = st.selectbox(
        "Inspect per-core temperatures for",
        list(results.keys()),
        index=2,
        key="thermal_controller_choice",
    )
    st.plotly_chart(
        make_core_temperature_chart(time, results[controller_choice], config.thermal_limit, config.soft_temp_target),
        use_container_width=True,
    )
    core_df = pd.DataFrame({
        "Core": CORE_NAMES,
        "Peak temperature (°C)": results[controller_choice]["peak_temperature_by_core"],
        "Mean temperature (°C)": results[controller_choice]["mean_temperature_by_core"],
        "Average power (W)": results[controller_choice]["average_power_by_core"],
    })
    st.dataframe(core_df.style.format({
        "Peak temperature (°C)": "{:.2f}",
        "Mean temperature (°C)": "{:.2f}",
        "Average power (W)": "{:.3f}",
    }), use_container_width=True, hide_index=True)

with tab_power:
    st.plotly_chart(make_power_chart(time, results), use_container_width=True)
    frequency_choice = st.selectbox(
        "Inspect frequency/voltage decisions for",
        list(results.keys()),
        index=2,
        key="frequency_controller_choice",
    )
    freq_fig = make_frequency_chart(time, results[frequency_choice])
    st.plotly_chart(freq_fig, use_container_width=True)
    freq_result = results[frequency_choice]
    freq_stats = pd.DataFrame({
        "DVFS level (GHz)": [0.8, 1.0, 1.2, 1.5, 1.8, 2.0],
        "Sample utilisation (%)": [100 * np.mean(np.isclose(freq_result["frequency"], f)) for f in [0.8, 1.0, 1.2, 1.5, 1.8, 2.0]],
    })
    st.caption("Frequency-level use across all cores and time samples for the selected controller.")
    st.dataframe(freq_stats.style.format({"Sample utilisation (%)": "{:.2f}"}), use_container_width=True, hide_index=True)
    mpc_diag = results["Predictive MPC"]["diagnostics"]
    st.caption(f"MPC control updates with no feasible candidate: {mpc_diag.get('control_updates_without_feasible_candidate', 0)}")

with tab_workload:
    st.plotly_chart(make_workload_chart(time, workload), use_container_width=True)
    st.markdown("### Download this run")
    timeseries_path = OUTPUT_DIR / "dashboard_timeseries.csv"
    summary_path = OUTPUT_DIR / "dashboard_summary.csv"
    mat_path = OUTPUT_DIR / "dashboard_results.mat"
    d1, d2, d3 = st.columns(3)
    d1.download_button(
        "Download all signals (.csv)",
        data=timeseries_path.read_bytes(),
        file_name="dashboard_timeseries.csv",
        mime="text/csv",
        use_container_width=True,
    )
    d2.download_button(
        "Download summary (.csv)",
        data=summary_path.read_bytes(),
        file_name="dashboard_summary.csv",
        mime="text/csv",
        use_container_width=True,
    )
    d3.download_button(
        "Download results for MATLAB (.mat)",
        data=mat_path.read_bytes(),
        file_name="dashboard_results.mat",
        mime="application/octet-stream",
        use_container_width=True,
    )
    st.caption(f"The latest run is also saved locally in: `{OUTPUT_DIR}`. Original MATLAB inputs are not overwritten.")
    with st.expander("Preview exported signals"):
        preview = pd.read_csv(timeseries_path)
        st.dataframe(preview.head(20), use_container_width=True, hide_index=True)

with tab_files:
    st.subheader("Included project files")
    file_table = inventory_table()
    st.caption(f"{len(file_table)} original files included from the uploaded ZIP, including MATLAB scripts, MAT data, CSV summaries, PNG plots and backup results.")
    st.dataframe(file_table, use_container_width=True, hide_index=True, height=440)
    source_zip = APP_ROOT / "original_matlab_project.zip"
    if source_zip.exists():
        st.download_button(
            "Download original MATLAB project ZIP",
            data=source_zip.read_bytes(),
            file_name="original_matlab_project.zip",
            mime="application/zip",
        )
    with st.expander("Saved figures from the original MATLAB project"):
        image_names = [
            ("final_temperature_comparison.png", "Final temperature comparison"),
            ("final_power_comparison.png", "Final power comparison"),
            ("final_peak_temperature.png", "Peak temperature summary"),
            ("final_average_power.png", "Average power summary"),
        ]
        cols = st.columns(2)
        shown = 0
        for fname, caption in image_names:
            img = ORIGINAL_DIR / fname
            if img.exists():
                with cols[shown % 2]:
                    st.image(str(img), caption=caption, use_container_width=True)
                shown += 1
    st.markdown("### How this dashboard is connected to your MATLAB project")
    st.write(
        "The bundled `workload_data.mat` file is loaded as the default workload. "
        "The three controller simulations are implemented in Python to run locally without MATLAB; "
        "their logic follows `integrated_plant.m`, `reactive_controller.m`, and `mpc_controller.m`. "
        "The original `.m`, `.mat`, `.csv`, and `.png` files remain included for traceability."
    )

st.divider()
st.caption("Local-only app: Streamlit serves this dashboard from your own computer. No cloud deployment is required.")
