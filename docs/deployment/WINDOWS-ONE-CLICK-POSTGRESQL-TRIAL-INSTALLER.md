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


## METRA Connection Manager (independent deployment selection)

The connection manager is a separate, versioned component/configuration layer. It selects the API endpoint and deployment profile; it is not a second database engine, a database proxy, or a way for Flutter to connect directly to PostgreSQL.

### Responsibilities

- Keep the Flutter client independent of the physical PostgreSQL host. Flutter talks only to the configured HTTPS API.
- Support named deployment profiles such as `This computer (local trial)`, `Private network server`, and `Institution hosted`.
- Store the active API base URL and non-secret profile metadata in a versioned configuration. Store credentials/tokens only in OS-protected storage and never in the profile JSON.
- Validate endpoint scheme, hostname, certificate trust, API health/version compatibility, and authentication readiness before switching.
- Require an authenticated administrator action to change a deployed endpoint. Do not allow a remote server to silently redirect the client to another host.
- Keep local and institution profiles separate. Switching profiles must not copy, merge, migrate, or delete PostgreSQL data.
- Provide a clear connection status and a safe recovery path when the selected endpoint is unavailable. Fail closed rather than silently switching to another database.
- Permit endpoint changes through configuration/update without rebuilding or reinstalling the Flutter app, provided the new server implements the same supported API contract and version compatibility.
- Preserve audit identity and permissions on the server. A client-side profile selection must never grant authority.

### Phone-to-Windows trial network mode

For the first real phone acceptance test, PostgreSQL and the .NET API run on the Windows computer, while the Android app connects over a trusted private network.

- PostgreSQL remains bound to loopback on Windows. Do not expose TCP 5432 to the LAN or internet.
- The API may listen on a selected private LAN interface only after an explicit administrator action in the Windows connection manager.
- The Windows firewall rule must be limited to the chosen private network profile and required API port; never create a public-network rule.
- Require HTTPS with a certificate trusted by the phone. Do not use cleartext HTTP for LAN traffic; the existing Android loopback-only debug exception is not a LAN transport policy.
- Pair the phone with the Windows trial through a short-lived, one-time pairing code or QR payload. The pairing secret must expire, be single-use, and be bound to the intended trial server.
- Do not put database passwords, PostgreSQL superuser credentials, or API signing keys in the QR code, Android app, or phone configuration.
- Revoke paired devices from the Windows administrator interface. Record pairing and revocation events in the server audit trail.
- Verify that the API enforces account, station, role, and operation permissions exactly as in desktop mode.
- Provide a visible warning that the Windows computer must remain powered on and the API service running while the phone uses the local trial.

### Acceptance tests for the connection manager

- [ ] Switch between two test API endpoints without reinstalling the client.
- [ ] Reject invalid schemes, untrusted certificates, incompatible API versions, and malformed endpoints.
- [ ] Confirm profile switching does not move or alter database contents.
- [ ] Confirm an unavailable endpoint does not trigger an automatic fallback.
- [ ] Pair and revoke an Android test device using expiring one-time credentials.
- [ ] Confirm the Windows firewall exposes only the API port on a private profile and never PostgreSQL 5432.
- [ ] Confirm LAN traffic is HTTPS and no reusable secret is present in QR data, logs, or client files.
- [ ] Confirm server-side authorization and audit behavior is unchanged after profile switching.

## Required implementation gates

- [ ] Confirm Flutter Windows desktop platform support and add the Windows runner intentionally; do not overwrite existing project content.
- [ ] Pin and verify PostgreSQL distribution, checksum/signature, license, and unattended install contract.
- [ ] Implement a safe installer state machine with rollback boundaries and resumable provisioning.
- [ ] Implement dedicated Windows service identity and secure secret storage.
- [ ] Implement isolated trial-cluster initialization and versioned schema provisioning without touching existing databases.
- [ ] Implement one-time administrator bootstrap, forced credential rotation, and recovery.
- [ ] Implement API service installation, loopback binding, startup ordering, health/readiness checks, and graceful shutdown.
- [ ] Add tests for interrupted install, existing PostgreSQL detection, wrong cluster target, permission failures, secret leakage, restart, backup/restore, and uninstall retention.
- [ ] Build and sign the installer; validate on clean Windows 10/11 x64 virtual machines.
- [ ] Record a real end-to-end acceptance run before calling the desktop trial ready.

## Current repository capabilities and limitations discovered

### Already present
- `.github/workflows/client-ci.yml` contains a `windows-desktop` job. It generates the Flutter Windows runner on a Windows GitHub runner, builds an unsigned Release desktop output, and uploads a smoke artifact. This is CI build validation, not a user installer or a tested desktop release.
- `scripts/local-postgres/create-database.ps1` can create an empty `metra_local` database after a PostgreSQL server is already installed and reachable. It deliberately refuses non-loopback hosts and does not overwrite an existing database.
- `scripts/local-postgres/setup-runtime-role.ps1` defines grants for the existing local API role, but currently prompts interactively for its password via `psql \\password`; it is not a non-interactive secure provisioning component and must not be called by a GUI installer as-is.
- `scripts/local-postgres/verify-database.ps1` verifies the local baseline and operational schema against an already configured PostgreSQL server.
- The backend has a read-only local setup status endpoint. It reports that administrator setup is required, but explicitly returns `canCreateAdministrator: false`.

### Still missing for the requested one-click experience
- The current Flutter deployment guide describes manual PowerShell environment variables and `dotnet run` for local PostgreSQL mode. This is developer setup, not the requested installer.
- The API's local authentication flow expects an already active account GUID and a configured bootstrap password. It only issues a short-lived token; it does not create the first administrator, activate an account, or grant permissions.
- The database creation script creates an empty database; the role script assumes the expected schema objects already exist. These scripts do not constitute a complete first-run schema provisioning sequence.
- There is no installer executable/GUI, PostgreSQL Windows installation/bootstrap orchestration, Windows API service package, protected secret provisioning, or verified Windows end-to-end acceptance run.
- CI's PostgreSQL integration tests create disposable PostgreSQL roles/databases on the CI runner. They are not an end-user installer.
- No installable Windows package or APK is present or claimed by this milestone.

## Scope and safety

This document defines the target user experience and implementation gates. It does not claim the installer exists. Do not add a SQLite dependency. Do not alter production database objects or existing local user clusters. Do not merge this draft without the user's explicit approval.
