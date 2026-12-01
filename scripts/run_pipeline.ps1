<#
.SYNOPSIS
    One-shot two-stage pipeline: preview -> pick up the new mp4 -> refine to 1080p.

.DESCRIPTION
    On RTX 4090 this took about 1h33m end to end (1h17m preview + 15m31s refiner).

.EXAMPLE
    .\run_pipeline.ps1
#>
[CmdletBinding()]
param(
    [string]$WanGP,
    [string]$PreviewConfig,
    [string]$OutputDir,
    [int]$Profile = 4
)

. (Join-Path $PSScriptRoot '_common.ps1')

$w = Resolve-WanGP $WanGP
Set-WanGPEnv $w
if (-not $OutputDir) { $OutputDir = Join-Path $w 'outputs' }
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$before = @(Get-ChildItem -LiteralPath $OutputDir -Filter '*.mp4' -File -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty FullName)

Write-Host "===== Stage 1 / preview =====" -ForegroundColor Magenta
$p1 = @{ WanGP = $w; OutputDir = $OutputDir; Profile = $Profile }
if ($PreviewConfig) { $p1.Config = $PreviewConfig }
& (Join-Path $PSScriptRoot 'run_preview.ps1') @p1

$preview = Get-ChildItem -LiteralPath $OutputDir -Filter '*.mp4' -File |
    Where-Object { $_.FullName -notin $before } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (-not $preview) { throw "preview produced no new mp4 in $OutputDir" }

Write-Host ""
Write-Host "===== Stage 2 / refiner =====" -ForegroundColor Magenta
& (Join-Path $PSScriptRoot 'run_refiner.ps1') -PreviewVideo $preview.FullName -WanGP $w -OutputDir $OutputDir -Profile $Profile

Write-Host ""
Write-Host "[DONE] preview : $($preview.FullName)" -ForegroundColor Green
