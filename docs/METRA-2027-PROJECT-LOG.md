# METRA 2027 — Project Log

Last updated: 2026-12-21
Repository: `gfa437926-tech/metra2027`
Flutter application: `mobile/metra_mobile/`
Working branch: `feature/android-first-run-trial-database-2026-12-20`
Review PR: [#94](https://github.com/gfa437926-tech/metra2027/pull/94) — Draft; not merged.

## Product and architecture guardrails

- METRA is an observation and monitoring platform, not a forecasting product.
- Client: Flutter for Android, iOS, Web, and desktop. Server: .NET. Database: PostgreSQL only.
- Do not create a duplicate Flutter project, use Docker, or reintroduce Supabase into the Flutter runtime.
- Server permissions are authoritative and the client must fail closed.
- Do not invent endpoints or backend contracts. Do not change database schema, migrations, RLS, RPCs, identity provisioning, or production data without explicit approval.
- Local/device records must not be described as central PostgreSQL records, submitted observations, or approved reports.

## UI and client work recorded on the current branch

1. Local catalogue record details now use Arabic field labels and catalogue units instead of exposing raw field keys; local-only status is retained.
2. Required attachment fields block observation submission until an approved secure upload path exists.
3. Form section grouping preserves source catalogue order so dependent fields do not move ahead of their controllers.
4. Account and system-settings surfaces display the authenticated account UUID when the email claim is unavailable, without changing authorization.
5. Report export buttons explain why central Excel/PDF exports are unavailable. Local CSV remains explicitly local.
6. Station directory supports local search over the authorized API-loaded rows by Arabic/English name, station code, and WMO ID, with result count, no-match state, and clear action.
7. CLIMATOL job drafts validate reference station IDs as UUIDs, show invalid references, and support confirmed local draft reset. The R/CLIMATOL execution button remains disabled because no approved job API/worker contract exists.
8. Legacy incident screens now explain disabled refresh/export/print/attachment/save actions and expose the reasons through tooltips and accessibility semantics.

## Dependency and CI notes

- Flutter `pubspec.yaml` and committed `pubspec.lock` are free of Supabase dependencies.
- The committed lockfile is 19,582 bytes. Standard Flutter CI paths use `flutter pub get --enforce-lockfile`; Android API 21 compatibility uses a separate pinned Flutter 3.32.8 dependency graph.
- The current PR head at the time of this log update is `43304269dc4b173a9533331047e2b9c68d8b5f79`; this documentation update is not a source-code change.

### Verified CI results

- .NET Backend build/tests passed on commit `11282373d7a7aee3be54c16f6877c9b2c4f1d453`: [run 50794101188](https://github.com/gfa437926-tech/metra2027/actions/runs/50794101188).
- Local PostgreSQL schema smoke passed on the same commit: [run 50794101223](https://github.com/gfa437926-tech/metra2027/actions/runs/50794101223).
- Clean Windows PostgreSQL install/API-service E2E passed on commit `72ae45fd98ec582be05f57d3a62be96cae298e28`: [run 50793644824](https://github.com/gfa437926-tech/metra2027/actions/runs/50793644824).
- On older source heads, Android API 21, Windows desktop, Web/modern Android, iOS unsigned, and ARM64 API builds had successful job results. These are validation builds, not approved signed releases.

### Current CI not yet verified

- Client CI for commit `11282373d7a7aee3be54c16f6877c9b2c4f1d453` was cancelled when the branch advanced.
- Client CI for the current source checkpoint is queued: [run 50794960991](https://github.com/gfa437926-tech/metra2027/actions/runs/50794960991).
- The newest Windows E2E is also queued/pending: [run 50794961292](https://github.com/gfa437926-tech/metra2027/actions/runs/50794961292).
- Do not mark the latest UI tests or platform matrix passed until the corresponding jobs complete.

## Remaining release blockers

- First administrator provisioning is not implemented. Local setup reports `administrator_setup_required` and `canCreateAdministrator=false`; no implicit global administrator may be created.
- Local authentication remains a single bootstrap identity, not a full multi-user registration/sign-in/recovery lifecycle.
- A remote HTTPS PostgreSQL identity/session provider is not yet available; the local bootstrap token path is loopback-only.
- Android does not yet bundle/manage its own PostgreSQL and .NET API runtime or first-run provisioning. Current Android API artifacts are validation-only.
- The .NET solution still contains legacy Supabase provider/configuration; removing Flutter Supabase alone does not make the entire backend PostgreSQL-only.
- Seven catalogue families (rainfall, soil, hourly climate, agriculture, equipment faults, telecom faults, and IT faults) still use device-local stores rather than approved server synchronization contracts.
- Central report/archive APIs and approved Excel/PDF exports are incomplete.
- CLIMATOL does not execute homogenization; an isolated R worker, job API, execution, outputs, and versioning are absent.
- Recorder-chart image upload, protected evidence storage, chart digitization, image matching, and AI analysis are not implemented.
- Generated Android/iOS/Windows native runners still require review and commitment for reproducible clean-checkout builds.
- Production signing is not configured: Android uses disposable CI signing, iOS is unsigned, Windows has no signed final graphical installer, and Web output is a smoke build rather than a deployed site.
- No GitHub Release is published.

## Change control

No PR merge is performed automatically. No schema, migration, RLS, RPC, identity, permission, secret, or production-hosting change is authorized by this log. Obtain explicit approval before any such change.
