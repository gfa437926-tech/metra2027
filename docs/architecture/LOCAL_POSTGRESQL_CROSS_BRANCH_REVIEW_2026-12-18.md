# Cross-branch PostgreSQL migration review — 2026-12-18

## Decision

Do not merge or cherry-pick `migration/remove-supabase-postgresql` wholesale into
`integration/flutter-local-postgresql-2026-12-16` or the isolated port branch.

GitHub compare reports the migration branch as diverged from the canonical Flutter
branch (266 commits ahead and 910 behind, merge base
`8094da69ac5e9ee210ec08532e49eebc1ba4e3fb`). The isolated port branch was
initially identical to the canonical Flutter branch; its only subsequent change
is the port-status documentation commit.

The migration branch contains a broad backend/database implementation, but it
also changes legacy Flutter path `mobile/metra_mobile/`, not canonical
`flutter-app/`. Its roadmap is dated 2026-11-11 and describes a different
baseline. Wholesale integration risks reverting or mixing unrelated application
work.

## Useful assets identified on the migration branch

- Npgsql-backed services for station authorization, station directory, station
  assignment, authority access, station user directory, station audit,
  registration submission/review, station catalogue review, and observation
  submission/review/queue.
- Local JWT configuration, PBKDF2 password hashing, login/refresh/logout routes,
  account access-context endpoint.
- Local schema scripts `002_core_baseline.sql` through `009_account_access_context.sql`.
- Disposable PostgreSQL CI service and integration tests for authentication and
  account access context.
- Service replacement map and local setup documentation.

These assets are candidates for selective porting only after API DTO/interface
compatibility is checked against the canonical branch.

## Mandatory gates before any SQL is applied to the Android database

The migration branch's README describes a full schema bootstrap sequence. That
sequence is NOT approved for the phone database. The current phone database is
a verified installation/backup test database containing only
`public.installation_test`; it does not yet contain the METRA authorization,
station, registration, observation, or identity schema.

Before any schema work:
1. Compare every DDL object and dependency with canonical API SQL contracts.
2. Inspect all scripts for DROP/CASCADE, destructive changes, role/grant changes,
   extensions, ownership assumptions and version compatibility.
3. Reconcile PostgreSQL 17 CI assumptions with PostgreSQL 18.7 on Android.
4. Define the least-privilege runtime role. The migration schema grants
   `metra_local_api` privileges conditionally, while the phone currently has
   `metra_app`; do not silently broaden `metra_app`.
5. Verify account-state and first-administrator provisioning, password recovery,
   refresh revocation and audit semantics.
6. Execute the ordered schema only in a disposable CI database first and retain
   a restore/reconciliation report.
7. Obtain explicit user approval before applying any schema, migration, seed,
   role, grant or account-provisioning change to the phone database.

## Backend/API integration gates

- Canonical Flutter expects `/api/v1/auth/login`, `/refresh`, and `/logout`
  with the expected token response contract.
- Port JWT issuance and JWT bearer validation together. Verify issuer, audience,
  signing key, subject, session identifier and revocation behavior.
- Verify all canonical API service interfaces and route DTOs before replacing DI
  registrations.
- Preserve fail-closed readiness. The migration branch explicitly sets
  `LocalIdentityLifecycleReady = false`; do not flip it until account
  provisioning/recovery and all dependencies are implemented and tested.
- Existing integration tests require disposable PostgreSQL and must never point
  at the phone or a shared/production database.

## Next safe implementation sequence

1. Generate a canonical-vs-migration interface/route/DTO inventory.
2. Port only shared service implementations whose interfaces and SQL contracts
   match exactly; adapt differences in isolated commits.
3. Port local authentication as one coherent unit (options, hasher, endpoints,
   JWT validator, schema, role grants, tests).
4. Add PostgreSQL 18 CI coverage in addition to existing PostgreSQL 17 coverage
   before claiming Android compatibility.
5. Add end-to-end API tests and Flutter contract tests for login, refresh, logout,
   active/inactive accounts, station scope, permission denial and data workflows.
6. Keep phone DB unchanged until all prior gates pass and explicit approval is
   obtained.

## Verified non-actions

No SQL, seed, migration, grant, role, account, or data changes were applied to
the Android phone database. No changes were made to Supabase, NITC, or the legacy
database. No branches were merged, rebased, force-updated, or cherry-picked.
No APK or E2E completion is claimed.
