# METRA 2027 — Supabase Removal Migration

## Status

This is a migration record for branch `migration/remove-supabase-postgresql`.
It does **not** claim that Supabase has been removed. The branch currently starts
from the audited baseline commit and this document records the blockers that must
be resolved before dependencies or migrations can be deleted.

## Target architecture

- Flutter and Angular communicate only with the METRA ASP.NET Core API.
- The API owns authentication, token issuance/validation, account-state checks,
  authorization, audit events, and all database access.
- PostgreSQL is accessed server-side through Npgsql. Neither a mobile binary nor
  a browser bundle receives a PostgreSQL connection string or privileged key.
- Local development and NITC deployment select a server-side connection string
  through protected environment/secret configuration.
- Authorization remains fail-closed. A missing actor, inactive account, missing
  station scope, or failed permission lookup denies the operation.

## Baseline findings (repository inspection)

### Flutter

- `mobile/metra_mobile/pubspec.yaml` declares `supabase_flutter`.
- `lib/main.dart` initializes `Supabase` and gates startup on Supabase settings.
- `lib/core/auth/metra_auth.dart` uses Supabase Auth for login, current user,
  password reset, sign-out, access-token retrieval, and persisted session storage.
- `MetraApiClient` receives its bearer token from the Supabase session.
- Removing the package before a METRA API authentication provider exists would
  remove the only implemented login/session provider and break authenticated API calls.

### Angular

- `angular-app/package.json` declares `@supabase/supabase-js`.
- `src/app/core/supabase/` contains the browser auth service, guard, and runtime
  configuration.
- `MetraSessionService`, login, registration, and API services depend on that
  auth service for identity and bearer tokens.
- The observation API already targets METRA API routes, but obtains its bearer
  token from Supabase. Replace the identity provider first; do not weaken guards.

### ASP.NET Core API

- `Program.cs` configures JWT validation with a Supabase authority/audience.
- All principal service interfaces are registered to Supabase-backed
  implementations. Readiness probes a Supabase-backed station directory.
- The API project file currently has no Npgsql package reference.
- No METRA-owned login/token issuance or refresh implementation was identified
  in the inspected `Program.cs`.
- Therefore changing only JWT authority settings would not implement a replacement
  identity system, and changing service registrations without matching PostgreSQL
  implementations would break operational endpoints.

### Database and migration assets

- `database/migrations/003_station_permission_rpc.sql` through
  `029_include_scheduled_access_in_revocation_directory.sql` contain the
  existing station/authority/registration permission and workflow history.
- `database/seeds/001_role_catalogue.sql` and the database contract verification
  scripts are part of the current authorization contract.
- `supabase/migrations/` contains five additional operational-observation
  submission/review migrations.
- These SQL assets must be translated and verified as PostgreSQL migrations
  before Supabase-specific migration tooling or SQL is removed. Do not run any
  migration against an existing database as part of this repository change.

### Legacy root web assets

- The repository root also contains legacy HTML/JavaScript assets and
  `supabase-config.js`. They are separate from the Angular app.
- Do not delete these files solely by filename: first trace their script imports,
  data writes, and operational use, then either migrate or explicitly retire them.

## Required implementation sequence

1. Inventory every Supabase reference, dependency, secret/configuration name,
   CI/deployment variable, service implementation, and SQL/RPC contract.
2. Define METRA-owned authentication contracts from existing account and
   registration workflows. Preserve account activation, station assignment,
   authority scope, revocation, and audit semantics.
3. Implement server-side password hashing and verification, token issuance,
   token validation, refresh/revocation, and account-state enforcement. Keep
   secrets server-side and add tests before switching clients.
4. Implement Npgsql-backed repositories/services for every current service
   interface, preserving request/response and authorization behavior.
5. Translate and test all existing SQL/RPC behavior as ordered PostgreSQL
   migrations. Compare outputs and deny paths against the current contract tests.
6. Switch Flutter and Angular to the METRA API authentication contract; remove
   Supabase packages only after both clients compile and their auth tests pass.
7. Update CI, deployment, local setup, documentation, and legacy web assets.
8. Run repository-wide reference scans, Flutter/Angular/.NET builds and tests,
   PostgreSQL migration tests, and end-to-end authorization tests.
9. Only after the above gates pass, delete Supabase-specific files and migration
   tooling. Keep this work on the migration branch; do not merge to `main`
   without explicit approval.

## Acceptance gates

- No Supabase SDK, URL, key, authority, PostgREST, RPC, or deployment dependency
  remains in active source/configuration/workflows.
- All API data access uses server-side PostgreSQL/Npgsql.
- No DB credential or privileged token is embedded in Flutter or Angular output.
- Login, refresh, logout, inactive-account rejection, permission denial,
  station scoping, observation submission/review, registration review, assignment,
  revocation, and audit tests pass.
- Local PostgreSQL and NITC server deployments use the same METRA API contract.
- No existing database is modified during code migration without separate approval.
