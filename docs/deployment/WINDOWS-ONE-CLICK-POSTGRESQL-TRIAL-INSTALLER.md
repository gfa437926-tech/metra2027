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

## Current repository limitations discovered

- The existing Flutter CI workflow validates Web, Android, and unsigned iOS builds; it does not currently build a Windows desktop runner.
- The current deployment guide describes manual PowerShell environment variables and `dotnet run` for local PostgreSQL mode. This is developer setup, not the requested one-click installer.
- The API's local bootstrap currently expects an already active account GUID and a configured bootstrap password. It does not yet provide the secure first-install administrator provisioning described above.
- The current CI's PostgreSQL integration test provisions a disposable PostgreSQL role/database on the CI runner. This is not an end-user installer.
- No installer executable, Windows service package, bundled PostgreSQL distribution, or verified Windows end-to-end trial artifact is present in this branch.

## Scope and safety

This document defines the target user experience and implementation gates. It does not claim the installer exists. Do not add a SQLite dependency. Do not alter production database objects or existing local user clusters. Do not merge this draft without the user's explicit approval.
