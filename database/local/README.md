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
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\seeds\001_role_catalogue.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\003_verify_operational_baseline.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\006_registration_review_smoke.sql
```

The core baseline and reviewed role seed are idempotent for repeatable local setup. They never drop, truncate, or reset tables. The permission seed contains only role mappings already present in repository migrations; it does not grant permissions to any user. No observation role mapping is seeded because the checked-in source does not define one. The 006 smoke script creates fixtures inside a transaction and rolls them all back; it is a CI verification, not sample application data. Review the SQL before applying it to any database.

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

The schema baseline is not by itself a completed backend. Direct Npgsql providers are now connected for the read-only station and station-user directories, station audit projection, observation draft/submission, review decision and submitted queue, registration role/status/submission persistence, two-stage station/system registration review, station assignment request/decision/revocation, and authority membership/permission-grant lifecycle and read models. Station catalogue review is now included in the local baseline through a scoped PostgreSQL decision function; its rolled-back smoke test verifies reviewer permission, stale-state conflict handling, append-only audit, and that approval does not activate the station operationally. Local authentication is still a single configured bootstrap identity, not a multi-user sign-up/login provider. Overall remote/production API readiness therefore remains closed.

The local token endpoint only authenticates the configured bootstrap identity. It does not create an account, membership, station assignment, permission grant, or operational record. Seed a real local identity/account through a reviewed local administration workflow before using protected workflows. The local station-catalogue review provider calls the reviewed PostgreSQL decision function; the local schema smoke now exercises its scoped permission check and audit behavior, while a clean Windows install E2E verifies the complete baseline and runtime-role readiness.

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
