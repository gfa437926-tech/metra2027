# METRA Windows API service — implementation gate

Date: 2026-12-20
Status: design and source inspection; no Windows API service is installed or claimed operational.

## Verified current API behavior

The API project is an ASP.NET Core .NET 10 web application. It now references `Microsoft.Extensions.Hosting.WindowsServices` and calls `UseWindowsService()` on Windows, so it can participate in Service Control Manager hosting when installed in service context. This is hosting integration only: no Windows service is registered, installed, or claimed operational yet. In local backend mode, Kestrel is explicitly bound to IPv4 loopback `127.0.0.1:5000`; this prevents the local bootstrap API from listening on LAN interfaces. Phone access remains a separate pairing stage.

The local backend mode is selected only by `METRA_BACKEND_MODE=local`. In that mode:

- Supabase URL, service-role key, and authentication authority are cleared from effective configuration.
- Local PostgreSQL readiness accepts only a loopback host, database name `metra_local`, and a non-empty username/password.
- The API's local-mode middleware rejects non-loopback remote addresses. Local health/setup/authentication endpoints are also loopback-gated.
- Operational endpoints retain the authenticated-by-default fallback policy.
- Local authentication currently issues a short-lived token only for a preconfigured user ID and password, and then verifies that the account is already active in `metra_account_states`.
- The setup-status endpoint explicitly returns `canCreateAdministrator=false`. It does not provision accounts, roles, authority memberships, station assignments, or permissions.
- In this trial branch, the backend mode defaults to `local`; only an explicit `METRA_BACKEND_MODE=supabase` selects the Supabase provider. Unknown mode values fail closed by clearing Supabase URL/key and authentication-authority configuration. Hosted deployments must set their intended provider mode explicitly rather than relying on an implicit default.

These behaviors are visible in `backend/Metra.Api/Program.cs`, `Security/BackendModeConfiguration.cs`, `Infrastructure/LocalPostgresReadiness.cs`, `Features/Auth/LocalAuthenticationEndpoints.cs`, and `Features/Auth/LocalSetupStatusEndpoints.cs`.

## Blocking configuration gap

The PostgreSQL bootstrap now writes two DPAPI LocalMachine vaults: `postgres-admin-secrets.dpapi` (version 1) holds the PostgreSQL superuser and Windows service-account passwords for the elevated installer/bootstrap process only; `metra-api-secrets.dpapi` (version 2) holds the restricted runtime-role password and local API signing/bootstrap secrets. `WindowsTrialSecretConfiguration` reads only the API vault into in-memory configuration. The API service SID is granted read access only to that API vault and never to the installer-only administrator vault. The API loader has validation tests for vault version, target database, password presence, and key lengths. In particular, the API also requires:

- `METRA_BACKEND_MODE=local`
- `ConnectionStrings:MetraLocal` or `METRA_POSTGRES_CONNECTION_STRING`, with loopback host, database `metra_local`, username `metra_local_api`, and the matching runtime password
- `Authentication:Local:SigningKey` (at least 32 UTF-8 bytes)
- `Authentication:Local:BootstrapPassword` (16–256 characters)
- `Authentication:Local:BootstrapUserId` (a non-empty GUID for an already-active account)

The current bootstrap still does not create the bootstrap account or determine its authority/station scope, and intentionally does not populate `Authentication:Local:BootstrapUserId`. Generating a GUID or assigning a broad role would not create a valid authorized METRA identity and is prohibited. Therefore local token issuance remains disabled until an approved bootstrap workflow creates/activates the scoped account and supplies its real GUID.

## Required implementation sequence

1. Define and approve the first-administrator identity and authorization policy. It must explicitly decide whether the initial administrator belongs to a named meteorological authority, which station scope applies, and which permissions are granted. No global superadministrator is inferred from the role catalogue.
2. Implement a one-time bootstrap protocol that is bound to the local machine, requires an elevated installer action, is rate-limited, is replay-resistant, and writes account + authority membership + scoped grants transactionally using existing reviewed server-side rules. It must not bypass the API's authorization model.
3. Generate an independent API signing key and one-time activation secret with a cryptographically secure RNG. Store them in the protected vault; never put them in appsettings, command-line arguments, logs, or installer properties. Store only a password hash in the account system.
4. The registration script now creates `METRA_API_TRIAL` under `NT AUTHORITY\\LocalService`, enables its unique per-service SID, and grants that SID read/execute access to the API payload plus read-only access to the DPAPI vault. Verify the service account token and ACLs on a clean Windows machine; keep PostgreSQL superuser secrets inaccessible to the API service.
5. The API now loads the DPAPI vault at Windows local-mode startup, validates the vault version/target/secret lengths, constructs the Npgsql connection string in memory, and does not populate a bootstrap user ID. The registration script sets only the local backend mode and vault path as per-service environment values. Confirm DPAPI decryption under the service SID and ensure startup fails closed if the vault is missing, inaccessible, undecryptable, or invalid. Do not log connection strings or secret values.
6. The API source now binds local-mode Kestrel to `127.0.0.1:5000` and retains request-level loopback checks. Verify this in an actual Windows service acceptance test. Do not create a LAN firewall exception in this stage. Phone-to-PC access is a separate stage requiring authenticated pairing, revocation, TLS certificate validation, and a narrowly scoped private-network firewall rule.
7. Add tests for service identity/secret access, DPAPI failure, missing and malformed configuration, loopback-only binding, startup failure, and clean uninstall/data retention.
8. Package the Flutter Windows desktop client only after its build and API integration are verified. A successful API service install alone is not a complete user-facing application.

## Explicit non-goals for this stage

- No database engine other than PostgreSQL.
- No Docker or SQLite fallback.
- No changes to an existing PostgreSQL cluster, production database, schema, RLS, RPC, migration, grants, or user data.
- No automatic deletion of a trial database on failure or uninstall.
- No LAN exposure or phone pairing yet.
- No invented API endpoint, system-wide administrator role, fake authority, or fake station.
- No claim of a working installer until a clean Windows machine completes the full acceptance test.

## Acceptance criteria

The stage is complete only when a clean supported Windows machine can install PostgreSQL and the METRA trial database, provision an explicitly approved first administrator, register and start the API Windows service, pass authenticated local health/readiness checks, and launch the packaged Flutter desktop client without manual terminal commands. The user may still need to approve the standard Windows UAC prompt.
