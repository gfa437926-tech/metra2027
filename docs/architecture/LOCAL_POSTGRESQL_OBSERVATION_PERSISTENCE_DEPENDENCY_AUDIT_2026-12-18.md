# Observation persistence dependency audit — 2026-12-18

Target branch: `feature/local-postgresql-integration-port-2026-12-18`
Canonical branch: `integration/flutter-local-postgresql-2026-12-16`

Static source review only. No runtime build, integration test, SQL execution or
database change was performed in this review.

## 1. Current canonical observation persistence path

The canonical API registers these observation interfaces to Supabase-backed
services in `backend/Metra.Api/Program.cs`:

- `IObservationSubmissionService` → `SupabaseObservationSubmissionService`
- `IObservationDecisionService` → `SupabaseObservationDecisionService`
- `IObservationResubmitService` → `SupabaseObservationResubmitService`
- `IObservationReturnedQueueService` → `SupabaseObservationReturnedQueueService`
- `IObservationQueueService` → `SupabaseObservationQueueService`
- `IStationAuthorizationService` → `SupabaseStationAuthorizationService`

The queue service reads `public.metra_observations`; submission, decision and
resubmit invoke database RPCs. The canonical API has no Npgsql observation
persistence implementation registered for these interfaces.

## 2. Database object dependencies identified

The checked-in Supabase migration files define the following observation
persistence objects:

| SQL asset | Objects / behavior |
|---|---|
| `20261103164003_create_operational_observation_submission.sql` | `metra_observations`, append-only `metra_observation_audit_events`, `metra_submit_observation(...)` |
| `20261103215400_observation_review_decision.sql` | `metra_decide_observation(...)`, locked state transition and audit insert |
| `20261107021500_observation_resubmit_after_return.sql` | `metra_resubmit_observation(...)`, creator ownership and returned-state transition |
| Other station permission migrations | `metra_user_has_station_permission(...)` and the station/role/permission lifecycle it depends on |

The submission RPC also requires `station_catalogue`, `auth.users`,
`metra_user_has_station_permission`, and a database role with the specific
function/table grants.

## 3. Standalone PostgreSQL readiness finding

The canonical repository's `database/README.md` describes `database/` assets
as seed assets for the new Supabase project. On the canonical branch,
`database/migrations` contains files 003–029 for station and authority
permission workflows, while `database/local` is absent.

The observation schema and RPC definitions reviewed above are under
`supabase/migrations`, not an approved standalone PostgreSQL baseline. Those
SQL assets reference Supabase-specific `auth.users`, roles and permission
objects. They are not a safe ready-to-run migration set for the Android
PostgreSQL instance.

The verified phone database therefore remains an installation-test database,
not a deployed METRA operational schema. Do not run these Supabase migrations
or the 003–029 sequence against the phone database.

## 4. Existing Npgsql scope

Canonical `Program.cs` selects Npgsql implementations only for:
- equipment fault operations, when `ConnectionStrings:MetraOps` is configured;
- support incident operations, when `ConnectionStrings:MetraOps` is configured;
- manual archive ledger, when `ConnectionStrings:MetraOps` is configured.

This is a partial operations adapter, not a complete PostgreSQL runtime. The
observation workflows and core station authorization remain Supabase-backed.
The Npgsql ops session policy migration is scoped to equipment faults and
support incidents, not the observation tables.

## 5. Required blockers before observation port

- [ ] Approve and design a standalone PostgreSQL baseline for users, station
      catalogue, station assignments, roles, permissions and account states.
- [ ] Replace Supabase `auth.users` references with a reviewed local identity
      model; do not emulate Supabase auth tables without a migration plan.
- [ ] Design least-privilege runtime roles and grants; do not elevate
      `metra_app` or reuse it as a superuser.
- [ ] Port station permission evaluation with equivalent fail-closed semantics.
- [ ] Port observation table constraints, idempotency, append-only audit and
      transaction/locking behavior.
- [ ] Port queue, decision and resubmit queries with station and ownership
      isolation enforced by the server/database.
- [ ] Add disposable-PostgreSQL integration tests for every transition and
      cross-station/unauthorized cases.
- [ ] Only then register Npgsql services and enable readiness.

## 6. Implementation decision

Do not port observation SQL directly from Supabase migrations and do not
register a placeholder Npgsql service. The correct next deliverable is an
approved standalone schema and identity/permission design, followed by a
vertical-slice implementation with database integration tests.

## Safety and non-actions

No SQL was executed. The Android PostgreSQL database, roles, grants, schema,
and data were not changed. No source implementation was changed, no branch
was merged, and no APK or end-to-end success is claimed.
