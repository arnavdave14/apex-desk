@echo off
:: Batch script to allow ApexDesk FastAPI port 8000 through Windows Firewall
echo ========================================================
echo Adding Windows Firewall Rule for ApexDesk Port 8000
echo ========================================================
netsh advfirewall firewall add rule name="ApexDesk Backend Port 8000" dir=in action=allow protocol=TCP localport=8000 profile=any
if %ERRORLEVEL% EQU 0 (
    echo.
    echo [SUCCESS] Port 8000 has been opened in Windows Firewall!
    echo Other devices on your Wi-Fi can now connect to http://192.168.1.13:8000
) else (
    echo.
    echo [ERROR] Please right-click this file and select "Run as administrator".
)
echo.
pause
