# METRA 2027 — Mobile (Flutter)

Independent Flutter client for Android, iOS and Web. The active project is this directory; do not create a duplicate Flutter project.

## Requirements

- Flutter SDK pinned by `.github/workflows/client-ci.yml` (3.47.9 for standard builds; Android API 21 uses its separately pinned compatibility toolchain) and the committed `pubspec.lock`.
- Android Studio / Android SDK for Android builds.
- Xcode on macOS for iOS builds.
- .NET SDK and PostgreSQL 17 only when running the local backend.

## Build-time dependencies and runtime policy

Flutter/Dart packages are resolved at build time and compiled or packaged into the application. The CI guard `tool/check_bundled_runtime_dependencies.py` enforces the approved dependency policy, and the Web build uses `--no-web-resources-cdn` so its CanvasKit/bootstrap resources are bundled locally. The app must not download executable libraries, plugins, scripts, or code updates at runtime.

This does **not** mean the app is fully offline: authenticated API requests and map tiles require network access. Never embed PostgreSQL connection strings, database passwords, signing secrets, or other server credentials in the Flutter client.

## Repository setup and native runners

The CI workflow currently generates temporary Android/iOS runners for validation and uploads them as artifacts. Those generated runners are not yet committed native release projects. The current Android artifact uses template signing and the iOS artifact is unsigned; neither is a store-ready production release. Review and commit native runner source, then configure approved signing identities before release.

## Analyze and test

From `mobile/metra_mobile/`:

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-fatal-infos
flutter test --concurrency=1
```

## Hosted PostgreSQL mode

A remote PostgreSQL deployment is accessed only through the .NET API over HTTPS. The Flutter client must never connect directly to a remote PostgreSQL port or embed a database password. The remote PostgreSQL identity/session provider and multi-user account lifecycle are not implemented yet; selecting a hosted backend therefore fails closed and displays the configuration screen rather than attempting local credentials.

Do not put database usernames, passwords, connection strings, private signing keys, or server-side API secrets in source files or build-time defines.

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

Desktop / Windows host:
```bash
flutter run \
  --dart-define=METRA_BACKEND_MODE=local \
  --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000
```

Android emulator (API running on the host computer):
```bash
flutter run \
  --dart-define=METRA_BACKEND_MODE=local \
  --dart-define=METRA_API_BASE_URL=http://10.0.2.2:5000
```

Replace port 5000 with the actual local API listening port. The local Flutter auth flow is currently a single configured bootstrap identity, not multi-user registration/login. It is a workstation/Windows desktop trial flow only; Android Release does not include a managed PostgreSQL/API server runtime, and Flutter Web does not support this local token flow.

## Implemented client and backend scope

Client capabilities include station directory/workspaces, hourly/daily/phenomenon observation forms, account/station-isolated drafts, idempotent submission, permitted review/approval/return flows, local notifications, catalogue forms and CLIMATOL job setup/QC preparation.

Local PostgreSQL providers currently cover station authorization/directory, station user directory/audit, observation submission/review/queue, registration submission and two-stage review, station assignment, and authority membership/permission-grant read/write workflows. Server-side permissions and validation remain authoritative.

Known limitations that must not be represented as complete:
- The Flutter client no longer includes the Supabase runtime dependency or Supabase authentication UI. The .NET solution still contains legacy provider implementation/configuration that must be isolated or removed before claiming a PostgreSQL-only backend binary.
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
