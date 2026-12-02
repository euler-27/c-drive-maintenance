@echo off
title 一键维护 C 盘（管理员）
cd /d "%~dp0"

echo.
echo   即将以管理员身份运行，请在弹窗中点击“是”。
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-admin.ps1"

echo.
echo   清理窗口已打开，本窗口可以关闭。
timeout /t 3 >nul
