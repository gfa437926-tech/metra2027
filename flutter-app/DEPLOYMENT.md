# METRA Flutter deployment and runtime configuration

## API origin

Set `METRA_API_BASE_URL` to the HTTPS origin of the METRA API. Do not append `/api/v1`:

```powershell
cd flutter-app
flutter pub get
flutter run --dart-define=METRA_API_BASE_URL=https://api.example.gov
```

The application uses METRA-owned login, refresh and logout endpoints. Do not provide Supabase configuration, service-role keys, database passwords, JWT signing keys, or any server secret to Flutter.

## Local PostgreSQL development

PostgreSQL is accessed only by the .NET API. The Android app must call the API over a trusted HTTPS endpoint reachable from the test device. Do not expose PostgreSQL directly to the device and do not weaken the production HTTPS validator to work around emulator networking.

The local PostgreSQL implementation is being integrated from the `migration/remove-supabase-postgresql` work line. Until that integration is complete, a successful Flutter build does not prove that the app is connected to the intended local database.

## Authentication lifecycle

The expected API lifecycle is:
- `POST /api/v1/auth/login` — verify provisioned account credentials and issue server tokens.
- `POST /api/v1/auth/refresh` — rotate refresh token; reject replay/expired/revoked sessions.
- `POST /api/v1/auth/logout` — revoke the server refresh session.
- `GET /api/v1/account/registration-status` — server-authoritative account state.
- Station and operation endpoints independently enforce the role, authority, assignment, grant validity and station scope.

First-administrator bootstrap, verified password recovery and final readiness activation must be complete before production use. A client-side route or hidden button is never an authorization boundary.

## Release gates

- [ ] `GET /api/v1/ready` returns 200 after all real backend dependencies and identity lifecycle checks succeed.
- [ ] Android/iOS target can reach the HTTPS API in the intended environment.
- [ ] Login, token rotation, refresh replay rejection, logout and account-state gating pass on a device.
- [ ] Each canonical role passes allowed and denied API tests for its station scope.
- [ ] Every write is confirmed persisted in PostgreSQL and has the required audit record.
- [ ] No direct database credentials or server secrets are embedded in the app.
- [ ] A release-signed artifact is produced with a protected signing key; debug APKs are pilot-only.

The app intentionally refuses to open operational workspaces when API configuration or account-state verification fails.
