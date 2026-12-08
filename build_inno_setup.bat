@echo off
title Build ApexDesk Inno Setup Installer
cd /d "%~dp0"

echo ========================================================
echo Building ApexDesk Enterprise Windows Setup Installer
echo ========================================================

:: Detect Inno Setup Compiler ISCC.exe
set "ISCC="
if exist "%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe" (
    set "ISCC=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
) else if exist "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" (
    set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
) else if exist "%ProgramFiles%\Inno Setup 6\ISCC.exe" (
    set "ISCC=%ProgramFiles%\Inno Setup 6\ISCC.exe"
)

if "%ISCC%"=="" (
    echo [ERROR] Inno Setup Compiler (ISCC.exe) not found!
    echo Please install Inno Setup 6 from https://jrsoftware.org/isdl.php
    pause
    exit /b 1
)

echo Using Inno Setup Compiler: "%ISCC%"

:: Ensure x64 VC++ runtime DLLs are bundled alongside the executable
set "RELEASE_DIR=%~dp0build\windows\x64\runner\Release"
if exist "%RELEASE_DIR%" (
    for %%D in (msvcp140.dll vcruntime140.dll vcruntime140_1.dll) do (
        if not exist "%RELEASE_DIR%\%%D" (
            if exist "%SystemRoot%\System32\%%D" (
                echo Bundling missing VC++ runtime DLL: %%D
                copy /y "%SystemRoot%\System32\%%D" "%RELEASE_DIR%\%%D" >nul
            )
        )
    )
)

echo Compiling installer script: installer\apexdesk_setup.iss
echo.

"%ISCC%" "installer\apexdesk_setup.iss"

if %ERRORLEVEL% EQU 0 (
    echo.
    echo ========================================================
    echo [SUCCESS] Windows Installer created successfully!
    echo Output directory: %~dp0installer_output
    echo Output installer:  %~dp0installer_output\ApexDesk_Windows_Setup_v1.0.0.exe
    echo ========================================================
) else (
    echo.
    echo [ERROR] Inno Setup compilation failed with error code %ERRORLEVEL%.
)

pause
