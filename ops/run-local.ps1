[CmdletBinding()]
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$backend = Join-Path $root 'backend'
$mobile = Join-Path $root 'mobile'
$panel = 'http://127.0.0.1:3001/?screen=qr'
$env:NO_PROXY = '127.0.0.1,localhost'

function Start-QrChild([string]$Program, [string]$Arguments, [string]$Directory) {
    # Share the launcher's console so Java can read masked passwords and Windows
    # closes the entire console group when the user closes this window.
    $info = [Diagnostics.ProcessStartInfo]::new($Program, $Arguments)
    $info.WorkingDirectory = $Directory
    $info.UseShellExecute = $false
    return [Diagnostics.Process]::Start($info)
}

function Wait-QrEndpoint($Child, [string]$Url, [int]$Seconds) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt $Seconds) {
        if ($Child.HasExited) { throw "Proses berhenti sebelum $Url siap. Periksa pesan di atas." }
        try {
            $data = Invoke-RestMethod -Uri $Url -TimeoutSec 3
            if ($data.status -eq 'UP' -or $data.lanOrigin) { return $data }
        } catch [Net.WebException] {
            # Connection refused and HTTP 503 are expected during startup.
        }
        Start-Sleep -Milliseconds 500
    }
    throw "Waktu tunggu habis. Periksa $Url dan pesan di atas."
}

function Test-QrBuildNeeded([string]$Output, [string[]]$Inputs) {
    $built = Get-Item -LiteralPath $Output -ErrorAction SilentlyContinue
    return !$built -or (Get-ChildItem -LiteralPath $Inputs -Recurse -File |
        Where-Object { $_.LastWriteTimeUtc -gt $built.LastWriteTimeUtc } | Select-Object -First 1)
}

function Build-QrApp {
    $jar = Get-ChildItem -Path "$backend\target\qr-order-api-*.jar" -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if (!$jar -or (Test-QrBuildNeeded $jar.FullName @("$backend\src\main","$backend\pom.xml"))) {
        Write-Host 'Menyiapkan backend...'
        mvn.cmd -B -q -f "$backend\pom.xml" package -DskipTests
        if ($LASTEXITCODE -ne 0) { throw 'Build backend gagal.' }
    }
    $inputs = @("$mobile\lib","$mobile\web","$mobile\pubspec.yaml","$mobile\pubspec.lock")
    if (Test-QrBuildNeeded "$mobile\build\web-lan\main.dart.js" $inputs) {
        Write-Host 'Menyiapkan aplikasi HP...'
        Push-Location -LiteralPath $mobile
        try {
            flutter.bat build web --no-web-resources-cdn --no-wasm-dry-run --dart-define=ALLOW_LAN_HTTP=true --output=build/web-lan
            if ($LASTEXITCODE -ne 0) { throw 'Build Flutter Web gagal.' }
        } finally { Pop-Location }
    }
}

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

function Start-QrData {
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
}

$first = $false
$guard = [Threading.Mutex]::new($true, 'Local\QrOrderLauncher', [ref]$first)
$api = $web = $null
try {
    if (!$first) {
        if ($Check) { throw 'QR Order sudah berjalan atau sedang dimulai.' }
        Write-Host 'QR Order sudah berjalan atau sedang dimulai.'
        if (Get-NetTCPConnection -State Listen -LocalPort 3001 -ErrorAction SilentlyContinue) {
            Start-Process -FilePath $panel
        }
        return
    }
    $busy = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
        Where-Object { $_.Port -in 3001,8080 } | Select-Object -First 1
    if ($busy) { throw "Port $($busy.Port) sedang digunakan. Tutup server lama sebelum membuka QR Order." }
    if ($env:SPRING_DATASOURCE_URL -or $env:SPRING_APPLICATION_JSON -or $env:SPRING_DATA_REDIS_URL) {
        throw 'Gunakan lingkungan lokal tanpa override URL database, Redis atau SPRING_APPLICATION_JSON.'
    }
    $java = if ($env:JAVA_HOME) { "$env:JAVA_HOME\bin\java.exe" } else { (Get-Command java.exe).Source }
    $node = (Get-Command node.exe).Source
    Write-Host 'Menyalakan QR Order untuk Wi-Fi lokal...' -ForegroundColor Cyan
    Start-QrData
    Build-QrApp
    $jar = Get-ChildItem -Path "$backend\target\qr-order-api-*.jar" -File |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    $env:DB_PORT = '5433'
    $env:DB_HOST = $env:REDIS_HOST = $env:BACKEND_HOST = '127.0.0.1'
    $env:REDIS_PORT = '6379'
    $env:BACKEND_PORT = '8080'
    $env:PORT = '3001'
    $env:QR_PHONE_LAN = '1'
    foreach ($key in 'QR_SETUP_ADMIN','QR_SETUP_KITCHEN1','QR_SETUP_CASHIER1') {
        [Environment]::SetEnvironmentVariable($key, $null, 'Process')
    }
    Write-Host 'Menunggu backend di port 8080...'
    $options = '-jar "' + $jar.FullName + '" --spring.profiles.active=local --server.address=127.0.0.1 --server.port=8080' +
        ' --spring.main.banner-mode=off --logging.level.root=WARN --logging.level.com.qrorder=WARN' +
        ' --logging.level.org.flywaydb=WARN --logging.level.com.zaxxer.hikari=WARN --logging.level.org.springframework.web=WARN'
    if (!$Check) { $options += ' --setup-staff' }
    $api = Start-QrChild $java $options $backend
    $null = Wait-QrEndpoint $api 'http://127.0.0.1:8080/actuator/health/readiness' 900
    $null = Wait-QrEndpoint $api 'http://127.0.0.1:8080/actuator/health' 30

    $web = Start-QrChild $node 'script-serve-flutter.mjs' "$root\e2e"
    $lan = Wait-QrEndpoint $web 'http://127.0.0.1:3001/__lan_info' 20
    if ($lan.lanIp -eq '127.0.0.1') { throw 'Sambungkan laptop ke Wi-Fi lokal lalu buka ulang QR Order.' }
    $page = Invoke-WebRequest -UseBasicParsing -Uri "$($lan.lanOrigin)/" -TimeoutSec 10
    if ($page.Content -notmatch 'flutter_bootstrap.js') { throw 'Halaman Flutter tidak tersedia di alamat HP.' }
    $tables = Invoke-RestMethod -Uri "$($lan.lanOrigin)/api/v1/outlets/1/tables" -TimeoutSec 10
    $firstTable = $tables.data | Where-Object { $_.active } | Select-Object -First 1
    Write-Host "QR Order siap. Panel QR laptop   $panel" -ForegroundColor Green
    Write-Host 'Kasir laptop                      http://127.0.0.1:3001/?screen=cashier'
    Write-Host 'Dapur laptop                      http://127.0.0.1:3001/?screen=kds'
    Write-Host "Take away HP                      $($lan.lanOrigin)/?outlet=1&type=takeaway"
    if ($firstTable) {
        $table = [Uri]::EscapeDataString($firstTable.tableNumber)
        Write-Host "Contoh meja aktif di HP           $($lan.lanOrigin)/?outlet=1&table=$table"
    } else { Write-Warning 'Outlet 1 belum memiliki meja aktif.' }
    Write-Host 'Pindai QR meja dari panel dengan HP pada Wi-Fi yang sama.'
    if (!$Check) {
        try { Start-Process -FilePath $panel } catch { Write-Warning "Buka $panel di browser laptop." }
        Write-Host 'Biarkan jendela ini terbuka. Tekan Enter untuk menghentikan QR Order.'
        while (!$api.HasExited -and !$web.HasExited) {
            if ([Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Enter') { return }
            Start-Sleep -Milliseconds 300
        }
        throw 'Salah satu server berhenti. Periksa pesan di atas.'
    }
} finally {
    foreach ($child in $web,$api) {
        if ($child -and !$child.HasExited) {
            $child.Kill()
            $null = $child.WaitForExit(5000)
        }
    }
    if ($first) { $guard.ReleaseMutex() }
    $guard.Dispose()
}
