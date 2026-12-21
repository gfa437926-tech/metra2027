# METRA Windows PostgreSQL trial bootstrap (stage 1)

This is the first executable Windows setup slice. It installs a new, isolated PostgreSQL 17.12 x64 instance without Docker and without modifying any existing PostgreSQL installation.

## What it does

- When a self-contained API payload is present under `payload/api`, the main bootstrap automatically continues to `Register-MetraApiTrialService.ps1` after successful database initialization.
- The API service registration stage uses the Windows LocalService account with a unique per-service SID, grants that SID read/execute access to the API payload, traversal-only access to the trial state directory, and read access only to the DPAPI vault file. It sets only non-secret local-mode/vault-path environment values, starts the service, and checks the loopback health endpoint.
- The Windows Service Control Manager dependency ensures PostgreSQL starts before the API after a machine reboot; the API is not configured to start independently of its database service.
- The Windows trial artifact preserves the repository-relative `scripts/windows-trial/`, `database/local/`, `database/seeds/`, and `scripts/local-postgres/` layout. Extract the full artifact without moving individual scripts; the initializer resolves SQL and the reviewed runtime-role grant script from the common package root.
- If API registration or its health checks fail, the script best-effort removes only the API service and payload created by that attempt, and restores the original vault/directory ACLs. It never removes or changes the PostgreSQL service, database, data directory, or DPAPI vault.
- Requires 64-bit Windows and administrator approval (UAC).
- Refuses only collisions with METRA-reserved services, install/data paths, the METRA service account, or the occupied trial port. Unrelated PostgreSQL installations are detected and left untouched while METRA uses its own service, data directory, service account, and loopback port.
- Downloads the pinned EDB PostgreSQL 17.12 installer and its publisher-hosted .sha256 file over HTTPS.
- Pins the reviewed installer SHA-256 to 23BC416A9FEE380F0D9BA1969647E374B43C4F37CE8AE5762F2EA59350F49FBC and requires the live EDB checksum endpoint to match that pin.
- Verifies the downloaded file against the EDB SHA-256 value and requires a valid Authenticode signature whose signer is EnterpriseDB Corporation.
- Installs only the PostgreSQL server and command-line tools. It disables pgAdmin and StackBuilder.
- Uses a dedicated service name, service account, data directory, and loopback-only port 55432.
- Generates independent random PostgreSQL-superuser, Windows-service, and restricted API-role passwords, plus a local API signing key and bootstrap secret. They are never placed in process command-line arguments.
- Uses a short-lived ACL-restricted EDB option file, then deletes the temporary installer and option file.
- Stores PostgreSQL administrator passwords in `postgres-admin-secrets.dpapi` (DPAPI LocalMachine, version 1) and stores only the restricted API-role password plus API signing/bootstrap secrets in `metra-api-secrets.dpapi` (version 2). Both files have restrictive ACLs; the API service receives read access only to the API vault.
- Writes a non-secret installation manifest. Database/schema/runtime-role flags are marked complete only after verification; API installation and first-administrator provisioning remain incomplete.

## Database initialization stage

`Initialize-MetraTrialDatabase.ps1` is called automatically by the PostgreSQL bootstrap after the isolated service accepts connections. It refuses to continue if `metra_local` already exists, applies the checked-in local SQL files in a fixed order, creates the restricted `metra_local_api` login, assigns its generated password from the API-only protected secret vault by streaming the password-bearing SQL through the `psql` process standard input (not a file or process argument), and runs the repository's operational schema verification. It intentionally does not apply `database/migrations/003-029`: those are Supabase-era migrations and are not part of the local baseline. It also does not run the transactional smoke fixture as persistent data.

## Verified Windows installation status

The clean-machine Windows end-to-end job passed on PR #94 head `e11ffe4b0823bd83d8d09f7dc8ff1a2de405d0a7` in [GitHub Actions run `50657518188`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518188). The passing job executed isolated PostgreSQL installation, fresh `metra_local` initialization, restricted runtime-role setup, API Windows-service registration, and local health/setup checks on a disposable Windows runner. It also detected an unrelated existing PostgreSQL installation and verified it remained unchanged. Setup correctly returned `administrator_setup_required` and `canCreateAdministrator=false`; this is intentional fail-closed behavior, not successful administrator provisioning. This is CI clean-machine evidence, not a test on the end user's PC.

The Client CI Windows desktop build also succeeded and uploaded the unified `metra-windows-desktop-postgresql-trial-unsigned` artifact in [Client CI run `50657518105`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518105). All six Client CI jobs passed on this head, including Android 5/API 21 emulator validation. The combined Windows desktop artifact remains unsigned and is not a production release.

The first METRA administrator is still not provisioned. The setup status endpoint continues to return `canCreateAdministrator=false`, so sign-in and operational permissions remain unavailable until an approved, authority-scoped first-administrator workflow is implemented and verified. This must not be described as the complete METRA production installer.

This is deliberate. The current local authentication implementation only accepts one preconfigured bootstrap identity and requires that identity to already exist as an active account. The read-only setup status endpoint currently reports canCreateAdministrator=false. The repository's current runtime-role script also assumes the full schema already exists and prompts interactively for the role password. The new installer path extracts only the reviewed grant SQL from that script and replaces its interactive `\\password` prompt with a generated password streamed to `psql` standard input; the password is not written to a temporary SQL file or process arguments. The older developer script remains interactive; it has not been changed. The installer refuses an existing `metra_local` database and does not apply the Supabase-era migrations.

## Launching

The current CI artifact is a combined unsigned Windows desktop/PostgreSQL/API trial bundle. It includes `Install-METRA-2027.cmd`, the Flutter desktop release output, the self-contained .NET API payload, and the PostgreSQL/bootstrap dependencies. It is suitable only for controlled technical evaluation by an administrator; it is not a signed end-user installer or production release. Do not weaken PowerShell execution policy to run it.

## Security and recovery

- No PostgreSQL cluster is stopped, upgraded, reused, or deleted.
- PostgreSQL uses port 55432 to isolate the trial.
- No firewall rule opens PostgreSQL to LAN or the internet.
- The installer never displays generated database/service passwords.
- A failed EDB installation is not automatically uninstalled; partial files are left for administrator review rather than destructively cleaned.
- Uninstalling METRA must not delete the PostgreSQL data directory or encrypted secrets automatically.
- The API vault reader and service-registration script passed the clean Windows CI end-to-end job on run `50657518188` against head `e11ffe4`. This proves the workflow on the disposable CI runner; acceptance on supported customer hardware remains separate. The bootstrap GUID remains intentionally unset until the approved first-administrator workflow creates a real active, authority-scoped account.

## Version and integrity source

EDB lists PostgreSQL 17.12 as a current Windows x64 installer version. Its documented installer supports unattended mode and option files; the installer arguments contain only the option-file path, not the generated passwords. The bootstrap downloads the matching .sha256 file at runtime and independently checks the Authenticode publisher before execution.


## Double-click Windows installer

The complete `metra-windows-trial-package` artifact preserves the repository-relative package tree. Extract the entire artifact to a new folder, then double-click `Install-METRA-2027.cmd`. It opens PowerShell, requests Windows administrator approval through UAC, waits for the installation result, and returns the actual exit code. Do not move the `scripts` or `database` folders out of the extracted package. The installer provisions the isolated PostgreSQL trial only; the first METRA administrator remains a separate approved provisioning step.


## Unified Windows desktop bundle

The Client CI workflow also assembles `metra-windows-desktop-postgresql-trial-unsigned`, which contains the Flutter Desktop Release output, the self-contained .NET 10 API service payload, PostgreSQL installer/bootstrap scripts, and the complete relative SQL/runtime-role dependencies. Extract the artifact as a whole and double-click `Install-METRA-2027.cmd`. Following successful PostgreSQL and API service setup, the launcher starts `app/mobile.exe`. First-administrator provisioning is still deliberately gated and is not included in this trial bundle.


## Phone deployment over USB

The unified Windows trial package now includes Start-METRA-Deployment-Manager.cmd and the Android 5+ local-trial debug APK.

1. Double-click Install-METRA-2027.cmd and approve the Windows UAC prompt. PostgreSQL and the .NET API stay on this computer.
2. The Deployment Manager opens after the desktop app starts. Connect one Android phone by USB.
3. On Android, enable Developer options and USB debugging, unlock the phone, and accept the ADB RSA authorization prompt.
4. In the manager, choose اكتشاف الهاتف, then تثبيت التطبيق وربطه بالكمبيوتر.
5. The helper checks http://127.0.0.1:5000/api/v1/health and the read-only /api/v1/setup/local/status endpoint. It requires PostgreSQL and the local schema to be ready, but accepts administrator_setup_required without creating an account or granting permissions. It verifies the APK against its CI-generated SHA-256 manifest, installs the API-21-compatible debug APK and runs adb reverse tcp:5000 tcp:5000. The Android app then reaches the PC API through the phone's own loopback address.

Security boundary:
- PostgreSQL remains bound to the computer's loopback interface; it is never exposed to the LAN.
- The .NET API remains bound to 127.0.0.1:5000; ADB reverse carries the USB connection to that loopback listener. No Windows firewall rule or public listener is created.
- The USB package is a local Debug APK with cleartext HTTP permitted only for this loopback trial. It is not a production-signed release APK.
- Disconnect the phone to end the USB tunnel. To remove the reverse mapping manually, run Deploy-MetraAndroidUsb.ps1 -RemoveReverse -Serial <device-serial>.
- The current first-administrator setup remains gated. Installing and launching the app does not create an account or grant permissions.

If ADB is not detected, install Android SDK Platform-Tools through Android Studio or add its platform-tools folder to the Windows PATH. The APK package identity, Android 5/API 21 minimum and SHA-256 are checked by the CI-generated sidecar manifest, so Android Build-Tools/aapt are not required on the user PC. The deployment manager does not silently download SDK tools or install OEM USB drivers.
