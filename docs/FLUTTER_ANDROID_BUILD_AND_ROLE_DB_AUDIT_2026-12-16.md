# Flutter Android build and role/database audit — 2026-12-16

## Scope and immutable evidence

- Repository: `gfa437926-tech/metra2027`
- Audited branch: `work/flutter-canonical-consolidation`
- Branch HEAD observed during audit: `7d03ee116adcd2f9f624ca766acb091256a4c155`
- CI run: `49891269704`
- CI result: Flutter job completed successfully. `flutter pub get`, `flutter analyze`, `flutter test`, Android debug APK build and artifact upload all succeeded. Angular job was skipped by branch condition and is outside this Flutter deliverable.
- CI test suite: 35 Flutter test files are present in the repository tree; the completed run reported 96 passing tests in the earlier inspected run. This audit does not claim device/integration tests.
- Artifact: `metra-flutter-android-debug`, APK extracted and verified as an Android package, 162,201,660 bytes (about 155 MiB). SHA-256: `c5a382545cccb0f9e4e0cfd7f96449562ad34603254c0d4cc116916924e0fd1e`.
- This is a DEBUG APK, not a signed production/release build. No physical Android device installation or runtime acceptance test was performed.

## Flutter feature inventory

The Flutter source tree contains feature areas for account, admin, AFTN, AI, authentication, Climatol, electronic auditor, forecasting, home, maintenance, matching, observations, operations, reports, roles, specialist units, and stations.

Presence of a feature folder or screen is not proof of an end-to-end feature. The following source-level boundaries were verified:

| Area | Verified state | Release implication |
|---|---|---|
| Observation create/review/return | Flutter screens and API client exist; server endpoints and permission checks exist in ASP.NET | Requires end-to-end authenticated tests for each role and station scope |
| Station directory/catalogue review | Flutter/API/server route and policy documented | Requires live API/database verification and negative cross-station tests |
| Registration and station assignments | Screens/routes and two-stage approval controls exist | Real identity, self-approval, expiry and revocation tests still required |
| Authority access | Screens and server routes exist; authority membership/grant lifecycle described in docs | Real-user and cross-authority tests outstanding |
| Reports/history/archive | Screens and API reads exist; some archive paths are local/in-memory unless PostgreSQL is configured | Durable persistence and real data-source verification outstanding |
| AI | Workspace is a governed UI shell; analysis execution is disabled until a server AI Gateway exists | Not operational AI |
| Climatol | Station catalogue can be loaded; homogenization execution is explicitly gated | Not an operational Climatol pipeline |
| Electronic auditor / paper registers / logger charts / record-image matching | UI structures and workflow descriptions exist; upload, OCR/extraction, comparison and decisions are disabled pending approved APIs/storage | Not an operational audit/image-processing feature |
| AFTN | Inbox/outbox/composer shell; local preview only; server channel and sending disabled | No live AFTN message transport |
| Specialist units | Form shells can show local previews; save/send is disabled until field contracts and APIs are approved | Not operational data-entry workflows |

## Role and permission traceability

The role workspace catalogue contains 21 workspace codes. It explicitly says it is a navigation/status catalogue and that the server remains the source of truth for permissions. Several listed workspace codes are product workspaces, not permissions proven to exist in the backend allow-list.

The checked server role policy currently documents these operational mappings:

| Backend role | Server allow-list permissions |
|---|---|
| observer | observation.create, observation.edit_own_draft, observation.submit |
| station_head | observation.review, observation.return_for_correction, registrations.station.approve, users.station.view, users.station.manage |
| station_auditor | observation.review, observation.return_for_correction |
| chief_auditor | observation.approve, observation.return_for_correction |
| network_director | stations.catalogue.review only; no observation permission |
| statistics_director | no observation permission |
| aftn_operator | no observation permission |
| system_admin | registrations.system.approve, users.station.view, users.station.manage; no observation permission and no global bypass |

For protected station actions the server policy requires an active account, approved authority membership, approved current station assignment, approved/unrevoked/time-valid individual permission grant, and an approved active non-demo station. The station assignment workflow is limited to observer and station_auditor; it does not let a station manager assign privileged roles.

The following workspace codes are present in Flutter's role catalogue but are not proven as enabled server roles/permissions by the checked role matrix: observation_dept_head, communications_head, networks_head, system_manager, forecaster, aftn_recipient, climatol_officer, register_uploader, electronic_auditor, audit_approver, ai_analyst, model_manager, model_approver, aftn_sender. Their UI must remain explicitly unavailable/read-only until approved server roles, permissions, API contracts and tests exist.

## Backend and database findings

- `backend/Metra.Api/Program.cs` still configures Supabase URL/Auth as the default identity and core data path.
- The API uses Supabase/PostgREST adapters for station authorization, observation submission/decision/queues, station directory, registrations, station users/audit, station assignments and authority access.
- Npgsql is selected only for equipment faults and support incidents when `ConnectionStrings:MetraOps` is configured. Manual archive uses Npgsql when configured, otherwise an in-memory ledger.
- The readiness endpoint probes Supabase station directory. When MetraOps is configured it also checks the Npgsql connection, but that does not mean the whole METRA domain has migrated to local PostgreSQL.
- CI database tests against disposable PostgreSQL are not evidence that the user's Windows PostgreSQL instance is connected, has the required schema/data, or is queried by the running app.
- No local Windows database connection was made in this audit. No production/legacy database, schema, RLS, RPC or migration was changed.

## Release blockers / required next verification

1. Complete a single canonical Flutter Android project with committed Android runner/wrapper files and stable application ID/signing configuration. The CI currently generates Gradle wrapper support files at build time.
2. Define and test authenticated role journeys against a seeded non-production database: login/account state, role membership, station assignment, permission grant validity, station scoping, positive and negative API responses, audit records and revocation.
3. Decide and implement the approved local PostgreSQL architecture for identity, station catalogue, observations, review, registration, assignments, authorities and audit. Current source remains Supabase-first for most of those domains.
4. Add repository/SQL contract tests for every API read/write and verify indexes, transaction boundaries, constraints, RLS/grants and parameterized queries against a disposable PostgreSQL database.
5. Connect the app to a real test API and database, then run integration tests for every operational role and cross-station denial.
6. Wire and validate real upload/storage, OCR/image matching, logger-chart extraction, Climatol worker, AI gateway, AFTN transport and report generation before describing those modules as complete.
7. Run APK installation and smoke tests on a physical Android device/emulator, then build a signed release APK/AAB only after the above gates pass.

## Release decision

**Flutter debug APK build: PASS. Flutter analyze/test CI: PASS. Overall product release: NOT READY.**

The APK is a runnable debug package, but the evidence does not establish complete role journeys, full local PostgreSQL operation, production identity, live AI/Climatol/AFTN/image workflows, or on-device acceptance. Keep the product status honest; do not represent scaffolded screens as finished operational functions.

## Additional UI authorization finding (verified after the initial write)

- `MetraAuthGate` authenticates with Supabase and checks `GET /api/v1/account/registration-status`; an active account is then passed to `MetraHome`.
- The active account gate does not load an effective-permissions/capabilities document for the signed-in user.
- `MetraHome` builds a fixed `_MoreMenuPage` containing observation review, operations, phenomena, registration, daily entry, status, reports, electronic auditor, specialist shells, AI, Climatol, role catalogue, authority access, AFTN, record matching and account settings. These entries are not filtered by server-returned role/permission data.
- The role workspace catalogue itself is informational and explicitly does not grant access. It shows all 21 workspace cards to any user who opens it.
- Backend authorization remains the security boundary for protected API calls, so this is not evidence that a user can successfully perform every operation. It is, however, a confirmed role-specific screen-visibility/usability gap: a user can be shown screens they cannot use, and some shells are intentionally non-operational.
- No effective-capabilities endpoint or equivalent role-to-navigation integration was found in `MetraApiClient` during this audit. A safe implementation requires a server-authored capabilities response scoped to the authenticated user and station, then UI filtering from that response. Do not infer permissions from a client-side role label or hard-code a broader allow-list.

## Updated release decision

The APK and CI build remain successful. Role-specific screen visibility is **not complete**. API-side permission enforcement is documented, but UI navigation is currently a fixed menu and must be wired to server-authored effective permissions before claiming role journeys are complete.

## APK configuration gate

- The CI build command currently invokes `flutter build apk --debug` without `--dart-define` values.
- `main.dart` displays `MetraConfigurationScreen` unless both `METRA_SUPABASE_URL`, `METRA_SUPABASE_PUBLISHABLE_KEY`, and a valid `METRA_API_BASE_URL` are supplied at build time.
- Therefore the verified APK is a valid Android package and a useful installation/build smoke artifact, but it is **not preconfigured for sign-in or live API use**. It opens the configuration gate until deployment-specific values are provided.
- The CI artifact has been renamed to `metra-flutter-android-debug-config-shell` so its unconfigured status is explicit.
- No endpoint, Supabase project, publishable key, production secret or local database connection string was invented or embedded in the APK.

## Final Flutter CI verification after artifact-label correction

- CI run: `49896520625` — `completed` / `success`.
- Tested source commit: `9189fdf2e6ae0712967be29b2ae8bb8c965bcfda`.
- Flutter analyze, Flutter tests, Android debug APK build and upload all completed successfully; Angular was skipped.
- Artifact: `metra-flutter-android-debug-config-shell` (artifact ID `17045972341`).
- Downloaded and re-extracted APK: Android package, 162,201,660 bytes.
- SHA-256 of this final artifact: `9eaceed907922936c511b4b7564c64aa867857c0e5c1868adcb2203579730546`.
- Branch HEAD at the time of this update: `c1cd64bdef9abc9f4cf33c6be9d29dc3f46113ca`.

## 2026-12-16 follow-up: station-scoped capability response

The fixed navigation gap has been partially addressed in the Flutter consolidation branch:

- Added authenticated `GET /api/v1/stations/{stationId}/capabilities`.
- The API resolves a fixed allow-list of nine already-documented permission codes through the existing trusted station authorization service. Eight use the station permission RPC; `registrations.system.approve` uses the existing owner-authority scoped RPC.
- The endpoint derives the subject only from the validated JWT `sub` claim, takes station scope only from the route, and returns explicit boolean decisions. If the authorization dependency is not configured, it returns 503. It never infers a role or grants a permission from a client-supplied role.
- Flutter now parses the response strictly and treats unknown/missing permissions as false. Observation review navigation requires one of review/approve/return permission; observation entry requires `observation.create`. A failed capability lookup hides those workspaces.
- Uncontracted modules (AI, Climatol, AFTN, electronic auditor, record matching, specialist unit shells, reports, and authority administration) are no longer presented in the generic More menu as operational features. The operations page is also held behind an explicit not-yet-mapped state. Account settings, station directory and read-only forecasting catalogue remain separate.
- Added API integration tests for authorized station, cross-station denial, and dependency-unavailable fail-closed behavior; added Flutter API parsing and malformed-response tests.

Verification:
- Client CI run `49898714763`: `flutter analyze` passed and `flutter test` passed. Android APK build was still running at the time of this update.
- Backend CI run `49898849437`: .NET API build, all SQL contract checks, container build, liveness/readiness smoke tests, and all 451 API/domain tests passed, including the new station-capability endpoint tests.
- The separate disposable PostgreSQL RLS isolation job could not initialize its PostgreSQL service container because Docker Hub rejected the image pull with rate limiting. Its SQL/RLS tests did not run in that job. This is an infrastructure failure, not a passing database isolation result.
- A follow-up commit removes a compiler warning in the test authentication scheme. The backend workflow is re-running on that commit.

Remaining authorization limitation:
- The current capability endpoint only covers the ten existing documented station permission codes, including two owner-authority scoped capabilities. It does not yet model authority-wide capabilities, reports, maintenance, AFTN, AI, Climatol, image uploads, OCR, or audit-case decisions. Those modules remain hidden/unavailable rather than receiving speculative permissions.
- This endpoint is a navigation hint and does not replace authorization checks on each protected operation.

### Role-level observation workflow refinement

- Added `observation.submit` to the server capability allow-list because the existing returned-observation queue endpoint already requires that exact permission.
- Flutter's review workspace now changes its tabs according to effective permissions: review/decision queue for reviewers, the user's own returned queue for submit-capable observers, or both when both capabilities are granted.
- Approve and return buttons are independently shown only when the corresponding `observation.approve` or `observation.return_for_correction` capability is true. The action handlers also refuse to initiate those calls when the corresponding capability is absent; the API remains authoritative.
- Added widget tests for review-only (read-only queue), approve-only (approve button without return), and submit-only (own returned observations and resubmission).
- This improves the observer, station auditor and chief auditor journeys at the UI layer, but it does not replace authenticated live-user acceptance tests. The station-head/system-admin registration and user-management journeys, network catalogue-review UI, and authority-wide permissions still need separate role-specific screens and tests.

### Additional role-specific screens wired to capabilities

- `registrations.station.approve` and `registrations.system.approve` now expose the registration review screen only for the permitted stage. A station-only reviewer cannot toggle into the system queue; a system-only reviewer opens directly at the system stage. The decision buttons and audit link are limited to the permitted stage.
- `users.station.manage` together with `users.station.view` exposes station assignment management; `users.station.view` exposes the station audit log. Both remain station-scoped and server-authorized.
- `stations.catalogue.review` is evaluated through the owner-authority authorization RPC (matching the backend endpoint's actual guard), not the ordinary station permission RPC. The Flutter catalogue-review workspace lists only pending catalogue entries and sends the existing `expectedStatus=pending` decision contract with a reason.
- Added Flutter tests for station catalogue review API validation and the catalogue review screen's decision flow, plus registration-stage visibility tests.
- These additions complete more of the station-head, system-admin and network-director navigation paths, but authority-wide membership/grant management and specialist modules still need their own server-authored capability contract and tests.

### Verified role-to-screen visibility map (known backend allow-list only)

| Server role | Capability-backed Flutter entry points |
|---|---|
| `observer` | Observation entry (`observation.create`); own returned queue and resubmission (`observation.submit`) |
| `station_auditor` | Review queue and return-for-correction (`observation.review`, `observation.return_for_correction`); no approve button |
| `chief_auditor` | Review queue, approve and return actions (`observation.approve`, `observation.return_for_correction`); no generic review grant is inferred |
| `station_head` | Review/return; station registration review stage; station assignment management and station audit log (`registrations.station.approve`, `users.station.manage`, `users.station.view`) |
| `system_admin` | System registration review stage only; station-scoped assignment management and audit log; no global bypass |
| `network_director` | Pending station catalogue review (`stations.catalogue.review`, owner-authority scoped) |
| `statistics_director`, `aftn_operator` | No station-scoped operational workspace is enabled by the current documented allow-list; common catalogue/forecasting/account screens remain read-only |

The Flutter menu and protected entry pages are filtered using the server response. Decision controls inside the review screen and registration stage switch are also filtered independently. API endpoints continue to re-check permissions; client-side visibility is not an authorization boundary.

## Updated verification snapshot

- Backend CI run `49901393906`: API build passed, SQL authorization contract checks passed, container build and liveness/readiness smoke checks passed, and all 451 API/domain tests passed.
- The disposable PostgreSQL RLS job still fails before checkout because the hosted runner cannot pull `postgres:17` from Docker Hub due registry rate limiting. No SQL isolation script ran in that job.
- Flutter CI run `49903738814` completed successfully after the role-specific navigation and review-workspace additions; its uploaded artifact is `metra-flutter-android-debug-config-shell` (artifact ID `17048118124`).


## Continuation verification — 2026-12-16 21:10 UTC

### Flutter CI and artifact

- Successful Client CI run: `49903738814`, source commit `c3d3f14c3aa7ffda674bcd7dc1287d3d47082c33`.
- Flutter analyze: passed — `No issues found!`.
- Flutter tests: passed — `105 tests passed`.
- Android debug APK build: passed.
- Artifact upload: passed — `metra-flutter-android-debug-config-shell`, artifact ID `17048118124`.
- Angular build: skipped and excluded from the Flutter delivery scope.
- The preceding CI failure `49903122522` was traced to a Flutter widget test exposing a disposed text controller in the catalogue-review reason dialog. The dialog now stores the input value in state rather than disposing a controller still attached to the TextField. The follow-up run passed.

### Effective station capabilities — implemented and tested

- Backend route: `GET /api/v1/stations/{stationId}/capabilities`.
- The endpoint validates the authenticated JWT subject and station GUID, then asks the authorization service for each defined permission. It distinguishes ordinary station permissions from owner-authority-scoped permissions for `registrations.system.approve` and `stations.catalogue.review`.
- The response identifies the station and labels its source as `server_authorization`; the Flutter client strictly parses boolean values and rejects malformed capability documents.
- Flutter clears the previous station's capabilities immediately on station change, fetches the new station's decisions, and hides protected navigation if loading fails or the response is unavailable.
- Capability-backed menu entries include observation review/entry/returned queue, registration stages, station assignment management, station audit log, and station catalogue review. The observation review screen independently gates approve and return controls.
- Backend endpoint tests cover station-specific results, denied results for another station, and unavailable authorization dependency. Existing station-scoped integration tests cover allowed/denied station writes and fail-closed behavior.
- This closes the earlier finding that no effective-capabilities endpoint was wired to Flutter. It does not mean every product workspace has a server permission or an operational API.

### Database authorization and persistence trace

- The inspected station-permission SQL function checks, in one database predicate, active account; requested station; station owner authority and country; approved current authority membership; approved current station assignment; active role catalogue entry; role-to-permission mapping; approved, unrevoked, time-valid individual grant; approved active non-demo station; and active authority/country.
- The authority-scope permission function separately checks active account, authority and country, approved current membership, active role mapping, and an approved, unrevoked, time-valid permission grant.
- Authority membership and permission-grant lifecycle functions include validation, locked state transitions, separation of requester and reviewer, and append-only audit events. Client roles cannot directly mutate the audit table; RPC execution is restricted to the trusted server role.
- Observation submission validates the request and canonical field contract in ASP.NET, checks the station-scoped `observation.create` permission before persistence, and delegates to the server-only atomic/idempotent Supabase RPC. The review queue checks the exact station permission before reading station-filtered rows.
- These source and CI contract checks demonstrate the designed query and authorization paths. They do **not** prove that the user's Windows PostgreSQL instance is populated, connected, or queried by the running app.

### Remaining blockers — not to be represented as complete

1. Most identity, station, observation, registration, assignment, authority, and audit services are still Supabase/PostgREST-backed. Npgsql is not yet the universal persistence adapter for these domains.
2. No live connection was made to the user's local Windows PostgreSQL database; no actual user database query or row-level acceptance test was performed.
3. The hosted disposable PostgreSQL isolation job previously failed before test execution due Docker Hub image-pull rate limiting; its SQL isolation script did not run in that job.
4. No authenticated live-user matrix has yet exercised every role against a seeded non-production database, including expired/revoked grants, self-approval denial, cross-station denial, and audit persistence.
5. Role workspace catalogue entries for AI, Climatol execution, AFTN transport, electronic audit/OCR, logger-chart extraction, image matching, and specialist forms remain blocked or shell-only until their approved APIs, storage, server permissions, and end-to-end tests exist.
6. The Android artifact remains an unconfigured DEBUG APK. It is not a signed release and has not been installed or smoke-tested on a physical Android device.

### Updated release status

**Flutter CI and debug APK build: PASS. Product completeness and release readiness: NOT YET PROVEN.** The capability-driven station navigation is now implemented for the listed permissions, but full role journeys, universal local PostgreSQL persistence, live database verification, and the blocked operational modules remain outstanding.


## Role visibility and authority access continuation — 2026-12-16 21:24 UTC

### Verified server roles represented in Flutter

The role workspace catalogue now includes all eight documented backend role codes:
`observer`, `station_head`, `station_auditor`, `chief_auditor`, `network_director`, `statistics_director`, `aftn_operator`, and `system_admin`.

- Observer entry and returned-observation actions are documented separately from review/approval.
- Station auditor review/return actions are distinct from chief-auditor approval.
- Network director is scoped to pending station catalogue entries belonging to the authority.
- Station head and system admin screens are limited to their documented station/authority permissions; system admin is not a global bypass.
- The former `system_manager` alias was replaced by the server's actual `system_admin` code.
- Other catalogue concepts such as `observation_dept_head`, `communications_head`, `networks_head`, `forecaster`, `climatol_officer`, AI, electronic audit, and AFTN sender/recipient are retained only as blocked proposals; they are not represented as active backend roles or operational permissions.
- The home overview now hides entry/review quick actions until the selected station's server capabilities allow them. The unverified maintenance quick action was removed.

### Authority membership and grant screen

- Added `GET /api/v1/authorities/{authorityId}/capabilities`, computed by the API from the existing server-only `metra_user_has_authority_permission` RPC for `authority.access.review` and `authority.access.revoke`.
- Added strict Flutter parsing of the boolean capability response.
- The authority access screen is now reachable from the Flutter home menu. It keeps self-service membership/permission requests separate from privileged review.
- Pending membership/grant queues and authority audit are hidden unless `authority.access.review` is true. Revoke controls require `authority.access.revoke`; decision handlers repeat the client-side check, while the database RPC remains authoritative.
- The system-admin role matrix now records authority-scoped review/revocation separately from station-scoped user management.
- Added API endpoint tests, Flutter API parsing tests, and screen tests for allowed/denied authority capability responses.
- The authority capability endpoint and screen do not add or modify database migrations; they reuse the existing authority permission function and lifecycle RPCs.

### Latest backend verification

- Backend build run `49907784265`: completed successfully.
- All SQL authorization contract checks passed, including station, authority, catalogue review, registration, assignment, audit, and support/maintenance contracts.
- Disposable PostgreSQL RLS isolation job passed: schema/security migration application, least-privilege operations-role grants, and real station-isolation harness all succeeded.
- API/domain test run: **453 passed, 0 failed, 0 skipped**.
- Production container build and liveness/readiness smoke tests passed.

### Latest Flutter verification in progress

- Run `49907989544` passed Flutter analyze but reported 109 tests passed and one screen assertion failed because the denied-capability message correctly appeared in both membership and permission tabs. The test was corrected to assert both instances.
- Follow-up Flutter run `49908321299` completed successfully on commit `5513d2dcd99a78719013c3d6ed0315bc6f3e89c3`.
- Flutter analyze: passed — `No issues found!`.
- Flutter tests: **110 passed**.
- Android debug APK build and artifact upload: passed.
- Artifact: `metra-flutter-android-debug-config-shell`, ID `17051155136`.
- Extracted APK: `app-debug.apk`, 162,050,032 bytes; SHA-256 `c106ab5c7ac6fe622f14a805fa4ae17ee73d794cc19a0973443e0038698521b3`.
- This artifact includes the authority capability UI and role-based home visibility changes. It remains an unconfigured DEBUG build, not a signed release and not device-tested.

### Remaining release and database boundaries

- The Flutter APK build still uses no supplied `--dart-define` configuration. It will remain a configuration shell until valid Supabase/API runtime settings are supplied; no secrets or fake endpoints are embedded.
- The core identity, station, observation, registration, authority and audit persistence paths remain Supabase/PostgREST/RPC-first. Npgsql is not a universal local-PostgreSQL adapter.
- Disposable PostgreSQL CI success is not a connection test against the user's Windows PostgreSQL database. No local connection, schema inspection, real local query, or live user-role acceptance test has been performed.
- No physical Android installation, signed release build, or production rollout has been verified.
- No branch merge was performed.


## 2026-12-17 continuation — latest Flutter Android artifact and DB re-audit

- Current branch commit: `5f00ac38cb05bc77ee5819d32778d0341b4c1cff`.
- Client CI run `49923394232`: `completed / success`. Flutter dependency resolution, `flutter analyze`, the full `flutter test` step, NDK installation/verification, Android debug APK build, and artifact upload all succeeded. Angular job was skipped as intended.
- Artifact: `metra-flutter-android-debug-config-shell`, ID `17057301478`, ZIP size `81,134,263` bytes, GitHub artifact digest `sha256:55f7187ee60676b6df76ff50cea18f98b7a938297f30420354ebd96b1c0e7371`.
- Downloaded and extracted the artifact in the audit runtime. It contains `app-debug.apk`, size `162,050,340` bytes. APK SHA-256: `4e7cc6ccc284738edfd6c200598b75e4fc9c5637b32454e062c43f14894d4061`.
- This remains a DEBUG configuration-shell APK, not a production-signed Release APK. The CI build intentionally supplies no deployment URL or publishable key; the app opens its configuration gate until deployment-specific values are provided. No device install or live login was performed.

### Backend authority access path inspection

- The API has a global fallback authorization policy requiring an authenticated JWT for endpoints unless explicitly anonymous.
- `AuthorityAccessEndpoints` extracts the actor from the validated JWT `sub` claim for actor-sensitive requests.
- `SupabaseAuthorityAccessService` calls PostgREST RPCs using the server-side Supabase service-role key. This key is not present in the Flutter app. Because the service-role JWT bypasses ordinary RLS, the corresponding SQL RPC must enforce all subject, authority, role, permission, validity and scope checks itself using the explicitly supplied actor ID. Do not assume the caller's JWT context is propagated to Postgres.
- The checked-in SQL migrations 026–029 define authority read models and queues; the queue RPC checks `authority.access.review` or `authority.access.revoke` through `metra_user_has_authority_permission`. The membership-role and authority catalogue read models expose catalog metadata only. These source files do not prove deployment to the connected Supabase target.
- The API-to-database integration for authority membership and permission lifecycle is therefore source-contract coverage, not live hosted-RPC verification.

### Fresh read-only connected Supabase inventory

The connected active project `INSERT` (PostgreSQL 17.6) was queried again without changing schema, grants, policies, RPCs or data:
- 24 ordinary public tables; 724 public columns; 24 primary keys; 14 foreign keys; 8 unique constraints; 100 indexes; 11 views; 32 public functions.
- Exact row counts from selected legacy tables were rechecked: `fieldclimate=48143`, `hourly_reports=38039`, `daily_reports=4491`, `climate_reports=1754`, `soil_temperatures=984`, `stations=29`, `users=160`, `registration_queue=191`, `weather_phenomena=65`, `user_messages=842`, `agricultural_reports=216`, `activity_log=213`, `fieldclimate_stations=33`, `reminders=3`, `telecom_failures=1`, `weather_records=1`. Empty selected tables include `equipment_failures`, `it_problem_reports`, `rainfall_reports`, `report_limits`, `sessions`, `system_backups`, `system_stats`, and `user_traffic`.
- A focused function privilege query confirmed `public.migrate_and_link_stations()` remains `SECURITY DEFINER`, executable by `anon` and `authenticated`, with no pinned function settings. Its source was previously confirmed to contain destructive station-table migration logic. It was not invoked or modified.
- Required current METRA role/authority/observation tables and permission RPCs remain absent from this active project, as recorded in the earlier section. The project identity is still unconfirmed as the intended METRA deployment database.
- No user-level rows were read. All database queries were metadata, function privilege and aggregate count queries.

### Updated acceptance status

- **Flutter source CI and Android Debug APK:** PASS for commit `5f00ac3`.
- **Backend CI:** PASS on `58ce170e708d0724b54bb9faf1f2b30d6ec14bb4`; GitHub comparison confirms no backend, database or Supabase source files changed between that backend-tested commit and `5f00ac3`.
- **Role-to-screen visibility:** improved for station workflows via server station-capability lookup and fail-closed gates, but not a complete 21-role navigation matrix or real-account E2E acceptance.
- **Hosted database compatibility/security:** NOT READY. The active project's identity is unconfirmed, the current METRA schema/RPC set is missing there, and its exposed legacy public schema has critical RLS/function-exposure findings.
- **Production/local PostgreSQL CRUD, signed Release APK, physical-device test, and complete per-role observation lifecycle:** NOT VERIFIED.

No branch merge, production database migration, schema change, RLS change, permission grant, RPC execution or data mutation was performed during this continuation.
