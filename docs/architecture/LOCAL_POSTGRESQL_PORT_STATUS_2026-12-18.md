# Local PostgreSQL integration port status

Date: 2026-12-18
Target branch: `feature/local-postgresql-integration-port-2026-12-18`
Canonical base: `integration/flutter-local-postgresql-2026-12-16`

## Verified branch state

GitHub compare reports this target branch and the canonical base as **identical** at
`b482ab9e69dbeaf34655561b560047d82356e8f0` (0 commits ahead, 0 behind).
The branch exists as an isolation point, but no implementation has yet been ported to it.
The current `backend/Metra.Api/Program.cs` on this branch still registers the Supabase
JWT validator and predominantly Supabase service providers. It does not map
`MapLocalAuthenticationEndpoints()`.

This note corrects any interpretation that branch creation itself represented a code port.

## Canonical client contract

The canonical Flutter service is
`flutter-app/lib/core/auth/metra_local_auth_service.dart` and requires:

- `POST /api/v1/auth/login`: email + password; response includes
  `access_token`, `refresh_token`, and `user_id`.
- `POST /api/v1/auth/refresh`: refresh token; response rotates both tokens.
- `POST /api/v1/auth/logout`: bearer access token + refresh token; revoke the
  server-side session while the client clears local credentials even if offline.

The Flutter implementation already contains mocked-client tests for its session
mechanics. Those tests do not establish that the API routes exist or that the API
accepts the issued JWT.

## Legacy reference branch findings

The branch `migration/remove-supabase-postgresql` contains a reference implementation:

- `LocalAuthenticationEndpoints.cs` implements the three client route shapes,
  PBKDF2 password verification, refresh-token hashing/rotation, lockout and audit.
- `LocalJwtValidationOptions.cs` defines issuer `metra-local` and audience
  `metra-api`, with a server-only signing key.
- `LocalPostgresConnectionOptions.cs` restricts the trial connection to loopback
  and database `metra_local`.
- `database/local/008_local_identity_schema.sql` creates credential, session and
  authentication audit storage.
- `LocalAuthenticationPostgresIntegrationTests.cs` exercises authentication
  against a disposable PostgreSQL database.

These files are not a safe cherry-pick by themselves. The legacy `Program.cs`
sets `LocalIdentityLifecycleReady = false`, so readiness is deliberately closed,
and its operational registrations are not proven to cover every route in the
canonical API.

## Additional schema/role compatibility gate

The inspected identity schema grants table privileges only when role
`metra_local_api` already exists. The Android trial database currently has
`metra_app`, not a verified `metra_local_api` runtime role. Before adopting
this schema, the implementation must define and test the intended least-privilege
runtime role and connection identity. Do not solve this by granting broad
privileges to `metra_app` or by making it a superuser.

The identity schema also references the existing `metra_account_states` table
from authentication queries; the identity script alone does not create or
provision that account lifecycle table or a first administrator.

## Next code increment (not yet performed)

1. Add an explicit backend-mode configuration boundary; preserve Supabase mode.
2. Port local JWT issuance and validation together, never as separate changes.
3. Port the authentication endpoints and their complete schema dependencies.
4. Add a least-privilege runtime-role strategy compatible with the selected local
   trial environment.
5. Inventory every canonical API interface and prohibit Supabase/in-memory
   fallback in LocalPostgreSql mode.
6. Add disposable-PostgreSQL tests for schema setup, account provisioning,
   login/refresh/logout, refresh replay, account-state denial, and API authorization.
7. Keep local readiness at HTTP 503 until every required local provider and
   identity lifecycle operation is proven.

## Safety boundary

No runtime code or SQL was changed by this status note. No schema was applied to
the Android phone database, Supabase, NITC, or any legacy database. No branch was
merged, rebased, cherry-picked, or force-updated. The phone database and its
verified backup remain untouched.
