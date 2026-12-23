[CmdletBinding()]
param(
    [switch]$CheckOnly,
    [switch]$NonInteractive
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security
# Windows PowerShell 5.1 does not reliably auto-load System.Net.Http.
Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
$Version = '17.12'
$ArchiveFile = 'postgresql-17.12-1-windows-x64-binaries.zip'
$ArchiveUrl = "https://get.enterprisedb.com/postgresql/$ArchiveFile"
$ServiceName = 'METRA_PostgreSQL_Trial'
$ServiceAccount = 'NT AUTHORITY\NetworkService'
$Port = 55432
$InstallDirectory = Join-Path $env:ProgramFiles 'METRA\PostgreSQL\17.12'
$DataDirectory = Join-Path $env:ProgramData 'METRA\PostgreSQL\17.12\data'
$StateDirectory = Join-Path $env:ProgramData 'METRA\Trial'

function Assert-FreshTarget {
    # An unrelated PostgreSQL installation is not a conflict: METRA owns a separate
    # service name, install/data directories, service account, and loopback port.
    # Refuse only collisions with resources reserved by this isolated METRA instance.
    $targetServices = @(Get-CimInstance Win32_Service | Where-Object {
        $pathName = [string]$_.PathName
        $_.Name -eq $ServiceName -or
        ($pathName -and (
            $pathName.IndexOf($InstallDirectory,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $pathName.IndexOf($DataDirectory,[StringComparison]::OrdinalIgnoreCase) -ge 0
        ))
    })
    if ($targetServices.Count -gt 0) {
        throw 'A Windows service already references the reserved METRA PostgreSQL service or data paths. No existing service or cluster will be reused or changed.'
    }
    $otherPostgresServices = @(Get-CimInstance Win32_Service | Where-Object {
        $_.PathName -match '(?i)postgres' -and $_.Name -ne $ServiceName
    })
    if ($otherPostgresServices.Count -gt 0) {
        Write-Host 'An unrelated PostgreSQL installation was detected. It will be left untouched; METRA will use its own service, paths, and port.' -ForegroundColor Yellow
    }
    if ($ServiceAccount -ne 'NT AUTHORITY\NetworkService') { throw 'The PostgreSQL trial service account must remain the built-in NetworkService identity.' }
    foreach ($path in @($InstallDirectory,$DataDirectory,$StateDirectory)) {
        if (Test-Path -LiteralPath $path) {
            if (@(Get-ChildItem -LiteralPath $path -Force).Count -gt 0) { throw "METRA target path is not empty: $path" }
        }
    }
    $drive = [IO.Path]::GetPathRoot($env:ProgramData)
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($drive.Substring(0,2))'"
    if ($disk -and $disk.FreeSpace -lt 3GB) { throw 'At least 3 GB of free disk space is required.' }
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$Port)
    try { $listener.Start() } catch { throw "Port $Port is already in use." } finally { $listener.Stop() }
}

function New-Secret {
    $bytes = [byte[]]::new(48)
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_')
}

function Set-PrivateDirectoryAcl([string]$Path) {
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544',[Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
        $identity = [Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($identity,[System.Security.AccessControl.FileSystemRights]::FullControl,([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),[System.Security.AccessControl.PropagationFlags]::None,[System.Security.AccessControl.AccessControlType]::Allow)
        [void]$acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Set-PrivateFileAcl([string]$Path) {
    $acl = New-Object System.Security.AccessControl.FileSecurity
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544',[Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
        $identity = [Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($identity,[System.Security.AccessControl.FileSystemRights]::FullControl,[System.Security.AccessControl.AccessControlType]::Allow)
        [void]$acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Get-VerifiedPostgresArchive([string]$Destination) {
    $uri = [Uri]$ArchiveUrl
    if (-not $uri.IsAbsoluteUri -or $uri.Scheme -ne 'https' -or $uri.Host -ne 'get.enterprisedb.com') {
        throw 'The PostgreSQL binary archive URL is not the fixed HTTPS EnterpriseDB download endpoint.'
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $client = [System.Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromMinutes(10)
    $checksumResponse = $null
    $archiveResponse = $null
    try {
        $checksumResponse = $client.GetAsync(($ArchiveUrl + '.sha256')).GetAwaiter().GetResult()
        if (-not $checksumResponse.IsSuccessStatusCode) {
            throw 'The official EnterpriseDB PostgreSQL binary archive checksum could not be downloaded.'
        }
        $checksumText = $checksumResponse.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        if ($checksumText -notmatch '(?i)\b([a-f0-9]{64})\b') {
            throw 'The official EnterpriseDB binary archive checksum response is invalid.'
        }
        $expected = $Matches[1].ToUpperInvariant()
        $archiveResponse = $client.GetAsync($ArchiveUrl).GetAwaiter().GetResult()
        if (-not $archiveResponse.IsSuccessStatusCode) {
            throw 'The official EnterpriseDB PostgreSQL binary archive download failed.'
        }
        [IO.File]::WriteAllBytes($Destination,$archiveResponse.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult())
        $actual = (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($actual -ne $expected) {
            throw 'EnterpriseDB PostgreSQL binary archive SHA-256 verification failed.'
        }
        Write-Host "Verified official PostgreSQL $Version binary archive SHA-256: $actual" -ForegroundColor Green
    } finally {
        if ($archiveResponse) { $archiveResponse.Dispose() }
        if ($checksumResponse) { $checksumResponse.Dispose() }
        $client.Dispose()
        $handler.Dispose()
    }
}

function Expand-PostgresArchiveSafely([string]$ArchivePath,[string]$DestinationDirectory) {
    [void][IO.Directory]::CreateDirectory($DestinationDirectory)
    $destinationRoot = [IO.Path]::GetFullPath($DestinationDirectory).TrimEnd([char[]]@([char]92))
    $destinationPrefix = $destinationRoot + [IO.Path]::DirectorySeparatorChar
    $archive = [IO.Compression.ZipFile]::OpenRead($ArchivePath)
    $totalUncompressedBytes = [int64]0
    try {
        foreach ($entry in $archive.Entries) {
            $relativePath = ([string]$entry.FullName).Replace('/',[string][char]92)
            $trimmedRelativePath = $relativePath.TrimEnd([char[]]@([char]92))
            if ([string]::IsNullOrWhiteSpace($trimmedRelativePath) -or [IO.Path]::IsPathRooted($relativePath)) {
                throw 'The PostgreSQL binary archive contains an empty or rooted path.'
            }
            $segments = @($trimmedRelativePath.Split([char]92))
            foreach ($segment in $segments) {
                if ([string]::IsNullOrWhiteSpace($segment) -or
                    $segment -eq '.' -or $segment -eq '..' -or
                    $segment -match '[:<>|?*]' -or $segment.EndsWith(' ') -or $segment.EndsWith('.')) {
                    throw 'The PostgreSQL binary archive contains an unsafe Windows path.'
                }
            }
            $unixFileType = ([uint32]$entry.ExternalAttributes -shr 16) -band 0xF000
            if ($unixFileType -eq 0xA000) {
                throw 'The PostgreSQL binary archive contains a symbolic link; extraction stopped.'
            }
            $destinationPath = [IO.Path]::GetFullPath((Join-Path $destinationRoot $relativePath))
            if (-not $destinationPath.StartsWith($destinationPrefix,[StringComparison]::OrdinalIgnoreCase)) {
                throw 'The PostgreSQL binary archive contains a path outside its staging directory.'
            }
            if ($entry.Name -eq '') {
                [void][IO.Directory]::CreateDirectory($destinationPath)
                continue
            }
            $totalUncompressedBytes += [int64]$entry.Length
            if ($totalUncompressedBytes -gt 4GB) {
                throw 'The PostgreSQL binary archive exceeds the 4 GB extraction safety limit.'
            }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destinationPath))
            $inputStream = $entry.Open()
            $outputStream = $null
            try {
                $outputStream = [IO.File]::Open($destinationPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                $inputStream.CopyTo($outputStream)
            } finally {
                if ($outputStream) { $outputStream.Dispose() }
                $inputStream.Dispose()
            }
        }
    } finally {
        $archive.Dispose()
    }
}

function Assert-EnterpriseDbPostgresBinaries([string]$BinaryRoot) {
    $required = @(
        (Join-Path $BinaryRoot 'bin\postgres.exe'),
        (Join-Path $BinaryRoot 'bin\initdb.exe'),
        (Join-Path $BinaryRoot 'bin\pg_ctl.exe'),
        (Join-Path $BinaryRoot 'bin\psql.exe')
    )
    foreach ($binary in $required) {
        if (-not (Test-Path -LiteralPath $binary -PathType Leaf)) {
            throw "A required PostgreSQL server binary is missing: $([IO.Path]::GetFileName($binary))"
        }
        $signature = Get-AuthenticodeSignature -LiteralPath $binary
        if ($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or
            $signature.SignerCertificate.Subject -notmatch '(?i)EnterpriseDB Corporation') {
            throw "EnterpriseDB Authenticode verification failed for $([IO.Path]::GetFileName($binary))."
        }
    }
}

function Invoke-PostgresTool {
    param(
        [Parameter(Mandatory=$true)][string]$Executable,
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [Parameter(Mandatory=$true)][string]$Description,
        [ValidateRange(1,1800)][int]$TimeoutSeconds = 300
    )
    if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        throw "$Description executable is missing."
    }
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $Executable
    $start.Arguments = [string]::Join(' ',@($Arguments | ForEach-Object { '"' + ([string]$_).Replace('"','\"') + '"' }))
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        if (-not $process.Start()) { throw "Could not start $Description." }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch {}
            try { $null = $process.WaitForExit(30000) } catch {}
            throw "$Description exceeded its $TimeoutSeconds-second execution limit."
        }
        $process.WaitForExit()
        $standardOutput = $stdoutTask.GetAwaiter().GetResult()
        $standardError = $stderrTask.GetAwaiter().GetResult()
        if (-not [string]::IsNullOrWhiteSpace($standardOutput)) { Write-Host $standardOutput.TrimEnd() }
        if (-not [string]::IsNullOrWhiteSpace($standardError)) { Write-Host $standardError.TrimEnd() -ForegroundColor DarkYellow }
        if ($process.ExitCode -ne 0) { throw "$Description failed with exit code $($process.ExitCode)." }
        return [pscustomobject]@{
            ExitCode = [int]$process.ExitCode
            StandardOutput = [string]$standardOutput
            StandardError = [string]$standardError
        }
    } finally {
        if ($process) {
            try {
                if (-not $process.HasExited) {
                    try { $process.Kill() } catch {}
                    try { $null = $process.WaitForExit(30000) } catch {}
                }
            } catch {}
            try { $process.Dispose() } catch {}
        }
    }
}

function Invoke-MetraServiceControl([string[]]$Arguments) {
    $sc = Join-Path $env:WINDIR 'System32\sc.exe'
    if (-not (Test-Path -LiteralPath $sc -PathType Leaf)) {
        throw 'Windows Service Control Manager utility is missing.'
    }
    $output = @(& $sc @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    if ($output.Count -gt 0) {
        Write-Host (($output | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine)
    }
    if ($exitCode -ne 0) {
        throw "Windows Service Control Manager rejected operation '$($Arguments[0])' with exit code $exitCode."
    }
}

function Set-PostgresDirectoryAcl {
    param(
        [string]$Path,
        [Security.Principal.SecurityIdentifier]$ServiceSid,
        [ValidateSet('ReadAndExecute','FullControl')][string]$ServiceRights
    )
    $acl = [System.Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    $inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
        [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
    foreach ($sid in @(
        [Security.Principal.SecurityIdentifier]::new('S-1-5-18'),
        [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'),
        [Security.Principal.WindowsIdentity]::GetCurrent().User
    )) {
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $sid,[System.Security.AccessControl.FileSystemRights]::FullControl,
            $inheritance,[Security.AccessControl.PropagationFlags]::None,
            [Security.AccessControl.AccessControlType]::Allow
        )
        [void]$acl.AddAccessRule($rule)
    }
    $rights = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
    if ($ServiceRights -eq 'FullControl') { $rights = [System.Security.AccessControl.FileSystemRights]::FullControl }
    $serviceRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
        $ServiceSid,$rights,$inheritance,
        [Security.AccessControl.PropagationFlags]::None,
        [Security.AccessControl.AccessControlType]::Allow
    )
    [void]$acl.AddAccessRule($serviceRule)
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Save-ProtectedSecrets([string]$SuperPassword,[string]$RuntimeRolePassword,[string]$LocalApiSigningKey,[string]$LocalApiBootstrapPassword) {
    New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
    Set-PrivateDirectoryAcl -Path $StateDirectory

    # Administrative installer secrets are protected separately and are never
    # readable by the METRA API Windows service identity.
    $adminPayload = [ordered]@{
        version=2
        databaseSuperuser='postgres'
        databaseSuperuserPassword=$SuperPassword
        serviceAccount=$ServiceAccount
        port=$Port
        databaseName='metra_local'
    } | ConvertTo-Json -Compress

    # The API vault contains only its least-privilege PostgreSQL role and API keys.
    $apiPayload = [ordered]@{
        version=2
        databaseSuperuser='postgres'
        runtimeRolePassword=$RuntimeRolePassword
        port=$Port
        databaseName='metra_local'
        localApiSigningKey=$LocalApiSigningKey
        localApiBootstrapPassword=$LocalApiBootstrapPassword
    } | ConvertTo-Json -Compress

    $adminPlain = [Text.Encoding]::UTF8.GetBytes($adminPayload)
    $apiPlain = [Text.Encoding]::UTF8.GetBytes($apiPayload)
    $adminProtected = $null
    $apiProtected = $null
    try {
        $adminProtected = [Security.Cryptography.ProtectedData]::Protect(
            $adminPlain,$null,[Security.Cryptography.DataProtectionScope]::LocalMachine)
        $apiProtected = [Security.Cryptography.ProtectedData]::Protect(
            $apiPlain,$null,[Security.Cryptography.DataProtectionScope]::LocalMachine)

        $adminSecretPath = Join-Path $StateDirectory 'postgres-admin-secrets.dpapi'
        $apiSecretPath = Join-Path $StateDirectory 'metra-api-secrets.dpapi'
        [IO.File]::WriteAllBytes($adminSecretPath,$adminProtected)
        [IO.File]::WriteAllBytes($apiSecretPath,$apiProtected)
        Set-PrivateFileAcl -Path $adminSecretPath
        Set-PrivateFileAcl -Path $apiSecretPath
    } finally {
        if ($adminPlain) { [Array]::Clear($adminPlain,0,$adminPlain.Length) }
        if ($apiPlain) { [Array]::Clear($apiPlain,0,$apiPlain.Length) }
        if ($adminProtected) { [Array]::Clear($adminProtected,0,$adminProtected.Length) }
        if ($apiProtected) { [Array]::Clear($apiProtected,0,$apiProtected.Length) }
        $adminPayload = $null
        $apiPayload = $null
    }

    $metadata = [ordered]@{
        product='METRA PostgreSQL trial'
        postgresVersion=$Version
        windowsService=$ServiceName
        port=$Port
        installDirectory=$InstallDirectory
        dataDirectory=$DataDirectory
        adminSecretFile=(Join-Path $StateDirectory 'postgres-admin-secrets.dpapi')
        secretFile=(Join-Path $StateDirectory 'metra-api-secrets.dpapi')
        databaseCreated=$false
        apiInstalled=$false
        firstAdministratorProvisioned=$false
        postgresServiceVerified=$false
    } | ConvertTo-Json -Depth 4
    $metadataPath = Join-Path $StateDirectory 'postgres-installation.json'
    [IO.File]::WriteAllText($metadataPath,$metadata,[Text.UTF8Encoding]::new($false))
    Set-PrivateFileAcl -Path $metadataPath
}

function Write-RedactedInstallerDiagnostics {
    param(
        [string[]]$Paths,
        [string[]]$SecretValues
    )
    $candidatePaths = @($Paths | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) })
    try {
        $candidatePaths += @(Get-ChildItem -LiteralPath $env:TEMP -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '(?i)install-postgresql|installbuilder_installer|postgresql-installer' } |
            Select-Object -ExpandProperty FullName)
    } catch {}
    $candidatePaths = @($candidatePaths | Sort-Object -Unique)
    foreach ($candidate in $candidatePaths) {
        try {
            $content = Get-Content -LiteralPath $candidate -Tail 500 -ErrorAction Stop
            $relevant = @($content | Where-Object {
                $_ -match '(?i)initdb|cluster|error|failed|failure|icacls|access|permission|denied|comspec|postgres\.exe|service account|locale|script exit code'
            })
            if ($relevant.Count -eq 0) { continue }
            Write-Output ("EDB_INSTALLER_DIAGNOSTIC_FILE=" + [IO.Path]::GetFileName($candidate))
            foreach ($line in ($relevant | Select-Object -Last 100)) {
                $safeLine = [string]$line
                foreach ($secret in $SecretValues) {
                    if (-not [string]::IsNullOrEmpty($secret)) {
                        $safeLine = $safeLine.Replace([string]$secret,'<redacted>')
                    }
                }
                $safeLine = [regex]::Replace(
                    $safeLine,
                    '(?i)\b(superpassword|servicepassword|password|secret|token)\s*[:=]\s*[^,;\s]+',
                    '$1=<redacted>'
                )
                Write-Output ("EDB_INSTALLER_DIAGNOSTIC " + $safeLine)
            }
        } catch {
            Write-Output ("EDB_INSTALLER_DIAGNOSTIC unable to read " + [IO.Path]::GetFileName($candidate))
        }
    }
}

function Install-IsolatedPostgres {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Windows administrator approval is required.' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw '64-bit Windows is required.' }
    Assert-FreshTarget

    $temp = Join-Path ([IO.Path]::GetTempPath()) ('metra-pg-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp | Out-Null
    Set-PrivateDirectoryAcl -Path $temp
    $installer = Join-Path $temp 'postgresql-17.12-1-windows-x64.exe'
    $optionFile = Join-Path $temp 'postgresql.options'
    $debugTrace = Join-Path $temp 'edb-installer-debug.txt'
    $superPassword = New-Secret
    $servicePassword = New-Secret
    $runtimeRolePassword = New-Secret
    $localApiSigningKey = New-Secret
    $localApiBootstrapPassword = New-Secret
    try {
        Get-VerifiedInstaller -Destination $installer
        $options = @('mode=unattended','unattendedmodeui=minimal',"prefix=$InstallDirectory","datadir=$DataDirectory","serverport=$Port","servicename=$ServiceName","serviceaccount=$ServiceAccount","servicepassword=$servicePassword",'superaccount=postgres',"superpassword=$superPassword",'disable-components=pgAdmin,stackbuilder','enable_acledit=1','locale=C') -join [Environment]::NewLine
        [IO.File]::WriteAllText($optionFile,$options,[Text.UTF8Encoding]::new($false))
        Set-PrivateFileAcl -Path $optionFile

        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = $installer
        $start.UseShellExecute = $false
        $start.Arguments = '--mode unattended --debuglevel 4 --debugtrace "' + $debugTrace + '" --optionfile "' + $optionFile + '"'
        # Persist the DPAPI-protected recovery secret before installation starts;
        # a failed or interrupted installer must not strand a cluster with an unknown password.
        Save-ProtectedSecrets -SuperPassword $superPassword -ServicePassword $servicePassword -RuntimeRolePassword $runtimeRolePassword -LocalApiSigningKey $localApiSigningKey -LocalApiBootstrapPassword $localApiBootstrapPassword
        $process = [Diagnostics.Process]::Start($start)
        if ($null -eq $process) { throw 'Could not start the EDB PostgreSQL installer process.' }
        if (-not $process.WaitForExit(1800000)) {
            try { $process.Kill() } catch {}
            try { $null = $process.WaitForExit(30000) } catch {}
            Write-RedactedInstallerDiagnostics -Paths @($debugTrace) -SecretValues @($superPassword,$servicePassword,$runtimeRolePassword,$localApiSigningKey,$localApiBootstrapPassword)
            throw 'EDB PostgreSQL installer exceeded the 30-minute execution limit. No database or existing user data was removed; inspect any partial installation before retrying.'
        }
        if ($process.ExitCode -ne 0) {
            Write-RedactedInstallerDiagnostics -Paths @($debugTrace) -SecretValues @($superPassword,$servicePassword,$runtimeRolePassword,$localApiSigningKey,$localApiBootstrapPassword)
            throw "EDB installer failed with exit code $($process.ExitCode)."
        }

        $service = Get-Service -Name $ServiceName -ErrorAction Stop
        if ($service.Status -ne 'Running') { Start-Service -Name $ServiceName; $service.WaitForStatus('Running',[TimeSpan]::FromSeconds(30)) }
        $clientPath = Join-Path $InstallDirectory 'bin\psql.exe'
        if (-not (Test-Path -LiteralPath $clientPath -PathType Leaf)) { throw 'PostgreSQL service started, but psql.exe was not found.' }
        $tcp = [Net.Sockets.TcpClient]::new()
        try {
            $connect = $tcp.BeginConnect('127.0.0.1',$Port,$null,$null)
            if (-not $connect.AsyncWaitHandle.WaitOne(5000)) { throw 'PostgreSQL did not accept a loopback connection on the trial port.' }
            $tcp.EndConnect($connect)
        } finally { $tcp.Dispose() }
        $metadataPath = Join-Path $StateDirectory 'postgres-installation.json'
        $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
        $metadata | Add-Member -NotePropertyName postgresServiceVerified -NotePropertyValue $true -Force
        [IO.File]::WriteAllText($metadataPath,($metadata | ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
        Set-PrivateFileAcl -Path $metadataPath
        $databaseInitializer = Join-Path $PSScriptRoot 'Initialize-MetraTrialDatabase.ps1'
        if (-not (Test-Path -LiteralPath $databaseInitializer -PathType Leaf)) { throw 'METRA database initializer is missing from the installer payload.' }
        & $databaseInitializer
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw 'METRA database initialization failed.' }

        # When the signed/package build includes the self-contained API payload,
        # continue automatically to service registration. Source-only runs stop
        # safely after database initialization and clearly report that limitation.
        $apiExecutable = Join-Path $PSScriptRoot 'payload\api\Metra.Api.exe'
        if (Test-Path -LiteralPath $apiExecutable -PathType Leaf) {
            $apiServiceInstaller = Join-Path $PSScriptRoot 'Register-MetraApiTrialService.ps1'
            if (-not (Test-Path -LiteralPath $apiServiceInstaller -PathType Leaf)) {
                throw 'METRA API service registration script is missing from the installer payload.'
            }
            & $apiServiceInstaller
        }
    } finally {
        if ($process) {
            try {
                if (-not $process.HasExited) {
                    try { $process.Kill() } catch {}
                    try { $null = $process.WaitForExit(30000) } catch {}
                }
            } catch {
                Write-Warning 'The EDB installer process could not be confirmed stopped; inspect Windows process state before retrying.'
            }
            try { $process.Dispose() } catch {}
            $process = $null
        }
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        $superPassword = $null
        $servicePassword = $null
        $runtimeRolePassword = $null
        $localApiSigningKey = $null
        $localApiBootstrapPassword = $null
    }
}

if ($CheckOnly) { exit 0 }
try {
    Install-IsolatedPostgres
    $apiService = Get-Service -Name 'METRA_API_TRIAL' -ErrorAction SilentlyContinue
    if ($apiService -and $apiService.Status -eq 'Running') {
        $completionMessage = "اكتملت تهيئة PostgreSQL وقاعدة metra_local وتشغيل خدمة API المحلية. المصادقة والوظائف المحمية ستبقى مغلقة حتى إكمال إنشاء المدير الأول بصلاحيات معتمدة."
    } else {
        $completionMessage = "اكتملت تهيئة PostgreSQL وقاعدة metra_local ومخططها ودور API المحدود. لم تتضمن حزمة التثبيت بعد ملفات API المنشورة؛ لذلك لم تُثبت الخدمة أو يُنشأ حساب المدير الأول."
    }
    if ($NonInteractive) {
        Write-Output $completionMessage
    } else {
        Add-Type -AssemblyName System.Windows.Forms
        [Windows.Forms.MessageBox]::Show($completionMessage,'METRA PostgreSQL',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    }
} catch {
    if ($NonInteractive) {
        $failure = $_
        $diagnostic = [System.Text.StringBuilder]::new()
        [void]$diagnostic.AppendLine($failure.Exception.Message)
        if ($failure.InvocationInfo -and $failure.InvocationInfo.PositionMessage) {
            [void]$diagnostic.AppendLine($failure.InvocationInfo.PositionMessage)
        }
        if ($failure.ScriptStackTrace) {
            [void]$diagnostic.AppendLine($failure.ScriptStackTrace)
        }
        Write-Error $diagnostic.ToString()
    } else {
        Add-Type -AssemblyName System.Windows.Forms
        [Windows.Forms.MessageBox]::Show($_.Exception.Message,'تعذر إعداد PostgreSQL',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    }
    exit 1
}
