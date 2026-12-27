@echo off
setlocal
echo ==================================================
echo   Starting MedOracle Backend Server (FastAPI)
echo ==================================================

cd /d "%~dp0..\backend"

if not exist ".venv\Scripts\python.exe" (
    echo [ERROR] Virtual environment not found at backend\.venv
    echo Please ensure the virtual environment is set up.
    exit /b 1
)

echo Working directory: %CD%
echo Using Python: .venv\Scripts\python.exe

REM 1. Start PostgreSQL service if stopped
sc query postgresql-x64-18 | findstr /C:"RUNNING" >nul 2>&1
if errorlevel 1 (
    echo Starting PostgreSQL service...
    net start postgresql-x64-18 >nul 2>&1
)

REM 2. Start local Redis 8.12.2 if port 6379 is not listening
netstat -ano | findstr /R ":6379 .*LISTENING" >nul 2>&1
if errorlevel 1 (
    if exist "%USERPROFILE%\redis\Redis-8.12.2-Windows-x64-msys2\redis-server.exe" (
        echo Starting Redis 8.12.2 on port 6379...
        start "MedOracle Redis" cmd /k "cd /d "%USERPROFILE%\redis\Redis-8.12.2-Windows-x64-msys2" && redis-server.exe redis.conf"
        timeout /t 2 /nobreak >nul
    )
)

REM 3. Start Celery worker in a separate window
echo Starting Celery worker...
start "MedOracle Celery Worker" cmd /k "cd /d "%CD%" && .venv\Scripts\celery.exe -A app.tasks.celery_app:celery_app worker --loglevel=info --pool=solo"

echo Starting Uvicorn on http://127.0.0.1:8000 ...
echo Press Ctrl+C to stop.
echo.

.venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
