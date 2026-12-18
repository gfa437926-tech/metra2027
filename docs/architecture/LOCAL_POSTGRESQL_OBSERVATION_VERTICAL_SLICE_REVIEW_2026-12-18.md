# Local PostgreSQL observation vertical-slice re-review — 2026-12-18

Canonical branch: `integration/flutter-local-postgresql-2026-12-16`
Reference implementation branch: `migration/remove-supabase-postgresql`
Working branch: `feature/local-postgresql-integration-port-2026-12-18`

This is a static source review. No build, test execution, SQL execution, database
mutation, merge, cherry-pick, or APK build was performed.

## Correction and important discovery

The previous dependency audit correctly found that the canonical branch has no
local PostgreSQL observation adapter and that Supabase migrations are not a
standalone PostgreSQL install path. A further review of the separate
`migration/remove-supabase-postgresql` branch found that it already contains
part of a standalone observation implementation and a local baseline. This
does not make that branch safe to merge wholesale or make its schema installed
on the Android database.

## Existing local schema assets on the reference branch

`database/local/002_core_baseline.sql` creates:
- `public.metra_observations` with station FK, observation-type/status
  constraints, JSON-object and 64 KiB payload constraints, idempotency
  uniqueness, and station/status and creator indexes;
- `public.metra_observation_audit_events` with constrained event/status
  values and an append-only trigger;
- `public.metra_user_has_station_permission(...)` and related authority
  permission predicates.

These are standalone PostgreSQL objects, distinct from the Supabase migration
files. The baseline is guarded to the exact `metra_local` database.

## Existing local API adapter on the reference branch

`backend/Metra.Api/Infrastructure/LocalPostgresObservationServices.cs`
contains:
- `LocalPostgresObservationSubmissionService`: transactional insert, duplicate
  idempotency replay check, create/submit permission checks, audit insert;
- `LocalPostgresObservationDecisionService`: station-scoped row lock,
  permission check, submitted-state transition, audit insert;
- `LocalPostgresObservationQueueService`: bounded submitted queue query.

`LocalPostgresStationAuthorizationService.cs` calls the local SQL permission
predicate and returns false when configuration, function execution, or database
access fails.

The reference branch's `Program.cs` registers these services. The canonical
branch's `Program.cs` does not; it continues to register Supabase services.
The reference branch's Program also sets `LocalIdentityLifecycleReady = false`
and keeps readiness closed.

## Critical authorization blocker discovered

`database/local/004_seed_role_permissions.sql` explicitly states that
observation permission mappings are not seeded because no reviewed mapping is
present in the checked-in source. It therefore does not seed:
- `observation.create`
- `observation.submit`
- `observation.approve`
- `observation.return_for_correction`

The local station permission predicate requires both an active role mapping
and an approved individual permission grant. Consequently, the presence of
the observation tables and Npgsql service code alone does not make observation
operations usable: they correctly fail closed until a reviewed role mapping
and grant lifecycle are provided.

Do not add these permissions to a role speculatively and do not grant them to
any user as a shortcut. Their assignment must be based on the approved METRA
role/authority matrix and tested separation-of-duties rules.

## Missing workflow coverage on the reference branch

The local Npgsql service file implements submission, decision, and the
submitted queue only. It does not implement:
- resubmission of a returned observation;
- the returned-observation queue for the creator;
- the canonical submission field-contract validation integration in the
  persistence path as an independently demonstrated end-to-end flow.

The reference branch's observation tests directory contains request-guard
tests only (decision, queue, submission and validation guards). No local
PostgreSQL observation integration test suite was found in that directory.
This review does not claim the transaction code has been executed against
PostgreSQL.

## Safe next implementation sequence

1. Obtain/confirm the authoritative METRA role-to-permission matrix for
   observation creation, submission, review, approval and return.
2. Add tests for the matrix and negative cases before any role-permission seed.
3. Add local Npgsql returned-queue and resubmit services while preserving
   creator ownership, exact station scope, returned-state check, row locking,
   append-only audit and atomic transaction semantics.
4. Add PostgreSQL integration tests using a disposable test database for
   idempotency replay/conflict, unauthorized users, cross-station IDs,
   concurrent review, return/resubmit, audit immutability and permission
   revocation/expiry.
5. Bring only reviewed implementation files into the canonical
   `flutter-app` backend branch; preserve canonical endpoint contracts,
   `ObservationFieldContract.ValidateSubmission`, and all unrelated routes.
6. Keep readiness false until identity bootstrap, recovery, account lifecycle,
   and every registered dependency are complete.

## Safety boundary

Do not run the reference branch's local SQL files on the phone database as part
of this code review. The phone's verified `metra_local` currently contains
installation-test data only. Do not modify its schema, roles, grants or data.
Do not merge or cherry-pick the divergent reference branch wholesale.
