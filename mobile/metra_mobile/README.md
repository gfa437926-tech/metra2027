# METRA 2027 — Mobile (Flutter)

Independent Flutter client for Android, iOS and Web. The active project is this directory; do not create a duplicate Flutter project.

## Requirements

- Flutter SDK pinned by `.github/workflows/client-ci.yml` (3.47.5) and the committed `pubspec.lock`.
- Android Studio / Android SDK for Android builds.
- Xcode on macOS for iOS builds.
- .NET SDK and PostgreSQL 17 only when running the local backend.

## Build-time dependencies and runtime policy

Flutter/Dart packages are resolved at build time and compiled or packaged into the application. The CI guard `tool/check_bundled_runtime_dependencies.py` enforces the approved dependency policy, and the Web build uses `--no-web-resources-cdn` so its CanvasKit/bootstrap resources are bundled locally. The app must not download executable libraries, plugins, scripts, or code updates at runtime.

This does **not** mean the app is fully offline: authenticated API requests, Supabase authentication in hosted mode, and map tiles require network access. Do not put database credentials or Supabase service-role/secret keys in the client.

## Repository setup and native runners

The CI workflow currently generates temporary Android/iOS runners for validation and uploads them as artifacts. Those generated runners are not yet committed native release projects. The current Android artifact uses template signing and the iOS artifact is unsigned; neither is a store-ready production release. Review and commit native runner source, then configure approved signing identities before release.

## Analyze and test

From `mobile/metra_mobile/`:

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --concurrency=1
```

## Hosted Supabase mode

Use the approved deployed HTTPS API origin and Supabase project settings through protected build configuration:

```bash
flutter run \
  --dart-define=METRA_API_BASE_URL=https://your-api-host \
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

The values are placeholders. Never embed a Supabase service-role/secret key in Flutter.



Bootstrap identity requirements and the safe operator sequence are documented in [`docs/local-development/LOCAL-BOOTSTRAP-IDENTITY.md`](../../docs/local-development/LOCAL-BOOTSTRAP-IDENTITY.md). The document is intentionally non-provisioning: it does not seed users/stations or change database grants.

## Local PostgreSQL development mode

The backend now includes direct Npgsql providers for a defined set of local operational workflows. Local mode is restricted to loopback and the database name `metra_local`; it is not a production deployment mode.

Configure the .NET API process using protected local environment variables:

- `METRA_BACKEND_MODE=local`
- `METRA_POSTGRES_CONNECTION_STRING`: loopback PostgreSQL connection to database `metra_local`, using a dedicated non-superuser API role.
- `Authentication__Local__SigningKey`: random secret of at least 32 UTF-8 bytes.
- `Authentication__Local__BootstrapPassword`: local bootstrap password (16–256 characters).
- `Authentication__Local__BootstrapUserId`: GUID of an already seeded, active METRA account.
- `ASPNETCORE_ENVIRONMENT=Development` for local development/test hosting.

The API validates the local account and issues a short-lived token; the bootstrap identity does not create accounts or grant permissions. Keep all local secrets out of source control and never expose the API on a LAN/public interface. Local API health/readiness endpoints are intentionally loopback-only.

Run the Flutter app as a **non-release** build:

Android emulator (API running on the Windows host):
```powershell
adb reverse tcp:5000 tcp:5000
cd mobile/metra_mobile
flutter run --dart-define=METRA_BACKEND_MODE=local --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000
```

The ADB reverse tunnel lets the emulator reach the API through the host's loopback interface, preserving the API's loopback-only security check. Replace port 5000 with the actual local API listening port and use the same port in both sides of the reverse command. The Flutter local auth flow is currently a single configured bootstrap identity, not multi-user registration/login. Local mode is unavailable in release builds and on Flutter Web. The repository does not currently include a Windows desktop runner; Windows is the development host in this setup.

## Implemented client and backend scope

Client capabilities include station directory/workspaces, hourly/daily/phenomenon observation forms, account/station-isolated drafts, idempotent submission, permitted review/approval/return flows, local notifications, catalogue forms and CLIMATOL job setup/QC preparation.

Local PostgreSQL providers currently cover station authorization/directory, station user directory/audit, observation submission/review/queue, registration submission and two-stage review, station assignment, and authority membership/permission-grant read/write workflows. Server-side permissions and validation remain authoritative.

Known limitations that must not be represented as complete:
- Seven catalogue forms remain device-local because approved server contracts are not available.
- Local notifications are not push notifications or server-synchronized alerts.
- Local authentication is one bootstrap identity, not multi-user local account management.
- Local station catalogue review provider is not implemented and fails closed.
- CLIMATOL setup/QC screens do not execute the R homogenization engine.
- Do not fabricate weather values, station coordinates, or operational records.

## Station map

The station directory plots only validated catalogue coordinates and reports records without coordinates rather than fabricating positions. Map tiles use OpenStreetMap; deployments must follow the tile provider's usage policy and attribution requirements.


## Product requirements and design reference (Arabic)

The comprehensive product, UI, field catalogue, workflow, architecture, security, testing, and delivery specification is maintained in [`docs/PRODUCT_REQUIREMENTS_AND_DESIGN_SPEC_AR.md`](docs/PRODUCT_REQUIREMENTS_AND_DESIGN_SPEC_AR.md). Update it whenever a screen, field, workflow, API contract, or release gate changes. It explicitly distinguishes implemented capabilities from pending requirements.
