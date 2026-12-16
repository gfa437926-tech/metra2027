# Local PostgreSQL compatibility assessment

Date: 2026-12-08
Repository: `gfa437926-tech/metra2027`
Scope: read-only assessment for the Windows local trial target.
Status: blocked pending an approved local identity/authorization and persistence design.
No database, schema, RLS, RPC, migration, or legacy database changes were made.

## Findings from the current observation persistence contract

The current operational observation migration is not a plain PostgreSQL-only contract:

- `metra_observations.created_by` and `reviewed_by` reference `auth.users(id)`.
- The observation table references `public.station_catalogue(id)`.
- The submission and review RPCs call `public.metra_user_has_station_permission(...)`.
- The migration contract references the `service_role` and `metra_api_runtime` database roles, grants the privileged RPC to `service_role`, and revokes direct client access.
- Observation writes are performed through security-definer RPCs, including idempotency checks and append-only audit events.
- The audit trigger rejects update/delete operations.

Evidence: `supabase/migrations/20261103164003_create_operational_observation_submission.sql`, `20261103215400_observation_review_decision.sql`, and `20261103164045_deny_client_access_to_operational_observations.sql`.

## Consequence for a local PostgreSQL provider

Adding Npgsql and changing the connection string would not produce a working local backend. The current API also depends on Supabase JWT issuer validation, Supabase service-role PostgREST calls, station permission checks, and the Supabase-specific auth schema/roles/functions.

A local implementation needs one of two explicitly designed paths:

1. **PostgreSQL compatibility path:** provision and maintain compatible auth schema, roles, permission functions, RPCs, RLS policies, and identity lifecycle in the local PostgreSQL instance; or
2. **Independent local identity path:** define a local identity/token issuer and an authorization/persistence adapter that maps authenticated local subjects to the same server-side station permissions and observation state transitions.

Both paths require security review and may require new schema/RLS/RPC/migration work. Neither should be improvised or silently enabled. The second path must not weaken station authorization, audit immutability, idempotency, or account lifecycle controls.

## Safe implementation sequence

1. Keep `local` and `nitc` fail-closed. API readiness remains 503 until a complete provider is registered.
2. Complete a table/function/role/permission contract inventory against the approved current schema without executing SQL.
3. Select the local identity strategy and document token issuance, password hashing, account activation, revocation, station grants, and audit actor mapping.
4. Produce versioned migration proposals and tests for review. Do not apply them without explicit approval.
5. Implement Npgsql repositories and transactional equivalents of the existing observation submit/review contracts only after the schema and identity decisions are approved.
6. Add integration tests against a disposable PostgreSQL instance and prove parity for permissions, idempotency, audit immutability, and failure behavior.
7. Enable local readiness only after all required providers pass their dependency probes.

## Current delivery boundary

The only implemented backend mode remains `supabase`. Flutter's local catalogue records and drafts are device-local storage, not server persistence. They must not be described as synchronized or as a replacement for the operational PostgreSQL database. NITC likewise remains disabled until its own approved provider/authentication integration exists.

This assessment is not a claim that local PostgreSQL support is implemented or runnable.
