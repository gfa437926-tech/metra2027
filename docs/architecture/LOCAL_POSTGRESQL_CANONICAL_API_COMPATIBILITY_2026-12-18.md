# Canonical API surface compatibility matrix — 2026-12-18

Target: `feature/local-postgresql-integration-port-2026-12-18`
Canonical source: `integration/flutter-local-postgresql-2026-12-16`
Reference implementation: `migration/remove-supabase-postgresql`

This is a static GitHub source inventory. It is not a runtime test and does not
claim that any endpoint is PostgreSQL-ready.

## Route groups present in the canonical API but absent from the migration branch

| Canonical feature | Canonical files | Migration branch status | Consequence |
|---|---|---|---|
| Observation resubmission | `ObservationResubmitEndpoints.cs` | Missing | Returned observations cannot complete the canonical resubmit path using the old branch as-is. |
| Returned observation queue | `ObservationReturnedQueueEndpoints.cs` | Missing | Reviewer/observer returned-work queue is not ported. |
| Equipment faults | `Features/Maintenance/EquipmentFaultEndpoints.cs` | Entire Maintenance feature directory missing | Fault operations would disappear if old Program.cs is copied wholesale. |
| Support incidents | `Features/Support/SupportIncidentEndpoints.cs` | Entire Support feature directory missing | Incident operations would disappear if old Program.cs is copied wholesale. |
| Forecasting endpoints | canonical Program maps `MapForecastingEndpoints()` | No Forecasting feature directory in old branch | Forecasting-related API surface is not represented in the migration branch. |
| Manual archive ledger | canonical Program maps `MapManualArchiveEndpoints()` and registers ledger service | No matching archive feature or persistence adapter in old branch | Archive workflow would be lost. |

## Route groups with matching endpoint source files but incompatible service wiring risk

The following endpoint files exist in both branches and are candidates for
interface-by-interface review, not automatic copying:

- Observation validation, submission, decision and submitted queue.
- Station directory and station catalogue review.
- Registration submission and review.
- Station user directory and station audit.
- Station assignment and authority access.

Even where filenames match, compare method signatures, request/response DTOs,
authorization policies, SQL functions, audit behavior and null/error semantics
before changing dependency injection.

## Authentication contract

The canonical Flutter client expects:
- `POST /api/v1/auth/login`
- `POST /api/v1/auth/refresh`
- `POST /api/v1/auth/logout`

The migration branch includes matching route names and response generation.
However, readiness in its `Program.cs` is deliberately disabled by
`LocalIdentityLifecycleReady = false`. Do not remove this fail-closed guard
until first-account provisioning, password recovery, account-state lifecycle,
runtime role permissions, and full authorization integration tests are complete.

## Security and compatibility findings

1. Canonical API currently registers Supabase-backed implementations for most
   operational interfaces, while equipment faults/support incidents can select
   Npgsql only when a separate `MetraOps` connection string exists. This is a
   hybrid mode, not a complete standalone PostgreSQL mode.
2. Migration branch uses Npgsql 10.0.0; canonical branch pins Npgsql 9.0.3.
   Do not change package major version without build/test verification against
   the repository's .NET 10 target and deployed PostgreSQL versions.
3. Migration branch Program.cs has a narrower feature map than canonical. A
   wholesale replacement is a functional regression.
4. Migration branch does not contain canonical JWT configuration class
   `Security/MetraJwtBearerConfiguration.cs`; it configures local JWT validation
   inline. Authentication provider selection must be explicit and must not
   accidentally permit Supabase and local tokens in the wrong mode.
5. Migration branch's local identity SQL is not installed on the Android phone.
   The phone database is still only the verified installation-test database.

## Porting acceptance checklist

- [ ] Preserve every canonical route and endpoint name.
- [ ] Port observation resubmit and returned queue service contracts and tests.
- [ ] Implement PostgreSQL-backed equipment fault and support incident services.
- [ ] Preserve forecasting endpoint contracts and define verified local persistence/source behavior.
- [ ] Preserve manual archive ledger persistence and its approval boundary.
- [ ] Match all DTOs and response semantics to canonical Flutter callers.
- [ ] Run API integration tests against disposable PostgreSQL.
- [ ] Run Flutter contract/widget tests plus end-to-end login, refresh, logout,
      station scope and operational submission/review journeys.
- [ ] Keep readiness HTTP 503 until every required adapter and identity lifecycle
      component is configured and a real database round-trip succeeds.

## Non-actions

No application source code, SQL, role, grant, schema, seed or data was changed in
this round. No database was modified. No branch was merged or rebased. No APK
or end-to-end pass is claimed.
