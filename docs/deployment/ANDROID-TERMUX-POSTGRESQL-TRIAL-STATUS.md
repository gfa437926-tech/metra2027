# Android + Termux PostgreSQL Trial Status

**Last verified:** 2026-12-19  
**Target:** Run the METRA Flutter app, .NET API, and PostgreSQL on the same Android 15 device. The Flutter app must use the API on the device loopback address; the API must use PostgreSQL on loopback. A Windows host or LAN/Wi-Fi bridge is not part of this trial.

## Verified repository state

- Flutter source is in `mobile/metra_mobile/`; the Android app is not a new Flutter project.
- The API targets `net10.0`.
- Local authentication is development-only, requires a configured signing key, a bootstrap password, and the GUID of an already-active account. It does not create accounts or grant permissions.
- The local PostgreSQL API path currently has provider gaps. In particular, `IStationCatalogueReviewService` is still registered to `SupabaseStationCatalogueReviewService`, even in local mode.
- Local station-owner authorization deliberately fails closed until its database permission function and grants are verified.
- `/api/v1/health/local-postgres` must return 503 while any required provider is missing. A successful PostgreSQL connection alone is not proof that the application is operational.
- The Android CI workflow currently produces a Release smoke APK. Local mode is disabled in Release builds, so that artifact is not suitable for this trial.

## Device state reported during the trial

- Android 15.
- PostgreSQL is running in Termux and the user has successfully inserted and read a test row in `metra_local`.
- The test row proves PostgreSQL itself is reachable from Termux; it does not prove that the .NET API can run on the device or that API providers are complete.
- The .NET runtime installation and same-device API startup have not yet been verified. No device command output proving `dotnet --info` or an API health response has been received.

## Required gates before an installable trial APK can be called ready

1. Confirm the Android CPU architecture and install/run the .NET 10 ASP.NET Core runtime in the on-device Debian environment.
2. Confirm the API process can reach the existing PostgreSQL instance through the shared loopback namespace. Do not create or alter database roles, schema, migrations, grants, RLS, RPCs, or data as part of this check.
3. Resolve the local station-catalogue-review provider and permission path without weakening the existing authority-scoped SQL contract. Any database changes require explicit approval.
4. Verify local authentication using an existing active account and test-only secrets; do not embed secrets in the APK or commit them.
5. Add and verify a Debug-only Android cleartext exception limited to loopback, while keeping Release traffic restrictions intact. Do not enable general cleartext traffic or LAN access.
6. Build a Debug APK with explicit local-mode compile-time defines, install it on Android 15, and verify login, station directory, observation submission, queue/review behavior, and the API health/readiness endpoints against the device-local API.
7. Keep the trial blocked if any provider is unconfigured or any authorization check fails closed.

## Current disposition

**Not ready for on-device application testing.** The PostgreSQL process and basic SQL test are verified by the user, but the on-device .NET runtime/API, complete local provider set, loopback Android networking, and a local-mode Debug APK have not been verified. The CI Release smoke APK must not be distributed as the requested trial build.

## Change-control safeguards

- Do not merge draft PRs without explicit user approval.
- Do not drop/recreate `metra_local`.
- Do not alter existing database schema, roles, grants, RLS, RPCs, migrations, or data without explicit user approval.
- Do not expose PostgreSQL or the API on a public or LAN interface.
- Do not claim a test passed unless its result is present in CI or was observed on the device.
