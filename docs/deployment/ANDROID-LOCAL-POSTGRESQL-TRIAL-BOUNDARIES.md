# Android local PostgreSQL trial: compatibility and delivery boundary

Date: 2026-12-20
Status: architecture assessment; no Android PostgreSQL server or automatic installer is implemented.

## Required user outcome

The requested outcome is to install METRA on an Android phone, create and secure a PostgreSQL database automatically, start the API, and use the Flutter app without manually typing shell commands or database passwords.

This is a stronger requirement than producing an Android APK or compiling an ARM64 API binary. It requires a supported PostgreSQL server runtime, a supported .NET API host, persistent protected storage, lifecycle management, and first-administrator provisioning on Android.

## What the repository currently proves

- Flutter Android debug/release APK build steps exist in CI; they build the Flutter client only.
- CI publishes the .NET API for Linux ARM64 as a framework-dependent deployment. It is not an Android APK, Android service, or self-contained .NET runtime.
- A Linux ARM64 API binary can run in a Linux userspace such as Debian under Termux/PRoot only after the matching .NET runtime and required userspace dependencies are installed and configured.
- PostgreSQL running in Termux is a separate package/service managed by the Termux environment. It is not installed or started by the METRA Flutter APK.
- A loopback URL such as `http://127.0.0.1:5000` in Flutter configuration only points to a local API if an API process is already running and listening there. It does not install or start that process.
- The API's local administrator setup status currently reports `canCreateAdministrator: false`; no first-admin bootstrap flow is proven.

## Platform constraints

1. Android does not provide a general-purpose Windows-style service installer to an ordinary APK. An APK cannot silently install arbitrary Termux packages, create a Linux distribution, or grant itself unrestricted background execution.
2. Termux and PRoot are separate applications/environments. A workflow that relies on them requires their installation and supported package lifecycle; it is not a standalone METRA-only install.
3. Android background execution, battery optimization, process termination, app updates, and storage sandboxing must be handled explicitly. A PostgreSQL server that is killed or loses its data directory cannot be treated as a reliable embedded database.
4. PostgreSQL is a server database, not an embedded mobile database. Bundling and operating its server process inside an Android application would require a specifically built and maintained Android-compatible PostgreSQL distribution and lifecycle integration. The current repository does not contain that implementation.
5. The framework-dependent Linux ARM64 API package also requires a compatible .NET runtime and Linux userspace. It must not be represented as a native Android API service.

## Supported paths to evaluate

### A. Phone client, PostgreSQL on the Windows computer (recommended first acceptance path)

- Install PostgreSQL and the METRA API on the Windows computer through the planned graphical installer.
- Bind the API to a deliberately configured private network interface, protected by firewall rules and authenticated TLS; do not expose PostgreSQL port 5432 to the LAN.
- The phone Flutter client connects to the API over the private network.
- This validates real PostgreSQL persistence and phone UI without pretending the phone hosts PostgreSQL.
- This path needs explicit network/TLS/authentication setup and is not the same as loopback-only Windows desktop mode.

### B. PostgreSQL hosted by an institution (later deployment path)

- Deploy the PostgreSQL database and API in the institution's managed environment.
- Configure the Flutter client to use the institution's HTTPS API endpoint.
- The client should switch endpoint/provider through an authenticated administrator configuration workflow, without reinstalling the APK.
- NITC or another institution's hosting is not available until its API, identity, network, backup, and security contracts are agreed and implemented.

### C. PostgreSQL and API on the phone using Termux/PRoot (experimental only)

- Requires separately installed Termux and a supported Linux userspace, PostgreSQL server package, .NET runtime, API deployment, and lifecycle manager.
- A setup UI may orchestrate these steps only if platform permissions and package distribution permit it; it cannot be assumed to work from the METRA APK alone.
- Must prove reliable startup, process supervision, data persistence across reboot/update, secure secret storage, network isolation, backup/restore, and Android-version compatibility.
- This is not a supported standalone installation today and should not be presented as ready.

## Security and database safeguards

- PostgreSQL remains the sole database engine; do not introduce SQLite as a fallback or hidden shadow store.
- Never place a PostgreSQL superuser credential in the Flutter app.
- The Flutter client must communicate with the .NET API; it must never connect directly using a privileged database credential.
- Keep API authentication, validation, and station permissions server-side and fail closed.
- A trial must use a separate database/cluster and generated secrets. Do not modify any existing Termux PostgreSQL cluster, production database, schema, role, grant, RLS policy, RPC, or migration without explicit approval.
- The installer must not print secrets, pass them in process command-line arguments, or leave them in ordinary files/logs.
- Uninstall must preserve user data unless the user explicitly chooses data deletion.

## Acceptance gates before claiming Android-local readiness

- [ ] Choose and document the supported Android hosting path (A, B, or experimental C).
- [ ] Produce an installable package containing all required supported components, or document the separately required host applications.
- [ ] Demonstrate automatic database initialization on a fresh supported device without manual shell commands.
- [ ] Demonstrate first-administrator bootstrap and forced credential rotation without exposing reusable plaintext credentials.
- [ ] Demonstrate the API starts automatically and remains available under Android lifecycle/background restrictions.
- [ ] Verify PostgreSQL data survives app restart, device restart, and app upgrade.
- [ ] Verify backup/restore and uninstall retention.
- [ ] Verify authorization, audit, idempotency, and fail-closed behavior against PostgreSQL integration tests.
- [ ] Run an end-to-end test on named Android versions/devices and publish the exact artifact and checksums.

## Current conclusion

The current Android APK and Linux ARM64 API artifact are build outputs, not a ready-to-install PostgreSQL-on-phone solution. The fastest reliable way to test the Flutter app against PostgreSQL on a phone is to host PostgreSQL plus the API on the Windows computer and connect the phone to that API over a secured private network. If the requirement remains that PostgreSQL itself must run on the phone with no separate Termux/PRoot setup, that needs a dedicated Android-native PostgreSQL runtime feasibility project before implementation can be promised.
