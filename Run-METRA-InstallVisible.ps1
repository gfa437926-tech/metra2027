[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$InstallerPath,
    [Parameter(Mandatory=$true)][string]$StatusPath,
    [Parameter(Mandatory=$true)][string]$LogPath,
    [switch]$NonInteractive
)
$ErrorActionPreference = 'Stop'
$exitCode = 1
$process = $null
$childOutputPath = "$LogPath.stdout.txt"
$childErrorPath = "$LogPath.stderr.txt"
$status = [ordered]@{ status='running'; startedAt=(Get-Date).ToString('o'); finishedAt=$null; exitCode=$null; message='بدأ تثبيت مكونات METRA.' }
try {
    Write-Host 'بدء معالج METRA المرتفع؛ تجهيز مجلد التشخيص...' -ForegroundColor Cyan
    $logDirectory = Split-Path -Parent $LogPath
    New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
    [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
    $Host.UI.RawUI.WindowTitle = 'METRA Installer — PostgreSQL + .NET API'
    Start-Transcript -LiteralPath $LogPath -Force | Out-Null
    Write-Host 'METRA 2027 — معالج تثبيت الكمبيوتر' -ForegroundColor Cyan
    Write-Host 'تعمل الآن عملية التثبيت بصلاحيات المسؤول. لا تغلق هذه النافذة.' -ForegroundColor Yellow
    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) { throw "ملف التثبيت غير موجود: $InstallerPath" }

    # Use an encoded invocation instead of putting a quoted path after -File.
    # This avoids Start-Process/Windows argument re-parsing for paths with spaces or apostrophes.
    $invokeOperator = [string][char]38
    $installerCommand = $invokeOperator + " '" + $InstallerPath.Replace("'", "''") + "' -NonInteractive"
    $encodedInstallerCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($installerCommand))
    $childArguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encodedInstallerCommand"
    $powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $powershell -PathType Leaf)) { throw "Windows PowerShell executable not found: $powershell" }
    # Use System.Diagnostics.Process directly. The Windows PowerShell 5.1
    # Start-Process wrapper did not reliably expose ExitCode for fast children.
    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $powershell
    $startInfo.Arguments = $childArguments
    $startInfo.WorkingDirectory = Split-Path -Parent $InstallerPath
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    if (-not $process.Start()) { throw 'تعذر تشغيل عملية تثبيت METRA الفرعية.' }
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()

    while (-not $process.HasExited) {
        $status.message = 'التثبيت جارٍ. نراقب إعداد PostgreSQL وخدمة METRA دون إغلاق النافذة.'
        $status.lastHeartbeat = (Get-Date).ToString('o')
        [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
        Write-Host ('ما زال التثبيت جارياً — ' + (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Yellow
        Start-Sleep -Seconds 10
        $process.Refresh()
    }
    $process.WaitForExit()
    $process.Refresh()
    $childExitCode = [int]$process.ExitCode
    $childStdout = $stdoutTask.GetAwaiter().GetResult()
    $childStderr = $stderrTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText($childOutputPath,[string]$childStdout,[Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText($childErrorPath,[string]$childStderr,[Text.UTF8Encoding]::new($false))

    foreach ($diagnosticPath in @($childOutputPath,$childErrorPath)) {
        if (Test-Path -LiteralPath $diagnosticPath -PathType Leaf) {
            $diagnostic = Get-Content -LiteralPath $diagnosticPath -Raw -ErrorAction SilentlyContinue
            if (-not [string]::IsNullOrWhiteSpace($diagnostic)) { Write-Host $diagnostic }
        }
    }
    if ([int]$childExitCode -ne 0) {
        throw "انتهت عملية إعداد PostgreSQL و.NET برمز خروج $childExitCode. راجع تفاصيل stdout وstderr في مجلد السجلات."
    }
    $exitCode = 0
    $status.status = 'success'
    $status.message = 'اكتمل معالج التثبيت. يجب الآن فحص الخدمات والاتصال.'
} catch {
    $status.status = 'failed'
    $status.message = $_.Exception.Message
    Write-Host ('فشل التثبيت: ' + $_.Exception.Message) -ForegroundColor Red
    if ($_.InvocationInfo -and $_.InvocationInfo.PositionMessage) { Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkYellow }
    $exitCode = 1
} finally {
    if ($process) { try { $process.Dispose() } catch {} }
    $status.finishedAt = (Get-Date).ToString('o')
    $status.exitCode = $exitCode
    try { Stop-Transcript | Out-Null } catch {}
    try { [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false)) } catch {}
    if ($exitCode -ne 0) {
        Write-Host 'لم يتم حذف قاعدة بيانات أو مجلد بيانات تلقائياً. راجع سجل التشخيص قبل أي إعادة محاولة.' -ForegroundColor Yellow
        Write-Host "السجل: $LogPath"
        if (-not $NonInteractive) { Read-Host 'اضغط Enter لإغلاق نافذة التشخيص' }
    } elseif (-not $NonInteractive) {
        Write-Host 'انتهى معالج التثبيت. يمكنك إغلاق هذه النافذة والعودة إلى مدير METRA.'
        Start-Sleep -Seconds 3
    }
}
exit $exitCode
