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
$script:AaptPath = $null

function Get-MetraAndroidSdkRoots {
    $roots = @()
    foreach ($value in @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME)) {
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            $roots += $value
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $roots += (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    }
    return @(
        $roots |
            Where-Object { Test-Path -LiteralPath $_ -PathType Container } |
            Select-Object -Unique
    )
}

function Resolve-MetraAndroidTools {
    $adbCommand = Get-Command 'adb.exe' -ErrorAction SilentlyContinue
    if ($adbCommand) {
        $script:AdbPath = $adbCommand.Source
    }

    $sdkRoots = @(Get-MetraAndroidSdkRoots)
    if (-not $script:AdbPath) {
        foreach ($sdkRoot in $sdkRoots) {
            $candidate = Join-Path $sdkRoot 'platform-tools\adb.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $script:AdbPath = $candidate
                break
            }
        }
    }

    foreach ($sdkRoot in $sdkRoots) {
        $buildTools = Join-Path $sdkRoot 'build-tools'
        if (-not (Test-Path -LiteralPath $buildTools -PathType Container)) {
            continue
        }

        $versions = Get-ChildItem -LiteralPath $buildTools -Directory |
            Sort-Object -Property @{
                Expression = {
                    try { [version]$_.Name } catch { [version]'0.0' }
                }
            } -Descending

        foreach ($version in $versions) {
            $candidate = Join-Path $version.FullName 'aapt.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $script:AaptPath = $candidate
                break
            }
        }
        if ($script:AaptPath) { break }
    }

    if (-not $script:AdbPath) {
        throw 'Android SDK Platform-Tools (adb.exe) غير موجودة. ثبّت Platform-Tools أو أضف مجلد platform-tools إلى PATH.'
    }
    if (-not $script:AaptPath) {
        throw 'Android SDK Build-Tools (aapt.exe) غير موجودة. ثبّت Build-Tools من Android Studio للتحقق من APK.'
    }
}

function Invoke-MetraAdb {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)

    $output = @(& $script:AdbPath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        $detail = ($output | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
        throw ("فشل أمر ADB (exit=$exitCode): " + ($Arguments -join ' ') + [Environment]::NewLine + $detail)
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

        # Only physical USB transports are accepted. Emulator and Wi-Fi debugging
        # are intentionally excluded from this local USB deployment path.
        if ($deviceSerial -match '^(emulator-|localhost:)') { continue }
        if ($details -notmatch '(^|\s)usb:\S+') { continue }

        $model = 'غير معروف'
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
            } catch {
                $model = 'تعذر قراءة معلومات الجهاز'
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
        throw "الهاتف متصل لكنه غير مصرح. افتح قفل الهاتف ووافق على نافذة USB debugging (RSA)، ثم أعد المحاولة: $($unauthorized.Serial -join ', ')"
    }

    $available = @($Devices | Where-Object { $_.State -eq 'device' })
    if (-not [string]::IsNullOrWhiteSpace($Serial)) {
        $selected = @($available | Where-Object { $_.Serial -eq $Serial })
        if ($selected.Count -ne 1) {
            throw "الهاتف المحدد غير متصل أو غير مصرح: $Serial"
        }
        return $selected[0]
    }

    if ($available.Count -eq 0) {
        throw 'لم يتم العثور على هاتف USB مصرح به. صِل الهاتف، فعّل USB debugging ووافق على بصمة RSA.'
    }
    if ($available.Count -gt 1) {
        throw "يوجد أكثر من هاتف USB مصرح به. أعد التشغيل مع -Serial لتحديد واحد منها: $($available.Serial -join ', ')"
    }
    return $available[0]
}

function Test-MetraApk {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "ملف APK غير موجود: $Path"
    }

    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $badging = @(& $script:AaptPath dump badging $resolved 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "تعذر قراءة بيانات APK بواسطة aapt.exe: $(($badging | Out-String).Trim())"
    }

    $packageLine = $badging | Where-Object { $_.ToString().StartsWith('package:') } | Select-Object -First 1
    if ($null -eq $packageLine -or $packageLine.ToString() -notmatch "name='$([regex]::Escape($ApplicationId))'") {
        throw "ملف APK لا يحمل applicationId المتوقع: $ApplicationId"
    }

    $sdkLine = $badging | Where-Object { $_.ToString().StartsWith('sdkVersion:') } | Select-Object -First 1
    if ($null -eq $sdkLine -or $sdkLine.ToString() -notmatch "sdkVersion:'21'") {
        throw 'ملف APK ليس متوافقاً مع الحد الأدنى Android 5.0 / API 21.'
    }

    return $resolved
}

function Test-MetraComputerReadiness {
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/v1/health" -TimeoutSec 5
    } catch {
        throw 'METRA .NET API is unavailable on the PC. Install PostgreSQL and start METRA_API_TRIAL.'
    }

    if ($health.status -ne 'healthy') {
        throw "METRA API did not report healthy status: $($health.status)"
    }

    # The local PostgreSQL health endpoint requires an already configured
    # bootstrap identity. First-install intentionally has no administrator yet,
    # so use the read-only setup status endpoint to validate PostgreSQL/schema.
    try {
        $setup = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/v1/setup/local/status" -TimeoutSec 8
    } catch {
        throw 'METRA local setup status endpoint is unavailable. Check PostgreSQL and METRA_API_TRIAL.'
    }

    $notReadyStates = @('dependencies_missing', 'database_unavailable', 'schema_incompatible')
    if ($notReadyStates -contains $setup.state) {
        throw "METRA PostgreSQL/schema is not ready: $($setup.state)"
    }

    $readyStates = @('administrator_setup_required', 'legacy_auth_configured', 'bootstrap_account_unavailable')
    if ($readyStates -notcontains $setup.state) {
        throw "METRA returned an unknown local setup state: $($setup.state)"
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
    throw 'منفذ METRA المحلي ثابت على 5000. لا يغير مدير USB منفذ API.'
}

Resolve-MetraAndroidTools
$devices = @(Get-MetraUsbDevices)

if ($DetectOnly) {
    if ($devices.Count -eq 0) {
        Write-Host 'لم يتم العثور على هاتف Android فعلي عبر USB.' -ForegroundColor Yellow
    } else {
        $devices | Format-Table Serial, State, Model, Sdk, Details -AutoSize
    }
    Write-Host 'فعّل خيارات المطوّر وتصحيح USB، ثم وافق على بصمة RSA عند ظهور الطلب.' -ForegroundColor Cyan
    exit 0
}

$selected = Get-MetraSelectedDevice -Devices $devices
if ($selected.Sdk -lt 21) {
    throw "الجهاز $($selected.Model) يستخدم API $($selected.Sdk). الحد الأدنى المدعوم هو Android 5.0 / API 21."
}

if ($RemoveReverse) {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    Write-Host "تم حذف نفق USB إلى API من الجهاز $($selected.Serial)." -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Join-Path $PSScriptRoot 'payload\android\METRA-Android-5plus-USB-Debug.apk'
}

$resolvedApk = Test-MetraApk -Path $ApkPath
Test-MetraComputerReadiness

Write-Host "الهاتف المحدد: $($selected.Model) / API $($selected.Sdk) / $($selected.Serial)" -ForegroundColor Cyan
Write-Host 'قاعدة PostgreSQL وخدمة .NET جاهزتان على الكمبيوتر.' -ForegroundColor Green
Write-Host 'إنشاء نفق USB محصور على 127.0.0.1:5000...' -ForegroundColor Cyan

try {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', "tcp:$ApiPort", "tcp:$ApiPort") | Out-Null
    $mappings = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--list'))
    if (($mappings -join [Environment]::NewLine) -notmatch 'tcp:5000\s+tcp:5000') {
        throw 'لم يؤكد ADB إنشاء نفق USB للمنفذ المحلي 5000.'
    }

    Write-Host 'تثبيت تطبيق METRA...' -ForegroundColor Cyan
    $installOutput = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'install', '-r', $resolvedApk))
    $installText = ($installOutput | ForEach-Object { $_.ToString() }) -join ' '
    if ($installText -notmatch '\bSuccess\b') {
        throw "لم يؤكد ADB نجاح التثبيت. المخرجات: $installText"
    }

    $packagePath = @(Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'shell', 'pm', 'path', $ApplicationId))
    if (($packagePath -join ' ') -notmatch 'package:') {
        throw "لم يظهر التطبيق بعد التثبيت ضمن الحزمة $ApplicationId"
    }

    Write-Host 'تشغيل METRA على الهاتف...' -ForegroundColor Cyan
    Invoke-MetraAdb -Arguments @(
        '-s', $selected.Serial,
        'shell', 'monkey',
        '-p', $ApplicationId,
        '-c', 'android.intent.category.LAUNCHER',
        '1'
    ) | Out-Null
} catch {
    try {
        Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    } catch {}
    throw
}

Write-Host ''
Write-Host 'نجح تثبيت METRA وربطه بخدمة الكمبيوتر عبر USB.' -ForegroundColor Green
Write-Host 'الهاتف يتصل بخدمة .NET عبر نفق USB فقط؛ PostgreSQL تبقى على الكمبيوتر.' -ForegroundColor Green
Write-Host 'لم يُفتح منفذ PostgreSQL أو API على شبكة LAN، ولم تُنقل كلمات مرور قاعدة البيانات إلى الهاتف.' -ForegroundColor Green
Write-Host 'هذا مسار اختبار محلي عبر USB باستخدام APK Debug؛ ليس إصدار Android إنتاجياً موقعاً.' -ForegroundColor Yellow
