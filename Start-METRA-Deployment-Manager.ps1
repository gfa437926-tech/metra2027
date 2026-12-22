[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$root = $PSScriptRoot
$installer = Join-Path $root 'Launch-METRA-Installer.ps1'
$desktopApp = Join-Path $root 'app\mobile.exe'
$deployScript = Join-Path $root 'scripts\windows-trial\Deploy-MetraAndroidUsb.ps1'
$defaultApk = Join-Path $root 'scripts\windows-trial\payload\android\METRA-Android-5plus-USB-Debug.apk'

function Find-Adb {
    $command = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $roots = @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME, (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    foreach ($sdk in $roots) {
        $path = Join-Path $sdk 'platform-tools\adb.exe'
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
    return $null
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'METRA 2027 — مدير التثبيت والربط'
$form.StartPosition = 'CenterScreen'
$form.Size = New-Object System.Drawing.Size(820, 650)
$form.MinimumSize = New-Object System.Drawing.Size(760, 600)
$form.RightToLeft = 'Yes'
$form.RightToLeftLayout = $true
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$form.BackColor = [System.Drawing.Color]::FromArgb(245, 248, 252)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'مدير تثبيت وربط METRA 2027'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 17, [System.Drawing.FontStyle]::Bold)
$title.Location = New-Object System.Drawing.Point(24, 18)
$title.Size = New-Object System.Drawing.Size(750, 38)
$form.Controls.Add($title)

$intro = New-Object System.Windows.Forms.Label
$intro.Text = 'تثبيت PostgreSQL و.NET API على الكمبيوتر، ثم توصيل هاتف Android وتثبيت تطبيق Flutter عبر USB.'
$intro.Location = New-Object System.Drawing.Point(26, 60)
$intro.Size = New-Object System.Drawing.Size(750, 42)
$form.Controls.Add($intro)

$pcGroup = New-Object System.Windows.Forms.GroupBox
$pcGroup.Text = 'أولاً — الكمبيوتر وقاعدة البيانات'
$pcGroup.Location = New-Object System.Drawing.Point(24, 112)
$pcGroup.Size = New-Object System.Drawing.Size(752, 142)
$form.Controls.Add($pcGroup)

$btnInstall = New-Object System.Windows.Forms.Button
$btnInstall.Text = 'تثبيت PostgreSQL وخدمة .NET'
$btnInstall.Location = New-Object System.Drawing.Point(500, 34)
$btnInstall.Size = New-Object System.Drawing.Size(225, 42)
$pcGroup.Controls.Add($btnInstall)

$btnOpenDesktop = New-Object System.Windows.Forms.Button
$btnOpenDesktop.Text = 'فتح تطبيق الكمبيوتر'
$btnOpenDesktop.Location = New-Object System.Drawing.Point(260, 34)
$btnOpenDesktop.Size = New-Object System.Drawing.Size(225, 42)
$pcGroup.Controls.Add($btnOpenDesktop)

$btnCheck = New-Object System.Windows.Forms.Button
$btnCheck.Text = 'فحص خدمات الكمبيوتر'
$btnCheck.Location = New-Object System.Drawing.Point(20, 34)
$btnCheck.Size = New-Object System.Drawing.Size(225, 42)
$pcGroup.Controls.Add($btnCheck)

$pcStatus = New-Object System.Windows.Forms.Label
$pcStatus.Text = 'حالة PostgreSQL و.NET API: لم يتم الفحص بعد.'
$pcStatus.Location = New-Object System.Drawing.Point(22, 91)
$pcStatus.Size = New-Object System.Drawing.Size(700, 30)
$pcGroup.Controls.Add($pcStatus)

$phoneGroup = New-Object System.Windows.Forms.GroupBox
$phoneGroup.Text = 'ثانياً — الهاتف المتصل عبر USB'
$phoneGroup.Location = New-Object System.Drawing.Point(24, 266)
$phoneGroup.Size = New-Object System.Drawing.Size(752, 185)
$form.Controls.Add($phoneGroup)

$apkLabel = New-Object System.Windows.Forms.Label
$apkLabel.Text = 'ملف تثبيت Android (APK):'
$apkLabel.Location = New-Object System.Drawing.Point(22, 32)
$apkLabel.Size = New-Object System.Drawing.Size(700, 25)
$phoneGroup.Controls.Add($apkLabel)

$apkBox = New-Object System.Windows.Forms.TextBox
$apkBox.Location = New-Object System.Drawing.Point(22, 60)
$apkBox.Size = New-Object System.Drawing.Size(555, 30)
$apkBox.RightToLeft = 'No'
$apkBox.Text = $defaultApk
$phoneGroup.Controls.Add($apkBox)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = 'اختيار APK'
$btnBrowse.Location = New-Object System.Drawing.Point(590, 57)
$btnBrowse.Size = New-Object System.Drawing.Size(135, 34)
$phoneGroup.Controls.Add($btnBrowse)

$btnDetect = New-Object System.Windows.Forms.Button
$btnDetect.Text = 'اكتشاف الهاتف'
$btnDetect.Location = New-Object System.Drawing.Point(500, 108)
$btnDetect.Size = New-Object System.Drawing.Size(225, 42)
$phoneGroup.Controls.Add($btnDetect)

$btnDeploy = New-Object System.Windows.Forms.Button
$btnDeploy.Text = 'تثبيت التطبيق وربطه بالكمبيوتر'
$btnDeploy.Location = New-Object System.Drawing.Point(22, 108)
$btnDeploy.Size = New-Object System.Drawing.Size(455, 42)
$phoneGroup.Controls.Add($btnDeploy)

$logGroup = New-Object System.Windows.Forms.GroupBox
$logGroup.Text = 'الحالة والتعليمات'
$logGroup.Location = New-Object System.Drawing.Point(24, 463)
$logGroup.Size = New-Object System.Drawing.Size(752, 135)
$form.Controls.Add($logGroup)

$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.RightToLeft = 'Yes'
$log.Location = New-Object System.Drawing.Point(18, 25)
$log.Size = New-Object System.Drawing.Size(710, 92)
$log.Text = ('1. ثبّت PostgreSQL و.NET API على الكمبيوتر أولاً.' + [Environment]::NewLine + '2. فعّل تصحيح USB على الهاتف ووافق على بصمة RSA.' + [Environment]::NewLine + '3. اضغط اكتشاف الهاتف ثم تثبيت التطبيق.')
$logGroup.Controls.Add($log)

function Add-Log {
    param([string]$Message)
    $log.AppendText([Environment]::NewLine + $Message)
}

$btnBrowse.Add_Click({
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = 'Android application (*.apk)|*.apk'
    $dialog.Title = 'اختر ملف METRA APK'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $apkBox.Text = $dialog.FileName
    }
})

$btnCheck.Add_Click({
    $pg = Get-Service -Name 'METRA_PostgreSQL_Trial' -ErrorAction SilentlyContinue
    $api = Get-Service -Name 'METRA_API_TRIAL' -ErrorAction SilentlyContinue
    $pgText = if ($pg) { $pg.Status.ToString() } else { 'غير مثبت' }
    $apiText = if ($api) { $api.Status.ToString() } else { 'غير مثبت' }
    $healthText = 'غير متاح'
    $databaseText = 'غير متاح'
    $setupText = 'غير مفحوص'
    try {
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:5000/api/v1/health' -TimeoutSec 4
        if ($response.status -eq 'healthy') { $healthText = 'يعمل' }
    } catch {}
    try {
        $setup = Invoke-RestMethod -Uri 'http://127.0.0.1:5000/api/v1/setup/local/status' -TimeoutSec 6
        $setupText = [string]$setup.state
        $readyStates = @('administrator_setup_required', 'legacy_auth_configured', 'bootstrap_account_unavailable')
        if ($readyStates -contains $setup.state) {
            $databaseText = 'metra_local والمخطط جاهزان'
        } else {
            $databaseText = "قاعدة البيانات غير جاهزة: $($setup.state)"
        }
        if ($setup.state -eq 'administrator_setup_required' -or
            $setup.state -eq 'bootstrap_account_unavailable' -or
            $setup.canCreateAdministrator -eq $false) {
            $setupText += ' — المدير الأول غير مهيأ'
        }
    } catch {
        $setupText = 'فشل فحص الإعداد الأولي'
        $databaseText = 'تعذر التحقق من قاعدة البيانات'
    }

    $pcStatus.Text = "PostgreSQL: $pgText    .NET API: $apiText    API: $healthText    DB: $databaseText"
    Add-Log $pcStatus.Text
    Add-Log "حالة الإعداد الأولي: $setupText"

    # Never offer a second database bootstrap over an existing/partial installation.
    if ($pg -or $api) {
        $btnInstall.Enabled = $false
        $btnInstall.Text = 'تم إنشاء خدمات الكمبيوتر'
    } else {
        $btnInstall.Enabled = $true
        $btnInstall.Text = 'تثبيت PostgreSQL وخدمة .NET'
    }
})

$btnInstall.Add_Click({
    $existingPostgres = Get-Service -Name 'METRA_PostgreSQL_Trial' -ErrorAction SilentlyContinue
    $existingApi = Get-Service -Name 'METRA_API_TRIAL' -ErrorAction SilentlyContinue
    if ($existingPostgres -or $existingApi) {
        [System.Windows.Forms.MessageBox]::Show(
            'تم العثور على خدمات تثبيت سابقة أو جزئية. لن يعاد تهيئة قاعدة البيانات تلقائياً. راجع حالة الخدمات وسجل التثبيت قبل أي إجراء إصلاح.',
            'METRA — حماية قاعدة البيانات',
            'OK',
            'Warning'
        ) | Out-Null
        Add-Log 'تم منع إعادة تشغيل Bootstrap فوق تثبيت PostgreSQL/API موجود.'
        return
    }
    if (-not (Test-Path -LiteralPath $installer -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show('ملفات تثبيت METRA غير مكتملة.', 'METRA', 'OK', 'Error') | Out-Null
        return
    }
    try {
        $quoted = '"' + $installer.Replace('"', '""') + '"'
        $args = "-NoProfile -ExecutionPolicy Bypass -File $quoted"
        Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -ArgumentList $args -WorkingDirectory $root | Out-Null
        Add-Log 'بدأ معالج تثبيت PostgreSQL و.NET بصلاحيات مسؤول Windows. تابع نافذة التثبيت.'
    } catch {
        Add-Log "تعذر بدء المثبت: $($_.Exception.Message)"
    }
})

$btnOpenDesktop.Add_Click({
    if (-not (Test-Path -LiteralPath $desktopApp -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show('لم يتم العثور على app\mobile.exe داخل الحزمة.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }
    Start-Process -FilePath $desktopApp -WorkingDirectory (Split-Path -Parent $desktopApp) | Out-Null
    Add-Log 'تم طلب تشغيل تطبيق METRA على الكمبيوتر.'
})

$btnDetect.Add_Click({
    try {
        $adb = Find-Adb
        if (-not $adb) { throw 'ADB غير موجود. ثبّت Android SDK Platform-Tools أو أضف مجلد platform-tools إلى PATH.' }
        $rows = @(& $adb devices -l 2>&1)
        if ($LASTEXITCODE -ne 0) { throw ($rows -join ' ') }
        $devices = @($rows | Where-Object { $_ -match '^\S+\s+(device|unauthorized|offline)(\s+.*)?$' -and $_ -notmatch '^(emulator-|localhost:)' })
        if ($devices.Count -eq 0) {
            Add-Log 'لم يتم العثور على هاتف. افحص كابل USB وفعّل تصحيح USB.'
        } else {
            foreach ($device in $devices) { Add-Log $device.ToString() }
            if ($devices -match '\s+unauthorized') {
                Add-Log 'افتح الهاتف ووافق على نافذة السماح بتصحيح USB (RSA).'
            }
        }
    } catch {
        Add-Log "فشل اكتشاف الهاتف: $($_.Exception.Message)"
    }
})

$btnDeploy.Add_Click({
    if (-not (Test-Path -LiteralPath $deployScript -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show('أداة تثبيت الهاتف غير موجودة داخل الحزمة.', 'METRA', 'OK', 'Error') | Out-Null
        return
    }
    if (-not (Test-Path -LiteralPath $apkBox.Text -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show('اختر ملف APK صالحاً أولاً.', 'METRA', 'OK', 'Warning') | Out-Null
        return
    }
    try {
        $quotedScript = '"' + $deployScript.Replace('"', '""') + '"'
        $quotedApk = '"' + $apkBox.Text.Replace('"', '""') + '"'
        $args = "-NoProfile -ExecutionPolicy Bypass -File $quotedScript -ApkPath $quotedApk"
        Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $args -WorkingDirectory $root -WindowStyle Normal | Out-Null
        Add-Log 'فُتحت نافذة تثبيت الهاتف. ستفحص خدمة الكمبيوتر، تنشئ ADB reverse، تثبت التطبيق ثم تشغّله.'
    } catch {
        Add-Log "تعذر بدء تثبيت الهاتف: $($_.Exception.Message)"
    }
})

$form.Add_Shown({
    & $btnCheck.PerformClick()
})

[void]$form.ShowDialog()
