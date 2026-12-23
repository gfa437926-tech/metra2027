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
$ArchiveFile = 'postgresql-17.12-3-windows-x64-binaries.zip'
$ExpectedArchiveSha256 = '6AE2465747D38647B156AD2465B16A3E463E88E4B22BD8E154333144C7B04EF4'
$ArchiveUrl = "https://get.enterprisedb.com/postgresql/$ArchiveFile"
$ServiceName = 'METRA_PostgreSQL_Trial'
$ServiceAccount = 'NT AUTHORITY\NetworkService'
$Port = 55432
$InstallDirectory = Join-Path $env:ProgramFiles 'METRA\PostgreSQL\17.12'
$DataDirectory = Join-Path $env:ProgramData 'METRA\PostgreSQL\17.12\data'
$StateDirectory = Join-Path $env:ProgramData 'METRA\Trial'

function Assert-FreshTarget {
    # An unrelated PostgreSQL installation is not a conflict: METRA owns a separate
    # service name, per-service SID, install/data directories, and loopback port.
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

function Get-EnterpriseDbHttpResponse {
    param(
        [Parameter(Mandatory=$true)][System.Net.Http.HttpClient]$Client,
        [Parameter(Mandatory=$true)][string]$Uri,
        [Parameter(Mandatory=$true)][string]$Description,
        [ValidateRange(1,8)][int]$MaxAttempts = 5
    )
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $response = $null
        try {
            $response = $Client.GetAsync(
                $Uri,
                [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead
            ).GetAwaiter().GetResult()
        } catch {
            if ($attempt -ge $MaxAttempts) {
                throw "$Description failed after $MaxAttempts HTTP attempts: $($_.Exception.Message)"
            }
            $delaySeconds = [Math]::Min(30,5 * $attempt)
            Write-Warning "$Description network request failed (attempt $attempt/$MaxAttempts); retrying in $delaySeconds seconds."
            Start-Sleep -Seconds $delaySeconds
            continue
        }

        if ($response.IsSuccessStatusCode) {
            return $response
        }

        $statusCode = [int]$response.StatusCode
        $reasonPhrase = [string]$response.ReasonPhrase
        $retryAfterSeconds = 0
        if ($response.Headers.RetryAfter) {
            if ($response.Headers.RetryAfter.Delta) {
                $retryAfterSeconds = [int][Math]::Ceiling($response.Headers.RetryAfter.Delta.TotalSeconds)
            } elseif ($response.Headers.RetryAfter.Date) {
                $retryAfterSeconds = [int][Math]::Ceiling(($response.Headers.RetryAfter.Date.UtcDateTime - [DateTime]::UtcNow).TotalSeconds)
            }
        }
        $response.Dispose()
        $response = $null

        $isTransient = ($statusCode -eq 408 -or $statusCode -eq 429 -or $statusCode -ge 500)
        if (-not $isTransient -or $attempt -ge $MaxAttempts) {
            throw "$Description failed with HTTP $statusCode ($reasonPhrase) after $attempt attempt(s)."
        }

        $delaySeconds = [Math]::Max(5,[Math]::Min(60,[Math]::Max((5 * $attempt),$retryAfterSeconds)))
        Write-Warning "$Description returned HTTP $statusCode ($reasonPhrase) on attempt $attempt/$MaxAttempts; retrying in $delaySeconds seconds."
        Start-Sleep -Seconds $delaySeconds
    }
    throw "$Description failed after the bounded retry policy."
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
    $downloadCancellation = $null
    $inputStream = $null
    $outputStream = $null
    try {
        $checksumResponse = Get-EnterpriseDbHttpResponse -Client $client -Uri ($ArchiveUrl + '.sha256') -Description 'Official EnterpriseDB PostgreSQL archive checksum request'
        $checksumText = $checksumResponse.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $checksumMatches = [regex]::Matches($checksumText,'(?i)\b[a-f0-9]{64}\b')
        if ($checksumMatches.Count -ne 1) {
            throw 'The official EnterpriseDB PostgreSQL binary archive checksum response must contain exactly one SHA-256 digest.'
        }
        $expected = $checksumMatches[0].Value.ToUpperInvariant()
        if ($expected -ne $ExpectedArchiveSha256) {
            throw 'The vendor SHA-256 sidecar does not match the reviewed PostgreSQL 17.12-3 archive pin.'
        }

        # Stream the large archive to disk rather than buffering hundreds of MB in memory.
        $downloadCancellation = [Threading.CancellationTokenSource]::new([TimeSpan]::FromMinutes(10))
        $archiveResponse = Get-EnterpriseDbHttpResponse -Client $client -Uri $ArchiveUrl -Description 'Official EnterpriseDB PostgreSQL binary archive request'
        if ($archiveResponse.Content.Headers.ContentLength -and
            $archiveResponse.Content.Headers.ContentLength -gt 2GB) {
            throw 'The EnterpriseDB PostgreSQL binary archive exceeds the 2 GB download safety limit.'
        }
        $inputStream = $archiveResponse.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $outputStream = [IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $null = $inputStream.CopyToAsync($outputStream,131072,$downloadCancellation.Token).GetAwaiter().GetResult()
        $outputStream.Flush()
        $outputStream.Dispose()
        $outputStream = $null
        $inputStream.Dispose()
        $inputStream = $null

        $archiveLength = (Get-Item -LiteralPath $Destination).Length
        if ($archiveLength -lt 10MB -or $archiveLength -gt 2GB) {
            throw 'The downloaded EnterpriseDB PostgreSQL binary archive has an invalid size.'
        }
        $actual = (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($actual -ne $expected) {
            throw 'EnterpriseDB PostgreSQL binary archive SHA-256 verification failed.'
        }
        Write-Host "Verified official PostgreSQL $Version binary archive SHA-256: $actual" -ForegroundColor Green
    } finally {
        if ($inputStream) { $inputStream.Dispose() }
        if ($outputStream) { $outputStream.Dispose() }
        if ($downloadCancellation) { $downloadCancellation.Dispose() }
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
    }
    $signedFiles = @(
        Get-ChildItem -LiteralPath (Join-Path $BinaryRoot 'bin'),(Join-Path $BinaryRoot 'lib') -File -Recurse |
            Where-Object { $_.Extension -in @('.exe','.dll') }
    )
    if ($signedFiles.Count -lt 4) {
        throw 'The PostgreSQL archive did not contain the expected executable and library files.'
    }
    foreach ($binary in $signedFiles) {
        $signature = Get-AuthenticodeSignature -LiteralPath $binary.FullName
        if ($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or
            $signature.SignerCertificate.Subject -notmatch '(?i)EnterpriseDB Corporation') {
            throw "EnterpriseDB Authenticode verification failed for $($binary.FullName)."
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

function Get-MicrosoftVCRuntimeVersion {
    $runtimeKey = 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64'
    try {
        $runtime = Get-ItemProperty -LiteralPath $runtimeKey -ErrorAction Stop
        if ($runtime.Installed -ne 1 -or [string]::IsNullOrWhiteSpace([string]$runtime.Version)) { return $null }
        $versionText = ([string]$runtime.Version).Trim()
        if ($versionText.StartsWith('v',[StringComparison]::OrdinalIgnoreCase)) { $versionText = $versionText.Substring(1) }
        return [Version]::Parse($versionText)
    } catch { return $null }
}

function Ensure-MicrosoftVCRuntime {
    param([Parameter(Mandatory=$true)][string]$Destination)
    # EDB confirms its MSVC v143 PostgreSQL builds require the x64
    # Visual C++ 2015-2022 runtime (14.30+ ABI).
    $minimumVersion = [Version]'14.30.0.0'
    $installedVersion = Get-MicrosoftVCRuntimeVersion
    if ($installedVersion -and $installedVersion -ge $minimumVersion) {
        Write-Host "Microsoft Visual C++ x64 runtime is already present ($installedVersion); leaving it unchanged." -ForegroundColor Green
        return
    }

    Write-Host 'Installing the missing/outdated Microsoft Visual C++ x64 runtime prerequisite before creating the METRA cluster...' -ForegroundColor Cyan
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $client = [System.Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromMinutes(5)
    $response = $null
    try {
        $response = $client.GetAsync('https://aka.ms/vs/17/release/vc_redist.x64.exe').GetAwaiter().GetResult()
        if (-not $response.IsSuccessStatusCode) { throw 'The official Microsoft Visual C++ x64 runtime download failed.' }
        [IO.File]::WriteAllBytes($Destination,$response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult())
    } finally {
        if ($response) { $response.Dispose() }
        $client.Dispose()
        $handler.Dispose()
    }

    $signature = Get-AuthenticodeSignature -LiteralPath $Destination
    if ($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or
        $signature.SignerCertificate.Subject -notmatch '(?i)Microsoft Corporation') {
        throw 'Microsoft Visual C++ Redistributable Authenticode verification failed.'
    }

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $Destination
    $start.Arguments = '/install /quiet /norestart'
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        if (-not $process.Start()) { throw 'Could not start the Microsoft Visual C++ runtime installer.' }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(600000)) {
            try { $process.Kill() } catch {}
            try { $null = $process.WaitForExit(30000) } catch {}
            throw 'Microsoft Visual C++ runtime installation exceeded the 10-minute limit.'
        }
        $process.WaitForExit()
        $null = $stdoutTask.GetAwaiter().GetResult()
        $null = $stderrTask.GetAwaiter().GetResult()
        if ($process.ExitCode -eq 3010) {
            throw 'Microsoft Visual C++ runtime installation requires a Windows restart. Restart Windows, then run the METRA installer again; no METRA PostgreSQL cluster was initialized.'
        }
        if ($process.ExitCode -notin @(0,1638)) {
            throw "Microsoft Visual C++ runtime installation failed with exit code $($process.ExitCode)."
        }
    } finally { try { $process.Dispose() } catch {} }

    $installedVersion = Get-MicrosoftVCRuntimeVersion
    if (-not $installedVersion -or $installedVersion -lt $minimumVersion) {
        throw 'Microsoft Visual C++ x64 runtime is still below the required 14.30+ ABI after the installer completed.'
    }
    Write-Host "Microsoft Visual C++ x64 runtime prerequisite verified ($installedVersion)." -ForegroundColor Green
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
        postgresBuild=$ArchiveFile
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

function Install-IsolatedPostgres {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Windows administrator approval is required.'
    }
    if (-not [Environment]::Is64BitOperatingSystem) { throw '64-bit Windows is required.' }
    Assert-FreshTarget

    $temp = Join-Path ([IO.Path]::GetTempPath()) ('metra-pg-' + [Guid]::NewGuid().ToString('N'))
    $stageDirectory = Join-Path $temp 'extracted'
    $archive = Join-Path $temp $ArchiveFile
    $passwordFile = Join-Path $temp 'postgres-superuser-password.txt'
    New-Item -ItemType Directory -Path $temp | Out-Null
    Set-PrivateDirectoryAcl -Path $temp

    $superPassword = New-Secret
    $runtimeRolePassword = New-Secret
    $localApiSigningKey = New-Secret
    $localApiBootstrapPassword = New-Secret
    try {
        Write-Host 'Downloading and verifying the official EnterpriseDB PostgreSQL binary archive...' -ForegroundColor Cyan
        Get-VerifiedPostgresArchive -Destination $archive

        Write-Host 'Safely extracting PostgreSQL binaries into a private staging directory...' -ForegroundColor Cyan
        Expand-PostgresArchiveSafely -ArchivePath $archive -DestinationDirectory $stageDirectory

        $initdbCandidates = @(Get-ChildItem -LiteralPath $stageDirectory -Filter 'initdb.exe' -File -Recurse)
        if ($initdbCandidates.Count -ne 1) {
            throw 'The verified PostgreSQL archive must contain exactly one bin\initdb.exe.'
        }
        $binaryDirectory = Split-Path -Parent $initdbCandidates[0].FullName
        if ((Split-Path -Leaf $binaryDirectory) -ne 'bin') {
            throw 'The PostgreSQL archive has an unexpected binary directory layout.'
        }
        $binaryRoot = Split-Path -Parent $binaryDirectory
        Assert-EnterpriseDbPostgresBinaries -BinaryRoot $binaryRoot
        Ensure-MicrosoftVCRuntime -Destination (Join-Path $temp 'vc_redist.x64.exe')

        # Exercise all PostgreSQL entry-point binaries before creating a cluster or service.
        foreach ($toolName in @('postgres.exe','initdb.exe','pg_ctl.exe','psql.exe')) {
            $toolPath = Join-Path $binaryDirectory $toolName
            $null = Invoke-PostgresTool -Executable $toolPath -Arguments @('--version') -Description "PostgreSQL $toolName runtime preflight" -TimeoutSeconds 30
        }

        if (-not (Test-Path -LiteralPath $InstallDirectory)) {
            New-Item -ItemType Directory -Path $InstallDirectory -Force | Out-Null
        }
        foreach ($directoryName in @('bin','lib','share','include','doc')) {
            $sourceDirectory = Join-Path $binaryRoot $directoryName
            if (Test-Path -LiteralPath $sourceDirectory -PathType Container) {
                Copy-Item -LiteralPath $sourceDirectory -Destination $InstallDirectory -Recurse -ErrorAction Stop
            }
        }
        $initdb = Join-Path $InstallDirectory 'bin\initdb.exe'
        $pgCtl = Join-Path $InstallDirectory 'bin\pg_ctl.exe'
        $psql = Join-Path $InstallDirectory 'bin\psql.exe'
        if (-not (Test-Path -LiteralPath $initdb -PathType Leaf) -or
            -not (Test-Path -LiteralPath $pgCtl -PathType Leaf) -or
            -not (Test-Path -LiteralPath $psql -PathType Leaf)) {
            throw 'The verified PostgreSQL runtime files were not completely copied into the METRA installation directory.'
        }

        Save-ProtectedSecrets -SuperPassword $superPassword -RuntimeRolePassword $runtimeRolePassword -LocalApiSigningKey $localApiSigningKey -LocalApiBootstrapPassword $localApiBootstrapPassword

        Write-Host 'Initializing a new PostgreSQL cluster in the METRA-owned data directory...' -ForegroundColor Cyan
        [IO.Directory]::CreateDirectory($DataDirectory) | Out-Null
        [IO.File]::WriteAllText($passwordFile,($superPassword + [Environment]::NewLine),[Text.UTF8Encoding]::new($false))
        Set-PrivateFileAcl -Path $passwordFile
        $null = Invoke-PostgresTool -Executable $initdb -Arguments @(
            "--pgdata=$DataDirectory",
            '--username=postgres',
            '--encoding=UTF8',
            '--locale=C',
            '--auth-local=scram-sha-256',
            '--auth-host=scram-sha-256',
            "--pwfile=$passwordFile"
        ) -Description 'PostgreSQL cluster initialization' -TimeoutSeconds 1800
        Remove-Item -LiteralPath $passwordFile -Force -ErrorAction Stop

        $postgresConfig = Join-Path $DataDirectory 'postgresql.conf'
        if (-not (Test-Path -LiteralPath $postgresConfig -PathType Leaf)) {
            throw 'PostgreSQL initdb did not create postgresql.conf in the METRA data directory.'
        }
        $networkSettings = [Environment]::NewLine +
            "listen_addresses = '127.0.0.1'" + [Environment]::NewLine +
            "port = $Port" + [Environment]::NewLine +
            "password_encryption = 'scram-sha-256'" + [Environment]::NewLine
        [IO.File]::AppendAllText($postgresConfig,$networkSettings,[Text.UTF8Encoding]::new($false))

        Write-Host 'Registering the isolated METRA PostgreSQL Windows service...' -ForegroundColor Cyan
        $null = Invoke-PostgresTool -Executable $pgCtl -Arguments @(
            'register','-N',$ServiceName,'-D',$DataDirectory,
            '-S','auto','-U',$ServiceAccount,'-w'
        ) -Description 'METRA PostgreSQL service registration' -TimeoutSeconds 120

        # NetworkService has no password. An unrestricted per-service SID gives
        # this service an ACL identity unique to METRA, separate from other
        # services that also run as NetworkService.
        Invoke-MetraServiceControl @('sidtype',$ServiceName,'unrestricted')
        $scPath = Join-Path $env:WINDIR 'System32\sc.exe'
        $serviceSidQuery = @(& $scPath 'qsidtype' $ServiceName 2>&1)
        $serviceSidQueryExitCode = $LASTEXITCODE
        if ($serviceSidQueryExitCode -ne 0 -or
            (($serviceSidQuery -join ' ') -notmatch '(?i)UNRESTRICTED')) {
            throw 'Windows did not confirm the METRA PostgreSQL service SID as UNRESTRICTED; the service will not be started.'
        }
        $serviceSid = [Security.Principal.NTAccount]::new("NT SERVICE\$ServiceName").Translate(
            [Security.Principal.SecurityIdentifier]
        )
        Set-PostgresDirectoryAcl -Path $InstallDirectory -ServiceSid $serviceSid -ServiceRights 'ReadAndExecute'
        Set-PostgresDirectoryAcl -Path $DataDirectory -ServiceSid $serviceSid -ServiceRights 'FullControl'

        $serviceDetails = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction Stop
        if ($null -eq $serviceDetails -or
            $serviceDetails.StartName -notlike 'NT AUTHORITY\NetworkService' -or
            $serviceDetails.PathName.IndexOf($pgCtl,[StringComparison]::OrdinalIgnoreCase) -lt 0 -or
            $serviceDetails.PathName.IndexOf($DataDirectory,[StringComparison]::OrdinalIgnoreCase) -lt 0 -or
            $serviceDetails.PathName.IndexOf($ServiceName,[StringComparison]::OrdinalIgnoreCase) -lt 0) {
            throw 'The registered METRA PostgreSQL service does not point to the verified METRA binaries/data directory and NetworkService identity.'
        }

        $service = Get-Service -Name $ServiceName -ErrorAction Stop
        if ($service.Status -ne 'Running') {
            Start-Service -Name $ServiceName
            $service.WaitForStatus('Running',[TimeSpan]::FromSeconds(60))
        }
        $service = Get-Service -Name $ServiceName -ErrorAction Stop
        if ($service.Status -ne 'Running') {
            throw 'The isolated METRA PostgreSQL service did not reach Running state.'
        }

        $null = Invoke-PostgresTool -Executable $pgCtl -Arguments @('status','-D',$DataDirectory) -Description 'METRA PostgreSQL service/data-directory status check' -TimeoutSeconds 30

        $env:PGPASSWORD = $superPassword
        $env:PGHOST = '127.0.0.1'
        $env:PGPORT = [string]$Port
        $env:PGUSER = 'postgres'
        $env:PGCONNECT_TIMEOUT = '5'
        $env:PGSSLMODE = 'disable'
        $probeSql = "SELECT current_setting('data_directory') || '|' || current_setting('port') || '|' || current_setting('listen_addresses');"
        $probe = Invoke-PostgresTool -Executable $psql -Arguments @(
            '-X','-A','-t','-v','ON_ERROR_STOP=1','-d','postgres','-c',$probeSql
        ) -Description 'METRA PostgreSQL identity and loopback verification' -TimeoutSeconds 30
        $probeParts = ([string]$probe.StandardOutput).Trim().Split('|')
        if ($probeParts.Count -ne 3) {
            throw 'PostgreSQL returned an invalid identity verification response.'
        }
        $actualDataDirectory = [IO.Path]::GetFullPath($probeParts[0].Trim()).TrimEnd([char[]]@([char]92))
        $expectedDataDirectory = [IO.Path]::GetFullPath($DataDirectory).TrimEnd([char[]]@([char]92))
        if (-not $actualDataDirectory.Equals($expectedDataDirectory,[StringComparison]::OrdinalIgnoreCase) -or
            $probeParts[1].Trim() -ne [string]$Port -or
            $probeParts[2].Trim() -ne '127.0.0.1') {
            throw 'The PostgreSQL server responding on the trial port is not the METRA-owned cluster configured for loopback.'
        }

        $metadataPath = Join-Path $StateDirectory 'postgres-installation.json'
        $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
        $metadata | Add-Member -NotePropertyName postgresServiceVerified -NotePropertyValue $true -Force
        $metadata | Add-Member -NotePropertyName postgresServiceAccount -NotePropertyValue $ServiceAccount -Force
        [IO.File]::WriteAllText($metadataPath,($metadata | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
        Set-PrivateFileAcl -Path $metadataPath

        $databaseInitializer = Join-Path $PSScriptRoot 'Initialize-MetraTrialDatabase.ps1'
        if (-not (Test-Path -LiteralPath $databaseInitializer -PathType Leaf)) {
            throw 'METRA database initializer is missing from the installer payload.'
        }
        Remove-Item Env:PGPASSWORD,Env:PGHOST,Env:PGPORT,Env:PGUSER,Env:PGCONNECT_TIMEOUT,Env:PGSSLMODE -ErrorAction SilentlyContinue
        & $databaseInitializer
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
            throw 'METRA database initialization failed.'
        }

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
        Remove-Item Env:PGPASSWORD,Env:PGHOST,Env:PGPORT,Env:PGUSER,Env:PGCONNECT_TIMEOUT,Env:PGSSLMODE -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $temp) {
            Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        }
        $superPassword = $null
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
