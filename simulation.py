"""Python simulation engine for the four-core thermal-management project.

The controller logic follows the included MATLAB scripts, with editable
simulation parameters. These are illustrative model values, not calibrated
specifications for a commercial processor.
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Tuple

import numpy as np
import pandas as pd
from scipy.io import loadmat

def _trapz(y, x):
    """Compatible trapezoidal integration across NumPy versions."""
    if hasattr(np, "trapezoid"):
        return np.trapezoid(y, x)
    return np.trapz(y, x)


FREQUENCY_LEVELS = np.array([0.8, 1.0, 1.2, 1.5, 1.8, 2.0], dtype=float)
VOLTAGE_LEVELS = np.array([0.75, 0.80, 0.85, 0.90, 0.95, 1.00], dtype=float)
CORE_NAMES = ["Core 1", "Core 2", "Core 3", "Core 4"]


@dataclass(frozen=True)
class SimulationConfig:
    ambient_temp: float = 25.0
    thermal_limit: float = 85.0
    soft_temp_target: float = 78.0
    initial_temp: float = 40.0
    thermal_capacitance: float = 0.5
    ambient_conductance: float = 0.08
    core_coupling: float = 0.015
    effective_capacitance: float = 0.8
    leakage_power: float = 0.15
    reactive_high: float = 80.0
    reactive_low: float = 70.0
    reactive_interval_s: float = 1.0
    mpc_horizon_steps: int = 10
    mpc_control_interval_steps: int = 10
    weight_temperature: float = 10.0
    weight_power: float = 1.0
    weight_performance: float = 1.5
    weight_switching: float = 0.05


def load_bundled_workload(project_root: Path) -> Tuple[np.ndarray, np.ndarray]:
    """Read the original time/workload arrays from workload_data.mat."""
    mat_path = project_root / "original_matlab_project" / "pranav" / "workload_data.mat"
    if not mat_path.exists():
        # A clear fallback means the app can still start if this file was moved.
        time = np.arange(0.0, 100.0 + 1e-9, 0.1)
        return time, make_staged_workload(time)
    data = loadmat(mat_path)
    time = np.asarray(data["time"], dtype=float).reshape(-1)
    workload = np.asarray(data["workload"], dtype=float)
    if workload.ndim != 2 or workload.shape != (len(time), 4):
        raise ValueError(
            f"workload_data.mat must contain time (N,) and workload (N, 4); "
            f"found time={time.shape}, workload={workload.shape}."
        )
    if not np.all(np.isfinite(workload)) or np.any((workload < 0) | (workload > 1)):
        raise ValueError("Bundled workload contains values outside the valid 0–1 range.")
    return time, workload


def make_staged_workload(time: np.ndarray) -> np.ndarray:
    """Re-create workload_generator.m's five 20-second workload phases."""
    time = np.asarray(time, dtype=float).reshape(-1)
    workload = np.zeros((len(time), 4), dtype=float)
    phases = [
        (20, [0.20, 0.30, 0.15, 0.25]),
        (40, [0.50, 0.40, 0.60, 0.45]),
        (60, [0.90, 0.70, 0.95, 0.80]),
        (80, [0.40, 0.80, 0.50, 0.30]),
        (np.inf, [0.85, 0.90, 0.75, 0.95]),
    ]
    for i, t in enumerate(time):
        for cutoff, values in phases:
            if t < cutoff:
                workload[i, :] = values
                break
    return workload


def configure_workload(
    time: np.ndarray,
    bundled_workload: np.ndarray,
    scenario: str,
    spike_start_s: float = 40.0,
    spike_end_s: float = 50.0,
    custom_loads: Tuple[float, float, float, float] = (0.60, 0.60, 0.60, 0.60),
    spike_load: float = 1.0,
) -> np.ndarray:
    """Build the requested workload without modifying any bundled input file."""
    workload = np.asarray(bundled_workload, dtype=float).copy()
    if scenario == "Bundled MATLAB workload":
        pass
    elif scenario == "Sudden workload spike":
        mask = (time >= spike_start_s) & (time < spike_end_s)
        workload[mask, :] = float(np.clip(spike_load, 0.0, 1.0))
    elif scenario == "100% thermal stress test":
        workload[:, :] = 1.0
    elif scenario == "Custom constant load":
        loads = np.clip(np.asarray(custom_loads, dtype=float), 0.0, 1.0)
        if loads.shape != (4,):
            raise ValueError("Custom load must contain exactly four core values.")
        workload[:, :] = loads.reshape(1, 4)
    else:
        raise ValueError(f"Unknown workload scenario: {scenario}")
    return workload


def _thermal_step(
    current_temp: np.ndarray,
    power: np.ndarray,
    dt: float,
    cfg: SimulationConfig,
) -> np.ndarray:
    """One forward-Euler thermal update with neighbor-to-neighbor coupling."""
    current_temp = np.asarray(current_temp, dtype=float).reshape(4)
    power = np.asarray(power, dtype=float).reshape(4)
    heat_loss = cfg.ambient_conductance * (current_temp - cfg.ambient_temp)
    heat_coupling = np.zeros(4, dtype=float)
    for i in range(4):
        for j in range(4):
            if abs(i - j) == 1:
                heat_coupling[i] += cfg.core_coupling * (current_temp[j] - current_temp[i])
    dTdt = (power - heat_loss + heat_coupling) / cfg.thermal_capacitance
    return current_temp + dt * dTdt


def _power_for_levels(
    workload: np.ndarray,
    levels: np.ndarray,
    cfg: SimulationConfig,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    frequency = FREQUENCY_LEVELS[np.asarray(levels, dtype=int) - 1]
    voltage = VOLTAGE_LEVELS[np.asarray(levels, dtype=int) - 1]
    dynamic = workload * (cfg.effective_capacitance * voltage**2 * frequency)
    total = dynamic + cfg.leakage_power
    return frequency, voltage, total


def _dvfs_levels_from_workload(workload: np.ndarray) -> np.ndarray:
    """Same six-threshold workload-to-frequency policy as dvfs_model.m."""
    # MATLAB thresholds: <= .25, <= .45, <= .60, <= .75, <= .90, else.
    return np.select(
        [workload <= 0.25, workload <= 0.45, workload <= 0.60,
         workload <= 0.75, workload <= 0.90],
        [1, 2, 3, 4, 5],
        default=6,
    ).astype(int)


def _assemble_result(
    name: str,
    time: np.ndarray,
    workload: np.ndarray,
    temperature: np.ndarray,
    frequency: np.ndarray,
    voltage: np.ndarray,
    power_total: np.ndarray,
    thermal_limit: float,
    diagnostics: Dict | None = None,
) -> Dict:
    total_power = power_total.sum(axis=1)
    dt = float(np.mean(np.diff(time))) if len(time) > 1 else 0.1
    return {
        "name": name,
        "time": time.copy(),
        "workload": workload.copy(),
        "T": temperature,
        "frequency": frequency,
        "voltage": voltage,
        "power_total": power_total,
        "total_power": total_power,
        "peak_temperature": float(np.max(temperature)),
        "mean_temperature": float(np.mean(temperature)),
        "average_total_power": float(np.mean(total_power)),
        "energy_j": float(_trapz(total_power, time)),
        "violation_samples_pct": float(100.0 * np.mean(temperature > thermal_limit)),
        "violation_duration_s": float(np.sum(np.any(temperature > thermal_limit, axis=1)) * dt),
        "throughput_proxy": float(_trapz(np.sum(workload * frequency, axis=1), time)),
        "peak_temperature_by_core": np.max(temperature, axis=0),
        "mean_temperature_by_core": np.mean(temperature, axis=0),
        "average_power_by_core": np.mean(power_total, axis=0),
        "diagnostics": diagnostics or {},
    }


def run_open_loop(
    time: np.ndarray, workload: np.ndarray, cfg: SimulationConfig
) -> Dict:
    """Open-loop workload-based DVFS, equivalent to integrated_plant.m."""
    n = len(time)
    dt = float(np.mean(np.diff(time)))
    levels = _dvfs_levels_from_workload(workload)
    frequency = FREQUENCY_LEVELS[levels - 1]
    voltage = VOLTAGE_LEVELS[levels - 1]
    power_dynamic = workload * (cfg.effective_capacitance * voltage**2 * frequency)
    power_total = power_dynamic + cfg.leakage_power
    temperature = np.zeros((n, 4), dtype=float)
    temperature[0, :] = cfg.initial_temp
    for k in range(n - 1):
        temperature[k + 1, :] = _thermal_step(temperature[k, :], power_total[k, :], dt, cfg)
    return _assemble_result(
        "Open-loop DVFS", time, workload, temperature, frequency, voltage,
        power_total, cfg.thermal_limit,
    )


def run_reactive(
    time: np.ndarray, workload: np.ndarray, cfg: SimulationConfig
) -> Dict:
    """Reactive hysteresis controller, following reactive_controller.m."""
    n = len(time)
    dt = float(np.mean(np.diff(time)))
    interval_steps = max(1, int(round(cfg.reactive_interval_s / dt)))
    temperature = np.zeros((n, 4), dtype=float)
    temperature[0, :] = cfg.initial_temp
    levels = np.full(4, 3, dtype=int)
    frequency = np.zeros((n, 4), dtype=float)
    voltage = np.zeros((n, 4), dtype=float)
    power_total = np.zeros((n, 4), dtype=float)
    for k in range(n):
        if k % interval_steps == 0:
            for i in range(4):
                if temperature[k, i] > cfg.reactive_high:
                    levels[i] = max(1, levels[i] - 1)
                elif temperature[k, i] < cfg.reactive_low:
                    levels[i] = min(6, levels[i] + 1)
        frequency[k, :], voltage[k, :], power_total[k, :] = _power_for_levels(workload[k, :], levels, cfg)
        if k < n - 1:
            temperature[k + 1, :] = _thermal_step(temperature[k, :], power_total[k, :], dt, cfg)
    return _assemble_result(
        "Reactive control", time, workload, temperature, frequency, voltage,
        power_total, cfg.thermal_limit,
    )


def run_mpc(
    time: np.ndarray, workload: np.ndarray, cfg: SimulationConfig
) -> Dict:
    """Coordinate-search MPC implementation following mpc_controller.m."""
    n = len(time)
    dt = float(np.mean(np.diff(time)))
    horizon = max(1, int(cfg.mpc_horizon_steps))
    control_steps = max(1, int(cfg.mpc_control_interval_steps))
    temperature = np.zeros((n, 4), dtype=float)
    temperature[0, :] = cfg.initial_temp
    frequency_level = np.full(4, 3, dtype=int)
    frequency = np.zeros((n, 4), dtype=float)
    voltage = np.zeros((n, 4), dtype=float)
    power_total = np.zeros((n, 4), dtype=float)
    no_feasible_candidate = np.zeros(n, dtype=bool)
    predicted_peak_temperature = np.full((n, 4), np.nan, dtype=float)

    for k in range(n):
        if k == 0 or k % control_steps == 0:
            future_workload = np.mean(workload[k:min(n, k + horizon), :], axis=0)
            for i in range(4):
                best_level = 1
                best_cost = np.inf
                found_feasible = False
                for candidate_level in range(1, len(FREQUENCY_LEVELS) + 1):
                    candidate_levels = frequency_level.copy()
                    candidate_levels[i] = candidate_level
                    candidate_frequency = FREQUENCY_LEVELS[candidate_levels - 1]
                    candidate_voltage = VOLTAGE_LEVELS[candidate_levels - 1]
                    predicted_temp = temperature[k, :].copy()
                    total_cost = 0.0
                    feasible = True
                    peak_prediction = predicted_temp.copy()
                    for _ in range(horizon):
                        p_dynamic = future_workload * (
                            cfg.effective_capacitance * candidate_voltage**2 * candidate_frequency
                        )
                        p = p_dynamic + cfg.leakage_power
                        predicted_temp = _thermal_step(predicted_temp, p, dt, cfg)
                        peak_prediction = np.maximum(peak_prediction, predicted_temp)
                        if np.any(predicted_temp > cfg.thermal_limit):
                            feasible = False
                            break
                        temperature_cost = cfg.weight_temperature * np.sum(
                            np.maximum(predicted_temp - cfg.soft_temp_target, 0.0) ** 2
                        )
                        power_cost = cfg.weight_power * np.sum(p)
                        performance_loss = np.sum(
                            future_workload * (1.0 - candidate_frequency / np.max(FREQUENCY_LEVELS))
                        )
                        performance_cost = cfg.weight_performance * performance_loss
                        switching_cost = cfg.weight_switching * np.sum(
                            np.abs(candidate_levels - frequency_level)
                        )
                        total_cost += temperature_cost + power_cost + performance_cost + switching_cost
                    if feasible and total_cost < best_cost:
                        best_cost = total_cost
                        best_level = candidate_level
                        found_feasible = True
                        predicted_peak_temperature[i, :] = peak_prediction
                if found_feasible:
                    frequency_level[i] = best_level
                else:
                    frequency_level[i] = 1
                    no_feasible_candidate[k] = True

        frequency[k, :], voltage[k, :], power_total[k, :] = _power_for_levels(
            workload[k, :], frequency_level, cfg
        )
        if k < n - 1:
            temperature[k + 1, :] = _thermal_step(temperature[k, :], power_total[k, :], dt, cfg)

    diagnostics = {
        "no_feasible_candidate": no_feasible_candidate,
        "control_updates_without_feasible_candidate": int(no_feasible_candidate.sum()),
        "frequency_usage_pct": np.array([
            100 * np.mean(np.isclose(frequency, level)) for level in FREQUENCY_LEVELS
        ]),
        "predicted_peak_temperature": predicted_peak_temperature,
    }
    return _assemble_result(
        "Predictive MPC", time, workload, temperature, frequency, voltage,
        power_total, cfg.thermal_limit, diagnostics=diagnostics,
    )


def run_all_controllers(
    time: np.ndarray, workload: np.ndarray, cfg: SimulationConfig
) -> Dict[str, Dict]:
    """Run all three simulation strategies against the identical workload."""
    time = np.asarray(time, dtype=float).reshape(-1)
    workload = np.asarray(workload, dtype=float)
    if len(time) < 2:
        raise ValueError("Simulation needs at least two time samples.")
    if workload.shape != (len(time), 4):
        raise ValueError(f"Workload must have shape ({len(time)}, 4), found {workload.shape}.")
    if not np.all(np.isfinite(workload)) or np.any((workload < 0) | (workload > 1)):
        raise ValueError("Every workload must be a finite value between 0 and 1.")
    if not np.all(np.diff(time) > 0):
        raise ValueError("Time values must increase strictly.")
    if cfg.reactive_low >= cfg.reactive_high:
        raise ValueError("Reactive low threshold must be below the high threshold.")
    if cfg.soft_temp_target >= cfg.thermal_limit:
        raise ValueError("The MPC soft temperature target should be below the hard thermal limit.")
    return {
        "Open-loop DVFS": run_open_loop(time, workload, cfg),
        "Reactive control": run_reactive(time, workload, cfg),
        "Predictive MPC": run_mpc(time, workload, cfg),
    }


def comparison_summary(results: Dict[str, Dict], thermal_limit: float) -> pd.DataFrame:
    rows = []
    for name, r in results.items():
        rows.append({
            "Controller": name,
            "Peak temperature (°C)": r["peak_temperature"],
            "Mean temperature (°C)": r["mean_temperature"],
            "Average total power (W)": r["average_total_power"],
            "Energy (J)": r["energy_j"],
            "Thermal violation samples (%)": r["violation_samples_pct"],
            "Violation duration (s)": r["violation_duration_s"],
            "Throughput proxy (GHz·workload·s)": r["throughput_proxy"],
            "Thermal margin (°C)": thermal_limit - r["peak_temperature"],
        })
    return pd.DataFrame(rows)


def timeseries_frame(results: Dict[str, Dict]) -> pd.DataFrame:
    """Flatten all signals into one wide CSV-ready data frame."""
    first = next(iter(results.values()))
    df = pd.DataFrame({"Time_s": first["time"]})
    for name, r in results.items():
        key = name.replace(" ", "_").replace("-", "_")
        df[f"{key}_PeakTemp_C"] = np.max(r["T"], axis=1)
        df[f"{key}_TotalPower_W"] = r["total_power"]
        for i in range(4):
            df[f"{key}_Core{i+1}_Temp_C"] = r["T"][:, i]
            df[f"{key}_Core{i+1}_Frequency_GHz"] = r["frequency"][:, i]
            df[f"{key}_Core{i+1}_Voltage_V"] = r["voltage"][:, i]
    for i in range(4):
        df[f"Workload_Core{i+1}_fraction"] = first["workload"][:, i]
    return df
