# ============================================================
# ApexDesk Backend Startup Script
# Run this ONCE as Administrator before starting the app
# ============================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ApexDesk Backend Startup Script" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# --- Step 1: Start PostgreSQL ---
Write-Host "[1/3] Checking PostgreSQL..." -ForegroundColor Yellow
$pgService = Get-Service -Name "postgresql-x64-17" -ErrorAction SilentlyContinue

if ($null -eq $pgService) {
    Write-Host "    ❌ PostgreSQL service not found! Please install PostgreSQL 17." -ForegroundColor Red
} elseif ($pgService.Status -eq "Running") {
    Write-Host "    ✅ PostgreSQL already running." -ForegroundColor Green
} else {
    Write-Host "    Starting PostgreSQL..." -ForegroundColor Yellow
    try {
        Start-Service postgresql-x64-17
        Start-Sleep -Seconds 3
        $status = (Get-Service postgresql-x64-17).Status
        if ($status -eq "Running") {
            Write-Host "    ✅ PostgreSQL started successfully!" -ForegroundColor Green
        } else {
            Write-Host "    ❌ PostgreSQL failed to start. Run as Administrator!" -ForegroundColor Red
        }
    } catch {
        Write-Host "    ❌ Error: $_" -ForegroundColor Red
        Write-Host "    ➡  Please run this script as Administrator." -ForegroundColor Yellow
    }
}

# --- Step 2: Check if uvicorn already running ---
Write-Host "`n[2/3] Checking if backend (port 8000) is already running..." -ForegroundColor Yellow
$portCheck = netstat -ano | findstr "LISTENING" | findstr ":8000"
if ($portCheck) {
    Write-Host "    ✅ Backend already running on port 8000." -ForegroundColor Green
    Write-Host "    Swagger UI: http://127.0.0.1:8000/docs" -ForegroundColor Cyan
} else {
    # --- Step 3: Start Uvicorn Backend ---
    Write-Host "    Backend not running. Starting uvicorn...`n" -ForegroundColor Yellow
    Write-Host "[3/3] Starting FastAPI backend..." -ForegroundColor Yellow
    Write-Host "    Swagger UI will be available at: http://127.0.0.1:8000/docs`n" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "    Press Ctrl+C to stop the backend" -ForegroundColor White
    Write-Host "========================================`n" -ForegroundColor Cyan

    Set-Location "$PSScriptRoot\backend_python"
    & ".\venv\Scripts\Activate.ps1"
    uvicorn main:app --reload --host 127.0.0.1 --port 8000
}
