@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if errorlevel 1 (set "PY=python") else (set "PY=py -3")
if not exist ".venv\Scripts\python.exe" (
  %PY% -m venv .venv
  if errorlevel 1 goto failed
  ".venv\Scripts\python.exe" -m pip install -r server\requirements.txt
  if errorlevel 1 (
    rmdir /s /q ".venv"
    goto failed
  )
)
set "GARAGE_STATIC_DIR=%CD%\public"
set "GARAGE_DB=%CD%\server\data\garage.sqlite3"
echo Tarayicida http://localhost:8000 adresini ac.
echo Pencere acik kalmali. Durdurmak icin Ctrl+C.
cd server
"..\.venv\Scripts\python.exe" -m uvicorn app:app --host 127.0.0.1 --port 8000 --workers 1 --ws-max-size 8192 --no-access-log
if errorlevel 1 goto failed
exit /b 0
:failed
echo Baslatilamadi. Python 3.10 veya ustunun kurulu oldugunu kontrol et.
pause
exit /b 1
