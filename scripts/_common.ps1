# Shared helpers for the Magi2 sample workflows. Dot-source, do not run directly.

$ErrorActionPreference = 'Stop'

function Resolve-WanGP {
    param([string]$Path)

    if ($Path) {
        if (Test-Path -LiteralPath (Join-Path $Path 'wgp.py')) { return (Resolve-Path -LiteralPath $Path).Path }
        throw "Not a WanGP folder (no wgp.py): $Path"
    }
    if ($env:WANGP_HOME -and (Test-Path -LiteralPath (Join-Path $env:WANGP_HOME 'wgp.py'))) {
        return (Resolve-Path -LiteralPath $env:WANGP_HOME).Path
    }
    # repo root -> sibling WanGP folder
    $guess = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'WanGP'
    if (Test-Path -LiteralPath (Join-Path $guess 'wgp.py')) { return (Resolve-Path -LiteralPath $guess).Path }

    throw "Cannot locate WanGP. Pass -WanGP <path to WanGP> or set WANGP_HOME."
}

function Set-WanGPEnv {
    param([string]$WanGP)

    $env:HF_ENDPOINT = 'https://hf-mirror.com'
    $env:HF_HUB_DISABLE_XET = '1'
    $env:PYTORCH_CUDA_ALLOC_CONF = 'expandable_segments:True'
    if (-not $env:HF_HOME) {
        $env:HF_HOME = Join-Path (Split-Path -Parent $WanGP) 'models\hf_cache'
    }
    if (-not $env:TRITON_CACHE_DIR) {
        $env:TRITON_CACHE_DIR = Join-Path $env:LOCALAPPDATA 'Temp\triton_cache'
    }
}

function Assert-GpuFree {
    param([int]$ThresholdMB = 2000)

    $nvsmi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if (-not $nvsmi) { return }
    $used = & nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>$null | Select-Object -First 1
    if (-not $used) { return }
    $used = [int]$used.Trim()
    if ($used -gt $ThresholdMB) {
        Write-Host "[WARN] GPU already uses ${used} MiB." -ForegroundColor Yellow
        Write-Host "       Other processes were measured to degrade refiner from ~110s/step to ~145s/step" -ForegroundColor Yellow
        Write-Host "       and to push VRAM to the 24 GB ceiling. Close them before a benchmark run." -ForegroundColor Yellow
    }
}

function Invoke-WanGPProcess {
    param(
        [Parameter(Mandatory)][string]$WanGP,
        [Parameter(Mandatory)][string]$JsonPath,
        [string]$OutputDir,
        [int]$Profile = 4
    )

    $py = Join-Path $WanGP '.venv\Scripts\python.exe'
    if (-not (Test-Path -LiteralPath $py)) {
        throw "python not found: $py  (create the venv first -- see docs/deploy.md)"
    }

    $argv = @('wgp.py', '--process', $JsonPath, '--profile', $Profile, '--verbose', '2')
    if ($OutputDir) { $argv += @('--output-dir', $OutputDir) }

    Write-Host "-> $py $($argv -join ' ')" -ForegroundColor Cyan
    Push-Location $WanGP
    try {
        & $py @argv
        if ($LASTEXITCODE -ne 0) { throw "wgp.py exited with code $LASTEXITCODE" }
    }
    finally {
        Pop-Location
    }
}

function Get-LatestVideo {
    param([Parameter(Mandatory)][string]$Dir)

    Get-ChildItem -LiteralPath $Dir -Filter '*.mp4' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}
