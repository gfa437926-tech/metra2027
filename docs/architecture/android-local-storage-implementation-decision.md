# Android local trial storage implementation decision

Status: proposed implementation decision; no runtime code changed by this document.

## Decision

Use SQLite embedded in the Android application process for the first-run trial database. The database file belongs to the app-private data directory and is created/opened by the application on first launch. No Termux, PRoot, Docker, PostgreSQL daemon, shell command, hosted account, or network connection is required for this trial mode.

Use a Flutter SQLite adapter backed by Android's platform SQLite engine (the intended adapter is `sqflite`). Do not emulate relational storage with `shared_preferences`, JSON files, or an in-memory map. Those mechanisms are not a relational database and would not provide the required transactions, constraints, or durable query behavior.

## Repository constraint found

The current Flutter dependency gate uses an exact runtime allowlist. It currently permits only:

- `http`
- `supabase_flutter`
- `flutter_secure_storage`
- `shared_preferences`
- `flutter_map`
- `latlong2`
- Flutter SDK

The lockfile validator also requires hosted packages to come from pub.dev with a pinned SHA-256. Therefore adding `sqflite` is not a simple source-only change: the dependency allowlist, `pubspec.yaml`, generated `pubspec.lock`, and dependency-policy tests must be updated together. Do not bypass or weaken this gate.

## First implementation boundary

The first code milestone must be a real, testable local database service with:

1. A single app-private database file and explicit schema version.
2. Transactional, idempotent schema creation/upgrades.
3. A local installation record and a separate local trial administrator identity.
4. Password setup on first launch; no embedded or shared default password. Store only a salted, deliberately slow password verifier in secure storage or a reviewed password-hashing implementation, never the plaintext password.
5. A local trial mode marker that cannot be mistaken for an institution/server account.
6. Explicit database health states: uninitialized, initializing, ready, migration-required, repair-required, and failed.
7. Tests for fresh install, repeated initialization, upgrade, failed migration rollback, persistence after app restart, and isolation from server configuration.

Do not create observation tables or claim local observation workflows are usable until the existing observation draft/submission services have been routed through a repository interface and integration tests prove that their records are actually persisted in this database.

## Security and data boundaries

- The trial database is isolated from PostgreSQL, Supabase, and institutional data.
- Trial data must be visibly labelled as local test data.
- No automatic upload or synchronization is enabled by this milestone.
- A reset operation, if later added, must name and delete only the local trial database and its related local trial secrets after explicit confirmation.
- Never store API signing keys, institution credentials, or production passwords in the trial database.
- The first-run administrator is a device-local trial administrator, not an institutional METRA authority.

## Build and release requirements

- Update the direct dependency allowlist and lockfile policy in the same reviewed change as the adapter.
- Pin all hosted dependency integrity hashes in the lockfile.
- Run `flutter pub get --enforce-lockfile`, dependency-policy checks, `flutter analyze`, all Flutter tests, and Android release APK build in CI.
- Add Android-device acceptance coverage proving first launch works in airplane mode and that a saved trial record survives process termination and relaunch.
- Do not publish an APK as "ready for phone trial" until these checks pass and the resulting artifact is available.

## Explicitly out of scope

This embedded SQLite trial does not turn PostgreSQL into an embedded Android database. Connecting to PostgreSQL hosted by a Syrian institution remains a separate server mode through the Connection Manager and requires a reachable, secured .NET API endpoint. Changing the connection target later must not require reinstalling the app, but it must not silently convert or upload local trial data.
