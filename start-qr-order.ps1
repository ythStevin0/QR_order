# Skrip praktis menjalankan seluruh layanan QR Order (PC + Akses Wi-Fi HP)
$ErrorActionPreference = "Continue"
$env:NO_PROXY = "127.0.0.1,localhost"

Write-Host "=== 1. Menyalakan PostgreSQL (port 5433) & Redis (Podman) ===" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'backend\start-local.ps1') -ServicesOnly

$lanIp = (Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.InterfaceAlias -match 'Wi-Fi|WLAN|Ethernet' -and $_.InterfaceAlias -notmatch 'WSL|vEthernet' -and $_.IPAddress -notlike '169.254.*' } |
  Select-Object -First 1 -ExpandProperty IPAddress)
if (-not $lanIp) { $lanIp = "localhost" }

Write-Host ""
Write-Host "=== Informasi Akses QR Order ===" -ForegroundColor Green
Write-Host "1. Panel Kode QR Semua Meja (buka di Laptop untuk di-scan HP):"
Write-Host "   http://localhost:3001/?screen=qr" -ForegroundColor Yellow
Write-Host "2. Layar Dapur KDS (buka di Laptop/Tablet):"
Write-Host "   http://localhost:3001/?screen=kds" -ForegroundColor Yellow
Write-Host "3. URL Langsung di Browser HP (satu Wi-Fi dengan Laptop):"
Write-Host "   http://${lanIp}:3001" -ForegroundColor Yellow
Write-Host "   Contoh Meja 05 : http://${lanIp}:3001/?outlet=1&table=05"
Write-Host "   Contoh TakeAway: http://${lanIp}:3001/?outlet=1&type=takeaway"
Write-Host ""
Write-Host "Jalankan backend dari root proyek di terminal terpisah dengan powershell.exe -NoProfile -File .\backend\start-local.ps1"
Write-Host "Menjalankan server aplikasi Flutter Web + Proxy API di port 3001..." -ForegroundColor Cyan

Set-Location "$PSScriptRoot\e2e"
$env:QR_DEMO_LAN = '1'
node script-serve-flutter.mjs
