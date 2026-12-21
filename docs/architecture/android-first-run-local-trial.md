# Android first-run PostgreSQL-only trial

Status: approved architectural direction; implementation is not yet present.

## Goal

A clean METRA Android installation should guide the user through first-run setup and reach a working trial backed exclusively by PostgreSQL. SQLite, JSON-file databases, and in-memory maps are not database alternatives for this mode. The app must not require the user to type shell commands or install Docker, Termux, or PRoot manually.

## Non-negotiable database decision

**PostgreSQL is the only database engine for METRA trial, local deployment, and institution-hosted deployment.** Do not add SQLite or an embedded substitute. The earlier SQLite proposal is superseded by this decision.

A Flutter APK cannot create or run a PostgreSQL server merely by opening a Dart database connection. PostgreSQL is a server process with a native runtime, data directory, lifecycle, permissions, and network endpoint. Therefore a phone-only PostgreSQL trial requires a separately engineered, app-managed PostgreSQL runtime/service for Android, or a PostgreSQL server running on another reachable device. This is a real deployment component, not a Flutter database package.

## Target architecture

- Flutter app: UI, first-run wizard, connection status, and administration screens.
- METRA Connection Manager: a separately managed component responsible for selecting and testing an approved PostgreSQL hosting target, provisioning/starting the local service where supported, and maintaining connection configuration without reinstalling the app.
- .NET API: remains the application boundary for authentication, authorization, validation, audit, and business operations. The Android UI must not contain PostgreSQL administrator credentials or connect directly to the database.
- PostgreSQL: the sole persistent relational database engine. The same supported PostgreSQL schema/contracts are used across local and institution-hosted deployments, subject to approved migrations.

The Connection Manager may target:
1. An app-managed PostgreSQL service on the same Android device, only after Android runtime feasibility, process lifecycle, storage, security, and packaging are proven.
2. A PostgreSQL server on a local network or development computer.
3. An institution-hosted PostgreSQL deployment accessed through the secured .NET API.

Changing the hosting target must not require reinstalling METRA. It must require explicit authorization and a validated connection test; it must never silently switch databases or copy production data.

## First-run experience

1. Detect whether a valid connection profile and server are available.
2. If an app-managed on-device PostgreSQL runtime is supported and selected, provision its private data directory and start it through the Connection Manager.
3. Otherwise guide the user to select an already provisioned local-network or institution server; do not pretend a database exists.
4. Ask the authorized server administrator to complete a secure bootstrap through the .NET API or a controlled provisioning workflow.
5. Verify PostgreSQL reachability, schema version, API health, and server-side administrator setup before showing the operational workspace.
6. Preserve existing data on subsequent launches and upgrades. Never reset a server database as part of ordinary first-run setup.

No fixed administrator password, embedded signing key, plaintext credential, or production secret may be shipped in the APK. Server credentials and secrets must be held in appropriate secure storage and never exposed to ordinary client code.

## Existing application gap

The current Flutter app is an API client. Its local API mode requires a running .NET API and configured PostgreSQL database, plus server-side auth/bootstrap configuration. It does not currently provision or operate a PostgreSQL server on Android. The existing Termux/PRoot experiment is a separate manually managed environment and does not yet meet the install-and-open requirement.

## Acceptance criteria

- PostgreSQL is the only database engine used; dependency and architecture checks reject SQLite database adapters and alternate database stores.
- The app clearly distinguishes an on-device PostgreSQL service from a remote PostgreSQL server.
- A clean install never claims readiness until PostgreSQL and the .NET API pass health and schema checks.
- First-run setup creates server-side identities only through an authenticated, auditable provisioning path.
- Force-close/relaunch preserves PostgreSQL data; normal upgrades do not recreate or overwrite it.
- Connection changes require explicit confirmation and never silently migrate or upload data.
- Tests cover connection failure, service unavailable, interrupted provisioning, restart, schema compatibility, authorization, and safe recovery.
- Existing PostgreSQL databases, roles, grants, passwords, RLS, RPCs, migrations, and production data remain untouched unless separately approved.

## Delivery sequence

1. Remove the superseded SQLite proposal and establish PostgreSQL-only dependency/architecture policy.
2. Complete an Android feasibility spike for an app-managed PostgreSQL runtime: supported native build, ABI, process lifecycle, private storage, backup/restore, security, and APK size.
3. In parallel, make the Connection Manager select and validate remote PostgreSQL deployments through the .NET API.
4. Define a safe, authenticated first-run provisioning contract; do not invent endpoints or bypass server authorization.
5. Integrate startup health checks and admin setup UI.
6. Build and test on a real Android device; publish an APK only after the PostgreSQL-backed flow is demonstrated.

## Explicit non-goals

- No SQLite, Drift/Isar/Hive or JSON/in-memory substitute as a database.
- No Docker requirement.
- No silent installation of Termux or PRoot.
- No direct PostgreSQL superuser connection from Flutter.
- No unapproved changes to existing databases or server contracts.
- No claim that a normal Flutter APK can embed PostgreSQL without a native runtime/service implementation.
