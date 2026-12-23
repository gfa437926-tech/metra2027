[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$InstallerPath,
    [Parameter(Mandatory=$true)][string]$StatusPath,
    [Parameter(Mandatory=$true)][string]$LogPath
)
$ErrorActionPreference = 'Stop'
$exitCode = 1
$process = $null
$childOutputPath = "$LogPath.stdout.txt"
$childErrorPath = "$LogPath.stderr.txt"
$status = [ordered]@{ status='running'; startedAt=(Get-Date).ToString('o'); finishedAt=$null; exitCode=$null; message='بدأ تثبيت مكونات METRA.' }
try {
    $logDirectory = Split-Path -Parent $LogPath
    New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
    [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
    $Host.UI.RawUI.WindowTitle = 'METRA Installer — PostgreSQL + .NET API'
    Start-Transcript -LiteralPath $LogPath -Force | Out-Null
    Write-Host 'METRA 2027 — معالج تثبيت الكمبيوتر' -ForegroundColor Cyan
    Write-Host 'تعمل الآن عملية التثبيت بصلاحيات المسؤول. لا تغلق هذه النافذة.' -ForegroundColor Yellow
    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) { throw "ملف التثبيت غير موجود: $InstallerPath" }

    # Run the legacy launcher in a child PowerShell process. The bootstrap script
    # may call exit on failure; the child process keeps this monitor alive so it
    # can save the final status and diagnostics for the deployment manager.
    $powershell = Join-Path $PSHOME 'powershell.exe'
    $quotedInstaller = '"' + $InstallerPath.Replace('"','""') + '"'
    $childArguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -File $quotedInstaller"
    $process = Start-Process -FilePath $powershell -ArgumentList $childArguments `
        -WorkingDirectory (Split-Path -Parent $InstallerPath) `
        -PassThru -NoNewWindow `
        -RedirectStandardOutput $childOutputPath `
        -RedirectStandardError $childErrorPath
    while (-not $process.HasExited) {
        $status.message = 'التثبيت جارٍ. نراقب إعداد PostgreSQL وخدمة METRA دون إغلاق النافذة.'
        $status.lastHeartbeat = (Get-Date).ToString('o')
        [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
        Write-Host ('ما زال التثبيت جارياً — ' + (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Yellow
        Start-Sleep -Seconds 10
        $process.Refresh()
    }
    $process.WaitForExit()

    foreach ($diagnosticPath in @($childOutputPath,$childErrorPath)) {
        if (Test-Path -LiteralPath $diagnosticPath -PathType Leaf) {
            $diagnostic = Get-Content -LiteralPath $diagnosticPath -Raw -ErrorAction SilentlyContinue
            if (-not [string]::IsNullOrWhiteSpace($diagnostic)) { Write-Host $diagnostic }
        }
    }
    if ($process.ExitCode -ne 0) {
        throw "انتهت عملية إعداد PostgreSQL و.NET برمز خروج $($process.ExitCode). راجع تفاصيل stdout وstderr في مجلد السجلات."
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
        Read-Host 'اضغط Enter لإغلاق نافذة التشخيص'
    } else {
        Write-Host 'انتهى معالج التثبيت. يمكنك إغلاق هذه النافذة والعودة إلى مدير METRA.'
        Start-Sleep -Seconds 3
    }
}
exit $exitCode