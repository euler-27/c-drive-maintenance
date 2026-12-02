@echo off
title 一键维护 C 盘
cd /d "%~dp0"

echo.
echo   正在检查并清理 C 盘缓存，请稍候...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0maintenance.ps1"

echo.
echo   按任意键关闭本窗口。
pause >nul
