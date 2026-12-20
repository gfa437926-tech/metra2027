# METRA 2027 Flutter Release Readiness

This document covers only the Flutter application in `mobile/metra_mobile/`. Angular is outside this delivery scope.

## Current application boundaries

- Explicit legacy hosted mode: the Flutter client can authenticate through Supabase and send operational requests to the .NET API; this is not the requested PostgreSQL-only target.
- Default provider selection is now `local` in Flutter and .NET. Stale Supabase credentials are cleared unless `METRA_BACKEND_MODE=supabase` is explicitly selected. This is a fail-closed transition guard, not proof that all Supabase code/dependencies have been removed.
- Local mode uses direct Npgsql providers against the loopback-only `metra_local` database for implemented workflows. Its bootstrap-token endpoint only accepts loopback callers. Native Windows desktop Release may use the explicitly configured loopback HTTP trial API; Android/iOS/Web Release remain HTTPS-only. A secure remote PostgreSQL identity provider is still missing, and the Android app-managed PostgreSQL/API runtime is not implemented.
- Deployed API origins must use HTTPS. HTTP is accepted only for loopback hosts in non-release native development or the explicitly configured Windows desktop Release trial. Web and Android/iOS Release remain HTTPS-only; embedded credentials, paths, query strings and fragments are rejected.
- Supabase publishable/anon credentials are only for the explicitly selected legacy Supabase mode. The PostgreSQL-only release must not embed Supabase keys or any server secret in a client.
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
- `supabase_flutter`: remains a compiled runtime dependency because the legacy explicit Supabase auth path is still present. Default mode now suppresses that provider, but the package and legacy provider code have not yet been removed; this blocks a strict PostgreSQL-only binary.
- `flutter_secure_storage`: compiled plugin integration with platform secure storage.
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
- `METRA_SUPABASE_URL` and `METRA_SUPABASE_PUBLISHABLE_KEY`: legacy-only values; omit them for the PostgreSQL-only product.

Never use a Supabase secret/service-role key in Flutter. Production clients must use HTTPS. The currently implemented bootstrap-token endpoint remains loopback-only, so a production HTTPS PostgreSQL authentication endpoint must still be implemented before a deployed API can support remote clients.

## Local/CI build commands

Run from `mobile/metra_mobile/`:

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release --no-web-resources-cdn
```

Legacy Supabase-mode builds require protected Supabase values. PostgreSQL-only production builds are not yet releasable: a remote .NET token/session provider and multi-user account lifecycle are missing. Local trial builds use the loopback API path. Placeholder credentials must never be shipped.

## Verified in repository/CI

- Flutter source, RTL application shell, authentication gate, station directory and account/station workspaces.
- Hourly, daily and phenomenon observation flows use existing .NET validation/submission contracts.
- Draft and idempotency state is stored through the secure local-store abstraction with account/station isolation and concurrency regression tests.
- Account changes clear the selected station and key station/observation/admin workspaces to discard stale page state; forecast workflows are excluded from METRA.
- Authenticated API calls have bounded token/send/read waits and do not follow redirects.
- API origin configuration is validated before the authenticated application is opened; absent backend-mode selection now defaults to PostgreSQL and does not initialize Supabase.
- Backend observation validators and submission domain validation have corresponding .NET tests.
- Current PR #94 verification (head `0363e97363123804ea164457922c69c0af4dd522`): Local PostgreSQL schema and station-catalogue review smoke passed (`50656709799`); .NET backend build/tests passed (`50656709751`). Client CI (`50656709738`) and Windows installer validation (`50656709793`) were still running at the time of this document update. A separate clean Windows installation E2E passed (`50655697378`): PostgreSQL 17.12, `metra_local`, schema, restricted API role, API service and health endpoint all worked; the pre-existing PostgreSQL service was preserved; setup correctly remained fail-closed with `administrator_setup_required` and `canCreateAdministrator=false`. These are validation results, not signed production releases.

## Additional hardening in the current PR

- Pending-submit account-switch and station-switch regression tests preserve the original account/station draft and retry identity when a response arrives after the active context changes.
- The .NET submission request guard measures the 64 KiB payload ceiling in UTF-8 bytes and has regression cases for the exact boundary and multibyte payloads.
- Named privileged Supabase HTTP clients disable automatic redirects so service-role credentials are not forwarded to a redirect destination.
- The draft sanitizer preserves legitimate meteorological names such as `refreshRate` while rejecting decorated credential names such as `refreshToken` and `access_token_expires_at`.
- Android CI hardening adds the release INTERNET permission, disables app backup for Keystore-bound values, and disables cleartext traffic; a standard-library XML test checks the generated manifest.
- Client CI uses Flutter 3.47.9 for current-platform analysis/builds and Flutter 3.32.8 in the separate Android API 21 compatibility job; widget tests run serially with bounded test/process timeouts. It generates temporary Android/iOS runners for build validation and uploads Web/Android smoke artifacts even when the test step fails. The Android artifact uses template signing only and is not a production-signed release; native runner projects are not yet committed.
- CI enforces the bundled runtime dependency policy and verifies the Web renderer assets are packaged locally.

## Runtime code-loading guard

The client CI workflow runs `tool/check_no_runtime_code_loading.dart` after generating the temporary Android and iOS runners.

The Flutter Web CI and release command use `--no-web-resources-cdn` and a checked-in `web/flutter_bootstrap.js` that sets `canvasKitBaseUrl` to the local `canvaskit/` directory. Client CI verifies that the generated Web output contains the bootstrap, `canvaskit.js`, and `canvaskit.wasm`, and that `index.html` loads that bootstrap. This prevents Flutter's CanvasKit renderer from falling back to Google's CDN. It does not prohibit network access for API requests, hosted authentication, map tiles, or other application data, and it is not a complete network-isolation proof. The guard scans application, platform, asset and Web source for known dynamic-library loading, dynamic class loading, process execution, WebView JavaScript execution, and remote executable-asset URL patterns. It is a heuristic guardrail only: passing it does not prove that a release binary has no runtime code delivery. Release acceptance still requires inspection of the built APK/IPA and a controlled runtime network test.

## Current delivery blockers — 2026-12-20

The following are confirmed from the current source tree and must be closed before the requested PostgreSQL-only, all-platform delivery can be called complete:

- **PostgreSQL-only target is not yet achieved.** `supabase_flutter` remains a direct Flutter runtime dependency; the legacy hosted authentication/reset-password path and multiple .NET service providers still use Supabase. Flutter and .NET now default to `local` provider selection, and Supabase must be explicitly selected; this transition does not remove the legacy package or providers. Local PostgreSQL is currently a loopback-only trial/development mode, not a remote production identity provider. Windows desktop Release may use the explicitly configured `http://127.0.0.1:5000` trial API; Android/iOS/Web Release remain HTTPS-only.
- **First administrator and account lifecycle are not implemented.** Local setup diagnostics currently return canCreateAdministrator=false. The local token endpoint only issues a short-lived token for one pre-existing, active bootstrap user; it does not create an account, first administrator, authority membership, or permissions. There is no complete local multi-user login/recovery lifecycle.
- **Seven catalogue families are not server-integrated.** Rainfall, soil, hourly climate, agriculture, equipment faults, telecom faults, and IT faults currently save to device-local records/drafts. The user interface explicitly does not claim that these records were sent to the .NET API or PostgreSQL.
- **Central report/archive workflow remains incomplete.** The reports screen distinguishes local records from central reports; it does not provide a complete central archive API workflow.
- **CLIMATOL does not execute homogenization.** The current Flutter workspace only prepares a local job draft and a QC checklist. The R worker/engine, approved job transport contract, execution, result files, and versioned output archive are absent.
- **Recorder charts, image upload/matching, and AI analysis are not implemented.** RECORDER_CHART_AI_FOUNDATION.md is architecture preparation only. It does not add image picking/upload, protected evidence storage, chart digitization, AI models, or matching APIs.
- **Native platform sources are not committed.** Current CI generates Android, iOS, and Windows runners in temporary workspaces. A clean checkout does not yet contain all native runner projects required for reproducible release builds.
- **Current CI artifacts are not production releases.** The latest inspected head has successful PostgreSQL schema/smoke and .NET backend runs; Client CI and Windows installer validation were still running. The clean Windows E2E passed on the immediately preceding code state, but its outputs are validation artifacts, not final signed installers or deployed builds.
- **Windows installer is not yet a signed final GUI installer.** The clean-machine E2E now installs PostgreSQL, initializes the new METRA database, registers and starts the API service, checks its health and first-run state, and verifies unrelated PostgreSQL services remain unchanged. A signed graphical installer, first-administrator provisioning, and final Flutter desktop packaging remain incomplete.
- **iOS requires Apple signing assets.** The existing iOS job is an unsigned validation build; it does not produce a device-installable signed IPA. Windows smoke archives are not a signed installation package. Flutter Web CI output is a smoke artifact, not proof that Flutter Web is the deployed production site.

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
