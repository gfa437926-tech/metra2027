# METRA Flutter role journey and data traceability matrix

Date: 2026-12-16  
Audit baseline: `migration/remove-supabase-postgresql` (`feb561a8a182e055d7115446a6f5cff18cab0339`)  
Flutter workspace comparison: `feature/flutter-legacy-operations-workspaces` (`ee2280b75215d732c249228be053652c31210e14`)

## 1. Critical branch-integration finding

The PostgreSQL migration branch and the latest Flutter operations-workspaces branch are separate lines of work. The PostgreSQL branch's `mobile/metra_mobile/lib/features` contains only `authorities`, `forecast_centres`, `home`, `observations`, and `stations`. The Flutter workspace branch additionally contains `account`, `admin`, `climatol`, `data_recovery`, `legacy`, `notifications`, `reports`, `settings`, and `workspaces`.

The Flutter workspace branch does not contain the `database/local` baseline. The PostgreSQL branch does not contain the extra Flutter workspace modules. Neither branch alone is therefore the complete Flutter + local PostgreSQL release candidate. They must be reconciled by reviewed, selective integration, not by assuming that one branch contains the other. No merge is performed by this audit.

## 2. Role-to-permission-to-screen-to-route matrix

Important: the server is the authorization authority. A Flutter route being present or hidden is not an authorization check. All operational data and mutations must be rejected server-side unless account, membership, station assignment, individual permission grant, station status, and exact station scope are valid.

| METRA role | Explicit policy permissions | Relevant user journey / screen evidence | API / data path | Audit status |
|---|---|---|---|---|
| `observer` | `observation.create`, `observation.edit_own_draft`, `observation.submit` | Flutter observation form catalogue exists on the legacy-workspaces line; current PostgreSQL branch has no complete role-filtered workspace shell | `POST /api/v1/stations/{stationId}/observations`; server validator/submission service; PostgreSQL observation tables/RPC | API permission policy documented; end-to-end UI → API → SQL test not evidenced on the release branch |
| `station_head` | `observation.review`, `observation.return_for_correction`, `registrations.station.approve`, `users.station.view`, `users.station.manage` | Review queue, registration review, staff directory, assignment manager; review screen exists in current Flutter branch, other admin surfaces exist on workspace branch | Station observation queue/decision; registration stage-one decision; station users; assignment request/decision/revocation; station audit | Partial: API surfaces and permission checks exist; all screens and role journeys not unified or E2E verified |
| `station_auditor` | `observation.review`, `observation.return_for_correction` | Observation review workspace; current Flutter review screen supports approve/return controls but server remains authoritative | `GET /api/v1/stations/{stationId}/observations`; decision endpoint with exact station permission | Partial: screen and API exist; approve/return negative and positive tests for this role not evidenced here |
| `chief_auditor` | `observation.approve`, `observation.return_for_correction` | Chief-auditor approval journey is not shown as a distinct role-specific Flutter screen in current branch | Observation queue/decision API and PostgreSQL decision service | Incomplete: role-specific route/screen visibility and exact permission coverage must be tested |
| `network_director` | `stations.catalogue.review`; no observation permission | Station catalogue review/admin UI is on the Flutter workspace branch; not in the current PostgreSQL branch's visible home navigation | `POST /api/v1/stations/{stationId}/review`; catalogue review service and station audit transaction | Partial: API/policy exist; UI integration and role E2E remain |
| `statistics_director` | No observation permission in current allow-list | Reports/analytics workspace exists on Flutter workspace branch; the PostgreSQL branch home explicitly labels reports unavailable until verified source exists | No verified reporting API/data-query route in the current release branch evidence | Incomplete: do not expose operational report claims or fabricated metrics |
| `aftn_operator` | No observation permission in current allow-list | No distinct AFTN Flutter workspace or verified operational API surfaced in this audit | No verified AFTN route or SQL path surfaced | Not implemented / not evidenced; preserve deny-by-default |
| `system_admin` | `registrations.system.approve`, `users.station.view`, `users.station.manage`; no global bypass | Second-stage registration review, station-scoped users and assignments; relevant screens are split across workspace branch | System registration decision/audit; station users; assignment lifecycle; exact station permission service | Partial: server policy deliberately avoids global bypass; route/screen tests and first-admin bootstrap remain incomplete |

## 3. API route inventory verified in source

### Observations
- `POST /api/v1/stations/{stationId}/observations` — submission; source requires `observation.create`.
- `GET /api/v1/stations/{stationId}/observations` — station-scoped review queue.
- `POST /api/v1/stations/{stationId}/observations/{observationId}/decision` — approve/return decision; verify role-specific permission before execution.
- Validation endpoints exist; validation alone is not persistence or submission.

### Stations
- `GET /api/v1/stations` — directory; classic and automatic types are supported by the source contract.
- `POST /api/v1/stations/{stationId}/review` — catalogue review; requires `stations.catalogue.review`.

### Account, registration, authority access and administration
- `GET /api/v1/registration-roles`
- `GET /api/v1/account/registration-status`
- `POST /api/v1/registration-requests`
- `GET /api/v1/stations/{stationId}/registration-requests`
- `POST /api/v1/stations/{stationId}/registration-requests/{requestId}/decision` — stage one; `registrations.station.approve`.
- `GET /api/v1/stations/{stationId}/system-registration-requests`
- `POST /api/v1/stations/{stationId}/system-registration-requests/{requestId}/decision` — stage two; `registrations.system.approve`.
- Registration audit endpoints exist for each stage.
- Authority endpoints exist for listing authorities, roles/options, membership request/decision/revocation, permission-grant request/decision/revocation, access queue and audit.
- Station assignment endpoints exist for assignable roles, request, second-person decision and revocation; mutation routes require `users.station.manage`.
- `GET /api/v1/stations/{stationId}/users` and `GET /api/v1/stations/{stationId}/audit-log` require `users.station.view`.

## 4. Flutter screen evidence and known gaps

Current PostgreSQL branch:
- `MetraHome`: one shared navigation shell; home, station directory, forecast centres, observation review, authority access, reports placeholder, account settings.
- `ObservationReviewScreen`: refresh, queue, approve, return-for-correction with reason prompt.
- `StationDirectoryScreen`: station directory and station-related review/management entry points.
- `AuthorityAccessScreen`: documented as a read-only authority catalogue, not full authority membership/grant administration.
- Dashboard explicitly says live weather is disconnected.
- Reports/analytics explicitly says operational reports are not active until a verified approved-observation source is connected.
- The branch does not include Android or iOS runner directories; native mobile packaging is blocked.

Flutter workspace branch (not integrated into PostgreSQL release branch):
- `climatol/climatol_workspace_screen.dart`
- `reports/observation_reports_screen.dart`
- `legacy/legacy_operations_hub_screen.dart`
- `admin/station_administration_screen.dart`
- `account/account_hub_screen.dart` and `registration_request_screen.dart`
- `data_recovery`, `notifications`, `settings`, and `workspaces` modules.

These are source-presence observations only. A source file or screen shell does not prove complete form validation, save/submit behavior, API connectivity, database persistence, or permissions.

## 5. Required authorization test cases for every route

For every station-scoped read and mutation route, automate at least:
1. Correct role + active account + approved authority membership + approved current assignment + approved unrevoked current permission grant + approved active non-demo station → allow only the documented operation.
2. Same user with a different station ID → deny.
3. Missing/expired/revoked assignment → deny.
4. Missing/pending/expired/revoked permission grant → deny.
5. Pending/suspended/closed account → deny.
6. Pending/unapproved/demo/inactive station → deny.
7. Client-supplied actor ID, role, authority, or station owner does not override JWT identity or trusted DB scope.
8. A role with no listed permission (including `aftn_operator` for observation operations) → deny.
9. A stale expected status / duplicate decision / replayed registration decision → conflict or deny without duplicate side effects.
10. Unauthorized requests do not write audit or operational rows; successful state changes and their audit records commit atomically.

For registration approval, additionally verify two distinct reviewers, no self-review, correct stage order, station ID binding, and that stage-two approval creates only the permitted station assignment and account activation—not a global administrator bypass.

## 6. Required UI journey tests

For each role, execute sign-in → account-state gate → authority/station selection → role-specific home/navigation → permitted screen → valid operation → server response → persisted DB row → audit record (where applicable) → refresh/reopen and verify persisted state.

Also test that forbidden destinations are absent or read-only in the UI, but independently call the API to prove that hiding a button is not the only security control. Verify Arabic labels, empty states, loading, retry, validation errors, 401 refresh/replay, 403 permission denial, 404 wrong station/resource, and 409 stale-state conflicts.

## 7. Database verification requirements

The CI disposable PostgreSQL 17 service proves that the baseline migrations and their smoke verifiers run in CI. It is not the user's local Windows PostgreSQL instance and does not prove that it contains the expected real station/account/reference data.

On the local database, before calling it operational:
- Confirm PostgreSQL version, target database name, migration ledger and exact applied migration sequence.
- Verify required schemas, tables, primary/foreign keys, unique/check constraints, indexes, sequences, triggers and RLS/grants.
- Verify role catalogue and role-permission allow-list; verify no role has unintended wildcard/global grants.
- Verify station, authority, membership, assignment and individual permission-grant records, with statuses and validity windows.
- Verify observation types, catalogues, field definitions, validation rules and reference values.
- Execute parameterized SELECTs for each role's authorized station scope and denied cross-station scope.
- Execute isolated test transactions for insert/update/decision/audit and rollback; verify row counts and before/after values.
- Verify all API-called SQL functions/RPCs exist, signatures match, fixed search_path/SECURITY DEFINER behavior is reviewed where used, and execute privileges are restricted to the API database identity.
- Do not seed fake production data, modify the old database, or apply unreviewed migrations to a live database.

## 8. Exit criteria

Do not label the app complete or issue a final APK until:
- Flutter workspace modules are selectively integrated with the local PostgreSQL backend and all conflicts/contracts are resolved.
- Android native runner exists and a release APK is built and installed.
- Local identity lifecycle and secure bootstrap are complete; readiness returns 200 only after real dependency probes succeed.
- Each role has a reviewed screen/permission/API/SQL journey and positive + negative E2E evidence.
- Every exposed form has validation, draft, submit, server persistence, error recovery, and audit behavior appropriate to its workflow.
- Local Windows PostgreSQL smoke tests pass against the intended development DB.
- CI, integration tests, device E2E, and artifact checks pass on the same release commit.


## 9. Second Flutter branch role catalogue mismatch

The root-level Flutter branch `work/flutter-canonical-consolidation` contains a display/navigation catalogue in `flutter-app/lib/features/roles/role_workspace_catalog.dart`. It lists these client role codes:

`station_head`, `observation_dept_head`, `communications_head`, `networks_head`, `system_manager`, `forecaster`, `aftn_recipient`, `climatol_officer`, `register_uploader`, `electronic_auditor`, `audit_approver`, `ai_analyst`, `model_manager`, `model_approver`, `aftn_sender`.

The PostgreSQL branch's server allow-list instead documents:

`observer`, `station_head`, `station_auditor`, `chief_auditor`, `network_director`, `statistics_director`, `aftn_operator`, `system_admin`.

These codes are not interchangeable. Do not map them by Arabic title or guess. Some client workspaces describe future capabilities that the current server intentionally denies or has no endpoint for (AI, CLIMATOL, electronic auditor, AFTN sender/receiver, model manager). The catalogue screen is also a presentation inventory, not evidence of a server-derived authenticated role or a working route; repository search did not find a production navigation registration for `RoleWorkspacesScreen`.

### Required role reconciliation

1. Establish one canonical role code catalogue in PostgreSQL, with immutable role IDs and explicit permission grants.
2. For each proposed Flutter workspace role, map to an existing canonical role only when institutional policy explicitly authorizes equivalence; otherwise keep it as a proposed role awaiting migration approval.
3. Return the authenticated user's canonical role memberships and station scopes from a server endpoint; Flutter must not infer roles from local profile fields or hard-code them.
4. Build navigation from server-returned allowed capabilities, but still enforce every operation in API authorization.
5. Add tests proving each canonical role sees only its authorized workspace and cannot invoke unauthorized endpoints directly.
6. Do not mark AFTN, CLIMATOL, AI, recorder audit, image matching or model governance operational until both server contracts and persistence are implemented and tested.

This mismatch is a blocking integration issue between the two Flutter code lines and the PostgreSQL security policy.


## 10. Critical database seed discrepancy — observation roles are currently denied

A second pass of `database/local/004_seed_role_permissions.sql` found that the SQL seed explicitly does **not** insert observation permission mappings. It states that observation mappings are intentionally not seeded because no approved role-to-observation mapping exists in the checked-in source.

The actual seeded allow-list is therefore narrower than the role descriptions in the policy prose:

| Role | Actually seeded permissions |
|---|---|
| `station_head` | `registrations.station.approve`, `users.station.view`, `users.station.manage` |
| `network_director` | `stations.catalogue.review` |
| `system_admin` | `registrations.system.approve`, `users.station.view`, `users.station.manage`, `authority.access.review`, `authority.access.revoke` |
| `observer` | None |
| `station_auditor` | None |
| `chief_auditor` | None |
| `statistics_director` | None |
| `aftn_operator` | None |

**Consequence:** observation submit/review/approve API routes and Flutter screens exist in source, but the database authorization predicate will deny those operations until an approved policy mapping is added through a reviewed migration and individual grants are provisioned. The observation workflow must not be called operational. The Flutter role catalogue was corrected on the integration branch to reflect the actual seeded allow-list and to keep observation workspaces blocked.

This is a release blocker requiring an explicit institutional authorization decision. Do not infer or seed observation role mappings from the earlier descriptive matrix alone.
