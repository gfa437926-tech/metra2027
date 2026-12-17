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
