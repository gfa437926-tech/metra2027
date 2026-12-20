[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security

$Port = 55432
$Database = 'metra_local'
$Superuser = 'postgres'
$RuntimeRole = 'metra_local_api'
$StateDirectory = Join-Path $env:ProgramData 'METRA\Trial'
$AdminSecretPath = Join-Path $StateDirectory 'postgres-admin-secrets.dpapi'
$ApiSecretPath = Join-Path $StateDirectory 'metra-api-secrets.dpapi'
$InstallDirectory = Join-Path $env:ProgramFiles 'METRA\PostgreSQL\17.12'
$Psql = Join-Path $InstallDirectory 'bin\psql.exe'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Set-PrivateFileAcl([string]$Path) {
    $acl = New-Object System.Security.AccessControl.FileSecurity
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544',[Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
        $identity = [System.Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $identity,[System.Security.AccessControl.FileSystemRights]::FullControl,
            [System.Security.AccessControl.AccessControlType]::Allow
        )
        [void]$acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Invoke-PsqlFile([string]$Path,[string]$DatabaseName) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Required SQL file is missing: $Path" }
    & $Psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p $Port -U $Superuser -d $DatabaseName -f $Path
    if ($LASTEXITCODE -ne 0) { throw "PostgreSQL initialization failed while applying $([IO.Path]::GetFileName($Path))." }
}

if (-not (Test-Path -LiteralPath $Psql -PathType Leaf)) { throw 'The isolated PostgreSQL psql client is missing.' }
if (-not (Test-Path -LiteralPath $AdminSecretPath -PathType Leaf)) { throw 'The protected PostgreSQL administrator vault is missing.' }
if (-not (Test-Path -LiteralPath $ApiSecretPath -PathType Leaf)) { throw 'The restricted METRA API vault is missing.' }
if ((Get-Service -Name 'METRA_PostgreSQL_Trial' -ErrorAction Stop).Status -ne 'Running') { throw 'The isolated METRA PostgreSQL service is not running.' }

$encryptedAdmin = [IO.File]::ReadAllBytes($AdminSecretPath)
$encryptedApi = [IO.File]::ReadAllBytes($ApiSecretPath)
$adminPlain = $null
$apiPlain = $null
$process = $null
try {
    $adminPlain = [Security.Cryptography.ProtectedData]::Unprotect($encryptedAdmin,$null,[Security.Cryptography.DataProtectionScope]::LocalMachine)
    $apiPlain = [Security.Cryptography.ProtectedData]::Unprotect($encryptedApi,$null,[Security.Cryptography.DataProtectionScope]::LocalMachine)
    $adminSecret = [Text.Encoding]::UTF8.GetString($adminPlain) | ConvertFrom-Json
    $apiSecret = [Text.Encoding]::UTF8.GetString($apiPlain) | ConvertFrom-Json
    if ($adminSecret.version -ne 1 -or $adminSecret.databaseName -ne $Database -or
        $adminSecret.port -ne $Port -or $adminSecret.databaseSuperuser -ne $Superuser -or
        [string]::IsNullOrWhiteSpace([string]$adminSecret.databaseSuperuserPassword) -or
        [string]::IsNullOrWhiteSpace([string]$adminSecret.serviceAccountPassword)) {
        throw 'Protected PostgreSQL administrator metadata is incomplete or does not match the isolated trial target.'
    }
    if ($apiSecret.version -ne 2 -or $apiSecret.databaseName -ne $Database -or
        $apiSecret.port -ne $Port -or $apiSecret.databaseSuperuser -ne $Superuser -or
        [string]::IsNullOrWhiteSpace([string]$apiSecret.runtimeRolePassword)) {
        throw 'Protected METRA API metadata is incomplete or does not match the isolated trial target.'
    }
    $env:PGPASSWORD = [string]$adminSecret.databaseSuperuserPassword
    $env:PGHOST = '127.0.0.1'
    $env:PGPORT = [string]$Port
    $env:PGUSER = $Superuser
    $env:PGCONNECT_TIMEOUT = '5'
    $env:PGSSLMODE = 'disable'

    # Refuse retries against any existing database: never reset or migrate an existing target.
    $existing = & $Psql -X -A -t -v ON_ERROR_STOP=1 -d postgres -c "SELECT 1 FROM pg_database WHERE datname = '$Database';"
    if ($LASTEXITCODE -ne 0) { throw 'Could not verify the isolated PostgreSQL maintenance database.' }
    if (([string]$existing).Trim() -eq '1') { throw 'metra_local already exists. Automatic initialization stops without changing it.' }

    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\000_create_metra_local.sql') 'postgres'
    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\002_core_baseline.sql') $Database
    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\001_verify_metra_local_schema.sql') $Database
    Invoke-PsqlFile (Join-Path $RepoRoot 'database\seeds\001_role_catalogue.sql') $Database
    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\004_seed_role_permissions.sql') $Database
    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\005_registration_workflow.sql') $Database

    # Reuse the reviewed runtime-role grant list, replacing its interactive password prompt.
    $roleScript = Get-Content -LiteralPath (Join-Path $RepoRoot 'scripts\local-postgres\setup-runtime-role.ps1') -Raw
    $match = [regex]::Match($roleScript, [string]::Concat('(?s)\$sql\s*=\s*@', [char]39, '\s*(.*?)\s*', [char]39, '@'))
    if (-not $match.Success) { throw 'Could not locate the reviewed runtime-role grant block.' }
    $grantSql = $match.Groups[1].Value
    $runtimePassword = [string]$apiSecret.runtimeRolePassword
    if ([string]::IsNullOrWhiteSpace($runtimePassword)) { throw 'Protected runtime-role password is not provisioned.' }
    $escapedPassword = $runtimePassword.Replace("'","''")
    $grantSql += [Environment]::NewLine + "ALTER ROLE $RuntimeRole WITH PASSWORD '$escapedPassword';" + [Environment]::NewLine

    # Send password-bearing SQL through stdin. Never persist it in a SQL file or process arguments.
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $Psql
    $start.Arguments = "-X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p $Port -U $Superuser -d $Database -f -"
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    if (-not $process.Start()) { throw 'Could not start psql to provision the restricted runtime role.' }
    try {
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.StandardInput.Write($grantSql)
        $process.StandardInput.Close()
        if (-not $process.WaitForExit(120000)) {
            $process.Kill()
            $process.WaitForExit()
            throw 'Timed out while provisioning the restricted PostgreSQL runtime role.'
        }
        $null = $stdoutTask.GetAwaiter().GetResult()
        $null = $stderrTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) { throw 'Restricted runtime-role SQL provisioning failed. See protected installer diagnostics.' }
    } finally {
        if (-not $process.HasExited) {
            try { $process.Kill() } catch {}
            $process.WaitForExit()
        }
        $process.Dispose()
        $process = $null
    }

    Invoke-PsqlFile (Join-Path $RepoRoot 'database\local\003_verify_operational_baseline.sql') $Database

    $checkSql = @"
SELECT
    EXISTS (SELECT 1 FROM pg_roles WHERE rolname='$RuntimeRole'
        AND rolcanlogin AND NOT rolsuper AND NOT rolcreatedb
        AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls)
    AND has_database_privilege('$RuntimeRole', '$Database', 'CONNECT')
    AND has_schema_privilege('$RuntimeRole', 'public', 'USAGE')
    AND has_table_privilege('$RuntimeRole', 'public.station_catalogue', 'SELECT')
    AND has_function_privilege('$RuntimeRole', 'public.metra_user_has_station_permission(uuid,uuid,text)', 'EXECUTE')
    AND has_function_privilege('$RuntimeRole', 'public.get_station_registration_queue(uuid,text,integer)', 'EXECUTE');
"@
    $check = & $Psql -X -A -t -v ON_ERROR_STOP=1 -d $Database -c $checkSql
    if ($LASTEXITCODE -ne 0 -or ([string]$check).Trim() -ne 't') { throw 'Post-install database or least-privilege runtime-role verification failed.' }

    $metadataPath = Join-Path $StateDirectory 'postgres-installation.json'
    $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
    $metadata | Add-Member -NotePropertyName databaseCreated -NotePropertyValue $true -Force
    $metadata | Add-Member -NotePropertyName schemaVerified -NotePropertyValue $true -Force
    $metadata | Add-Member -NotePropertyName runtimeRoleProvisioned -NotePropertyValue $true -Force
    [IO.File]::WriteAllText($metadataPath,($metadata | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
    Set-PrivateFileAcl -Path $metadataPath
} finally {
    if ($process -and -not $process.HasExited) {
        try { $process.Kill() } catch {}
        $process.WaitForExit()
        $process.Dispose()
    }
    Remove-Item Env:PGPASSWORD,Env:PGHOST,Env:PGPORT,Env:PGUSER,Env:PGCONNECT_TIMEOUT,Env:PGSSLMODE -ErrorAction SilentlyContinue
    if ($adminPlain) { [Array]::Clear($adminPlain,0,$adminPlain.Length) }
    if ($apiPlain) { [Array]::Clear($apiPlain,0,$apiPlain.Length) }
    if ($encryptedAdmin) { [Array]::Clear($encryptedAdmin,0,$encryptedAdmin.Length) }
    if ($encryptedApi) { [Array]::Clear($encryptedApi,0,$encryptedApi.Length) }
    $adminSecret = $null
    $apiSecret = $null
    $runtimePassword = $null
    $escapedPassword = $null
    $grantSql = $null
    $roleScript = $null
}
