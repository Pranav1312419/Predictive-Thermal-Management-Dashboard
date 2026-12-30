@echo off
setlocal
cd /d "%~dp0"

where py >nul 2>nul
if %errorlevel%==0 (
  set "PYTHON=py"
) else (
  set "PYTHON=python"
)

if not exist ".venv\Scripts\python.exe" (
  echo [1/3] Creating a private Python environment...
  %PYTHON% -m venv .venv
  if errorlevel 1 goto :error
)

if not exist ".venv\Scripts\python.exe" goto :error

echo [2/3] Checking/installing dashboard dependencies. Internet is needed for the first setup.
".venv\Scripts\python.exe" -m pip install --upgrade pip
if errorlevel 1 goto :error
".venv\Scripts\python.exe" -m pip install -r requirements.txt
if errorlevel 1 goto :error

echo [3/3] Starting the dashboard in your browser...
".venv\Scripts\python.exe" -m streamlit run app.py
if errorlevel 1 goto :error
goto :eof

:error
echo.
echo Setup or launch failed. Check that Python 3.10+ is installed and available on PATH.
echo You can also follow README.md for manual setup.
pause
