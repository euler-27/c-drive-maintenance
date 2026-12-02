@echo off
title C Drive Maintenance (Administrator)
cd /d "%~dp0"

echo.
echo   Launching with administrator rights. Click "Yes" in the prompt.
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-admin.ps1"

echo.
echo   The cleanup window is open. You can close this one.
timeout /t 3 >nul
