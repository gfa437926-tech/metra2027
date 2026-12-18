# METRA Local Station Directory and Audit Read-Model Audit — 2026-12-18

## Scope

Static comparison of canonical station-directory, station-user-directory, and station-audit endpoint contracts against the local PostgreSQL reference implementations, SQL functions, and restricted runtime-role setup. Reviewed the canonical Flutter station directory and station audit log screens and the local backend service tests.

No runtime source, SQL, database, role, permission, CI workflow, or deployment was modified or executed.

## Findings

### 1. Station catalogue directory query parity

The local PostgreSQL station directory query matches the canonical Supabase directory's core filtering contract:
- selects the same station identity, codes, names, type, operational/approval statuses, demo flag, elevation, and coordinate projection;
- excludes demo stations;
- filters active coordinates using `valid_to IS NULL`;
- supports the same three station types and bounded pagination;
- does not silently filter out pending/inactive non-demo stations in either implementation.

The canonical endpoint is protected by the local API's global authenticated-user fallback policy. The Flutter directory additionally filters selectable station IDs against server-provided allowed station assignments, but the server remains authoritative for station-scoped operations. The UI selection filter is not an authorization control.

### 2. Station user directory is station-permission gated at the API

The canonical endpoint `GET /api/v1/stations/{stationId}/users` requires `users.station.view`. The local reference implementation reads station assignments joined to user profiles, account states, and role catalogue, bounded by station ID and limit. The restricted API role has SELECT access to those required projection tables; the endpoint permission middleware is the per-user authorization boundary.

The local projection includes profile fields such as phone number and father's name. Their necessity and exact visibility by role should be confirmed against the approved data-minimization policy before release. No change is made based on assumptions.

### 3. Station audit read-model is a SECURITY DEFINER function

The local `get_station_audit_log(uuid, integer)` function:
- validates station ID and bounded limit;
- returns only station-level and station-assignment events associated with the requested station;
- projects selected audit fields instead of exposing raw audit JSON;
- is SECURITY DEFINER, uses a fixed search_path, and is revoked from PUBLIC;
- is granted to `metra_local_api` by the local runtime-role setup.

Important boundary: the SQL function itself does **not** accept an actor identity and does not re-evaluate `users.station.view`. The canonical API endpoint applies `RequireStationPermission("users.station.view")` before calling it. Thus, user-specific authorization depends on the API route/middleware; any process holding the database runtime credentials can invoke the granted function without that per-user check. The database password must remain server-side and must never be embedded in Flutter or exposed to users.

### 4. Runtime-role grants and tests

The runtime-role script grants the minimum table reads needed by the local station directory and station-user projection, and grants execution on the audit projection function. It does not grant direct SELECT on the raw station audit table, which is consistent with the projection approach.

The reviewed .NET tests for station directory, station user directory, and station audit cover missing configuration and invalid input paths. They do not execute the successful read queries against PostgreSQL, verify station-scope authorization over HTTP, or prove that the runtime role cannot read raw audit rows. The current CI workflow's disposable PostgreSQL provisioning is not proof of these missing test cases.

### 5. Canonical wiring remains incomplete

The canonical branch still registers the Supabase implementations for station directory, station-user directory, and station audit. The local Npgsql services are registered in the separate migration/reference branch. Therefore, the Flutter screens and local database read models are not yet joined by canonical API dependency injection.

## Required verification before release

1. Add PostgreSQL-backed tests for directory filtering, coordinate projection, pagination, station-user scope, and audit projection.
2. Add HTTP integration tests proving a user without `users.station.view` cannot read station users or station audit, and a user with the permission is constrained to approved station scope.
3. Verify the restricted runtime role cannot SELECT raw `station_audit_log` or invoke unrelated SECURITY DEFINER functions.
4. Explicitly document the trust boundary that DB credentials are API-only; do not ship them in Flutter.
5. Review whether phone and father's name are required in the station-user projection and ensure role-appropriate minimization.
6. Port the services additively into canonical DI only after the full auth/access-context lifecycle is ready. Preserve the existing station-directory response contract and canonical endpoint authorization middleware.

## Status

- Station directory filter parity: statically confirmed.
- Station user directory: query and API permission boundary statically inspected; successful PostgreSQL read and role-scope tests missing.
- Station audit projection: SQL projection and route-level permission boundary statically inspected; SQL function itself has no actor-level permission check.
- Canonical local PostgreSQL DI: not implemented for these services.
- Runtime/API source changes: none.
- SQL/schema/role changes: none.
- Phone PostgreSQL changes: none.
- Tests run by this audit: none.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
