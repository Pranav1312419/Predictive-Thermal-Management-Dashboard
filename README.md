# Thermal Management Lab — Local Dashboard

A local interactive dashboard for the supplied four-core processor thermal-management simulation. It compares:

- **Open-loop DVFS** — workload-driven frequency/voltage selection.
- **Reactive control** — temperature-threshold-based DVFS.
- **Predictive MPC** — workload-aware coordinate-search MPC.

The dashboard preserves the original MATLAB source and result files in `original_matlab_project/pranav/`. It reads the original `workload_data.mat` as its default input. The Python controller implementations reproduce the bundled default MATLAB results exactly for the principal temperature, frequency, and power traces. `validate_simulation.py` is included as a quick comparison test.

> **Model caveat:** The original scripts identify the thermal/power parameters as illustrative rather than calibrated processor specifications. Outputs are for educational simulation and relative controller comparison, not a real CPU thermal-safety guarantee. The throughput figure is only a proxy.

## Easiest way to launch on Windows

1. Extract the full dashboard ZIP to a normal folder, for example `C:\Users\YourName\Desktop\ThermalManagementDashboard`.
2. Install **Python 3.10 or newer** from [python.org](https://www.python.org/downloads/) if Python is not already available. On the installer screen, enable **Add Python to PATH**.
3. Double-click `run_dashboard.bat`.
4. On the first launch, it creates a project-specific `.venv` and installs the packages listed in `requirements.txt`. Internet access is required for that one-time dependency installation.
5. When Streamlit starts, it normally opens the dashboard in your browser. If it does not, open the local URL printed in the terminal, usually `http://localhost:8501`.
6. To stop the dashboard, focus the terminal and press **Ctrl+C**.

Optional: run `python validate_simulation.py` in the same environment to compare the reproduced controller traces against the original saved MATLAB outputs.

After the first install, start it again by double-clicking `run_dashboard.bat`. The app runs on your own computer; it is not deployed to a cloud server.

## Manual launch (Windows, macOS, or Linux)

Open a terminal in the extracted project directory and run:

```bash
python -m venv .venv
```

Activate the environment:

**Windows Command Prompt**

```bat
.venv\Scripts\activate.bat
```

**Windows PowerShell**

```powershell
.venv\Scripts\Activate.ps1
```

**macOS/Linux**

```bash
source .venv/bin/activate
```

Then install and start:

```bash
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
python -m streamlit run app.py
```

## Using the dashboard

1. Choose the simulation duration and workload scenario in the sidebar.
2. For a spike experiment, use **Sudden workload spike** and set its start/end times and workload intensity.
3. Adjust the thermal plant or controller parameters if you want to explore their effect. The sampling interval and DVFS levels are retained from the original project.
4. Press **Run / refresh simulation**. All three controllers receive the same workload so the comparison is fair.
5. Review the comparison table, thermal response, power, frequency choices, and workload charts in the tabs.
6. Download the time-series CSV, summary CSV, or MATLAB-compatible `.mat` results from **Workload & exports**.

## Output files

After the dashboard runs, it writes to `outputs/`:

- `dashboard_timeseries.csv` — per-core temperatures, frequencies, voltages, power, peak temperature and workload.
- `dashboard_summary.csv` — controller comparison metrics.
- `dashboard_workload.csv` — the input workload used for that run.
- `dashboard_results.mat` — result arrays that can be loaded from MATLAB using `load('dashboard_results.mat')`.

Generated outputs are kept separate; the original MAT files are not overwritten.

## How the files are organised

- `app.py` — Streamlit dashboard UI, charts, settings, and exports.
- `simulation.py` — Python thermal plant and controller simulation engine.
- `requirements.txt` — Python packages required to run the dashboard.
- `run_dashboard.bat` — one-click Windows setup and launcher.
- `original_matlab_project/pranav/` — all files extracted from the supplied ZIP, including original `.m`, `.mat`, `.csv`, `.png` files and `spike_test_backup/`.
- `original_matlab_project.zip` — original uploaded MATLAB ZIP copied into the bundle.

## Troubleshooting

- **Python is not recognised:** install Python 3.10+ and enable “Add Python to PATH”, then close/reopen the terminal.
- **PowerShell blocks activation:** use Command Prompt, or run the commands in the manual steps without activating by calling `.venv\\Scripts\\python.exe -m pip ...` and `.venv\\Scripts\\python.exe -m streamlit run app.py`.
- **Port 8501 is busy:** run `python -m streamlit run app.py --server.port 8502` from the activated environment, then open `http://localhost:8502`.
- **Offline computer:** package installation requires access to the Python package index unless the required wheels are obtained beforehand. The simulation itself does not need internet once dependencies are installed.
- **MATLAB:** not required to launch this dashboard. The original MATLAB scripts are included for reference or for running the project separately in MATLAB/Octave where supported.
