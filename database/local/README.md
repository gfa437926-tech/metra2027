# METRA local PostgreSQL baseline (Windows)

This is a local-only schema for the METRA API and Flutter trial. Install PostgreSQL directly on Windows; Docker is not required.

## Safety boundary

- Every schema script checks that the connected database is exactly `metra_local`.
- The schema has no dependency on Supabase's `auth.users`, PostgREST, or a remote database.
- Do not point these scripts at Supabase, NITC, the legacy INSERT database, or any remote host.
- The baseline creates structures only; it inserts no users, stations, authorities, observations, credentials, or production data.
- Run as a local PostgreSQL administrator. The API should use a dedicated non-superuser database role, never the postgres superuser. The runtime role is created by `scripts/local-postgres/setup-runtime-role.ps1`.
- The existing Supabase migrations 003–029 are NOT local baseline scripts. They depend on Supabase-era objects, private functions, roles, and auth schema and must not be applied to this local database.

## Create and initialize

From the repository root in PowerShell:

```powershell
.\scripts\local-postgres\create-database.ps1 -WhatIf
.\scripts\local-postgres\create-database.ps1
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\002_core_baseline.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\005_registration_workflow.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\seeds\001_role_catalogue.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\004_seed_role_permissions.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\001_verify_metra_local_schema.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\003_verify_operational_baseline.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\006_registration_review_smoke.sql
.\scripts\local-postgres\setup-runtime-role.ps1
.\scripts\local-postgres\verify-database.ps1
.\scripts\local-postgres\verify-local-trial.ps1 -BootstrapUserId <existing-active-user-uuid> -StationId <approved-station-uuid>
```

The order above mirrors the PostgreSQL CI smoke workflow: core baseline, registration workflow functions, role catalogue, reviewed role-permission mappings, schema verification, and a rolled-back registration smoke test. The core baseline and seeds are idempotent and never drop, truncate, or reset tables. The permission seed contains only role mappings already present in repository migrations; it does not grant permissions to any user. No observation role mapping is seeded because the checked-in source does not define one. The 006 smoke script creates fixtures inside a transaction and rolls them all back; it is verification, not sample application data. Review the SQL before applying it to any database.

## What the baseline contains

- Country and meteorological-authority catalogues.
- METRA account state and user profile projections; user IDs are opaque UUIDs supplied by the local API identity provider.
- Role catalogue and explicit role-to-permission mapping.
- Station catalogue and versioned coordinates.
- Authority memberships, station assignments, and individual permission grants with validity windows.
- Append-only station, authority-access, registration, and observation audit records.
- Two-stage registration request storage and operational observation storage.
- Fail-closed station, authority, and station-owner-authority permission predicates.

## Important implementation status

The schema baseline is not by itself a completed backend. Direct Npgsql providers are connected for the read-only station and station-user directories, station audit projection, observation draft/submission, review decision and submitted queue, registration role/status/submission persistence, two-stage station/system registration review, station assignment request/decision/revocation, and authority membership/permission-grant lifecycle and read models. Station catalogue review remains outstanding: the restricted runtime role currently has no narrowly scoped UPDATE grant for station approval status or INSERT grant for the station audit log. The API therefore keeps this workflow fail-closed rather than broadening database privileges or changing the schema without approval. Local authentication can issue a short-lived token for one configured bootstrap identity after confirming that the account is active; it does not provide multi-user sign-up/login, account provisioning, or permission management. Overall API readiness remains limited by these outstanding workflows and has not been accepted as a complete local operational backend.

The local token endpoint only authenticates the configured bootstrap identity. It does not create an account, membership, station assignment, permission grant, or operational record. Seed a real local identity/account and an approved station through a reviewed local administration workflow before using protected workflows. The read-only `verify-local-trial.ps1` preflight checks that the configured account is active and the selected non-demo station, its authority, and its country are active/approved; it also warns if current station coordinates are absent. It never creates or changes database data.

## Connection settings

Use loopback only and the exact database name:

```text
METRA_BACKEND_MODE=local
ConnectionStrings__MetraLocal=Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=<local-secret>
Authentication__Local__SigningKey=<random-secret-at-least-32-bytes>
Authentication__Local__BootstrapUserId=<existing-local-user-uuid>
Authentication__Local__BootstrapPassword=<unique-password-at-least-16-characters>
```

Keep secrets outside source control. The API rejects non-loopback hosts and any database other than `metra_local`.
