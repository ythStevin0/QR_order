# Run from a dedicated PowerShell process. Local checkout uses authenticated cashiers.
[CmdletBinding()]
param([switch]$ServicesOnly, [switch]$SetupStaff)
$ErrorActionPreference = 'Stop'

function Start-QrService([string]$Name) {
    $running = podman inspect --type container --format '{{.State.Running}}' $Name
    if ($LASTEXITCODE -ne 0) { throw "Container $Name tidak ditemukan." }
    if ($running -ne 'true') {
        podman start $Name | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Gagal menyalakan $Name." }
    }
}

function Wait-QrLocalPort([int]$Port, [string]$Name) {
    for ($i = 0; $i -lt 25; $i++) {
        $socket = [Net.Sockets.TcpClient]::new()
        try {
            if ($socket.ConnectAsync('127.0.0.1', $Port).Wait(500) -and $socket.Connected) { return }
        } catch [AggregateException] {
            # Windows may not have forwarded the loopback port yet.
        } finally {
            $socket.Dispose()
        }
        Start-Sleep -Milliseconds 500
    }
    throw "$Name belum siap di 127.0.0.1:$Port. Periksa podman logs --tail 20 $Name."
}

$machines = podman machine list --format '{{.Running}}'
if ($LASTEXITCODE -ne 0) { throw 'Tidak dapat membaca status mesin Podman.' }
if ($machines -notcontains 'true') {
    podman machine start
    if ($LASTEXITCODE -ne 0) { throw 'Gagal menyalakan mesin Podman.' }
}

$db = 'qrorder-local-5433'
podman container exists $db
if ($LASTEXITCODE -eq 1) { $db = 'qrorder-pg-5433' }
elseif ($LASTEXITCODE -ne 0) { throw 'Tidak dapat memeriksa kontainer Podman.' }

# Never start a second PostgreSQL server on the same data directory.
$mounts = podman inspect --type container --format '{{json .Mounts}}' $db
if ($LASTEXITCODE -ne 0) { throw "Kontainer $db tidak ditemukan. Periksa konfigurasi PostgreSQL lokal." }
$mountList = $mounts | ConvertFrom-Json
$volume = ($mountList | Where-Object { $_.Destination -eq '/var/lib/postgresql/data' }).Name
if (!$volume) { throw "Volume data $db tidak ditemukan." }
$writers = podman ps --filter "volume=$volume" --format '{{.Names}}'
if ($LASTEXITCODE -ne 0) { throw 'Tidak dapat memeriksa volume PostgreSQL.' }
if ($writers | Where-Object { $_ -ne $db }) { throw 'Volume PostgreSQL sudah dipakai kontainer lain.' }
Start-QrService $db
Start-QrService 'qrorder-redis'
Wait-QrLocalPort 5433 $db
Wait-QrLocalPort 6379 'qrorder-redis'
podman exec $db pg_isready -h 127.0.0.1 -p 5433 -U qrorder -d qrorder
if ($LASTEXITCODE -ne 0) { throw "PostgreSQL belum siap di $db." }
Write-Host "PostgreSQL $db (5433) dan Redis (6379) aktif."
if ($ServicesOnly) { return }

if ($env:SPRING_DATASOURCE_URL -or $env:SPRING_APPLICATION_JSON -or $env:SPRING_DATA_REDIS_URL) {
    throw 'Gunakan terminal lokal tanpa override URL database, Redis atau SPRING_APPLICATION_JSON.'
}
if ($SetupStaff) {
    $used = @()
    foreach ($user in 'admin','kitchen1','cashier1') {
        do {
            $secure = Read-Host "Kata sandi baru $user (unik, minimal 12 karakter, maksimal 72 byte)" -AsSecureString
            $plain = [System.Net.NetworkCredential]::new('', $secure).Password
        } while ($plain.Trim().Length -lt 12 -or [Text.Encoding]::UTF8.GetByteCount($plain) -gt 72 -or $used -ccontains $plain)
        $used += $plain
        [Environment]::SetEnvironmentVariable("QR_SETUP_$($user.ToUpperInvariant())", $plain, 'Process')
    }
    $used = $plain = $secure = $null
}
$env:SPRING_PROFILES_ACTIVE = 'local'
$env:DB_PORT = '5433'
$env:DB_HOST = '127.0.0.1'
$env:REDIS_HOST = '127.0.0.1'
$env:REDIS_PORT = '6379'
$env:PORT = '8080'
Push-Location -LiteralPath $PSScriptRoot
try {
    mvn.cmd spring-boot:run '-Dspring-boot.run.profiles=local'
    if ($LASTEXITCODE -ne 0) { throw 'Backend lokal gagal dijalankan.' }
} finally {
    if ($SetupStaff) {
        foreach ($key in 'QR_SETUP_ADMIN','QR_SETUP_KITCHEN1','QR_SETUP_CASHIER1') {
            [Environment]::SetEnvironmentVariable($key, $null, 'Process')
        }
    }
    Pop-Location
}
