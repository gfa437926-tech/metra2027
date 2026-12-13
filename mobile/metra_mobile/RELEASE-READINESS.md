# METRA 2027 Flutter Release Readiness

This document covers only the Flutter application in `mobile/metra_mobile/`. Angular is outside this delivery scope.

## Current application boundaries

- Hosted mode: the Flutter client authenticates through Supabase and sends operational requests to the .NET API.
- Local development mode: the .NET API can use direct Npgsql PostgreSQL providers against the loopback-only `metra_local` database for the implemented operational workflows. This is a development baseline, not a production hosting configuration.
- Deployed API origins must use HTTPS. HTTP is accepted only for loopback hosts in an explicit non-release local build. Embedded credentials, paths, query strings and fragments are rejected.
- Use a Supabase publishable key or the legacy `anon` JWT key. Never embed a Supabase `service_role` key or any server secret in a mobile/web client.
- The client does not contain production API credentials. Configuration is supplied at build time.
- Local catalogue records and local notifications remain device-local features. They are not server synchronization, push delivery, or an operational server archive. The local station-catalogue review provider is not implemented and fails closed.
- Local authentication currently supports one configured bootstrap identity; it is not a multi-user local signup/login system.
- CLIMATOL now has a separately validated Windows worker foundation that invokes the pinned R `climatol` engine on a narrow, validated manifest and preserves source inputs. This worker is not yet integrated with Flutter job submission, an API queue, durable result retrieval, reviewer acceptance, or production export. It is not evidence that METRA operational datasets have passed scientific acceptance.
- Forecast-only screens are excluded from the METRA observation workflow and main navigation; METRA is for observation collection, validation, review, reporting and archiving.
- Server-side permissions and validation remain authoritative. The client fails closed when identity or configuration is missing.

## Runtime dependency and built-in delivery policy

The app must not download, install, interpret, or execute application libraries or executable modules after launch. All Flutter/Dart packages are resolved during development/CI and compiled or packaged into the release artifact.

Current direct runtime packages in `pubspec.yaml`:
- `http`: compiled client-side API transport; it does not install code or create a server.
- `supabase_flutter`: compiled authentication/client integration; it still communicates with the configured Supabase service in hosted mode.
- `flutter_secure_storage`: compiled plugin integration with platform secure storage.
- `shared_preferences`: compiled plugin integration for local preferences.
- `flutter_map` and `latlong2`: compiled map rendering and coordinate support. Map tiles, if enabled, are data fetched from the configured tile source and are not executable libraries.

Development-only dependencies (`flutter_test` and `flutter_lints`) are not application runtime packages. The lockfile must be committed and CI must use `flutter pub get --enforce-lockfile`.

This policy does not mean the app is fully offline: API calls, hosted authentication, map tiles, and other explicitly configured data services may use the network. No runtime package manager, remote Dart code loader, remote JavaScript module loader, or remote executable plugin installer is permitted. Any new runtime dependency must be reviewed for its network behavior, platform code, license, and inclusion in release artifacts before approval.

For Web, build with `flutter build web --release --no-web-resources-cdn` so Flutter's CanvasKit renderer is bundled in `build/web/canvaskit/` rather than fetched from Google's renderer CDN. The source guard and Web bundle check are defense-in-depth checks, not proof of complete network isolation. Release acceptance must inspect the built artifacts and test with external executable-code origins blocked.

## Local PostgreSQL development

The local API mode is intended for a developer workstation with PostgreSQL installed directly (Docker is not required). The documented database name is `metra_local`; the API connects through a loopback connection string using a dedicated non-superuser role. Local mode requires the development environment, a local signing key of at least 32 bytes, a bootstrap password, and the GUID of an existing active account. It is restricted to loopback and is not a Web or production release mode.

Implemented local providers cover the defined station authorization/directory, station user directory/audit, observation draft/submission/review/queue, registration review, station assignment, and authority membership/permission-grant workflows. The station catalogue review provider remains unavailable and fails closed. Local authentication is a single bootstrap identity; do not describe it as general multi-user account lifecycle support.

The database/schema smoke workflow is guarded to the local `metra_local` target and loopback. No production database, hosted database, or unrelated database is an authorized target.

## Approved native application identity

The owner approved `org.metra2027.mobile` as the permanent Android application ID and iOS bundle identifier. Client CI generates Android and iOS runner projects with this identity, asserts the generated identifiers, and uploads the generated native runner source as separate diagnostic artifacts. These generated sources still need review and must be committed into `mobile/metra_mobile/android/` and `mobile/metra_mobile/ios/` before a clean-checkout native build can be called reproducible.

## Required hosted build-time configuration

Provide these values through a protected CI/release environment; do not commit secrets:

- `METRA_API_BASE_URL`: HTTPS origin of the deployed .NET API.
- `METRA_SUPABASE_URL`: HTTPS Supabase project origin.
- `METRA_SUPABASE_PUBLISHABLE_KEY`: Supabase publishable key, or a legacy anon JWT key whose role claim is `anon`.

Never use a Supabase secret/service-role key in Flutter. Never use a localhost, emulator-only, or plaintext HTTP endpoint for a production build.

## Local/CI build commands

Run from `mobile/metra_mobile/`:

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release --no-web-resources-cdn
```

Hosted release builds must additionally receive real protected API/Supabase values. Local development builds must use the documented local-mode settings and loopback URL for the relevant target. Placeholder credentials must never be shipped.

## Verified in repository/CI

Verified candidate: `ea5c7c754bfef37e76275818d3c45fdf64e5374a` on PR #78, branch `fix/flutter-ci-regressions-2026-12-12` (2026-12-13). The PR remains a draft and is not merged. A subsequent PR head `e9db394af53bb3f5702c1cb6a67a52e68813f6d7` is undergoing a separate CI run; do not transfer the earlier run's result to that newer commit.

- Client CI run `49098903320`: **success**. Flutter analyze and serial tests passed; Windows PostgreSQL script tests passed; Flutter Web build and local CanvasKit/bootstrap checks passed; Android Release smoke APK and local-loopback Debug APK builds passed with non-empty output and ZIP integrity checks; unsigned iOS build passed and its app bundle/Info.plist checks passed.
- Windows CI rejected remote host values and the `localhost` alias before PostgreSQL access, and exercised all four local PostgreSQL scripts with a temporary fake `psql` command to verify that pre-existing process values for `PGHOST`, `PGPORT`, `PGUSER`, `PGDATABASE`, `PGCONNECT_TIMEOUT`, and `PGSSLMODE` are restored after each script.
- Backend build and API/domain tests, run `49098903317`: **success**.
- Local PostgreSQL schema/smoke workflow, run `49098903333`: **success**.
- Artifacts published for that exact candidate: Web `16670630097`; Android Release smoke APK `16670630077`; unsigned iOS app `16670220810`; Android native runner source `16670072142`; Android local Debug APK `16669897850`; iOS native runner source `16669498081`. GitHub lists these artifacts as unexpired at the time of verification (expiration 2026-12-27).
- Android Release uses template signing only; the Debug APK is a local-loopback trial build. Neither is a production-signed release. iOS output is unsigned and is not a signed IPA.
- The newer PR head `e9db394af53bb3f5702c1cb6a67a52e68813f6d7` has successful Backend run `49099367239` and PostgreSQL schema run `49099367205`; Client CI run `49099367234` is still running. These results are tracked separately from the verified `ea5c7c75` artifacts.
- CI success does not prove that PostgreSQL is installed/configured on the operator's Windows workstation or that the app has passed a real Windows/API/database end-to-end trial. It also does not prove production signing, deployment, or store acceptance.

## Additional hardening in the current PR

- Pending-submit account-switch and station-switch regression tests preserve the original account/station draft and retry identity when a response arrives after the active context changes.
- The .NET submission request guard measures the 64 KiB payload ceiling in UTF-8 bytes and has regression cases for the exact boundary and multibyte payloads.
- Named privileged Supabase HTTP clients disable automatic redirects so service-role credentials are not forwarded to a redirect destination.
- The draft sanitizer preserves legitimate meteorological names such as `refreshRate` while rejecting decorated credential names such as `refreshToken` and `access_token_expires_at`.
- Android CI hardening adds the release INTERNET permission, disables app backup for Keystore-bound values, and disables cleartext traffic; a standard-library XML test checks the generated manifest.
- Client CI pins Flutter 3.47.5 to the committed lockfile and runs widget tests serially with bounded test/process timeouts. It generates temporary Android/iOS runners for build validation and uploads Web/Android smoke artifacts even when the test step fails. The Android artifact uses template signing only and is not a production-signed release; native runner projects are not yet committed.
- CI enforces the bundled runtime dependency policy and verifies the Web renderer assets are packaged locally.

## Runtime code-loading guard

The client CI workflow runs `tool/check_no_runtime_code_loading.dart` after generating the temporary Android and iOS runners.

The Flutter Web CI and release command use `--no-web-resources-cdn` and a checked-in `web/flutter_bootstrap.js` that sets `canvasKitBaseUrl` to the local `canvaskit/` directory. Client CI verifies that the generated Web output contains the bootstrap, `canvaskit.js`, and `canvaskit.wasm`, and that `index.html` loads that bootstrap. This prevents Flutter's CanvasKit renderer from falling back to Google's CDN. It does not prohibit network access for API requests, hosted authentication, map tiles, or other application data, and it is not a complete network-isolation proof. The guard scans application, platform, asset and Web source for known dynamic-library loading, dynamic class loading, process execution, WebView JavaScript execution, and remote executable-asset URL patterns. It is a heuristic guardrail only: passing it does not prove that a release binary has no runtime code delivery. Release acceptance still requires inspection of the built APK/IPA and a controlled runtime network test.

## Not yet a production release

The following are release blockers, not assumed completed:

1. Review and commit the generated Android/iOS runner projects, then verify reproducible builds from a clean checkout.
2. Produce and verify a production-signed Android APK/AAB and iOS archive/IPA with approved signing identities and provisioning profiles.
3. Supply production API/Supabase configuration through protected release secrets and verify the deployed HTTPS endpoint, TLS, authentication, and account lifecycle.
4. Complete real staging acceptance for account switching, station switching, draft recovery, duplicate submissions, review/approval and permission denial.
5. Verify server persistence and operational contracts for reports/archive, CLIMATOL execution, and instrument/device management before enabling those workflows.
6. Implement and validate any remaining local operational providers, including station-catalogue review, and determine whether multi-user local authentication is required for the local trial.
7. Complete deployment, monitoring, backup/restore, incident response and NITC hosting acceptance.

## Change control

No production database, schema, RLS, RPC, migration, secret, or cloud deployment change is authorized by this readiness document. Those actions require separate approval. No PR is merged automatically.

## Latest verified CI candidate — 2026-12-13

This section supersedes earlier candidate/run/artifact references above for the latest verified candidate only.

- Candidate commit: `73d7f56b18986c63798bc87cb3ce5b8c6220d42b`.
- Client CI run `49113839840`: **success**. Flutter analyze passed; **396 Flutter tests passed**; Flutter Web build passed; Android Release smoke APK and local-loopback Debug APK both built and passed output verification; unsigned iOS build passed; Windows local PostgreSQL setup-script checks passed.
- Backend build and tests run `49113839853`: **success**.
- Local PostgreSQL schema workflow run `49113839849`: **success**.
- Artifacts for this exact candidate: Android Release smoke APK `16676281539`; Android local Debug APK `16676121909`; Flutter Web smoke build `16675544039`; Android native runner source `16675973046`; unsigned iOS app `16675679545`; iOS native runner source `16676003174`.
- Artifact expiry reported by GitHub: 2026-12-27. Download from the run's Actions artifacts; do not use an artifact from a different commit as a substitute.
- The Release APK uses template signing only. The Debug APK is intended for local loopback trial and is not production-signed. The iOS output is unsigned. None is a store-ready release.
- The PR remains open and draft. CI has not performed a real Windows workstation end-to-end test with the operator's PostgreSQL installation, .NET API, and Android emulator. Database persistence, local login, station permissions, and operational flows still require that acceptance test.


## Latest verified CI candidate — 2026-12-13 (updated)

This section supersedes earlier candidate/run/artifact references above for the latest verified candidate only.

- Candidate commit: `df46a9a012b0833ea60064b8f3e86880dde6d435` on PR #78, branch `fix/flutter-ci-regressions-2026-12-12`.
- Client CI run `49115031689`: **success**. Flutter dependency policy and lockfile checks passed; Flutter analyze passed; **396 Flutter tests passed**; Flutter Web build and local renderer/bootstrap checks passed; Android manifest policy tests passed; Android Release smoke APK and local-loopback Debug APK both built and passed output verification; unsigned iOS build and bundle checks passed; Windows local PostgreSQL setup-script tests passed.
- Backend build and tests run `49115031670`: **success**. .NET API build succeeded and **349 API/domain tests passed**; production container image build passed.
- Local PostgreSQL schema workflow run `49115031664`: **success**. The isolated schema smoke created a temporary database, applied the core baseline twice for idempotency, installed the two-stage registration workflow, seeded the reviewed role/permission catalogue, verified authorization/operational contracts, and exercised registration review in a rolled-back transaction.
- Artifacts for this exact candidate: Android Release smoke APK `16676367651`; Android local Debug APK `16676423026`; Flutter Web smoke build `16677175857`; Android native runner source `16676407719`; unsigned iOS app `16676338774`; iOS native runner source `16676975895`.
- Artifact expiry reported by GitHub: 2026-12-27. Download only from [Client CI run 49115031689](https://github.com/gfa437926-tech/metra2027/actions/runs/49115031689); do not substitute artifacts from a different commit.
- The Android Release APK uses template signing only. The Debug APK is for local loopback trial and is not production-signed. The iOS output is unsigned. None is a store-ready release.
- The PR remains open and draft. CI has not performed a real Windows workstation end-to-end test with the operator's PostgreSQL installation, .NET API, and Android emulator. Database persistence, local login, station permissions, and operational flows still require that acceptance test.

## Latest verified PR head — 2026-12-13 (current)

This section supersedes every earlier candidate, run, and artifact reference in this document.

- Verified application/code candidate: `e631c6f0fd5b9b8fb09ced795d8ae8112d6b7549`. PR #78 remains open as a draft and has not been merged. Two subsequent commits update only these readiness/deployment documents; no application, API, SQL, or workflow source changed after the verified code candidate.
- Client CI run [49116880831](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880831): **success**. Flutter analyze passed; **396 Flutter tests passed**; Flutter Web smoke build passed; Android Release smoke APK and local-loopback Debug APK builds and ZIP checks passed; unsigned iOS build passed; Windows local PostgreSQL script checks passed.
- Backend CI run [49116880916](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880916): **success**. The .NET API build and test job passed.
- Local PostgreSQL schema CI run [49116880840](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880840): **success**.
- Exact-head artifacts (GitHub expiry: 2026-12-27): Android local Debug APK `16677198068`; Android Release smoke APK `16676674629`; Flutter Web smoke build `16677208068`; Android native runner `16677262631`; unsigned iOS app `16677068219`; iOS native runner `16677147970`. Download only from the matching Client CI run.
- The Debug APK is a local-loopback trial build. The Release APK uses template signing only. The iOS app is unsigned. None is a production-signed/store-ready release.
- Android Debug APK SHA-256: `8ccde4754c07d31994160c71adf431a927a19a35b90915f8c99b70687784e693`.
- The Android runner source is generated in CI and remains separate from the Flutter source tree; it is not committed under `mobile/metra_mobile/android/`.
- CI has not performed a real Windows workstation end-to-end trial against the operator's PostgreSQL installation, local .NET API, and Android emulator. Actual login, persistence, station permissions, and operational workflows still require that integrated trial.
- Local mode remains a development baseline: one configured bootstrap identity, and only the documented Npgsql-backed workflows. Station catalogue review and other explicitly unavailable modules remain fail-closed/UI-only. No production signing, deployment, or NITC acceptance is implied.


## Latest verified PR #81 candidate — 2026-12-13

This section supersedes earlier PR #78/PR #81 candidate, run, and artifact references above for the current delivery branch.

- Current PR: [#81](https://github.com/gfa437926-tech/metra2027/pull/81), branch `feature/climatol-worker-foundation-2026-12-13`, base `fix/flutter-ci-regressions-2026-12-12`. PR remains open and draft; it has not been merged.
- Candidate commit: `21a786f00f67d865fe9b50e30f46422a1ef8dbc9`.
- Client CI [49139508967](https://github.com/gfa437926-tech/metra2027/actions/runs/49139508967): **success**. Windows local PostgreSQL setup-script checks, Flutter analyze/tests, Flutter Web/Android build, and unsigned iOS validation jobs all succeeded.
- CLIMATOL worker CI [49139508963](https://github.com/gfa437926-tech/metra2027/actions/runs/49139508963): **success**. Windows smoke and worker contract/validation jobs succeeded.
- Exact-head Client CI artifacts (GitHub reported unexpired at verification): Android local Debug APK `16686971701`; Android Release smoke APK `16686503475`; Flutter Web smoke build `16686403836`; unsigned iOS app `16687495307`; Android runner source `16686473594`; iOS runner source `16686609867`; Flutter test diagnostics `16686487918`. Download only from Client CI run `49139508967`.
- Android Release smoke uses template signing only. Android Debug is a local-loopback development build. iOS output is unsigned. None is a production-signed/store-ready release.
- The CLIMATOL worker validates a constrained manifest, stages and hashes input copies, runs the pinned R homogenization engine, records outputs/metadata, and verifies source inputs remain unchanged. CI success validates the worker fixture and contract, not the scientific acceptance of METRA datasets or end-to-end integration with the Flutter/API workflow.
- CI does not establish that PostgreSQL is installed/configured on the operator's Windows workstation, nor does it prove a real Android-emulator/API/database login and persistence round trip.
- Remaining release gates include committing/reviewing native runner projects, real local PostgreSQL end-to-end acceptance, closing the documented local-provider and multi-user-auth gaps, integrating CLIMATOL job orchestration and reviewed result lifecycle, production signing, staging acceptance, deployment/monitoring/backup, and NITC hosting acceptance.
