# METRA Windows PostgreSQL trial bootstrap (stage 1)

This is the first executable Windows setup slice. It installs a new, isolated PostgreSQL 17.12 x64 instance without Docker and without modifying any existing PostgreSQL installation.

## What it does

- Requires 64-bit Windows and administrator approval (UAC).
- Refuses to proceed if it detects an existing PostgreSQL service or installation registration, an occupied trial port, an existing METRA target directory, or an existing metra_pg_svc local account.
- Downloads the pinned EDB PostgreSQL 17.12 installer and its publisher-hosted .sha256 file over HTTPS.
- Pins the reviewed installer SHA-256 to 23BC416A9FEE380F0D9BA1969647E374B43C4F37CE8AE5762F2EA59350F49FBC and requires the live EDB checksum endpoint to match that pin.
- Verifies the downloaded file against the EDB SHA-256 value and requires a valid Authenticode signature whose signer is EnterpriseDB Corporation.
- Installs only the PostgreSQL server and command-line tools. It disables pgAdmin and StackBuilder.
- Uses a dedicated service name, service account, data directory, and loopback-only port 55432.
- Generates independent random PostgreSQL-superuser, Windows-service, and restricted API-role passwords, plus a local API signing key and bootstrap secret. They are never placed in process command-line arguments.
- Uses a short-lived ACL-restricted EDB option file, then deletes the temporary installer and option file.
- Stores generated secrets encrypted in a version-2 Windows DPAPI (LocalMachine) vault under %ProgramData%\METRA\Trial, with a restrictive ACL. The API signing key and bootstrap secret are protected in the vault, not appsettings.
- Writes a non-secret installation manifest. Database/schema/runtime-role flags are marked complete only after verification; API installation and first-administrator provisioning remain incomplete.

## Database initialization stage

`Initialize-MetraTrialDatabase.ps1` is called automatically by the PostgreSQL bootstrap after the isolated service accepts connections. It refuses to continue if `metra_local` already exists, applies the checked-in local SQL files in a fixed order, creates the restricted `metra_local_api` login, assigns its generated password from the protected secret vault by streaming the password-bearing SQL through the `psql` process standard input (not a file or process argument), and runs the repository's operational schema verification. It intentionally does not apply `database/migrations/003-029`: those are Supabase-era migrations and are not part of the local baseline. It also does not run the transactional smoke fixture as persistent data.

## What it does not do yet

The PostgreSQL and database bootstrap stages now create `metra_local`, apply the local schema and reviewed local seeds/workflow SQL, provision the restricted API role, and verify the baseline. The API source now loads the version-2 DPAPI vault in Windows local mode and can run under Windows Service hosting with loopback-only Kestrel binding. The service is not yet registered/installed, the service identity does not yet have a tested vault ACL, the first administrator is not provisioned, and the Flutter desktop client is not packaged. This must not be described as the complete METRA installer.

This is deliberate. The current local authentication implementation only accepts one preconfigured bootstrap identity and requires that identity to already exist as an active account. The read-only setup status endpoint currently reports canCreateAdministrator=false. The repository's current runtime-role script also assumes the full schema already exists and prompts interactively for the role password. The new installer path extracts only the reviewed grant SQL from that script and replaces its interactive `\\password` prompt with a generated password streamed to `psql` standard input; the password is not written to a temporary SQL file or process arguments. The older developer script remains interactive; it has not been changed. The installer refuses an existing `metra_local` database and does not apply the Supabase-era migrations.

## Launching

The script is intended to be packaged into a signed graphical installer. It is not yet a signed end-user executable. Do not weaken PowerShell execution policy to run it. Until the signed package exists, this source is for review and CI syntax validation only.

## Security and recovery

- No PostgreSQL cluster is stopped, upgraded, reused, or deleted.
- PostgreSQL uses port 55432 to isolate the trial.
- No firewall rule opens PostgreSQL to LAN or the internet.
- The installer never displays generated database/service passwords.
- A failed EDB installation is not automatically uninstalled; partial files are left for administrator review rather than destructively cleaned.
- Uninstalling METRA must not delete the PostgreSQL data directory or encrypted secrets automatically.
- The API vault reader is implemented, but actual service use still requires service registration under the selected dedicated identity, a narrowly scoped read ACL for that identity, and a clean Windows service-start acceptance test. The bootstrap GUID remains intentionally unset until the approved first-administrator workflow creates a real active, authority-scoped account.

## Version and integrity source

EDB lists PostgreSQL 17.12 as a current Windows x64 installer version. Its documented installer supports unattended mode and option files; the installer arguments contain only the option-file path, not the generated passwords. The bootstrap downloads the matching .sha256 file at runtime and independently checks the Authenticode publisher before execution.
