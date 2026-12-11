# METRA 2027 Flutter Release Readiness

This document covers only the Flutter application in `mobile/metra_mobile/`. Angular is outside this delivery scope.

## Current application boundaries

- The Flutter client authenticates through Supabase and sends operational requests to the .NET API.
- Deployed API origins must use HTTPS. HTTP is accepted only for loopback hosts in an explicit non-release `local` build; this does not imply that the local backend provider is implemented. Embedded credentials, paths, query strings and fragments are rejected.
- Use a Supabase publishable key or the legacy `anon` JWT key. Never embed a Supabase `service_role` key or any server secret in a mobile/web client.
- The client does not contain production API credentials. Configuration is supplied at build time.
- Local catalogue records and local notifications are device-local features. They are not server synchronization, push delivery, or an operational server archive.
- CLIMATOL currently provides job setup/QC preparation only. It does not claim to run the R homogenization engine.
- Forecast-only screens are excluded from the METRA observation workflow and main navigation; METRA is for observation collection, validation, review, reporting and archiving.
- Server-side permissions and validation remain authoritative. The client fails closed when identity or configuration is missing.

## Runtime dependency and built-in delivery policy

The app must not download, install, interpret, or execute application libraries or executable modules after launch. All Flutter/Dart packages are resolved during development/CI and compiled or packaged into the release artifact.

Current direct runtime packages in `pubspec.yaml`:
- `http`: compiled client-side API transport; it does not install code or create a server.
- `supabase_flutter`: compiled authentication/client integration; it still communicates with the configured Supabase service.
- `flutter_secure_storage`: compiled plugin integration with platform secure storage.
- `shared_preferences`: compiled plugin integration for local preferences.
- `flutter_map` and `latlong2`: compiled map rendering and coordinate support. Map tiles, if enabled, are data fetched from the configured tile source and are not executable libraries.

Development-only dependencies (`flutter_test` and `flutter_lints`) are not application runtime packages. The lockfile must be committed and CI must use `flutter pub get --enforce-lockfile`.

This policy does not mean the app is fully offline: API calls, authentication, map tiles, and other explicitly configured data services may use the network. No runtime package manager, remote Dart code loader, remote JavaScript module loader, or remote executable plugin installer is permitted. Any new runtime dependency must be reviewed for its network behavior, platform code, license, and inclusion in release artifacts before approval.

For Web, build with `flutter build web --release --no-web-resources-cdn` so Flutter's CanvasKit renderer is bundled in `build/web/canvaskit/` rather than fetched from Google's renderer CDN. The source guard and Web bundle check are defense-in-depth checks, not proof of complete network isolation. Release acceptance must inspect the built artifacts and test with external executable-code origins blocked.

## Approved native application identity

The owner approved `org.metra2027.mobile` as the permanent Android application ID and iOS bundle identifier. Client CI now generates Android and iOS runner projects with this identity, asserts the generated identifiers, and uploads the generated native runner source as separate diagnostic artifacts. These generated sources still need review and must be committed into `mobile/metra_mobile/android/` and `mobile/metra_mobile/ios/` before a clean-checkout native build can be called reproducible.

## Required build-time configuration

Provide these values through a protected CI/release environment; do not commit secrets:

- `METRA_API_BASE_URL`: HTTPS origin of the deployed .NET API, for example `https://api.example.org`.
- `METRA_SUPABASE_URL`: HTTPS Supabase project origin.
- `METRA_SUPABASE_PUBLISHABLE_KEY`: Supabase publishable key, or a legacy anon JWT key whose role claim is `anon`.

Never use a Supabase secret/service-role key in Flutter. Never use a localhost, emulator-only, or plaintext HTTP endpoint for a production build.

## Local/CI build commands

Run from `mobile/metra_mobile/`:

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release --no-web-resources-cdn \
  --dart-define=METRA_API_BASE_URL=https://api.example.org \
  --dart-define=METRA_SUPABASE_URL=https://project.example.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=sb_publishable_REPLACE_ME
```

Use actual protected deployment values in CI. The example values above are placeholders and must not be shipped.

## Verified in repository/CI

- Flutter source, RTL application shell, authentication gate, station directory and account/station workspaces.
- Hourly, daily and phenomenon observation flows use existing .NET validation/submission contracts.
- Draft and idempotency state is stored through the secure local-store abstraction with account/station isolation and concurrency regression tests.
- Account changes clear the selected station and key station/observation/admin workspaces to discard stale page state; forecast workflows are excluded from METRA.
- Authenticated API calls have bounded token/send/read waits and do not follow redirects.
- API and Supabase client configuration are validated before the authenticated application is opened.
- Backend observation validators and submission domain validation have corresponding .NET tests.

## Additional hardening in the current PR

- Pending-submit account-switch and station-switch regression tests preserve the original account/station draft and retry identity when a response arrives after the active context changes.
- The .NET submission request guard measures the 64 KiB payload ceiling in UTF-8 bytes and has regression cases for the exact boundary and multibyte payloads.
- Named privileged Supabase HTTP clients disable automatic redirects so service-role credentials are not forwarded to a redirect destination.
- The draft sanitizer now preserves legitimate meteorological names such as `refreshRate` while still rejecting decorated credential names such as `refreshToken` and `access_token_expires_at`.
- Android CI hardening adds the release INTERNET permission, disables app backup for Keystore-bound values, and disables cleartext traffic; a standard-library XML test checks the generated manifest.
- Client CI pins Flutter 3.47.5 to the committed lockfile and runs widget tests serially with bounded test/process timeouts. It also generates temporary Android/iOS runners for build validation and uploads Web/Android smoke artifacts even when the test step fails, so a non-release diagnostic build can be inspected independently. The Android artifact uses only the generated template signing configuration and is not a production-signed release; native runner projects are not yet committed to the application.
- These latest changes are committed on the PR branch; their current CI run must complete successfully before treating the new regression coverage and native build checks as verified.

## Runtime code-loading guard

The client CI workflow runs `tool/check_no_runtime_code_loading.dart` after generating the temporary Android and iOS runners.

The Flutter Web CI and release command use `--no-web-resources-cdn` and a checked-in `web/flutter_bootstrap.js` that sets `canvasKitBaseUrl` to the local `canvaskit/` directory. Client CI verifies that the generated Web output contains the bootstrap, `canvaskit.js`, and `canvaskit.wasm`, and that `index.html` loads that bootstrap. This specifically prevents Flutter's CanvasKit renderer from falling back to Google's CDN. It does not prohibit network access for API requests, authentication, map tiles, or other application data, and it is not a complete network-isolation proof. The guard scans application, platform, asset and Web source for known dynamic-library loading, dynamic class loading, process execution, WebView JavaScript execution, and remote executable-asset URL patterns. It is a heuristic guardrail only: passing it does not prove that a release binary has no runtime code delivery. Release acceptance still requires inspection of the built APK/IPA and a controlled runtime network test.

## Not yet a production release

The following are release blockers, not assumed completed:

1. The permanent application ID/bundle identifier is approved as `org.metra2027.mobile`. CI generates runners with this exact identity and uploads their source for review, but the native runner projects are not yet committed. Review and commit the generated projects, then verify reproducible builds from a clean checkout.
2. Produce and verify an Android release APK/AAB and an iOS archive/IPA with the approved signing identities and provisioning profiles.
3. Supply production API/Supabase configuration through protected release secrets and verify the deployed HTTPS endpoint, TLS, authentication, and account lifecycle.
4. Complete real staging acceptance for account switching, station switching, draft recovery, duplicate submissions, review/approval and permission denial.
5. Verify server persistence and operational contracts for reports/archive, CLIMATOL execution, and instrument/device management before enabling those workflows.
6. Complete deployment, monitoring, backup/restore, incident response and NITC hosting acceptance.

## Change control

No production database, schema, RLS, RPC, migration, secret, or cloud deployment change is authorized by this readiness document. Those actions require separate approval. No PR is merged automatically.
## Current candidate validation

The Flutter client workflow is path-filtered to changes under `mobile/metra_mobile/` (or its workflow definitions). The local-PostgreSQL PR originally changed only backend/database paths, so its latest commits did not automatically receive a Flutter client run. This readiness-file update deliberately brings the Flutter path into the PR diff so analyze, the complete serial widget-test suite, and Web/Android/iOS smoke-build jobs run against the current candidate commit. Results must be read from that run; older client results from the PR base branch are not evidence that this candidate passed.


## CI revalidation note (2026-12-12)

The previous Client CI run `48879281624` stopped producing fresh job/artifact updates while GitHub continued to report the Android/Web and serial Flutter-test jobs as `in_progress`. Its iOS unsigned validation completed successfully, and the backend plus local PostgreSQL checks completed successfully. Do not treat the two stale jobs as passed. This commit changes the Flutter release-readiness file to trigger a fresh path-filtered Client CI run on the current PR head. Use only the new run's results and artifacts for candidate acceptance; if it stalls again, inspect the job diagnostics and runner status rather than promoting older artifacts.
