@echo off
title ApexDesk Backend Server
cd /d "%~dp0backend_python"
echo ========================================================
echo Starting ApexDesk FastAPI Backend
echo Local Access: http://127.0.0.1:8000
echo Network Access (Wi-Fi): http://192.168.1.13:8000
echo ========================================================
.\venv\Scripts\python.exe -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
pause
