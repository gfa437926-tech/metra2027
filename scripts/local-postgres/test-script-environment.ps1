[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot
$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('metra-psql-test-' + [guid]::NewGuid().ToString('N'))
$fakePsql = Join-Path $tempRoot 'psql.cmd'
$originalPath = $env:PATH
$names = @('PGHOST', 'PGPORT', 'PGUSER', 'PGDATABASE', 'PGCONNECT_TIMEOUT', 'PGSSLMODE')
$original = @{}
foreach ($name in $names) {
    $original[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
try {
    New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
    $fakePsqlLines = @('@echo off', 'echo t', 'exit /b 0')
    Set-Content -LiteralPath $fakePsql -Encoding ASCII -Value ($fakePsqlLines -join "`r`n")
    $env:PATH = $tempRoot + [System.IO.Path]::PathSeparator + $originalPath
    foreach ($name in $names) {
        [Environment]::SetEnvironmentVariable($name, "METRA_TEST_$name", 'Process')
    }

    $checks = @(
        @{ Name = 'create-database'; Path = (Join-Path $scriptRoot 'create-database.ps1'); Args = @{ HostName = '127.0.0.1'; WhatIf = $true } },
        @{ Name = 'setup-runtime-role'; Path = (Join-Path $scriptRoot 'setup-runtime-role.ps1'); Args = @{ HostName = '127.0.0.1'; WhatIf = $true } },
        @{ Name = 'verify-database'; Path = (Join-Path $scriptRoot 'verify-database.ps1'); Args = @{ HostName = '127.0.0.1' } },
        @{ Name = 'verify-local-trial'; Path = (Join-Path $scriptRoot 'verify-local-trial.ps1'); Args = @{ HostName = '127.0.0.1'; BootstrapUserId = '11111111-1111-4111-8111-111111111111'; StationId = '22222222-2222-4222-8222-222222222222' } }
    )

    foreach ($check in $checks) {
        $argumentMap = $check.Args
        & $check.Path @argumentMap
        if ($LASTEXITCODE -ne 0) {
            throw "$($check.Name) returned a non-zero native exit code."
        }
        foreach ($name in $names) {
            $actual = [Environment]::GetEnvironmentVariable($name, 'Process')
            $expected = "METRA_TEST_$name"
            if ($actual -cne $expected) {
                throw "$($check.Name) did not restore caller environment variable $name."
            }
        }
    }

    Write-Host 'All local PostgreSQL scripts preserve caller PostgreSQL environment variables.' -ForegroundColor Green
}
finally {
    $env:PATH = $originalPath
    foreach ($name in $names) {
        [Environment]::SetEnvironmentVariable($name, $original[$name], 'Process')
    }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
