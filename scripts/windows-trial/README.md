# METRA Windows PostgreSQL and API trial bootstrap

This artifact is the Windows **database/API bootstrap stage** for METRA. It installs a private PostgreSQL 17.12 x64 cluster and, when the bundled self-contained API payload is present, registers the local METRA API service. It is not the unified Flutter desktop/Android/iOS application package and is not a production release.

## Package contents and scope

The GitHub Actions artifact `metra-windows-trial-package` preserves the repository-relative layout required by the scripts. It includes:

- `Install-METRA-2027.cmd`, `Launch-METRA-Installer.ps1`, and the required `Run-METRA-InstallVisible.ps1` elevated diagnostics runner (double-click/UAC launcher).
- PostgreSQL bootstrap, database initializer, API service registration, visible-installer test, and USB deployment helper scripts.
- Self-contained `.NET 10` API payload under `scripts/windows-trial/payload/api/`.
- Reviewed local database SQL under `database/local/`, the role catalogue seed, and the runtime-role grant helper.

**Not included in this artifact:** Flutter Windows desktop binaries, an Android APK, an iOS app, or the graphical Deployment Manager. The presence of `Deploy-MetraAndroidUsb.ps1` is only a helper script; it is not a complete phone-install package. Do not treat this ZIP as the combined desktop/mobile release.

### Separate unified Windows desktop/mobile trial artifact

The repository's separate Client CI workflow can produce an artifact named `metra-windows-desktop-postgresql-trial-unsigned`. It is a different ZIP, built by the `Flutter Windows desktop build (unsigned validation)` job after its Flutter Web/Android and Android 5+ dependencies succeed. When that job succeeds, its package includes the Flutter Windows desktop Release output under `app/`, the self-contained .NET API, the PostgreSQL/bootstrap files, the graphical Deployment Manager scripts, and the Android 5+ local USB Debug APK plus its SHA-256 manifest under `scripts/windows-trial/payload/android/`.

Download that separately named artifact when the goal is the combined Windows desktop and USB-phone trial. It is still unsigned and technical-trial software. It does not include an iOS build; iOS validation is published as a separate artifact. The unified package also retains the first-administrator gate described below.

This README travels with both artifact variants because the Client CI stages the repository's `scripts/windows-trial/` directory. Therefore, the distinction above is intentional: the bootstrap ZIP described in the main sections is narrow, while the separate Client CI artifact is the combined package.

## Installation

1. Download the complete `metra-windows-trial-package` ZIP artifact and extract the entire archive to a new folder. Do not move the `scripts` or `database` directories separately.
2. Double-click `Install-METRA-2027.cmd`.
3. Approve the Windows UAC administrator prompt. The launcher returns the actual installer exit code and displays a failure prompt if installation fails.
4. Keep the extracted package until installation and log review are complete.

Requirements: 64-bit Windows, administrator approval, at least 3 GB free on the Windows system drive, outbound HTTPS access to the EnterpriseDB download host, and an available loopback port 55432. The API health check uses loopback port 5000. This exact package passed a clean-machine Windows Server 2022 CI test; that is not a substitute for acceptance testing on the target computer and supported Windows edition.

## PostgreSQL isolation and integrity

- PostgreSQL source: EnterpriseDB PostgreSQL 17.12-3 Windows x64 binary ZIP archive:
  `postgresql-17.12-3-windows-x64-binaries.zip`.
- The archive is downloaded over HTTPS from `get.enterprisedb.com`. Its SHA-256 is compared against both the publisher-hosted `.sha256` sidecar and the reviewed fixed digest:
  `6AE2465747D38647B156AD2465B16A3E463E88E4B22BD8E154333144C7B04EF4`.
- The archive extractor rejects rooted paths, parent-directory traversal, unsafe Windows path components, symbolic links, duplicate destination files, and oversized extracted content.
- Every `.exe` and `.dll` under the archive's `bin` and `lib` directories must have a valid Authenticode signature from EnterpriseDB Corporation before it is copied into the METRA installation directory.
- The installer checks the Microsoft Visual C++ x64 runtime. An installed 14.30+ runtime is left unchanged. Otherwise, the official Microsoft-signed x64 redistributable is installed and verified before any PostgreSQL cluster is initialized. If Windows reports that a restart is required, setup stops before creating the cluster.
- The binaries are copied to `C:\Program Files\METRA\PostgreSQL\17.12`.
- A fresh cluster is created only in `C:\ProgramData\METRA\PostgreSQL\17.12\data`, using UTF-8, C locale, and SCRAM-SHA-256 authentication.
- The Windows service is `METRA_PostgreSQL_Trial`, runs as the built-in `NT AUTHORITY\NetworkService` identity, and has its own UNRESTRICTED Windows service SID. NTFS permissions are granted to this service SID for the METRA-owned binary/data directories; no service-account password is generated.
- PostgreSQL listens only on `127.0.0.1:55432`. It is not exposed to the LAN or internet and the installer does not add a firewall rule.
- Before database initialization continues, the installer verifies the Windows service name, executable path, data-directory path, account, service SID type, running state, and the server's own `data_directory`, `port`, and `listen_addresses` settings.

An unrelated PostgreSQL installation is detected but not upgraded, stopped, reused, deleted, or reconfigured. The installer refuses collisions with METRA-reserved service/path resources or the occupied trial port. It also refuses to initialize if the target `metra_local` database already exists.

## Database and API initialization

- The initializer applies the reviewed local SQL baseline and verifies the schema and least-privilege `metra_local_api` role.
- It does not apply the Supabase-era migrations in `database/migrations/003-029` and does not persist the transactional smoke fixture.
- PostgreSQL administrator secrets and API/runtime secrets are stored in separate DPAPI LocalMachine-protected vaults. The API service does not receive access to the PostgreSQL administrator vault.
- If the self-contained API executable is present, the installer registers `METRA_API_TRIAL` with the Windows LocalService identity and a separate service SID, configures its dependency on PostgreSQL, starts it, and checks `http://127.0.0.1:5000/api/v1/health`.
- The API service is local-only. The installer does not open a public listener or add a firewall rule.

## First administrator remains gated

A successful bootstrap does **not** create the first METRA administrator and does not enable sign-in. The tested setup status is:

- `state = administrator_setup_required`
- `canCreateAdministrator = false`
- `canSignIn = false`

The setup endpoint reports the missing approved first-administrator provisioning workflow and authority scope. Do not attempt to bypass this gate or describe this artifact as a production-ready multi-user deployment. Operational permissions remain unavailable until the reviewed first-admin workflow is implemented and approved.

## Validation record

The current artifact was produced by Windows PostgreSQL trial workflow run [`51382964560`](https://github.com/gfa437926-tech/metra2027/actions/runs/51382964560), on PR #102 branch head `eccaff3b7fd46e653ca7c73b22ea460d81e994e4`.

The clean Windows Server 2022 E2E job in that run passed. Its log verified the pinned PostgreSQL archive SHA-256, detected and left the existing Microsoft Visual C++ x64 runtime 14.52.37029.0 unchanged, ran the PostgreSQL 17.12 binaries, initialized a new cluster, started the isolated service, and received this identity probe from PostgreSQL:

```text
C:/ProgramData/METRA/PostgreSQL/17.12/data|55432|127.0.0.1
```

It then initialized `metra_local`, verified the local SQL baseline and restricted API role, started the API service, passed the health check, and confirmed the first-administrator gate remains closed. The workflow also compared unrelated PostgreSQL service path/state before and after installation. This is CI evidence on a disposable runner, not an installation test on the end user's PC.

## Failure handling and recovery

- The installer does not stop, upgrade, reuse, delete, or modify an unrelated PostgreSQL cluster.
- Partial METRA files or a partially initialized METRA cluster are left for administrator inspection after a failure; the installer does not run destructive automatic cleanup.
- Do not rerun after a partial failure until the METRA-specific service, install/data paths, state files, and logs have been inspected.
- Generated secrets are never printed in the installer log or passed as process command-line arguments.
- Uninstalling the trial must not automatically delete PostgreSQL data or DPAPI secret files.
- The visible installer writes status and diagnostics under `C:\ProgramData\METRA\Logs`.

## Important release limitations

The `metra-windows-trial-package` artifact is an unsigned technical database/API bootstrap package and does not contain the Flutter desktop/mobile deliverables. The separately named `metra-windows-desktop-postgresql-trial-unsigned` artifact may contain the Flutter Windows desktop app and Android 5+ USB Debug APK when its Client CI job succeeds; it is also unsigned. Neither artifact configures iOS signing or provisions the first administrator. A successful CI run does not establish production readiness or certify installation on every Windows edition.
