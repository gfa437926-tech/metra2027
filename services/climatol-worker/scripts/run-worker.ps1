[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Manifest,
    [Parameter(Mandatory = $true)][string]$InputDirectory,
    [Parameter(Mandatory = $true)][string]$OutputDirectory,
    [ValidateRange(1, 1440)][int]$TimeoutMinutes = 60
)

$ErrorActionPreference = "Stop"
$rscript = Get-Command Rscript -ErrorAction Stop
$worker = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\run_climatol.R"))
$manifestPath = (Resolve-Path -LiteralPath $Manifest).Path
$inputPath = (Resolve-Path -LiteralPath $InputDirectory).Path
$outputPath = [System.IO.Path]::GetFullPath($OutputDirectory)

if (-not (Test-Path -LiteralPath $worker -PathType Leaf)) {
    throw "CLIMATOL worker script not found: $worker"
}
if (-not (Test-Path -LiteralPath $inputPath -PathType Container)) {
    throw "Input directory not found: $inputPath"
}
if ([string]::Equals($inputPath, $outputPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Input and output directories must be different."
}
if (-not (Test-Path -LiteralPath $outputPath)) {
    New-Item -ItemType Directory -Path $outputPath | Out-Null
}
if (@(Get-ChildItem -LiteralPath $outputPath -Force).Count -gt 0) {
    throw "Output directory must be empty: $outputPath"
}

$stdout = "$outputPath.stdout.log"
$stderr = "$outputPath.stderr.log"
$arguments = @("--vanilla", $worker, $manifestPath, $inputPath, $outputPath) |
    ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }
$startParameters = @{
    FilePath = $rscript.Source
    ArgumentList = ($arguments -join " ")
    NoNewWindow = $true
    PassThru = $true
    RedirectStandardOutput = $stdout
    RedirectStandardError = $stderr
}
$process = Start-Process @startParameters

$timeoutMilliseconds = $TimeoutMinutes * 60 * 1000
if (-not $process.WaitForExit($timeoutMilliseconds)) {
    & taskkill.exe /PID $process.Id /T /F | Out-Null
    throw "CLIMATOL worker exceeded the $TimeoutMinutes minute timeout and was terminated."
}
$process.Refresh()
if ($process.ExitCode -ne 0) {
    throw "CLIMATOL worker failed with exit code $($process.ExitCode). Review $stderr and $stdout."
}

$resultManifest = Join-Path $outputPath "metra-worker-result.json"
if (-not (Test-Path -LiteralPath $resultManifest -PathType Leaf)) {
    throw "Worker exited successfully but did not create its result manifest."
}
Write-Host "CLIMATOL worker finished. Review result manifest: $resultManifest"
