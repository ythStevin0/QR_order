# Enter only rotated sandbox credentials. Run in a dedicated PowerShell process.
[CmdletBinding()]
param([switch]$Tunnel)
$ErrorActionPreference = 'Stop'
$jar = Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'target') -Filter 'qr-order-api-*.jar' |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$jar) { throw 'Build the backend with mvn package first.' }
foreach ($required in 'DB_NAME','DB_PASS','REDIS_PASSWORD','JWT_SECRET','TLS_KEY_STORE','TLS_KEY_STORE_PASSWORD') {
    if (![Environment]::GetEnvironmentVariable($required)) { throw "Configure $required for a separate sandbox first." }
}
if ($env:DB_NAME -notmatch '^[a-zA-Z0-9_]+_sandbox$' -or $env:SPRING_DATASOURCE_URL -or $env:SPRING_APPLICATION_JSON) {
    throw 'Use a separate DB_NAME ending in _sandbox without datasource overrides.'
}
$profiles = if ($Tunnel) { 'sandbox,tunnel' } else { 'sandbox' }
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = (Get-Command java.exe -CommandType Application | Select-Object -First 1).Source
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.Arguments = '-jar "' + $jar.FullName + '" --spring.profiles.active=' + $profiles +
    ' --app.qris.mode=SANDBOX --server.address=127.0.0.1 --server.ssl.enabled=true'
try {
    foreach ($name in 'MIDTRANS_SERVER_KEY','MIDTRANS_SIGNATURE_SECRET') {
        $secret = Read-Host "Sandbox only - $name" -AsSecureString
        try {
            $credential = [pscredential]::new('sandbox', $secret)
            $value = $credential.GetNetworkCredential().Password
            if ($value.Length -lt 16 -or $value -match '[\s|]' -or $value -match '^(SB-)?Mid-client-' -or
                $value -match '^Mid-server-') {
                throw "Invalid $name or wrong environment. Check Sandbox > Settings > Access Keys."
            }
            $start.EnvironmentVariables[$name] = $value
        } finally {
            $value = $null
            $credential = $null
            $secret.Dispose()
        }
    }
    $process = [System.Diagnostics.Process]::Start($start)
} finally {
    foreach ($name in 'MIDTRANS_SERVER_KEY','MIDTRANS_SIGNATURE_SECRET') {
        $start.EnvironmentVariables.Remove($name)
    }
}
try {
    while (!$process.WaitForExit(1000)) {}
    if ($process.ExitCode -ne 0) { throw 'Sandbox process exited with an error.' }
} finally {
    if (!$process.HasExited) { $process.Kill() }
    $process.Dispose()
}
