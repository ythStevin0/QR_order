# Run in a child PowerShell process. Both databases use temporary, loopback-only containers.
param([switch]$Browser, [switch]$Drill)
$ErrorActionPreference = 'Stop'
if ($Browser -and $Drill) { throw 'Run browser and recovery tests separately.' }
foreach ($name in 'MIDTRANS_SERVER_KEY','MIDTRANS_SIGNATURE_SECRET','SPRING_APPLICATION_JSON') {
    [Environment]::SetEnvironmentVariable($name, $null, 'Process')
}
Set-Location -LiteralPath $PSScriptRoot
$env:QR_TEST_PASSWORD = [guid]::NewGuid().ToString('N')
$env:POSTGRES_PASSWORD = $env:QR_TEST_PASSWORD
$env:REDISCLI_AUTH = $env:QR_TEST_PASSWORD
$server = $null
$tunnel = $null
$pg = $null
$redis = $null
try {
    $tunnelMode = $env:QR_TEST_PODMAN_TUNNEL -eq '1'
    $pgPublish = @()
    $redisPublish = @()
    if (!$tunnelMode) {
        $pgPublish = @('-p', '127.0.0.1::5432')
        $redisPublish = @('-p', '127.0.0.1::6379')
    }
    $pg = podman run -d --rm --pull=never @pgPublish -e "POSTGRES_PASSWORD=$env:QR_TEST_PASSWORD" -e POSTGRES_USER=qr_test -e POSTGRES_DB=qr_security_test docker.io/library/postgres:16-alpine
    if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL test container unavailable' }
    $redis = podman run -d --rm --pull=never @redisPublish -e "REDISCLI_AUTH=$env:QR_TEST_PASSWORD" docker.io/library/redis:7-alpine redis-server --requirepass $env:QR_TEST_PASSWORD
    if ($LASTEXITCODE -ne 0) { throw 'Redis test container unavailable' }
    if (!$tunnelMode) {
        $env:QR_TEST_PG_PORT = (podman port $pg 5432/tcp).Split(':')[-1]
        $env:QR_TEST_REDIS_PORT = (podman port $redis 6379/tcp).Split(':')[-1]
    } else {
        $pgAddress = podman inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' $pg
        $redisAddress = podman inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' $redis
        if (!$pgAddress -or !$redisAddress) { throw 'Missing container IP' }
        $machine = (podman machine inspect | ConvertFrom-Json)[0].SSHConfig
        $key = podman machine ssh 'cat /etc/ssh/ssh_host_ed25519_key.pub'
        if ($LASTEXITCODE -ne 0) { throw 'Podman host key not available' }
        New-Item -Path target -ItemType Directory -Force | Out-Null
        $knownHosts = Join-Path $PSScriptRoot 'target/podman-test-host'
        Set-Content -LiteralPath $knownHosts -Value "[127.0.0.1]:$($machine.Port) $key" -Encoding ASCII
        $argsList = @('-N', '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'StrictHostKeyChecking=yes',
            '-o', "UserKnownHostsFile=`"$knownHosts`"", '-i', "`"$($machine.IdentityPath)`"", '-p', $machine.Port,
            '-L', "127.0.0.1:16432:${pgAddress}:5432", '-L', "127.0.0.1:16379:${redisAddress}:6379",
            "$($machine.RemoteUsername)@127.0.0.1")
        $tunnel = Start-Process -FilePath ssh.exe -ArgumentList $argsList -WindowStyle Hidden -PassThru -RedirectStandardError 'target/podman-test.log'
        $env:QR_TEST_PG_PORT = '16432'
        $env:QR_TEST_REDIS_PORT = '16379'
    }
    foreach ($port in @($env:QR_TEST_PG_PORT, $env:QR_TEST_REDIS_PORT)) {
        for ($i = 0; $i -lt 6; $i++) {
            if ($tunnel -and $tunnel.HasExited) {
                Get-Content 'target/podman-test.log'
                throw 'Podman test connection failed'
            }
            try {
                $socket = [Net.Sockets.TcpClient]::new('127.0.0.1', [int]$port)
                $socket.Dispose()
                break
            } catch { Start-Sleep -Seconds 1 }
        }
        if ($i -eq 6) {
            podman port $pg
            podman port $redis
            podman logs --tail 10 $pg
            podman logs --tail 10 $redis
            throw "Local container port $port did not become ready"
        }
    }
    if (!$Browser) {
        if ($Drill) {
            mvn -B package "-Dtest=SecurityIntegrationIT,SandboxSecurityIT"
        } else {
            mvn -B test "-Dtest=SecurityIntegrationIT,SandboxSecurityIT"
        }
        if ($LASTEXITCODE -ne 0) { throw 'Security integration tests failed' }
        if ($Drill) {
            python -B ..\ops\local_drill.py $pg
            if ($LASTEXITCODE -ne 0) { throw 'Recovery or HTTPS drill failed' }
        }
    } else {
        mvn -B package -DskipTests
        if ($LASTEXITCODE -ne 0) { throw 'Could not package backend' }
        $env:BACKEND_PORT = '18089'
        $env:BACKEND_HOST = '127.0.0.1'
        $env:PORT = '3001'
        $env:QR_TEST_ISOLATED = '1'
        $env:QR_PHONE_LAN = '0'
        $env:QR_SETUP_CASHIER1 = $env:CASHIER_PASSWORD = [guid]::NewGuid().ToString('N')
        $env:QR_SETUP_KITCHEN1 = $env:KITCHEN_PASSWORD = [guid]::NewGuid().ToString('N')
        $env:QR_SETUP_ADMIN = $env:ADMIN_PASSWORD = [guid]::NewGuid().ToString('N')
        $env:SPRING_DATASOURCE_PASSWORD = $env:QR_TEST_PASSWORD
        $env:SPRING_DATA_REDIS_PASSWORD = $env:QR_TEST_PASSWORD
        $jar = Get-ChildItem -Path target -Filter 'qr-order-api-*.jar' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        $apiArgs = @('-jar', "`"$($jar.FullName)`"", '--spring.profiles.active=local',
            '--server.address=127.0.0.1', "--server.port=$env:BACKEND_PORT",
            "--spring.datasource.url=jdbc:postgresql://127.0.0.1:$env:QR_TEST_PG_PORT/qr_security_test",
            '--spring.datasource.username=qr_test', '--spring.data.redis.host=127.0.0.1',
            "--spring.data.redis.port=$env:QR_TEST_REDIS_PORT")
        $server = Start-Process -FilePath (Join-Path $env:JAVA_HOME "bin/java.exe") -ArgumentList $apiArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput 'target/test-api.log' -RedirectStandardError 'target/test-api-error.log'
        for ($i = 0; $i -lt 60; $i++) {
            if ($server.HasExited) { throw 'Test API stopped. Check target/test-api.log' }
            if (Select-String -Path 'target/test-api.log' -Pattern 'Started QrOrderApplication' -Quiet) { break }
            Start-Sleep -Seconds 1
        }
        if ($i -eq 60) { throw 'Test API startup timeout' }
        Set-Location -LiteralPath (Join-Path $PSScriptRoot '..\e2e')
        npm.cmd test
        if ($LASTEXITCODE -ne 0) { throw 'Browser tests failed' }
    }
} finally {
    if ($server -and !$server.HasExited) { $server.Kill() }
    if ($tunnel -and !$tunnel.HasExited) { $tunnel.Kill() }
    foreach ($container in @($pg, $redis)) {
        if ($container -match '^[0-9a-f]{64}$') { podman stop --time 2 $container | Out-Null }
    }
}
