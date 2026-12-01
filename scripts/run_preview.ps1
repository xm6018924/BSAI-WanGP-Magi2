<#
.SYNOPSIS
    Stage 1: generate a preview clip with Mantis / MAGI-2 on WanGP.

.EXAMPLE
    .\run_preview.ps1
    .\run_preview.ps1 -Config ..\workflows\03_preview_720p_4steps.json
#>
[CmdletBinding()]
param(
    [string]$WanGP,
    [string]$Config,
    [string]$OutputDir,
    [int]$Profile = 4
)

. (Join-Path $PSScriptRoot '_common.ps1')

$w = Resolve-WanGP $WanGP
Set-WanGPEnv $w
Assert-GpuFree

if (-not $Config) {
    $Config = Join-Path (Split-Path -Parent $PSScriptRoot) 'workflows\01_preview_896x512_100steps.json'
}
if (-not (Test-Path -LiteralPath $Config)) { throw "config not found: $Config" }
if (-not $OutputDir) { $OutputDir = Join-Path $w 'outputs' }
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

Write-Host "WanGP  : $w"
Write-Host "Config : $Config"
Write-Host "Output : $OutputDir"
Write-Host ""

Invoke-WanGPProcess -WanGP $w -JsonPath $Config -OutputDir $OutputDir -Profile $Profile

$v = Get-LatestVideo -Dir $OutputDir
if ($v) {
    Write-Host ""
    Write-Host "[OK] preview -> $($v.FullName)  ($([math]::Round($v.Length / 1MB, 2)) MB)" -ForegroundColor Green
    Write-Host "     next: .\run_refiner.ps1 -PreviewVideo `"$($v.FullName)`"" -ForegroundColor Green
}
