[CmdletBinding()]
param(
    [string]$ApkPath,
    [int]$ApiPort = 5000,
    [string]$ApplicationId = 'org.metra2027.mobile',
    [string]$Serial,
    [switch]$DetectOnly,
    [switch]$RemoveReverse
)

$ErrorActionPreference = 'Stop'

function Get-MetraAdbPath {
    $command = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $sdkRoots = @(
        $env:ANDROID_SDK_ROOT,
        $env:ANDROID_HOME,
        (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

    foreach ($sdkRoot in $sdkRoots) {
        $candidate = Join-Path $sdkRoot 'platform-tools\adb.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $candidate
        }
    }

    throw 'Android SDK Platform-Tools were not found. Install them with Android Studio or add platform-tools to PATH.'
}

function Invoke-MetraAdb {
    param([string[]]$Arguments)

    $output = @(& $script:AdbPath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        $detail = ($output | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
        throw ("ADB command failed (" + $exitCode + "): " + ($Arguments -join ' ') + [Environment]::NewLine + $detail)
    }

    return $output
}

if ($ApiPort -ne 5000) {
    throw 'The METRA local trial API uses fixed loopback port 5000.'
}

$script:AdbPath = Get-MetraAdbPath
$deviceOutput = @(Invoke-MetraAdb -Arguments @('devices', '-l'))
$devices = @(
    foreach ($line in $deviceOutput) {
        $value = $line.ToString().Trim()
        if ($value -match '^(?<serial>\S+)\s+(?<state>device|unauthorized|offline)(?:\s+(?<details>.*))?$') {
            $deviceSerial = $Matches['serial']
            $deviceState = $Matches['state']
            $deviceDetails = $Matches['details']

            if ($deviceSerial -notmatch '^(emulator-|localhost:)') {
                [pscustomobject]@{
                    Serial = $deviceSerial
                    State = $deviceState
                    Details = [string]$deviceDetails
                }
            }
        }
    }
)

if ($DetectOnly) {
    if ($devices.Count -eq 0) {
        Write-Host 'No physical Android phone was detected through ADB.' -ForegroundColor Yellow
    }
    else {
        $devices | Format-Table Serial, State, Details -AutoSize
    }

    Write-Host 'Enable USB debugging on the phone and approve the ADB RSA authorization prompt.' -ForegroundColor Cyan
    exit 0
}

$unauthorized = @($devices | Where-Object { $_.State -eq 'unauthorized' })
if ($unauthorized.Count -gt 0) {
    throw ("The phone is visible but unauthorized. Unlock it and approve the USB debugging RSA prompt. Devices: " + ($unauthorized.Serial -join ', '))
}

$available = @($devices | Where-Object { $_.State -eq 'device' })
if (-not [string]::IsNullOrWhiteSpace($Serial)) {
    $selectedDevices = @($available | Where-Object { $_.Serial -eq $Serial })
    if ($selectedDevices.Count -ne 1) {
        throw ("The selected Android device is not connected or authorized: " + $Serial)
    }

    $selected = $selectedDevices[0]
}
else {
    if ($available.Count -eq 0) {
        throw 'No authorized Android phone was found. Connect it by USB, enable USB debugging, and approve the RSA prompt.'
    }

    if ($available.Count -gt 1) {
        throw ("Multiple authorized phones were found. Re-run with -Serial and choose one: " + ($available.Serial -join ', '))
    }

    $selected = $available[0]
}

if ($RemoveReverse) {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    Write-Host ("Removed the USB reverse mapping for " + $selected.Serial) -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Join-Path $PSScriptRoot 'payload\android\METRA-Android-5plus-USB-Debug.apk'
}

if (-not (Test-Path -LiteralPath $ApkPath -PathType Leaf)) {
    throw ("Android APK was not found: " + $ApkPath)
}

$resolvedApk = (Resolve-Path -LiteralPath $ApkPath).Path

# Confirm API liveness on the PC before creating a device-side tunnel.
try {
    $health = Invoke-WebRequest -Uri "http://127.0.0.1:$ApiPort/api/v1/health" -UseBasicParsing -TimeoutSec 5
}
catch {
    throw 'METRA API is unavailable on this PC. Install PostgreSQL and start the METRA API Windows service first.'
}

if ($health.StatusCode -ne 200) {
    throw ("METRA API liveness check failed with HTTP " + $health.StatusCode)
}

try {
    $healthBody = $health.Content | ConvertFrom-Json
    if ($healthBody.status -and $healthBody.status -ne 'healthy') {
        throw ("METRA API is not healthy: " + $healthBody.status)
    }
}
catch {
    if ($_.Exception.Message -like 'METRA API is not healthy:*') {
        throw
    }
    throw 'METRA API returned an invalid health response.'
}

# Confirm PostgreSQL and the local schema are ready, not just that the API process responds.
try {
    $databaseReadiness = Invoke-WebRequest -Uri "http://127.0.0.1:$ApiPort/api/v1/health/local-postgres" -UseBasicParsing -TimeoutSec 8
}
catch {
    throw 'Local PostgreSQL or the METRA schema is not ready. Check the METRA_PostgreSQL_Trial and METRA_API_TRIAL services.'
}

if ($databaseReadiness.StatusCode -ne 200) {
    throw ("PostgreSQL readiness check failed with HTTP " + $databaseReadiness.StatusCode)
}

try {
    $readinessBody = $databaseReadiness.Content | ConvertFrom-Json
    if ($readinessBody.status -ne 'connected' -or $readinessBody.database -ne 'metra_local') {
        throw 'The API did not confirm a connection to the metra_local database.'
    }
}
catch {
    if ($_.Exception.Message -like 'The API did not confirm*') {
        throw
    }
    throw 'The PostgreSQL readiness response was invalid.'
}

Write-Host ("Selected Android device: " + $selected.Serial) -ForegroundColor Cyan
Write-Host 'Creating ADB reverse tunnel to PC loopback port 5000...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', "tcp:$ApiPort", "tcp:$ApiPort") | Out-Null

Write-Host 'Installing METRA APK...' -ForegroundColor Cyan
$installOutput = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'install', '-r', $resolvedApk)
$installText = ($installOutput | ForEach-Object { $_.ToString() }) -join ' '

if ($installText -notmatch 'Success') {
    throw ("ADB did not confirm APK installation. Output: " + $installText)
}

$packagePath = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'shell', 'pm', 'path', $ApplicationId)
if (($packagePath -join ' ') -notmatch 'package:') {
    throw ("The application package was not found after installation: " + $ApplicationId)
}

Write-Host 'Launching METRA on the phone...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @(
    '-s', $selected.Serial, 'shell', 'monkey',
    '-p', $ApplicationId,
    '-c', 'android.intent.category.LAUNCHER',
    '1'
) | Out-Null

Write-Host ''
Write-Host 'METRA was installed and connected to the PC API through USB.' -ForegroundColor Green
Write-Host 'PostgreSQL remains on the PC. The phone uses ADB reverse to reach the .NET API.' -ForegroundColor Green
Write-Host 'No PostgreSQL or API LAN listener is opened, and no database password is copied to the phone.' -ForegroundColor Green
Write-Host 'This is a local USB Debug trial, not a production-signed Android release.' -ForegroundColor Yellow
