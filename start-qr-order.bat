@echo off
setlocal
title QR Order
powershell.exe -NoLogo -NoProfile -File "%~dp0ops\run-local.ps1" %*
if errorlevel 1 (
    echo QR Order gagal dimulai. Periksa pesan di atas.
    if "%~1"=="" pause
    exit /b 1
)
