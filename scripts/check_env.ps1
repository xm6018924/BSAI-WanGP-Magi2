<#
.SYNOPSIS
    Sanity check before running the sample workflows.

.DESCRIPTION
    Verifies the WanGP install, the Python env, the GPU, the MoE kernel patch
    and the model files this workflow needs.
#>
[CmdletBinding()]
param([string]$WanGP)

. (Join-Path $PSScriptRoot '_common.ps1')

function Show([string]$State, [string]$Text) {
    $color = switch ($State) { 'OK' { 'Green' } 'WARN' { 'Yellow' } 'FAIL' { 'Red' } default { 'Gray' } }
    Write-Host ("  [{0,-4}] {1}" -f $State, $Text) -ForegroundColor $color
}

Write-Host ""
Write-Host "WanGP install" -ForegroundColor Cyan
try {
    $w = Resolve-WanGP $WanGP
    Show OK $w
}
catch {
    Show FAIL $_.Exception.Message
    exit 1
}

Write-Host ""
Write-Host "Python env" -ForegroundColor Cyan
$py = Join-Path $w '.venv\Scripts\python.exe'
if (Test-Path -LiteralPath $py) {
    Show OK "python: $py"
    $info = & $py -c "import sys, torch, mmgp; print(sys.version.split()[0]); print(torch.__version__); print(getattr(mmgp,'__version__','?'))" 2>&1
    if ($LASTEXITCODE -eq 0) {
        $lines = @($info | Where-Object { $_ -and $_ -notmatch 'Memory Management' })
        Show OK "python $($lines[0]) / torch $($lines[1]) / mmgp $($lines[2])"
    }
    else {
        Show WARN "cannot import torch/mmgp: $($info | Select-Object -First 1)"
    }
}
else {
    Show FAIL "no .venv at $w  (see docs/deploy.md)"
}

Write-Host ""
Write-Host "MoE expert kernel patch" -ForegroundColor Cyan
$patchOk = $false
$kernel = Join-Path $w 'shared\kernels\expert_dense_triton.py'
if (Test-Path -LiteralPath $kernel) {
    $src = Get-Content -LiteralPath $kernel -Raw
    if ($src -match 'major\s*<\s*9') { $patchOk = $true; Show OK "patched (major == 12 or major < 9)" }
    else { Show FAIL "NOT patched -- run patches\apply_patch.ps1 (otherwise Ada/Ampere crashes on shared memory)" }
}
else {
    Show FAIL "missing: $kernel"
}

Write-Host ""
Write-Host "GPU" -ForegroundColor Cyan
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
    $q = & nvidia-smi --query-gpu=name,memory.total,compute_cap --format=csv,noheader 2>$null
    if ($q) {
        foreach ($line in $q) { Show OK $line }
        $cc = ($q | Select-Object -First 1) -split ',' | Select-Object -Last 1
        if ($cc -and $cc.Trim() -match '^(8\.[0-9]|12\.[0-9])') {
            $sm = "sm_$($cc.Trim())"
            if ($patchOk) { Show OK "$sm -- 64-row MoE tile active (patch present)" }
            else { Show FAIL "$sm -- needs the 64-row MoE tile, but the patch above is missing" }
        }
    }
    $used = & nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>$null | Select-Object -First 1
    if ($used) {
        $u = [int]$used.Trim()
        if ($u -gt 2000) { Show WARN "VRAM in use: $u MiB -- clear the GPU before benchmarking the refiner" }
        else { Show OK "VRAM in use: $u MiB" }
    }
}
else {
    Show FAIL "nvidia-smi not found"
}

Write-Host ""
Write-Host "Models" -ForegroundColor Cyan
$ckpts = Join-Path $w 'ckpts'
$want = @(
    @{ Name = 'magi2_preview_nvfp4.safetensors'; SizeGB = 66.9; Role = 'preview (stage 1)' }
    @{ Name = 'magi2_refiner_int8_convrot.safetensors'; SizeGB = 7.91; Role = 'refiner (stage 2)' }
)
foreach ($m in $want) {
    $p = Join-Path $ckpts $m.Name
    if (Test-Path -LiteralPath $p) {
        $gb = [math]::Round((Get-Item -LiteralPath $p).Length / 1GB, 2)
        Show OK "$($m.Name)  $gb GB  ($($m.Role))"
    }
    else {
        Show FAIL "$($m.Name) missing  ($($m.Role), ~$($m.SizeGB) GB)"
    }
}
foreach ($d in @('Qwen3.5-27B', 'stable-audio-open-1.0')) {
    if (Test-Path -LiteralPath (Join-Path $ckpts $d)) { Show OK "$d/" }
    else { Show FAIL "$d/ missing (text / audio encoder)" }
}
if (Test-Path -LiteralPath (Join-Path $ckpts 'Wan2.2_VAE.safetensors')) { Show OK 'Wan2.2_VAE.safetensors' }
else { Show FAIL 'Wan2.2_VAE.safetensors missing (VAE)' }

Write-Host ""
Write-Host "ffmpeg" -ForegroundColor Cyan
$ff = Join-Path $w 'ffmpeg_bins\ffmpeg.exe'
if (Test-Path -LiteralPath $ff) { Show OK $ff }
else { Show WARN "not bundled; WanGP may download it on first run" }

Write-Host ""
