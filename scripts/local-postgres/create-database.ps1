[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$HostName = '127.0.0.1',
    [ValidateRange(1, 65535)][int]$Port = 5432,
    [string]$AdminUser = 'postgres'
)
$ErrorActionPreference = 'Stop'
$DatabaseName = 'metra_local'
if ($HostName -notin @('127.0.0.1', '::1')) {
    throw 'Refusing non-loopback PostgreSQL host.'
}
$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql was not found. Install PostgreSQL for Windows and add its bin directory to PATH.' }
$pgEnvironmentNames = @('PGHOST', 'PGPORT', 'PGUSER', 'PGDATABASE', 'PGCONNECT_TIMEOUT', 'PGSSLMODE')
$previousPgEnvironment = @{}
foreach ($name in $pgEnvironmentNames) {
    $previousPgEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
$env:PGHOST = $HostName
$env:PGPORT = [string]$Port
$env:PGUSER = $AdminUser
$env:PGDATABASE = 'postgres'
$env:PGCONNECT_TIMEOUT = '5'
$env:PGSSLMODE = 'disable'
try {
    $exists = & $psql.Source -X -A -t -v ON_ERROR_STOP=1 -c "SELECT 1 FROM pg_database WHERE datname = '$DatabaseName';"
    if ($LASTEXITCODE -ne 0) { throw 'Could not verify the local PostgreSQL server.' }
    if ($exists.Trim() -eq '1') {
        Write-Host "Database '$DatabaseName' already exists. No changes were made." -ForegroundColor Yellow
        Write-Host 'This script never drops, resets, or overwrites an existing database.'
        exit 0
    }
    $sqlPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\database\local\000_create_metra_local.sql'))
    if (-not (Test-Path -LiteralPath $sqlPath -PathType Leaf)) { throw "Bootstrap SQL not found: $sqlPath" }
    $target = $HostName + ':' + $Port + '/' + $DatabaseName
    if ($PSCmdlet.ShouldProcess($target, 'Create empty local METRA database')) {
        & $psql.Source -X -v ON_ERROR_STOP=1 -d postgres -f $sqlPath
        if ($LASTEXITCODE -ne 0) { throw 'Database creation failed. No existing database was dropped or modified.' }
        Write-Host "Created empty database '$DatabaseName'." -ForegroundColor Green
        Write-Host 'Application schema is not included yet; see database/local/README.md.'
    }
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
