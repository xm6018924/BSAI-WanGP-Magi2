<#
.SYNOPSIS
    Idempotent patch for WanGP's MoE expert Triton kernel.

.DESCRIPTION
    Upstream shared/kernels/expert_dense_triton.py only uses the 64-row tile on
    sm_120. Ada (sm_89) and Ampere (sm_86) also cap at ~99 KB shared memory per
    block, so the 128-row tile asks for 122880 bytes and Triton refuses to launch:

        out of resource: shared memory, Required 122880, Hardware limit 101376

    This patch widens the condition to (major == 12 or major < 9), which makes
    those GPUs use the 64-row tile and run correctly.

    Safe to run multiple times. Creates a .orig backup on first apply.

.PARAMETER WanGP
    Path to the WanGP root. Auto-detected from the script location if omitted.

.EXAMPLE
    .\apply_patch.ps1
    .\apply_patch.ps1 -WanGP "C:\BSAI\ComfyUI-BSAI_pro_v36_lig\WanGP"
#>
[CmdletBinding()]
param(
    [string]$WanGP
)

$ErrorActionPreference = 'Stop'

if (-not $WanGP) {
    # patches\ -> repo root -> sibling WanGP folder
    $WanGP = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'WanGP'
}

$target = Join-Path $WanGP 'shared\kernels\expert_dense_triton.py'
if (-not (Test-Path -LiteralPath $target)) {
    Write-Host "[FAIL] not found: $target" -ForegroundColor Red
    Write-Host "       pass -WanGP <path to your WanGP folder>" -ForegroundColor Yellow
    exit 1
}

$content = Get-Content -LiteralPath $target -Raw

if ($content -match 'major\s*<\s*9') {
    Write-Host "[SKIP] already patched." -ForegroundColor Green
    exit 0
}

$pattern = 'small_smem\s*=\s*major\s*==\s*12\s*(?=\r?\n)'
if ($content -notmatch $pattern) {
    Write-Host "[FAIL] anchor line not found; WanGP version may differ." -ForegroundColor Red
    Write-Host "       expected: small_smem = major == 12" -ForegroundColor Yellow
    exit 1
}

Copy-Item -LiteralPath $target -Destination "$target.orig" -Force
$patched = $content -replace $pattern, 'small_smem = major == 12 or major < 9'
Set-Content -LiteralPath $target -Value $patched -Encoding UTF8 -NoNewline

Write-Host "[OK] patched: $target" -ForegroundColor Green
Write-Host "     backup -> $target.orig"
