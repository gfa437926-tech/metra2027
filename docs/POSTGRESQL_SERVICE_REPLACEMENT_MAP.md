# METRA 2027 — Server Service Replacement Map

Branch: `migration/remove-supabase-postgresql`

This map records the service interfaces and persistence operations found in the
current ASP.NET Core endpoint source. It is intended to prevent a superficial
Supabase package deletion from leaving API routes without implementations.

## Existing service interfaces and operations

| Interface | Existing operations | Current backing behavior |
|---|---|---|
| `IStationAuthorizationService` | `HasStationPermissionAsync(userId, stationId, permissionCode)`; `HasStationOwnerAuthorityPermissionAsync(...)` | Two server-only authorization RPCs |
| `IObservationSubmissionService` | `SubmitAsync(userId, stationId, request)` | Atomic `metra_submit_observation` RPC |
| `IObservationDecisionService` | `DecideAsync(userId, stationId, observationId, request)` | `metra_decide_observation` RPC |
| `IObservationQueueService` | `GetSubmittedAsync(stationId, limit)` | Reads submitted rows from `metra_observations` |
| `IStationDirectoryService` | `GetStationsAsync(limit, offset, stationType)` | Reads `station_catalogue` |
| `IStationCatalogueReviewService` | `DecideAsync(stationId, actorUserId, request)` | `decide_station_catalogue_review` RPC |
| `IRegistrationSubmissionService` | `GetRequestableRolesAsync()`; `GetStatusAsync(userId)`; `SubmitAsync(request)` | Role catalogue read and registration status/submission RPCs |
| `IRegistrationReviewService` | Pending queues, audit reads, and `DecideAsync` | Station/system registration queue, audit, and decision RPCs |
| `IStationUserDirectoryService` | `GetUsersAsync(stationId, limit)` | `get_station_user_directory` RPC |
| `IStationAuditService` | `GetAuditAsync(stationId, limit)` | `get_station_audit_log` RPC |
| `IStationAssignmentService` | Assignable roles; request, decide, revoke | Role catalogue read and three assignment workflow RPCs |
| `IAuthorityAccessService` | Generic RPC call used by membership, permission-grant, queue, audit, and catalogue routes | Authority access RPC family |

All interfaces expose `IsConfigured`; readiness currently requires every
service to be configured. The replacement should retain that fail-closed
readiness behavior until all service implementations and integration tests are
ready.

## Existing API route surface

### Observations

- `POST /api/v1/stations/{stationId}/observations`
- `POST /api/v1/stations/{stationId}/observations/{observationId}/decision`
- `GET /api/v1/stations/{stationId}/observations`
- Observation validation endpoints are separate and must remain intact.

### Stations

- `GET /api/v1/stations`
- `POST /api/v1/stations/{stationId}/review`

### Registration and users

- `GET /api/v1/registration-roles`
- `GET /api/v1/account/registration-status`
- `POST /api/v1/registration-requests`
- `GET /api/v1/stations/{stationId}/registration-requests`
- `POST /api/v1/stations/{stationId}/registration-requests/{requestId}/decision`
- `GET /api/v1/stations/{stationId}/system-registration-requests`
- `POST /api/v1/stations/{stationId}/system-registration-requests/{requestId}/decision`
- `GET /api/v1/stations/{stationId}/registration-audit`
- `GET /api/v1/stations/{stationId}/system-registration-audit`
- `GET /api/v1/stations/{stationId}/users`
- `GET /api/v1/stations/{stationId}/assignable-roles`
- `POST /api/v1/stations/{stationId}/assignments`
- `POST /api/v1/stations/{stationId}/assignments/{assignmentId}/decision`
- `POST /api/v1/stations/{stationId}/assignments/{assignmentId}/revoke`
- `GET /api/v1/stations/{stationId}/audit-log`

### Authority access

The existing route family includes:
- Authority membership request, decision, and revocation.
- Authority permission-grant request, decision, and revocation.
- Authority access queue and audit.
- Authority directory, membership roles, and permission options.

The precise route declarations and validation guards remain in
`Features/Users/AuthorityAccessEndpoints.cs`; preserve those definitions rather
than creating a second route naming scheme.

## Critical implementation constraints

1. **Trusted actor identity:** endpoints currently derive the actor from the
   authenticated JWT `sub` claim for protected mutations. Preserve this pattern
   with a METRA-issued subject claim. Never accept an actor ID supplied by the
   browser or phone as proof of identity.
2. **Authorization:** preserve each `.RequireStationPermission(...)` policy and
   explicit permission check in handlers. Database reads/writes must not bypass
   station, authority, account-state, assignment, membership, expiry, or
   revocation checks.
3. **Workflow transitions:** preserve expected-status checks and conflict
   semantics for registration, station catalogue review, assignment, authority
   membership, permission grants, and observation review.
4. **Audit:** every state transition must produce the corresponding append-only
   audit record in the same transaction as the state change.
5. **Error mapping:** retain the existing distinctions among invalid request,
   forbidden, not found, conflict, and unavailable. A failed DB operation must
   never be converted into a successful response.
6. **Pagination and limits:** preserve route-specific limits and ordering; do not
   silently increase maximum page sizes.
7. **Npgsql boundary:** only the ASP.NET Core API may hold PostgreSQL credentials
   and open Npgsql connections. Flutter and Angular call the API only.
8. **No speculative schema:** before implementing each repository query, map it
   to the existing `database/migrations` definitions and verify all referenced
   columns, constraints, triggers, and SQL functions. The Supabase migrations
   referencing `auth.users` require a designed METRA identity-table replacement.
9. **No live database mutation:** this repository migration may add/edit SQL
   files and tests, but must not execute migrations against an existing database.

## Why no service registration was switched in this change

The current branch contains interfaces and Supabase-backed implementations
co-located in feature endpoint files. The service contracts span multiple
workflow RPCs and tables. Adding an Npgsql package or changing DI registrations
without implementing and testing every operation would make the API unavailable
or, worse, weaken authorization. The safe next implementation unit is the
METRA-owned identity and token lifecycle, followed by the PostgreSQL schema
mapping and repository implementations, with readiness remaining closed until
all required services are operational.
