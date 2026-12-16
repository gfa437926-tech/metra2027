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
