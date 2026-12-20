[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$installer = Join-Path $PSScriptRoot 'scripts\windows-trial\Install-MetraPostgresTrial.ps1'
if (-not (Test-Path -LiteralPath $installer -PathType Leaf)) {
    throw "METRA installer files are incomplete. Expected: $installer"
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
$isAdministrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdministrator) {
    $quotedInstaller = '"' + $installer.Replace('"', '""') + '"'
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File $quotedInstaller"
    $powershell = Join-Path $PSHOME 'powershell.exe'
    $child = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList $arguments -Wait -PassThru
    exit $child.ExitCode
}

& $installer
if ($LASTEXITCODE -is [int] -and $LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

# The same launcher also serves the unified Flutter + PostgreSQL trial bundle.
# Database-only source artifacts simply omit app/mobile.exe and remain valid.
$desktopApp = Join-Path $PSScriptRoot 'app\mobile.exe'
if (Test-Path -LiteralPath $desktopApp -PathType Leaf) {
    Start-Process -FilePath $desktopApp -WorkingDirectory (Split-Path -Parent $desktopApp)
}
exit 0
