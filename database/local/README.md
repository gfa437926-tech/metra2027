# METRA local PostgreSQL baseline

This directory contains the standalone local schema for the Windows development environment. Docker is not required.

## Safety boundary

- All bootstrap and schema scripts are restricted to the loopback PostgreSQL server and the exact database name `metra_local`.
- No script drops, truncates, or resets an existing database.
- The baseline contains no production users, stations, observations, credentials, or imported legacy data.
- Never run these scripts against Supabase, NITC, a shared database, or the legacy INSERT database.
- Flutter and Angular must connect only to the METRA API. PostgreSQL credentials remain in the API process environment.
- Schema installation and smoke-test execution are explicit local administrator actions; repository commits do not execute SQL.

## Initialize a new local database

Run from the repository root in PowerShell. Review each command before execution.

```powershell
.\scripts\local-postgres\create-database.ps1 -WhatIf
.\scripts\local-postgres\create-database.ps1

psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\002_core_baseline.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\seeds\001_role_catalogue.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\004_seed_role_permissions.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\005_registration_workflow.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\007_station_catalogue_review.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\008_local_identity_schema.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\009_account_access_context.sql

psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\001_verify_metra_local_schema.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\003_verify_operational_baseline.sql
psql -h 127.0.0.1 -U postgres -d metra_local -v ON_ERROR_STOP=1 -f .\database\local\006_registration_review_smoke.sql

.\scripts\local-postgres\setup-runtime-role.ps1 -WhatIf
.\scripts\local-postgres\setup-runtime-role.ps1
```

The smoke test runs inside a transaction and rolls back its fixture records. The runtime role setup prompts for a local password; keep that password outside source control.

## API connection

Set the connection string only in the backend process environment:

```powershell
$env:METRA_POSTGRES_CONNECTION_STRING = "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=<LOCAL_SECRET>"
```

The API connection guard accepts loopback hosts only and requires database `metra_local`. Do not use the PostgreSQL superuser as the API login.

## Current implementation coverage

The following API services have PostgreSQL implementations registered on the migration branch:
- station catalogue read and transactional catalogue review;
- station permission predicates;
- observation draft/submission, review decision, and submitted queue;
- station audit read model.

Station assignment, registration, authority-access, and station-user directory also have local PostgreSQL service implementations registered in the API. Local credential/session storage, login, refresh rotation, logout, and account-state enforcement are wired into the API. First-administrator bootstrap and verified password recovery remain incomplete; readiness deliberately remains closed. The authenticated account access-context endpoint returns only active, approved, time-valid authority/station scopes and permission grants.

## SQL file order

- `000_create_metra_local.sql`: creates an empty database only.
- `002_core_baseline.sql`: core tables, constraints, audit immutability, station/authority permission predicates, and station audit read model.
- `004_seed_role_permissions.sql`: reviewed role-to-permission mappings only; does not grant a permission to a user.
- `005_registration_workflow.sql`: local registration, station assignment, and authority access workflow functions.
- `001_verify_metra_local_schema.sql` and `003_verify_operational_baseline.sql`: read-only schema checks.
- `006_registration_review_smoke.sql`: transactional registration workflow smoke test.
- `007_station_catalogue_review.sql`: authority-scoped station catalogue review transaction.
- `008_local_identity_schema.sql`: METRA credential, refresh-session, and append-only authentication audit storage (no accounts are provisioned).
- `009_account_access_context.sql`: server-only read model for the authenticated user's effective authority/station scopes; execution is restricted to `metra_local_api`.
