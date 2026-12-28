[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$installer = Join-Path $root 'scripts\windows-trial\Install-MetraPostgresTrial.ps1'
$runner = Join-Path $root 'Run-METRA-InstallVisible.ps1'

foreach ($requiredFile in @($installer,$runner)) {
    if (-not (Test-Path -LiteralPath $requiredFile -PathType Leaf)) {
        throw "METRA installer files are incomplete. Expected: $requiredFile"
    }
}

$logDirectory = Join-Path $env:ProgramData 'METRA\Logs'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$statusPath = Join-Path $logDirectory "install-$stamp-status.json"
$logPath = Join-Path $logDirectory "install-$stamp.log"

$quoteLiteral = {
    param([string]$Value)
    "'" + $Value.Replace("'","''") + "'"
}
$quotedLogDirectory = & $quoteLiteral $logDirectory
$quotedStatus = & $quoteLiteral $statusPath
$quotedLog = & $quoteLiteral $logPath
$quotedRunner = & $quoteLiteral $runner
$quotedInstaller = & $quoteLiteral $installer

# The elevated wrapper creates its diagnostic directory and initial status
# before it attempts to load the visible runner or the installer script.
$runnerCommandLines = @(
    '$ErrorActionPreference = ''Stop'''
    '$logDirectory = ' + $quotedLogDirectory
    'New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null'
    '$status = [ordered]@{ status=''starting''; startedAt=(Get-Date).ToString(''o''); finishedAt=$null; exitCode=$null; message=''Preparing elevated METRA installer diagnostics.'' }'
    '[IO.File]::WriteAllText(' + $quotedStatus + ', ($status | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))'
    'try {'
    '    & ' + $quotedRunner + ' -InstallerPath ' + $quotedInstaller + ' -StatusPath ' + $quotedStatus + ' -LogPath ' + $quotedLog
    '} catch {'
    '    $details = $_.Exception.ToString()'
    '    try { [IO.File]::AppendAllText(' + $quotedLog + ', $details + [Environment]::NewLine, [Text.UTF8Encoding]::new($false)) } catch {}'
    '    $status.status = ''failed'''
    '    $status.finishedAt = (Get-Date).ToString(''o'')'
    '    $status.exitCode = 1'
    '    $status.message = $_.Exception.Message'
    '    try { [IO.File]::WriteAllText(' + $quotedStatus + ', ($status | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false)) } catch {}'
    '    Write-Host $details -ForegroundColor Red'
    '    exit 1'
    '}'
)
$runnerCommand = [string]::Join([Environment]::NewLine,$runnerCommandLines)
$encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
$arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encodedCommand"
$powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
if (-not (Test-Path -LiteralPath $powershell -PathType Leaf)) {
    throw "Windows PowerShell executable not found: $powershell"
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
$isAdministrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

try {
    if ($isAdministrator) {
        $child = Start-Process -FilePath $powershell -ArgumentList $arguments -WorkingDirectory $root -WindowStyle Normal -Wait -PassThru
    } else {
        $child = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList $arguments -WorkingDirectory $root -WindowStyle Normal -Wait -PassThru
    }
} catch {
    Write-Error ("Could not start the elevated METRA installer: " + $_.Exception.Message)
    exit 1
}

if ($null -eq $child) {
    Write-Error 'The METRA installer process did not start.'
    exit 1
}
$child.Refresh()
exit ([int]$child.ExitCode)
