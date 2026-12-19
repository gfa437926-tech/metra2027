# Android local trial: automatic first-run provisioning

Status: implementation plan with a database bootstrap script; not yet an end-to-end Android feature.

## Required owner experience

After installing and opening METRA, the app should detect the local runtime, prepare an isolated trial database, start the local API, verify the connection, and show a clear setup result. The owner must not type shell commands, SQL, PostgreSQL passwords, connection strings, or GUIDs.

## Preserve the existing Termux PostgreSQL installation

The user's existing Termux PostgreSQL cluster and its data directory are not the trial database. The first-run installer must not attach to, reinitialize, upgrade, reset, or alter that cluster.

The trial uses a separate PostgreSQL cluster:

| Setting | Trial value |
|---|---|
| Data directory | `$PREFIX/var/lib/metra-trial-postgres` |
| TCP listener | `127.0.0.1` only |
| Port | `5433` |
| Database | `metra_local` |
| Runtime role | `metra_local_api` (non-superuser) |
| Private configuration | `$PREFIX/etc/metra-trial/api.env` (mode 0600) |

The existing default Termux cluster, commonly on port 5432, remains untouched. The new cluster is initialized only in its dedicated new directory. If that directory contains unexpected files, the installer stops rather than deleting them.

## Database bootstrap implementation

`deploy/android-termux/bootstrap-trial-database.sh` is the fixed-operation Termux bootstrap:

1. Verifies ARM64 and Termux execution.
2. Installs only required Termux packages when missing.
3. Downloads the reviewed local schema snapshot from a pinned repository commit.
4. Creates or reuses only the dedicated METRA trial cluster.
5. Binds PostgreSQL to loopback on port 5433.
6. Creates the empty `metra_local` database and a dedicated non-superuser API role.
7. Applies the checked-in local core baseline, registration workflow, and reviewed role/permission catalogues.
8. Runs both local schema verification scripts.
9. Tests a real TCP login as `metra_local_api`.
10. Writes generated database/signing secrets to a private Termux file. No secret is returned to Flutter.

The script is idempotent for a fully initialized trial. An incomplete or ambiguous trial installation fails closed; it does not drop tables or reset the cluster.

## Required Android integration

Flutter cannot start another app's private Termux processes or read its private files directly. The APK therefore needs a narrow native Android bridge that exposes only fixed operations such as:

- check whether Termux and the approved runtime are installed;
- request the fixed METRA database bootstrap operation;
- start or inspect the METRA API process;
- read non-secret progress and health states.

The bridge must not accept arbitrary shell text, SQL, file paths, or connection strings from the Flutter UI. Termux's external-command integration must be explicitly enabled/authorized by the device owner. If that authorization is unavailable, the app must explain the single prerequisite rather than pretending the database was created.

## API connection

The bootstrap stores the generated connection string outside the APK. The Android bridge must make that protected file available to the Debian PRoot API process using a private bind mount, then start the ARM64 API with:

- backend mode `local`;
- database host `127.0.0.1`, port `5433`;
- API listener `127.0.0.1:5000`.

The API must report ready only after its own Npgsql connection and the operational schema checks succeed. Flutter then checks `GET /api/v1/setup/local/status` and displays the server-reported state.

## Remaining gates before calling this automatic

- Add and test the native Android Termux bridge in the generated Android runner.
- Package and install the ARM64 API and .NET 10 runtime into the existing Debian PRoot environment without replacing the user's distro or data.
- Add an app-controlled process lifecycle and boot/restart recovery path.
- Add the one-time first-administrator flow. The current local auth still expects a preconfigured active account; the current schema does not yet define a reviewed local password credential store or a singleton setup record. The bootstrap therefore creates and verifies the database only; it does not invent an administrator or grant unreviewed permissions.
- Run an end-to-end test on the target ARM64 Android device, including first install, app restart, phone restart, existing PostgreSQL preservation, partial failure, and retry.

A successful database bootstrap is not yet equivalent to a fully usable METRA login. The first administrator and its catalogue-backed authorization must be implemented and verified separately.
