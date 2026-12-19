# METRA Android PostgreSQL runtime feasibility assessment

Date: 2026-12-20
Status: research and architecture gate; no runtime selected or integrated yet.

## Objective

Run PostgreSQL as the only database engine for an Android phone trial, without requiring the user to install or operate Termux, PRoot, Docker, or shell commands. Preserve the .NET API as the authority for authentication, authorization, validation, and operational workflows.

This assessment deliberately distinguishes:
- an embedded PostgreSQL engine callable through a native SDK;
- a PostgreSQL server process that accepts standard PostgreSQL protocol connections;
- the existing .NET API process that currently connects to PostgreSQL.

These are not interchangeable.

## Findings in METRA today

1. The Flutter app is an HTTP API client. The Android debug build points at `http://127.0.0.1:5000`.
2. The current CI creates the Android runner transiently with `flutter create --platforms=android`; the generated Android project is uploaded as an artifact but is not committed in the inspected branch.
3. The current ARM64 API artifact is published for Linux ARM64 and the deployment guide explicitly places it inside Debian under Termux/PRoot. It is not an Android-native API runtime package.
4. The documented on-device trial currently requires a running PostgreSQL service, Debian/PRoot, .NET 10 ASP.NET Core runtime, local API configuration, and an already provisioned database identity. It does not satisfy first-install automatic setup.

## Candidate A: native PostgreSQL server process packaged for Android

A recent public engineering report describes PostgreSQL 18 running as a real server on 64-bit ARM Android after a custom Android build. The reported work includes:
- cross-compiling PostgreSQL for Android rather than reusing Termux binaries with Termux-specific install paths;
- adapting shared-memory behavior to Android;
- packaging executable native tools through Android's native-library loading/extraction path;
- creating the database cluster in app-private storage;
- initializing it once and using a random local credential;
- recovering after Android terminates the process, including checkpoint/recovery handling;
- checking 16 KB native page alignment.

This is evidence that an Android PostgreSQL server is technically possible, not proof that METRA has such a runtime or that the reported implementation is production-ready for METRA.

For METRA, this route must still prove a standard PostgreSQL wire-protocol listener on loopback, secure role provisioning, storage lifecycle, backup/restore, crash recovery, upgrades, Android ABI coverage, and a safe service manager. It must not expose the database port to LAN/public interfaces.

## Candidate B: Oliphaunt embedded PostgreSQL Kotlin SDK

The public Oliphaunt repository documents PostgreSQL 18 embedded support for Android API 24+ on arm64-v8a and x86_64, persistent application storage, and an Android broker process. Its Kotlin SDK exposes typed SQL and transaction APIs.

Important compatibility limitation: its published capability matrix does not list an Android local PostgreSQL endpoint or independent client sessions. The local PostgreSQL endpoint and independent sessions are listed for native Rust and desktop TypeScript, not Android. Its Android broker is a separate-process embedded engine API, not evidence of a standard PostgreSQL TCP server for Npgsql.

Therefore Oliphaunt is not a drop-in replacement for the current .NET API's Npgsql connection. Using it directly from Kotlin would create a different application data-access path and could bypass the .NET server authority. Do not integrate it as METRA's backend unless a separate security and business-logic architecture explicitly preserves the existing server-side authorization and audit guarantees.

The SDK is also a native Kotlin/Gradle dependency, so it requires a committed Android runner and a deliberate Flutter-to-Kotlin bridge; it cannot be added as an ordinary Dart database package.

## Candidate comparison

| Requirement | Native PostgreSQL server process | Embedded engine SDK |
|---|---|---|
| PostgreSQL SQL engine | Yes, if the native server build is verified | Yes, SDK's stated engine |
| Standard PostgreSQL TCP endpoint on Android | Must be proven by the selected build | Not listed as Android capability |
| Existing .NET API/Npgsql compatibility | Possible only with a standard server endpoint and Android-compatible API runtime | Not a drop-in fit |
| Independent server sessions | Yes, if configured as a normal server | Not listed for Android |
| Flutter integration | Through local .NET API / loopback endpoint | Requires Kotlin bridge and direct native SDK calls |
| Main risk | Native port, process lifecycle, .NET runtime, packaging, crash recovery | Bypassing .NET API authority and no Android TCP endpoint |

## Required architecture before implementation

The phone-only full METRA trial needs all of these pieces, not just a PostgreSQL database binary:

1. **PostgreSQL runtime manager**: installs/verifies bundled native resources, initializes app-private PGDATA once, starts/stops/restarts the service, checks readiness, performs safe checkpoints, and reports diagnostic states.
2. **Android service owner**: owns the database process lifecycle and exposes only a private loopback endpoint or a narrowly scoped IPC boundary. Long-running operation must respect Android foreground-service and background-start rules.
3. **API runtime**: a supported Android-compatible execution path for METRA's .NET API, or a separately approved implementation that preserves the same server-side identity, permissions, validation, idempotency, and audit contracts. The existing Linux ARM64 PRoot artifact must not be assumed to run natively on Android.
4. **Connection Manager**: stores a selected profile securely, verifies API/PostgreSQL health and schema compatibility, and can switch between device-local and institution-hosted API targets without reinstalling the app.
5. **Provisioning**: creates only a new, isolated trial cluster and its least-privilege runtime identity through a controlled setup flow. Never embed superuser or production credentials in Flutter.
6. **Recovery and backup**: validates PG_VERSION/cluster state, uses PostgreSQL-supported backup/restore, handles interrupted initialization and WAL recovery, and never deletes a cluster automatically after an error.

Android foreground services require a visible notification for ongoing user-noticeable work. Android 12+ restricts starting foreground services from the background. The database must therefore start from an explicit user-visible setup/open action, and the app must tolerate OS process termination rather than promising uninterrupted uptime.

## Mandatory proof-of-concept gates

Do not integrate a candidate into METRA until all gates pass on a physical arm64 Android device:

- [ ] Clean APK install with no Termux, PRoot, Docker, root, or user shell commands.
- [ ] First launch creates a private PostgreSQL cluster once; second launch reuses it without reset.
- [ ] PostgreSQL accepts only loopback/local IPC connections; no LAN/public listener.
- [ ] A standard PostgreSQL client driver can connect if the chosen design depends on Npgsql.
- [ ] The chosen API runtime starts on Android and can reach the local PostgreSQL service.
- [ ] Existing METRA health, authentication, account state, station authorization, and one real observation workflow pass against PostgreSQL.
- [ ] Force-stop, process kill, low-memory termination, device reboot, interrupted initialization, and interrupted write all recover safely.
- [ ] Backup and restore work across an app upgrade; corrupt/unsupported clusters fail closed and are preserved for recovery.
- [ ] APK/AAB native ABI contents, native library page alignment, licensing, checksums, and dependency provenance are audited.
- [ ] CI builds the committed Android runner and produces an artifact; real-device acceptance evidence is recorded.

## Current decision

- PostgreSQL remains the only database engine.
- Do not add SQLite or another database engine.
- Do not adopt Oliphaunt as the METRA API backend without proving the required server endpoint and preserving .NET API authority.
- First investigate a true Android PostgreSQL server build and prove the API runtime compatibility. This is a feasibility spike, not yet a production implementation.
- Keep the existing Termux/PRoot trial separate until the new Android-native path is proven. Do not alter its existing database, roles, grants, passwords, schema, RLS, RPCs, or migrations as part of this assessment.

## Sources reviewed

- Oliphaunt repository and Kotlin SDK: https://github.com/f0rr0/oliphaunt
- Oliphaunt mobile lifecycle guidance: https://github.com/f0rr0/oliphaunt/blob/main/src/docs/content/learn/mobile-stability.mdx
- Oliphaunt runtime capability matrix: https://github.com/f0rr0/oliphaunt/blob/main/src/docs/content/reference/capabilities.mdx
- Android PostgreSQL 18 native-server engineering report: https://dev.to/pocketcode/how-i-got-postgresql-18-running-inside-an-android-app-5chj
- Android services overview: https://developer.android.com/develop/background-work/services
- Android foreground-service background-start restrictions: https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start

## Additional .NET API runtime finding

The current backend targets .NET 10 and is published by CI as a Linux ARM64 framework-dependent application for Debian/PRoot. That artifact is not an Android-native package.

Microsoft's current .NET MAUI runtime documentation describes CoreCLR on Android in .NET 10 as experimental and not intended for production; .NET 11 moves CoreCLR to the default runtime for MAUI Android apps. This does not, by itself, establish that the existing standalone ASP.NET Core API can be hosted as a background Kestrel server inside the current Flutter APK. Kestrel's general cross-platform support is bounded by the platforms and hosting models actually supported by .NET.

Consequently, do not solve the database side and assume the API side follows automatically. A separate proof must build and run the existing METRA API (or a minimal representative host using its actual Npgsql/auth dependencies) on the target Android device, bind only to loopback, and pass the current API health and PostgreSQL integration checks. A .NET MAUI CoreCLR test app is not sufficient evidence unless it hosts the actual ASP.NET Core request pipeline and required dependencies.

Potential API paths to evaluate without changing production contracts:
1. A supported Android-hosted .NET runtime that can run the actual API pipeline and Kestrel; this may require a deliberate .NET target/runtime upgrade and a native Android host.
2. A native Android service hosting a deliberately scoped local API that reuses the same approved contracts and server-side authorization semantics; this is a larger backend port and must not silently duplicate or weaken business rules.
3. Keep the .NET API on a separate computer/server for the phone trial; this is the nearest-term PostgreSQL-only integration test, but it is not a self-contained phone-only offline trial.

Do not choose option 2 by convenience. The .NET API remains the source of truth unless a separately reviewed architecture explicitly changes that boundary.
