# METRA Local Station Authorization Predicate Audit — 2026-12-18

## Scope

Static review of the local PostgreSQL station authorization predicates, API endpoint permission filter, account access-context projection, and existing tests on `migration/remove-supabase-postgresql`. Compared the predicate's effective-access conditions with the read-model output. No code, SQL, permission mapping, database, account, or CI workflow was changed or executed.

## Authorization path verified

1. The API endpoint filter extracts the actor exclusively from the validated JWT `sub` claim. It extracts the station ID from the route, not from an untrusted request body.
2. If the subject/station identifiers are invalid or the authorization service is unconfigured, the filter returns unauthorized/bad-request/service-unavailable and does not proceed.
3. It calls one of two fixed authorization methods: station-scoped permission or owner-authority-scoped permission. The SQL predicate name is selected by private fixed code; caller-provided SQL identifiers are not interpolated.
4. Database errors, missing functions, denied EXECUTE, malformed input, and timeouts all return false (fail-closed).
5. The local station predicate requires all of the following at evaluation time:
   - active account;
   - approved, active, non-demo station;
   - active owning authority and country;
   - approved, currently valid authority membership;
   - approved, currently valid station assignment bound to the same user, station, and authority;
   - active assigned role and explicit role-to-permission mapping;
   - approved, non-revoked, currently valid individual permission grant for the same user, authority, and permission.
6. The owner-authority predicate delegates to the authority permission predicate, which requires active account, active authority/country, approved current membership, active membership role, role mapping, and approved current individual grant.

## Access-context parity

The read-only account access-context function returns no scopes for a non-active account. For active accounts, its authority scopes and station scopes filter for approved/current membership, assignments, role activity, station approval/operational status, authority/country activity, and approved non-revoked current grants. It is a UI/read projection only; each operational endpoint independently re-evaluates authorization.

The station predicate and access-context projection use the same underlying role catalogue, role-permission mappings, individual grants, approval states, revocation timestamps, and validity windows. The station predicate uses the station assignment's role for station permissions; the authority predicate uses the authority membership's role for authority permissions. This is consistent with separate station and authority scopes and should remain explicit in future changes.

## Test coverage gap

- A PostgreSQL-backed HTTP integration test exists for the account access-context endpoint and verifies that approved effective grants appear while pending and expired grants do not.
- The local station-authorization service unit test only verifies missing configuration and invalid/empty input denial; it does not evaluate the SQL predicates against PostgreSQL.
- No reviewed PostgreSQL-backed HTTP test exercises the endpoint filter with allowed/denied actors, wrong-station scope, expired/revoked grant, inactive station/account, or owner-authority scope.
- The CI workflow's disposable PostgreSQL setup runs migrations and tests with a privileged database connection; it does not establish that the production-style restricted API role has only the intended grants.

## Release requirements

1. Add PostgreSQL-backed predicate tests for every condition above, including boundary-time validity and revoked grants.
2. Add HTTP tests proving that the JWT subject—not a caller-supplied actor ID—is used, and that permission denial occurs before service execution.
3. Test wrong-station and wrong-authority identifiers, expired membership/assignment/grants, inactive account/station/authority/country, disabled role, missing role mapping, and denied individual grant.
4. Run the same authorization suite using the restricted `metra_local_api` role, not a superuser connection.
5. Preserve the separation between access-context display and per-request authorization. Never let Flutter role labels or local cached scopes grant API access.
6. Keep readiness closed until identity lifecycle and canonical API dependency injection are complete.

## Status

- Authorization filter and SQL predicate: statically reviewed.
- Access-context parity: statically reviewed.
- PostgreSQL integration test for access-context: present in source; not run by this audit.
- PostgreSQL integration tests for station authorization: missing in reviewed coverage.
- Runtime/API source changes: none.
- SQL/schema/permissions: none.
- Phone database: unchanged.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
