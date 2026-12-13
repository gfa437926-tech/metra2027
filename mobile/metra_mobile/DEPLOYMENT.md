# Flutter runtime and local development configuration

The Flutter client reads its API origin from `METRA_API_BASE_URL` and appends `/api/v1` itself. Do not include that path in the define.

## Hosted Supabase mode

Use the approved HTTPS API origin and Supabase publishable key:

```powershell
cd mobile/metra_mobile
flutter pub get --enforce-lockfile
flutter run --dart-define=METRA_API_BASE_URL=https://api.example.gov.sy --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

All values are placeholders. Do not commit secrets. A Supabase service-role/secret key must never be embedded in the mobile application.

## Local PostgreSQL mode

The local .NET API has direct Npgsql providers for the currently implemented operational workflows. Local mode is a development-only option and is deliberately restricted to loopback and the database `metra_local`.

Set these environment variables on the API process (PowerShell example):

```powershell
$env:METRA_BACKEND_MODE = "local"
$env:METRA_POSTGRES_CONNECTION_STRING = "Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_local_api;Password=<local-secret>"
$env:Authentication__Local__SigningKey = "<random-secret-at-least-32-bytes>"
$env:Authentication__Local__BootstrapPassword = "<local-password-at-least-16-characters>"
$env:Authentication__Local__BootstrapUserId = "<existing-active-account-guid>"
$env:ASPNETCORE_ENVIRONMENT = "Development"
$env:ASPNETCORE_URLS = "http://127.0.0.1:5000"
dotnet run --project backend/Metra.Api
```

Use a dedicated non-superuser PostgreSQL role. The bootstrap user GUID must already identify an active account in the local database. The bootstrap login issues a 30-minute token; it does not create users, activate accounts, or grant station permissions. Keep secrets out of source control and do not expose the local API to a LAN or public interface.

Run the Flutter client in a non-release build.

Windows is the development host in this workflow. The Android runner is generated and tested in CI, but is not checked into this repository. To avoid creating or regenerating platform scaffolding locally, download the `metra-mobile-android-runner-org-metra2027-mobile` artifact from the successful Client CI run for the candidate you intend to test, extract it, and copy its `app/` and Gradle runner files into the existing `mobile/metra_mobile/android/` directory. Do not create a second Flutter project and do not run `flutter create` as part of this setup. The verified Android runner source for the current candidate `e631c6f0fd5b9b8fb09ced795d8ae8112d6b7549` is artifact `16677262631` from Client CI run `49116880831`. The artifact contains the generated `app/` directory and Gradle runner files at its ZIP root. It expires on 2026-12-27; download it from the [matching Client CI run](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880831), and confirm the candidate SHA before copying it. After extraction, verify the application ID is `org.metra2027.mobile` and run the checked-in manifest policy helper:

```powershell
cd mobile/metra_mobile
python tool/secure_android_manifest.py android/app/src/main/AndroidManifest.xml android/app/src/debug/AndroidManifest.xml
```

The main/release manifest keeps cleartext traffic disabled. The debug-only manifest permits HTTP so the local loopback API can be reached; the Flutter API configuration still accepts HTTP only for localhost/127.0.0.1/::1 in explicit local mode. Keep the local API bound to loopback and run the Flutter mobile app on an Android emulator:

```powershell
adb reverse tcp:5000 tcp:5000
flutter run --dart-define=METRA_BACKEND_MODE=local --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000
```

The ADB reverse tunnel forwards the emulator's loopback port to the Windows host, so the API sees a loopback client and its local-only checks remain effective. If you change the API port, update the API URL and both ADB port values. HTTP is accepted only for explicit non-release local mode and loopback hosts; LAN/public HTTP is rejected. Local auth is currently one configured bootstrap identity, not multi-user registration/login. Local mode is not available on Flutter Web or release builds.

## Verification and release boundary

- `GET /api/v1/health` is an API liveness check.
- `GET /api/v1/health/local-postgres` is loopback-only and verifies local PostgreSQL/schema/auth readiness.
- `GET /api/v1/ready` checks the hosted provider dependencies; it is not the local PostgreSQL readiness endpoint.
- A successful Flutter build does not prove database readiness or complete operational workflows.
- CI currently validates Web/Android smoke builds and an unsigned iOS build. Android template signing and unsigned iOS output are not production release packages.
- Generated Android/iOS runner source is currently published as CI artifacts and is not checked into the repository. The Android runner artifact was inspected for this candidate: application ID/namespace are `org.metra2027.mobile`, Java/Kotlin target is 17, release cleartext traffic is disabled, and the debug-only manifest enables cleartext for the local emulator workflow. It must still be copied into the existing `android/` directory and committed after local review; no second Flutter project or `flutter create` is needed. Production signing, staging acceptance, deployment, backup/restore, and NITC hosting acceptance remain separate release gates.

## Bundled runtime dependencies

Dart/Flutter dependencies are resolved at build time and bundled/compiled into the app. Web CanvasKit/bootstrap resources are built locally with `--no-web-resources-cdn`. No remote executable code/plugin loading is intended. API, auth, data, and map tile network requests still require connectivity.


## Current verified local-trial build — 2026-12-13

- Verified application/code candidate on PR #78: `e631c6f0fd5b9b8fb09ced795d8ae8112d6b7549` (the PR remains an open draft; subsequent commits update documentation only).
- Client CI: [49116880831](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880831) — success; Flutter analyze, 396 tests, Web/Android smoke builds, unsigned iOS build, and Windows PostgreSQL script checks passed.
- Backend CI: [49116880916](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880916) — success.
- PostgreSQL schema CI: [49116880840](https://github.com/gfa437926-tech/metra2027/actions/runs/49116880840) — success.
- Android local Debug APK artifact: `16677198068`; SHA-256: `8ccde4754c07d31994160c71adf431a927a19a35b90915f8c99b70687784e693`.
- The APK was built and its ZIP structure verified in CI; this is not evidence of a successful install/login/database round trip on the operator's workstation.
