@echo off
title C Drive Maintenance
cd /d "%~dp0"

echo.
echo   Checking and cleaning C: drive caches, please wait...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0maintenance.ps1"

echo.
echo   Press any key to close this window.
pause >nul
