# Skrip praktis menjalankan seluruh layanan QR Order (PC + Akses Wi-Fi HP)
param([switch]$Phone)
$ErrorActionPreference = "Stop"
$env:NO_PROXY = "127.0.0.1,localhost"

Write-Host "=== 1. Menyalakan PostgreSQL (port 5433) & Redis (Podman) ===" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'backend\start-local.ps1') -ServicesOnly

$env:QR_PHONE_LAN = if ($Phone) { '1' } else { '0' }
$env:PORT = '3001'
$env:BACKEND_HOST = '127.0.0.1'
$env:BACKEND_PORT = '8080'
$bundle = if ($Phone) { 'web-lan' } else { 'web' }
$source = Join-Path $PSScriptRoot 'mobile'
$built = Get-Item -LiteralPath "$source/build/$bundle/main.dart.js" -ErrorAction SilentlyContinue
$changed = !$built -or (Get-ChildItem -Path "$source/lib","$source/web","$source/pubspec.yaml","$source/pubspec.lock" -Recurse -File |
  Where-Object { $_.LastWriteTimeUtc -gt $built.LastWriteTimeUtc } | Select-Object -First 1)
if ($changed) {
  Push-Location $source
  try {
    $flags = @()
    if ($Phone) { $flags += '--dart-define=ALLOW_LAN_HTTP=true' }
    if (Test-Path -LiteralPath '.dart_tool/package_config.json') { $flags += '--no-pub' }
    flutter.bat build web --no-web-resources-cdn --no-wasm-dry-run "--output=build/$bundle" @flags
    if ($LASTEXITCODE -ne 0) { throw 'Build Flutter Web gagal.' }
  } finally {
    Pop-Location
  }
}

Write-Host ""
Write-Host "=== Informasi Akses QR Order ===" -ForegroundColor Green
Write-Host "1. Panel Kode QR Semua Meja (buka di Laptop untuk di-scan HP):"
Write-Host "   http://127.0.0.1:3001/?screen=qr" -ForegroundColor Yellow
Write-Host "2. Layar Dapur KDS (buka di Laptop):"
Write-Host "   http://127.0.0.1:3001/?screen=kds" -ForegroundColor Yellow
if (!$Phone) { Write-Host 'Gunakan -Phone untuk akses HP melalui Wi-Fi.' }
Write-Host ""
Write-Host "Jalankan backend dari root proyek di terminal terpisah dengan powershell.exe -NoProfile -File .\backend\start-local.ps1"
Write-Host "Menjalankan server aplikasi Flutter Web + Proxy API di port 3001..." -ForegroundColor Cyan

Set-Location "$PSScriptRoot\e2e"
node script-serve-flutter.mjs
