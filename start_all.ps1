param(
    [ValidateSet("windows", "chrome", "edge")]
    [string]$Target = "windows"
)

$ErrorActionPreference = "Stop"
$RootDir = $PSScriptRoot
$BackendDir = Join-Path $RootDir "backend_python"
$PythonExe = Join-Path $BackendDir "venv\Scripts\python.exe"

Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "   ApexDesk Full-Stack Launcher (Backend + Frontend)" -ForegroundColor Cyan
Write-Host "========================================================`n" -ForegroundColor Cyan

if (-not (Test-Path $PythonExe)) {
    Write-Host "[ERROR] Python venv not found at: $PythonExe" -ForegroundColor Red
    exit 1
}

function Test-BackendHealthy {
    try {
        $resp = Invoke-WebRequest -Uri "http://127.0.0.1:8000/health" -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
        return ($resp.StatusCode -eq 200)
    } catch {
        return $false
    }
}

$backendProcess = $null
$startedByScript = $false

try {
    Write-Host "[1/3] Checking backend on http://127.0.0.1:8000 ..." -ForegroundColor Yellow
    if (Test-BackendHealthy) {
        Write-Host "    Backend is already running on port 8000 (reusing existing instance)." -ForegroundColor Green
        Write-Host "    Note: OTP logs for reused instance appear in backend_python\latest_otp.txt." -ForegroundColor DarkGray
    } else {
        # Clean up any hung/stale process occupying port 8000
        $listeners = Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue
        foreach ($conn in $listeners) {
            if ($conn.OwningProcess -gt 0) {
                Write-Host "    Stopping stale listener PID $($conn.OwningProcess) on port 8000..." -ForegroundColor Yellow
                & taskkill /PID $conn.OwningProcess /T /F *> $null
            }
        }

        Write-Host "[2/3] Starting FastAPI backend (uvicorn --reload)..." -ForegroundColor Yellow
        $env:PYTHONUNBUFFERED = "1"
        $env:OPENBLAS_NUM_THREADS = "1"
        $env:OMP_NUM_THREADS = "1"
        $env:MKL_NUM_THREADS = "1"
        $env:NUMEXPR_NUM_THREADS = "1"

        $backendProcess = Start-Process `
            -FilePath $PythonExe `
            -ArgumentList "-m", "uvicorn", "main:app", "--reload", "--host", "127.0.0.1", "--port", "8000" `
            -WorkingDirectory $BackendDir `
            -NoNewWindow `
            -PassThru

        $startedByScript = $true

        $ready = $false
        for ($i = 0; $i -lt 40; $i++) {
            if ($backendProcess.HasExited) {
                Write-Host "[ERROR] Backend exited unexpectedly (code $($backendProcess.ExitCode))." -ForegroundColor Red
                exit 1
            }
            if (Test-BackendHealthy) {
                $ready = $true
                break
            }
            Start-Sleep -Milliseconds 500
        }

        if (-not $ready) {
            Write-Host "[ERROR] Backend did not become healthy on port 8000 within 20s." -ForegroundColor Red
            exit 1
        }

        Write-Host "    Backend ready: http://127.0.0.1:8000 (streaming logs to terminal)" -ForegroundColor Green
    }

    Write-Host "`n[3/3] Launching Flutter frontend (-d $Target)..." -ForegroundColor Yellow
    Write-Host "    Hot Reload: r | Hot Restart: R | Quit both: q / Ctrl+C`n" -ForegroundColor DarkGray

    Set-Location $RootDir
    & flutter run -d $Target
}
finally {
    if ($startedByScript -and $null -ne $backendProcess -and -not $backendProcess.HasExited) {
        Write-Host "`nStopping backend server (PID $($backendProcess.Id))..." -ForegroundColor Yellow
        & taskkill /PID $backendProcess.Id /T /F *> $null
        Write-Host "Backend stopped cleanly." -ForegroundColor Green
    }
}

