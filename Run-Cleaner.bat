@echo off
rem ============================================================
rem  Run-Cleaner.bat - one-click launcher for DesktopCleaner.ps1
rem  - relaunches itself elevated when needed (UAC prompt)
rem  - passes all arguments through to the PowerShell script
rem  Usage:  Run-Cleaner.bat                (interactive menu)
rem          Run-Cleaner.bat -All -DryRun   (preview everything)
rem          Run-Cleaner.bat -Clean -Organize
rem ============================================================
setlocal
chcp 65001 >nul
title Windows Desktop Cleaner

cd /d "%~dp0"

rem --- detect admin rights ------------------------------------
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo.
    echo  Requesting Administrator rights for deep clean support...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs"
    exit /b
)

rem --- run the cleaner ----------------------------------------
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0DesktopCleaner.ps1" %*

echo.
pause
endlocal
