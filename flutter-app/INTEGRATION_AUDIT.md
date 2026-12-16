# METRA 2027 Flutter Integration Audit

Audit date: 2026-12-17  
Flutter branch: `work/flutter-canonical-consolidation`  
Current audited branch head before this documentation refresh: `eb9b610c5dcde010761bcaa7b39a4ea8fb987a27`.

## Latest Flutter CI and Android packaging

The last completed full Flutter CI run is [49926601862](https://github.com/gfa437926-tech/metra2027/actions/runs/49926601862), on commit `def8505fe022a112fa031a6d741f5c9d5b36b9f4):
- `flutter pub get`: passed.
- `flutter analyze`: passed with no issues.
- `flutter test`: **118 tests passed**.
- Android NDK preparation, debug APK build and artifact upload: passed.
- Angular job: skipped intentionally.

The verified debug APK artifact is `17058692850`, SHA-256 `1df21ebb51c2e0070d6ceecece406f59833991527cd1a634568429f238d34e87`. It is a configuration-shell Debug build, not a production-signed release or physical-device acceptance result.

A new Client CI run [49927966360](https://github.com/gfa437926-tech/metra2027/actions/runs/49927966360) was triggered after adding a separate Android Pilot Release build and artifact upload. At this audit refresh, dependency resolution, analysis and all 118 Flutter tests had passed; Android Gradle dependency caching was still running. The new workflow will build both Debug and `--release` APKs and upload separate artifacts. The release APK uses the current Gradle debug signing configuration for internal pilot installation only; it is **not** a store-ready, institutionally signed production package. Do not distribute it as a production release.

## Backend CI and database evidence

Backend CI [49907784265](https://github.com/gfa437926-tech/metra2027/actions/runs/49907784265) completed successfully on backend commit `58ce170e708d0724b54bb9faf1f2b30d6ec14bb4`. Comparing that backend commit with the current Flutter branch shows changes limited to Flutter client/workflow and audit/build documentation; no backend source or database migration/test files changed in this work sequence. Backend CI passed the .NET build/tests, SQL contract checks, container smoke test, and disposable PostgreSQL operations/RLS isolation job.

The disposable PostgreSQL result is meaningful evidence for the operations/RLS subset only. It does not prove that every METRA table, RPC, Supabase object, registration/observation workflow, or the user's local PostgreSQL instance is deployed and populated.

## Flutter project source of truth

The active Client CI workflow uses `flutter-app/` as its Flutter working directory and builds its Android APK from that directory. The repository also contains `mobile/metra_mobile/`, which currently has only a subset of the feature tree present in `flutter-app/`. It is therefore a second, incomplete Flutter tree, not the APK source used by the current CI workflow. Do not treat it as an equivalent complete application or deliver an APK built from it. Consolidation/removal of this duplicate requires a separate reviewed change; this audit does not delete files.

## Active Flutter/backend contract

Important clarification: on the active branch `work/flutter-canonical-consolidation`, both Flutter and `backend/Metra.Api` use Supabase authentication. Flutter stores a Supabase session securely and supplies the current Supabase access token as Bearer token. The active API configures JWT bearer validation against Supabase and uses a fallback authorization policy requiring authenticated users. This active pair is not the same as the separate local PostgreSQL branch.

The active API uses Supabase REST/RPC for most operational services. Direct Npgsql selection is present only for equipment faults, support incidents, and manual archive when the `MetraOps` connection string is configured. Other mapped services such as observation submission/review, station directory, registration workflows, station assignments, authority access and station audit are registered to Supabase-backed implementations. Therefore the active Flutter edition is not yet a fully local-PostgreSQL-backed system.

The separate `migration/remove-supabase-postgresql` branch instead introduces local JWT issuer `metra-local`, local login/refresh/logout endpoints, and PostgreSQL-backed services. Its `LocalIdentityLifecycleReady` flag is false. Combining that branch with the current Flutter branch without first implementing the matching local-auth contract would break authentication. Do not bypass JWT validation or silently accept tokens from another issuer.

## Flutter navigation and role behavior

The real home screen `flutter-app/lib/features/home/metra_home.dart` loads station capabilities from the API for the selected station and conditionally displays actions such as observation submission/review, registration review, station catalogue review, assignments, station audit and authority access. This is stronger than trusting a role label in the client: the server-provided station capabilities gate the home actions.

However, `RoleWorkspacesScreen` is an informational catalog/expansion list, not a complete route dispatcher for every role. The capability checks and actual screen routes in `MetraHome` are the operational navigation path. Every route still needs tests with authenticated identities and different station/authority scopes.

The role catalog deliberately marks unseeded or unsupported roles as blocked. In particular, the current catalog leaves observer, station_auditor and chief_auditor without active observation permissions; specialist workspaces such as CLIMATOL, AFTN, electronic audit, AI and record matching remain blocked pending server role/permission/API contracts. Do not advertise these as operational until those contracts exist.

## Backend security and persistence observations

- The API fallback policy requires authentication.
- Station-scoped endpoints can use `RequireStationPermission`, which reads the authenticated subject and asks the server-side authorization service; missing configuration returns 503 and denied permissions fail closed.
- Observation submission validates the payload server-side and applies `observation.create` station permission before calling the atomic idempotent database RPC.
- Observation review queue checks station permissions for review/approve/return actions before reading the queue.
- Station audit log requires `users.station.view`.
- Several registration and authority transitions call privileged database RPCs using server-held credentials. Their correctness depends on the actual deployed SQL function definitions and grants; source code alone does not prove those functions are installed or secure.
- The station directory reads catalogue records from Supabase/PostgREST. It is not a direct query against the local PostgreSQL instance.

Potential persistence limitation: manual archive uses an in-memory implementation when `MetraOps` is not configured; that is not durable across API restarts. With `MetraOps`, the Npgsql path is selected, but its table deployment still needs the separately approved migration and runtime verification.

## Database verification boundary

This audit inspected repository code and CI only. It did not connect to the user's Windows PostgreSQL 17 instance, run `psql`, apply migrations, inspect live table counts, run EXPLAIN, or execute production data queries. No claim is made that the user's local database exists, is populated, or has all required objects. The active branch's operational source of truth is predominantly Supabase, with limited optional Npgsql services.

Database verification still required:
1. inventory all tables, views, indexes, constraints, functions/RPCs, grants and RLS policies from the actual target database;
2. compare deployed objects with checked-in migrations and SQL contracts;
3. verify role/permission seed rows and active time-bounded station/authority assignments;
4. execute parameterized read/write paths in an isolated test database;
5. verify idempotency, transaction rollback, audit records, concurrency and cross-station denial;
6. verify API readiness against the actual configured dependencies.

Do not apply or alter migrations, RLS, RPCs, schema or production data without explicit approval.

## End-to-end acceptance matrix still required

For each role and each allowed station/authority scope, verify:
1. sign-in, account lifecycle and access context;
2. role and active assignment read from persisted server records;
3. effective server permission response;
4. visible Flutter home actions and destination screens;
5. request/response contract for each screen action;
6. success, empty, loading, validation, expired-session, denied and unavailable states;
7. database persistence, idempotency and audit trail;
8. denial when the same user targets a different station or authority.

Prioritize observation draft/create/submit/review/return/resubmit; registration request/station approval/system approval; station catalogue review; assignments; authority membership/grants; station audit; faults/support; and manual archive. Treat reports, live feeds/alerts, CLIMATOL, AFTN, AI image analysis, electronic audit and record-image matching as unverified until their real data contracts and end-to-end tests pass.

## Required next sequence

1. Keep the verified Android debug artifact associated with the exact CI commit; next build a signed release and perform a real-device acceptance test.
2. Select the intended deployment target explicitly: current Supabase-backed API or local PostgreSQL API. Do not mix their auth contracts.
3. For local PostgreSQL, finish secure identity lifecycle and matching Flutter local-auth/session handling before switching providers.
4. Inventory every mapped endpoint and compare it with Flutter API client calls and response models.
5. Add integration tests against disposable PostgreSQL/Supabase test environments, including role-scope negative tests.
6. Verify every role's actual Flutter screen/action path against effective server permissions.
7. Build and sign a release outside source control, install on a real Android device, and run configured end-to-end smoke tests.

## Explicit non-claims

- No branch merge was performed.
- No database schema, migration, RLS, RPC or production data was changed.
- No live local PostgreSQL connection/query was executed.
- No production-signed APK was produced or verified.
- No feature is declared complete solely because a screen, endpoint or test file exists.


## Additional route and acceptance findings (refreshed 2026-12-17)

- The operational navigation entry point is `flutter-app/lib/features/home/metra_home.dart`; the CI-built app is `flutter-app/`.
- The home screen fails closed when station capability loading fails and uses server-returned capability codes to gate observation create/review, registration review, station assignment, station audit and catalogue review. Authority access loads a separate authority capability response before exposing its review queues.
- The `RoleWorkspaceCatalog` is informational; it is not proof that every listed role has a working dispatcher. Specialist roles and the observer/station-auditor/chief-auditor permissions remain blocked as documented above.
- The repository tree contains widget tests for many individual screens and contracts, but no dedicated `metra_home.dart` route-composition test was found in `flutter-app/test/`. Thus there is no demonstrated automated test that exercises the complete login-to-home-to-screen path for every role.
- Screen-level tests and API request-guard tests do not substitute for integration tests against persisted identity, active assignment, effective permission grants, live API, and database state.

## Current release gate

Do not label the Flutter Android deliverable final until all of the following are green and evidenced on the same commit:
1. Flutter dependency resolution, static analysis, all unit/widget tests.
2. Android APK build and artifact upload, with artifact checksum recorded.
3. Backend build and test suite for the unchanged backend/database tree, plus any newly changed backend commit.
4. Authenticated API readiness against the configured target.
5. Per-role and cross-station/cross-authority integration tests.
6. Database object inventory and parameterized read/write verification against the actual target database.
7. Release signing configuration and installation/smoke test on a real Android device.

No database, migration, RLS, RPC, grant, schema or production data changes were made by this refresh.


## Latest verified artifact and backend database test detail

The Android debug APK for `27bf558...` is available from run [49915481789](https://github.com/gfa437926-tech/metra2027/actions/runs/49915481789). The backend workflow uses PostgreSQL 17 as a disposable CI service and runs only the operations/RLS migration and station-isolation harness in that database. It does not connect to user-owned PostgreSQL or provision the complete METRA operational schema.


## Database deployment and role-seed gap found during continued review (2026-12-17)

The repository has two separate SQL sets:
- `supabase/migrations/`: operational observation, review, faults/support and Npgsql operations migrations. `database/scripts/apply_new_metra_migrations.sh` applies only this directory.
- `database/migrations/003` through `029`: station/authority permission RPCs, registration, station directory, assignments, audit and authority-access lifecycle. The apply script does not apply this second directory.

The operations deployment note says the Supabase migration set was applied to an isolated local test database; hosted apply still requires the operator-supplied connection string. The SQL review package explicitly says live applied status/order must be verified against the target project. Therefore the CI PostgreSQL 17 RLS job is not proof that the numbered `database/migrations/003..029` set is deployed to the hosted project.

The checked-in `database/seeds/001_role_catalogue.sql` inserts eight base roles only. The Flutter role workspace catalog lists 21 role codes. The inspected seed file does not seed the `metra_role_permissions` role-to-permission allow-list. The station permission RPC requires both a role permission mapping and a current individual approved permission grant, as well as active account, membership, assignment and station scope. A role catalogue row by itself cannot activate a role's capabilities.

Consequences:
- Do not infer that all 21 Flutter catalog roles are seeded or operational in the deployed database.
- Do not enable observer/auditor/specialist capabilities by client-side assumptions.
- A deployment checklist must explicitly reconcile the 21 client catalog roles, server role catalogue rows, role-permission mappings, individual grants and active station/authority assignments.
- The migration application order and live state of both SQL sets remain unverified. No SQL was applied and no database was changed during this review.


## Capability response scope binding hardening (2026-12-17)

Two Flutter API client guards were added:
- `getStationCapabilities(requestedStationId)` now rejects a successful HTTP response if the returned `stationId` differs from the requested station.
- `getAuthorityCapabilities(requestedAuthorityId)` now rejects a successful HTTP response if the returned `authorityId` differs from the requested authority.

Reason: a capability payload must never be attached to a different selected station/authority in the client, even if an intermediary, stale cache, or server routing defect returns HTTP 200 with a mismatched scope. The client now fails closed with `FormatException` rather than exposing those capability values.

Regression tests were added for both mismatched-scope cases in `flutter-app/test/metra_api_client_test.dart`.
Commits: `c668baaaf3ab1008e768369c4aa103cb15b8eb4c` (implementation), `affa32f92b9ed42527e3e7bb5ed3f67012750e6c` (tests).

CI run [49917509982](https://github.com/gfa437926-tech/metra2027/actions/runs/49917509982) targets the test commit. At the latest observation, the Flutter job was still initializing its runner/Flutter toolchain; analyze, test, APK build and artifact upload had not yet reported results. Angular was skipped.


## Flutter Android CI refresh (2026-12-17)

The Flutter-only client workflow completed successfully on commit `587319d34808ce80e59e633071ecab7ec7aaebe7`:
- Workflow run: [49917581164](https://github.com/gfa437926-tech/metra2027/actions/runs/49917581164).
- `flutter pub get`, `flutter analyze`, and `flutter test`: passed.
- Android debug APK build: passed.
- Artifact upload: passed; Angular build was skipped.
- Artifact: `metra-flutter-android-debug-config-shell`, 81,134,271 bytes, SHA-256 `85bf79f4cd16e7f6cd0d86d477c0e578dcb5bef51f483a714637760243004470`.
- Artifact expires 2027-03-16. It is a debug/config-shell artifact, not a signed production release or evidence of device installation.

The successful client run closes the previously pending Android debug build gate for this commit. It does not close the live-authenticated API, every-role end-to-end, hosted database inventory/query, production migration state, release signing, or real-device smoke-test gates above.

The role-permission review also confirms that migration `020_authority_membership_and_permission_grant_lifecycle.sql` explicitly inserts only the `system_admin` mappings `authority.access.review` and `authority.access.revoke` in that migration. This is not evidence of a complete role-permission matrix; other migrations and the live database still require reconciliation. The station and authority RPCs require role-permission mappings and active individual grants in addition to active membership/assignment and scope checks.

No database changes, grants, migration applications, or merges were performed.


## Permission allow-list migration reconciliation (2026-12-17, continued review)

Clarification to the role-seed finding above: the baseline seed `database/seeds/001_role_catalogue.sql` itself inserts eight role definitions and no role-permission mappings, but the numbered SQL migrations do add a limited set of mappings. Review of the checked-in migration contents found these explicit allow-list inserts:
- `004_station_catalogue_review_permission.sql`: `network_director → stations.catalogue.review`.
- `005_station_registration_review_permission.sql`: `station_head → registrations.station.approve`.
- `007_system_registration_review_permission.sql`: `system_admin → registrations.system.approve`.
- `011_station_user_directory_permission.sql`: `station_head` and `system_admin → users.station.view`.
- `012_station_assignment_workflow.sql`: `station_head` and `system_admin → users.station.manage`.
- `020_authority_membership_and_permission_grant_lifecycle.sql`: `system_admin → authority.access.review` and `authority.access.revoke`.

The inspected migrations 003–029 otherwise use/check these mappings in authorization functions and read models; the reviewed later migrations 022–029 did not add further role-permission allow-list inserts. This establishes that some mappings exist in source control, not that every role is mapped or that these migrations are applied to the hosted target. The observer/auditor/specialist roles still need a reviewed, complete permission matrix and effective individual grants before they can be treated as operational.

The migration runner `database/scripts/apply_new_metra_migrations.sh` explicitly loops over `supabase/migrations/*.sql` only. It does not apply `database/migrations/003..029`. The operations guide also states hosted application needs an operator-supplied connection string. Thus both SQL streams need a controlled deployment plan and a post-deployment inventory; no live database query has been performed here.

## Latest Flutter-only CI artifact (2026-12-17)

The documentation commit `66142e996eec5ae00d26a827be8a4f07c2c12a81` itself passed Client CI run [49918591424](https://github.com/gfa437926-tech/metra2027/actions/runs/49918591424):
- Flutter dependency resolution, analysis and tests passed.
- Android Debug APK build and artifact upload passed.
- Angular build was skipped.
- Artifact `metra-flutter-android-debug-config-shell`, 81,134,275 bytes, SHA-256 `202bf903f52f617886a49a819225873beb65752c7fc178251c6cc95e435c66e9`, expires 2027-03-16.

This confirms the Flutter debug artifact is reproducible on the latest audit commit. It does not establish production readiness, signed release status, real-device installation, all-role end-to-end completion, or live database deployment.


## Superseding verification update — 2026-12-17

The historical CI snapshot above is superseded by the following latest evidence:

- Current branch HEAD: `527bae70c9347c2599fbdf0cd198d6275ce61dce`.
- Comparing the latest application/CI source commit `5f00ac38cb05bc77ee5819d32778d0341b4c1cff` with this branch HEAD shows exactly one later commit, changing only this repository's top-level audit document. No application, backend or database source changed after the tested source commit.
- Latest Flutter Client CI: [49923394232](https://github.com/gfa437926-tech/metra2027/actions/runs/49923394232), completed successfully. `flutter pub get`, `flutter analyze`, **115 tests**, Android debug APK build and artifact upload all passed; Angular was skipped intentionally.
- Artifact: `metra-flutter-android-debug-config-shell`, ID `17057301478`, ZIP size 81,134,263 bytes, SHA-256 `55f7187ee60676b6df76ff50cea18f98b7a938297f30420354ebd96b1c0e7371`. Extracted APK: 162,050,340 bytes, SHA-256 `4e7cc6ccc284738edfd6c200598b75e4fc9c5637b32454e062c43f14894d4061`.
- Backend CI: [49907784265](https://github.com/gfa437926-tech/metra2027/actions/runs/49907784265), successful; 451 API/domain tests and disposable PostgreSQL operations/RLS isolation checks passed. These tests cover the implemented backend contracts and selected operations schema, not every production data domain.
- The APK remains an unconfigured Debug shell. It is not a signed Release build, and no physical-device login or end-to-end authenticated CRUD against the intended target database has been demonstrated.

Release acceptance remains **NOT READY** until every supported role has a tested server-derived capability/navigation journey, authenticated positive and negative API tests, and durable database read/write/audit verification against the confirmed target. The connected active Supabase project `INSERT` has not been confirmed as the intended target; no production schema, RLS, RPC, grant, migration or data was changed. The inactive `metra2027-angular` project was not restored or modified.


## Release and integration refresh — 2026-12-17 (supersedes earlier packaging status)

### Exact Flutter CI result

Client CI run [49928808885](https://github.com/gfa437926-tech/metra2027/actions/runs/49928808885) completed successfully on branch `work/flutter-canonical-consolidation`, commit `a0755d7376cc74e3030bc1dfb39ac44647274094`:
- `flutter pub get`: passed.
- `flutter analyze`: passed.
- `flutter test --concurrency=1`: passed.
- Android NDK and Gradle preparation: passed.
- Android Debug APK build and upload: passed.
- Android Pilot Release APK build and upload: passed.
- Angular build: skipped intentionally.

Exact artifacts downloaded from this run and checked locally:
- Pilot Release APK: artifact `17059308455`; extracted file size 49,332,103 bytes; SHA-256 `1b9a77c9153afa0ab88cdcc55eb989205c895e7b24097f841c457e85ff7d6cbb`.
- Debug APK: artifact `17059112250`; extracted file size 162,050,340 bytes; SHA-256 `b86920ed5095b89a3685cd4eccf28d738e918a3c568d9b1fba8995dfa88f9911`.
- Both APKs are recognized as Android packages and pass ZIP archive integrity checks.
- The Pilot Release build uses the Gradle debug signing configuration for pilot/internal installation. It is not production/store signed. No physical-device install, authenticated smoke test, or production signing verification is claimed.

### Canonical Flutter / local PostgreSQL branch boundary

The canonical Android deliverable in this branch is built from `flutter-app/`. The open draft PR [#82](https://github.com/gfa437926-tech/metra2027/pull/82) is not a valid integration candidate for this canonical app as currently authored:
- Its Flutter client changes target `mobile/metra_mobile/`, the secondary/incomplete Flutter tree, not `flutter-app/`.
- Its changed-file list also includes `angular-app/src/app/app.component.ts`, outside the requested Flutter-only deliverable.
- Its local authentication uses the separate local JWT issuer and local PostgreSQL services; the canonical Flutter branch currently uses Supabase authentication and Supabase-backed operational services.
- Combining these branches without porting and validating the complete local auth/session/provider contract against `flutter-app/` would create an inconsistent client/backend boundary.

Therefore PR #82 remains unmerged and must not be treated as evidence that the APK produced by this branch is backed by the local `metra_local` PostgreSQL database. No branch was merged and no database was changed.

### Final acceptance remains open

The two APK artifacts prove successful CI packaging only. They do not close the following release gates:
1. Complete local PostgreSQL authentication lifecycle and Flutter provider/session integration in the canonical `flutter-app/`.
2. Actual per-role login-to-screen-to-API-to-database positive and negative tests for every supported role and station/authority scope.
3. Full observation lifecycle persistence, review, resubmission, audit and rollback tests against the selected target database.
4. Live inventory and migration reconciliation for the explicitly selected target database; the user's Windows `metra_local` instance has not been accessed.
5. Production signing and installation/authenticated smoke testing on a physical Android device.
6. Complete, permission-backed delivery of currently blocked specialist workspaces (CLIMATOL, AFTN, electronic audit, AI/image analysis and record-image matching).

The correct delivery status is: **Flutter CI and Android pilot artifacts passed; integrated production acceptance is not yet complete.**


### Branch isolation warning

A GitHub compare of `main...work/flutter-canonical-consolidation` reports a divergent history: the work branch is 983 commits ahead and 47 commits behind, with 300 changed files in the comparison. The changed-file set includes extensive Angular paths as well as Flutter and backend material. This is not a safe direct merge/PR base for the requested Flutter-only delivery. Keep this work branch isolated; any future promotion must be a reviewed, path-scoped extraction of the canonical `flutter-app/` and its required CI/docs onto a fresh branch based on the current `main`, followed by exact-head CI and backend compatibility checks. Do not merge the divergent branch wholesale.


## Local PostgreSQL candidate integration review — 2026-12-17

Two additional candidate branches were inspected rather than merged:

### `integration/local-postgres-backend-2026-12-16`

This branch adds `flutter-app/lib/core/auth/metra_local_auth_service.dart` and changes the canonical Flutter auth gate to call:
- `POST /api/v1/auth/login`
- `POST /api/v1/auth/refresh`
- `POST /api/v1/auth/logout`

However, its `backend/Metra.Api/Program.cs` still registers Supabase-backed services, validates Supabase JWTs, and maps no `MapLocalAuthenticationEndpoints()` route. The corresponding `backend/Metra.Api/Features/Auth/LocalAuthenticationEndpoints.cs` and local backend-mode configuration are absent on that branch. Therefore its new Flutter login contract has no matching server implementation on the same branch; it is not a valid end-to-end local PostgreSQL integration despite targeting the canonical Flutter directory.

Additional client concern found during source review: `MetraLocalAuthService.restoreSession()` substitutes the literal subject `authenticated-user` when the access token has no readable `sub` claim. Although the server remains the authorization authority, a malformed or nonconforming token should not produce a synthetic client identity. A corrected client should clear the session and fail closed when the subject is absent. This code is not part of the active canonical Supabase branch and was not silently copied into it.

### `migration/remove-supabase-postgresql`

This branch contains a materially fuller local backend:
- local JWT issuer `metra-local` with server-only signing-key validation;
- PostgreSQL-backed login, refresh-token rotation and logout endpoints;
- local PostgreSQL services for station authorization, observation submission/review/queue, station directory, station assignment, authority access, station users, station audit, registration and account access context;
- PostgreSQL integration tests for login, refresh rotation/replay, logout, lockout and inactive/disabled accounts.

Backend CI run [49897442116](https://github.com/gfa437926-tech/metra2027/actions/runs/49897442116) passed on commit `8acb1e38491a7c0799490ccf532a9b34dafe1b16`. This is positive source/CI evidence, but it does not mean the service is ready for deployment:
- `LocalIdentityLifecycleReady` is explicitly `false` in `backend/Metra.Api/Program.cs`, so `/api/v1/ready` deliberately returns 503.
- The local database documentation says first-administrator bootstrap and verified password recovery are incomplete.
- The branch's local database scripts are operator-run and have not been executed against the user's Windows PostgreSQL instance.
- The local-backend branch does not itself supply the matching local-auth Flutter integration in `flutter-app/`.

### Integration decision

Do not merge either candidate branch wholesale. The safe implementation sequence is to reconcile the backend local-auth/service implementation with the canonical Flutter client contract, add the missing first-administrator provisioning and password-recovery lifecycle, then run one same-commit CI matrix that builds Flutter and tests the local API against a disposable PostgreSQL 17 database. Only after that should a documented, operator-approved bootstrap be run against the user's exact `127.0.0.1:5432/metra_local` instance. No user database was accessed or modified during this review.

## Superseding Android CI verification — 2026-12-17

This section supersedes earlier Android packaging snapshots in this audit.

Client CI run [49932006734](https://github.com/gfa437926-tech/metra2027/actions/runs/49932006734) completed successfully on branch `work/flutter-canonical-consolidation`, commit `25528c3f8dbf2548696453dc86560163f1f962c8`.

Verified job and step outcomes:
- Flutter dependency resolution: passed.
- `flutter analyze`: passed.
- `flutter test --concurrency=1`: passed.
- Android Gradle dependency cache: passed.
- Android SDK license acceptance and bounded NDK installation/retry step: passed.
- Android Debug APK build and artifact upload: passed.
- Android Pilot Release APK build and artifact upload: passed.
- Angular build: skipped intentionally.

The workflow fix in commit `25528c3f8dbf2548696453dc86560163f1f962c8` explicitly accepts Android SDK licenses and bounds NDK installation with a timeout while retaining retry handling. This resolves the observed CI provisioning hang; it does not change the app's authentication or database integration.

Artifacts from this exact run:
- Pilot Release artifact ID `17061336715`, archive size 23,257,711 bytes, archive SHA-256 `da199b21fec0963096bd4507009c15de0cdd08322d35f85861f9af0bfbc5cf51`. Extracted APK: 49,332,103 bytes, SHA-256 `a45a56e7b77b299b2b20a02dbc06814a182fea68fdae04f7dde736357614a003`.
- Debug artifact ID `17060162788`, archive size 81,134,264 bytes, archive SHA-256 `78c6608729b18df92bb04797225a5b4df37b1ad4f70ea59995c4c54a52d6d7c9`. Extracted APK: 162,050,340 bytes, SHA-256 `148fd1bf7c356601f2b04a989544f8bf119c08bad2d499fa283629d5e025f286`.

Both extracted APKs were checked as Android packages and passed ZIP integrity verification. The Pilot Release APK is signed using the repository's debug signing configuration for internal pilot installation only; it is not production/store signed. Artifact packaging does not prove installation, authenticated operation, or real-device acceptance.

The Flutter source and integration limitations described in the preceding sections remain unchanged: canonical source is `flutter-app/`; the active branch still uses Supabase authentication and Supabase-backed operational services; complete local PostgreSQL integration, first-administrator provisioning, password recovery, per-role authenticated end-to-end coverage, actual target-database inventory/read-write verification, and production signing/device acceptance remain open. No merge, database mutation, migration application, RLS/RPC/grant change, or production-data operation was performed for this CI refresh.

## Follow-up local-PostgreSQL integration review — 2026-12-17

A further source comparison was performed across `integration/flutter-local-postgresql-2026-12-16` and `migration/remove-supabase-postgresql`. These are still separate, non-integrated branches:

- The Flutter integration branch contains `MetraLocalAuthService` and calls `POST /api/v1/auth/login`, `/refresh`, and `/logout`.
- Its `backend/Metra.Api/Program.cs` still registers Supabase JWT authentication and Supabase-backed operational services, and does not map `MapLocalAuthenticationEndpoints()`. Therefore the Flutter local-auth client is not yet paired with a matching backend on that branch; it must not be merged or delivered as a working local-PostgreSQL login flow.
- The separate `migration/remove-supabase-postgresql` backend branch does map `MapLocalAuthenticationEndpoints()`, issues `metra-local` JWTs, and has PostgreSQL-backed services and disposable-PostgreSQL auth integration tests. However, `LocalIdentityLifecycleReady` remains hard-coded false in `Program.cs`, deliberately keeping readiness at HTTP 503 until account provisioning and recovery are completed.
- The backend login response includes `user_id`; access JWTs include a `sub` claim. Flutter's prior restore path substituted the fabricated identity `authenticated-user` when `sub` was absent. That is unsafe even if the API remains authoritative, because the client must not invent an identity.

A narrow fail-closed correction was committed only to the isolated Flutter integration branch:
- `ecfac46c0ca1646c95dbecf25233be8c8e8e8bef`: clear the stored session and return signed-out if a restored access token has no usable `sub`; remove the synthetic identity.
- `49557afc7cdf0aa41b5f1795866311ef00a3da9f`: add a regression test proving a token without `sub` cannot restore a session and its stored credentials are cleared.

These commits are **not** on the canonical Flutter branch and have not been merged. A commit-specific GitHub Actions run lookup returned no run for the test commit, so this narrow change is source-reviewed but not yet CI-verified. It does not resolve the branch-level Flutter/backend mismatch.

Next safe integration gate: reconcile the local-auth client and PostgreSQL backend into one reviewed branch; implement and test first-administrator provisioning and verified password recovery; remove the readiness blocker only after those lifecycle paths and all dependencies are exercised against disposable PostgreSQL; then run the complete Flutter + backend + PostgreSQL contract suite on the same commit. No production database, migrations, RLS, RPCs, grants, or data were changed.
