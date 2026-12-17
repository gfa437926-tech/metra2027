[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ApiBaseUrl,

    [string]$RepositoryPath = (Get-Location).Path,

    [string]$DeviceSerial,

    [switch]$SkipApiProbe
)

$ErrorActionPreference = 'Stop'

function Stop-MetraSetup {
    param([Parameter(Mandatory = $true)][string]$Message)
    Write-Host $Message -ForegroundColor Red
    exit 1
}

function Invoke-MetraCommand {
    param(
        [Parameter(Mandatory = $true)][string]$Executable,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )

    Push-Location $WorkingDirectory
    try {
        Write-Host ("> {0} {1}" -f $Executable, ($Arguments -join ' ')) -ForegroundColor Cyan
        & $Executable @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw ("Command failed with exit code {0}: {1}" -f $LASTEXITCODE, $Executable)
        }
    }
    finally {
        Pop-Location
    }
}

try {
    $parsedApiUri = $null
    if (-not [Uri]::TryCreate($ApiBaseUrl.Trim(), [UriKind]::Absolute, [ref]$parsedApiUri)) {
        Stop-MetraSetup 'API URL is not a valid absolute URL.'
    }
    if ($parsedApiUri.Scheme -ne 'https' -or
        [string]::IsNullOrWhiteSpace($parsedApiUri.Host) -or
        -not [string]::IsNullOrEmpty($parsedApiUri.UserInfo) -or
        -not [string]::IsNullOrEmpty($parsedApiUri.Query) -or
        -not [string]::IsNullOrEmpty($parsedApiUri.Fragment) -or
        $parsedApiUri.AbsolutePath -ne '/') {
        Stop-MetraSetup 'METRA Flutter currently accepts an HTTPS API origin only (no path, credentials, query, or fragment).'
    }

    $apiOrigin = $parsedApiUri.GetLeftPart([UriPartial]::Authority)
    $repo = [IO.Path]::GetFullPath($RepositoryPath)
    $flutterProject = Join-Path $repo 'flutter-app'
    $pubspec = Join-Path $flutterProject 'pubspec.yaml'

    if (-not (Test-Path -LiteralPath $pubspec -PathType Leaf)) {
        Stop-MetraSetup ("Canonical Flutter project not found: {0}" -f $pubspec)
    }

    $flutterCommand = Get-Command 'flutter' -ErrorAction SilentlyContinue
    if ($null -eq $flutterCommand) {
        Stop-MetraSetup 'Flutter SDK was not found in PATH. Install Flutter and reopen PowerShell.'
    }

    $adbCommand = Get-Command 'adb' -ErrorAction SilentlyContinue
    if ($null -eq $adbCommand) {
        Stop-MetraSetup 'Android Debug Bridge (adb) was not found in PATH. Install Android SDK Platform-Tools.'
    }

    Write-Host 'METRA Android setup — preflight' -ForegroundColor Green
    Write-Host ("Repository: {0}" -f $repo)
    Write-Host ("Flutter project: {0}" -f $flutterProject)
    Write-Host ("API origin: {0}" -f $apiOrigin)
    Write-Host 'Database credentials are never requested or copied to the phone.'

    & $flutterCommand.Source --version
    if ($LASTEXITCODE -ne 0) {
        Stop-MetraSetup 'Flutter SDK version check failed.'
    }

    $deviceOutput = & $adbCommand.Source devices
    if ($LASTEXITCODE -ne 0) {
        Stop-MetraSetup 'Unable to query Android devices through adb.'
    }

    $connectedDevices = @()
    foreach ($line in ($deviceOutput | Select-Object -Skip 1)) {
        $trimmed = ([string]$line).Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
        $parts = $trimmed -split '\s+'
        if ($parts.Count -ge 2 -and $parts[1] -eq 'device') {
            $connectedDevices += $parts[0]
        }
        elseif ($parts.Count -ge 2 -and $parts[1] -eq 'unauthorized') {
            Write-Warning ("Android device {0} is unauthorized. Unlock it and approve USB debugging." -f $parts[0])
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($DeviceSerial)) {
        if ($connectedDevices -notcontains $DeviceSerial) {
            Stop-MetraSetup ("Requested device is not authorized: {0}" -f $DeviceSerial)
        }
        $targetDevice = $DeviceSerial
    }
    else {
        if ($connectedDevices.Count -ne 1) {
            Stop-MetraSetup ("Expected exactly one authorized Android device; found {0}. Supply -DeviceSerial when multiple devices are connected." -f $connectedDevices.Count)
        }
        $targetDevice = $connectedDevices[0]
    }

    Write-Host ("Selected Android device: {0}" -f $targetDevice) -ForegroundColor Green

    Invoke-MetraCommand -Executable $flutterCommand.Source -Arguments @('pub', 'get') -WorkingDirectory $flutterProject
    Invoke-MetraCommand -Executable $flutterCommand.Source -Arguments @('analyze') -WorkingDirectory $flutterProject
    Invoke-MetraCommand -Executable $flutterCommand.Source -Arguments @('test') -WorkingDirectory $flutterProject
    Invoke-MetraCommand -Executable $flutterCommand.Source -Arguments @(
        'build', 'apk', '--debug',
        ("--dart-define=METRA_API_BASE_URL={0}" -f $apiOrigin)
    ) -WorkingDirectory $flutterProject

    $apkPath = Join-Path $flutterProject 'build\app\outputs\flutter-apk\app-debug.apk'
    if (-not (Test-Path -LiteralPath $apkPath -PathType Leaf)) {
        Stop-MetraSetup ("Flutter reported success but APK was not found: {0}" -f $apkPath)
    }

    & $adbCommand.Source -s $targetDevice install -r $apkPath
    if ($LASTEXITCODE -ne 0) {
        Stop-MetraSetup 'APK installation failed. Check device storage and Android installation permissions.'
    }

    Write-Host 'APK installed successfully.' -ForegroundColor Green
    Write-Host ("APK: {0}" -f $apkPath)

    if (-not $SkipApiProbe) {
        foreach ($probeName in @('health', 'ready')) {
            $probeUri = '{0}/api/v1/{1}' -f $apiOrigin, $probeName
            try {
                $response = Invoke-WebRequest -Uri $probeUri -Method Get -UseBasicParsing -TimeoutSec 10
                Write-Host ("API {0}: HTTP {1}" -f $probeName, [int]$response.StatusCode)
                if ($probeName -eq 'ready' -and [int]$response.StatusCode -ne 200) {
                    Write-Warning 'API is reachable but is not ready for operational traffic.'
                }
            }
            catch {
                $status = $null
                if ($_.Exception.Response -and $_.Exception.Response.StatusCode) {
                    $status = [int]$_.Exception.Response.StatusCode
                }
                if ($null -ne $status) {
                    Write-Warning ("API {0}: HTTP {1}; inspect backend readiness and logs." -f $probeName, $status)
                }
                else {
                    Write-Warning ("API {0} probe failed: {1}" -f $probeName, $_.Exception.Message)
                }
            }
        }
    }

    Write-Host 'Setup finished. The phone receives only the HTTPS API origin, never PostgreSQL credentials.' -ForegroundColor Green
}
catch {
    Stop-MetraSetup $_.Exception.Message
}
