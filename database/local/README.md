# Local PostgreSQL bootstrap (Windows)

This folder provides a guarded way to create the **empty** local database named
metra_local on PostgreSQL installed directly on Windows. Docker is not required.

## Important: database creation is not schema completion

The repository currently has incremental Supabase migrations 003–029, but no
reviewed initial baseline schema. Those migrations assume tables and columns
that are not defined by a complete baseline in this repository. They are not
safe or sufficient to initialize a fresh PostgreSQL database.

These files deliberately do not invent missing tables or apply Supabase
migrations to a local database. The script creates only the empty database.
The API local-readiness endpoint can confirm connectivity; it does not prove
that operational tables, workflows, or permissions are ready.

## Create the database

1. Install PostgreSQL for Windows and ensure its bin directory (containing
   psql.exe) is on PATH.
2. Start the PostgreSQL Windows service.
3. Open PowerShell in the repository root.
4. Run:

   powershell
   .\scripts\local-postgres\create-database.ps1 -WhatIf
   .\scripts\local-postgres\create-database.ps1

The script accepts only loopback hosts, creates exactly metra_local, never
drops/resets/overwrites an existing database, and stops if the database
already exists or the server cannot be verified. PostgreSQL credentials are
entered through normal local authentication; do not put passwords on the
command line or in this repository.

## Current limitation / next required backend work

This is a safe database-creation foundation, **not a completed METRA schema**.
Before the local app can perform real operational work, a reviewed initial
schema must be derived from the complete API/domain contracts and all
referenced SQL migrations, followed by local PostgreSQL implementations for
the operational providers. The current local API foundation only verifies
connectivity and issues a restricted bootstrap identity; operational services
remain fail-closed.

Do not run migrations 003–029 directly against this empty database. Do not
point this script at Supabase, the legacy INSERT project, NITC, or any remote
PostgreSQL host. No credentials or real user data belong in Git.

## Verify the minimum authorization schema contract

After the approved baseline schema and authorization function have been installed,
run this read-only check:

```powershell
.\scripts\local-postgres\verify-database.ps1
```

It checks the minimum tables/columns consumed by local account readiness and
station-scoped authorization, including the station permission function. It
fails with the missing contract items rather than silently accepting a partial
schema. Passing this check does **not** certify observation, registration,
assignment, audit, authority-access, or other operational workflows.
