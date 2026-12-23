[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$InstallerPath,
    [Parameter(Mandatory=$true)][string]$StatusPath,
    [Parameter(Mandatory=$true)][string]$LogPath
)
$ErrorActionPreference = 'Stop'
$exitCode = 1
$status = [ordered]@{ status='running'; startedAt=(Get-Date).ToString('o'); finishedAt=$null; exitCode=$null; message='بدأ تثبيت مكونات METRA.' }
try {
    $logDirectory = Split-Path -Parent $LogPath
    New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
    [IO.File]::WriteAllText($StatusPath,($status | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
    $Host.UI.RawUI.WindowTitle = 'METRA Installer — PostgreSQL + .NET API'
    Start-Transcript -LiteralPath $LogPath -Force | Out-Null
    Write-Host 'METRA 2027 — معالج تثبيت الكمبيوتر' -ForegroundColor Cyan
    Write-Host 'اترك هذه النافذة مفتوحة حتى تظهر رسالة اكتمال التثبيت أو الخطأ.' -ForegroundColor Yellow
    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) { throw "ملف التثبيت غير موجود: $InstallerPath" }
    & $InstallerPath
    if ($LASTEXITCODE -is [int] -and $LASTEXITCODE -ne 0) { throw "انتهى المثبت برمز خروج $LASTEXITCODE." }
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
