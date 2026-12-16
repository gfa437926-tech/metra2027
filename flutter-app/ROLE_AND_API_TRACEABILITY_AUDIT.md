# Flutter Role, Route and Data Traceability Audit

Audit date: 2026-12-17  
Audited branch: `work/flutter-canonical-consolidation`  
Audited source baseline: `304d13e86dc1f39511aa937bd8d0a1c9d6d624ee`; latest Flutter test changes: `272ed5e78f28b04f348d38cc040e89f96acd3010`  
Canonical client: `flutter-app/` (Android Flutter; Angular is not the deliverable)

## Executive result

This is a source-level traceability audit plus a read-only inspection of one connected active Supabase project, not a claim of production acceptance. Earlier Flutter commit `304d13e` passed CI including a debug APK build. On latest Flutter commit `272ed5e`, `flutter pub get`, `flutter analyze`, and the complete `flutter test` step have passed; Android debug APK build is still running and no artifact is available yet. Backend CI passed on the previously audited backend source tree, which has not changed in the later Flutter-only commits. A complete per-role live-account E2E run, authenticated CRUD against the intended target database, signed Release APK and physical-device test remain unproven.

## Flutter navigation and authorization chain

1. `MetraHome` is the operational home/navigation entry point.
2. Selecting a station clears previously loaded capabilities, requests `GET /api/v1/stations/{stationId}/capabilities`, and keeps protected actions unavailable while loading or if the request fails.
3. The client rejects a capability response whose `stationId` differs from the requested station.
4. Home action cards use server-returned capability booleans. Observation create/review, returned observations, station registration review, catalogue review, station assignments and station audit are capability-gated.
5. Each protected backend operation is expected to re-check authorization at its API boundary; client visibility is not the security boundary.
6. Authority access is a separate scope: the Flutter screen loads the authority list, requests authority capabilities for the selected authority, and gates review/revocation queues and audit. Self-service membership/permission requests are intentionally available without authority-review permission.
7. `RoleWorkspaceCatalog` is informational and fail-closed. It is not a complete route dispatcher for every role.

## Verified route families

The Flutter API client contains calls for these route families, and corresponding backend endpoint declarations were found in the audited source tree:

| Flutter operation family | Backend endpoint source | Trace result |
|---|---|---|
| Station capabilities and station directory | `Users/StationCapabilitiesEndpoints.cs`, `Stations/StationDirectoryEndpoints.cs` | Declaration found |
| Station catalogue review | `Stations/StationCatalogueReviewEndpoints.cs` | Declaration found |
| Observation create and review queue | `Observations/ObservationSubmissionEndpoints.cs`, `ObservationQueueEndpoints.cs` | Declaration found |
| Returned observation queue and resubmit | `ObservationReturnedQueueEndpoints.cs`, `ObservationResubmitEndpoints.cs` | Declaration found |
| Observation phenomenon validation | `ObservationValidationEndpoints.cs` | Declaration found |
| Forecasting station profile and comparison | `Forecasting/ForecastingEndpoints.cs` | Declaration found |
| Equipment faults | `Maintenance/EquipmentFaultEndpoints.cs` | Declaration found |
| Support incidents | `Support/SupportIncidentEndpoints.cs` | Declaration found |
| Station user directory, assignment, audit | `Users/StationUserDirectoryEndpoints.cs`, `StationAssignmentEndpoints.cs`, `StationAuditEndpoints.cs` | Declaration found |
| Authority memberships, grants, queues, audit, capabilities | `Users/AuthorityAccessEndpoints.cs` | Declaration found |
| Registration submission and role options | `Users/RegistrationSubmissionEndpoints.cs` | Declaration found |
| Manual archive confirmations | `Archive/ManualArchiveEndpoints.cs` | Declaration found |

"Declaration found" means a route declaration exists in source. It does not prove every request/response field is contract-compatible, that the route is reachable in a deployed API, or that the database function/table is deployed.

## Permission enforcement observed

- Station capability endpoint returns a fixed allow-list of ten station permissions and obtains each decision from the server authorization service.
- Station assignment endpoints require `users.station.manage`; station user directory and audit require `users.station.view`.
- Equipment fault endpoints require `equipment_fault.create` or `equipment_fault.read`.
- Support incident endpoints require `support_incident.create` or `support_incident.read`.
- Archive endpoints require `archive.read` or `archive.confirm`.
- Registration review endpoints distinguish station-stage permission `registrations.station.approve` from owner-authority/system-stage permission `registrations.system.approve`.
- Observation submission requires `observation.create`; returned/resubmit paths require `observation.submit`; review/decision paths perform server-side authorization checks.
- Authority access uses server-side `metra_user_has_authority_permission` checks for `authority.access.review` and `authority.access.revoke`.
- Missing or unavailable authorization configuration is treated as unavailable/denied rather than granting access.

## Role coverage status

The Flutter catalog contains 21 role codes, while the reviewed baseline SQL seed contains eight base roles. The source-level permission mappings are distributed across numbered migrations; the seed count alone is not the full permission matrix. A role row is not an effective grant: active account, approved membership/assignment, role-to-permission mapping, individual approved grant, time validity and station/authority scope all matter.

| Role / group | Current source evidence | Operational acceptance |
|---|---|---|
| `observer` | Catalogued; no effective observation permission demonstrated in reviewed baseline mappings | Not accepted |
| `station_head` | Station registration review and scoped user/assignment management are represented in migrations/catalog | Partial; live grant and E2E not proven |
| `station_auditor`, `chief_auditor` | Catalogued; observation/audit permission matrix not demonstrated | Not accepted |
| `network_director` | Station catalogue review mapping exists | Partial; live grant and E2E not proven |
| `system_admin` | System registration review and selected authority-access mappings exist | Partial; no default national scope |
| `statistics_director`, `aftn_operator` | Catalogued but no complete active capability/route contract established | Not accepted |
| `forecaster`, `aftn_recipient`, `climatol_officer`, `communications_head`, `networks_head`, `observation_dept_head`, `register_uploader`, `electronic_auditor`, `audit_approver`, `ai_analyst`, `model_manager`, `model_approver`, `aftn_sender` | Catalogued; workspace test marks unregistered aliases as blocked until contracts exist | Not accepted |

The Flutter test suite contains catalog assertions and screen-level tests, but no dedicated complete `MetraHome` route-composition test covering every role from authenticated account through persisted scope and database effects.

## Known feature gaps / non-claims

- The home navigation's maintenance/support page is currently an informational locked page, not a complete end-user workflow.
- CLIMATOL, AFTN, electronic audit, AI image analysis and record-image matching are not accepted as operational features until actual server contracts, permissions, persisted data and E2E tests exist.
- A successful Flutter debug build does not prove Release signing, installability on a real device, or production readiness.
- Backend CI uses disposable PostgreSQL and does not prove that all numbered `database/migrations/003..029` and `supabase/migrations/` are applied to the hosted target.
- `database/scripts/apply_new_metra_migrations.sh` applies `supabase/migrations/*.sql`; it does not apply the separate numbered `database/migrations/003..029` stream.
- The connected active Supabase project was queried read-only for metadata and exact counts of selected legacy tables, as documented above. This is not evidence that it is the intended deployment target, nor that authenticated application CRUD or row persistence works through the METRA API. No connection to the user's local PostgreSQL 17 database was made. No EXPLAIN plan or complete production CRUD lifecycle was run.
- Manual archive may use an in-memory implementation when MetraOps is not configured; that mode is not durable across API restarts.

## Additional Flutter authorization regression coverage

A new widget test file, `flutter-app/test/metra_home_authorization_test.dart`, exercises the actual home navigation path: open station directory, select a station, load server capabilities, then open the More workspace. It asserts that (a) no operational action appears when every station capability is false, (b) a network-director-like capability set exposes only station catalogue review, and (c) a 503 capability-service failure keeps actions hidden. These tests have now passed in Client CI run `49922781676` on commit `272ed5e`. The same run's Flutter Analyze and complete Flutter test steps are successful; its Android debug APK build is still in progress. The earlier failed test run `49922327880` is superseded by this successful test run.

The home navigation and station comparison screen labels were also corrected from forecasting terminology to `بيانات المحطات` / `دليل المحطات والمقارنة`, because the current screen reads the approved station catalogue, coordinates and elevation and performs geographic comparisons; it does not provide a forecast product. The underlying legacy API route prefix remains `/api/v1/forecasting/` pending an approved server contract migration.


## Read-only inspection of the connected Supabase projects (2026-12-17)

The connected account exposes two projects:
- `metra2027-angular`: status `INACTIVE`; database operations were not attempted against this paused project.
- `INSERT`: status `ACTIVE_HEALTHY`, PostgreSQL 17.6. This project contains legacy METRA-style tables. Its name/ref does not establish that it is the intended current deployment target, so findings below are scoped to this connected active project only.

Read-only metadata inventory of its `public` schema found 24 ordinary tables. Only `fieldclimate` and `fieldclimate_stations` had RLS enabled; the other 22 tables had RLS disabled. The security advisor independently reported 22 critical `rls_disabled_in_public` findings and 11 critical `policy_exists_rls_disabled` findings. Metadata inspection also showed `anon` and `authenticated` grants including SELECT, INSERT, UPDATE and DELETE on the 22 RLS-disabled tables. Consequently, policies defined on those tables are not currently enforcing row-level restrictions. Do not treat this as a safe production security posture.

The 22 RLS-disabled tables are:
`activity_log`, `agricultural_reports`, `climate_reports`, `daily_reports`, `equipment_failures`, `hourly_reports`, `it_problem_reports`, `rainfall_reports`, `registration_queue`, `reminders`, `report_limits`, `sessions`, `soil_temperatures`, `stations`, `system_backups`, `system_stats`, `telecom_failures`, `user_messages`, `user_traffic`, `users`, `weather_phenomena`, `weather_records`.

Read-only exact row counts confirmed data is present in the legacy tables: `stations=29`, `hourly_reports=38039`, `daily_reports=4491`, `climate_reports=1754`, `registration_queue=191`, `users=160`, `weather_phenomena=65`, `soil_temperatures=984`. Counts do not establish data correctness or current app compatibility.

The security advisor also reported 11 `SECURITY DEFINER` views in `public`: `active_phenomena`, `classic_public_climate_reports`, `classic_public_daily_reports`, `classic_public_hourly_latest`, `classic_public_hourly_latest_all`, `classic_public_hourly_reports`, `classic_public_soil_temperatures`, `classic_public_weather_phenomena`, `fieldclimate_public_latest_readings`, `fieldclimate_public_readings`, and `fieldclimate_public_stations`. These require a separate access review because views may bypass underlying RLS unless configured for invoker security or otherwise protected.

The active connected project's recorded migration list contained only eight `fieldclimate` / classic-station read-view migrations (versions beginning `20261101...`); it did not establish that the current METRA role/authority migration stream is deployed there. The inactive `metra2027-angular` project was not restored or modified. No migration, grant, policy, table, view, row or secret was changed. No user-level records were read.

**Required security remediation is deliberately not auto-applied.** Enabling RLS alone can block existing application flows; first map the intended role/scope policies, then test them in an isolated database and obtain explicit approval before applying any production DDL or grants.

## Required acceptance work before calling the app complete

1. Generate a machine-checked request/response contract matrix for every Flutter API call, including method, route, DTO, status codes, validation and server authorization policy.
2. Reconcile all 21 client roles against server role rows, role-permission mappings, individual grants, active memberships/assignments and validity windows in the actual target database.
3. Add authenticated integration tests for each supported role, including no-permission, expired, revoked, missing assignment, wrong station, wrong authority and mismatched capability scope.
4. Run the complete observation lifecycle against a disposable database: draft/create, submit, read, review, approve/return, resubmit, idempotency, audit and rollback.
5. Inventory the actual target database's tables, columns, constraints, indexes, functions/RPCs, grants and RLS policies, then compare with both migration streams. Do not apply migrations or change production data without explicit approval.
6. Verify the configured API readiness and authenticated CRUD operations against the selected deployment target (Supabase-backed or local PostgreSQL-backed); do not mix their authentication contracts.
7. Produce a signed Android Release APK, install it on a real Android device, and complete a role-based smoke-test run.

## Safety

No migration, schema, RLS, RPC, permission grant, production data, or branch merge was changed as part of this audit.


## Superseding verification update — 2026-12-17

This section supersedes any earlier statement in this file that the Android build was still running or that no APK artifact was available.

- Current branch HEAD: `527bae70c9347c2599fbdf0cd198d6275ce61dce`.
- The only commit after the application/CI source commit `5f00ac38cb05bc77ee5819d32778d0341b4c1cff` is a documentation-only change to `docs/FLUTTER_ANDROID_BUILD_AND_ROLE_DB_AUDIT_2026-12-16.md`; no Flutter, backend, migration or database source changed in that final step.
- Client CI run [49923394232](https://github.com/gfa437926-tech/metra2027/actions/runs/49923394232) completed successfully on the application source commit: dependency resolution, analyzer, all **115 Flutter tests**, Android debug APK build, and artifact upload passed. The Angular job was skipped by design.
- The APK artifact is `metra-flutter-android-debug-config-shell` (artifact ID `17057301478`). It is a debug configuration shell, not a signed production release; deployment URL/key values were not embedded. No physical-device installation or live authenticated login was verified.
- Backend CI run [49907784265](https://github.com/gfa437926-tech/metra2027/actions/runs/49907784265) passed the API/domain test suite (451 tests), SQL contract checks, container smoke checks, and isolated PostgreSQL operations/RLS station-isolation tests. This is not proof that every domain migration or the user's local PostgreSQL instance is deployed and working.

The role and database limitations described above remain release blockers: the Flutter role catalogue has 21 workspace codes, but only a subset has server-backed operational permissions and complete navigation journeys. No production database schema, RLS, RPC, grant, migration or row was changed. The connected active Supabase project named `INSERT` remains unconfirmed as the intended METRA2027 target; its previously recorded RLS/security findings must not be silently treated as an approved production target.
