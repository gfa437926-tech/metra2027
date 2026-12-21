# METRA 2027 — Project Log

Last updated: 2026-12-21
Latest verified source checkpoint: `14b277499593adb7e1b0ff807a86ee6ff338d65d`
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
- The source changes through `14b277499593adb7e1b0ff807a86ee6ff338d65d` have passed the complete current validation matrix below. This documentation update does not change application code.

### Verified CI results on the current source checkpoint

- Client CI completed all six jobs successfully on commit `14b277499593adb7e1b0ff807a86ee6ff338d65d`: [run 50801362678](https://github.com/gfa437926-tech/metra2027/actions/runs/50801362678).
- Flutter analyze and all **401 Flutter tests** passed.
- Windows Desktop build, Web smoke bundle, modern Android API 24+ Release/Debug builds, and unsigned iOS validation build passed.
- Android 5.0/API 21 Release and Debug builds passed; the secure-storage round trip, minSdk/legacy ABI checks, and Android 5.0 API 21 emulator install/launch passed.
- .NET ARM64 API publish and loopback health probe passed.
- .NET Backend build/tests passed: [run 50801362705](https://github.com/gfa437926-tech/metra2027/actions/runs/50801362705).
- Local PostgreSQL schema smoke passed: [run 50801362685](https://github.com/gfa437926-tech/metra2027/actions/runs/50801362685).
- Windows clean-install E2E passed: [run 50801362692](https://github.com/gfa437926-tech/metra2027/actions/runs/50801362692). It installed isolated PostgreSQL 17.12, initialized the fresh METRA database and restricted API role, registered the API Windows service, verified health/setup state, and preserved unrelated PostgreSQL services.

These are successful validation builds, not approved signed production releases. Android CI signing is disposable; iOS and Windows outputs are unsigned, and Web output is a smoke bundle rather than a deployed site.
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

## Scientific workspaces restoration — in progress (2026-12-21)

- Recovered the earlier Flutter implementation from `work/metra-all-workspaces-ui-2026-11-15` rather than recreating its scientific interfaces.
- Restored the shared METRA UI components, recorder/image review workspace and typed capture model, AI lifecycle workspace, and instrument/calibration/maintenance workspace into branch `feature/restore-scientific-workspaces-2026-12-21`.
- Added a dedicated entry from the current Flutter shell. The restored modules are reachable without replacing the account-scoped navigation or legacy operations hub.
- The current station-bound CLIMATOL screen remains in use and is linked from the restored workspace hub.
- Restored screens explicitly distinguish local drafts and presentation from server-backed operation. Also restored the isolated R CLI worker foundation (CRAN climatol 4.5.0 pin, manifest validation, staged input copies, source hashes, output manifest, Windows runner, and Linux/Windows smoke workflow). It runs only against explicitly staged `.dat/.est` inputs and is not connected to the METRA API, PostgreSQL export, a job queue, Flutter submission, result retrieval, or human-review API. Recorder image upload/private storage/OCR, AI inference/training, and central instrument persistence remain outstanding.
- Restored the earlier recorder form and instrument tests and added hub/AI workspace tests. New-branch CI is still required; this log entry is not a claim of successful validation.

## Recorder image security and digitization foundation — restoration in progress (2026-12-21)

- Restored provider-neutral .NET recorder-image validation: JPEG/PNG/classic TIFF signatures, safe filename/extension/content-type checks, 20 MiB bound, SHA-256 verification and bounded stream reads.
- Restored immutable image quarantine lifecycle and fail-closed acceptance policy, including scanner identity/verdict and integrity-evidence requirements.
- Restored typed capture validation and digitization submission policies, job state transitions, request fingerprinting, actor/station authorization ports, and durable idempotent outbox interfaces.
- Restored focused .NET tests covering the policies and service orchestration.
- Infrastructure adapters, endpoint registration, database persistence/migrations, malware scanner, private object-storage provider, job dispatcher and Flutter-to-API integration remain unimplemented. These restored services are not active in the running API until approved implementations are registered.

## Windows-to-Android USB deployment manager — in progress (2026-12-21)

- Added a Windows Forms utility launched by `Install-METRA-on-Android.cmd`.
- The utility discovers physical USB ADB devices, shows model/API level and authorization state, and rejects devices below Android API 21.
- It validates that the PC local API health endpoint responds and that the selected APK carries the METRA application ID with minSdk 21 before installation.
- It installs the local-trial debug APK with `adb install -r`, verifies the package, launches METRA, and sets/removes only the ADB reverse mapping for `tcp:5000`.
- Updated the unified Windows package workflow to depend on the Android API 21 build, download its debug APK, and include it with the USB installer utility.
- PostgreSQL remains on the Windows PC and loopback-only; the phone talks only to the .NET API through USB reverse. No database credentials, PostgreSQL port, firewall rule, root access or Wi-Fi debugging are introduced.
- The utility requires Android SDK Platform-Tools and Build-Tools on the PC and explicit USB debugging authorization on the phone.
- This is a local-trial debug deployment path. It does not provision the first METRA administrator and is not a signed production mobile release. CI parse/security checks and a physical Android USB acceptance test remain required.

## Change control

No PR merge is performed automatically. No schema, migration, RLS, RPC, identity, permission, secret, or production-hosting change is authorized by this log. Obtain explicit approval before any such change.
