# METRA Desktop Control Center — initial Windows bootstrap

Status: **initial command-line bootstrap only**. This is not yet the planned graphical Windows application.

## What exists

`scripts/Install-MetraAndroid.ps1` is a Windows PowerShell helper that:

1. Uses the canonical `flutter-app/` project in this repository.
2. Validates an HTTPS API origin.
3. Checks Flutter SDK, Android Platform-Tools (`adb`), and an authorized Android device.
4. Runs `flutter pub get`, `flutter analyze`, and `flutter test`.
5. Builds a debug APK with `METRA_API_BASE_URL` supplied at build time.
6. Installs the APK on the selected Android device.
7. Probes `/api/v1/health` and `/api/v1/ready` from Windows.

## Requirements

- Windows 10 or later.
- PowerShell 5.1 or later.
- Flutter SDK compatible with the repository's CI version.
- Android SDK Platform-Tools with `adb.exe` available in PATH.
- USB debugging enabled and the phone authorized, or an already paired ADB-over-Wi-Fi device.
- A reachable HTTPS METRA API origin.

## Run

From the repository root:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\desktop\metra-control-center\scripts\Install-MetraAndroid.ps1 -ApiBaseUrl "https://your-metra-api.example"
```

If multiple authorized devices are connected:

```powershell
.\desktop\metra-control-center\scripts\Install-MetraAndroid.ps1 -ApiBaseUrl "https://your-metra-api.example" -DeviceSerial "DEVICE_SERIAL"
```

To skip desktop-side API probes:

```powershell
.\desktop\metra-control-center\scripts\Install-MetraAndroid.ps1 -ApiBaseUrl "https://your-metra-api.example" -SkipApiProbe
```

## Security boundary

- The phone receives only the API origin embedded in the APK at build time.
- PostgreSQL connection strings, database passwords, service-role keys, and administrator credentials are never requested or copied to Android.
- The phone must communicate with the .NET API; PostgreSQL remains server-side.
- The current Flutter `ApiConfig` accepts HTTPS origins only. A loopback HTTP API or raw PostgreSQL connection is not supported by this bootstrap.
- The script builds a **debug APK**. It does not sign or publish a production release.

## Known limitations / next implementation stages

- No graphical interface yet.
- No runtime configuration import; the API origin is embedded at build time because Flutter currently uses `String.fromEnvironment`.
- No local PostgreSQL provisioning, schema migration, or database credential management.
- No certificate installation or automatic HTTPS reverse-proxy setup.
- API health/readiness probes do not prove that every user role, workflow, or database query is correct.
- A green Flutter build/test is not proof of end-to-end backend readiness.

The next safe stage is a Windows GUI wrapper around this workflow, followed by an approved local HTTPS/API connectivity setup and explicit integration tests. Do not add database migration or provisioning actions without separate approval.
