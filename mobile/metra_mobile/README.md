# METRA 2027 — Mobile (Flutter)

Independent Flutter client for Android and iOS.

## Requirements
- Flutter stable SDK (Dart 3.6+)
- Android Studio / Android SDK for Android
- Xcode on macOS for iOS builds

## Generate native platform runners (first setup)
The repository currently contains the Flutter source and package configuration. From this directory run:
```bash
flutter create --platforms=android,ios .
python3 tool/secure_android_manifest.py android/app/src/main/AndroidManifest.xml
```

## Run and test
```bash
flutter pub get
flutter analyze
flutter test
flutter run \\
  --dart-define=METRA_API_BASE_URL=https://your-api-host \\
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

## Build
```bash
flutter build apk \\
  --dart-define=METRA_API_BASE_URL=https://your-api-host \\
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
flutter build appbundle \\
  --dart-define=METRA_API_BASE_URL=https://your-api-host \\
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \\
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
# On macOS:
flutter build ios \
  --dart-define=METRA_API_BASE_URL=https://your-api-host \
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

## API, authentication and operational boundaries

The API client is in `lib/core/api/metra_api_client.dart`. Configure the HTTPS API **origin** (without `/api/v1`) using `METRA_API_BASE_URL`. The client requires an access-token provider supplied by the authentication layer, sends a Bearer token, and never embeds a Supabase service-role key.

Implemented client capabilities:
- Access context (`GET /api/v1/me/access-context`) with fail-closed `accountState` gating (`active` required for operational destinations).
- Station directory (paginated catalogue, map/list, «محطاتي» filter from resolved permissions).
- Station selection in the home shell; operational screens require a selected station plus matching permission codes.
- Hourly / daily / phenomenon observation entry with local drafts, validation, and idempotent submit.
- Observation review queue: approve or return-for-correction (correction note required).
- Station administration: users, registration requests, assignable roles, assignments, audit log.
- Authority access review: catalogue + membership/permission-grant queues and decisions (`/api/v1/authorities`), gated by `authority.access.review|revoke`.
- Account hub: registration request, status, password change (Supabase), legacy local-data recovery.
- Local-only catalogues (agricultural, hourly climate, rainfall, soil, equipment/telecom/IT faults) with on-device store and explicit pending-contract notices — no server write.
- Local notification store and notification preferences (account-scoped).

Server observation lifecycle (authoritative): Draft → Submitted → Approved | Returned; Returned → Resubmit → Submitted. No server archive endpoint.

Not yet connected / pending approved contracts (do not invent endpoints):
- Live weather feed, alerts, operational reports, CLIMATOL analysis, records AI/OCR, archive service.
- System-registration and registration-audit specialized queues (API only).
- Seven local catalogue forms require approved persistence contracts before any server submit path is added.

The app requires both valid Supabase settings and a deployed HTTPS API origin before showing the login screen. If either side is missing, it displays the exact missing build-time settings instead of allowing a sign-in that cannot reach operational APIs. Email/password sign-in uses existing provisioned accounts; the app does not create users. The Supabase session is stored through flutter_secure_storage (Android encrypted storage / iOS Keychain), restored on startup, refreshed by the SDK, and removed on sign-out. The PKCE verifier storage remains managed by Supabase's Flutter adapter. The API token provider reads the current access token at request time. Configure the API origin separately with METRA_API_BASE_URL (without `/api/v1`). Only a Supabase publishable key belongs in the mobile binary; never pass a service-role or secret key to Flutter.

The app deliberately shows explicit unavailable/connection states instead of sample temperatures, invented station coordinates, or fake operational records. Do not bypass authorization by inserting a fixed station ID or token.

## Local data protection

Observation drafts, local notifications, and local catalogue payloads are stored through the existing `flutter_secure_storage` dependency rather than plaintext SharedPreferences. The plugin is already part of the application's locked dependency set; this change adds no new cryptography package.

- Android: the plugin's documented default uses RSA-OAEP key wrapping and AES-GCM for stored values. Android app backup is disabled in the CI-generated manifest to avoid restoring encrypted values without their Keystore key.
- iOS: values are stored through Apple Keychain with `unlocked_this_device` accessibility and iCloud synchronization disabled.
- Legacy migration: old plaintext values are moved to protected storage and removed only after exact read-back verification. Migration failures are surfaced and do not silently switch back to plaintext.
- Web: persistent secure-storage operations are explicitly blocked in code; browser auth sessions remain memory-only and local drafts/catalogue/notifications do not persist across reloads. The plugin's WebCrypto backend is documented as experimental. Do not enable persistent browser storage until HTTPS, strict CSP/HSTS, browser integration tests, XSS review, and penetration testing are completed.
- Catalogue `exportJson` remains a plaintext serialization API for controlled internal use; its UI export action is disabled until a protected, password-based export workflow is implemented. Do not distribute plaintext exports.

This is not a zero-dependency application: Flutter and existing UI, networking, authentication, mapping, and secure-storage packages remain dependencies. They are resolved at build time and packaged into the app; no crypto code is fetched dynamically at runtime. Removing every third-party dependency would require replacing those product capabilities and is not a safe shortcut.

## Independence and security
- No Node.js or Angular CLI is required.
- No .NET SDK is required to run the mobile shell.
- Mobile code calls the backend API; it must not connect directly to PostgreSQL/Supabase operational tables.
- The Supabase service-role key belongs only in server-side API configuration.


## Station map
The station directory defaults to a geographic map with separate symbols for classic and automatic stations, plus a list view and type filters. It fetches the paginated station catalogue (up to the API client's explicit 10,000-row safety ceiling), plots only validated catalogue coordinates, and reports records without coordinates rather than fabricating positions. Map tiles use OpenStreetMap; production deployments must follow the tile provider's usage policy and attribution requirements.
