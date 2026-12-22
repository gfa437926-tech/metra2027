# METRA 2027 — Project Log

Last updated: 2026-12-21
Latest application source checkpoint reviewed: `392d51ea0360d9d038886c16cb1c48d8c3702a4f` (full Client, Backend, CLIMATOL, and Windows PostgreSQL trial CI completed successfully on this exact commit; see the latest checkpoint section at the end).
Repository: `gfa437926-tech/metra2027`
Flutter application: `mobile/metra_mobile/`
Working branch: `feature/restore-scientific-workspaces-2026-12-21`
Review PR: [#99](https://github.com/gfa437926-tech/metra2027/pull/99) — Draft; not merged.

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

## Observation archive restoration — local PostgreSQL read path (2026-12-21)

- Restored the earlier station-scoped Flutter observation archive screen, details view, date-range filters, record-type filter, next-page cursor and station-switch stale-response protection.
- Restored Flutter archive item/page wire models and API client methods, plus screen/API tests.
- Implemented read-only .NET endpoints and a direct Npgsql reader for the existing local PostgreSQL `public.metra_observations` table.
- The reader returns only `status='approved'` records belonging to the selected station, uses UTC half-open date ranges and stable keyset pagination, and preserves the original JSONB payload.
- The API identifies its actual source as `metra_local_postgresql`; the displayed timestamp is the row creation time, not a legacy import time.
- Existing station-scoped `observation.review` permission is required. Current local role seed deliberately has no observation mappings, so reads remain denied until an approved permission grant/mapping exists; no roles or grants were changed.
- Current local schema supports only hourly, daily and phenomenon records. Legacy archive tables, climate/soil/agricultural/fieldclimate imports, and old Supabase archive RPC migrations were not restored/applied. Full legacy import archive requires a separately approved PostgreSQL data model and data import plan.
- No schema, migration, RLS, RPC, role mapping, grant or existing observation row was changed.

## Additional restored user, audit and reports workspaces (2026-12-21)

- Restored the earlier user/authority management screen and adapted its row model to the current .NET API client's JSON-map contract; it consumes existing authenticated read endpoints for authorities, station users, registration roles/status, authority access queues/options and audit.
- Restored the read-only electronic audit workspace with station selection, search and action filters; it reads the existing station audit API and does not expose audit-row mutation.
- Restored the reports capability hub and combined it with the current station/account-scoped local reports workspace. The archive card opens the new approved PostgreSQL observation archive; unimplemented central rollups, homogenization reports, PDF/Excel export remain explicitly gated rather than showing invented metrics.
- Added menu entry points for user/authority management and electronic audit. The existing station administration screen remains unchanged and continues to provide its own station-user, registration-request and station-audit tabs.
- Kept the newer hourly/daily observation forms already present in the current branch; they are wired to the account-scoped draft store and approved .NET validation/submit flow, so the superseded earlier entry-screen copies were not substituted.
- Kept the strict greenfield station-directory parser from the older branch out because it targets a different directory wire schema than the current local API contract; the current station directory remains in use.
- Restored tests for user management surface loading, electronic audit read-only behavior, reports-hub archive navigation, and archive API/screen behavior.

## Change control

No PR merge is performed automatically. No schema, migration, RLS, RPC, identity, permission, secret, or production-hosting change is authorized by this log. Obtain explicit approval before any such change.


## Windows-to-Android USB deployment manager — in progress (2026-12-21)

- Added a Windows graphical Deployment Manager alongside the existing PostgreSQL/.NET trial bootstrap.
- The manager detects Android devices through installed ADB Platform-Tools, reports unauthorized/offline device state, allows APK selection, checks the local API and starts the USB installer.
- The USB installer installs the Android 5+ local-trial Debug APK and uses adb reverse tcp:5000 tcp:5000 so the phone's 127.0.0.1:5000 maps to the Windows computer's loopback API.
- PostgreSQL remains on the computer and the API remains loopback-only. The USB route does not add a LAN listener, firewall rule, or database credential to the phone.
- Client CI now packages the API-21-compatible USB Debug APK inside the unified Windows trial bundle. The Windows packaging job waits for both Android build lanes and consumes the API 21 debug artifact.
- This is USB local-trial deployment, not Wi-Fi pairing or production mobile release. Android physical-device acceptance, first-administrator lifecycle, signing and final release remain open.

## Scientific workspace restoration and PC-to-Android USB deployment — 2026-12-21

- Restored the earlier Flutter scientific-workspace set into the current app shell: recorder/paper archive and image review, AI lifecycle workspace, CLIMATOL workspace, instrument inventory/calibration, and electronic audit. The app bar exposes both the legacy operations/report hub and the scientific archive hub; user-management/audit entry remains accessible.
- Kept the legacy manager surfaces visible: general management, network/stations, IT, telecom, workshop/maintenance, observation forms and report workspaces. Local-only forms and draft surfaces remain explicitly distinguished from central server records.
- Added the Windows Forms METRA Deployment Manager and USB installer path. The manager checks PC services and read-only first-run status, discovers an authorized physical USB Android device, and launches the dedicated deploy script.
- The deploy script verifies a CI-generated APK sidecar manifest (applicationId=org.metra2027.mobile, minSdk=21, SHA-256), checks API health and local setup status, preserves the first-administrator gate, applies adb reverse tcp:5000 tcp:5000, installs/launches the APK, and removes the reverse tunnel on install failure.
- PostgreSQL remains on Windows and the .NET API remains loopback-only. The Android trial uses the USB reverse tunnel; no PostgreSQL credentials are copied to the phone and no LAN firewall/API listener is opened.
- User PC prerequisites for USB deployment: Android SDK Platform-Tools (adb.exe) available in PATH or Android SDK environment variables, plus the phone's approved USB debugging RSA authorization. The deployment helper does not silently install SDK tools or OEM USB drivers.
- The Windows package workflow waits for modern Android and Android API 21 build jobs, embeds the API21 local-trial Debug APK plus its generated SHA-256 manifest, and requires both files in the staged Windows bundle.
- The Windows first-run setup display uses /api/v1/setup/local/status; administrator_setup_required is an allowed database/schema-ready state. It does not create an administrator or grant permissions.
- Current branch head at the time of this log update: ac932f9f62f8f6cccb196c9de28b7cc544e6df48. PR #99 remains Draft and unmerged.
- Exact-head Client CI and Windows trial validation are pending/queued after the final USB-script repair. Backend build and CLIMATOL worker have passed on earlier heads of this same restoration branch, but those results must not be represented as exact-head validation.
- Remaining release blockers: first-administrator lifecycle, complete multi-user auth/session/recovery, central server contracts for the seven catalogue families and operational reports, recorder image upload/storage/scanning/OCR/curve extraction, production AI services, complete CLIMATOL API/worker/job/review integration, Android physical-device acceptance, signing and production release packaging. Do not describe the restored UI or USB debug trial as a production-ready full release.


## Exact-head validation checkpoint — 2026-12-21

Current restored source commit: `e94083d38f7413f80d47ed3223157e8641e3fbbe`.

- Client CI: Flutter analyze and tests passed; Flutter Web smoke build and modern Android API 24+ Release/Debug smoke builds passed; iOS unsigned build passed; the Android API 21 compatibility job passed. [Client CI run 50838542599](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542599).
- Android 5.0/API 21: the isolated Flutter 3.32.8 lane built the application Release APK and local-trial Debug APK, built the secure-storage round-trip probe, verified minSdk 21 and legacy ABIs, and successfully installed/launched on the API 21 emulator. This is emulator validation only; no physical Android device has been accepted yet.
- Backend build and tests passed on the same commit: [run 50838542656](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542656).
- CLIMATOL Linux/Windows fixture worker validation passed on the same commit: [run 50838542511](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542511). This validates the isolated worker fixture, not end-to-end METRA scientific processing.
- Windows PostgreSQL trial bootstrap validation passed on the same commit: [run 50838542733](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542733).
- The Windows desktop packaging job is still in progress in Client CI. The unified Windows desktop + self-contained .NET API + PostgreSQL trial bundle is not yet available and must not be reported as built until its job completes successfully.
- The exact-head artifacts already published by Client CI include:
  - [Android API 21 USB Debug APK artifact](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542599/artifacts/17456410093) — intended for the PC-to-phone USB local-trial path; not a signed production APK.
  - [Android 5+ API 21 validation APK package](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542599/artifacts/17456310346).
  - [Web and modern Android smoke builds](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542599/artifacts/17456200106) — Web output is a smoke bundle, not a deployed website.
  - [Unsigned iOS validation artifact](https://github.com/gfa437926-tech/metra2027/actions/runs/50838542599/artifacts/17455690613) — not a signed/installable App Store release.
- These workflow artifacts expire on 2027-01-04. They are CI outputs, not a production release. Android CI signing uses disposable test credentials; iOS is unsigned. No GitHub Release has been published.
- PR #99 remains open and Draft. No merge was performed. No schema, migration, role, permission, RLS, RPC, production data, or hosting changes were made.



## Latest full validation and unified trial bundle — 2026-12-21

Validated application source checkpoint: `2a56f71f83f3028acf9091f472bc9e44cd99fe2c`.
Client CI [run 50842829459](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459) completed successfully with all six jobs passed.

- Flutter analyze and all **434 Flutter tests** passed.
- Flutter Web smoke bundle and modern Android API 24+ Release/Debug builds passed.
- Android 5.0/API 21 compatibility passed using the isolated Flutter 3.32.8 lane: Release APK and local-trial Debug APK builds, secure-storage round-trip probe, minSdk 21 and legacy ABI checks, and emulator install/launch all passed. This remains emulator validation; a physical end-user phone has not yet been accepted.
- iOS build validation passed; the resulting app is unsigned and not a deployable App Store release.
- Windows desktop Flutter analysis, runner generation, and desktop release build passed.
- Windows packaging successfully restored .NET runtime assets, published a self-contained Windows x64 .NET API executable, downloaded the Android API 21 USB trial APK, staged its SHA-256 manifest, and uploaded the unified trial bundle.
- Unified Windows desktop + PostgreSQL + .NET + Android USB trial artifact: [artifact 17456624064](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459/artifacts/17456624064), uploaded successfully; size 155,952,581 bytes; expires **2027-01-04**. The artifact is unsigned and for controlled local technical evaluation, not production deployment.
- Standalone Windows desktop smoke artifact: [artifact 17455873379](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459/artifacts/17455873379).
- Android API 21 bundle: [artifact 17457371503](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459/artifacts/17457371503).
- Unsigned iOS validation artifact: [artifact 17457795529](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829459/artifacts/17457795529).
- Backend build/tests passed on the same checkpoint: [run 50842829414](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829414).
- CLIMATOL worker CI passed on the same checkpoint: [run 50842829358](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829358). This validates the isolated fixture worker only; end-to-end processing from Flutter through API/PostgreSQL and human review remains incomplete.
- Windows PostgreSQL trial bootstrap validation passed on the same checkpoint: [run 50842829447](https://github.com/gfa437926-tech/metra2027/actions/runs/50842829447).
- The above artifact bundle and all Actions artifacts are temporary and expire on 2027-01-04. No GitHub Release has been published.
- PR #99 remains open and Draft. No merge was performed. No schema, migration, role, permission, RLS, RPC, production data, or hosting changes were made.

## Remaining production blockers (still current)

1. First administrator provisioning: setup remains `administrator_setup_required` with `canCreateAdministrator=false`. No bootstrap admin credential or implicit global administrator is generated.
2. Complete multi-user authentication/session/recovery and an approved authority-scoped administrator creation path remain incomplete.
3. The API solution retains legacy Supabase provider/authentication code behind the explicit hosted backend mode. Flutter has no Supabase runtime package, and the local trial selects direct PostgreSQL; however, the whole backend has not yet been converted to a PostgreSQL-only identity and remote-hosting architecture.
4. Exact byte-for-byte duplicates of 79 root legacy HTML/JavaScript/CSS/JSON files were removed from `metra2027` after comparison with the read-only `metra-old` repository. The root `supabase-config.js` and Angular GitHub Pages deployment workflow were removed. Four unique root files (`soil-send.js`, `soil-validation.js`, `user-data.js`, `weather_phenomena.html`) remain as review-only references; `angular-app/` and historical `supabase/` migrations also remain temporarily because their unique workflows/contracts need parity review. Do not package or reactivate them as product runtime code.
5. Server-side central workflows for the seven catalogue families, consolidated reports/export, recorder image storage/scanning/OCR/digitization, production AI, and full CLIMATOL job/result/review integration remain incomplete.
6. Android physical-device acceptance, production Android/iOS/Windows signing, final end-user installers, hosted Web deployment, and a published GitHub Release remain outstanding.

These CI results prove reproducible build/test and local-trial package assembly on GitHub-hosted runners. They do not prove a completed end-user production lifecycle, actual first-admin provisioning, physical-phone acceptance, remote national-host deployment, or production scientific workflows.


## Legacy root source audit and Flutter phenomenon timing enhancement — 2026-12-21

### Repository cleanup completed

- Compared 84 root-level HTML/JavaScript/CSS/JSON assets against all tracked blobs in the read-only `gfa437926-tech/metra-old` repository.
- Removed 79 byte-for-byte duplicate legacy assets from `metra2027`; the original files in `metra-old` were not changed.
- Removed obsolete root `supabase-config.js` and `.github/workflows/deploy-pages.yml`, which previously deployed Angular and injected Supabase client configuration.
- Preserved the two actual host HTML files required by the target tools: Flutter Web's `mobile/metra_mobile/web/index.html` and the standalone .NET Connection Manager's `backend/Metra.ConnectionManager/wwwroot/index.html`.
- Preserved the four unique root assets pending final parity/requirements reconciliation: `soil-send.js`, `soil-validation.js`, `user-data.js`, and `weather_phenomena.html`. None is included in the Flutter release runtime.
- Kept `angular-app/` as a temporary migration/reference source and `supabase/` as historical migration evidence. No broad delete of these repositories or migrations was performed.

### Findings on the four unique assets

- Soil: the old HTML in `metra-old/pages/soil/soil_send/soil-send.html` defines exactly four UTC times: 00, 06, 12, 18. The unique root `soil-send.js` contains a conflicting eight-time list (23, 02, 05, 08, 11, 14, 17, 20); it was not adopted. Current Flutter `RainfallSoilLocalRules.validateSoil` uses 00, 06, 12, 18, preserves `#` as unavailable measurement, checks the -20..50 temperature range, and requires responsibility confirmation. The old soil JS still writes directly to the retired Supabase `soil_temperatures` table and is not used by Flutter.
- User data: `user-data.js` uses browser localStorage and fallback placeholders such as `guest-001`, `guest@weather.gov.sy`, and station `DAM-00`. These are not authenticated METRA identity or station-assignment data and are not used as authorization or identity sources.
- Phenomena: `weather_phenomena.html` writes to the legacy Supabase `weather_phenomena` table, reads station history, subscribes to Supabase Realtime, and provides filters/counters. Its `togglePause()` changes button appearance/text and shows a notification only; it does not persist pause state or stop the elapsed-duration timer. No equivalent pause or post-submission update contract exists in the current local PostgreSQL API.

### Flutter phenomenon workflow improvement

- Added an optional initial observation-type filter to `ObservationArchiveScreen`, including stale-response invalidation when the selected station or initial type changes.
- Added UTC start/end capture controls to the existing `PhenomenonObservationScreen` draft banner. Captures use the current `ObservationDraftStore`, scoped by station and active account, and verify protected local persistence before displaying a saved result.
- Added validation for duplicate start/end capture, end-before-start, and crossing midnight. Cross-midnight end capture is rejected because the current .NET phenomenon payload uses one phenomenon date and has no separate end date.
- Added direct navigation to the existing approved PostgreSQL archive with `observationType=phenomenon`.
- The controls do not call the API or create an approved record. The existing .NET validation/submission flow remains the only submit path. The UI explicitly states that the timing data is a local draft until submitted, and that pause/resume and edits to already submitted events are not available.
- No new API endpoint, table, schema, migration, RLS, RPC, role, permission, or production data change was made.

### Exact application source validation status

Current application source under test: `f80306906835431a9f74898d4de15b412cfc8545`.

- Backend build/tests passed: [run 50849803454](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803454).
- CLIMATOL Linux/Windows fixture worker passed: [run 50849803382](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803382).
- Windows PostgreSQL trial validation: PowerShell and publish-api jobs passed; clean Windows install E2E remained in progress at the time this entry was recorded: [run 50849803367](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803367).
- Client CI had not yet started jobs (run status pending, no jobs returned), so Dart analysis and the new phenomenon screen tests are **not yet verified** on this source checkpoint: [run 50849803418](https://github.com/gfa437926-tech/metra2027/actions/runs/50849803418).
- The previous full build/test/package evidence on source checkpoint `2a56f71` remains valid for that earlier source, but it does not validate the phenomenon timing enhancement at `f803069`.

PR #99 remains open Draft and unmerged. No database, identity, schema, migration, RPC, RLS, permission, or production-data change was made.


## Latest exact-head validation and unified desktop/Android trial bundle — 2026-12-21

Validated source checkpoint: `392d51ea0360d9d038886c16cb1c48d8c3702a4f`.

### Exact-head CI results

- Client CI [run 50862310004](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004) completed successfully; all six jobs passed.
- Flutter analysis passed and **437 Flutter tests passed**, including the authority-queue selection/submission/revocation widget tests and the UTC phenomenon start/end draft test.
- Flutter Web smoke build and Android API 24+ Release/Debug builds passed.
- Android 5.0/API 21 passed using the isolated Flutter 3.32.8 compatibility lane: Release APK, local USB Debug APK, secure-storage round-trip probe, minSdk 21 and legacy ABI checks, and install/launch of the actual METRA Release APK on the API 21 emulator.
- iOS release build validation passed with `--no-codesign`; the output remains unsigned and is not an installable App Store release.
- Windows desktop analysis, runner generation, and Flutter Release build passed.
- The Windows packaging job published the .NET 10 API as a self-contained Windows x64 payload, downloaded the API21 USB Debug APK, generated/verified its SHA-256 manifest, staged the desktop app, trial PostgreSQL scripts/runtime, API payload and deployment manager, then uploaded the complete artifact.
- Backend build and tests passed on the exact same commit: [run 50862309965](https://github.com/gfa437926-tech/metra2027/actions/runs/50862309965).
- CLIMATOL Linux/Windows isolated worker validation passed on the exact same commit: [run 50862309975](https://github.com/gfa437926-tech/metra2027/actions/runs/50862309975). This validates the isolated fixture worker, not end-to-end METRA processing from Flutter through API/PostgreSQL and human review.
- Windows PostgreSQL trial validation passed on the exact same commit: [run 50862309985](https://github.com/gfa437926-tech/metra2027/actions/runs/50862309985). The clean-install E2E installed isolated PostgreSQL 17.12, initialized `metra_local`, verified the least-privilege API role and registered Windows services, checked API health and the first-run setup contract, and confirmed an unrelated PostgreSQL installation remained untouched.

### Exact-head artifacts

- **Unified Windows desktop + .NET API + PostgreSQL local-trial + Android 5+ USB deployment bundle:** [artifact 17464977750](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17464977750), 155,992,866 bytes, 41 staged files, expires **2027-01-04**.
- [Android 5+ API 21 validation package](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17465007034).
- [Android API 21 USB Debug APK](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17465636008).
- [Flutter Web and Android API 24+ smoke output](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17465182108).
- [Unsigned iOS validation artifact](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17463403962).
- [Standalone unsigned Windows desktop smoke output](https://github.com/gfa437926-tech/metra2027/actions/runs/50862310004/artifacts/17464637895).
- Separate [Windows PostgreSQL trial payload](https://github.com/gfa437926-tech/metra2027/actions/runs/50862309985/artifacts/17463473647).

All GitHub Actions artifacts are temporary and expire on 2027-01-04. They are validation/local-trial outputs, not production releases. The Android APKs use disposable CI signing; Windows desktop is unsigned; iOS is unsigned; the Web output is a smoke build, not a deployed website. No GitHub Release has been published.

### Remaining functional and production blockers

- First administrator provisioning is still deliberately fail-closed: fresh local setup reports `administrator_setup_required` and `canCreateAdministrator=false`. The installer initializes PostgreSQL and the API, but it does **not** create an initial administrator or grant global permissions.
- Local authentication is not yet a complete multi-user lifecycle with approved initial-admin creation, sign-in/session/recovery, and authority-scoped identity administration.
- The complete .NET solution still contains legacy Supabase provider/configuration paths. Flutter runtime dependencies are PostgreSQL-only, and the local Windows trial uses direct PostgreSQL, but the backend as a whole has not yet been converted to a PostgreSQL-only identity and remote-hosting architecture.
- Seven catalogue families still use local device stores rather than complete central synchronization contracts: rainfall, soil, hourly climate, agriculture, equipment faults, telecom faults, and IT faults.
- Central reports/rollups and approved Excel/PDF exports remain incomplete.
- Recorder image upload/private storage/scanning/OCR/digitization/curve extraction/image matching and production AI inference/training are incomplete.
- CLIMATOL has isolated worker/fixture validation but no complete API queue, PostgreSQL job/result persistence, Flutter submission/results, or human-review lifecycle.
- Instrument calibration and maintenance still require complete central persistence and approval workflows; some restored screens remain local drafts/presentation.
- The Android 5+ compatibility result is emulator-based. No physical Android phone has been accepted yet; the USB deployment manager still requires ADB Platform-Tools and authorized USB debugging on the user's PC/phone.
- The Windows trial installer and desktop/API bundle are unsigned local-trial artifacts. Production signing, final end-user installer acceptance, iOS signing, hosted Web deployment, remote national-host configuration, and a published GitHub Release remain outstanding.

PR #99 remains open Draft and unmerged. No schema, migration, RLS, RPC, role/grant, identity provisioning, permission, secret, production data, or production-hosting change was made. The first-administrator gate must not be bypassed. These results validate builds and controlled local installation only; they do not establish a production-complete user lifecycle or complete scientific processing workflows.


## Exact-head verification and local-trial delivery — 2026-12-21

Source checkpoint: `4652ea789a263295c1db703d1aec496fa0f1dd39` (PR #99, Draft; unmerged).

### Installer launch correction

- `Launch-METRA-Installer.ps1` now performs only the elevated PostgreSQL/.NET bootstrap and returns its real exit code.
- `Install-METRA-2027.cmd` opens `Start-METRA-Deployment-Manager.ps1` once, after the elevated installer returns successfully, under the normal signed-in user context.
- The Windows installer CI includes a guard against reintroducing a second or elevated deployment-manager launch.

### Exact-head CI results

- Client CI: [run 50887741918](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741918) — all jobs passed.
  - Flutter analyze and all **439 Flutter tests** passed.
  - Flutter Web smoke bundle and Android API 24+ Release/Debug builds passed.
  - Android 5.0/API 21 compatibility passed: Release and local-trial Debug APKs, secure-storage round-trip probe, minSdk 21 and legacy ABI checks, and install/launch of the Release application on an Android 5.0/API 21 emulator.
  - Unsigned iOS validation build passed.
  - Flutter Windows desktop Release build and unified package staging passed.
  - Linux ARM64 local API publish passed.
- Backend build and API/Connection Manager tests: [run 50887741813](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741813) — 31/31 steps passed.
- CLIMATOL worker Linux and Windows fixture validation: [run 50887741846](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741846) — both jobs passed. This validates the isolated fixture worker only; it does not prove end-to-end METRA queue/API/PostgreSQL/Flutter processing or scientific acceptance.
- Windows PostgreSQL trial validation: [run 50887741978](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741978) — validation 6/6, API publish 14/14, clean Windows install E2E 6/6. The clean runner installed isolated PostgreSQL, initialized `metra_local`, verified the restricted API role, registered the API service, and passed health/setup checks.

### Exact-head trial artifacts

- **Unified Windows Desktop + self-contained .NET API + PostgreSQL trial + Android 5+ USB deployment:** artifact [17476049062](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741918/artifacts/17476049062), 155,969,477 bytes. The downloaded ZIP was inspected: **41 files**; required desktop executable, API executable, PostgreSQL/bootstrap scripts, one-click deployment manager, Android APK and sidecar manifest are present.
  - Downloaded ZIP SHA-256: `822fd4565886b09b33752ab716a6663a7c19789b4202ce6da4d8f2a0f013cf8f8`.
  - The APK inside the ZIP is `org.metra2027.mobile`, minSdk 21. Its actual SHA-256 matches its sidecar manifest: `baf4f5d4342672f0b542484900a24e34898f190727c69cc1cc781a8e30fdbe3d`.
- Android 5+ local USB Debug APK: included in the unified bundle and also available as the separate Client CI artifact [17474448913](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741918/artifacts/17474448913).
- Flutter Web + modern Android smoke output: artifact [17476740855](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741918/artifacts/17476740855). Web is a smoke build, not a deployed site.
- Unsigned iOS validation output: artifact [17476706591](https://github.com/gfa437926-tech/metra2027/actions/runs/50887741918/artifacts/17476706591). It is not a signed App Store release.

GitHub Actions artifacts are temporary and expire on **2027-01-04**. These are unsigned local-trial/validation outputs; no production signing or GitHub Release has been configured.

### Remaining operational and production blockers

- First administrator provisioning remains fail-closed: fresh setup reports `administrator_setup_required` and `canCreateAdministrator=false`. The installer does not create a global administrator or grant permissions. Operational sign-in remains gated.
- A complete multi-user identity lifecycle (approved first-admin process, sign-in/session/recovery and authority-scoped administration) remains unfinished.
- The current local runtime is direct PostgreSQL and legacy backend provider selection has been removed from the active local API path. Historical Supabase migrations and the `angular-app` reference project remain in the repository for review; they are not applied by the Windows trial and must not be deleted until unique workflows have been matched to Flutter. The original RAR source archive remains unreviewed.
- The standalone Connection Manager/remote institution-hosting cutover is not yet a completed production deployment. No assumption is made that an institution has approved or provisioned hosting.
- CLIMATOL is fixture-tested only; API queue, persistent jobs/results, Flutter submission/result review and scientific approval remain outstanding.
- Recorder image upload/private storage/scanning/OCR/digitization/curve extraction/image matching and production AI inference/training remain incomplete.
- Seven catalogue families still use local stores rather than complete central PostgreSQL synchronization contracts: rainfall, soil, hourly climate, agriculture, equipment faults, telecom faults and IT faults.
- Central report rollups and approved Excel/PDF exports remain incomplete. Instrument workflows still require central persistence and approval.
- Android 5+ acceptance is emulator-based. No physical phone USB installation has been accepted yet; the operator PC still needs Android SDK Platform-Tools and the phone must explicitly authorize USB debugging.
- Windows Desktop and Android USB outputs are unsigned local-trial artifacts; iOS is unsigned; Web is not deployed. No production release has been published.

No PR was merged. `main` was not changed. No database schema, migration, RLS, RPC, role mapping, permission grant, identity provisioning, secret or production data was changed in this checkpoint.


## 2026-12-22 — first-admin diagnostics and exact-head regression results

Source code checkpoint: `147bc6de406993c2ffee28b9db86605904bcff39` (PR #99, Draft; unmerged).

### Changes in this continuation

- Added read-only `/api/v1/setup/local/status` diagnostics for presence-only checks on local token signing key, bootstrap password, bootstrap user UUID, issuer/audience, and active-account status. No secret value is returned.
- The diagnostic response now enumerates why sign-in and first-admin provisioning remain blocked. Flutter displays these Arabic explanations and keeps password entry hidden unless the API confirms an active configured local identity.
- Preserved fail-closed token issuance: `BootstrapUserId` remains operationally null unless the complete local token issuer is configured. A merely parseable UUID is not sufficient.
- Fixed the setup-screen widget test to scroll to the refresh action before tapping. The failure in the prior run was a test tap outside the 800×600 test viewport; no authentication behaviour was weakened.
- Made Android API 21 artifact cleanup safe on workflow cancellation: the restore step copies the saved Release APK only when that file was actually staged; otherwise it emits a notice instead of a misleading failure.

### Exact-head CI results

- Client CI: [run 50916326388](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388) — all jobs passed.
  - Flutter analyzer and **439 Flutter tests** passed.
  - Flutter Web plus Android API 24+ Release/Debug builds passed.
  - Android 5.0/API 21 passed: Release and local USB Debug builds, secure-storage round-trip smoke APK, `minSdk=21` and legacy ABI checks, install/launch of the Release app on the Android 5.0/API 21 emulator, APK preservation and artifact upload.
  - Unsigned iOS build passed.
  - Flutter Windows desktop Release build and unified ZIP staging/upload passed.
  - Linux ARM64 API publish passed.
- Backend build and tests: [run 50916326404](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326404) — 31/31 steps passed.
- CLIMATOL worker validation: [run 50916326378](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326378) — Windows smoke and Linux worker validation both passed (8/8 each). This remains fixture/worker validation, not full end-to-end scientific processing from Flutter through PostgreSQL and human review.
- Windows PostgreSQL trial validation: [run 50916326374](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326374) — script validation 6/6, API publish 14/14, clean Windows install E2E 6/6. The clean runner initialized isolated PostgreSQL and `metra_local`, set up the restricted runtime role and API service, and passed local health/setup checks.

### Exact-head artifacts

- **Unified Windows desktop + self-contained .NET API + PostgreSQL local trial + Android 5+ USB deployment:** artifact [17489046014](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17489046014), 155,973,211 bytes. Downloaded and inspected: 41 files, no missing required paths, ZIP integrity check passed.
  - ZIP SHA-256: `6f58464ca6694f381454fa82e0051463160a38b5ccb25dcb76331790d1f3d57a`.
  - Bundled Android APK is `org.metra2027.mobile`, `minSdk=21`; its SHA-256 matches the adjacent manifest: `CB304226014B17D3370D134C475AAD5744F7FC0313B6E06129556A0B7CEA5A95`.
  - Required files are present: `app/mobile.exe`, self-contained `Metra.Api.exe`, database bootstrap/local SQL, one-click installer, deployment manager, USB deployment script, Android 5+ APK and manifest.
- Android 5+ validation bundle: artifact [17488426589](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17488426589).
- Standalone Android 5+ USB Debug APK: artifact [17486713831](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17486713831).
- Flutter Web and Android smoke output: artifact [17487911772](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17487911772).
- Unsigned iOS validation output: artifact [17486999047](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17486999047).
- Standalone Windows desktop smoke output: artifact [17488252702](https://github.com/gfa437926-tech/metra2027/actions/runs/50916326388/artifacts/17488252702).

GitHub Actions artifacts expire on **2027-01-04**. These remain unsigned, controlled local-trial/validation outputs; Web is a smoke build, not a deployed website. No production GitHub Release or production signing was performed.

### First-administrator approval boundary

The new endpoint and UI are diagnostics only. Fresh installation still does not create the first administrator, does not issue a token, and does not grant a role. Remaining blockers are explicitly reported:
- no first-admin provisioning endpoint;
- no multi-user password credential store;
- no durable one-time setup lock/state record;
- no selected meteorological-authority scope on a fresh local database;
- no reviewed authority-scoped initial `system_admin` approval path.

The current role/membership/permission model is authority-scoped. `system_admin` is not a global superuser. The local runtime role has no direct grant to write authority memberships or permission grants. A safe bootstrap contract must define the initial authority, the first human/installation actor and audit evidence, the password-hash/credential store, atomic one-time consumption, and the narrowly scoped privilege boundary. Do not add those tables/functions/grants or seed an authority until they are explicitly approved.

No SQL, schema, migration, RLS, RPC, role mapping, permission grant, identity provisioning, secret, or production data was modified in this continuation. PR #99 remains Draft and unmerged; `main` was not changed.


## First-administrator contract proposal — 2026-12-22

Added `docs/deployment/FIRST-ADMIN-BOOTSTRAP-DESIGN-PROPOSAL.md` as a proposal-only design record. It describes an authority-scoped first `system_admin`, local-installer actor audit, versioned password-hash storage, a one-time nonce/setup-state, an atomic single-use transaction, least-privilege SQL execution boundary, and required concurrency/replay/scope tests. It is not implemented and does not authorize schema/RPC/role/grant changes.

Recommended boundary: the first `system_admin` belongs to exactly one operator-confirmed meteorological authority; no global superuser or automatic default authority. Keep setup and sign-in blocked until the complete database/authentication contract is approved.


## 2026-12-23 — delivered trial artifact verification and branch reconciliation

Reviewed source checkpoint: `085f7dc28537fdb22184ae34d6c3b920d0762dbe` (PR #99, Draft, unmerged).

### Exact-head verification

- Client CI: [run 50919746318](https://github.com/gfa437926-tech/metra2027/actions/runs/50919746318) completed successfully. Flutter analyze passed and the test log records **440 Flutter tests passed**.
- Android API 21 job in Client CI built the METRA Release APK and local USB Debug APK, verified `minSdk=21` and legacy ABIs, completed the secure-storage round-trip probe, and installed/launched the Release APK on an Android 5.0 / API 21 emulator. This is emulator evidence only, not physical-phone acceptance.
- Flutter Web and Android API 24+ smoke builds passed; the Windows desktop Release build and trial bundle packaging passed; the iOS validation build passed without production signing.
- Backend build/tests: [run 50919746305](https://github.com/gfa437926-tech/metra2027/actions/runs/50919746305) completed successfully.
- CLIMATOL Linux/Windows fixture worker: [run 50919746232](https://github.com/gfa437926-tech/metra2027/actions/runs/50919746232) completed successfully. This validates the isolated fixture worker, not a METRA API/PostgreSQL/Flutter job lifecycle or scientific acceptance.
- Windows trial installer validation: [run 50919746312](https://github.com/gfa437926-tech/metra2027/actions/runs/50919746312) completed successfully. Script/security validation, self-contained Windows API publish, and clean Windows PostgreSQL trial installation all passed.

### Delivered artifact verification

- Unified Windows desktop + .NET API + PostgreSQL + Android USB trial artifact: [artifact 17490980238](https://github.com/gfa437926-tech/metra2027/actions/runs/50919746318/artifacts/17490980238), 155,973,290 bytes. Downloaded ZIP integrity check passed; the archive contains 41 files, including the Flutter Windows executable, self-contained API executable, PostgreSQL initialization scripts, deployment manager, Android APK, and APK manifest.
- Downloaded bundle SHA-256: `6a9ba1dfad97eb9a1f99b9ec53d1272c9ffd2fe11bf23d1ea904c201ca3cd1c1`.
- Extracted Android 5+ USB Debug APK: `org.metra2027.mobile`, `minSdk=21`; the actual SHA-256 is `f6b37e3d534068b7bf444f05a375f588e0606793e968c066f9e3dcd379187a75`, matching the bundled manifest. The APK is a local-trial Debug build, not a production release.
- The Windows trial initializer explicitly refuses to proceed if `metra_local` already exists; it does not reset or migrate an existing database on retry. PostgreSQL administrator/API secrets are protected with Windows DPAPI and the runtime role is checked for least privilege.
- Android USB deployment requires Android SDK Platform-Tools (`adb.exe`), Build-Tools (`aapt.exe`), an authorized physical USB connection, and the phone's approval of the debugging RSA prompt. Those SDK tools are not bundled in the trial ZIP.

### Release blockers reaffirmed

- The local setup endpoint remains diagnostic/read-only. It reports `canCreateAdministrator=false`, `firstAdministratorProvisioningAvailable=false`, and `multiUserCredentialStoreAvailable=false` until the separately reviewed bootstrap contract is implemented and approved.
- No physical Android phone acceptance has been recorded. A successful API health check and APK installation do not unlock authenticated operations.
- CLIMATOL worker, recorder-image processing, AI inference, archive imports, full central reports/exports, and catalogue synchronization remain incomplete as already detailed above.
- iOS and Windows production signing, public Web deployment, production hosting cutover, and a production GitHub Release remain outstanding.

### Stacked pull-request reconciliation

- PR #99 is based on the first-run trial branch from PR #94; PR #94 is stacked on the connection/hosting work in PR #93, which is stacked on PR #92, #91 and #90. These prerequisite PRs remain Draft/unmerged.
- PR #100 proposes a second Windows USB-install GUI using `Install-MetraAndroidPhone.ps1`; PR #99 already contains a deployment manager and USB installer path using `Start-METRA-Deployment-Manager.ps1` and `Deploy-MetraAndroidUsb.ps1`. Treat these as alternative implementations of the same phone-deployment capability until reviewed; do not combine them blindly.
- PR #100 currently reports `mergeable=false` and its base SHA is the earlier `871318c6a9c389e24d3ef44c6edad4fda5e5b4b8` checkpoint, not PR #99's reviewed head `085f7dc28537fdb22184ae34d6c3b920d0762dbe`. Reconcile/rebase the branch relationship before considering integration.
- The reviewed PR #99 head is 1,492 commits ahead of the current `main` comparison point and 6 commits behind it; the branch history is diverged. No merge or ref update is authorized by this checkpoint.

No merge, force-push, database/schema/migration/RLS/RPC change, role mapping, permission grant, identity provisioning, secret change, or production-data change was performed.


## 2026-12-23 — observation review queue authorization hardening

Reviewed branch: `feature/restore-scientific-workspaces-2026-12-21`.

### Code-only hardening applied

- The station observation review queue now receives the authenticated actor UUID in the queue-service call.
- The direct PostgreSQL queue SELECT repeats the station-scoped authorization predicate for the current actor, accepting the existing `observation.review`, `observation.approve`, or `observation.return_for_correction` permission codes.
- This keeps the permission decision in the same SQL statement that reads submitted observations, reducing the gap between a separate permission check and the protected data read.
- Invalid/empty actor UUID, station UUID, or page limit is rejected before opening a PostgreSQL connection.
- Added a focused test for those early rejection guards.
- Commits: [queue authorization hardening](https://github.com/gfa437926-tech/metra2027/commit/ec6050b7016698c642db2b9fc9bd2000a2a5b297) and [queue guard test](https://github.com/gfa437926-tech/metra2027/commit/f7b45d31281cda942d2c11d0712f3562fe6ba34b).

### Observation workflow gap confirmed

- The current API and Flutter client expose initial submission, a submitted-only reviewer queue, and approve/return decisions.
- The current Flutter API client has no returned-observation listing or resubmission method; the server has no resubmission endpoint/service.
- The PostgreSQL baseline already constrains observation status to `draft/submitted/returned/approved` and the audit event catalogue includes `resubmitted`. That existing schema suggests the missing path can be implemented without introducing new tables, but the required API/client workflow and tests are not yet present.
- The local role-permission seed explicitly omits all observation permission mappings. On a fresh trial database, observation submit/review remains fail-closed until a reviewed role mapping and individual approved grants exist. No mappings or grants were added.

### Validation status

- The above two code commits are on PR #99's head branch. GitHub currently reports no new workflow runs or combined status for the latest commit `f7b45d31281cda942d2c11d0712f3562fe6ba34b`; do not treat the change as CI-validated yet.
- PR #99 remains Draft and unmerged. No database schema, SQL migration, role catalogue, role-to-permission mapping, grant, RLS, RPC, identity, secret, or production data was changed.
