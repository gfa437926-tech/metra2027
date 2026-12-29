[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$root = $PSScriptRoot
$installer = Join-Path $root 'Launch-METRA-Installer.ps1'
$installRunner = Join-Path $root 'Run-METRA-InstallVisible.ps1'
$script:installProcess = $null
$script:installTimer = $null
$script:installStatusFile = $null
$script:installLogFile = $null
$script:lastInstallProgress = $null
$desktopApp = Join-Path $root 'app\mobile.exe'
$deployScript = Join-Path $root 'scripts\windows-trial\Deploy-MetraAndroidUsb.ps1'
$defaultApk = Join-Path $root 'scripts\windows-trial\payload\android\METRA-Android-5plus-USB-Debug.apk'

function Find-Adb {
    $command = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $metraAdb = Join-Path $env:LOCALAPPDATA 'METRA\Android\platform-tools-r37.0.3\platform-tools\adb.exe'
    if (Test-Path -LiteralPath $metraAdb -PathType Leaf) { return $metraAdb }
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
$form.Size = New-Object System.Drawing.Size(930, 700)
$form.MinimumSize = New-Object System.Drawing.Size(900, 670)
$form.RightToLeft = 'Yes'
$form.RightToLeftLayout = $true
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$form.BackColor = [System.Drawing.Color]::FromArgb(245, 248, 252)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'مدير تثبيت وربط METRA 2027'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 17, [System.Drawing.FontStyle]::Bold)
$title.Location = New-Object System.Drawing.Point(24, 18)
$title.Size = New-Object System.Drawing.Size(880, 42)
$form.Controls.Add($title)

$intro = New-Object System.Windows.Forms.Label
$intro.Text = 'معالج من ثلاث مراحل: تجهيز الكمبيوتر وقاعدة البيانات، التأكد من جاهزية الخادم، ثم ربط هاتف Android عبر USB. ستظهر نافذة التثبيت بوضوح مع سجل تفصيلي.'
$intro.Location = New-Object System.Drawing.Point(26, 60)
$intro.Size = New-Object System.Drawing.Size(880, 48)
$form.Controls.Add($intro)

$pcGroup = New-Object System.Windows.Forms.GroupBox
$pcGroup.Text = 'أولاً — الكمبيوتر وقاعدة البيانات'
$pcGroup.Location = New-Object System.Drawing.Point(24, 120)
$pcGroup.Size = New-Object System.Drawing.Size(880, 145)
$form.Controls.Add($pcGroup)

$btnInstall = New-Object System.Windows.Forms.Button
$btnInstall.Text = 'تثبيت PostgreSQL وخدمة .NET'
$btnInstall.Location = New-Object System.Drawing.Point(620, 34)
$btnInstall.Size = New-Object System.Drawing.Size(240, 42)
$pcGroup.Controls.Add($btnInstall)

$btnOpenDesktop = New-Object System.Windows.Forms.Button
$btnOpenDesktop.Text = 'فتح تطبيق الكمبيوتر'
$btnOpenDesktop.Location = New-Object System.Drawing.Point(365, 34)
$btnOpenDesktop.Size = New-Object System.Drawing.Size(235, 42)
$pcGroup.Controls.Add($btnOpenDesktop)

$btnCheck = New-Object System.Windows.Forms.Button
$btnCheck.Text = 'فحص خدمات الكمبيوتر'
$btnCheck.Location = New-Object System.Drawing.Point(20, 34)
$btnCheck.Size = New-Object System.Drawing.Size(325, 42)
$pcGroup.Controls.Add($btnCheck)

$pcStatus = New-Object System.Windows.Forms.Label
$pcStatus.Text = 'حالة PostgreSQL و.NET API: لم يتم الفحص بعد.'
$pcStatus.Location = New-Object System.Drawing.Point(22, 91)
$pcStatus.Size = New-Object System.Drawing.Size(830, 42)
$pcGroup.Controls.Add($pcStatus)

$phoneGroup = New-Object System.Windows.Forms.GroupBox
$phoneGroup.Text = 'ثانياً — الهاتف المتصل عبر USB'
$phoneGroup.Location = New-Object System.Drawing.Point(24, 278)
$phoneGroup.Size = New-Object System.Drawing.Size(880, 180)
$form.Controls.Add($phoneGroup)

$apkLabel = New-Object System.Windows.Forms.Label
$apkLabel.Text = 'ملف تثبيت Android (APK):'
$apkLabel.Location = New-Object System.Drawing.Point(22, 32)
$apkLabel.Size = New-Object System.Drawing.Size(700, 25)
$phoneGroup.Controls.Add($apkLabel)

$apkBox = New-Object System.Windows.Forms.TextBox
$apkBox.Location = New-Object System.Drawing.Point(22, 60)
$apkBox.Size = New-Object System.Drawing.Size(675, 30)
$apkBox.RightToLeft = 'No'
$apkBox.Text = $defaultApk
$phoneGroup.Controls.Add($apkBox)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = 'اختيار APK'
$btnBrowse.Location = New-Object System.Drawing.Point(705, 57)
$btnBrowse.Size = New-Object System.Drawing.Size(135, 34)
$phoneGroup.Controls.Add($btnBrowse)

$btnDetect = New-Object System.Windows.Forms.Button
$btnDetect.Text = 'اكتشاف الهاتف'
$btnDetect.Location = New-Object System.Drawing.Point(620, 108)
$btnDetect.Size = New-Object System.Drawing.Size(240, 42)
$phoneGroup.Controls.Add($btnDetect)

$btnDeploy = New-Object System.Windows.Forms.Button
$btnDeploy.Text = 'تثبيت التطبيق وربطه بالكمبيوتر'
$btnDeploy.Location = New-Object System.Drawing.Point(22, 108)
$btnDeploy.Size = New-Object System.Drawing.Size(575, 42)
$phoneGroup.Controls.Add($btnDeploy)

$logGroup = New-Object System.Windows.Forms.GroupBox
$logGroup.Text = 'الحالة والتعليمات'
$logGroup.Location = New-Object System.Drawing.Point(24, 470)
$logGroup.Size = New-Object System.Drawing.Size(880, 190)
$form.Controls.Add($logGroup)

$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.RightToLeft = 'Yes'
$log.Location = New-Object System.Drawing.Point(18, 25)
$log.Size = New-Object System.Drawing.Size(640, 144)
$log.Text = ('المرحلة 1 — تثبيت PostgreSQL و.NET API: اضغط زر التثبيت وانتظر ظهور نافذة PowerShell السوداء بعنوان METRA Installer، ثم وافق على رسالة Windows إن ظهرت.' + [Environment]::NewLine + 'المرحلة 2 — فحص الجاهزية: اضغط فحص خدمات الكمبيوتر. لا تنتقل للهاتف قبل ظهور PostgreSQL: Running و.NET API: Running وAPI: يعمل.' + [Environment]::NewLine + 'المرحلة 3 — الهاتف: فعّل تصحيح USB، وافق على بصمة RSA، ثم اكتشف الهاتف وثبّت التطبيق.' + [Environment]::NewLine + 'لن تُحذف قاعدة بيانات أو تثبيت سابق تلقائياً. سجل التثبيت محفوظ في ProgramData\METRA\Logs.')
$logGroup.Controls.Add($log)

$btnOpenLogs = New-Object System.Windows.Forms.Button
$btnOpenLogs.Text = 'فتح مجلد السجلات'
$btnOpenLogs.Location = New-Object System.Drawing.Point(680, 28)
$btnOpenLogs.Size = New-Object System.Drawing.Size(165, 40)
$logGroup.Controls.Add($btnOpenLogs)

function Add-Log {
    param([string]$Message)
    $log.AppendText([Environment]::NewLine + $Message)
}

$btnOpenLogs.Add_Click({
    $logDirectory = Join-Path $env:ProgramData 'METRA\Logs'
    if (-not (Test-Path -LiteralPath $logDirectory -PathType Container)) {
        [System.Windows.Forms.MessageBox]::Show('لا يوجد سجل تثبيت بعد. اضغط تثبيت الكمبيوتر أولاً.', 'METRA', 'OK', 'Information') | Out-Null
        return
    }
    Start-Process -FilePath explorer.exe -ArgumentList ('"' + $logDirectory + '"') | Out-Null
})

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
    if ($script:installProcess -and -not $script:installProcess.HasExited) {
        Add-Log 'عملية التثبيت تعمل بالفعل. لا حاجة إلى الضغط مرة أخرى.'
        return
    }
    if (-not (Test-Path -LiteralPath $installer -PathType Leaf) -or
        -not (Test-Path -LiteralPath $installRunner -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show('ملفات التثبيت غير مكتملة. أعد فك ضغط الحزمة كاملة دون نقل مجلد scripts.', 'METRA', 'OK', 'Error') | Out-Null
        return
    }
    $existingPostgres = Get-Service -Name 'METRA_PostgreSQL_Trial' -ErrorAction SilentlyContinue
    $existingApi = Get-Service -Name 'METRA_API_TRIAL' -ErrorAction SilentlyContinue
    if ($existingPostgres -or $existingApi) {
        [System.Windows.Forms.MessageBox]::Show('عُثر على تثبيت METRA سابق أو جزئي. أوقفنا التثبيت الآلي حمايةً للبيانات. استخدم فحص الخدمات وافتح سجل التشخيص قبل الإصلاح.', 'METRA — حماية قاعدة البيانات', 'OK', 'Warning') | Out-Null
        Add-Log 'تم منع إعادة التثبيت فوق خدمات سابقة. لم يتم حذف أو تعديل قاعدة البيانات.'
        return
    }
    try {
        $logDirectory = Join-Path $env:ProgramData 'METRA\Logs'
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $script:installStatusFile = Join-Path $logDirectory "install-$stamp-status.json"
        $script:installLogFile = Join-Path $logDirectory "install-$stamp.log"
        # Prepare diagnostics before loading the runner so a runner parse/load
        # error can never prevent the elevated process from creating its log folder.
        # All executable paths are single-quoted with embedded apostrophes doubled.
        $quotedLogDirectory = "'" + $logDirectory.Replace("'", "''") + "'"
        $quotedRunner = "'" + $installRunner.Replace("'", "''") + "'"
        $quotedInstaller = "'" + $installer.Replace("'", "''") + "'"
        $quotedStatus = "'" + $script:installStatusFile.Replace("'", "''") + "'"
        $quotedLog = "'" + $script:installLogFile.Replace("'", "''") + "'"
        $runnerCommand = @(
            '$ErrorActionPreference = ''Stop'''
            '$logDirectory = ' + $quotedLogDirectory
            'New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null'
            '$status = [ordered]@{ status=''starting''; startedAt=(Get-Date).ToString(''o''); finishedAt=$null; exitCode=$null; message=''Preparing diagnostic logging.'' }'
            '[IO.File]::WriteAllText(' + $quotedStatus + ', ($status | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))'
            'try {'
            '    & ' + $quotedRunner + ' -InstallerPath ' + $quotedInstaller + ' -StatusPath ' + $quotedStatus + ' -LogPath ' + $quotedLog
            '} catch {'
            '    $details = $_.Exception.ToString()'
            '    [IO.File]::AppendAllText(' + $quotedLog + ', $details + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))'
            '    $status.status = ''failed'''
            '    $status.finishedAt = (Get-Date).ToString(''o'')'
            '    $status.exitCode = 1'
            '    $status.message = $_.Exception.Message'
            '    [IO.File]::WriteAllText(' + $quotedStatus + ', ($status | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))'
            '    Write-Host $details -ForegroundColor Red'
            '    exit 1'
            '}'
        ) -join [Environment]::NewLine
        $encodedRunnerCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
        $args = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encodedRunnerCommand"
        $powershellPath = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        if (-not (Test-Path -LiteralPath $powershellPath -PathType Leaf)) { throw "Windows PowerShell executable not found: $powershellPath" }
        $script:installProcess = Start-Process -FilePath $powershellPath -Verb RunAs -ArgumentList $args -WorkingDirectory $root -WindowStyle Normal -PassThru
        $btnInstall.Enabled = $false
        $btnInstall.Text = 'التثبيت قيد التنفيذ...'
        Add-Log 'تم تشغيل نافذة التثبيت بصلاحيات المسؤول. ابحث عن نافذة PowerShell بعنوان METRA Installer ووافق على طلب Windows إن ظهر.'
        Add-Log "سجل التثبيت: $script:installLogFile"
        $script:installTimer = New-Object System.Windows.Forms.Timer
        $script:installTimer.Interval = 1500
        $script:installTimer.Add_Tick({
            if ($script:installStatusFile -and (Test-Path -LiteralPath $script:installStatusFile)) {
                try {
                    $progress = Get-Content -LiteralPath $script:installStatusFile -Raw | ConvertFrom-Json
                    if ($progress.message -and $progress.message -ne $script:lastInstallProgress) {
                        Add-Log ("حالة التثبيت: " + $progress.message)
                        $script:lastInstallProgress = $progress.message
                    }
                } catch {}
            }
            if ($script:installProcess -and $script:installProcess.HasExited) {
                $script:installTimer.Stop()
                $btnInstall.Enabled = $true
                $btnInstall.Text = 'إعادة محاولة التثبيت'
                if (Test-Path -LiteralPath $script:installStatusFile) {
                    try {
                        $result = Get-Content -LiteralPath $script:installStatusFile -Raw | ConvertFrom-Json
                        if ($result.status -eq 'success') {
                            Add-Log 'اكتمل معالج تثبيت PostgreSQL و.NET. اضغط «فحص خدمات الكمبيوتر» للتحقق من الخدمات والاتصال.'
                        } else {
                            Add-Log "فشل التثبيت: $($result.message)"
                            Add-Log "افتح سجل التشخيص: $script:installLogFile"
                        }
                    } catch { Add-Log "انتهت عملية التثبيت برمز $($script:installProcess.ExitCode). سجل التشخيص: $script:installLogFile" }
                } else {
                    Add-Log "انتهت عملية التثبيت برمز $($script:installProcess.ExitCode) قبل إنشاء ملف الحالة."
                    foreach ($diagnosticPath in @("$script:installLogFile.stdout.txt", "$script:installLogFile.stderr.txt", $script:installLogFile)) {
                        if (Test-Path -LiteralPath $diagnosticPath -PathType Leaf) {
                            Add-Log ("ملف تشخيص متاح: " + $diagnosticPath)
                            try {
                                $diagnosticText = Get-Content -LiteralPath $diagnosticPath -Tail 30 -ErrorAction Stop
                                foreach ($line in $diagnosticText) { Add-Log ([string]$line) }
                            } catch { Add-Log ("تعذر قراءة التشخيص: " + $_.Exception.Message) }
                        } else {
                            Add-Log ("لم يُنشأ الملف: " + $diagnosticPath)
                        }
                    }
                    Add-Log "افتح مجلد السجلات لمعرفة أول خطأ قبل إعادة المحاولة."
                }
                $script:installProcess.Dispose()
                $script:installProcess = $null
            }
        })
        $script:installTimer.Start()
    } catch {
        $btnInstall.Enabled = $true
        $btnInstall.Text = 'تثبيت PostgreSQL و.NET API'
        Add-Log "تعذر تشغيل نافذة التثبيت: $($_.Exception.Message)"
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'METRA — تعذر بدء التثبيت', 'OK', 'Error') | Out-Null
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
    Add-Log 'المدير جاهز. ابدأ بالمرحلة الأولى: تثبيت PostgreSQL و.NET API.'
    $btnCheck.PerformClick()
})
$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($script:installProcess -and -not $script:installProcess.HasExited) {
        $choice = [System.Windows.Forms.MessageBox]::Show('عملية تثبيت METRA ما زالت تعمل. هل تريد إغلاق المدير فقط وترك التثبيت مستمراً؟', 'METRA', 'YesNo', 'Warning')
        if ($choice -ne [System.Windows.Forms.DialogResult]::Yes) { $eventArgs.Cancel = $true }
    }
})

[void]$form.ShowDialog()
