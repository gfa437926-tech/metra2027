[CmdletBinding()]
param(
    [string]$HostName = '127.0.0.1',
    [ValidateRange(1, 65535)][int]$Port = 5432,
    [string]$DatabaseUser = 'metra_local_api'
)
$ErrorActionPreference = 'Stop'
if ($HostName -notin @('127.0.0.1', '::1')) {
    throw 'Refusing PostgreSQL host; use the literal loopback IP 127.0.0.1 or ::1.'
}
$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql was not found. Install PostgreSQL for Windows and add its bin directory to PATH.' }
$sqlPaths = @(
    [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\database\local\001_verify_metra_local_schema.sql')),
    [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\database\local\003_verify_operational_baseline.sql'))
)
foreach ($sqlPath in $sqlPaths) {
    if (-not (Test-Path -LiteralPath $sqlPath -PathType Leaf)) { throw "Verification SQL not found: $sqlPath" }
}
$pgEnvironmentNames = @('PGHOST', 'PGPORT', 'PGUSER', 'PGDATABASE', 'PGCONNECT_TIMEOUT', 'PGSSLMODE')
$previousPgEnvironment = @{}
foreach ($name in $pgEnvironmentNames) {
    $previousPgEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
$env:PGHOST = $HostName
$env:PGPORT = [string]$Port
$env:PGUSER = $DatabaseUser
$env:PGDATABASE = 'metra_local'
$env:PGCONNECT_TIMEOUT = '5'
$env:PGSSLMODE = 'disable'
try {
    foreach ($sqlPath in $sqlPaths) {
        & $psql.Source -X -v ON_ERROR_STOP=1 -d metra_local -f $sqlPath
        if ($LASTEXITCODE -ne 0) { throw "METRA local schema verification failed: $sqlPath" }
    }
    Write-Host 'METRA local baseline and authorization schema verified.' -ForegroundColor Green
}
finally {
    foreach ($name in $pgEnvironmentNames) {
        $previousValue = $previousPgEnvironment[$name]
        if ($null -eq $previousValue) {
            Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
        }
        else {
            [Environment]::SetEnvironmentVariable($name, $previousValue, 'Process')
        }
    }
}
