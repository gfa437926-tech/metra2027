[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

$ServiceName = 'METRA_API_TRIAL'
$ServiceDisplayName = 'METRA Local API Trial'
$InstallDirectory = Join-Path $env:ProgramFiles 'METRA\Api\Trial'
$StateDirectory = Join-Path $env:ProgramData 'METRA\Trial'
$SecretPath = Join-Path $StateDirectory 'metra-api-secrets.dpapi'
$MetadataPath = Join-Path $StateDirectory 'postgres-installation.json'
$PayloadDirectory = Join-Path $PSScriptRoot 'payload\api'
$Executable = Join-Path $InstallDirectory 'Metra.Api.exe'
$Port = 5000

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Windows administrator approval is required to register the METRA API service.'
    }
}

function Set-DirectoryServiceAcl([string]$Path,[Security.Principal.SecurityIdentifier]$ServiceSid) {
    $acl = [System.Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544')) {
        $identity = [Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $identity,[System.Security.AccessControl.FileSystemRights]::FullControl,
            ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
            [System.Security.AccessControl.PropagationFlags]::None,
            [System.Security.AccessControl.AccessControlType]::Allow)
        [void]$acl.AddAccessRule($rule)
    }
    $serviceRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
        $ServiceSid,[System.Security.AccessControl.FileSystemRights]::ReadAndExecute,
        ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
        [System.Security.AccessControl.PropagationFlags]::None,
        [System.Security.AccessControl.AccessControlType]::Allow)
    [void]$acl.AddAccessRule($serviceRule)
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Set-DirectoryTraverseAcl([string]$Path,[Security.Principal.SecurityIdentifier]$ServiceSid) {
    # The service needs path traversal only. Do not grant directory listing or inherited
    # read access to the installation manifest or any future files in this directory.
    $acl = Get-Acl -LiteralPath $Path
    $serviceRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
        $ServiceSid,[System.Security.AccessControl.FileSystemRights]::Traverse,
        [System.Security.AccessControl.InheritanceFlags]::None,
        [System.Security.AccessControl.PropagationFlags]::None,
        [System.Security.AccessControl.AccessControlType]::Allow)
    [void]$acl.AddAccessRule($serviceRule)
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Set-FileServiceAcl([string]$Path,[Security.Principal.SecurityIdentifier]$ServiceSid) {
    $acl = [System.Security.AccessControl.FileSecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544')) {
        $identity = [System.Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $identity,[System.Security.AccessControl.FileSystemRights]::FullControl,
            [System.Security.AccessControl.AccessControlType]::Allow)
        [void]$acl.AddAccessRule($rule)
    }
    $serviceRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
        $ServiceSid,[System.Security.AccessControl.FileSystemRights]::Read,
        [System.Security.AccessControl.AccessControlType]::Allow)
    [void]$acl.AddAccessRule($serviceRule)
    Set-Acl -LiteralPath $Path -AclObject $acl
}

function Invoke-Sc([string[]]$Arguments) {
    & sc.exe @Arguments | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Windows Service Control Manager operation failed ($($Arguments[0]))."}
}

Assert-Administrator
if (-not [Environment]::Is64BitOperatingSystem) { throw '64-bit Windows is required.' }
if (-not (Test-Path -LiteralPath $PayloadDirectory -PathType Container)) {
    throw 'The self-contained Windows API publish payload is missing. Package it under scripts/windows-trial/payload/api.'
}
if (-not (Test-Path -LiteralPath (Join-Path $PayloadDirectory 'Metra.Api.exe') -PathType Leaf)) {
    throw 'Metra.Api.exe is missing from the Windows API publish payload.'
}
if (-not (Test-Path -LiteralPath $SecretPath -PathType Leaf) -or
    -not (Test-Path -LiteralPath $MetadataPath -PathType Leaf)) {
    throw 'The restricted METRA API vault or installation manifest is missing.'
}
if ((Get-Service -Name 'METRA_PostgreSQL_Trial' -ErrorAction Stop).Status -ne 'Running') {
    throw 'The isolated METRA PostgreSQL service must be running before API service registration.'
}
$metadata = Get-Content -LiteralPath $MetadataPath -Raw | ConvertFrom-Json
if ($metadata.databaseCreated -ne $true -or
    $metadata.schemaVerified -ne $true -or
    $metadata.runtimeRoleProvisioned -ne $true) {
    throw 'The isolated METRA database/schema/runtime-role verification is incomplete.'
}
if (Get-Service -Name $ServiceName -ErrorAction SilentlyContinue) {
    throw 'METRA API trial service already exists. Refusing to replace or reconfigure it.'
}
if (Test-Path -LiteralPath $InstallDirectory) {
    throw "API installation target already exists; refusing to replace or reconfigure it: $InstallDirectory"
}
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$Port)
try { $listener.Start() } catch { throw "Local API port $Port is already in use." } finally { $listener.Stop() }

# Save the pre-service ACLs so a failed registration can restore the original secret boundary.
$originalStateDirectoryAcl = Get-Acl -LiteralPath $StateDirectory
$originalSecretFileAcl = Get-Acl -LiteralPath $SecretPath
$installDirectoryCreated = $false
$serviceRegistrationAttempted = $false
$canRemoveInstallDirectory = $true
$canRestoreOriginalAcl = $true
$serviceRegistryPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName"
$binaryPath = '"' + $Executable + '"'

try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $InstallDirectory) -Force | Out-Null
    New-Item -ItemType Directory -Path $InstallDirectory -ErrorAction Stop | Out-Null
    $installDirectoryCreated = $true
    Copy-Item -Path (Join-Path $PayloadDirectory '*') -Destination $InstallDirectory -Recurse -Force
    if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        throw 'The API executable was not copied to the protected installation directory.'
    }

    $serviceRegistrationAttempted = $true
    Invoke-Sc @('create',$ServiceName,'binPath=',$binaryPath,'start=','auto','obj=','NT AUTHORITY\LocalService','DisplayName=',$ServiceDisplayName)
    Invoke-Sc @('sidtype',$ServiceName,'unrestricted')
    $serviceAccount = [Security.Principal.NTAccount]::new("NT SERVICE\$ServiceName")
    $serviceSid = $serviceAccount.Translate([Security.Principal.SecurityIdentifier])

    Set-DirectoryServiceAcl -Path $InstallDirectory -ServiceSid $serviceSid
    Set-DirectoryTraverseAcl -Path $StateDirectory -ServiceSid $serviceSid
    Set-FileServiceAcl -Path $SecretPath -ServiceSid $serviceSid

    New-ItemProperty -LiteralPath $serviceRegistryPath -Name Environment -PropertyType MultiString -Value @(
        'METRA_BACKEND_MODE=local',
        "METRA_TRIAL_SECRET_FILE=$SecretPath"
    ) -Force | Out-Null

    # SCM must start PostgreSQL before the API after every machine restart.
    Invoke-Sc @('config',$ServiceName,'depend=','METRA_PostgreSQL_Trial')
    Invoke-Sc @('failure',$ServiceName,'reset=','86400','actions=','restart/60000/restart/60000/restart/60000')
    Invoke-Sc @('start',$ServiceName)
    $service = Get-Service -Name $ServiceName
    $service.WaitForStatus('Running',[TimeSpan]::FromSeconds(30))

    $health = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/api/v1/health" -UseBasicParsing -TimeoutSec 10
    if ($health.StatusCode -ne 200 -or $health.Content -notmatch '"status"\s*:\s*"healthy"') {
        throw 'The API Windows service started but its loopback health check did not pass.'
    }
    $serviceDetails = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'"
    if ($null -eq $serviceDetails -or $serviceDetails.StartName -notmatch 'LocalService') {
        throw 'The API service is not running under the expected Windows LocalService identity.'
    }
    $listeners = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)
    if ($listeners.Count -eq 0 -or @($listeners | Where-Object { $_.LocalAddress -ne '127.0.0.1' }).Count -gt 0) {
        throw 'The API listener is not restricted exclusively to IPv4 loopback.'
    }

    $metadata | Add-Member -NotePropertyName apiInstalled -NotePropertyValue $true -Force
    $metadata | Add-Member -NotePropertyName apiServiceName -NotePropertyValue $ServiceName -Force
    $metadata | Add-Member -NotePropertyName apiServiceVerified -NotePropertyValue $true -Force
    $metadata | Add-Member -NotePropertyName localApiAuthenticationReady -NotePropertyValue $false -Force
    [IO.File]::WriteAllText($MetadataPath,($metadata | ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
} catch {
    $failure = $_

    # Roll back only a service whose executable path matches the payload created above.
    # Never touch PostgreSQL, the database, the DPAPI vault, or user data.
    if ($serviceRegistrationAttempted) {
        try {
            $registered = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction Stop
            if ($registered) {
                if (-not $registered.PathName -or
                    $registered.PathName.IndexOf($Executable,[StringComparison]::OrdinalIgnoreCase) -lt 0) {
                    # A service with the reserved name exists, but its executable
                    # cannot be proven to be this installation. Preserve both the
                    # payload and service-readable vault ACL rather than guessing.
                    $canRemoveInstallDirectory = $false
                    $canRestoreOriginalAcl = $false
                    Write-Warning 'A service with the METRA API service name exists but does not match this installer payload; preserving all service-referenced files and restricted vault access.'
                } else {
                    $serviceStopped = $false
                try {
                    $currentService = Get-Service -Name $ServiceName -ErrorAction Stop
                    if ($currentService.Status -ne 'Stopped') {
                        Invoke-Sc @('stop',$ServiceName)
                        $currentService = Get-Service -Name $ServiceName -ErrorAction Stop
                        $currentService.WaitForStatus('Stopped',[TimeSpan]::FromSeconds(30))
                    }
                    $currentService = Get-Service -Name $ServiceName -ErrorAction Stop
                    if ($currentService.Status -ne 'Stopped') {
                        throw 'The METRA API service did not reach the stopped state during rollback.'
                    }
                    $serviceStopped = $true
                } catch {
                    $canRemoveInstallDirectory = $false
                    $canRestoreOriginalAcl = $false
                    Write-Warning 'The failed METRA API service could not be confirmed stopped; preserving its executable payload.'
                }
                if ($serviceStopped) {
                    try {
                        if (Test-Path -LiteralPath $serviceRegistryPath) {
                            Remove-ItemProperty -LiteralPath $serviceRegistryPath -Name Environment -ErrorAction SilentlyContinue
                        }
                        Invoke-Sc @('delete',$ServiceName)
                    } catch {
                        $canRemoveInstallDirectory = $false
                        $canRestoreOriginalAcl = $false
                        Write-Warning 'The failed METRA API service registration remains; preserving its executable payload for safe recovery.'
                    }
                }
                }
            }
        } catch {
            $canRemoveInstallDirectory = $false
            Write-Warning 'The failed METRA API service could not be inspected during rollback; preserving its executable payload.'
        }
    }

    if ($canRestoreOriginalAcl) {
        try { Set-Acl -LiteralPath $SecretPath -AclObject $originalSecretFileAcl }
        catch { Write-Warning 'The original DPAPI vault file ACL could not be restored automatically.' }
        try { Set-Acl -LiteralPath $StateDirectory -AclObject $originalStateDirectoryAcl }
        catch { Write-Warning 'The original METRA trial state-directory ACL could not be restored automatically.' }
    } else {
        Write-Warning 'The API service may still be registered; retaining its restricted service-SID vault and directory ACLs for safe recovery.'
    }

    if ($installDirectoryCreated -and (Test-Path -LiteralPath $InstallDirectory)) {
        if ($canRemoveInstallDirectory) {
            try { Remove-Item -LiteralPath $InstallDirectory -Recurse -Force }
            catch { Write-Warning 'The failed API payload directory could not be fully removed; inspect it before retrying.' }
        } else {
            Write-Warning 'The API executable directory was preserved because Windows Service Control Manager may still reference it.'
        }
    }

    throw $failure
}
