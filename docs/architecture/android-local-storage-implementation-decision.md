# Android PostgreSQL-only persistence implementation decision

Status: supersedes the earlier SQLite proposal. PostgreSQL-only direction is approved; implementation is not yet present.

## Decision

METRA uses PostgreSQL as its only relational database engine in trial, local deployment, and institution-hosted deployment. Do not add SQLite or another embedded database adapter. The prior proposal to use SQLite inside the Android app is withdrawn.

The Android app remains a client of the .NET API. The .NET API remains responsible for authentication, authorization, validation, audit, and business rules. Flutter must not contain PostgreSQL administrator credentials or connect directly to the database.

## Android runtime constraint

PostgreSQL is a server process, not a Dart package or a database file that Flutter can create by itself. A phone-only trial without Termux/PRoot requires an app-managed Android PostgreSQL runtime/service, including a supported native build, process lifecycle manager, private data directory, initialization, upgrades, crash recovery, backup/restore, and security boundaries.

This runtime has not yet been implemented or proven. Do not state that a standard APK already provides it. Before committing to packaging it, run a feasibility spike for Android ABI support, native build provenance, licensing, process survival, storage, app background restrictions, and APK size.

If the on-device runtime is not yet available, the valid PostgreSQL-only trial path is to connect through the .NET API to a separately running PostgreSQL server on a reachable development machine or network. This is not the same as a self-contained phone-only trial and must be labelled accurately.

## Connection Manager

Create a separately managed Connection Manager boundary that:
- stores named connection profiles securely;
- selects on-device, local-network, or institution-hosted deployment;
- starts/checks an app-managed PostgreSQL service only when that runtime is implemented;
- checks .NET API health and server schema compatibility;
- supports changing hosting target without reinstalling the Flutter app;
- requires explicit confirmation and authorized provisioning;
- never silently switches databases or migrates/uploads data.

The Flutter client communicates with the .NET API, not PostgreSQL directly.

## Dependency and policy gate

Do not add sqflite, drift, or another SQLite/embedded database dependency. Update dependency-policy tests to enforce the PostgreSQL-only architecture while retaining only the approved Flutter-to-API client dependencies. Do not weaken lockfile integrity checks.

## Data and security boundaries

- Existing PostgreSQL schema and API contracts are the source of truth.
- Do not change schemas, roles, grants, passwords, RLS, RPCs, migrations, or production data without explicit approval.
- No server superuser credentials in the APK.
- No fixed bootstrap password or embedded signing key.
- Local trial administrator identity must be provisioned and validated server-side through an approved authenticated workflow.
- Keep institution data isolated by server-side authorization; never rely on client-side role checks.
- Do not create a fake local relational store using preferences, JSON, or in-memory maps.

## Required verification

- Android runtime feasibility and device-level service lifecycle tests, if on-device PostgreSQL is pursued.
- API health, PostgreSQL connectivity, schema version, and authorization tests.
- First-run interruption/retry and app restart tests.
- Connection-profile protection and explicit target-switch tests.
- CI dependency-policy, Flutter analysis/tests, .NET build/tests, and Android APK build.
- Real-device proof that all displayed trial data is PostgreSQL-backed before calling the trial ready.
