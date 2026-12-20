# METRA Windows one-click PostgreSQL trial installer

Date: 2026-12-20
Status: Windows trial bootstrap and API service passed the disposable clean-runner end-to-end job [50657518188](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518188) on PR #94 head `e11ffe4b0823bd83d8d09f7dc8ff1a2de405d0a7`. The run installed PostgreSQL, initialized a fresh local database, registered and started the restricted API service, checked local readiness, and confirmed an unrelated existing PostgreSQL service remained unchanged. The Client CI workflow [50657518105](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518105) also passed all jobs, including Windows desktop, Web/modern Android, iOS unsigned build, Flutter tests, and Android 5/API 21 emulator validation. The unified Windows bundle and native mobile artifacts are still unsigned/CI artifacts. First-administrator provisioning, production signing, customer-hardware acceptance, and full product functionality remain incomplete. This remains a controlled trial, not a final production release.

## User experience requirement

A user must be able to install and start the METRA desktop trial without opening PowerShell, Command Prompt, a terminal, or manually entering database configuration or passwords.

The supported path is a signed Windows installer with a graphical setup flow. The installer orchestrates an approved PostgreSQL installer and METRA components; it does not replace PostgreSQL with an embedded database.

## Current source implementation

The repository now contains a first executable Windows bootstrap slice under `scripts/windows-trial/`:

- `Install-MetraPostgresTrial.ps1` installs a pinned, verified, isolated PostgreSQL 17.12 x64 instance on loopback port 55432, with dedicated service identity and data directory. It refuses collisions rather than modifying an existing PostgreSQL installation.
- PostgreSQL superuser and Windows service-account passwords are stored in the installer-only `postgres-admin-secrets.dpapi` vault (DPAPI LocalMachine, version 1). The API service is never granted access to that file. A separate `metra-api-secrets.dpapi` vault (version 2) contains only the restricted `metra_local_api` password and local API signing/bootstrap secrets. The API service can read only this API vault.
- `Initialize-MetraTrialDatabase.ps1` refuses an existing `metra_local` database, applies the approved local SQL baseline/seeds/workflow files in a fixed order, provisions the restricted `metra_local_api` role, streams password-bearing SQL through psql standard input, and verifies schema and least-privilege properties.
- `Register-MetraApiTrialService.ps1` registers `METRA_API_TRIAL` under LocalService with a unique service SID, grants that SID read-only access only to `metra-api-secrets.dpapi` (not the installer-only administrator vault), and verifies loopback liveness. The main bootstrap calls it automatically when the API payload is present.
- `.github/workflows/windows-trial-installer-ci.yml` parses the PowerShell source, checks security invariants, runs API tests, publishes a self-contained Windows x64 API, and runs a disposable clean-Windows end-to-end job. Run `50655697378` passed the PostgreSQL installation, fresh database/schema initialization, restricted API-role setup, Windows API service registration, and local health/setup checks. This is CI acceptance evidence, not customer-hardware acceptance.
- `scripts/windows-trial/README.md` documents the scope and recovery boundaries.

The bootstrap intentionally does not apply Supabase-era migrations 003–029 or reset an existing database. The API registration step is conditional on the self-contained publish payload being packaged; a source-only run stops after database initialization.

## Remaining implementation gates

The API project includes .NET Windows Services hosting, local-mode Kestrel binding to `127.0.0.1:5000`, and a DPAPI vault loader that builds the loopback PostgreSQL connection in memory. A service-registration script applies a per-service SID ACL and checks the local liveness endpoint. These steps passed on the disposable Windows CI runner in run `50657518188`; they have not yet been accepted on customer hardware. The installer intentionally does not set `BootstrapUserId`: the local setup-status endpoint reports `canCreateAdministrator=false`, and no first-administrator policy has been approved for authority and station scope. Do not invent a global superadministrator, fake authority, or station assignment.

See `docs/deployment/WINDOWS-API-SERVICE-IMPLEMENTATION-GATE.md` for the inspected runtime requirements and safe implementation sequence.

## First-install flow target

1. User launches a signed graphical METRA setup executable and accepts the license and installation location.
2. Setup checks Windows version, architecture, disk space, elevation, and existing PostgreSQL services.
3. Setup installs a pinned, verified PostgreSQL distribution into a new isolated trial cluster, without modifying existing installations.
4. Setup creates the new trial database and restricted API role using the checked-in local baseline only.
5. After the first-administrator policy is approved, setup provisions a scoped account through a one-time bootstrap protocol. It must not bypass existing authorization rules.
6. Setup installs the .NET API Windows service using the per-service SID, loads the API-only DPAPI vault, and binds local trial traffic to loopback only. This source path is implemented but still requires clean-machine acceptance.
7. Setup installs the Flutter Windows desktop client, verifies database/schema/authentication/readiness, then launches the application.
8. On failure, setup provides a safe diagnostic. It never silently deletes or recreates a partially initialized database.
9. Uninstall preserves the trial database unless the user explicitly chooses a separate data-removal action.

## Security and data boundaries

- PostgreSQL is the only database engine. No SQLite fallback, shadow store, or Docker dependency.
- The local trial database is separate from production and institution-hosted databases.
- PostgreSQL and the local trial API remain loopback-only in the single-computer trial. Phone-to-PC access is a separate future stage requiring authenticated pairing, revocation, TLS validation, and a narrowly scoped private-network firewall rule.
- The .NET API remains the authority for authentication, authorization, validation, and operational workflows. Flutter never connects directly using a privileged PostgreSQL credential.
- The API runs under the LocalService account with a unique per-service SID and uses the PostgreSQL least-privilege role, never as PostgreSQL superuser.
- Secrets are generated cryptographically and never stored in source, ordinary config, logs, command-line arguments, or installer properties.
- Existing PostgreSQL clusters, production data, roles, passwords, grants, schemas, RLS, RPCs, and migrations are not modified without explicit approval.
- Uninstall must not silently delete trial data.

## Acceptance criteria

The installer is complete only after a clean supported Windows machine completes the entire first-install flow, including PostgreSQL service, fresh database/schema, least-privilege role, approved first administrator, API Windows service, Flutter desktop client, authenticated local readiness, and data-retention behavior. A parser-only CI pass is not an end-to-end acceptance test. Standard Windows UAC approval may be required.
