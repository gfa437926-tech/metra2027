# Flutter runtime configuration

The standalone Flutter app reads its API base URL from the compile-time
environment variable `METRA_API_BASE_URL` through `String.fromEnvironment`.
For deployed environments, the value must be the HTTPS API origin (scheme and
host, with an optional port), not the website URL and not a Supabase URL. The
Flutter API client appends `/api/v1` to this origin automatically; do not include
that path in the define.

## Run against a deployed API

```powershell
cd mobile/metra_mobile
flutter pub get
flutter run --dart-define=METRA_API_BASE_URL=https://api.example.gov.sy
```

Replace the example with the approved environment endpoint. Do not commit real
production hostnames if they are classified/internal, tokens, service-role keys,
or credentials. Use a separate endpoint for development, test, and production.

## Local and LAN development

A non-release build explicitly configured with
`--dart-define=METRA_BACKEND_MODE=local` may use HTTP only for loopback hosts:
`localhost`, `127.0.0.1`, `::1`, or Android emulator host alias `10.0.2.2`.
Public/LAN HTTP remains rejected. This is a URL-validation allowance only: the
.NET API's `local` backend provider, local identity, and PostgreSQL persistence
are not implemented, so this flag does not make a local PostgreSQL deployment
operational and API readiness remains fail-closed. Do not use this mode for
release builds.

For a Windows-hosted API, desktop Flutter can use `http://127.0.0.1:<port>`.
Android emulator uses `http://10.0.2.2:<port>`; Android physical devices need
an HTTPS endpoint or a separately approved secure development setup (LAN HTTP
is intentionally rejected). Keep the API's CORS policy restricted to the actual
web origins; CORS does not replace API authentication.

## Release checklist

- [ ] Confirm the API is reachable and `GET /api/v1/health` succeeds.
- [ ] Confirm `GET /api/v1/ready` succeeds only after server-side Supabase and
      authentication settings are configured.
- [ ] Use the correct environment's HTTPS API base for the API origin (without `/api/v1`).
- [ ] Never put the Supabase service-role key in Flutter compile-time defines.
- [ ] Test login, authenticated API calls, logout, and expired-session behavior
      on the target device before distributing a release.

The app's API configuration is intentionally empty by default. A successful
Flutter build does not mean the API is configured or deployed.
