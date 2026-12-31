@echo off
cd /d "%~dp0"

set "PY="
py -3 --version >nul 2>&1 && set "PY=py -3"
if not defined PY (python --version >nul 2>&1 && set "PY=python")
if not defined PY (python3 --version >nul 2>&1 && set "PY=python3")

if not defined PY (
  echo Windows can't find Python from here.
  echo Open this folder in VS Code and run these two lines in its terminal:
  echo   python -m pip install -r requirements.txt
  echo   python spotify_setup.py
  pause
  exit /b
)

%PY% -m pip install --quiet -r requirements.txt
%PY% spotify_setup.py
pause
exit /b
