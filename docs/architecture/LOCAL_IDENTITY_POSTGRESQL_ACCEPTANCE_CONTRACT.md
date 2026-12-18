# Local identity and PostgreSQL integration contract

Date: 2026-12-18
Base: `integration/flutter-local-postgresql-2026-12-16`
Status: implementation plan / release gate; no runtime behavior is changed by this document.

## 1. Current contract observed in the canonical Flutter client

Source: `flutter-app/lib/core/auth/metra_local_auth_service.dart`.

| Operation | Request | Expected result / behavior |
|---|---|---|
| Login | `POST /api/v1/auth/login`, JSON `email`, `password` | HTTP 200 JSON containing non-empty `access_token`, `refresh_token`, `user_id` |
| Refresh | `POST /api/v1/auth/refresh`, JSON `refreshToken` | HTTP 200 JSON containing rotated `access_token`, `refresh_token` |
| Logout | `POST /api/v1/auth/logout`, bearer access token, JSON `refreshToken` | Server revokes refresh session; client clears local credentials even if offline |
| Restore | Reads secure tokens; refreshes expiring access token; requires JWT `sub` | If no stable subject is available, client clears session and fails closed |

The Flutter client inspects JWT expiry and subject only for session lifecycle. The API must make every authorization decision server-side.

## 2. Current API mismatch

Source: `backend/Metra.Api/Program.cs` on the base branch.

- Authentication is registered with `JwtBearer` and `MetraJwtBearerConfiguration` using Supabase authority/audience.
- The registered operational interfaces are predominantly Supabase implementations.
- `MapLocalAuthenticationEndpoints()` is not registered.
- `MetraOps` currently switches only selected equipment-fault, support-incident and manual-archive adapters to Npgsql; it is not a complete local operational provider set.
- When `MetraOps` is absent, manual archive uses an in-memory ledger. This is not durable persistence and must not be represented as a completed local database mode.

Therefore the canonical Flutter local-auth contract and the current API startup are not an end-to-end local PostgreSQL deployment.

## 3. Required single-mode architecture

Implement one explicit backend mode, selected at startup and validated as a complete configuration:

- `Supabase` mode: existing Supabase JWT validation and Supabase operational providers.
- `LocalPostgreSql` mode: METRA-owned identity/JWT validation and PostgreSQL providers for every enabled operational feature.

Do not mix local-issued access tokens with Supabase-only protected services. Do not silently fall back from LocalPostgreSql to Supabase or in-memory persistence. If any required provider is absent, startup/readiness must fail closed with a non-secret diagnostic.

The mode selector must not be allowed to target an arbitrary host. Local trial configuration must validate the approved loopback host and the explicitly named `metra_local` database. Production/NITC deployment configuration is a separate reviewed profile, not a permissive override.

## 4. Identity lifecycle requirements

1. One-time first-administrator bootstrap, disabled after successful use; no hard-coded shared bootstrap password.
2. Account creation/provisioning with explicit account state and audit event.
3. Password hashing with a modern, parameterized password KDF and constant-time verification.
4. Login with normalized identifier, generic credential failure, rate limiting/lockout, and audit event.
5. JWT issuer, audience, signing key rotation policy, subject and expiry claims defined once and shared by issuer and validator.
6. Refresh tokens stored only as hashes; atomic rotation; concurrent refresh behavior defined; replay of a consumed/revoked token revokes the affected session family.
7. Logout revokes the presented refresh session; local client still clears its secure store when offline.
8. Account disable/suspend/revoke invalidates refresh sessions and is checked by protected API authorization where required.
9. Recovery is administrator-assisted until a verified out-of-band delivery mechanism exists; never expose whether an account exists.
10. No role claim from the Flutter client grants access. Server permission grants, account membership, station assignment, authority scope and active-state checks remain authoritative.

## 5. Minimum API and persistence acceptance tests

Run only against a disposable CI PostgreSQL database initially.

- Bootstrap succeeds once and cannot be replayed.
- Login success and generic invalid-credential response.
- Pending, disabled, suspended and revoked accounts are rejected.
- Lockout/rate-limit threshold and expiry.
- Password hashes are not stored or logged in plaintext.
- Refresh rotation succeeds; old token replay is rejected.
- Concurrent refresh attempts have deterministic safe behavior.
- Logout revokes refresh token and session.
- Signing-key/configuration absence keeps readiness closed.
- JWT issuer/audience/signature/expiry/subject validation.
- Authorization checks enforce active account, membership, role mapping, individual grant and station/authority scope.
- Writes persist and can be read back through the API.
- Every required operational feature has a PostgreSQL provider; no in-memory or Supabase fallback in local-only mode.

## 6. Minimum Flutter acceptance tests

- Login sends the exact request shape and parses the exact response shape.
- Missing/empty token or user ID clears any partial local session.
- Restore requires a valid subject and handles expired/invalid refresh safely.
- Simultaneous unauthorized requests share one refresh operation.
- Refresh failure clears credentials and returns the user to signed-out state.
- Logout clears secure storage even when the API is unreachable.
- No client-side role or JWT claim is treated as proof of permission.

## 7. Release gates

A release candidate is not complete until all gates pass on the same commit:

1. Backend build and unit tests.
2. Disposable PostgreSQL schema setup and integration tests.
3. Flutter analyze and tests.
4. API + Flutter authenticated end-to-end tests against PostgreSQL.
5. Role-by-role route/screen/permission matrix verification.
6. Persistence checks for observation submit/review/resubmit, station directory/assignments, authority membership/grants, audit events, CLIMATOL and other enabled modules.
7. Android release build, signing verification, install/launch smoke test, and SHA-256 artifact record.

A successful Debug APK build alone is a build-pipeline result, not proof of end-to-end readiness or a production release.

## 8. Safety and scope

- This branch is isolated from the canonical integration branch.
- No merge or cherry-pick is authorized by this plan.
- Do not apply migrations to Supabase, NITC, legacy projects, or any operator database.
- Use disposable CI PostgreSQL first. Access to the operator's local `metra_local` requires explicit confirmation.
- Preserve fail-closed authorization and existing production data.
- This document does not claim that the implementation or release gates have passed.


## 9. Existing test coverage discovered on the canonical branch

The canonical branch already contains useful tests; the release blocker is not an absence of all authentication tests.

### Flutter client tests present

File: `flutter-app/test/metra_local_auth_service_test.dart`.

The current suite covers:
- successful sign-in, token storage and normalized email;
- failed login does not create a local session;
- expired access token refresh and token replacement;
- concurrent refresh calls share one network rotation;
- API client retries once after a 401 using the refreshed token;
- restore fails closed when the JWT has no subject;
- local sign-out clears credentials when the API is unavailable.

These tests validate client-side session mechanics against mocked HTTP responses. They do not prove that the canonical API actually serves the routes or that a token is accepted by the protected API.

### API security tests present

File: `backend/Metra.Api.Tests/Security/ApiAuthenticationTests.cs`.

The current suite covers:
- health endpoint anonymous access;
- readiness anonymous access and fail-closed behavior when dependencies are absent;
- readiness failure when the Supabase probe fails or station-audit dependency is missing;
- readiness success when the configured station-catalogue probe succeeds;
- protected station and authority endpoints reject missing or malformed bearer tokens;
- bounded timeout configuration for selected Supabase HTTP clients.

These tests describe the current Supabase-authenticated API. They do not test local JWT issuer/audience/signature validation, local login/refresh/logout routes, PostgreSQL identity persistence, refresh replay, or the Flutter-to-API contract.

### Test additions still required

Add a dedicated local-auth integration suite in the same API branch as `flutter-app/`, using a disposable PostgreSQL service in CI. It must assert both the positive path and fail-closed behavior for missing configuration. Then add a single authenticated API-to-database scenario that signs in through the Flutter contract, calls a protected operational route, persists an observation or other authorized record, reads it back, and verifies the server-enforced permission/scope decision.

No tests were executed while preparing this inventory; the file contents were inspected from GitHub only.

## 10. Legacy local-auth implementation audit (source-level, not runtime validation)

The divergent branch `migration/remove-supabase-postgresql` contains a reusable implementation, but it is not a drop-in patch for the canonical branch.

### Exact source inventory

- `backend/Metra.Api/Features/Users/LocalAuthenticationEndpoints.cs`: login, refresh rotation, logout, PBKDF2 password verification, hashed opaque refresh tokens, account-state checks, lockout and audit writes. It returns the Flutter-compatible snake_case token fields, including `user_id`.
- `backend/Metra.Api/Infrastructure/LocalJwtValidationOptions.cs`: local issuer `metra-local`, audience default `metra-api`, server-only signing key and minimum 32-byte secret validation.
- `backend/Metra.Api/Infrastructure/LocalPasswordHasher.cs`: PBKDF2-SHA256 with 310,000 iterations, 16-byte salt and fixed-time comparison.
- `backend/Metra.Api/Infrastructure/LocalPostgresConnectionOptions.cs`: loopback-only host and database-name guard for `metra_local`.
- `database/local/008_local_identity_schema.sql`: credentials, refresh sessions and append-only authentication audit tables. The script explicitly refuses to run outside `metra_local`.
- `backend/Metra.Api.Tests/Security/LocalAuthenticationPostgresIntegrationTests.cs`: HTTP integration tests for login, refresh rotation/replay, logout, lockout and non-active accounts. It requires `METRA_TEST_POSTGRES_CONNECTION`.

### Why this cannot be copied alone

1. The legacy `Program.cs` switches a broad set of operational interfaces to legacy `LocalPostgres*` implementations and changes the JWT validator. Copying only the auth endpoint would issue `metra-local` JWTs that the canonical Supabase JWT configuration does not validate.
2. The endpoint depends on the legacy account-state schema and configuration options. The identity schema file creates credential/session/audit tables only; it does not create/provision the first administrator or complete password recovery.
3. The legacy integration tests insert account-state and credential rows directly with SQL. They therefore do not verify the missing administrator bootstrap/provisioning workflow.
4. The legacy startup deliberately keeps `LocalIdentityLifecycleReady = false`; its readiness endpoint remains HTTP 503 until the complete identity lifecycle and operational dependencies are ready.
5. The legacy endpoint's presence does not prove all canonical operational providers, authorization mappings, or Flutter authenticated workflows are PostgreSQL-backed.

### Porting decision

Treat these files as reference material only. Port and adapt them in one reviewed feature change that also introduces the selected backend-mode boundary, a matching JWT issuer/validator, all required service registrations, schema/bootstrap/recovery design, and disposable-PostgreSQL tests. Keep local readiness false until all those checks pass. Do not copy legacy migrations into any operator database.
