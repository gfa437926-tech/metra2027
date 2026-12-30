[CmdletBinding()]
param(
    [string]$ApkPath,
    [ValidateSet(5000)][int]$ApiPort = 5000,
    [ValidatePattern('^[A-Za-z0-9_.]+$')][string]$ApplicationId = 'org.metra2027.mobile',
    [string]$Serial,
    [switch]$DetectOnly,
    [switch]$RemoveReverse
)

$ErrorActionPreference = 'Stop'
$script:AdbPath = $null

function Resolve-MetraAdb {
    $command = Get-Command 'adb.exe' -ErrorAction SilentlyContinue
    if ($command) {
        $script:AdbPath = $command.Source
    }

    if (-not $script:AdbPath) {
        $metraAdb = Join-Path $env:LOCALAPPDATA 'METRA\Android\platform-tools-r37.0.3\platform-tools\adb.exe'
        if (Test-Path -LiteralPath $metraAdb -PathType Leaf) {
            $script:AdbPath = $metraAdb
        }
    }

    if (-not $script:AdbPath) {
        $sdkRoots = @(
            $env:ANDROID_SDK_ROOT,
            $env:ANDROID_HOME,
            (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

        foreach ($sdkRoot in $sdkRoots) {
            $candidate = Join-Path $sdkRoot 'platform-tools\adb.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $script:AdbPath = $candidate
                break
            }
        }
    }

    if (-not $script:AdbPath) {
        throw 'Android SDK Platform-Tools were not found. Install them with Android Studio or add platform-tools to PATH.'
    }
}

function Invoke-MetraAdb {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)

    $output = @(& $script:AdbPath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        $detail = ($output | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
        throw ("ADB command failed (" + $exitCode + "): " + ($Arguments -join ' ') + [Environment]::NewLine + $detail)
    }

    return $output
}

function Get-MetraUsbDevices {
    $lines = @(Invoke-MetraAdb -Arguments @('devices', '-l'))
    $devices = @()

    foreach ($line in $lines) {
        $value = $line.ToString().Trim()
        if ($value -notmatch '^(?<serial>\S+)\s+(?<state>device|unauthorized|offline)(?:\s+(?<details>.*))?$') {
            continue
        }

        $deviceSerial = $Matches['serial']
        $deviceState = $Matches['state']
        $details = [string]$Matches['details']

        # This helper accepts physical USB devices only, not emulators or Wi-Fi ADB.
        if ($deviceSerial -match '^(emulator-|localhost:)') {
            continue
        }
        if ($details -notmatch '(^|\s)usb:\S+') {
            continue
        }

        $model = 'Unknown Android device'
        $sdk = 0
        if ($deviceState -eq 'device') {
            try {
                $modelResult = Invoke-MetraAdb -Arguments @('-s', $deviceSerial, 'shell', 'getprop', 'ro.product.model')
                if ($modelResult.Count -gt 0) {
                    $model = $modelResult[0].ToString().Trim()
                }

                $sdkResult = Invoke-MetraAdb -Arguments @('-s', $deviceSerial, 'shell', 'getprop', 'ro.build.version.sdk')
                if ($sdkResult.Count -gt 0) {
                    [void][int]::TryParse($sdkResult[0].ToString().Trim(), [ref]$sdk)
                }
            }
            catch {
                $model = 'Unable to read device details'
            }
        }

        $devices += [pscustomobject]@{
            Serial = $deviceSerial
            State = $deviceState
            Model = $model
            Sdk = $sdk
            Details = $details
        }
    }

    return $devices
}

function Get-MetraSelectedDevice {
    param([Parameter(Mandatory = $true)][object[]]$Devices)

    $unauthorized = @($Devices | Where-Object { $_.State -eq 'unauthorized' })
    if ($unauthorized.Count -gt 0) {
        throw ("The phone is visible but unauthorized. Unlock it and approve the USB debugging RSA prompt: " + ($unauthorized.Serial -join ', '))
    }

    $available = @($Devices | Where-Object { $_.State -eq 'device' })
    if (-not [string]::IsNullOrWhiteSpace($Serial)) {
        $matches = @($available | Where-Object { $_.Serial -eq $Serial })
        if ($matches.Count -ne 1) {
            throw ("The selected Android device is not connected or authorized: " + $Serial)
        }
        return $matches[0]
    }

    if ($available.Count -eq 0) {
        throw 'No authorized physical USB Android phone was found. Connect it, enable USB debugging, and approve the RSA prompt.'
    }

    if ($available.Count -gt 1) {
        throw ("Multiple authorized USB phones were found. Re-run with -Serial and choose one: " + ($available.Serial -join ', '))
    }

    return $available[0]
}

function Test-MetraApk {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw ("Android APK file was not found: " + $Path)
    }

    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $manifestPath = $resolved + '.manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw ("The APK validation manifest is missing: " + $manifestPath)
    }

    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    }
    catch {
        throw 'The APK validation manifest is not valid JSON.'
    }

    if ($manifest.schemaVersion -ne 1 -or
        $manifest.fileName -ne [IO.Path]::GetFileName($resolved) -or
        $manifest.applicationId -ne $ApplicationId -or
        $manifest.minSdk -ne 21 -or
        $manifest.sha256 -notmatch '^[A-Fa-f0-9]{64}$') {
        throw 'The APK validation manifest does not match the required METRA Android 5+ package.'
    }

    $actualHash = (Get-FileHash -LiteralPath $resolved -Algorithm SHA256).Hash
    if (-not $actualHash.Equals([string]$manifest.sha256, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'The APK SHA-256 does not match its CI-generated validation manifest.'
    }

    return $resolved
}

function Test-MetraComputerReadiness {
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/v1/health" -TimeoutSec 5
    }
    catch {
        throw 'METRA .NET API is unavailable on the PC. Install PostgreSQL and start METRA_API_TRIAL.'
    }

    if ($health.status -ne 'healthy') {
        throw ("METRA API did not report healthy status: " + $health.status)
    }

    # The local PostgreSQL health route requires a configured bootstrap identity.
    # First installation intentionally has no administrator; use read-only setup status.
    try {
        $setup = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/v1/setup/local/status" -TimeoutSec 8
    }
    catch {
        throw 'METRA local setup status endpoint is unavailable. Check PostgreSQL and METRA_API_TRIAL.'
    }

    $notReadyStates = @('dependencies_missing', 'database_unavailable', 'schema_incompatible')
    if ($notReadyStates -contains $setup.state) {
        throw ("METRA PostgreSQL/schema is not ready: " + $setup.state)
    }

    $readyStates = @('administrator_setup_required', 'legacy_auth_configured', 'bootstrap_account_unavailable')
    if ($readyStates -notcontains $setup.state) {
        throw ("METRA returned an unknown local setup state: " + $setup.state)
    }

    if ($setup.canCreateAdministrator -ne $false) {
        throw 'The local installer must not create or grant the first administrator.'
    }

    if ($setup.state -eq 'administrator_setup_required' -or
        $setup.state -eq 'bootstrap_account_unavailable') {
        Write-Warning 'PostgreSQL and the operational schema are ready, but the first administrator is not provisioned. The phone app will install, but sign-in remains gated.'
    }
}

if ($ApiPort -ne 5000) {
    throw 'The METRA local trial API uses fixed loopback port 5000.'
}

Resolve-MetraAdb
$devices = @(Get-MetraUsbDevices)

if ($DetectOnly) {
    if ($devices.Count -eq 0) {
        Write-Host 'No physical USB Android phone was detected.' -ForegroundColor Yellow
    }
    else {
        $devices | Format-Table Serial, State, Model, Sdk, Details -AutoSize
    }
    Write-Host 'Enable Developer options and USB debugging, then approve the ADB RSA prompt.' -ForegroundColor Cyan
    exit 0
}

$selected = Get-MetraSelectedDevice -Devices $devices
if ($selected.Sdk -lt 21) {
    throw ("The selected device reports Android API " + $selected.Sdk + ". METRA requires Android 5.0 / API 21 or later.")
}

if ($RemoveReverse) {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    Write-Host ("Removed the USB reverse mapping for " + $selected.Serial) -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Join-Path $PSScriptRoot 'payload\android\METRA-Android-5plus-USB-Debug.apk'
}

$resolvedApk = Test-MetraApk -Path $ApkPath
Test-MetraComputerReadiness

Write-Host ("Selected phone: " + $selected.Model + " / API " + $selected.Sdk + " / " + $selected.Serial) -ForegroundColor Cyan
Write-Host 'PostgreSQL and the .NET API are ready on the PC.' -ForegroundColor Green
Write-Host 'Creating USB reverse tunnel to PC loopback 127.0.0.1:5000...' -ForegroundColor Cyan

try {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', "tcp:$ApiPort", "tcp:$ApiPort") | Out-Null
    $mappings = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--list'))
    if (($mappings -join [Environment]::NewLine) -notmatch 'tcp:5000\s+tcp:5000') {
        throw 'ADB did not confirm the USB reverse mapping for local port 5000.'
    }

    Write-Host 'Installing METRA on the phone...' -ForegroundColor Cyan
    $installOutput = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'install', '-r', $resolvedApk))
    $installText = ($installOutput | ForEach-Object { $_.ToString() }) -join ' '
    if ($installText -notmatch '\bSuccess\b') {
        throw ("ADB did not confirm APK installation. Output: " + $installText)
    }

    $packagePath = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'shell', 'pm', 'path', $ApplicationId))
    if (($packagePath -join ' ') -notmatch 'package:') {
        throw ("The application package was not found after installation: " + $ApplicationId)
    }

    Write-Host 'Launching METRA on the phone...' -ForegroundColor Cyan
    Invoke-MetraAdb -Arguments @(
        '-s', $selected.Serial,
        'shell', 'monkey',
        '-p', $ApplicationId,
        '-c', 'android.intent.category.LAUNCHER',
        '1'
    ) | Out-Null
}
catch {
    try {
        Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    }
    catch {}
    throw
}

Write-Host ''
Write-Host 'METRA was installed and connected to the PC API through USB.' -ForegroundColor Green
Write-Host 'The phone reaches the .NET API through the USB tunnel; PostgreSQL remains on the PC.' -ForegroundColor Green
Write-Host 'No PostgreSQL or API LAN listener was opened, and no database password was copied to the phone.' -ForegroundColor Green
Write-Host 'This is a local USB Debug trial, not a production-signed Android release.' -ForegroundColor Yellow
