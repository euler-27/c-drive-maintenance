@echo off
title Restore settings changed by the cleaner
cd /d "%~dp0"

echo.
echo   This will:
echo     1. Restore removed autostart entries (for example Thunder)
echo     2. Re-enable disabled scheduled tasks (NVIDIA auto-update)
echo   No files will be deleted and no freed space is affected.
echo.

set /p ok=   Continue? Type Y and press Enter to restore, or just press Enter to cancel:
if /i not "%ok%"=="Y" (
    echo.
    echo   Cancelled. Nothing was changed.
    timeout /t 3 >nul
    exit /b
)

echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0maintenance.ps1" -Restore

echo.
echo   Press any key to close this window.
pause >nul
