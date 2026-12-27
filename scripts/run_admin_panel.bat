@echo off
setlocal
echo ==================================================
echo   Starting MedOracle Full Admin Stack
echo ==================================================

REM Start backend (PostgreSQL + Redis + Celery + FastAPI) if port 8000 is not listening
netstat -ano | findstr /R ":8000 .*LISTENING" >nul 2>&1
if errorlevel 1 (
    start "MedOracle Backend" cmd /k "cd /d "%~dp0.." && scripts\run_backend.bat"
    timeout /t 3 /nobreak >nul
)

cd /d "%~dp0..\frontend\admin_panel"
echo Starting Admin Panel on http://localhost:5174 ...
npm run dev

