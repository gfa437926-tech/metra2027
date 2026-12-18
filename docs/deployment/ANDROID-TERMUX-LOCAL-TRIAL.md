# METRA Android 15 + Termux local PostgreSQL trial

Status: **build pipeline in progress; end-to-end phone trial is not yet verified**.

This trial keeps PostgreSQL, the .NET API, and the Flutter app on the same Android device. It does not use a Windows-host API, LAN address, Wi-Fi bridge, or Supabase fallback.

## CI artifacts

The Client CI workflow publishes these separate artifacts when their jobs pass:

- `metra-mobile-web-and-android-smoke-build`: contains the Android debug APK configured for local mode, plus the release smoke APK and Web output.
- `metra-api-linux-arm64-framework-dependent`: .NET 10 API files for Debian ARM64 under Termux PRoot. This requires the .NET 10 ASP.NET Core runtime on the phone.

The debug APK is configured with `METRA_API_BASE_URL=http://127.0.0.1:5000` and `METRA_BACKEND_MODE=local`. It is not a production release. HTTP is enabled only in the Android debug manifest; the Dart API configuration accepts HTTP only for loopback hosts in non-release builds.

## Phone-side API startup

1. Start PostgreSQL in Termux and verify that the existing `metra_local` database is available on loopback.
2. Enter the existing Debian PRoot environment and confirm `dotnet --info` reports the .NET 10 ASP.NET Core runtime and the device architecture is ARM64.
3. Download and extract the Linux ARM64 API artifact into a private directory inside Debian.
4. Set the environment for the API process. Use the dedicated `metra_api` database login only if it has already been provisioned with the reviewed minimum read/execute permissions. The existing `metra_app` login is not a substitute for that API role. Do not create or alter database roles for this trial without approval.

Example environment (replace placeholders locally; never commit or send these secrets):

```bash
export METRA_BACKEND_MODE=local
export METRA_POSTGRES_CONNECTION_STRING='Host=127.0.0.1;Port=5432;Database=metra_local;Username=metra_api;Password=REPLACE_WITH_EXISTING_METRA_API_PASSWORD'
export Authentication__Local__SigningKey='REPLACE_WITH_RANDOM_SECRET_AT_LEAST_32_BYTES'
export Authentication__Local__BootstrapPassword='REPLACE_WITH_RANDOM_PASSWORD_AT_LEAST_16_CHARACTERS'
export Authentication__Local__BootstrapUserId='REPLACE_WITH_AN_EXISTING_ACTIVE_ACCOUNT_GUID'
export ASPNETCORE_URLS='http://127.0.0.1:5000'
```

Start the published API from its extracted directory:

```bash
dotnet Metra.Api.dll
```

Keep the API bound to `127.0.0.1`; do not bind it to `0.0.0.0` or a LAN interface. The local bootstrap identity must already exist and be active in `public.metra_account_states`. Local authentication does not create accounts or grant station permissions. The password is used only to obtain a short-lived token and is not stored by the Flutter app.

## Initial checks

From the Debian shell:

```bash
curl -i http://127.0.0.1:5000/api/v1/health
curl -i http://127.0.0.1:5000/api/v1/health/local-postgres
```

The first endpoint checks API liveness only. The second endpoint is the full operational readiness check; it returns 503 unless PostgreSQL connectivity, the expected schema/functions, authentication, and all required operational providers are ready.

## Local station-catalogue review and permission gate

Local mode now registers a direct PostgreSQL station-catalogue review provider. It invokes the same reviewed `decide_station_catalogue_review` function as the hosted provider and returns the same table-function JSON shape. The owner-authority check calls the distinct `metra_user_has_station_owner_authority_permission` predicate; it does not substitute a broader authority permission.

Both operations fail closed when the database role lacks EXECUTE, the function is missing, or PostgreSQL rejects the reviewer. The local PostgreSQL readiness endpoint now checks that both functions exist and that the configured database role can execute them. Therefore, a successful TCP/database connection alone is not full readiness.

The documented `metra_api` login is usable only if it already exists and has the reviewed minimum read/execute permissions. Do not create or alter roles, grant privileges, bypass station authorization, or change schema/RLS/RPC/migrations without explicit approval.

## App installation

Only install the **debug APK** from the named CI artifact for this trial. Open it on Android 15, select local sign-in, and use the locally configured bootstrap password. The API must already be running on the same phone at port 5000.

A successful APK build proves packaging only. A successful `/api/v1/health` response proves API liveness only. The phone trial is complete only after local authentication, station-scoped authorization, and the intended PostgreSQL read/write workflow have been exercised successfully.
