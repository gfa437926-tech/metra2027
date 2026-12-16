# METRA 2027 — Authentication and Persistence Contract Inventory

Branch: `migration/remove-supabase-postgresql`

This inventory is based on the current branch source files. It is a contract
preservation aid for the migration; it is not a claim that the replacement
implementation is complete.

## Current local API authentication slice

The branch now implements these API routes in `backend/Metra.Api/Features/Users/LocalAuthenticationEndpoints.cs`:

| Method and path | Request | Behavior |
|---|---|---|
| `POST /api/v1/auth/login` | `{ email, password }` | Active-account password sign-in; returns `access_token`, `refresh_token`, `token_type`, `expires_in`, and `user_id`. |
| `POST /api/v1/auth/refresh` | `{ refreshToken }` | Single-use refresh rotation; returns a new access/refresh pair. |
| `POST /api/v1/auth/logout` | `{ refreshToken }` + bearer access token | Revokes the matching session; returns no content. |

All three routes require the explicit `Authentication:Provider=MetraLocal`, a configured server signing key of at least 32 bytes, and the dedicated local PostgreSQL connection. Login and refresh remain unavailable when these settings are absent. These routes do not complete first-admin bootstrap, password recovery, email verification, or credential provisioning; API readiness must remain closed until those workflows and end-to-end tests are complete.
## Client authentication contract to preserve

### Flutter

Current implementation: `mobile/metra_mobile/lib/core/auth/metra_auth.dart`

The existing user-facing behavior includes:

- Email/password sign-in.
- Password reset request with a non-enumerating user message.
- Persisted session in secure device storage.
- Session-change handling and sign-out.
- Authenticated METRA API requests using a bearer access token.
- No self-service account creation from the mobile application; activation is
  controlled by the system administrator.
- A configuration gate that prevents the operational UI from starting when
  required API/auth settings are missing.

The replacement must preserve these behaviors using METRA API endpoints and a
METRA-issued access/refresh token pair. The refresh token must be revocable and
stored using platform secure storage. Do not retain Supabase session serialization.

## Angular authentication contract to preserve

Current implementation:
- `angular-app/src/app/core/supabase/supabase-auth.service.ts`
- `angular-app/src/app/core/supabase/supabase.config.ts`
- `angular-app/src/app/features/auth/login.component.ts`

The current service exposes:
- `isConfigured`
- `signUpWithPassword(email, password)`
- `signInWithPassword(email, password)`
- `getCurrentUserEmail()`
- `getAccessToken()`
- `signOut()`

The registration UI exists in the Angular application and must be inspected
together with the registration submission/review endpoints before designing the
METRA API registration flow. Do not silently convert an approval-based
registration workflow into immediate account activation.

## API authorization contract

Current API service interface:

```csharp
public interface IStationAuthorizationService
{
    bool IsConfigured { get; }
    Task<bool> HasStationPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default);
    Task<bool> HasStationOwnerAuthorityPermissionAsync(
        Guid userId, Guid stationId, string permissionCode,
        CancellationToken cancellationToken = default);
}
```

The current SQL authorization predicate in
`database/migrations/003_station_permission_rpc.sql` is fail-closed and checks
all of the following before granting station permission:

- Account state is active.
- Station is approved, operationally active, and not a demo station.
- Station owner authority and country are active and correctly related.
- Authority membership is approved and within its validity interval.
- Station assignment is approved and within its validity interval.
- Assigned role is active and explicitly contains the requested permission.
- User permission grant is approved, not revoked, and within its validity interval.

The replacement must preserve every predicate and deny on missing, malformed,
expired, revoked, or unavailable data. A generic role claim in a client token
must not replace a station-scoped server-side permission check.

## Observation persistence contract

Current SQL source:
`supabase/migrations/20261103164003_create_operational_observation_submission.sql`

The operational observation contract includes:

- UUID observation and station identifiers.
- Creator identity and optional reviewer identity.
- Types: `daily`, `hourly`, `phenomenon`.
- JSON object payload capped at 65,536 bytes.
- Statuses: `draft`, `submitted`, `returned`, `approved`.
- Initial statuses: `draft`, `submitted`.
- Idempotency key length 1–128 and uniqueness by station + creator + key.
- Review note length at most 2,000 characters.
- Append-only audit events for create/submit/return/approve/resubmit.
- Server-side authorization for `observation.create` and, when submitting,
  `observation.submit`.
- Idempotent replay only when the original request fields match exactly;
  reuse with a different request is rejected.

Important migration blocker: the current observation DDL references
`auth.users(id)`. In standalone PostgreSQL, this must be redirected to the
new METRA-owned identity table only after its identity lifecycle and foreign-key
mapping are designed. Do not leave an `auth.users` dependency behind.

## Persistence implementation requirements

- Add Npgsql to the ASP.NET Core API project, not to Flutter or Angular.
- Use parameterized SQL and explicit transactions for observation + audit writes.
- Keep audit records append-only at the database permission/trigger level.
- Enforce idempotency with a unique constraint and transactional conflict handling.
- Use a server-derived authenticated subject; never accept `userId` from a
  request body as the identity to authorize.
- Keep station/authority permission checks inside trusted server-side code and
  database transactions where race conditions could affect approval/revocation.
- Do not use a client-provided station ID as proof of station access.
- Do not expose database connection strings, password hashes, signing keys,
  refresh-token hashes, or service credentials to either client.

## Implementation gate before changing service registrations

Before replacing each Supabase implementation, fetch and document the complete
interface and concrete request/response behavior for that service. At minimum:

- Observation submission, decision, and queue.
- Station directory and catalogue review.
- Registration submission and review.
- Station user directory and station assignments.
- Station audit and authority access.

The active API startup on this branch registers these migrated interfaces
to local PostgreSQL implementations. Supabase implementation classes and
client dependencies remain in the repository as legacy code until the local
identity lifecycle and all client migrations are complete. Keep readiness
fail-closed until local authentication is fully implemented and all required
integration tests pass.


## Local identity lifecycle

The active API branch now registers local PostgreSQL implementations for the migrated operational services. The local identity tables are storage only. Follow [LOCAL_IDENTITY_LIFECYCLE.md](LOCAL_IDENTITY_LIFECYCLE.md) for the required login, refresh, logout, provisioning, client-migration, and security acceptance gates. Do not interpret the schema or JWT validation setup as a complete authentication provider.
