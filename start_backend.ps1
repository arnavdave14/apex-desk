# ============================================================
# ApexDesk Backend Startup Script
# Run this ONCE as Administrator before starting the app
# ============================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   ApexDesk Backend Startup Script" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# --- Step 1: Check if uvicorn already running ---
Write-Host "[1/2] Checking if backend (port 8000) is responsive..." -ForegroundColor Yellow
$isBackendAlive = $false
try {
    $resp = Invoke-WebRequest -Uri "http://127.0.0.1:8000/docs" -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
    if ($resp.StatusCode -eq 200) {
        $isBackendAlive = $true
    }
} catch {
    $isBackendAlive = $false
}

if ($isBackendAlive) {
    Write-Host "    ✅ Backend is running and responsive on port 8000." -ForegroundColor Green
    Write-Host "    Swagger UI: http://127.0.0.1:8000/docs" -ForegroundColor Cyan
} else {
    # If port 8000 is occupied by a stale or hung process, kill it
    $portCheck = netstat -ano | findstr "LISTENING" | findstr ":8000"
    if ($portCheck) {
        Write-Host "    ⚠️ Port 8000 is occupied by a non-responsive process. Cleaning up..." -ForegroundColor Yellow
        $lines = $portCheck -split "`n"
        foreach ($line in $lines) {
            $parts = ($line.Trim() -split "\s+")
            if ($parts.Length -ge 5) {
                $pidToKill = $parts[-1]
                Stop-Process -Id $pidToKill -Force -ErrorAction SilentlyContinue
            }
        }
        Start-Sleep -Seconds 1
    }

    # --- Step 2: Start Uvicorn Backend ---
    Write-Host "    Starting uvicorn...`n" -ForegroundColor Yellow
    Write-Host "[2/2] Starting FastAPI backend (SQLite mode)..." -ForegroundColor Yellow
    Write-Host "    Swagger UI will be available at: http://127.0.0.1:8000/docs`n" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "    Press Ctrl+C to stop the backend" -ForegroundColor White
    Write-Host "========================================`n" -ForegroundColor Cyan

    Set-Location "$PSScriptRoot\backend_python"
    & ".\venv\Scripts\Activate.ps1"
    $env:OPENBLAS_NUM_THREADS = "1"
    $env:OMP_NUM_THREADS = "1"
    $env:MKL_NUM_THREADS = "1"
    $env:NUMEXPR_NUM_THREADS = "1"
    uvicorn main:app --reload --host 127.0.0.1 --port 8000
}

