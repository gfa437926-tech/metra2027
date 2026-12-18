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

## Source-level blockers confirmed by code inspection

The following are concrete implementation blockers, not assumptions based only on the readiness response:

- `backend/Metra.Api/Program.cs` registers `IStationCatalogueReviewService` directly to `SupabaseStationCatalogueReviewService`; unlike the other operational services, it does not select a local PostgreSQL implementation when `METRA_BACKEND_MODE=local`.
- The same file includes station-catalogue review in the required local provider health check. Since local mode clears the Supabase URL/key, the review provider is unconfigured and local PostgreSQL health correctly remains 503.
- `LocalPostgresStationAuthorizationService.HasStationOwnerAuthorityPermissionAsync` currently returns `false` unconditionally. This is intentional fail-closed behavior, and the station-review endpoint requires this permission before it can invoke the review service.
- Migration `016_authority_scoped_station_catalogue_review.sql` grants EXECUTE on `metra_user_has_station_owner_authority_permission(uuid, uuid, text)` and `decide_station_catalogue_review(...)` to `service_role` only. The documented local API connection uses `metra_api`, so simply calling those functions from the local API would not work without a separately approved privilege design.
- The SQL review contract checks active account state, active station owner authority and country, approved/time-valid authority membership, active role permission, and a non-revoked/time-valid individual permission grant, with locks around the decision. Replacing this with a simplified application-side role check would weaken authorization and is not acceptable.

**Safe boundary:** no local review provider or permission bypass has been added. The next implementation decision needs an explicit approved design for the local API database role and the reviewed authority-scoped function execution path. Until then the endpoint remains unavailable in local mode by design.

## Latest Flutter CI failure evidence

Workflow run `50396870281` for PR #88 has now completed. The job summary is definitive:

- `Flutter analyze and test`: **failure**. Flutter analyze passed, but the serial test step failed.
- `Flutter Web and Android build`: **success**. This includes the Web smoke build, Android manifest hardening checks, and the Release smoke APK build only.
- `Flutter iOS build (unsigned validation)`: cancelled.
- The test diagnostics artifact `metra-mobile-flutter-test-diagnostics` was downloaded and inspected. The log shows **11 test failures** before the test process terminated, including:
  - Forecast-centre comparison refresh test: expected station label `محطة أولى` was not found.
  - Observation reports tests: two disabled/enabled filter expectations did not match the widget state; a report-record JSON conversion failed on `LocalCatalogRecordStatus`; local CSV-related tests failed or timed out.
  - Legacy operations hub tests: module action state and fault-form field expectations failed; local-record workspace text was not found; archive/restore test timed out after 10 minutes; a subsequent test hit a reentrant `runAsync()` failure.
  - Flutter test process cleanup then reported a killed tester subprocess and missing temporary listener directory.
- This evidence supersedes the earlier description of the test step as merely in progress. The full Flutter test suite has **not** passed.

The Android/Web build success must not be used to imply that widget tests pass or that a local-mode Debug APK has been built. PR #88 remains a draft and has not been merged.
