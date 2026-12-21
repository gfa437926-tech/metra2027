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

# Open the unified deployment manager after the PC database/API installation.
# It exposes PC readiness, desktop launch, and the Android USB install path.
$deploymentManager = Join-Path $PSScriptRoot 'Start-METRA-Deployment-Manager.ps1'
if (Test-Path -LiteralPath $deploymentManager -PathType Leaf) {
    $quotedManager = '"' + $deploymentManager.Replace('"', '""') + '"'
    $managerArguments = "-NoProfile -STA -ExecutionPolicy Bypass -File $quotedManager"
    $manager = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $managerArguments -WorkingDirectory $PSScriptRoot -Wait -PassThru
    exit $manager.ExitCode
}

# Database-only source packages can omit the GUI manager and desktop application.
# Keep the legacy desktop launch as a fallback for previously assembled bundles.
$desktopApp = Join-Path $PSScriptRoot 'app\mobile.exe'
if (Test-Path -LiteralPath $desktopApp -PathType Leaf) {
    Start-Process -FilePath $desktopApp -WorkingDirectory (Split-Path -Parent $desktopApp)
}
exit 0
