# METRA Flutter runtime configuration

The standalone Flutter client reads its API base URL from
`METRA_API_BASE_URL` at build time. Use the HTTPS API origin (scheme and host,
with an optional port), not the website URL and not a database URL. The client
appends `/api/v1` to this origin; do not include that path in the define.

## Run against a deployed API

```powershell
cd mobile/metra_mobile
flutter pub get
flutter run --dart-define=METRA_API_BASE_URL=https://api.example.gov.sy
```

Replace the example with the approved environment endpoint. Do not commit
production credentials, access tokens, refresh tokens, or JWT signing secrets.

## Local and LAN development

The current Flutter URL validator intentionally accepts HTTPS only. For local
development, use an HTTPS reverse proxy or a separately reviewed development
build policy; do not weaken the production validator or ship a plaintext
endpoint. Android emulator `localhost` is the emulator itself, not the host PC.
A physical device needs the reachable LAN address of the API host and firewall
access. Keep the API's CORS policy restricted to actual web origins; CORS does
not replace API authentication.

## Authentication lifecycle

- Sign-in: `POST /api/v1/auth/login`.
- Refresh: `POST /api/v1/auth/refresh`, with single-flight client coordination.
- Sign-out: `POST /api/v1/auth/logout`.
- Flutter stores only the opaque access/refresh token pair in secure storage.
- Account provisioning and activation remain administrator-controlled.
- Password recovery is administrator-assisted until a verified local delivery
  and recovery workflow is implemented.

## Release checklist

- [ ] Confirm the API is reachable and `GET /api/v1/health` succeeds.
- [ ] Confirm `GET /api/v1/ready` succeeds only after all required local
      PostgreSQL and identity dependencies are configured.
- [ ] Confirm the local identity provider is configured with a server-only
      signing key of at least 32 bytes and the dedicated `metra_local` database.
- [ ] Test sign-in, protected API calls, refresh rotation, replay rejection,
      sign-out, and expired-session behavior on the target device.
- [ ] Build and install an Android APK after the native Android runner is added
      to the repository; a successful Dart analyze/test run is not an APK.
- [ ] Never place database credentials or JWT signing secrets in Flutter
      compile-time defines.

The app's API configuration is intentionally empty by default. A successful
Flutter analyze/test run does not mean the API is deployed or configured.
