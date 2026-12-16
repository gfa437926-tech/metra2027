# METRA 2027 — Flutter

The canonical mobile application source is `flutter-app/`. This delivery target is Flutter/Android; Angular is not part of the mobile product.

## Toolchain

- Flutter 3.47.9 / Dart toolchain pinned in `.github/workflows/client-ci.yml`.
- Android Studio and Android SDK for local Android builds.
- Xcode on macOS for iOS builds.
- The Flutter client calls the METRA API; it never connects directly to PostgreSQL.

## Run and verify

```bash
cd flutter-app
flutter pub get
flutter analyze
flutter test --concurrency=1
```

Configure the API origin at build/run time (HTTPS origin only, without `/api/v1`):

```bash
flutter run --dart-define=METRA_API_BASE_URL=https://your-metra-api.example
```

## Authentication and security

- Authentication is owned by the METRA API: `POST /api/v1/auth/login`, `POST /api/v1/auth/refresh`, and `POST /api/v1/auth/logout`.
- Access/refresh tokens are stored through `flutter_secure_storage`; refresh is single-flight and retries one 401 request only after successful token rotation.
- The server remains authoritative for account state, authority membership, station assignment, individual permission grants and station scope.
- The client does not create identities or assign roles. Account provisioning is an administrative operation; password recovery remains administrator-assisted until a verified server recovery flow is deployed.
- No Supabase SDK, Supabase URL, publishable key, service-role key, or direct database credential is used by this Flutter client.

## Current role allow-list (database truth)

The checked-in local PostgreSQL seed currently grants only:
- `station_head`: `registrations.station.approve`, `users.station.view`, `users.station.manage`.
- `network_director`: `stations.catalogue.review`.
- `system_admin`: `registrations.system.approve`, `users.station.view`, `users.station.manage`, `authority.access.review`, `authority.access.revoke`.
- `observer`, `station_auditor`, `chief_auditor`, `statistics_director`, and `aftn_operator`: no seeded operational permissions.

The SQL seed explicitly leaves observation permission mappings unseeded pending an approved role-to-observation policy. Therefore the Flutter app hides observation capture/review screens for those roles. Do not add permissions by inference from product descriptions; add a reviewed migration and positive/negative PostgreSQL authorization tests first.

## Operational boundaries

The UI contains observation, station, audit, reporting, CLIMATOL, AI, AFTN and specialist workspaces. Their presence does not mean every operation is connected. A workspace is operational only when its API contract, server-side permission, PostgreSQL persistence, audit behavior and positive/negative tests are verified. Unavailable feeds must remain explicitly unavailable; never fabricate live weather or operational records.

## Current integration status

This branch is the Flutter-local-auth integration line. The PostgreSQL backend baseline and role allow-list are maintained on `migration/remove-supabase-postgresql` and still require reviewed integration with this Flutter source. Do not mark the product production-ready until the backend branch is integrated, local PostgreSQL is smoke-tested, all role journeys pass, and device-to-API-to-database E2E checks succeed.

See `DEPLOYMENT.md` and `BUILD_PILOT.md` for environment and Android artifact gates.
