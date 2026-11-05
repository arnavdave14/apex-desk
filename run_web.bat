@echo off
title ApexDesk Web App
cd /d "%~dp0"
echo ========================================================
echo   Launching ApexDesk Flutter App in Browser Window
echo ========================================================
echo.
flutter run -d chrome
pause
