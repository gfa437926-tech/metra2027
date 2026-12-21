# METRA 2027 Flutter Release Readiness

This document covers only the Flutter application in `mobile/metra_mobile/`. Angular is outside this delivery scope.

## Current status — 2026-12-21

The current source branch is `feature/android-first-run-trial-database-2026-12-20`, reviewed through PR #94 (still Draft; not merged). The latest UI-source checkpoint before this documentation-only update is commit `43304269dc4b173a9533331047e2b9c68d8b5f79`.

Recent verified results:
- Flutter `pubspec.yaml` and committed `pubspec.lock` contain no Supabase dependency; the lockfile is 19,582 bytes and the standard Flutter CI paths use `flutter pub get --enforce-lockfile`. Android API 21 remains on its separately pinned Flutter 3.32.8 compatibility graph.
- .NET Backend build/tests passed on commit `11282373d7a7aee3be54c16f6877c9b2c4f1d453` (run [50794101188](https://github.com/gfa437926-tech/metra2027/actions/runs/50794101188)).
- Local PostgreSQL schema smoke passed on that same commit (run [50794101223](https://github.com/gfa437926-tech/metra2027/actions/runs/50794101223)).
- Windows clean-install E2E passed on commit `72ae45fd98ec582be05f57d3a62be96cae298e28` (run [50793644824](https://github.com/gfa437926-tech/metra2027/actions/runs/50793644824)); the latest Windows E2E attempt on the newer head is still being validated.
- Client CI on the most recent source head has not yet completed. The run for commit `11282373d7a7aee3be54c16f6877c9b2c4f1d453` was cancelled when the branch advanced, and the current source head's Client CI is queued ([run 50794960991](https://github.com/gfa437926-tech/metra2027/actions/runs/50794960991)). Do not report the latest Flutter test/platform matrix as passed until that run completes.

UI work recorded on the current branch includes Arabic catalogue labels and units on local-record details; blocking required attachment fields until a secure upload API exists; preservation of dependent field order; account UUID fallback in account/settings surfaces; clearer disabled report export actions; authorized-directory-only station search; CLIMATOL UUID/reference validation and draft reset; and accessible explanations for disabled legacy incident actions.

This is a development/review checkpoint, not a production release. No GitHub Release is published.

## Current application boundaries

- The Flutter source no longer includes the Supabase runtime dependency or hosted Supabase authentication/reset-password UI. Local PostgreSQL bootstrap authentication remains the only wired Flutter identity flow; a remote PostgreSQL identity/session provider and general multi-user lifecycle are still missing. The .NET solution still contains legacy Supabase provider implementation/configuration, so the overall backend binary is not yet PostgreSQL-only.
- Default provider selection is `local` in Flutter and .NET. Flutter hosted/unknown provider modes fail closed; they do not fall back to local bootstrap credentials. Backend legacy providers remain a separate removal/isolation task.
- Local mode uses direct Npgsql providers against the loopback-only `metra_local` database for implemented workflows. Its bootstrap-token endpoint only accepts loopback callers. Native Windows desktop Release may use the explicitly configured loopback HTTP trial API; Android/iOS/Web Release remain HTTPS-only. A secure remote PostgreSQL identity provider is still missing, and the Android app-managed PostgreSQL/API runtime is not implemented.
- Deployed API origins must use HTTPS. HTTP is accepted only for loopback hosts in non-release native development or the explicitly configured Windows desktop Release trial. Web and Android/iOS Release remain HTTPS-only; embedded credentials, paths, query strings and fragments are rejected.
- The Flutter client must not embed database connection strings, database passwords, API signing secrets, or other server-side credentials.
- The client does not contain production API credentials. Configuration is supplied at build time.
- Seven catalogue families and local notifications remain device-local features; they are not server synchronization or a central archive. Station-catalogue review now has a direct Npgsql provider and a local PostgreSQL decision function; the rolled-back schema smoke verifies scoped reviewer authorization, stale-state conflicts, append-only audit, and no implicit station activation.
- Local authentication currently supports one configured bootstrap identity; it is not a multi-user local signup/login system.
- CLIMATOL currently provides job setup/QC preparation only. It does not claim to run the R homogenization engine.
- Forecast-only screens are excluded from the METRA observation workflow and main navigation; METRA is for observation collection, validation, review, reporting and archiving.
- Server-side permissions and validation remain authoritative. The client fails closed when identity or configuration is missing.

## Runtime dependency and built-in delivery policy

The app must not download, install, interpret, or execute application libraries or executable modules after launch. All Flutter/Dart packages are resolved during development/CI and compiled or packaged into the release artifact.

Current direct runtime packages in `pubspec.yaml`:
- `http`: compiled client-side API transport; it does not install code or create a server.
- `flutter_secure_storage`: compiled plugin integration with platform secure storage. Flutter's Supabase runtime package and hosted authentication UI are absent from both `pubspec.yaml` and the committed `pubspec.lock`.
- `shared_preferences`: compiled plugin integration for local preferences.
- `flutter_map` and `latlong2`: compiled map rendering and coordinate support. Map tiles, if enabled, are data fetched from the configured tile source and are not executable libraries.

Development-only dependencies (`flutter_test` and `flutter_lints`) are not application runtime packages. The lockfile must be committed and CI must use `flutter pub get --enforce-lockfile`.

This policy does not mean the app is fully offline: API calls, hosted authentication, map tiles, and other explicitly configured data services may use the network. No runtime package manager, remote Dart code loader, remote JavaScript module loader, or remote executable plugin installer is permitted. Any new runtime dependency must be reviewed for its network behavior, platform code, license, and inclusion in release artifacts before approval.

For Web, build with `flutter build web --release --no-web-resources-cdn` so Flutter's CanvasKit renderer is bundled in `build/web/canvaskit/` rather than fetched from Google's renderer CDN. The source guard and Web bundle check are defense-in-depth checks, not proof of complete network isolation. Release acceptance must inspect the built artifacts and test with external executable-code origins blocked.

## Local PostgreSQL development

The local API mode is intended for a developer workstation or the isolated Windows desktop trial with PostgreSQL installed directly (Docker is not required). The documented database name is `metra_local`; the API connects through a loopback connection string using a dedicated non-superuser role. Local mode requires a local signing key of at least 32 bytes, a bootstrap password, and the GUID of an existing active account. It is restricted to loopback and is not a Web or hosted production mode. Windows desktop Release may use this local API only at `http://127.0.0.1:5000`; Android Release still lacks its app-managed PostgreSQL/API runtime and first-run identity provisioning.

Implemented local providers cover the defined station authorization/directory, station user directory/audit, observation draft/submission/review/queue, registration review, station assignment, authority membership/permission-grant workflows, and station-catalogue review. The local schema smoke exercises station-catalogue reviewer authorization, audit, and stale-state conflict behavior. Local authentication remains a single bootstrap identity; do not describe it as general multi-user account lifecycle support.

The database/schema smoke workflow is guarded to the local `metra_local` target and loopback. No production database, hosted database, or unrelated database is an authorized target.

## Approved native application identity

The owner approved `org.metra2027.mobile` as the permanent Android application ID and iOS bundle identifier. Client CI generates Android and iOS runner projects with this identity, asserts the generated identifiers, and uploads the generated native runner source as separate diagnostic artifacts. These generated sources still need review and must be committed into `mobile/metra_mobile/android/` and `mobile/metra_mobile/ios/` before a clean-checkout native build can be called reproducible.

## Required hosted build-time configuration

All release values must be supplied through a protected CI/release environment; never commit secrets:

- `METRA_API_BASE_URL`: HTTPS origin of the deployed .NET API.
- `METRA_BACKEND_MODE`: the selected backend provider. PostgreSQL is now the default selection in source.
- No Supabase build variables are part of the Flutter client configuration. Hosted PostgreSQL identity/session configuration is not available until the remote .NET identity provider is implemented.

Never use a Supabase secret/service-role key in Flutter. Production clients must use HTTPS. The currently implemented bootstrap-token endpoint remains loopback-only, so a production HTTPS PostgreSQL authentication endpoint must still be implemented before a deployed API can support remote clients.

## Local/CI build commands

Run from `mobile/metra_mobile/`:

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release --no-web-resources-cdn
```

PostgreSQL-only production builds are not yet releasable: the remote .NET token/session provider, multi-user account lifecycle, approved first administrator, and backend legacy-provider removal/isolation remain outstanding. Local trial builds use the loopback API path. Placeholder credentials must never be shipped.

## Verified in repository/CI

- Flutter source, RTL application shell, authentication gate, station directory and account/station workspaces.
- Hourly, daily and phenomenon observation flows use existing .NET validation/submission contracts.
- Draft and idempotency state is stored through the secure local-store abstraction with account/station isolation and concurrency regression tests.
- Account changes clear the selected station and key station/observation/admin workspaces to discard stale page state; forecast workflows are excluded from METRA.
- Authenticated API calls have bounded token/send/read waits and do not follow redirects.
- API origin configuration is validated before the authenticated application is opened; the Flutter client has no Supabase initialization path and fails closed when remote PostgreSQL authentication is selected but unavailable.
- Backend observation validators and submission domain validation have corresponding .NET tests.
- Current PR #94 verification (head `e11ffe4b0823bd83d8d09f7dc8ff1a2de405d0a7`): PostgreSQL local schema/smoke passed ([run `50657518131`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518131)); .NET backend build/tests passed ([run `50657518123`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518123)); Windows PostgreSQL bootstrap, API service publish, and clean Windows installation E2E passed ([run `50657518188`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518188)); and every Client CI job passed ([run `50657518105`](https://github.com/gfa437926-tech/metra2027/actions/runs/50657518105)). Client CI includes Flutter analyze/tests, Windows desktop build, unsigned iOS validation, Web and modern Android builds, and the Android 5/API 21 lane. The API 21 lane built the Release APK, passed encrypted secure-storage round-trip and manifest/ABI checks, and installed/launched the app on an Android 5.0/API 21 x86_64 emulator. The clean Windows install verified PostgreSQL 17.12, fresh `metra_local`, restricted API role, API Windows service and health endpoint, while preserving an unrelated existing PostgreSQL service. Setup correctly remains fail-closed with `administrator_setup_required` and `canCreateAdministrator=false`. These CI results do not establish customer-hardware acceptance, signed production installers, or complete product functionality.

## Additional hardening in the current PR

- Pending-submit account-switch and station-switch regression tests preserve the original account/station draft and retry identity when a response arrives after the active context changes.
- The .NET submission request guard measures the 64 KiB payload ceiling in UTF-8 bytes and has regression cases for the exact boundary and multibyte payloads.
- Named privileged Supabase HTTP clients disable automatic redirects so service-role credentials are not forwarded to a redirect destination.
- The draft sanitizer preserves legitimate meteorological names such as `refreshRate` while rejecting decorated credential names such as `refreshToken` and `access_token_expires_at`.
- Android CI hardening adds the release INTERNET permission, disables app backup for Keystore-bound values, and disables cleartext traffic; a standard-library XML test checks the generated manifest.
- Client CI uses Flutter 3.47.9 for current-platform analysis/builds and Flutter 3.32.8 in the separate Android API 21 compatibility job; widget tests run serially with bounded test/process timeouts. On head `e11ffe4`, all Client CI jobs passed, including API 21 emulator install/launch. CI still generates temporary Android/iOS/Windows runners; generated native source is uploaded for review but has not been committed into the canonical app. Android CI signing is not an approved production signing identity, and the iOS application is unsigned.
- CI enforces the bundled runtime dependency policy and verifies the Web renderer assets are packaged locally.

## Runtime code-loading guard

The client CI workflow runs `tool/check_no_runtime_code_loading.dart` after generating the temporary Android and iOS runners.

The Flutter Web CI and release command use `--no-web-resources-cdn` and a checked-in `web/flutter_bootstrap.js` that sets `canvasKitBaseUrl` to the local `canvaskit/` directory. Client CI verifies that the generated Web output contains the bootstrap, `canvaskit.js`, and `canvaskit.wasm`, and that `index.html` loads that bootstrap. This prevents Flutter's CanvasKit renderer from falling back to Google's CDN. It does not prohibit network access for API requests, hosted authentication, map tiles, or other application data, and it is not a complete network-isolation proof. The guard scans application, platform, asset and Web source for known dynamic-library loading, dynamic class loading, process execution, WebView JavaScript execution, and remote executable-asset URL patterns. It is a heuristic guardrail only: passing it does not prove that a release binary has no runtime code delivery. Release acceptance still requires inspection of the built APK/IPA and a controlled runtime network test.

## Current delivery blockers — 2026-12-21

The following are confirmed from the current source tree and must be closed before the requested PostgreSQL-only, all-platform delivery can be called complete:

- **PostgreSQL-only target is not yet achieved end-to-end.** Flutter's Supabase runtime package/auth UI have been removed, and the committed lockfile is clean. The .NET solution still contains legacy Supabase service providers/configuration that must be isolated or removed. Local PostgreSQL remains a loopback-only development/Windows trial mode, not a remote production identity provider. Windows desktop Release may use the explicitly configured `http://127.0.0.1:5000` trial API; Android/iOS/Web Release remain HTTPS-only.
- **First administrator and account lifecycle are not implemented.** Local setup diagnostics currently return canCreateAdministrator=false. The local token endpoint only issues a short-lived token for one pre-existing, active bootstrap user; it does not create an account, first administrator, authority membership, or permissions. There is no complete local multi-user login/recovery lifecycle.
- **Seven catalogue families are not server-integrated.** Rainfall, soil, hourly climate, agriculture, equipment faults, telecom faults, and IT faults currently save to device-local records/drafts. The user interface explicitly does not claim that these records were sent to the .NET API or PostgreSQL.
- **Central report/archive workflow remains incomplete.** The reports screen distinguishes local records from central reports; it does not provide a complete central archive API workflow.
- **CLIMATOL does not execute homogenization.** The current Flutter workspace only prepares a local job draft and a QC checklist. The R worker/engine, approved job transport contract, execution, result files, and versioned output archive are absent.
- **Recorder charts, image upload/matching, and AI analysis are not implemented.** RECORDER_CHART_AI_FOUNDATION.md is architecture preparation only. It does not add image picking/upload, protected evidence storage, chart digitization, AI models, or matching APIs.
- **Native platform sources are not committed.** Current CI generates Android, iOS, and Windows runners in temporary workspaces. A clean checkout does not yet contain all native runner projects required for reproducible release builds.
- **Current CI artifacts are not production releases.** Backend and PostgreSQL schema checks passed on the recent head; the latest Client CI remains queued/incomplete and the latest Windows E2E is still being revalidated. CI mobile/desktop bundles still use validation-only signing, iOS is unsigned, and Web is a smoke bundle rather than a deployed production site.
- **Windows installer is not yet a signed final GUI installer.** The clean-machine E2E now installs PostgreSQL, initializes the new METRA database, registers and starts the API service, checks its health and first-run state, and verifies unrelated PostgreSQL services remain unchanged. A signed graphical installer, first-administrator provisioning, and final Flutter desktop packaging remain incomplete.
- **Production signing and delivery remain unavailable.** The iOS job is an unsigned validation build and does not produce a device-installable signed IPA. Windows desktop bundle is unsigned. Android Release CI artifacts use disposable CI-only signing and are not signed with the owner's approved production key. Flutter Web CI output is a smoke artifact, not proof that Flutter Web is the deployed production site. Physical Android 5.0/5.1 ARMv7 device acceptance remains outstanding even though the earlier API 21 x86_64 emulator test passed.

These are blockers rather than claims about future work. No schema, migration, RPC, permission, or identity-provider contract has been invented to bypass them.

## Not yet a production release

The following are release blockers, not assumed completed:

1. Review and commit the generated Android/iOS runner projects, then verify reproducible builds from a clean checkout.
2. Produce and verify a production-signed Android APK/AAB and iOS archive/IPA with approved signing identities and provisioning profiles.
3. Implement a remote HTTPS PostgreSQL authentication/session provider, remove the Supabase Flutter runtime dependency and legacy hosted provider wiring from the final build, then verify multi-user registration, sign-in, recovery, and account lifecycle.
4. Complete real staging acceptance for account switching, station switching, draft recovery, duplicate submissions, review/approval and permission denial.
5. Verify server persistence and operational contracts for reports/archive, CLIMATOL execution, and instrument/device management before enabling those workflows.
6. Station-catalogue review permission, audit, stale-state and operational-status behavior is now covered by the rolled-back local PostgreSQL smoke test. Implement multi-user local authentication and first-administrator provisioning.
7. Complete deployment, monitoring, backup/restore, incident response and NITC hosting acceptance.

## Change control

No production database, schema, RLS, RPC, migration, secret, or cloud deployment change is authorized by this readiness document. Those actions require separate approval. No PR is merged automatically.
