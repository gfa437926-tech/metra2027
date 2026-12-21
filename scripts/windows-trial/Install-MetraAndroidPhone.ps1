[CmdletBinding()]
param(
    [string]$ApkPath,
    [string]$ApiOrigin = 'http://127.0.0.1:5000',
    [switch]$NoLaunch
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:AdbPath = $null
$script:AaptPath = $null
$script:DefaultPackage = Join-Path $PSScriptRoot '..\..\android\METRA-Android-API21-Local-Debug.apk'
$script:ResolvedApk = if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    [IO.Path]::GetFullPath($script:DefaultPackage)
} else {
    [IO.Path]::GetFullPath($ApkPath)
}
$script:PackageId = 'org.metra2027.mobile'
$script:ApiOrigin = $ApiOrigin.TrimEnd('/')

function Write-Log([string]$Message) {
    if ($null -eq $script:LogBox) { return }
    $script:LogBox.AppendText(('{0:HH:mm:ss}  {1}{2}' -f (Get-Date), $Message, [Environment]::NewLine))
    $script:LogBox.SelectionStart = $script:LogBox.TextLength
    $script:LogBox.ScrollToCaret()
    [System.Windows.Forms.Application]::DoEvents()
}

function Get-AndroidSdkRoots {
    $roots = @()
    foreach ($value in @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME)) {
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            $roots += $value
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $roots += (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    }
    return @($roots | Where-Object { Test-Path -LiteralPath $_ -PathType Container } | Select-Object -Unique)
}

function Resolve-AndroidTools {
    $adbCommand = Get-Command 'adb.exe' -ErrorAction SilentlyContinue
    if ($adbCommand) {
        $script:AdbPath = $adbCommand.Source
    }

    $sdkRoots = @(Get-AndroidSdkRoots)
    if (-not $script:AdbPath) {
        foreach ($root in $sdkRoots) {
            $candidate = Join-Path $root 'platform-tools\adb.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $script:AdbPath = $candidate
                break
            }
        }
    }

    foreach ($root in $sdkRoots) {
        $buildTools = Join-Path $root 'build-tools'
        if (-not (Test-Path -LiteralPath $buildTools -PathType Container)) { continue }
        $candidate = Get-ChildItem -LiteralPath $buildTools -Directory |
            Sort-Object -Property @{ Expression = {
                try { [version]$_.Name } catch { [version]'0.0' }
            } } -Descending |
            ForEach-Object { Join-Path $_.FullName 'aapt.exe' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            Select-Object -First 1
        if ($candidate) {
            $script:AaptPath = $candidate
            break
        }
    }

    if (-not $script:AdbPath) {
        throw 'لم يتم العثور على adb.exe. ثبّت Android SDK Platform-Tools أو أضف مجلد platform-tools إلى PATH.'
    }
    if (-not $script:AaptPath) {
        throw 'لم يتم العثور على aapt.exe. ثبّت Android SDK Build-Tools من Android Studio.'
    }
}

function Invoke-Adb {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    $output = & $script:AdbPath @Arguments 2>&1
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        $detail = ($output | Out-String).Trim()
        throw "فشل ADB (exit=$exitCode): $detail"
    }
    return @($output | ForEach-Object { [string]$_ })
}

function Get-UsbDevices {
    $lines = Invoke-Adb -Arguments @('devices', '-l')
    $devices = @()
    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ($trimmed -notmatch '^\S+\s+\S+' -or $trimmed -match '^List of devices attached') {
            continue
        }
        $parts = @($trimmed -split '\s+')
        if ($parts.Count -lt 2) { continue }
        $serial = $parts[0]
        $state = $parts[1]
        # This manager deliberately supports physical USB transport, not Wi-Fi debugging.
        if ($trimmed -notmatch '\busb:\S+') { continue }

        $model = 'غير معروف'
        $sdk = 0
        if ($state -eq 'device') {
            try {
                $modelResult = Invoke-Adb -Arguments @('-s', $serial, 'shell', 'getprop', 'ro.product.model')
                if ($modelResult.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($modelResult[0])) {
                    $model = $modelResult[0].Trim()
                }
                $sdkResult = Invoke-Adb -Arguments @('-s', $serial, 'shell', 'getprop', 'ro.build.version.sdk')
                if ($sdkResult.Count -gt 0) {
                    [void][int]::TryParse($sdkResult[0].Trim(), [ref]$sdk)
                }
            } catch {
                $model = 'تعذر قراءة معلومات الجهاز'
            }
        }

        $stateLabel = switch ($state) {
            'device' { 'متصل ومصرح' }
            'unauthorized' { 'بانتظار موافقة تصحيح USB' }
            'offline' { 'غير متصل حالياً' }
            default { "الحالة: $state" }
        }
        $devices += [pscustomobject]@{
            Serial = $serial
            State = $state
            Model = $model
            Sdk = $sdk
            Display = "$model | Android SDK $sdk | $serial | $stateLabel"
        }
    }
    return $devices
}

function Test-ApiHealth {
    $uri = "$($script:ApiOrigin)/api/v1/health"
    try {
        $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 5
        if ([int]$response.StatusCode -ne 200) {
            throw "HTTP $($response.StatusCode)"
        }
        return $true
    } catch {
        throw "خدمة METRA API على الكمبيوتر غير جاهزة على $uri. شغّل تثبيت METRA على الكمبيوتر وتأكد من أن الخدمة تعمل. التفاصيل: $($_.Exception.Message)"
    }
}

function Test-Apk {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "ملف APK غير موجود: $Path"
    }

    $badging = & $script:AaptPath dump badging $Path 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "تعذر قراءة بيانات APK بواسطة aapt: $(($badging | Out-String).Trim())"
    }
    $text = $badging -join [Environment]::NewLine
    if ($text -notmatch "package:\s+name='$([regex]::Escape($script:PackageId))'") {
        throw "هذا ليس تطبيق METRA المتوقع. يجب أن يكون applicationId هو $($script:PackageId)."
    }
    if ($text -notmatch "sdkVersion:'21'") {
        throw 'ملف APK ليس مبنياً بحد أدنى Android API 21. استخدم حزمة Android 5+ المرفقة مع METRA.'
    }
    Write-Log 'تم التحقق من هوية التطبيق وأن الحد الأدنى Android 5.0 / API 21.'
}

function Set-UsbReverse([string]$Serial) {
    # ADB reverse maps the phone's loopback API URL to the PC loopback listener.
    # PostgreSQL remains private to the PC and is never exposed to the phone.
    try {
        [void](Invoke-Adb -Arguments @('-s', $Serial, 'reverse', '--remove', 'tcp:5000'))
    } catch {
        # There may be no previous mapping; continue to create the intended mapping.
    }
    [void](Invoke-Adb -Arguments @('-s', $Serial, 'reverse', 'tcp:5000', 'tcp:5000'))
    $mappings = Invoke-Adb -Arguments @('-s', $Serial, 'reverse', '--list')
    if (-not (($mappings -join [Environment]::NewLine) -match 'tcp:5000\s+tcp:5000')) {
        throw 'لم يتمكن ADB من تأكيد نفق USB للمنفذ 5000.'
    }
}

function Remove-UsbReverse([string]$Serial) {
    [void](Invoke-Adb -Arguments @('-s', $Serial, 'reverse', '--remove', 'tcp:5000'))
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'METRA 2027 — تثبيت الهاتف عبر USB'
$form.StartPosition = 'CenterScreen'
$form.Size = New-Object System.Drawing.Size(850, 620)
$form.MinimumSize = New-Object System.Drawing.Size(760, 540)
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$form.RightToLeft = [System.Windows.Forms.RightToLeft]::Yes
$form.RightToLeftLayout = $true

$title = New-Object System.Windows.Forms.Label
$title.Text = 'تثبيت METRA على هاتف Android المتصل'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 16, [System.Drawing.FontStyle]::Bold)
$title.Location = New-Object System.Drawing.Point(20, 18)
$title.Size = New-Object System.Drawing.Size(790, 38)
$form.Controls.Add($title)

$description = New-Object System.Windows.Forms.Label
$description.Text = 'يكتشف الهاتف عبر USB، يثبت APK المتوافق مع Android 5+، ويربطه بخدمة .NET على الكمبيوتر عبر ADB reverse.'
$description.Location = New-Object System.Drawing.Point(20, 60)
$description.Size = New-Object System.Drawing.Size(790, 36)
$form.Controls.Add($description)

$deviceLabel = New-Object System.Windows.Forms.Label
$deviceLabel.Text = 'الهاتف المتصل عبر USB'
$deviceLabel.Location = New-Object System.Drawing.Point(20, 108)
$deviceLabel.Size = New-Object System.Drawing.Size(180, 24)
$form.Controls.Add($deviceLabel)

$deviceList = New-Object System.Windows.Forms.ComboBox
$deviceList.Location = New-Object System.Drawing.Point(20, 135)
$deviceList.Size = New-Object System.Drawing.Size(610, 28)
$deviceList.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$deviceList.DisplayMember = 'Display'
$form.Controls.Add($deviceList)

$refresh = New-Object System.Windows.Forms.Button
$refresh.Text = 'تحديث الهواتف'
$refresh.Location = New-Object System.Drawing.Point(645, 133)
$refresh.Size = New-Object System.Drawing.Size(165, 32)
$form.Controls.Add($refresh)

$apkLabel = New-Object System.Windows.Forms.Label
$apkLabel.Text = 'ملف التطبيق (Android 5+ / API 21)'
$apkLabel.Location = New-Object System.Drawing.Point(20, 178)
$apkLabel.Size = New-Object System.Drawing.Size(300, 24)
$form.Controls.Add($apkLabel)

$apkBox = New-Object System.Windows.Forms.TextBox
$apkBox.Location = New-Object System.Drawing.Point(20, 205)
$apkBox.Size = New-Object System.Drawing.Size(610, 26)
$apkBox.ReadOnly = $true
$apkBox.Text = $script:ResolvedApk
$form.Controls.Add($apkBox)

$browse = New-Object System.Windows.Forms.Button
$browse.Text = 'اختيار APK'
$browse.Location = New-Object System.Drawing.Point(645, 202)
$browse.Size = New-Object System.Drawing.Size(165, 32)
$form.Controls.Add($browse)

$status = New-Object System.Windows.Forms.Label
$status.Text = 'الحالة: بانتظار فحص البيئة'
$status.Location = New-Object System.Drawing.Point(20, 248)
$status.Size = New-Object System.Drawing.Size(790, 28)
$status.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($status)

$install = New-Object System.Windows.Forms.Button
$install.Text = 'تثبيت وربط الهاتف بالكمبيوتر'
$install.Location = New-Object System.Drawing.Point(20, 285)
$install.Size = New-Object System.Drawing.Size(300, 42)
$install.Enabled = $false
$form.Controls.Add($install)

$disconnect = New-Object System.Windows.Forms.Button
$disconnect.Text = 'إزالة نفق USB'
$disconnect.Location = New-Object System.Drawing.Point(335, 285)
$disconnect.Size = New-Object System.Drawing.Size(180, 42)
$disconnect.Enabled = $false
$form.Controls.Add($disconnect)

$logLabel = New-Object System.Windows.Forms.Label
$logLabel.Text = 'سجل العملية'
$logLabel.Location = New-Object System.Drawing.Point(20, 345)
$logLabel.Size = New-Object System.Drawing.Size(150, 22)
$form.Controls.Add($logLabel)

$script:LogBox = New-Object System.Windows.Forms.TextBox
$script:LogBox.Location = New-Object System.Drawing.Point(20, 372)
$script:LogBox.Size = New-Object System.Drawing.Size(790, 160)
$script:LogBox.Multiline = $true
$script:LogBox.ReadOnly = $true
$script:LogBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$script:LogBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$form.Controls.Add($script:LogBox)

$footer = New-Object System.Windows.Forms.Label
$footer.Text = 'مهم: PostgreSQL تبقى على الكمبيوتر. الهاتف يتصل بخدمة .NET عبر USB فقط. تهيئة أول مدير METRA ما تزال خطوة منفصلة غير مكتملة.'
$footer.Location = New-Object System.Drawing.Point(20, 540)
$footer.Size = New-Object System.Drawing.Size(790, 35)
$footer.ForeColor = [System.Drawing.Color]::DarkRed
$form.Controls.Add($footer)

$openFile = New-Object System.Windows.Forms.OpenFileDialog
$openFile.Filter = 'Android package (*.apk)|*.apk'
$openFile.Title = 'اختيار حزمة METRA Android'

$refresh.Add_Click({
    try {
        $deviceList.Items.Clear()
        $devices = @(Get-UsbDevices)
        foreach ($device in $devices) { [void]$deviceList.Items.Add($device) }
        if ($deviceList.Items.Count -eq 1) { $deviceList.SelectedIndex = 0 }
        Write-Log "تم العثور على $($devices.Count) جهاز USB."
        $status.Text = if ($devices.Count -eq 0) {
            'الحالة: لم يُكتشف هاتف USB مصرح به. فعّل تصحيح USB واقبل رسالة السماح على الهاتف.'
        } else {
            'الحالة: اختر الهاتف المطلوب من القائمة.'
        }
        $disconnect.Enabled = $devices.Count -gt 0
    } catch {
        $status.Text = 'الحالة: تعذر فحص أجهزة USB.'
        Write-Log $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'METRA', 'OK', 'Error') | Out-Null
    }
})

$browse.Add_Click({
    if ($openFile.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $apkBox.Text = $openFile.FileName
        $script:ResolvedApk = $openFile.FileName
    }
})

$install.Add_Click({
    $device = $deviceList.SelectedItem
    if ($null -eq $device) {
        [System.Windows.Forms.MessageBox]::Show('اختر هاتفاً من القائمة أولاً.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }
    if ($device.State -ne 'device') {
        [System.Windows.Forms.MessageBox]::Show('الهاتف غير مصرح. افتح قفل الشاشة واقبل رسالة USB debugging ثم حدّث القائمة.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }
    if ($device.Sdk -lt 21) {
        [System.Windows.Forms.MessageBox]::Show('هذا الهاتف أقدم من Android 5.0 / API 21 وغير مدعوم.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }

    $install.Enabled = $false
    $refresh.Enabled = $false
    $status.Text = 'الحالة: التحقق من API وملف التطبيق...'
    try {
        $script:ResolvedApk = $apkBox.Text.Trim()
        Resolve-AndroidTools
        Write-Log "ADB: $script:AdbPath"
        Write-Log "AAPT: $script:AaptPath"
        Test-ApiHealth
        Write-Log 'خدمة .NET API تستجيب على الكمبيوتر.'
        Test-Apk -Path $script:ResolvedApk

        $status.Text = 'الحالة: إعداد نفق USB...'
        Set-UsbReverse -Serial $device.Serial
        Write-Log 'تم إعداد نفق USB: هاتف 127.0.0.1:5000 ← API الكمبيوتر 127.0.0.1:5000.'

        $status.Text = 'الحالة: تثبيت التطبيق على الهاتف...'
        $installOutput = Invoke-Adb -Arguments @('-s', $device.Serial, 'install', '-r', $script:ResolvedApk)
        Write-Log ($installOutput -join ' ')
        $packagePath = Invoke-Adb -Arguments @('-s', $device.Serial, 'shell', 'pm', 'path', $script:PackageId)
        if (-not (($packagePath -join [Environment]::NewLine) -match 'package:')) {
            throw 'لم يتمكن Android من تأكيد تثبيت تطبيق METRA.'
        }
        Write-Log 'تم تأكيد وجود حزمة METRA على الهاتف.'

        if (-not $NoLaunch) {
            $status.Text = 'الحالة: تشغيل التطبيق...'
            $launchOutput = Invoke-Adb -Arguments @('-s', $device.Serial, 'shell', 'monkey', '-p', $script:PackageId, '-c', 'android.intent.category.LAUNCHER', '1')
            Write-Log ($launchOutput -join ' ')
        }

        $status.Text = 'الحالة: اكتمل التثبيت وربط USB.'
        Write-Log 'تم تثبيت METRA وربطه بخدمة الكمبيوتر.'
        Write-Log 'ملاحظة: اتصال API جاهز للفحص؛ الدخول التشغيلي ينتظر إكمال تهيئة أول مدير معتمد.'
        $disconnect.Enabled = $true
        [System.Windows.Forms.MessageBox]::Show(
            'تم تثبيت METRA وربطه بخدمة الكمبيوتر عبر USB.' + [Environment]::NewLine +
            'تبقى تهيئة أول مدير METRA مطلوبة قبل استخدام الوظائف التشغيلية.',
            'METRA 2027',
            'OK',
            'Information'
        ) | Out-Null
    } catch {
        $status.Text = 'الحالة: لم يكتمل التثبيت أو الربط.'
        Write-Log $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'METRA', 'OK', 'Error') | Out-Null
    } finally {
        $install.Enabled = $true
        $refresh.Enabled = $true
    }
})

$disconnect.Add_Click({
    $device = $deviceList.SelectedItem
    if ($null -eq $device) {
        [System.Windows.Forms.MessageBox]::Show('اختر الهاتف أولاً.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }
    try {
        Resolve-AndroidTools
        Remove-UsbReverse -Serial $device.Serial
        Write-Log 'تمت إزالة نفق USB للمنفذ 5000.'
        $status.Text = 'الحالة: أزيل نفق USB.'
    } catch {
        Write-Log $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'METRA', 'OK', 'Error') | Out-Null
    }
})

$form.Add_Shown({
    try {
        Resolve-AndroidTools
        Write-Log 'تم العثور على أدوات Android SDK.'
        $install.Enabled = Test-Path -LiteralPath $apkBox.Text -PathType Leaf
        if (-not $install.Enabled) {
            Write-Log 'ملف APK غير موجود داخل الحزمة. استخدم زر اختيار APK.'
        }
        & $refresh.PerformClick()
    } catch {
        $status.Text = 'الحالة: أدوات Android SDK غير مكتملة.'
        Write-Log $_.Exception.Message
    }
})

[void]$form.ShowDialog()
