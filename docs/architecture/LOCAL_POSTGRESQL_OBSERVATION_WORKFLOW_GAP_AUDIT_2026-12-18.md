# METRA Local PostgreSQL Observation Workflow Gap Audit — 2026-12-18

## Scope

Static review of the reference branch `migration/remove-supabase-postgresql` and canonical branch `integration/flutter-local-postgresql-2026-12-16`. Reviewed the observation request/decision/queue/resubmit/returned-queue contracts, local Npgsql observation services, local observation table and audit schema, API service registrations/readiness, and available observation tests.

No runtime source, SQL, permissions, database, phone installation, CI workflow, or deployment was changed or executed.

## Executive result

The reference branch implements a partial local observation vertical slice:
- draft creation and submitted observation persistence;
- idempotency replay/conflict handling;
- transactional creation audit events;
- submitted review queue;
- approve/return decision with station scope, permission re-check, row lock, status transition, and audit event.

It does **not** implement the complete canonical observation workflow. In particular, there is no local returned-observation queue service, no local resubmit service, and no mapping of the canonical returned/resubmit endpoints in the reference API Program. The reference local decision service also does not independently enforce separation of duties (creator cannot review their own observation), whereas the canonical contract includes an ownership read and endpoint authorization policy for this rule.

The local observation permission mappings are intentionally absent from the seed. Therefore, the current reference services correctly fail closed for actual users until an approved role-permission matrix and individual grants exist. Do not seed guessed permissions to make the screens work.

## Canonical workflow contract

The canonical API branch contains these distinct operations:
- `POST /api/v1/stations/{stationId}/observations` — validates the authoritative `ObservationFieldContract` before persistence; station permission `observation.create`.
- `POST /api/v1/stations/{stationId}/observations/{observationId}/decision` — approve or return for correction; requires decision-specific permission and ownership-aware separation-of-duties policy.
- `GET /api/v1/stations/{stationId}/observations` — submitted review queue; review/decision permissions.
- `GET /api/v1/stations/{stationId}/observations/returned` — returned items for their creator and station scope.
- `POST /api/v1/stations/{stationId}/observations/{observationId}/resubmit` — creator resubmits a returned observation.

The canonical decision service interface includes `GetOwnershipAsync(stationId, observationId)` and the endpoint uses that ownership context with the authorization policy. The canonical submission endpoint's `ObservationFieldContract.ValidateSubmission` is a required validation boundary and must remain in place during any local service port.

## Reference local implementation

### Submission

`LocalPostgresObservationSubmissionService`:
- rejects empty user/station IDs and malformed required values;
- checks `observation.create`, and additionally `observation.submit` for submitted rather than draft records;
- inserts with the unique key `(station_id, created_by, idempotency_key)`;
- on duplicate key, returns the existing row only if observation type, observed timestamp, payload, and initial status match; otherwise returns conflict;
- creates the observation audit event in the same transaction as the insert;
- uses the authenticated subject passed from the API, not a caller-supplied creator ID.

The canonical API performs `ObservationFieldContract.ValidateSubmission` before calling the service. The local service itself does not replace that canonical field validation, so the endpoint must be preserved when porting.

### Decision

`LocalPostgresObservationDecisionService`:
- checks `observation.approve` or `observation.return_for_correction` using the local station predicate;
- locks the observation row constrained by both observation ID and station ID;
- accepts only current `submitted` state;
- updates reviewer, review timestamp, note, and status;
- inserts the audit event and commits the state change atomically.

**Critical gap:** this service does not load the observation creator and does not compare `created_by` with the reviewer. The reference branch's older `IObservationDecisionService` contract has only `DecideAsync`; it lacks canonical `GetOwnershipAsync`. Its local service therefore cannot be registered as a drop-in implementation of the canonical interface without an adapter/change. Even if the canonical endpoint performs an ownership pre-check, the local transaction must also re-check creator != reviewer under the same row lock to prevent bypasses and time-of-check/time-of-use gaps.

### Queue

`LocalPostgresObservationQueueService` returns only submitted rows for the requested station, with a bounded limit and stable ordering. It is a read-only query. Endpoint authorization must run before invoking it.

### Returned queue and resubmit

No `LocalPostgresObservationReturnedQueueService` or `LocalPostgresObservationResubmitService` was found in the reference infrastructure. The reference Program maps submission, decision, and submitted queue only; it does not map the canonical returned-queue or resubmit endpoints. The reference database observation implementation therefore cannot complete the review-return-correction-resubmit loop.

The canonical API uses a separate returned queue contract and a resubmit RPC. The local equivalent must:
- restrict returned items to both the requested station and the authenticated creator;
- require returned state and owner identity for resubmission;
- lock the row and validate transition atomically;
- preserve original observation identity and audit history;
- update payload and transition back to submitted in one transaction;
- re-run the canonical field contract before persistence;
- enforce station scope, permissions, idempotency/replay policy, and audit atomicity.

## Schema and permission constraints

The local core schema defines `metra_observations` with:
- station foreign key;
- observation type/status constraints;
- JSON object payload and size bound;
- unique idempotency key per station and creator;
- submitted/review metadata;
- observation audit events with append-only mutation protection.

However, `004_seed_role_permissions.sql` deliberately omits observation permissions because no approved role mapping exists. The local station permission predicate requires both an active role-permission mapping and a current approved individual grant. Thus even a technically functioning endpoint remains denied until the role matrix and individual grant lifecycle are formally approved.

## Test coverage

The reference branch's `LocalPostgresObservationServicesTests` only covers:
- services report unconfigured without a validated local connection;
- submission rejects an empty identity before DB access;
- decision rejects empty identifiers before DB access;
- queue rejects invalid station/limit before DB access.

Feature tests cover request guards. No PostgreSQL-backed HTTP integration tests were found for local observation persistence, decision, submitted queue, creator ownership, idempotency concurrency, audit atomicity, returned queue, or resubmit.

The broader CI workflow provisions a disposable PostgreSQL database, but the existence of PostgreSQL provisioning does not constitute observation workflow integration coverage. No CI run was executed or claimed for this audit.

## Required work before porting to canonical

1. Approve the observation role-permission matrix for observer, station_head, station_auditor, chief_auditor, and any other relevant role. Keep permissions denied until approved.
2. Extend the local decision contract to load ownership and enforce creator != reviewer inside the locked transaction, while retaining canonical endpoint ownership policy.
3. Implement local returned-queue and resubmit services/endpoints with station+creator scope, row locks, state validation, field contract, permission checks, and atomic audit.
4. Add real PostgreSQL-backed HTTP tests for draft, submit, exact idempotency replay, conflicting idempotency reuse, concurrent duplicate submit, queue station isolation, approve, return, self-review denial, cross-station denial, concurrent decisions, returned queue owner isolation, resubmit success/failure/replay, and audit atomicity.
5. Run tests as the restricted `metra_local_api` role as well as CI setup role; verify least privilege and no direct audit-table mutation.
6. Port the services additively into canonical API DI, preserving the canonical submission field contract, ownership-aware decision contract, returned/resubmit endpoints, and all unrelated routes.
7. Wire Flutter screens to the canonical local endpoints and verify the complete workflow with multiple users and station scopes.
8. Keep readiness false until local identity lifecycle, permission matrix, complete observation workflow, and PostgreSQL tests are all complete.

## Status

- Local draft/submit/decision/submitted queue: implementation present on reference branch; not E2E verified.
- Returned queue/resubmit local services: missing.
- Self-review prevention inside local decision transaction: missing.
- Observation role-permission seed: intentionally absent pending approval.
- PostgreSQL-backed observation integration tests: missing in reviewed suite.
- Canonical local PostgreSQL DI: not implemented.
- Runtime/API source changes: none.
- SQL/schema/permission changes: none.
- Phone PostgreSQL changes: none.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
