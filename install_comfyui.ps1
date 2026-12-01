<#
.SYNOPSIS
    把 BSAI-ComfyUI-Magi2 安装到 ComfyUI 的 custom_nodes。

.DESCRIPTION
    默认用目录联接(junction), 这样改仓库里的源码会立刻在 ComfyUI 里生效,
    不用反复复制。想改成实体复制就加 -Copy。

.PARAMETER ComfyUI
    ComfyUI 目录。留空则尝试自动探测。

.EXAMPLE
    .\install_comfyui.ps1
    .\install_comfyui.ps1 -ComfyUI "C:\BSAI\ComfyUI-BSAI_pro_v36_lig\ComfyUI"
#>
[CmdletBinding()]
param(
    [string]$ComfyUI,
    [switch]$Copy
)

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
$src = Join-Path $repo 'comfyui'
if (-not (Test-Path -LiteralPath (Join-Path $src '__init__.py'))) {
    throw "找不到插件源码: $src"
}

if (-not $ComfyUI) {
    foreach ($c in @(
        'C:\BSAI\ComfyUI-BSAI_pro_v36_lig\ComfyUI',
        (Join-Path (Split-Path -Parent $repo) 'ComfyUI')
    )) {
        if (Test-Path -LiteralPath (Join-Path $c 'main.py')) { $ComfyUI = $c; break }
    }
}
if (-not $ComfyUI) { throw "找不到 ComfyUI，请用 -ComfyUI 指定。" }

$dest = Join-Path $ComfyUI 'custom_nodes\BSAI-ComfyUI-Magi2'

if (Test-Path -LiteralPath $dest) {
    $item = Get-Item -LiteralPath $dest -Force
    if ($item.LinkType) {
        # 只移除链接本身，不碰真实目录
        [System.IO.Directory]::Delete($dest)
        Write-Host "已移除旧的链接: $dest"
    }
    else {
        throw "$dest 已存在且是真实目录。确认无用后手动删除再安装。"
    }
}

if ($Copy) {
    Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
    Write-Host "[OK] 已复制安装 -> $dest" -ForegroundColor Green
}
else {
    New-Item -ItemType Junction -Path $dest -Target $src | Out-Null
    Write-Host "[OK] 已建立目录联接 -> $dest" -ForegroundColor Green
    Write-Host "     源码改动会立即生效"
}

Write-Host ""
Write-Host "下一步: 重启 ComfyUI(8181), 在节点菜单里搜 'BSAI Magi2'。"
Write-Host "先拖 BSAI Magi2 Check 点一下，全绿再跑 Preview。"
