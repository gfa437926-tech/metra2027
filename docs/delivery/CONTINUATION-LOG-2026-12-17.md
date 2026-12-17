# METRA 2027 — Continuation and Release Blockers
Date: 2026-12-17
Target branch: integration/flutter-local-postgresql-2026-12-16
Scope: Flutter Android delivery; Angular excluded from this delivery gate.

## Verified repository facts

1. The canonical Flutter client on this branch is under `flutter-app/`.
2. `flutter-app/lib/core/auth/metra_local_auth_service.dart` (blob `1b09bc29c42e57045fbab96c75a0dcf5baf9d2e2`) calls:
   - `POST /api/v1/auth/login` with email and password;
   - `POST /api/v1/auth/refresh` with refreshToken;
   - `POST /api/v1/auth/logout` with refreshToken and bearer access token.
   It requires `access_token`, `refresh_token`, and `user_id` in the login response.
3. `backend/Metra.Api/Program.cs` on the target branch (blob `59f50db0ff791f6e1e3e3474543046695639625f`) configures Supabase JWT authentication and does not register the local-auth endpoints or local PostgreSQL providers. Therefore the Flutter local-auth contract is not served by this API branch.
4. A separate branch, `feature/local-postgres-operational-baseline`, contains a local-mode API and operational Npgsql providers, but it is not a safe drop-in replacement:
   - it is heavily diverged from the target branch;
   - its only local authentication endpoint is `POST /api/v1/auth/local/token`;
   - that endpoint accepts one configured bootstrap password and returns a short-lived access token only;
   - it does not implement the Flutter client's email/password login, refresh-token rotation, or logout contract;
   - its local setup documentation explicitly says local authentication is not a multi-user sign-up/login provider and API readiness remains closed until the missing lifecycle is completed.
5. The `feature/local-postgres-operational-baseline` branch's `Program.cs` does register local endpoints and local providers, but this does not resolve the incompatible authentication contract above.
6. The branch comparison reports substantial divergence (903 commits behind the target branch for the operational-baseline branch). No merge, cherry-pick, or database change was performed.

## Release gate status

- Flutter package/analyze/test and Android Debug APK were green in CI run `49937632044` (commit `5639791bcacdd51957335c4b9c481f478f563913`). This proves build/test pipeline success only; it does not prove a working end-to-end backend.
- No current-turn build or test was run.
- No live PostgreSQL connection or authenticated API-to-database integration test was available in this repository inspection.
- No database migration, production database write, branch merge, or secret change was performed.
- The previously produced APK remains a Debug/test artifact, not a signed production release.

## Required implementation before final release

1. Define and implement one local identity lifecycle compatible with Flutter: account provisioning, password storage/verification, login, refresh rotation/replay protection, logout/revocation, account-state checks, and recovery/first-admin bootstrap.
2. Register that implementation in the same API branch that contains canonical `flutter-app/`; do not copy the divergent branch wholesale.
3. Align DTOs and endpoint paths with the Flutter contract, then add API integration tests for login, refresh, replay, logout, disabled accounts, lockout, and missing configuration.
4. Run the local PostgreSQL schema and runtime-role verification only against the explicitly named local `metra_local` database after operator confirmation; do not target Supabase/NITC/legacy databases.
5. Verify each Flutter role and workflow against server-enforced grants and station/authority scope, then run authenticated end-to-end tests through persistence.
6. Build and verify a signed Android release only after all release gates pass.

## Safety decision

Do not mark METRA 2027 complete or label the Debug APK final until the above contract and end-to-end gates pass. Keep authorization fail-closed and preserve the existing database/branch approval boundaries.

## Follow-up inspection: legacy local-auth implementation

A deeper inspection of `migration/remove-supabase-postgresql` found an implementation at `backend/Metra.Api/Features/Users/LocalAuthenticationEndpoints.cs` (blob `ad60e852f7a9eb2f5ba316dac67f52e96d2c83db`) with:
- email/password login returning snake_case `access_token`, `refresh_token`, and `user_id`;
- PostgreSQL-backed refresh-token rotation and replay rejection;
- authenticated logout;
- PBKDF2 password hashing, bounded login lockout, and authentication audit events;
- a PostgreSQL integration test suite for login, refresh rotation/replay, logout, lockout, and inactive accounts.

This is a useful implementation reference, but it is not ready to transplant as a standalone patch:
- its API startup and local PostgreSQL operational services are on a heavily diverged branch;
- its own `docs/LOCAL_IDENTITY_LIFECYCLE.md` explicitly marks first-administrator provisioning, recovery, and full operational end-to-end verification incomplete;
- its integration test requires a disposable CI PostgreSQL database and must not be pointed at the operator's existing database;
- enabling only the local login routes in the current Supabase-backed API would create a mixed authentication/authorization mode that has not been validated.

Decision: do not cherry-pick or partially enable the legacy local-auth implementation. Porting must be a coordinated, tested migration of identity, JWT validation, operational service providers, database contract, and Flutter client, with readiness remaining fail-closed until the complete suite passes.


## Follow-up inspection: current branch inventory (2026-12-18)

The branch inventory was searched again for local/auth work. It returned the following relevant branches:
- `feature/local-postgres-auth-provider`
- `feature/local-postgres-operational-baseline`
- `feature/local-postgresql-development`
- `integration/local-postgres-backend-2026-12-16`
- `integration/flutter-local-postgresql-2026-12-16`

No open repository issue matching the local identity / PostgreSQL integration blocker was returned by the issue search.

The canonical integration branch was re-read:
- `backend/Metra.Api/Program.cs` still configures Supabase JWT and Supabase-backed operational services; it does not map `LocalAuthenticationEndpoints`.
- `flutter-app/lib/core/auth/metra_local_auth_service.dart` still calls the local email/password + refresh/logout routes.
- The legacy local-auth endpoint implementation is still present only on `migration/remove-supabase-postgresql` in the inspected refs, not in the canonical integration branch.

No source code was changed in this follow-up because the missing piece is not a safe isolated line-level fix: it is a coordinated identity/provider migration. Adding a route alias or copying the endpoint alone would leave the token issuer/validator and operational authorization providers inconsistent. No branch was merged, no database was changed, and no APK was rebuilt in this follow-up.
