@echo off
setlocal enabledelayedexpansion

title ApexDesk Project - Automated Setup
echo ========================================================
echo         ApexDesk Project Setup & Installation
echo ========================================================
echo.

:: 1. Check Python
echo [1/4] Checking Python installation...
python --version >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Python is not installed or not in PATH!
    echo Please install Python 3.10+ from https://www.python.org/
    pause
    exit /b 1
)
python --version

:: 2. Setup Python Virtual Environment
echo.
echo [2/4] Setting up Python Virtual Environment (backend_python\venv)...
cd /d "%~dp0backend_python"

if not exist "venv" (
    echo Creating virtual environment...
    python -m venv venv
    if %errorlevel% neq 0 (
        echo [ERROR] Failed to create virtual environment!
        pause
        exit /b 1
    )
    echo Virtual environment created.
) else (
    echo Virtual environment already exists.
)

:: Activate and install requirements
echo Installing backend dependencies...
call .\venv\Scripts\activate.bat
python -m pip install --upgrade pip
if exist "requirements.txt" (
    pip install -r requirements.txt
)
pip install "uvicorn[standard]" websockets

:: Create .env if not exists
if not exist ".env" (
    if exist ".env.example" (
        echo Creating .env from .env.example...
        copy .env.example .env >nul
        echo .env created. Please configure your PostgreSQL password in backend_python\.env
    )
)

:: 3. Setup Flutter Frontend
echo.
echo [3/4] Setting up Flutter Frontend...
cd /d "%~dp0"
flutter --version >nul 2>&1
if %errorlevel% neq 0 (
    echo [WARNING] Flutter command not found in PATH.
    echo If running Flutter frontend, please install Flutter SDK.
) else (
    echo Running flutter pub get...
    call flutter pub get
)

:: 4. Completion
echo.
echo ========================================================
echo                 Setup Completed Successfully!
echo ========================================================
echo.
echo Next Steps:
echo 1. Ensure PostgreSQL is running and database 'apexdesk' is created.
echo 2. Verify settings in 'backend_python\.env'
echo 3. Start Backend: Run 'start_backend.bat'
echo 4. Start Frontend: Run 'flutter run' or launch in IDE
echo.
pause
