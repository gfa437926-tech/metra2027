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
    if ($command) { return $command.Source }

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

    throw 'Android Platform Tools (adb.exe) were not found. Install Android SDK Platform-Tools with Android Studio, or add platform-tools to PATH.'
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
    throw 'The METRA Windows trial API is fixed to loopback port 5000. This deployment tool does not change the server listener.'
}

$script:AdbPath = Get-MetraAdbPath
$deviceOutput = @(Invoke-MetraAdb -Arguments @('devices', '-l'))
$devices = @(
    foreach ($line in $deviceOutput) {
        $value = $line.ToString().Trim()
        if ($value -match '^(?<serial>\S+)\s+(?<state>device|unauthorized|offline)(?:\s+(?<details>.*))?
    }
)

if ($DetectOnly) {
    if ($devices.Count -eq 0) {
        Write-Host 'لم يتم العثور على هاتف Android فعلي عبر ADB.' -ForegroundColor Yellow
    } else {
        $devices | Format-Table Serial, State, Details -AutoSize
    }
    Write-Host 'على الهاتف: فعّل خيارات المطوّر وتصحيح USB، ثم وافق على بصمة RSA عند ظهور الطلب.' -ForegroundColor Cyan
    exit 0
}

$unauthorized = @($devices | Where-Object { $_.State -eq 'unauthorized' })
if ($unauthorized.Count -gt 0) {
    throw "الهاتف ظاهر لكنه غير مصرح. افتح شاشة الهاتف ووافق على نافذة السماح بتصحيح USB، ثم أعد المحاولة. الأجهزة: $($unauthorized.Serial -join ', ')"
}

$available = @($devices | Where-Object { $_.State -eq 'device' })
if (-not [string]::IsNullOrWhiteSpace($Serial)) {
    $selected = @($available | Where-Object { $_.Serial -eq $Serial })
    if ($selected.Count -ne 1) {
        throw "الجهاز المحدد غير متصل أو غير مصرح: $Serial"
    }
    $selected = $selected[0]
} else {
    if ($available.Count -eq 0) {
        throw 'لم يتم العثور على هاتف مصرح به. صِل الهاتف بكابل USB، فعّل تصحيح USB، وافق على بصمة RSA، ثم أعد المحاولة.'
    }
    if ($available.Count -gt 1) {
        throw "يوجد أكثر من هاتف مصرح به. أعد التشغيل مع -Serial لتحديد واحد منها: $($available.Serial -join ', ')"
    }
    $selected = $available[0]
}

if ($RemoveReverse) {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    Write-Host "تم حذف تحويل USB للجهاز $($selected.Serial)." -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Join-Path $PSScriptRoot 'payload\android\METRA-Android-5plus-USB-Debug.apk'
}
if (-not (Test-Path -LiteralPath $ApkPath -PathType Leaf)) {
    throw "ملف APK غير موجود: $ApkPath. استخدم حزمة Windows الكاملة أو حدد -ApkPath."
}
$resolvedApk = (Resolve-Path -LiteralPath $ApkPath).Path

try {
    $health = Invoke-WebRequest -Uri "http://127.0.0.1:$ApiPort/api/v1/health" -UseBasicParsing -TimeoutSec 5
} catch {
    throw 'خدمة METRA API غير متاحة على الكمبيوتر. ثبّت PostgreSQL و.NET API وشغّل خدمة METRA_API_TRIAL أولاً.'
}
if ($health.StatusCode -ne 200) {
    throw "فشل فحص METRA API على الكمبيوتر: HTTP $($health.StatusCode)"
}

try {
    $healthBody = $health.Content | ConvertFrom-Json
    if ($healthBody.status -and $healthBody.status -ne 'healthy') {
        throw "METRA API is not healthy: $($healthBody.status)"
    }
} catch {
    if ($_.Exception.Message -like 'METRA API is not healthy:*') { throw }
}

try {
    $databaseReadiness = Invoke-WebRequest -Uri "http://127.0.0.1:$ApiPort/api/v1/health/local-postgres" -UseBasicParsing -TimeoutSec 8
} catch {
    throw 'قاعدة PostgreSQL أو مخطط METRA غير جاهز. افحص خدمة METRA_PostgreSQL_Trial وMETRA_API_TRIAL قبل تثبيت الهاتف.'
}
if ($databaseReadiness.StatusCode -ne 200) {
    throw "فشل فحص جاهزية PostgreSQL: HTTP $($databaseReadiness.StatusCode)"
}
try {
    $readinessBody = $databaseReadiness.Content | ConvertFrom-Json
    if ($readinessBody.status -ne 'connected' -or $readinessBody.database -ne 'metra_local') {
        throw 'لم يؤكد الخادم الاتصال بقاعدة metra_local.'
    }
} catch {
    if ($_.Exception.Message -like 'لم يؤكد الخادم*') { throw }
    throw 'تعذر التحقق من استجابة جاهزية PostgreSQL المحلية.'
}

Write-Host "الهاتف المحدد: $($selected.Serial)" -ForegroundColor Cyan
Write-Host 'إنشاء نفق USB إلى 127.0.0.1:5000 على الكمبيوتر...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', "tcp:$ApiPort", "tcp:$ApiPort") | Out-Null

Write-Host 'تثبيت تطبيق METRA...' -ForegroundColor Cyan
$installOutput = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'install', '-r', $resolvedApk)
$installText = ($installOutput | ForEach-Object { $_.ToString() }) -join ' '
if ($installText -notmatch 'Success') {
    throw "لم يؤكد ADB نجاح التثبيت. المخرجات: $installText"
}

$packagePath = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'shell', 'pm', 'path', $ApplicationId)
if (($packagePath -join ' ') -notmatch 'package:') {
    throw "لم يظهر التطبيق بعد التثبيت ضمن الحزمة $ApplicationId"
}

Write-Host 'تشغيل METRA على الهاتف...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @(
    '-s', $selected.Serial, 'shell', 'monkey',
    '-p', $ApplicationId,
    '-c', 'android.intent.category.LAUNCHER',
    '1'
) | Out-Null

Write-Host ''
Write-Host 'نجح تثبيت METRA وربطه بخدمة الكمبيوتر عبر USB.' -ForegroundColor Green
Write-Host 'قاعدة PostgreSQL تبقى على الكمبيوتر؛ الهاتف يتصل بخدمة .NET عبر ADB reverse.' -ForegroundColor Green
Write-Host 'لا يتم فتح منفذ PostgreSQL أو API على شبكة LAN، ولا تُنقل كلمات مرور قاعدة البيانات إلى الهاتف.' -ForegroundColor Green
Write-Host 'هذا مسار اختبار محلي عبر USB باستخدام APK Debug؛ ليس إصدار Android إنتاجياً موقعاً.' -ForegroundColor Yellow
) {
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
        Write-Host 'لم يتم العثور على هاتف Android فعلي عبر ADB.' -ForegroundColor Yellow
    } else {
        $devices | Format-Table Serial, State, Details -AutoSize
    }
    Write-Host 'على الهاتف: فعّل خيارات المطوّر وتصحيح USB، ثم وافق على بصمة RSA عند ظهور الطلب.' -ForegroundColor Cyan
    exit 0
}

$unauthorized = @($devices | Where-Object { $_.State -eq 'unauthorized' })
if ($unauthorized.Count -gt 0) {
    throw "الهاتف ظاهر لكنه غير مصرح. افتح شاشة الهاتف ووافق على نافذة السماح بتصحيح USB، ثم أعد المحاولة. الأجهزة: $($unauthorized.Serial -join ', ')"
}

$available = @($devices | Where-Object { $_.State -eq 'device' })
if (-not [string]::IsNullOrWhiteSpace($Serial)) {
    $selected = @($available | Where-Object { $_.Serial -eq $Serial })
    if ($selected.Count -ne 1) {
        throw "الجهاز المحدد غير متصل أو غير مصرح: $Serial"
    }
    $selected = $selected[0]
} else {
    if ($available.Count -eq 0) {
        throw 'لم يتم العثور على هاتف مصرح به. صِل الهاتف بكابل USB، فعّل تصحيح USB، وافق على بصمة RSA، ثم أعد المحاولة.'
    }
    if ($available.Count -gt 1) {
        throw "يوجد أكثر من هاتف مصرح به. أعد التشغيل مع -Serial لتحديد واحد منها: $($available.Serial -join ', ')"
    }
    $selected = $available[0]
}

if ($RemoveReverse) {
    Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', '--remove', "tcp:$ApiPort") | Out-Null
    Write-Host "تم حذف تحويل USB للجهاز $($selected.Serial)." -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    $ApkPath = Join-Path $PSScriptRoot 'payload\android\METRA-Android-5plus-USB-Debug.apk'
}
if (-not (Test-Path -LiteralPath $ApkPath -PathType Leaf)) {
    throw "ملف APK غير موجود: $ApkPath. استخدم حزمة Windows الكاملة أو حدد -ApkPath."
}
$resolvedApk = (Resolve-Path -LiteralPath $ApkPath).Path

try {
    $health = Invoke-WebRequest -Uri "http://127.0.0.1:$ApiPort/api/v1/health" -UseBasicParsing -TimeoutSec 5
} catch {
    throw 'خدمة METRA API غير متاحة على الكمبيوتر. ثبّت PostgreSQL و.NET API وشغّل خدمة METRA_API_TRIAL أولاً.'
}
if ($health.StatusCode -ne 200) {
    throw "فشل فحص METRA API على الكمبيوتر: HTTP $($health.StatusCode)"
}

try {
    $healthBody = $health.Content | ConvertFrom-Json
    if ($healthBody.status -and $healthBody.status -ne 'healthy') {
        throw "METRA API is not healthy: $($healthBody.status)"
    }
} catch {
    if ($_.Exception.Message -like 'METRA API is not healthy:*') { throw }
}

Write-Host "الهاتف المحدد: $($selected.Serial)" -ForegroundColor Cyan
Write-Host 'إنشاء نفق USB إلى 127.0.0.1:5000 على الكمبيوتر...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'reverse', "tcp:$ApiPort", "tcp:$ApiPort") | Out-Null

Write-Host 'تثبيت تطبيق METRA...' -ForegroundColor Cyan
$installOutput = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'install', '-r', $resolvedApk)
$installText = ($installOutput | ForEach-Object { $_.ToString() }) -join ' '
if ($installText -notmatch 'Success') {
    throw "لم يؤكد ADB نجاح التثبيت. المخرجات: $installText"
}

$packagePath = Invoke-MetraAdb -Arguments @('-s', $selected.Serial, 'shell', 'pm', 'path', $ApplicationId)
if (($packagePath -join ' ') -notmatch 'package:') {
    throw "لم يظهر التطبيق بعد التثبيت ضمن الحزمة $ApplicationId"
}

Write-Host 'تشغيل METRA على الهاتف...' -ForegroundColor Cyan
Invoke-MetraAdb -Arguments @(
    '-s', $selected.Serial, 'shell', 'monkey',
    '-p', $ApplicationId,
    '-c', 'android.intent.category.LAUNCHER',
    '1'
) | Out-Null

Write-Host ''
Write-Host 'نجح تثبيت METRA وربطه بخدمة الكمبيوتر عبر USB.' -ForegroundColor Green
Write-Host 'قاعدة PostgreSQL تبقى على الكمبيوتر؛ الهاتف يتصل بخدمة .NET عبر ADB reverse.' -ForegroundColor Green
Write-Host 'لا يتم فتح منفذ PostgreSQL أو API على شبكة LAN، ولا تُنقل كلمات مرور قاعدة البيانات إلى الهاتف.' -ForegroundColor Green
Write-Host 'هذا مسار اختبار محلي عبر USB باستخدام APK Debug؛ ليس إصدار Android إنتاجياً موقعاً.' -ForegroundColor Yellow
