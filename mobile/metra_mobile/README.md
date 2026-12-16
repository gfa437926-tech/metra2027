# METRA 2027 — Mobile (Flutter)

Independent Flutter client source for Android and iOS.

## Requirements
- Flutter 3.47.9 / Dart 3.14.1 (the CI-pinned toolchain)
- Android SDK for Android builds
- Xcode on macOS for iOS builds

## Native platform runners
This checkout currently contains Flutter application source and package configuration,
but does not include the Android or iOS native runner directories. APK/App Bundle and
iOS builds cannot be produced from this checkout until reviewed native runner files
are added. Do not create a duplicate Flutter project directory.

## Run and test
```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=METRA_API_BASE_URL=https://your-api-host
```

## Build (after native runners are added)
```bash
flutter build apk --dart-define=METRA_API_BASE_URL=https://your-api-host
flutter build appbundle --dart-define=METRA_API_BASE_URL=https://your-api-host
# On macOS:
flutter build ios --dart-define=METRA_API_BASE_URL=https://your-api-host
```

## API and authentication

Configure the HTTPS API **origin** (without `/api/v1`) using
`METRA_API_BASE_URL`. The client calls the METRA-owned endpoints:

- `POST /api/v1/auth/login` for provisioned-account sign-in.
- `POST /api/v1/auth/refresh` for single-flight refresh-token rotation.
- `POST /api/v1/auth/logout` for server-side refresh-session revocation.

Access and refresh tokens are stored with `flutter_secure_storage`. The client
restores sessions, refreshes near-expiry access tokens, retries one protected
request after a 401, and clears local credentials on sign-out. Authorization
remains server-side; Flutter does not decode JWT claims to grant permissions.

Flutter remains sign-in-only. Accounts must be provisioned and activated by the
institution. Self-service signup, first-administrator provisioning, and a
verified password-recovery delivery flow are not implemented yet; password
recovery remains administrator-assisted.

## Implemented client capabilities
- Station directory with classic/automatic/synoptic filters, map and list views.
- Station metadata and coordinate validation; missing coordinates are not invented.
- Observation review queue, submission, and review decisions where API contracts exist.
- Authority catalogue view.
- Explicit unavailable states for live weather, alerts, and operational reports
  when no verified source is connected.

## Operational boundaries
- Mobile calls the backend API; it never connects directly to PostgreSQL.
- Database credentials and JWT signing secrets belong only in server-side API configuration.
- Do not insert fixed station IDs, sample observations, or fabricated weather values.
- Map tiles use OpenStreetMap; production deployments must follow provider usage
  policy and attribution requirements.
