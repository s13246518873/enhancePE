@echo off
title RS Group Computer Refresh Utility

set PS=X:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe

if not exist "%PS%" (
    echo PowerShell not found.
    pause
    exit /b 1
)

"%PS%" -ExecutionPolicy Bypass -NoProfile -File "%~dp0Main.ps1"

exit /b