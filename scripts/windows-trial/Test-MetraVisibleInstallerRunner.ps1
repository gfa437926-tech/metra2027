[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$launcher = Join-Path $repoRoot 'Launch-METRA-Installer.ps1'
$launcherSource = Get-Content -LiteralPath $launcher -Raw
$runner = Join-Path $repoRoot 'Run-METRA-InstallVisible.ps1'
if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw 'Visible installer runner is missing.' }
$runnerBytes = [IO.File]::ReadAllBytes($runner)
if ($runnerBytes.Length -lt 3 -or $runnerBytes[0] -ne 0xEF -or $runnerBytes[1] -ne 0xBB -or $runnerBytes[2] -ne 0xBF) {
    throw 'Visible installer runner must use UTF-8 with BOM for Windows PowerShell 5.1.'
}
$postgresInstaller = Join-Path $repoRoot 'scripts\windows-trial\Install-MetraPostgresTrial.ps1'
$installerBytes = [IO.File]::ReadAllBytes($postgresInstaller)
if ($installerBytes.Length -lt 3 -or $installerBytes[0] -ne 0xEF -or $installerBytes[1] -ne 0xBB -or $installerBytes[2] -ne 0xBF) {
    throw 'PostgreSQL installer must use UTF-8 with BOM for Windows PowerShell 5.1.'
}
$installerSource = [Text.Encoding]::UTF8.GetString($installerBytes,3,$installerBytes.Length - 3)
$runnerSource = Get-Content -LiteralPath $runner -Raw
if (-not $runnerSource.Contains(" -NonInteractive")) {
    throw 'The visible installer runner must pass NonInteractive to the PostgreSQL installer for one-click setup.'
}
if (-not $installerSource.Contains('Add-Type -AssemblyName System.Net.Http -ErrorAction Stop') -or
    -not $installerSource.Contains('[System.Net.Http.HttpClientHandler]::new()') -or
    -not $installerSource.Contains('[System.Net.Http.HttpClient]::new($handler)') -or
    $installerSource.Contains('[Net.Http.HttpClient')) {
    throw 'PostgreSQL installer must explicitly load System.Net.Http and use fully qualified HttpClient types.'
}
$powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$databaseInitializer = Join-Path $repoRoot 'scripts\windows-trial\Initialize-MetraTrialDatabase.ps1'
$apiServiceInstaller = Join-Path $repoRoot 'scripts\windows-trial\Register-MetraApiTrialService.ps1'
$parseFiles = @($launcher,$postgresInstaller,$databaseInitializer,$apiServiceInstaller)
$parseFileLiterals = @($parseFiles | ForEach-Object { "'" + $_.Replace("'","''") + "'" }) -join ','
$parseCommand = '$files = @(' + $parseFileLiterals + '); foreach ($file in $files) { $tokens = $null; $errors = $null; [System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors) | Out-Null; if ($errors.Count -gt 0) { throw ("Windows PowerShell 5.1 parse failed for " + $file + ": " + ($errors -join "; ")) } }; Write-Output "METRA_PS51_SCRIPT_PARSE_OK"'
$parseEncoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($parseCommand))
$parseOutput = @(& $powershell -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $parseEncoded 2>&1)
$parseExitCode = $LASTEXITCODE
if ($parseExitCode -ne 0 -or ($parseOutput -join [Environment]::NewLine) -notmatch 'METRA_PS51_SCRIPT_PARSE_OK') {
    throw ("Windows PowerShell 5.1 parser validation failed: " + ($parseOutput -join [Environment]::NewLine))
}
if (-not $launcherSource.Contains('Run-METRA-InstallVisible.ps1') -or
    -not $launcherSource.Contains('EncodedCommand') -or
    -not $launcherSource.Contains('Verb RunAs') -or
    -not $launcherSource.Contains("status=''starting''") -or
    -not $launcherSource.Contains('New-Item -ItemType Directory -Path $logDirectory -Force')) {
    throw 'The double-click launcher must elevate the visible runner and create diagnostics before loading it.'
}
$initialStatusWrite = $launcherSource.IndexOf('[IO.File]::WriteAllText(')
$runnerCall = $launcherSource.IndexOf("'    & ' + `$quotedRunner")
if ($initialStatusWrite -lt 0 -or $runnerCall -lt 0 -or $initialStatusWrite -gt $runnerCall) {
    throw 'The launcher must persist its initial status before invoking the visible installer runner.'
}
$httpTypeCheck = 'Add-Type -AssemblyName System.Net.Http -ErrorAction Stop; $handlerType = [System.Net.Http.HttpClientHandler]; $clientType = [System.Net.Http.HttpClient]'
$httpTypeCheckEncoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($httpTypeCheck))
$httpTypeCheckStart = [Diagnostics.ProcessStartInfo]::new()
$httpTypeCheckStart.FileName = $powershell
$httpTypeCheckStart.Arguments = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand ' + $httpTypeCheckEncoded
$httpTypeCheckStart.UseShellExecute = $false
$httpTypeCheckProcess = [Diagnostics.Process]::Start($httpTypeCheckStart)
if ($null -eq $httpTypeCheckProcess) { throw 'Could not start Windows PowerShell 5.1 HttpClient type smoke test.' }
try {
    if (-not $httpTypeCheckProcess.WaitForExit(30000)) {
        try { $httpTypeCheckProcess.Kill() } catch {}
        throw 'Windows PowerShell 5.1 HttpClient type smoke test timed out.'
    }
    if ($httpTypeCheckProcess.ExitCode -ne 0) { throw 'Windows PowerShell 5.1 could not load System.Net.Http.HttpClient types.' }
} finally { $httpTypeCheckProcess.Dispose() }

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('metra-visible-runner-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$testSucceeded = $false

function Get-DiagnosticText {
    param([string[]]$Paths)
    $parts = @()
    foreach ($path in $Paths) {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            try {
                $value = Get-Content -LiteralPath $path -Raw -ErrorAction Stop
                if (-not [string]::IsNullOrWhiteSpace($value)) {
                    $parts += ([Environment]::NewLine + "--- $path ---" + [Environment]::NewLine + $value)
                } else {
                    $parts += ([Environment]::NewLine + "--- $path ---" + [Environment]::NewLine + '<empty>')
                }
            } catch {
                $parts += ([Environment]::NewLine + "--- $path ---" + [Environment]::NewLine + "<read failed: $($_.Exception.Message)>")
            }
        } else {
            $parts += ([Environment]::NewLine + "--- $path ---" + [Environment]::NewLine + '<not created>')
        }
    }
    return ($parts -join [Environment]::NewLine)
}

function Invoke-RunnerCase {
    param([string]$Name,[string]$FakeInstallerContent,[string]$ExpectedStatus,[int]$ExpectedProcessExit)
    $caseRoot = Join-Path $tempRoot $Name
    New-Item -ItemType Directory -Path $caseRoot -Force | Out-Null
    $fakeInstaller = Join-Path $caseRoot 'fake installer.ps1'
    $statusPath = Join-Path $caseRoot 'status.json'
    $logPath = Join-Path $caseRoot 'runner.log'
    $runnerStdoutPath = Join-Path $caseRoot 'runner.stdout.txt'
    $runnerStderrPath = Join-Path $caseRoot 'runner.stderr.txt'
    [IO.File]::WriteAllText($fakeInstaller,$FakeInstallerContent,[Text.UTF8Encoding]::new($false))
    $runnerCommand = "& '" + $runner.Replace("'", "''") + "' -InstallerPath '" +
        $fakeInstaller.Replace("'", "''") + "' -StatusPath '" +
        $statusPath.Replace("'", "''") + "' -LogPath '" +
        $logPath.Replace("'", "''") + "' -NonInteractive"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
    $child = Start-Process -FilePath $powershell -ArgumentList "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded" -WorkingDirectory $repoRoot -PassThru -RedirectStandardOutput $runnerStdoutPath -RedirectStandardError $runnerStderrPath
    if (-not $child.WaitForExit(60000)) {
        try { $child.Kill() } catch {}
        throw ("Visible installer runner test '$Name' exceeded 60 seconds." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath,"$logPath.stdout.txt","$logPath.stderr.txt")))
    }
    $child.Refresh()
    if ($child.ExitCode -ne $ExpectedProcessExit) {
        $details = Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath,"$logPath.stdout.txt","$logPath.stderr.txt")
        throw "Case '$Name': expected process exit $ExpectedProcessExit, got $($child.ExitCode). Runner diagnostics follow.$details"
    }
    if (-not (Test-Path -LiteralPath $statusPath -PathType Leaf)) { throw ("Case '$Name': status JSON was not created." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$logPath))) }
    $status = Get-Content -LiteralPath $statusPath -Raw | ConvertFrom-Json
    if ($status.status -ne $ExpectedStatus) { throw ("Case '$Name': expected status '$ExpectedStatus', got '$($status.status)' ($($status.message))." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$logPath))) }
    if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) { throw ("Case '$Name': transcript log was not created." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath))) }
    if (-not (Test-Path -LiteralPath "$logPath.stdout.txt" -PathType Leaf)) { throw ("Case '$Name': child stdout capture was not created." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath))) }
    if (-not (Test-Path -LiteralPath "$logPath.stderr.txt" -PathType Leaf)) { throw ("Case '$Name': child stderr capture was not created." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath))) }
    if ($Name -eq 'success') {
        $stdout = Get-Content -LiteralPath "$logPath.stdout.txt" -Raw
        if ($stdout -notmatch 'METRA_FAKE_INSTALLER_STDOUT_OK') { throw ("Success case did not preserve installer stdout." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath,"$logPath.stdout.txt","$logPath.stderr.txt"))) }
    } else {
        $combined = (Get-Content -LiteralPath "$logPath.stdout.txt" -Raw) + (Get-Content -LiteralPath "$logPath.stderr.txt" -Raw)
        if ($combined -notmatch 'METRA_FAKE_INSTALLER_FAILURE_MARKER') { throw ("Failure case did not preserve installer diagnostic output." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath,"$logPath.stdout.txt","$logPath.stderr.txt"))) }
        if ($status.message -notmatch 'برمز خروج 17') { throw ("Failure case did not preserve child exit code: $($status.message)." + (Get-DiagnosticText @($runnerStdoutPath,$runnerStderrPath,$statusPath,$logPath,"$logPath.stdout.txt","$logPath.stderr.txt"))) }
    }
    Write-Output "METRA_VISIBLE_INSTALLER_RUNNER_CASE_OK=$Name"
}

try {
    $successContent = [string]::Join([Environment]::NewLine,@('[CmdletBinding()]','param([switch]$NonInteractive)','if (-not $NonInteractive) { throw ''NonInteractive was not forwarded.'' }',"Write-Output 'METRA_FAKE_INSTALLER_STDOUT_OK'","exit 0",""))
    $failureContent = [string]::Join([Environment]::NewLine,@('[CmdletBinding()]','param([switch]$NonInteractive)','if (-not $NonInteractive) { throw ''NonInteractive was not forwarded.'' }',"Write-Output 'METRA_FAKE_INSTALLER_FAILURE_MARKER'","[Console]::Error.WriteLine('METRA_FAKE_INSTALLER_FAILURE_MARKER')","[Environment]::Exit(17)",""))
    Invoke-RunnerCase -Name 'success' -FakeInstallerContent $successContent -ExpectedStatus 'success' -ExpectedProcessExit 0
    Invoke-RunnerCase -Name 'failure' -FakeInstallerContent $failureContent -ExpectedStatus 'failed' -ExpectedProcessExit 1
    Write-Output 'METRA_VISIBLE_INSTALLER_RUNNER_TESTS_PASSED'
    $testSucceeded = $true
} finally {
    if ($testSucceeded) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Write-Output "METRA_VISIBLE_INSTALLER_RUNNER_DIAGNOSTICS_RETAINED=$tempRoot"
    }
}
