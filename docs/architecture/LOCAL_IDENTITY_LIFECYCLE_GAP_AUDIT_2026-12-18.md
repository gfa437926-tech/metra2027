# METRA Local Identity Lifecycle Gap Audit — 2026-12-18

## Scope and method

Static cross-layer review of the local-PostgreSQL reference branch `migration/remove-supabase-postgresql` against the canonical Flutter branch `integration/flutter-local-postgresql-2026-12-16`. Reviewed the local authentication endpoints, API composition/readiness, identity SQL, PostgreSQL-backed authentication and access-context tests, Flutter authentication service/gate, registration UI, password-recovery/update widgets, and local database README.

This is a source inspection only. No source code, SQL, database, account, secret, CI workflow, or deployment was changed or executed by this audit.

## Executive result

**Local identity is not ready for a standalone METRA installation.** The reference branch implements password login, refresh-token rotation, and authenticated logout, with PostgreSQL-backed tests for those paths. It does not implement account provisioning, first-administrator bootstrap, email verification, password-recovery request/consume, password change, or administrative credential/session revocation. The API explicitly sets `LocalIdentityLifecycleReady = false`, so readiness remains closed.

The canonical Flutter client has a working local login/refresh/logout adapter and secure token storage, but its active login screen explicitly reports that local password recovery is disabled. The password-recovery and password-update widgets are callback-driven presentation components, not proof of a connected recovery workflow. The local API has no corresponding recovery or password-update endpoints.

## Verified implementation

### API endpoints present on the reference branch

| Endpoint | Authentication | Observed behavior |
|---|---|---|
| `POST /api/v1/auth/login` | Anonymous | Normalizes email, verifies PBKDF2-SHA256 hash, requires enabled credential and `account_state = active`, creates access and refresh tokens, writes audit event. |
| `POST /api/v1/auth/refresh` | Anonymous | Validates refresh-token digest and account state, rotates refresh token transactionally, rejects replay and revokes all active sessions for the identity. |
| `POST /api/v1/auth/logout` | Authenticated | Revokes the matching refresh session for the authenticated subject and writes an audit event. |

No local endpoints were found for identity creation, first-admin bootstrap, email verification, password-recovery request, recovery-token consumption, authenticated password change, or administrator-driven credential/session disablement.

### Security controls present

- Password hashing uses PBKDF2-HMAC-SHA256 with 310,000 iterations, a random 16-byte salt, and a 32-byte derived key. Verification accepts a bounded iteration range.
- Login returns a generic unauthorized response for invalid, inactive, disabled, or locked accounts; a dummy hash is used when the email is unknown.
- Five failed password attempts trigger a 15-minute lockout.
- Access tokens are issued for 10 minutes; opaque refresh tokens are generated from 64 random bytes and stored only as SHA-256 digests, with a 30-day lifetime.
- Refresh rotation and replay detection are transactionally enforced; replay of a previously rotated token revokes all remaining active sessions for that user.
- Authentication audit events are append-only at the database trigger level.
- The Flutter client stores only server-issued access/refresh tokens through its secure-storage abstraction; authorization remains server-side.

### Database identity objects

`008_local_identity_schema.sql` creates:
- `metra_auth_credentials`
- `metra_auth_sessions`
- `metra_auth_audit_events`

The schema deliberately does not create a user or administrator. It contains audit event values for `credential_disabled` and `password_changed`, but the reviewed API exposes no endpoint/service that performs those lifecycle actions. No recovery-token or email-verification persistence object is defined in this schema.

### PostgreSQL integration test coverage found

The reference branch contains real HTTP-to-PostgreSQL integration tests for:
- successful login, refresh rotation, refresh replay rejection, session revocation after replay, logout, and authentication audit records;
- lockout after five failed attempts;
- denial for pending, suspended, and disabled identities;
- account access-context filtering so only active, approved, time-valid scopes and grants are returned.

The tests seed their own users directly into the disposable CI database. They do **not** prove a production-safe user provisioning or first-administrator workflow. They do not test recovery, password change, email verification, administrative revocation, concurrent refresh races, or revocation of already-issued access tokens.

## Canonical Flutter findings

- `MetraLocalAuthService` calls the same login, refresh, and logout routes and validates the returned token/user identity fields.
- `MetraSecureSessionStore` persists only the opaque access and refresh tokens.
- `MetraAuthGate` restores sessions, checks registration/account state, and then loads the server-provided access context.
- The active login screen's password-recovery handler explicitly states that local password recovery is not enabled and directs the user to the system administrator.
- `MetraPasswordRecoveryScreen` and `MetraPasswordUpdateScreen` are generic callback-driven UI widgets. Their presence does not establish that callbacks, deep links, one-time recovery tokens, or backend operations are wired.
- The unauthenticated registration screen accepts an optional `createIdentity` callback, but the canonical local auth gate does not route an unauthenticated user into that registration flow; it presents the login screen. The reviewed local API also has no account-creation endpoint.
- Registration submission is a separate authenticated workflow. It requests station/role membership and explicitly does not grant operational permissions; it cannot replace identity provisioning.

## Important security boundary and residuals

1. **Do not enable readiness** by changing the constant or bypassing its check. A first administrator must be created through a reviewed, one-time, auditable bootstrap process—not by a default password, hard-coded account, public registration privilege, or manual permission grant.
2. Recovery must use high-entropy single-use tokens stored as digests, short expiry, generic responses for known/unknown email addresses, rate limits, atomic consume, audit events, and session revocation after successful password reset. Delivery must be a separately configured and verified channel; do not claim email delivery exists.
3. Password changes and administrator disablement must atomically update credentials/account state, revoke active refresh sessions, and emit append-only audit events. Existing access JWTs currently have a 10-minute lifetime; immediate revocation would require a server-side session/account-state check on authenticated requests or another explicitly accepted revocation design.
4. Add PostgreSQL-backed tests for bootstrap single-use/concurrency, no second administrator bootstrap, email verification, recovery token expiry/replay, password policy/hash update, all-session revocation, disabled/suspended account behavior, audit atomicity, and restricted runtime-role permissions.
5. Keep readiness false until these lifecycle requirements and their tests are implemented and the canonical API/Flutter routes are wired end-to-end.

## Next implementation sequence

1. Define and approve the first-administrator trust model and operator bootstrap procedure.
2. Define local identity creation and email-verification contracts, including rate limits and abuse controls.
3. Define password-recovery and authenticated password-change contracts and persistence.
4. Implement administrative credential disablement and session revocation with audit.
5. Add disposable-PostgreSQL integration tests and least-privilege runtime-role tests.
6. Port reviewed changes additively into the canonical API without replacing its existing `Program.cs` endpoint registrations or canonical observation field validation.
7. Wire Flutter login, registration, recovery, and password update to those exact API contracts; retain fail-closed account/access gates.
8. Only then evaluate readiness and produce an Android APK from the canonical `flutter-app/` project.

## Status

- Runtime/API source changes: none.
- SQL/schema changes: none.
- Phone PostgreSQL changes: none.
- Tests executed by this audit: none; test coverage described above is source-inspected, not re-run.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
