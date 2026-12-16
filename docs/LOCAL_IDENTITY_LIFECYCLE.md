# METRA Local Identity Lifecycle — Implementation Contract

Status: partially implemented. The API now has local password sign-in, refresh-token rotation, and authenticated logout endpoints in `LocalAuthenticationEndpoints.cs`. Safe first-administrator provisioning, credential lifecycle/recovery, operational end-to-end verification, and client migration are still required. This document is the acceptance contract, not a declaration of production readiness.

## Authority and identity

- PostgreSQL is the system of record for local credentials, account state,
  refresh sessions, and authentication audit events.
- The canonical subject identifier is the METRA UUID stored in
  `metra_account_states.user_id` and `metra_user_profiles.user_id`.
- The authenticated subject must be derived only from a validated METRA access
  token. Never accept an actor/user UUID from a client request as identity.
- A credential record is not proof of an active account. Login and refresh
  must join/check `metra_account_states` and require `account_state='active'`.
- Pending accounts may obtain only a short-lived registration-scoped token when required by the approved Angular registration flow; they cannot obtain or refresh operational access tokens. Suspended, rejected, and disabled accounts cannot obtain or refresh any token.
- Preserve the existing Angular two-step registration experience: create an identity credential, then submit a separate METRA station/role registration request. Flutter remains sign-in-only; it must not gain a self-service signup screen.
- A newly registered identity remains pending and receives no operational permissions. If the registration form needs an authenticated token to submit profile/request data, issue a narrowly scoped, short-lived registration-only token and explicitly restrict it to registration endpoints. It must not satisfy operational authorization policies.
- System-administrator provisioning/bootstrap is a separate privileged flow; never make a public registration path capable of creating an active administrator or granting roles/permissions.

## Existing persistence

`database/local/008_local_identity_schema.sql` currently defines:

- `metra_auth_credentials`: normalized unique email, password hash, enabled
  flag, failed-login counter, lockout deadline, password-change timestamps.
- `metra_auth_sessions`: session UUID, user UUID, unique 32-byte refresh-token
  digest, expiry, revocation, and replacement-session link.
- `metra_auth_audit_events`: append-only login, refresh, logout, and credential
  lifecycle event records.
- A database trigger rejects UPDATE and DELETE against the authentication
  audit log.

The current schema is persistence only. No API endpoint should issue a token
until the full lifecycle and provisioning path are implemented and tested.

## Password verification

- Store only salted PBKDF2-HMAC-SHA256 hashes; never store plaintext passwords.
- The API now contains a standalone `LocalPasswordHasher` primitive: 310,000 PBKDF2-SHA256 iterations, 16-byte cryptographically random salt, 32-byte derived key, and constant-time verification. It rejects stored work factors below 310,000 or above 2,000,000 to avoid weak hashes and attacker-controlled excessive CPU cost.
- This primitive is unit-tested but is not yet called by a login, signup, reset, or provisioning endpoint.
- The persisted representation must match the database constraint in
  `008_local_identity_schema.sql`: algorithm tag, iteration count, Base64 salt,
  and Base64 derived key.
- Use a fresh cryptographically random salt per credential.
- Enforce a minimum iteration policy in code and reject malformed or weaker
  stored encodings safely.
- Compare derived bytes in constant time.
- Apply bounded lockout and rate limits without revealing whether an email is
  registered. Do not write the submitted password or full email into audit
  metadata.

## Access and refresh token lifecycle

- Access tokens are signed by the API using the server-only
  `METRA_AUTH_SIGNING_KEY`; issuer is `metra-local`, audience is
  `metra-api`, and the signing key must contain at least 32 UTF-8 bytes.
- Access tokens should be short-lived. Include only the subject and standard
  validation claims needed by the API; station/authority permissions remain
  server-side database decisions and must not be trusted from client claims.
- Refresh tokens are opaque cryptographically random values. Store only their
  SHA-256 digest in `metra_auth_sessions`.
- Refresh must be a single-use rotation inside one PostgreSQL transaction:
  lock the old session, validate its digest/expiry/revocation and active account,
  revoke the old session, insert a new session and link the replacement.
- Reuse of a rotated/revoked refresh token must fail closed and revoke the
  affected token family/session chain according to the implemented policy.
- Logout revokes the presented refresh session. Access-token exposure is
  bounded by the short access-token lifetime; if immediate access-token
  revocation is required, add and test an explicit server-side token/session
  check before claiming that behavior.
- Password changes, credential disablement, account suspension, and account
  disablement must revoke all active refresh sessions in the same transaction.

## Unresolved product/deployment decisions

- The current Angular signup flow can require email confirmation before the
  user continues to the profile/registration step. The repository does not yet
  define a local email delivery provider or SMTP contract. Do not claim email
  verification is preserved until a supported delivery method is selected and
  tested. If the intended trial mode deliberately replaces email confirmation
  with manual institutional verification, document that behavior change and
  keep the account pending until the two-stage approval completes.
- The first system administrator bootstrap must be performed through a
  one-time, local-only, auditable process. No initial administrator password,
  token, or bootstrap secret may be committed to source control or written to
  SQL seed files. The process must be disabled permanently after first use.
- Password reset must have a real delivery/verification path. Until one is
  configured, expose administrator-assisted reset rather than a nonfunctional
  "forgot password" endpoint.

## Implemented API slice

The current branch maps these routes from `LocalAuthenticationEndpoints`:

- `POST /api/v1/auth/login`: verifies PBKDF2-SHA256 credentials, requires an
  enabled credential and `account_state='active'`, applies a bounded
  five-failure/15-minute lockout, records an audit event, and issues a
  ten-minute access token plus a 30-day opaque refresh token.
- `POST /api/v1/auth/refresh`: locks the stored refresh-session row,
  validates account state and expiry, inserts a replacement session, revokes
  the prior session, and links the replacement in one PostgreSQL transaction.
  A revoked/expired/replayed token fails closed and revokes all active sessions
  for that user.
- `POST /api/v1/auth/logout`: requires a valid access token, derives the
  subject from its `sub` claim, and revokes only the matching refresh
  session. Unknown session tokens return the same no-content result.

The routes are deliberately unavailable unless `Authentication:Provider=MetraLocal`,
a valid server-only signing key, and a valid local `metra_local`
PostgreSQL connection are configured. Refresh token values are opaque random
64-byte values; only their SHA-256 digests are stored. The API still does not
implement password reset, account provisioning, or first-administrator
bootstrap, and `/api/v1/ready` remains fail-closed.
## Endpoint and client migration gate

Before changing Flutter or Angular, implement and integration-test the API
contract for:
1. Password sign-in with generic failure responses and account-state checks.
2. Refresh-token rotation and replay rejection.
3. Authenticated logout/revocation.
4. Angular identity signup that creates a pending identity, confirms email or another approved verification method, and issues only a registration-scoped token until review is complete.
5. Administrator-controlled credential provisioning/recovery and a safe first-administrator bootstrap that cannot be re-used after setup.

The exact HTTP paths and request/response DTOs must be implemented in API code
and OpenAPI before either client is migrated. Preserve the Angular two-step
signup/registration flow and the Flutter administrator-activated sign-in-only
flow. Do not invent parallel contracts in Flutter and Angular.

Flutter must replace Supabase's serialized session storage with secure storage
for the METRA access/refresh pair and handle refresh atomically. Angular must
replace the Supabase client with an API-backed auth service and preserve route
guards, current-user display, sign-out, and approved-account behavior.

## Operational and security acceptance tests

- Unknown email and incorrect password produce indistinguishable public errors.
- Disabled, suspended, rejected, and pending accounts cannot sign in or refresh.
- Concurrent refresh attempts cannot both succeed.
- Reuse of a rotated refresh token is rejected and audited.
- Expired, revoked, malformed, or tampered tokens are rejected.
- Password hashes and refresh digests never appear in API responses or logs.
- Audit events cannot be updated or deleted by the runtime role.
- A first-admin bootstrap secret cannot be replayed or exposed in source control.
- No client can choose the subject UUID or elevate permissions with token claims.
- All authorization predicates continue to run against local PostgreSQL.

## Readiness gate

Keep `/api/v1/ready` unavailable until the identity lifecycle above, local
PostgreSQL services, runtime-role grants, and all integration tests are complete.
Do not remove Supabase packages/configuration from Flutter or Angular before
their METRA API replacements pass end-to-end tests.
