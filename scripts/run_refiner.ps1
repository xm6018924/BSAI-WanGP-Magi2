<#
.SYNOPSIS
    Stage 2: refine a finished preview clip to 1080p.

.DESCRIPTION
    Reads the refiner template, injects the preview path into video_guide,
    writes a generated config next to wgp.py and runs it.

.PARAMETER PreviewVideo
    The mp4 produced by run_preview.ps1. Required.

.EXAMPLE
    .\run_refiner.ps1 -PreviewVideo "D:\models\magi2\outputs\preview.mp4"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PreviewVideo,
    [string]$WanGP,
    [string]$Config,
    [string]$OutputDir,
    [int]$Profile = 4
)

. (Join-Path $PSScriptRoot '_common.ps1')

if (-not (Test-Path -LiteralPath $PreviewVideo)) { throw "preview video not found: $PreviewVideo" }
$PreviewVideo = (Resolve-Path -LiteralPath $PreviewVideo).Path

$w = Resolve-WanGP $WanGP
Set-WanGPEnv $w
Assert-GpuFree -ThresholdMB 2000

if (-not $Config) {
    $Config = Join-Path (Split-Path -Parent $PSScriptRoot) 'workflows\02_refiner_1080p_5steps.json'
}
if (-not (Test-Path -LiteralPath $Config)) { throw "config not found: $Config" }
if (-not $OutputDir) { $OutputDir = Join-Path $w 'outputs' }
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$obj = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
foreach ($k in @('_comment', '_note')) {
    if ($obj.PSObject.Properties.Name -contains $k) { $obj.PSObject.Properties.Remove($k) }
}
$obj.video_guide = $PreviewVideo

$generated = Join-Path $w 'magi2_refiner_generated.json'
$obj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $generated -Encoding UTF8

Write-Host "WanGP  : $w"
Write-Host "Preview: $PreviewVideo"
Write-Host "Config : $generated"
Write-Host "Output : $OutputDir"
Write-Host ""
Write-Host "note: output is 1904x1088 (16 px trimmed on the right for alignment), not 1920x1088." -ForegroundColor DarkGray
Write-Host ""

Invoke-WanGPProcess -WanGP $w -JsonPath $generated -OutputDir $OutputDir -Profile $Profile

$v = Get-LatestVideo -Dir $OutputDir
if ($v -and $v.FullName -ne $PreviewVideo) {
    Write-Host ""
    Write-Host "[OK] refined -> $($v.FullName)  ($([math]::Round($v.Length / 1MB, 2)) MB)" -ForegroundColor Green
}
