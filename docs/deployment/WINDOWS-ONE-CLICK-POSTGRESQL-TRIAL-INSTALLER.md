# METRA Windows one-click PostgreSQL trial installer

Date: 2026-12-20
Status: staged source implementation. PostgreSQL installation/database bootstrap source exists; API Windows Service hosting integration and local loopback binding are now in source, but service registration/installation, DPAPI vault loading by the API, first-administrator provisioning, Flutter desktop packaging, and clean-machine end-to-end acceptance remain incomplete.

## User experience requirement

A user must be able to install and start the METRA desktop trial without opening PowerShell, Command Prompt, a terminal, or manually entering database configuration or passwords.

The supported path is a signed Windows installer with a graphical setup flow. The installer orchestrates an approved PostgreSQL installer and METRA components; it does not replace PostgreSQL with an embedded database.

## Current source implementation

The repository now contains a first executable Windows bootstrap slice under `scripts/windows-trial/`:

- `Install-MetraPostgresTrial.ps1` installs a pinned, verified, isolated PostgreSQL 17.12 x64 instance on loopback port 55432, with dedicated service identity and data directory. It refuses collisions rather than modifying an existing PostgreSQL installation.
- Generated PostgreSQL superuser, Windows service, and restricted API-role secrets are stored in a DPAPI LocalMachine-protected vault under `%ProgramData%\METRA\Trial`.
- `Initialize-MetraTrialDatabase.ps1` refuses an existing `metra_local` database, applies the approved local SQL baseline/seeds/workflow files in a fixed order, provisions the restricted `metra_local_api` role, streams password-bearing SQL through psql standard input, and verifies schema and least-privilege properties.
- `.github/workflows/windows-trial-installer-ci.yml` parses the PowerShell source and checks security invariants. It is source validation only; it does not install PostgreSQL or prove a clean-machine installation.
- `scripts/windows-trial/README.md` documents the scope and recovery boundaries.

The bootstrap intentionally does not apply Supabase-era migrations 003–029, does not reset an existing database, and does not register or install the API service.

## Remaining implementation gates

The API project now includes the .NET Windows Services hosting integration and binds local-mode Kestrel to `127.0.0.1:5000`. It is not yet registered/installed as a Windows service. The API source now loads the version-2 DPAPI vault in Windows local mode and builds its loopback PostgreSQL connection string in memory; actual service-identity vault access still needs the service registration/ACL acceptance test. The API's local mode also requires a signing key, a bootstrap password, and the GUID of an already-active account. The current setup-status endpoint reports `canCreateAdministrator=false`; there is no approved first-administrator policy for global, authority, and station scope. Do not invent a global superadministrator, fake authority, or station assignment.

See `docs/deployment/WINDOWS-API-SERVICE-IMPLEMENTATION-GATE.md` for the inspected runtime requirements and safe implementation sequence.

## First-install flow target

1. User launches a signed graphical METRA setup executable and accepts the license and installation location.
2. Setup checks Windows version, architecture, disk space, elevation, and existing PostgreSQL services.
3. Setup installs a pinned, verified PostgreSQL distribution into a new isolated trial cluster, without modifying existing installations.
4. Setup creates the new trial database and restricted API role using the checked-in local baseline only.
5. After the first-administrator policy is approved, setup provisions a scoped account through a one-time bootstrap protocol. It must not bypass existing authorization rules.
6. Setup installs the .NET API Windows service, loads secrets from DPAPI under a dedicated service identity, and binds local trial traffic to loopback only.
7. Setup installs the Flutter Windows desktop client, verifies database/schema/authentication/readiness, then launches the application.
8. On failure, setup provides a safe diagnostic. It never silently deletes or recreates a partially initialized database.
9. Uninstall preserves the trial database unless the user explicitly chooses a separate data-removal action.

## Security and data boundaries

- PostgreSQL is the only database engine. No SQLite fallback, shadow store, or Docker dependency.
- The local trial database is separate from production and institution-hosted databases.
- PostgreSQL and the local trial API remain loopback-only in the single-computer trial. Phone-to-PC access is a separate future stage requiring authenticated pairing, revocation, TLS validation, and a narrowly scoped private-network firewall rule.
- The .NET API remains the authority for authentication, authorization, validation, and operational workflows. Flutter never connects directly using a privileged PostgreSQL credential.
- The API runs under a dedicated OS service identity and PostgreSQL least-privilege role, never as PostgreSQL superuser.
- Secrets are generated cryptographically and never stored in source, ordinary config, logs, command-line arguments, or installer properties.
- Existing PostgreSQL clusters, production data, roles, passwords, grants, schemas, RLS, RPCs, and migrations are not modified without explicit approval.
- Uninstall must not silently delete trial data.

## Acceptance criteria

The installer is complete only after a clean supported Windows machine completes the entire first-install flow, including PostgreSQL service, fresh database/schema, least-privilege role, approved first administrator, API Windows service, Flutter desktop client, authenticated local readiness, and data-retention behavior. A parser-only CI pass is not an end-to-end acceptance test. Standard Windows UAC approval may be required.
