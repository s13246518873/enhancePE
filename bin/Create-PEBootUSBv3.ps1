@echo off
title RS Group PE USB Creator

echo ===============================================================================
echo RS Group PE USB Creator (Launcher)
echo ===============================================================================
echo.
echo Downloading the main script from Gitee...
echo.

powershell -Command "& {Invoke-WebRequest -Uri 'https://gitee.com/martinshen1990/enhanced-pe-for-rs/raw/master/bin/Create-PEBootUSBv3.3.ps1' -OutFile '%temp%\Create-PEBootUSBv3.ps1' -UseBasicParsing}"

if not exist "%temp%\Create-PEBootUSBv3.ps1" (
    echo.
    echo [ERROR] Failed to download the script. Please check your internet connection.
    echo.
    pause
    exit /b 1
)

echo.
echo Download successful! Launching the main script...
echo ===============================================================================
echo.

powershell -ExecutionPolicy Bypass -NoProfile -File "%temp%\Create-PEBootUSBv3.ps1"

del /q "%temp%\Create-PEBootUSBv3.ps1" 2>nul

echo.
echo ===============================================================================
echo The launcher has finished.
pause