# Local METRA bootstrap identity — operator procedure

## Purpose and boundary

Local PostgreSQL mode currently supports **one pre-existing bootstrap identity** for a controlled development trial. The bootstrap identity is not a registration flow and is not created by the API or Flutter app.

This document describes the configuration and verification boundary only. It does not provision an account, change database rows, grant privileges, approve a station, or alter the schema.

## What the bootstrap values mean

Local mode also requires `METRA_BACKEND_MODE=local` and `METRA_POSTGRES_CONNECTION_STRING` pointing only to loopback PostgreSQL database `metra_local` with the dedicated restricted API role. The API reads these authentication configuration keys:

| Configuration key | Meaning |
| --- | --- |
| `Authentication:Local:BootstrapUserId` | GUID of an already-existing METRA account. The account must be active in `metra_local`. |
| `Authentication:Local:BootstrapPassword` | Local development gate password, 16–256 characters. It is not the user's database password and does not create or change a METRA password. |
| `Authentication:Local:SigningKey` | Random HMAC signing secret containing at least 32 UTF-8 bytes. |
| `Authentication:Local:Issuer` | Optional issuer; defaults to `metra-local`. |
| `Authentication:Local:Audience` | Optional audience; defaults to `metra-mobile-local`. |

For environment-variable configuration, use the ASP.NET Core double-underscore form, for example `Authentication__Local__BootstrapUserId`.

The local token endpoint is `POST /api/v1/auth/local/token`. It is loopback-only, rate-limited to five attempts per minute, and issues a 30-minute bearer token. The API checks that the configured account exists and is active before returning the token. The token identifies the account; it does **not** grant station assignments, authority memberships, roles, or permissions. All operational authorization remains server-side and fail-closed.

## Required operator sequence

1. Install and start the approved local PostgreSQL 17 instance and use only the database named `metra_local`.
2. Obtain the bootstrap account GUID from an authorized, reviewed METRA identity source. Do not invent a GUID, reuse an unrelated account, or assume that the local schema seeded a user.
3. Have the account's existence and active status verified against the existing approved account data. If no approved account exists, stop here; the application cannot create one.
4. Obtain an approved operational station identifier and confirm that the station is active and approved. A successful token request alone does not prove that a user can access an operational station.
5. Configure the required backend, database, and authentication values only in the local API process environment or an approved local secret store. Issuer and audience overrides are optional. Do not put passwords, signing keys, or connection strings in source control, Flutter `--dart-define` arguments, screenshots, issue comments, or committed `.env` files.
6. Run the repository's read-only local-trial verification procedure and resolve every reported prerequisite before attempting the Flutter trial. Do not bypass a failed check.
7. Start the API bound to loopback only, then run a non-release Flutter build against `http://127.0.0.1:5000` (or the actual loopback API port). For an Android emulator, use the documented ADB reverse tunnel.
8. Verify the account and station scope in the application. A token is not evidence that any specific workflow permission is present.

## If no bootstrap account or active station exists

Stop without making database changes. The next required task is a separately reviewed, one-time provisioning procedure with an identified authorized operator, approved source identity, approved station, audit trail, and narrowly scoped permissions. That procedure must be explicitly authorized before it inserts or changes any identity/station data or database grants.

Do not:
- seed a guessed `metra.admin` or other placeholder identity;
- create a user from API startup, app startup, health checks, or migrations;
- elevate the restricted runtime role or grant broad table access;
- mark a station active/approved merely to make the trial pass;
- change schema, RLS, RPCs, migrations, or production/legacy databases as a workaround.

## What current readiness does and does not prove

The local PostgreSQL health/readiness check proves connectivity and the expected operational schema shape. It does not by itself prove that a bootstrap account exists, that the account is active, that an approved active station exists, or that every workflow permission is configured.

A successful CI build, schema smoke test, or APK build is not a Windows end-to-end acceptance test. Record the actual local PostgreSQL, API, Flutter, account, and station checks separately.
