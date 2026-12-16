# METRA 2027 Flutter Integration Audit

Audit date: 2026-12-17  
Flutter branch: `work/flutter-canonical-consolidation`  
Current audited head: `f27df1876fe29dc98423e65288035f80c1626159`  
Last fully successful Flutter CI commit: `d7149116cf2153842edf750705cfcb08860a64b9`  
Separate local PostgreSQL backend branch inspected: `migration/remove-supabase-postgresql` at `f5b02124458f1de49fee99656987c55092a5431a`

## CI status

GitHub Actions run [49912927611](https://github.com/gfa437926-tech/metra2027/actions/runs/49912927611) completed successfully on the previous Flutter code commit:
- Flutter dependency resolution, analyze, tests, Android debug APK build and artifact upload passed.
- Angular was skipped.

The current documentation-only head `f27df1876fe29dc98423e65288035f80c1626159` triggered run [49914060630](https://github.com/gfa437926-tech/metra2027/actions/runs/49914060630). At the latest inspection:
- `flutter pub get`, `flutter analyze`, and `flutter test` passed.
- Android debug APK build was still `in_progress`.
- APK upload was pending and no artifact was yet listed.
- Angular was skipped.
Do not report this current run as fully successful until the Android build and artifact upload finish.

The previous artifact `metra-flutter-android-debug-config-shell` is a debug/configuration-dependent build, not a production-signed release.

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

1. Finish/diagnose current Android debug CI build and obtain the artifact.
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
