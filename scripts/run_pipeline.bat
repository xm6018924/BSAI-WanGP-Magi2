@echo off
chcp 65001 >nul
setlocal
set "PS=pwsh"
where pwsh >nul 2>&1 || set "PS=powershell"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_pipeline.ps1" %*
echo.
pause
