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

# This script performs only the elevated PostgreSQL/API bootstrap.
# A separate higher-level desktop/mobile package may launch its own UI after
# this process returns; this stage-1 database/API package does not include it.
exit 0
