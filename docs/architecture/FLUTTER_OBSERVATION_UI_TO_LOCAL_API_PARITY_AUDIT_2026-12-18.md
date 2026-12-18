# METRA Flutter Observation UI to Local API Parity Audit — 2026-12-18

## Scope

Static review of canonical Flutter observation screens and API client against the canonical API contract and the local PostgreSQL reference API composition. Reviewed `observation_review_screen.dart`, `returned_observation_editor.dart`, hourly/daily/phenomenon submission screens, `MetraApiClient` observation methods, canonical `Program.cs`, and reference local `Program.cs`.

No source, SQL, database, permissions, phone installation, CI, or deployment was changed or executed.

## Flutter workflow is connected to API client methods

The canonical Flutter UI is not a static mock for these observation paths:
- hourly, daily, and phenomenon screens call `submitObservation` and require a persisted receipt containing a non-empty observation ID;
- review screen calls `getReviewQueue`, `decideObservation`, and `getReturnedObservations`;
- returned editor loads the observation payload, displays the reviewer note, edits fields, and calls `resubmitObservation`;
- the client uses the canonical station-scoped routes and validates decision values/notes and queue limits before sending.

This confirms UI-to-client wiring by static inspection only; it does not prove successful runtime requests or persistence.

## Canonical API includes the full workflow

The canonical API registers and maps:
- observation validation;
- submission;
- decision;
- submitted review queue;
- returned queue;
- resubmission.

It also registers the Supabase implementations for submission, decision, resubmit, returned queue, and submitted queue. The canonical decision contract includes ownership loading and policy evaluation. The canonical submission endpoint enforces `ObservationFieldContract.ValidateSubmission`.

## Local PostgreSQL reference API is incomplete relative to the UI

The local reference `Program.cs` registers only local submission, decision, and submitted queue observation services and maps validation, submission, decision, and submitted queue endpoints. It does not register or map returned queue and resubmit endpoints/services.

Therefore, the Flutter review screen's second tab and "save and resubmit" action cannot complete against the reference local PostgreSQL API. The UI/API client route strings exist, but the local API routes do not. This is a concrete client-to-server contract gap, not a missing Flutter screen.

## Additional decision security gap

The reference local decision service does not implement canonical `GetOwnershipAsync` and does not compare the observation creator with the reviewer under the row lock. Porting it directly would weaken the canonical separation-of-duties contract. Implement the ownership contract and repeat the creator != reviewer check transactionally in the local service.

## Required next work

1. Implement local returned queue and resubmit services/routes matching the exact canonical route and response contract.
2. Ensure returned queue is constrained by both station ID and authenticated creator ID.
3. Implement resubmit with row lock, creator ownership, returned-state check, field-contract validation, permission checks, atomic payload/status update, and append-only audit event.
4. Extend local decision service with canonical ownership read and transaction-level self-review denial.
5. Preserve canonical submission field validation and exact Flutter response envelope.
6. Add PostgreSQL-backed HTTP tests for all three submission types, both queues, decision outcomes, self-review, station isolation, creator isolation, resubmit, idempotency, concurrent operations, and audit atomicity.
7. Verify Flutter UI against the local API with two users and multiple stations; do not treat static method calls as E2E completion.

## Status

- Flutter screen to API-client wiring: statically confirmed.
- Canonical API routes: present.
- Local PostgreSQL returned queue/resubmit: missing.
- Local PostgreSQL decision ownership parity: missing.
- End-to-end execution: not run.
- Runtime/API/Flutter source changes: none.
- SQL/permissions/phone DB: unchanged.
- CI/APK/release: not claimed.
- Merge/cherry-pick: none.
