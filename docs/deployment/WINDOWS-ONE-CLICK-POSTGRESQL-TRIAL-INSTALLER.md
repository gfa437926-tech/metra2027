# METRA Windows one-click PostgreSQL trial installer

Date: 2026-12-20
Status: implementation specification; installer and runtime are not yet implemented.

## User experience requirement

A user must be able to install and start the METRA desktop trial without opening PowerShell, Command Prompt, a terminal, or manually entering database configuration or passwords.

The supported path is a signed Windows installer with a graphical setup flow. The installer orchestrates an approved PostgreSQL installer and METRA components; it does not replace PostgreSQL with an embedded database.

## First-install flow

1. User launches the METRA setup executable and accepts the license and installation location.
2. Setup checks Windows version, architecture, free disk space, elevation, and whether a compatible PostgreSQL service already exists.
3. Setup installs a pinned, verified PostgreSQL Windows distribution unattended when no compatible local instance is selected. It must not overwrite or reconfigure an unrelated PostgreSQL installation.
4. Setup initializes a new isolated trial cluster/database named `metra_local` (or a collision-safe trial-specific name), with a dedicated least-privilege runtime role. The PostgreSQL superuser credential is generated randomly and never shown to or requested from the user.
5. Setup generates independent cryptographically random secrets for the METRA API signing key and local database runtime role. Secrets are not placed in command-line arguments, logs, installer properties, source code, or plaintext config files.
6. A provisioning helper applies only the versioned, approved METRA trial database setup against this new trial database. It must not target production or an existing user database.
7. Setup installs the .NET API and Windows service host, configures loopback-only binding, and stores secrets using Windows DPAPI or an equivalent OS-protected secret store with access limited to the service identity.
8. Setup provisions the first local METRA administrator through a dedicated bootstrap flow. A high-entropy one-time password is generated automatically and shown once in the graphical completion screen, with copy/print/save guidance. The user does not type or invent it. The password is stored only as a server-side password hash and never logged or persisted in plaintext. The account must be forced to change it at first sign-in or use an equivalent one-time activation flow.
9. Setup starts PostgreSQL and the API service, waits for readiness, and runs health/schema/authentication checks. It opens the METRA desktop client only after all required checks pass.
10. On failure, setup shows a readable diagnostic and safe recovery action. It must not silently delete or recreate a partially initialized database.

## Security and data boundaries

- PostgreSQL is the only database engine. No SQLite fallback or shadow store.
- The local trial database is separate from production and institution-hosted databases.
- PostgreSQL listens only on loopback for this single-computer trial. Do not expose port 5432 to LAN/public networks.
- The .NET API remains the authority for authentication, authorization, validation, and operational workflows. Flutter code must not connect directly using a privileged PostgreSQL credential.
- Use a separate operating-system service identity and PostgreSQL runtime role with least privilege; never run the API as PostgreSQL superuser.
- Generate secrets with a cryptographically secure random generator. Do not derive secrets from usernames, machine names, timestamps, or predictable values.
- Do not place passwords or signing keys in Git, telemetry, crash dumps, command-line arguments, or ordinary logs.
- Detect existing PostgreSQL services and provide a GUI choice between a separately configured existing instance and a new isolated trial instance. Never modify existing clusters, roles, passwords, grants, schemas, RLS, RPCs, or migrations without explicit approval.
- Provide GUI backup/export and documented restore. Uninstall must not silently delete the user's trial database; offer an explicit data-retention choice.

## Windows components to package

- METRA Flutter Windows desktop client, after confirming Windows desktop support and build configuration.
- METRA .NET API published for Windows x64 (self-contained or with a verified .NET 10 runtime prerequisite).
- PostgreSQL Windows installer/distribution pinned to a reviewed version, with checksum/signature verification and license notices.
- A small signed provisioning/service-management helper. It must validate paths, arguments, database target identity, and installer state; avoid shell string concatenation and use safe process APIs.
- Graphical setup and diagnostics UI.

## PostgreSQL Windows installer integration research

The official PostgreSQL Windows download page identifies the EDB installer as the standard interactive installer and notes that the binary ZIP is available for applications that want to bundle PostgreSQL as part of another installer. EDB documents unattended Windows installation and an option-file mechanism. Its documented installer parameters include installation/data directories, port, service account/name, superuser account/password, and unattended UI mode.

Implementation implications:
- The METRA installer can present one graphical progress flow while orchestrating the PostgreSQL installer in unattended mode; the user should not have to open a terminal.
- The installer must request Windows elevation through the normal UAC consent prompt. The user may need to approve administrator access; this is an OS security boundary and cannot be silently bypassed.
- Never pass the generated PostgreSQL superuser or service-account password as a literal process command-line argument. Use a narrowly ACL-protected temporary option file or a reviewed alternative, ensure it is not included in diagnostic logs/crash reports, and securely remove it after provisioning. Confirm the exact option-file behavior against the pinned PostgreSQL installer build before release.
- Download only from the official EDB/PostgreSQL distribution channel, pin an exact installer build, validate its Authenticode signature and independently pinned SHA-256 before execution, and record license notices.
- Do not use package-manager defaults that install a known/default password. The installer must supply a fresh generated secret.
- EDB documentation says Windows installation requires administrator privileges and describes the superuser/service-account password behavior. The setup must therefore be explicit about UAC elevation and service-account identity.

Reference documentation:
- https://www.postgresql.org/download/windows/
- https://www.enterprisedb.com/docs/supported-open-source/postgresql/installing/windows
- https://www.enterprisedb.com/docs/supported-open-source/postgresql/installing/command_line_parameters/

These references establish installer capabilities, not that METRA has implemented or tested this integration.

## Confirmed EDB installer interface (Windows x64)

The current EDB PostgreSQL installer documentation confirms these relevant options:
- `--mode unattended` for no-input installation.
- `--optionfile <full-path>` for installer configuration supplied from a file.
- `--disable-components` to omit optional components such as pgAdmin and StackBuilder; the target setup should retain only the PostgreSQL server and command-line tools required for provisioning/health checks.
- `--prefix`, `--datadir`, `--serverport`, `--servicename`, `--serviceaccount`, `--superaccount`, and `--superpassword` to control installation and initial cluster configuration.
- `--unattendedmodeui none` to suppress the vendor installer's own dialogs while METRA displays its own progress UI.

Implementation constraints:
- All of these options are invoked internally by the METRA installer; the user never types commands.
- Supply secret values through a tightly ACL-restricted, short-lived option file, not process arguments. EDB documents an option-file mechanism, but the exact parameter parsing, secret-file handling, and cleanup must be integration-tested against the exact pinned installer build.
- The option file must be created in a protected temporary directory with access only for the elevated installer process and SYSTEM/Administrators as required. Do not log its contents. Remove it immediately after the EDB process exits, including failure paths.
- Verify both installer exit status and actual Windows service state, data-directory ownership/ACLs, and PostgreSQL readiness. EDB notes that a zero exit code alone may not cover every failure scenario.
- Use a dedicated METRA service name and dedicated data directory; do not run an in-place upgrade or reuse an existing cluster. Detect collisions and stop safely.
- Exclude pgAdmin and StackBuilder from the normal end-user setup to keep the install smaller and avoid unnecessary components. Keep command-line tools available internally; the user does not need to use them.

The official EDB download page currently lists PostgreSQL 18.7 for Windows x64 and displays a checksum column. The exact downloadable build filename and SHA-256 must be captured from the live official download page and pinned together in the installer release manifest; this document intentionally does not invent a build suffix or checksum.

Official references:
- EDB Windows installer options: https://www.enterprisedb.com/docs/supported-open-source/postgresql/installing/command_line_parameters/
- EDB Windows installation and administrator requirement: https://www.enterprisedb.com/docs/supported-open-source/postgresql/installing/windows
- Official EDB Windows download and checksum listing: https://www.enterprisedb.com/downloads/postgres-postgresql-downloads


## METRA Connection Manager (existing read-only service and remaining scope)

The repository already contains two separately deployable .NET 10 services:
- `backend/Metra.ConnectionManager`: lists pre-provisioned target aliases, validates a PostgreSQL connection from the manager host, and requests a read-only validation probe from the API-host agent.
- `backend/Metra.ApiHostAgent`: validates the database connection already configured on the API host.

These are real executable project slices, not merely a proposal. They are deliberately read-only today. They do **not** apply a target, change the active METRA API connection, create/rotate secrets, run migrations, perform cutover/rollback, or provision a Windows service. Their README files describe direct .NET deployment under an operating-system service manager. The current manager uses protected process environment variables for token/connection-string references; a production installer still needs OS-protected secret provisioning and service ACLs.

### Existing security behavior
- Target IDs and connection-string environment-variable names come from trusted server configuration. Clients cannot submit arbitrary hosts or connection strings.
- Administrative endpoints require a bearer token of at least 32 characters.
- Non-loopback PostgreSQL targets require `SSL Mode=VerifyFull`.
- Responses suppress connection strings, usernames, hostnames, and raw provider errors.
- The API-host agent probes the API host's already-configured database and does not change it.

### Remaining Connection Manager implementation
- Add a durable, authenticated operator identity and role/approval model; the current shared bearer token is not a complete institutional admin identity system.
- Integrate Windows DPAPI or an approved host secret manager instead of relying on manually provisioned process environment variables.
- Add a narrowly scoped deployment adapter that can apply only approved secret references and restart the API; never expose arbitrary shell execution.
- Implement staged target selection, explicit approval, audit records, health verification, and rollback to the last known-good API configuration. No cutover is currently implemented.
- Keep the active API origin stable for Flutter when only the PostgreSQL host changes. The Flutter client must never receive database credentials.
- Package and supervise the manager and API-host agent as Windows services for the desktop trial, with restricted local administrative access.

### Phone-to-Windows trial network mode (not yet implemented)
For the first real phone acceptance test, PostgreSQL and the .NET API should run on Windows while Android connects over a trusted private network.

- PostgreSQL stays bound to loopback on Windows; never expose TCP 5432 to LAN or internet.
- Only the API may listen on a selected private LAN interface after explicit administrator action.
- Restrict the Windows firewall rule to the selected private network profile and API port; never create a public-network rule.
- Require HTTPS with a certificate trusted by the phone. The Android loopback-only debug HTTP exception is not a LAN transport policy.
- Add short-lived, single-use device pairing and revocation before accepting phone connections.
- Never put database passwords, PostgreSQL superuser credentials, or API signing keys in QR data, the Android app, or phone configuration.
- Display that the Windows computer must remain powered on and the API service running.
- Verify server-side account, station, role, and operation permissions and audit behavior remain unchanged.

### Acceptance tests still required
- [ ] Switch between approved API/database deployment profiles without reinstalling Flutter, only after implementing and approving the deployment adapter.
- [ ] Reject invalid schemes, untrusted certificates, incompatible API versions, and malformed endpoints.
- [ ] Confirm profile changes do not copy, merge, migrate, or delete database contents.
- [ ] Confirm an unavailable endpoint never triggers automatic fallback.
- [ ] Pair and revoke an Android test device using expiring one-time credentials.
- [ ] Confirm Windows firewall exposes only the API port on a private profile and never PostgreSQL 5432.
- [ ] Confirm LAN traffic is HTTPS and no reusable secret is present in QR data, logs, or client files.
- [ ] Confirm server-side authorization and audit behavior is unchanged after a connection change.

## Implemented first Windows bootstrap slice (PostgreSQL only)

Added `scripts/windows-trial/Install-MetraPostgresTrial.ps1`, `scripts/windows-trial/Initialize-MetraTrialDatabase.ps1`, and Windows CI syntax/security checks.

This source currently:
- Pins EDB PostgreSQL 17.12 x64 and its reviewed SHA-256, then requires the live EDB `.sha256` endpoint to match that pin before downloading/running the installer.
- Requires a valid EnterpriseDB Corporation Authenticode signature.
- Refuses existing PostgreSQL Windows services/installation registry entries, occupied trial port, existing target data paths, or an existing dedicated service account. It never stops, upgrades, reuses, or deletes an existing cluster.
- Installs a new instance using a dedicated service name/account, data directory, and loopback port 55432. It does not add a firewall rule or expose PostgreSQL to LAN.
- Generates independent superuser, Windows service-account, and restricted API-role passwords and places the EDB credentials only in a short-lived ACL-restricted option file, never process command-line arguments.
- Stores recovery secrets encrypted with Windows DPAPI LocalMachine and restrictive ACLs before invoking EDB, so an interrupted install does not strand a partially created cluster with unknown credentials.
- After PostgreSQL readiness, refuses an existing `metra_local` database, creates the fresh database, applies only the local core baseline, schema verification, reviewed role catalogue and permission seeds, and local registration workflow. It does not apply Supabase-era migrations 003–029.
- Reuses the reviewed runtime-role grants but streams the generated password-bearing SQL to `psql` standard input; it does not write that password to a temporary SQL file or command-line argument. It verifies the local operational baseline and that `metra_local_api` is a non-superuser login without database/role creation privileges.
- Writes a non-secret state manifest that records database/schema/runtime-role completion only after successful verification.

This is an implementation slice, not the completed METRA installer. It does not yet host the .NET API as a Windows service, provision the first administrator, or install the Flutter desktop app. It is not yet a signed end-user package and has not been executed on a clean Windows acceptance machine. The workflow parses the PowerShell source and checks safety invariants; it deliberately does not install PostgreSQL in CI.

## Required implementation gates

- [ ] Confirm Flutter Windows desktop platform support and add the Windows runner intentionally; do not overwrite existing project content.
- [ ] Pin and verify PostgreSQL distribution, checksum/signature, license, and unattended install contract.
- [ ] Implement a safe installer state machine with rollback boundaries and resumable provisioning.
- [x] Generate a dedicated PostgreSQL Windows service identity and protect PostgreSQL/runtime-role secrets with DPAPI; API service identity and API secret access remain outstanding.
- [x] Implement isolated trial-cluster initialization and local-only schema provisioning without touching existing databases (PowerShell source added; clean-Windows execution and acceptance still pending).
- [ ] Implement one-time administrator bootstrap, forced credential rotation, and recovery.
- [ ] Implement API service installation, loopback binding, startup ordering, health/readiness checks, and graceful shutdown.
- [ ] Add tests for interrupted install, existing PostgreSQL detection, wrong cluster target, permission failures, secret leakage, restart, backup/restore, and uninstall retention.
- [ ] Build and sign the installer; validate on clean Windows 10/11 x64 virtual machines.
- [ ] Record a real end-to-end acceptance run before calling the desktop trial ready.

## Current repository capabilities and limitations discovered

### Already present
- `.github/workflows/client-ci.yml` contains a `windows-desktop` job. It generates the Flutter Windows runner on a Windows GitHub runner, builds an unsigned Release desktop output, and uploads a smoke artifact. This is CI build validation, not a user installer or a tested desktop release.
- `scripts/local-postgres/create-database.ps1` can create an empty `metra_local` database after a PostgreSQL server is already installed and reachable. It deliberately refuses non-loopback hosts and does not overwrite an existing database.
- `scripts/local-postgres/setup-runtime-role.ps1` defines the reviewed local API grants but still prompts interactively via `psql \\password`. The Windows trial initializer reuses only its reviewed grant SQL and streams a generated password through stdin; the developer script itself remains unchanged.
- `scripts/local-postgres/verify-database.ps1` verifies the local baseline and operational schema against an already configured PostgreSQL server.
- The backend has a read-only local setup status endpoint. It reports that administrator setup is required, but explicitly returns `canCreateAdministrator: false`.

### Still missing for the requested one-click experience
- The current Flutter deployment guide describes manual PowerShell environment variables and `dotnet run` for local PostgreSQL mode. This is developer setup, not the requested installer.
- The API's local authentication flow expects an already active account GUID and a configured bootstrap password. It only issues a short-lived token; it does not create the first administrator, activate an account, or grant permissions.
- The database creation script creates an empty database; the role script assumes the expected schema objects already exist. These scripts do not constitute a complete first-run schema provisioning sequence.
- A PowerShell source bootstrap now performs the first PostgreSQL-only installation stage, but there is still no signed installer executable/GUI package. The source has not yet been executed on a clean Windows acceptance machine.
- The bootstrap protects PostgreSQL installation secrets with DPAPI, but there is no Windows API service package or service-account ACL integration for the API's own connection/authentication secrets.
- Added `scripts/windows-trial/Initialize-MetraTrialDatabase.ps1`, invoked automatically after the isolated PostgreSQL service is ready. It refuses an existing `metra_local` database, applies the local-only baseline and reviewed seeds/workflow SQL, provisions the `metra_local_api` login from a DPAPI-protected generated secret, and verifies the operational baseline and least-privilege role flags. It deliberately does not apply Supabase-era migrations 003–029.
- The first administrator bootstrap is still absent. The current local authentication flow requires an existing active account and does not assign roles, memberships, station assignments, or permissions.
- CI's PostgreSQL integration tests create disposable PostgreSQL roles/databases on the CI runner. They are not an end-user installer.
- No installable Windows package or ready-to-install APK is present or claimed by this milestone.

## Scope and safety

This document defines the target user experience and implementation gates. It records a first PostgreSQL bootstrap source slice, not a complete or signed end-user installer. Do not add a SQLite dependency. Do not alter production database objects or existing local user clusters. Do not merge this draft without the user's explicit approval.
