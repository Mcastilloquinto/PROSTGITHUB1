@echo off
rem Starts the PROSTv2 run interface and opens it in the browser. Close this window to stop it.
rem Needs Python 3 with PyYAML and jsonschema (the same as the model's tools) and Stata.
cd /d "%~dp0.."
set "PY="
where py >nul 2>nul && set "PY=py -3"
if not defined PY where python >nul 2>nul && set "PY=python"
if not defined PY if exist "%LOCALAPPDATA%\Python\pythoncore-3.14-64\python.exe" set "PY=%LOCALAPPDATA%\Python\pythoncore-3.14-64\python.exe"
if not defined PY (
  echo Python 3 was not found. Install it from python.org, then: python -m pip install pyyaml jsonschema
  pause
  exit /b 1
)
%PY% interface\server.py
pause
