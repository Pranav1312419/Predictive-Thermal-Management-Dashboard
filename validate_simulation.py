"""Smoke test: compare Python results with the saved MATLAB traces in the bundle."""
from pathlib import Path
import numpy as np
from scipy.io import loadmat

from simulation import SimulationConfig, load_bundled_workload, run_all_controllers

ROOT = Path(__file__).resolve().parent
MAT_DIR = ROOT / "original_matlab_project" / "pranav"
EXPECTED = {
    "Open-loop DVFS": "integrated_plant_data.mat",
    "Reactive control": "reactive_results.mat",
    "Predictive MPC": "mpc_results.mat",
}


def main():
    time, workload = load_bundled_workload(ROOT)
    results = run_all_controllers(time, workload, SimulationConfig())
    for controller, filename in EXPECTED.items():
        saved = loadmat(MAT_DIR / filename)
        current = results[controller]
        for signal in ("T", "frequency", "power_total"):
            if not np.allclose(current[signal], saved[signal], rtol=0, atol=1e-10):
                raise AssertionError(f"{controller}: {signal} does not match the bundled MATLAB result.")
        print(
            f"PASS — {controller}: peak temperature={current['peak_temperature']:.4f} °C, "
            f"average total power={current['average_total_power']:.4f} W"
        )
    print("All three controller traces match the saved MATLAB outputs.")


if __name__ == "__main__":
    main()
