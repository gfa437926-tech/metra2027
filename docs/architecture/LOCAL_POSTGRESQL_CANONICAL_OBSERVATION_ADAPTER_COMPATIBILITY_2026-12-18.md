# Canonical observation adapter compatibility findings — 2026-12-18

Branches reviewed:
- Canonical Flutter/API: `integration/flutter-local-postgresql-2026-12-16`
- Local PostgreSQL reference: `migration/remove-supabase-postgresql`
- Review branch: `feature/local-postgresql-integration-port-2026-12-18`

Review method: GitHub source/blob inspection only. No compilation, tests, database
execution, schema changes, merge, cherry-pick, or APK build was performed.

## 1. A direct copy of the local decision adapter is incompatible

Canonical `IObservationDecisionService` in
`backend/Metra.Api/Features/Observations/ObservationSubmissionEndpoints.cs`
requires both:
- `GetOwnershipAsync(stationId, observationId, cancellationToken)`;
- `DecideAsync(...)`.

The reference branch's `LocalPostgresObservationDecisionService` implements
only `DecideAsync`. Its interface on that branch is the older contract.
Registering that class against the canonical interface will not compile until
the scoped ownership method is implemented.

The canonical endpoint uses the ownership result to build
`ObservationResourceContext` and applies
`ObservationAuthorizationPolicy` before calling the decision service. This
policy explicitly prevents a creator from approving or returning their own
observation (separation of duties). The local adapter cannot be treated as a
drop-in replacement without implementing the new contract and preserving this
policy.

## 2. Canonical submission validation must remain in the endpoint

Canonical `ObservationSubmissionEndpoints` invokes
`ObservationFieldContract.ValidateSubmission` before persistence. It checks
the nested `values` object, string/null field values, hourly rules, daily
report type (24h/06utc/18utc), responsibility agreement and required daily
fields.

The reference branch's submission endpoint does not invoke this contract.
Therefore do not copy its endpoint file over the canonical one. The local
Npgsql implementation should be adapted behind the canonical
`IObservationSubmissionService` interface while retaining the canonical
endpoint and validator unchanged.

## 3. Queue endpoint compatibility

The canonical and reference `ObservationQueueEndpoints.cs` blobs are
identical. The endpoint checks the authenticated subject and checks station
review/approve/return permissions before calling the queue service. The local
queue query itself filters by station and submitted status and bounds the
result count.

The returned-observation queue is a separate canonical API contract:
- route: `GET /api/v1/stations/{stationId}/observations/returned`;
- service method includes station ID, authenticated user ID and limit;
- endpoint requires `observation.submit`;
- service query must constrain both `created_by` and `station_id`.

No matching local PostgreSQL returned-queue service was found in the
reference branch's `LocalPostgresObservationServices.cs`.

## 4. Resubmission is also absent from the local adapter

Canonical route:
`POST /api/v1/stations/{stationId}/observations/{observationId}/resubmit`.

The canonical service contract sends authenticated user ID, station ID,
observation ID and payload. The database operation must enforce ownership,
returned status, station scope, submit permission, payload contract, atomic
update and append-only audit. The reference local observation service file has
no resubmit implementation.

## 5. Current reference adapter coverage versus canonical contracts

| Capability | Local reference adapter | Canonical contract |
|---|---|---|
| Draft/submission | Present | Present + field-contract validation |
| Review decision | Present, older interface | Present + ownership + self-review policy |
| Submitted queue | Present | Present |
| Returned queue | Missing | Present |
| Resubmission | Missing | Present |
| Role permission seed | Observation permissions intentionally omitted | Required by authorization predicate |
| PostgreSQL integration tests | Not found in observation test folder | Required before activation |

## 6. Safe implementation plan

1. Keep canonical endpoint and request contracts unchanged.
2. Add `GetOwnershipAsync` to the Npgsql decision adapter with a query scoped
   by both observation ID and station ID; return null on missing row or DB
   failure. Add a transaction-level ownership/self-review check to the decision
   write path so the check is not only an earlier endpoint read.
3. Add local returned queue query constrained by authenticated creator and
   station, with bounded limit and fail-closed errors.
4. Add local resubmit service using row lock and a single transaction, enforcing
   creator ownership, station scope, returned state, submit permission,
   canonical field contract and audit insertion.
5. Add disposable-PostgreSQL tests for compile-time DI compatibility,
   ownership, self-review, cross-station IDs, concurrent decisions,
   idempotency, returned queue isolation, resubmit, audit immutability and
   permission expiry/revocation.
6. Register only these reviewed adapters in canonical Program.cs without
   replacing the canonical route map or removing other endpoint registrations.
7. Keep readiness closed until local identity lifecycle and all required
   PostgreSQL services are complete.

## 7. No changes to live or trial database

The Android `metra_local` database remains the previously verified
installation-test database. No schema, data, role, grant, or credential was
changed. No SQL file from either branch was executed.
