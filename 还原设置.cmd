@echo off
title 还原维护脚本做过的改动
cd /d "%~dp0"

echo.
echo   这个操作会：
echo     1. 恢复被移除的开机自启项（例如迅雷）
echo     2. 重新启用被禁用的计划任务（NVIDIA 自动更新）
echo   不会删除任何文件，不会影响已经清理出来的空间。
echo.

set /p ok=   确定要还原吗？输入 Y 回车继续，直接回车取消：
if /i not "%ok%"=="Y" (
    echo.
    echo   已取消，没有任何改动。
    timeout /t 3 >nul
    exit /b
)

echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0maintenance.ps1" -Restore

echo.
echo   按任意键关闭本窗口。
pause >nul
