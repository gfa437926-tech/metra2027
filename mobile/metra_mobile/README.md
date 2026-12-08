# METRA 2027 — Mobile (Flutter)

Independent Flutter client for Android, iOS and Web.

## Requirements
- Use the Flutter SDK version pinned by `.github/workflows/client-ci.yml` (currently Flutter 3.47.5); use the committed `pubspec.lock`.
- Android Studio / Android SDK for Android builds.
- Xcode on macOS for iOS builds.

## Repository setup

The Flutter project already exists in this directory. **Do not run `flutter create` and do not create a second Flutter project or duplicate directory.**

The CI workflow currently generates temporary Android/iOS runners for smoke validation. Those generated runners are not committed native release projects. Until reviewed native runners and signing configuration are committed, use CI smoke artifacts for diagnostics only; they are not production release packages.

## Run and test

From `mobile/metra_mobile/`:

```bash
flutter pub get
flutter analyze
flutter test --concurrency=1
```

For an operational Supabase-backed run, supply the real deployed HTTPS API origin and Supabase project settings through protected environment configuration:

```bash
flutter run \
  --dart-define=METRA_API_BASE_URL=https://your-api-host \
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

The values above are placeholders. Do not commit real credentials. Never place a Supabase service-role/secret key in the Flutter client.

## API, authentication and operational boundaries

The API client is in `lib/core/api/metra_api_client.dart`. Configure the API **origin** (without `/api/v1`) using `METRA_API_BASE_URL`. Production builds require HTTPS. Non-release local mode accepts HTTP only for loopback hosts, but this is a URL-validation allowance—not evidence that a working local .NET persistence/authentication provider exists.

The app currently authenticates through Supabase and sends operational requests to the .NET API. It must not connect directly to PostgreSQL or operational Supabase tables. Server-side permissions and validation remain authoritative.

Implemented client capabilities include:
- Station directory and account/station workspaces.
- Hourly, daily and phenomenon observation forms.
- Account/station-isolated local drafts and idempotent observation submission.
- Submitted-observation review queue, approval and return-for-correction flows where the existing API permissions/contracts allow them.
- Local notification center and local catalogue records.

Important limitations:
- Seven catalogue forms remain device-local because approved server contracts are not available for them.
- Local notifications are not push notifications or server-synchronized alerts.
- The local backend mode currently fails closed; it is not a functioning PostgreSQL-backed API.
- CLIMATOL currently supports job setup/QC preparation; it does not claim to execute the R homogenization engine.
- Do not display fabricated weather values, station coordinates, or operational records.

## Independence and security
- No Node.js or Angular CLI is required for the Flutter client.
- No .NET SDK is required to run Flutter analysis and unit/widget tests.
- Database credentials and connections remain server-side.
- Only a Supabase publishable key belongs in the mobile binary; never pass a service-role or secret key to Flutter.

## Station map

The station directory supports a geographic map, list view and station-type filters. It plots only validated catalogue coordinates and reports records without coordinates rather than fabricating positions. Map tiles use OpenStreetMap; production deployments must follow the tile provider's usage policy and attribution requirements.
