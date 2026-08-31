@echo off
title ApexDesk Backend Server
cd /d "%~dp0backend_python"
echo ========================================================
echo Starting ApexDesk FastAPI Backend on http://127.0.0.1:8000
echo ========================================================
.\venv\Scripts\python.exe -m uvicorn main:app --reload --host 127.0.0.1 --port 8000
pause
