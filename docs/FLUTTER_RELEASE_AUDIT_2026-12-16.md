# METRA Flutter release audit — 2026-12-16

## Scope and evidence

Audited repository: `gfa437926-tech/metra2027`  
Audit baseline: `migration/remove-supabase-postgresql` at `feb561a8a182e055d7115446a6f5cff18cab0339`  
Flutter project: `mobile/metra_mobile/`  
This is a source/CI audit. It is not a claim that the app was installed on a device or that the user's Windows PostgreSQL instance was accessed.

## Verified CI results at the audit baseline

- Client CI run `49878798551`: Flutter `pub get`, `flutter analyze`, and `flutter test` all passed.
- The same Client CI run also builds Angular. Angular is outside the requested deliverable and is not counted toward Flutter completion.
- Backend build run `49878798530`: SQL contract checks, local PostgreSQL 17 disposable-service baseline application, operational verifiers, registration smoke test, .NET Release build, API/domain tests, and production container build all passed.
- These CI checks use a disposable PostgreSQL service. They do not prove that the user's local Windows database exists, is configured, contains production/reference data, or can be queried from the user's machine.

## Flutter project and release blockers

- The Flutter source tree exists and contains feature modules for home, stations, forecast centres, observation review, and authority access.
- The current home navigation also exposes reports/analytics and account settings, but reports/analytics is explicitly an unavailable-state placeholder until a verified source is connected.
- The dashboard explicitly reports live weather as disconnected.
- The review screen supports queue refresh and approve/return-for-correction actions when the API permits them.
- The station directory includes station listing/map and station-related administration surfaces; this is not evidence that every legacy METRA form and workflow has been ported.
- Flutter README and deployment instructions state that native Android and iOS runner directories are absent. The GitHub contents API returns 404 for both `mobile/metra_mobile/android` and `mobile/metra_mobile/ios`. Therefore this checkout cannot produce an installable APK/AAB or iOS build yet. Do not claim an APK exists.
- No complete Flutter feature areas were found for the required CLIMATOL workflow, AI/image analysis, recorder/logger diagram audit, record-to-image matching, or the full legacy observation form catalogue.
- The navigation is currently a common seven-destination shell; it does not yet present a verified role-specific screen inventory. Server authorization must remain authoritative, and hiding UI controls must never replace API permission checks.

## Identity and backend readiness

- The local PostgreSQL migration branch has a local identity schema for credential hashes, refresh-session digests, lockout fields, and append-only authentication audit events.
- A PBKDF2-HMAC-SHA256 password-hashing primitive and tests exist.
- The branch PR description explicitly says that the identity schema and hasher are not yet wired to a complete login/signup lifecycle; first-administrator provisioning, verified email delivery, and recovery remain incomplete.
- In `backend/Metra.Api/Program.cs`, `LocalIdentityLifecycleReady` is explicitly `false`; the readiness endpoint consequently remains fail-closed and returns 503 until the lifecycle and dependencies are ready.
- Do not infer operational authentication merely from a successful build or from client-side code containing login/refresh/logout request paths.
- Backend feature registrations currently cover observations, stations, station assignments, authority access, station-user directory, station audit, registration submission/review, and station catalogue review. The backend README on this branch is stale in places and still describes the earlier Supabase architecture; documentation reconciliation is required before release.
- No live user database was changed or queried during this audit.

## Role and permission model found in the security policy

The documented allow-list is deliberately restrictive:

| Role | Documented permission scope |
|---|---|
| `observer` | Create observations, edit own draft, submit |
| `station_head` | Review/return observations; station registration approval; view/manage station users |
| `station_auditor` | Review/return observations |
| `chief_auditor` | Approve/return observations |
| `network_director` | Station catalogue review only; no observation permission |
| `statistics_director` | No observation permission assigned |
| `aftn_operator` | No observation permission assigned |
| `system_admin` | Second-stage registration approval and limited station-scoped user view/manage; no global bypass |

Every operation also depends on an active account, approved authority membership, an approved current station assignment, an approved unrevoked time-valid individual permission grant, and an approved active non-demo station. Two-person registration approval and station-scoped audit behavior are documented. This is a policy baseline, not proof that every role's end-to-end UI journey has been implemented and exercised.

## Release-gate status

| Gate | Status | Evidence / remaining work |
|---|---|---|
| Flutter static analysis | PASS | CI run `49878798551` |
| Flutter unit/widget tests | PASS | CI run `49878798551`; coverage is not proof of full workflows |
| .NET build and tests | PASS | CI run `49878798530` |
| SQL contract checks and disposable PostgreSQL baseline | PASS | CI run `49878798530` |
| Android native runner and APK | BLOCKED | Android runner directory absent |
| iOS native runner | BLOCKED | iOS runner directory absent |
| Local Windows PostgreSQL live connectivity/data queries | NOT VERIFIED | Requires user's machine/runtime; CI database is disposable |
| Complete local identity lifecycle and first-admin bootstrap | BLOCKED | Explicitly incomplete; readiness hard-coded fail-closed |
| Role-by-role screen visibility and complete journey tests | INCOMPLETE | Build an explicit route/screen/permission matrix and execute per-role tests |
| Full legacy forms and submit/approval workflows | INCOMPLETE | Audit and port all required workflows; avoid prototype-only local forms |
| CLIMATOL, AI/image analysis, recorder diagrams and image matching | INCOMPLETE | No complete Flutter feature paths verified |
| Live weather, alerts, operational reports | NOT CONNECTED | Current UI shows unavailable states rather than fabricated data |
| Production API deployment and device E2E | NOT VERIFIED | Requires configured host, HTTPS, secrets, and device execution |

## Required next execution sequence

1. Reconcile the latest Flutter feature branch with the PostgreSQL migration branch without merging unrelated or unapproved changes.
2. Add reviewed native Android runner files to the existing Flutter project; do not run `flutter create` into a duplicate folder.
3. Finish the local identity lifecycle (credential lookup, login/token issuance, refresh rotation/replay rejection, logout revocation, lockout, password reset/recovery, and secure first-admin bootstrap) and only then enable readiness.
4. Reconcile backend README/deployment docs with the local PostgreSQL implementation and verify every API route against the SQL functions it calls.
5. Build a role → permission → station/authority scope → screen → action → API route → SQL operation traceability matrix, then add positive and negative tests for every role.
6. Port and test the full required Flutter workspaces: classic/automatic station observations, review/audit, reports, CLIMATOL, AI/image analysis, logger diagrams, and record-image matching.
7. Run a real local PostgreSQL 17 smoke test on the user's Windows machine, checking schema, constraints, indexes, seeded roles, permissions, counts, and representative read/write/transaction/rollback queries. Use a dedicated local database only; do not touch legacy or production databases.
8. Build and install the Android APK, then run authenticated device-to-API-to-PostgreSQL end-to-end tests for every role.

## Safety / merge policy

This audit branch is intentionally separate. No branch was merged, no production/legacy database was modified, and no credentials or secrets were added.


## Addendum — second-pass branch and authentication verification (2026-12-16)

### Flutter canonical branch discovery

A separate branch, `work/flutter-canonical-consolidation` at `3ef8b8fff7c450794f8396596182c73ea777ff91`, contains a root-level `flutter-app/` project with committed `android/` and `ios/` runner directories, a broad feature-module tree (including AFTN, AI, CLIMATOL, electronic auditor, matching, reports, roles, specialist, and operations), and a substantial Flutter test suite.

This branch is not a safe release base for the PostgreSQL implementation:
- Its `flutter-app/pubspec.yaml` still depends on `supabase_flutter`.
- Its deployment and build-pilot documents still require Supabase settings.
- Its README says operational station selection, live weather, alerts and reports are not yet end-to-end connected.
- Its latest available Client CI run on that branch is old (2026-11-11) and failed; it is not evidence of a passing current Android release.
- It does not contain the `database/local` PostgreSQL baseline.

The Flutter/PostgreSQL migration branch instead contains the newer METRA-local auth client in `mobile/metra_mobile/`, but its README confirms the Android/iOS runner directories are absent. The two Flutter trees must not be blindly copied over one another: first reconcile package dependencies, navigation, feature APIs, auth/session contracts, platform configuration, and tests.

### Updated CI verification on the audit commit

Audit commit: `ac6c9f1bca854d0402f911508ed52b081cad99f2`.

- Backend workflow run `49880460400`: **success**. Completed local PostgreSQL SQL contract verifiers, disposable PostgreSQL baseline application, .NET build/tests, and production container image build.
- Client workflow run `49880460455`: Flutter analyze and Flutter tests **success**.
- The same existing Client CI workflow also ran its Angular build successfully. Angular is not part of the requested deliverable and is not counted as METRA Flutter progress; this is simply an existing workflow job that remains in the repository.
- These runs validate source/CI only. They do not create an Android APK, install the app on a physical device, or connect to the user's local Windows PostgreSQL instance.

### Local authentication code — refined status

The PostgreSQL branch does contain real local auth endpoint implementations:
- `POST /api/v1/auth/login`: PBKDF2 credential verification, generic unauthorized response, active-account check, five-failure/15-minute lockout, refresh session creation and audit event.
- `POST /api/v1/auth/refresh`: locks the refresh session row, validates session/account state, rotates refresh credentials transactionally, and rejects/revokes on replay or expiry.
- `POST /api/v1/auth/logout`: requires a valid access token and revokes the matching refresh session.
- Flutter `MetraLocalAuthService` calls these endpoints and uses the secure session store.

However, `Program.cs` still defines `LocalIdentityLifecycleReady = false`, so `GET /api/v1/ready` deliberately returns 503 regardless of the other configured services. This is an explicit release blocker, not a test failure. The code/docs still identify first-administrator bootstrap, account provisioning/activation, password recovery and verified delivery as unfinished. Also, the Flutter login client only supports sign-in for provisioned accounts; it does not create identities or activate roles.

### Next implementation decision

The safer canonical integration target is the local-PostgreSQL branch's backend and auth contracts plus a reviewed port of the root-level Flutter feature modules/platform runner from `work/flutter-canonical-consolidation` into the single chosen Flutter app path. Before any code merge, prepare a file-level port plan and resolve:
1. Supabase-only dependencies and auth/session storage in the canonical Flutter app.
2. Local METRA auth endpoint DTOs and secure storage behavior.
3. Feature modules that currently depend on unavailable Supabase/API contracts.
4. Role-workspace visibility versus the server's allow-list and station-scoped permissions.
5. Android application ID, Gradle/plugin versions, manifest permissions, signing and CI build configuration.
6. Existing duplicate `mobile/metra_mobile` source path; designate exactly one Flutter source of truth and retire the duplicate only after successful migration.

No branch merge, native runner overwrite, production database change, or secret/configuration change was performed in this second pass.


### Exact test counts from workflow logs

- Flutter test runner: **39 tests passed**; Flutter analyze exited successfully.
- .NET test runner: **279 passed, 0 failed, 0 skipped**.
- PostgreSQL service image in CI reported **PostgreSQL 17.12**; migration and smoke scripts completed successfully, including `metra_local_registration_review_smoke_passed`.
- The CI database is a temporary service container that is destroyed at job completion. It is not a connection to the user's Windows workstation or any production database.
- Neither workflow in this audit commit ran `flutter build apk`; therefore the test results do not establish an installable Android artifact.
