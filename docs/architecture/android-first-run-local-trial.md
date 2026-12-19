# Android first-run local trial database

## Goal

A user installs the METRA Android APK, opens it, and can enter a self-contained trial without Termux, PRoot, Docker, PostgreSQL commands, a hosted account, or manually supplied connection strings.

The first-run experience must:
1. Detect whether the app's private trial database exists.
2. Create the database and its versioned schema automatically on first launch.
3. Create a local trial administrator identity and guide the user to set its password inside the app.
4. Seed only clearly marked synthetic demonstration data.
5. Open the application only after database integrity and schema checks pass.
6. Reopen the same database on subsequent launches without recreating or overwriting user data.
7. Provide an explicit reset-trial-data action, protected by confirmation and never aimed at a hosted/production database.

## Critical architecture decision

The Android-only trial database must be an embedded database owned by the application sandbox (SQLite is the proposed engine). A normal Flutter APK cannot silently install and operate a PostgreSQL server, Debian/PRoot, or Termux service merely by opening a Dart database connection. PostgreSQL is a separate server process and its data directory, runtime, permissions, lifecycle, and network endpoint must all exist before Npgsql can connect.

Therefore the Android trial mode and PostgreSQL server mode are separate, explicit providers:

- **On-device trial mode:** embedded SQLite created inside the app's private storage. No server URL, no loopback HTTP API, and no PostgreSQL process is required. The app talks to local repositories directly.
- **PostgreSQL server mode:** the existing .NET API and PostgreSQL deployment, local or institution-hosted. The Connection Manager selects an approved server target at runtime. This mode is not silently substituted for the embedded trial mode.

SQLite trial data is not PostgreSQL and must not be represented as a PostgreSQL integration test. SQL semantics, concurrency, permissions, audit guarantees, and feature coverage differ. Do not point the SQLite trial provider at a production database or copy its schema into the existing metra_local database.

## Existing application gap

The current Flutter startup initializes Supabase only when Supabase build-time values are present. Otherwise the configuration gate requires a configured API origin and either Supabase auth or local API auth. The documented local API flow depends on a running .NET API, a PostgreSQL metra_local database, a dedicated database role, a signing key, a bootstrap password, and an existing active account GUID. The current local auth flow is not a first-run account/database creator.

Consequently, the current APK does not meet the install-and-open trial requirement. Adding a SQLite file alone is insufficient: authenticated screens currently receive a MetraApiClient whose operations call the .NET HTTP API. The application must introduce a provider/repository boundary and route the supported trial workflows to SQLite repositories before the local trial can be considered usable.

## First-run state machine

Use a durable, versioned state machine; never infer setup completion from a single preference flag.

- checking: inspect private app storage and database metadata.
- creating: create a new SQLite file in app-private storage; use a transaction for the initial schema.
- migrating: apply ordered, idempotent local schema migrations.
- administrator_setup_required: database is valid but no trial administrator credential has been configured.
- ready: database integrity, schema version, and local admin state are valid.
- repair_required: corruption, unsupported schema version, or failed migration; preserve the original file and provide a safe export/recovery path rather than deleting it.
- failed: show a localized error with retry and diagnostic ID; do not silently fall back to a hosted database.

Startup must be repeatable and safe after process termination, low storage, or interrupted first-run setup. A migration failure must not mark the database ready.

## Administrator bootstrap and data

- Generate a cryptographically random local administrator identifier.
- Require the user to choose the initial password during the first-run flow; do not ship a fixed/default password.
- Store only a salted, slow password hash using a reviewed password-hashing implementation; never store the plaintext password.
- Keep the local trial identity and role namespace separate from institution accounts and production authority roles.
- Mark every seeded record as synthetic/demo. Do not seed real station coordinates, live weather, or operational observations.
- Show a persistent “بيئة تجريبية محلية” indicator throughout the trial UI.

## Repository integration required

Before enabling the trial login or dashboard, refactor the relevant feature services behind an explicit provider interface. At minimum, the first usable slice must cover:
- application setup status and local administrator sign-in;
- demo station directory and station selection;
- hourly, daily, and phenomenon observation drafts;
- local observation validation that is clearly labeled as trial validation, not server-authoritative validation;
- local observation save/list/detail and export;
- account/station isolation and audit trail for local trial actions.

Review, approval, authority permissions, institution registration, hosted synchronization, CLIMATOL execution, and official reporting must remain disabled in trial mode until their real contracts and semantics are implemented in the embedded provider. Do not fake successful server operations.

## Acceptance criteria

1. Install a clean Android APK and launch it with airplane mode enabled: the first-run database is created without user commands.
2. The first-run flow creates no fixed administrator password and does not ask for PostgreSQL credentials.
3. A local administrator can sign in and reach the trial dashboard offline.
4. Create and save a clearly marked demo observation; force-close and reopen the app; the record remains.
5. Database initialization is idempotent and preserves records on normal upgrades.
6. Injected migration failure/corrupt DB never results in a false ready state or automatic destructive reset.
7. Reset is restricted to the app-private trial database and requires explicit confirmation.
8. No request is sent to Supabase, the institution API, or a public endpoint in on-device trial mode.
9. Tests cover fresh install, repeat launch, upgrade migration, interruption, storage-full, corruption, wrong password, and account/station isolation.
10. The PostgreSQL server mode remains separate and its existing database is not modified by this feature.

## Delivery sequence

1. Add the Android first-run database bootstrap and schema migration service with unit/integration tests.
2. Add the local administrator setup/login flow with secure password hashing.
3. Introduce provider interfaces and migrate the station directory and observation draft/submission trial slice.
4. Add remaining explicitly approved trial workflows incrementally; disable unsupported workflows.
5. Commit/review the Android native runner and build a reproducible APK.
6. Run the offline install-and-reopen acceptance tests on a real Android device.

## Non-goals for this milestone

- Do not bundle PostgreSQL or a Debian/PRoot environment into the Flutter APK.
- Do not silently install Termux or depend on a second app.
- Do not change the existing PostgreSQL schema, roles, grants, passwords, RLS, RPCs, migrations, or production data.
- Do not claim full METRA feature parity until each workflow has a working local provider and passing tests.
- Do not switch an existing user from PostgreSQL/hosted mode to SQLite without an explicit mode choice and data-export plan.