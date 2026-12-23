[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$runner = Join-Path $repoRoot 'Run-METRA-InstallVisible.ps1'
if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw 'Visible installer runner is missing.' }
$powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('metra-visible-runner-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
function Invoke-RunnerCase {
    param([string]$Name,[string]$FakeInstallerContent,[string]$ExpectedStatus,[int]$ExpectedProcessExit)
    $caseRoot = Join-Path $tempRoot $Name
    New-Item -ItemType Directory -Path $caseRoot -Force | Out-Null
    $fakeInstaller = Join-Path $caseRoot 'fake installer.ps1'
    $statusPath = Join-Path $caseRoot 'status.json'
    $logPath = Join-Path $caseRoot 'runner.log'
    [IO.File]::WriteAllText($fakeInstaller,$FakeInstallerContent,[Text.UTF8Encoding]::new($false))
    $runnerCommand = "& '" + $runner.Replace("'", "''") + "' -InstallerPath '" +
        $fakeInstaller.Replace("'", "''") + "' -StatusPath '" +
        $statusPath.Replace("'", "''") + "' -LogPath '" +
        $logPath.Replace("'", "''") + "' -NonInteractive"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
    $child = Start-Process -FilePath $powershell -ArgumentList "-NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded" -WorkingDirectory $repoRoot -PassThru
    if (-not $child.WaitForExit(60000)) {
        try { $child.Kill() } catch {}
        throw "Visible installer runner test '$Name' exceeded 60 seconds."
    }
    $child.Refresh()
    if ($child.ExitCode -ne $ExpectedProcessExit) { throw "Case '$Name': expected process exit $ExpectedProcessExit, got $($child.ExitCode)." }
    if (-not (Test-Path -LiteralPath $statusPath -PathType Leaf)) { throw "Case '$Name': status JSON was not created." }
    $status = Get-Content -LiteralPath $statusPath -Raw | ConvertFrom-Json
    if ($status.status -ne $ExpectedStatus) { throw "Case '$Name': expected status '$ExpectedStatus', got '$($status.status)' ($($status.message))." }
    if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) { throw "Case '$Name': transcript log was not created." }
    if (-not (Test-Path -LiteralPath "$logPath.stdout.txt" -PathType Leaf)) { throw "Case '$Name': child stdout capture was not created." }
    if (-not (Test-Path -LiteralPath "$logPath.stderr.txt" -PathType Leaf)) { throw "Case '$Name': child stderr capture was not created." }
    if ($Name -eq 'success') {
        $stdout = Get-Content -LiteralPath "$logPath.stdout.txt" -Raw
        if ($stdout -notmatch 'METRA_FAKE_INSTALLER_STDOUT_OK') { throw 'Success case did not preserve installer stdout.' }
    } else {
        $combined = (Get-Content -LiteralPath "$logPath.stdout.txt" -Raw) + (Get-Content -LiteralPath "$logPath.stderr.txt" -Raw)
        if ($combined -notmatch 'METRA_FAKE_INSTALLER_FAILURE_MARKER') { throw 'Failure case did not preserve installer diagnostic output.' }
        if ($status.message -notmatch 'exit code 17') { throw "Failure case did not preserve child exit code: $($status.message)" }
    }
    Write-Output "METRA_VISIBLE_INSTALLER_RUNNER_CASE_OK=$Name"
}
try {
    Invoke-RunnerCase -Name 'success' -FakeInstallerContent "Write-Output 'METRA_FAKE_INSTALLER_STDOUT_OK'`nexit 0`n" -ExpectedStatus 'success' -ExpectedProcessExit 0
    Invoke-RunnerCase -Name 'failure' -FakeInstallerContent "Write-Output 'METRA_FAKE_INSTALLER_FAILURE_MARKER'`n[Console]::Error.WriteLine('METRA_FAKE_INSTALLER_FAILURE_MARKER')`nexit 17`n" -ExpectedStatus 'failed' -ExpectedProcessExit 1
    Write-Output 'METRA_VISIBLE_INSTALLER_RUNNER_TESTS_PASSED'
} finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
