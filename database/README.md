# METRA 2027 database assets

This directory contains the reviewed SQL assets and contract checks for the METRA 2027 PostgreSQL data model.

## Target architecture

- The target database is standalone PostgreSQL, accessed only by the ASP.NET Core METRA API.
- Flutter and Angular clients must call the METRA API; they must never connect directly to PostgreSQL.
- Database credentials and privileged database roles must remain server-side.
- Authorization decisions must be enforced by the METRA API and PostgreSQL data-access layer, fail-closed.
- Supabase/PostgREST is a legacy implementation being replaced. These SQL files are migration inputs, not instructions to provision or modify a Supabase project.

## Safety boundary

- Do not apply migrations or seed scripts to any live, shared, production, or legacy database without a separately approved deployment plan.
- Do not run destructive SQL against any existing database.
- Preserve the existing account, station, authority, membership, assignment, permission-grant, registration-review, observation-submission, and audit semantics during conversion.
- Before removing any Supabase-specific SQL, first replace dependencies on `auth.users`, `auth.uid()`, `auth.jwt()`, PostgREST roles, and RLS policies with reviewed PostgreSQL-native identity and authorization structures.
- Never commit database passwords, signing keys, access tokens, or user credentials.

## Existing assets

- `migrations/003_station_permission_rpc.sql` through `migrations/029_include_scheduled_access_in_revocation_directory.sql`: station and authority authorization, registration, assignment, directory, and audit contracts.
- `seeds/001_role_catalogue.sql`: bilingual role catalogue. Only the weather observer role is self-requestable; elevated roles require an authorized approval workflow.
- `tests/`: SQL contract checks for authorization, registration, assignment, station directory, and audit behavior.
- `../supabase/migrations/`: legacy observation persistence and review SQL that must be translated into standalone PostgreSQL migrations before the legacy directory can be removed.

## Migration status

This repository is in the Supabase-removal migration. The SQL assets have not been applied to a live database. The legacy Supabase migrations remain in source control until their schemas, constraints, triggers, authorization checks, and transaction semantics have been reproduced and tested in the standalone PostgreSQL migration set.
