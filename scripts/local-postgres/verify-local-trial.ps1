[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$BootstrapUserId,
    [Parameter(Mandatory = $true)][string]$StationId,
    [string]$HostName = '127.0.0.1',
    [ValidateRange(1, 65535)][int]$Port = 5432,
    [string]$DatabaseUser = 'metra_local_api'
)
$ErrorActionPreference = 'Stop'

# This is a read-only preflight. It never creates or updates local data.
if ($HostName -notin @('127.0.0.1', '::1')) {
    throw 'Refusing PostgreSQL host; use the literal loopback IP 127.0.0.1 or ::1.'
}

$userGuid = [guid]::Empty
$stationGuid = [guid]::Empty
if (-not [guid]::TryParse($BootstrapUserId, [ref]$userGuid) -or $userGuid -eq [guid]::Empty) {
    throw 'BootstrapUserId must be a non-empty UUID.'
}
if (-not [guid]::TryParse($StationId, [ref]$stationGuid) -or $stationGuid -eq [guid]::Empty) {
    throw 'StationId must be a non-empty UUID.'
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
$env:PGUSER = $DatabaseUser
$env:PGDATABASE = 'metra_local'
$env:PGCONNECT_TIMEOUT = '5'
$env:PGSSLMODE = 'disable'

function Invoke-LocalScalar([string]$Sql) {
    $result = & $psql.Source -X -A -t -v ON_ERROR_STOP=1 -d metra_local -c $Sql
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not query the local METRA trial prerequisites.'
    }
    return (($result | Out-String).Trim())
}

try {
    $accountId = $userGuid.ToString('D')
    $station = $stationGuid.ToString('D')

    $accountReady = Invoke-LocalScalar @"
SELECT EXISTS (
    SELECT 1
    FROM public.metra_account_states
    WHERE user_id = '$accountId'::uuid
      AND account_state = 'active'
);
"@
    if ($accountReady -ne 't') {
        throw 'The configured bootstrap account is missing or is not active in metra_local.'
    }

    $stationReady = Invoke-LocalScalar @"
SELECT EXISTS (
    SELECT 1
    FROM public.station_catalogue s
    JOIN public.meteorological_authorities a
      ON a.id = s.owner_authority_id AND a.country_id = s.country_id
    JOIN public.countries c ON c.id = s.country_id
    WHERE s.id = '$station'::uuid
      AND s.is_demo = false
      AND s.operational_status = 'active'
      AND s.approval_status = 'approved'
      AND a.is_active = true
      AND c.is_active = true
);
"@
    if ($stationReady -ne 't') {
        throw 'The selected station is missing, inactive, unapproved, demo-only, or has an inactive authority/country.'
    }

    $coordinatesReady = Invoke-LocalScalar @"
SELECT EXISTS (
    SELECT 1
    FROM public.station_coordinates
    WHERE station_id = '$station'::uuid
      AND valid_from <= clock_timestamp()
      AND (valid_to IS NULL OR valid_to > clock_timestamp())
);
"@

    Write-Host 'Local bootstrap account: active.' -ForegroundColor Green
    Write-Host 'Selected station: active and approved.' -ForegroundColor Green
    if ($coordinatesReady -eq 't') {
        Write-Host 'Station coordinates: available.' -ForegroundColor Green
    }
    else {
        Write-Warning 'The station has no current coordinates; map and distance comparisons will be unavailable.'
    }
    Write-Host 'Local trial prerequisites passed. This script made no database changes.' -ForegroundColor Green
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
