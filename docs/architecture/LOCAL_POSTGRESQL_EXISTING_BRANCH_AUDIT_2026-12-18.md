# Local PostgreSQL branch reconciliation audit

Date: 2026-12-18
Repository: `gfa437926-tech/metra2027`
Canonical integration base: `integration/flutter-local-postgresql-2026-12-16`
Scope: source-level GitHub audit only. No runtime code, schema, database, credentials, or production configuration changed.

## Executive result

Two existing local PostgreSQL implementation branches were found:

- `feature/local-postgres-auth-provider` at `fafb3bb268ad02832d78021216d9d07c402238ed`
- `feature/local-postgres-operational-baseline` at `00604dfbe4d0405f59bf2b0c73d5d2ba800d98da`

They contain useful implementation material, but neither is a safe merge/cherry-pick candidate for the canonical Flutter integration branch. GitHub compare reports both as heavily diverged from the canonical branch, with merge base `8094da69ac5e9ee210ec08532e49eebc1ba4e3fb`:

| Branch | Ahead | Behind | Compare status |
|---|---:|---:|---|
| `feature/local-postgres-auth-provider` | 884 | 910 | diverged |
| `feature/local-postgres-operational-baseline` | 938 | 910 | diverged |

The operational-baseline branch contains the larger local provider set and schema baseline. The auth-provider branch contains an earlier subset. Neither should be merged wholesale.

## Verified integration blockers

### 1. Local authentication is not compatible with canonical Flutter

The existing local endpoint is `POST /api/v1/auth/local/token`, accepting a configured bootstrap password and returning only a short-lived access token.

Canonical Flutter expects:
- `POST /api/v1/auth/login` with email and password;
- `POST /api/v1/auth/refresh` with refresh token and token rotation;
- `POST /api/v1/auth/logout` with refresh-token revocation;
- response fields `access_token`, `refresh_token`, and `user_id`.

The local endpoint therefore does not satisfy the client contract. It has no refresh-token persistence/rotation or logout revocation path.

### 2. Bootstrap-token implementation is not a multi-user identity lifecycle

The inspected `LocalTokenIssuer`:
- accepts one configured bootstrap identity;
- derives a SHA-256 digest of the configured bootstrap password rather than using a password KDF for stored account credentials;
- issues a 30-minute HS256 access token;
- does not provision accounts, membership, role assignments, station assignments, or permission grants.

This can only be treated as a restricted development bootstrap mechanism, not METRA production/local-user authentication. It must not be exposed as the final login flow.

### 3. Operational provider coverage is partial

The operational-baseline branch registers local PostgreSQL implementations for observations, station authorization/directory, station assignments, authority access, registration workflows, user directory and station audit.

However, the same `Program.cs` still registers station-catalogue review as `SupabaseStationCatalogueReviewService` in local mode. The canonical integration branch also contains additional operational areas such as equipment faults, support incidents, manual archive and other feature routes. Their complete local provider parity is not established by these branches.

### 4. Readiness is not a complete local release gate

The local health route checks database connectivity, selected schema objects/functions and local token configuration. It does not prove the complete Flutter login/refresh/logout lifecycle or all operational provider parity.

The general `/api/v1/ready` route also requires the station-catalogue review provider and executes a provider probe. Since that provider remains Supabase-backed in the inspected local-mode startup, local-only readiness cannot be considered proven by the local PostgreSQL health route alone.

### 5. Database scripts are not approved for the Android phone database

The local schema scripts are a separate Windows/local development baseline. They create many METRA tables, functions, roles and workflows. The phone database currently contains only the installation test table and verified backup test. No schema script from these branches has been applied to the phone database.

Do not run `000`–`006` against the phone database until the schema has been reviewed against the current Flutter/API contracts and the operator explicitly approves the database change. In particular, do not run the scripts as a substitute for first validating them on a disposable CI PostgreSQL database.

## Safe porting plan

1. Keep the current canonical Flutter integration branch unchanged while reconciling source files.
2. Port the local backend-mode boundary and provider registrations as a single reviewed change, preserving the existing Supabase mode.
3. Replace the one-password token endpoint with the exact Flutter login/refresh/logout contract, backed by persisted account credentials, hashed refresh tokens, rotation/replay handling, account-state checks, audit events and rate limiting.
4. Resolve the station-catalogue review provider and inventory every canonical API interface; local mode must not call Supabase or fall back to in-memory persistence.
5. Reconcile the local schema and grants against every provider query and authorization predicate. Test only against a disposable CI PostgreSQL database first.
6. Add HTTP integration tests for the full Flutter-compatible auth lifecycle and at least one authorized observation write/read-back, including denied cross-station access.
7. Make readiness enumerate and probe every required local provider. It must return 503 if any required dependency is absent.
8. Run backend tests, Flutter analyze/tests, PostgreSQL integration tests and Android release build on the same candidate commit before considering APK delivery.

## Explicit non-actions

- No branch was merged, rebased, cherry-picked or force-updated.
- No pull request was merged.
- No SQL was run against the phone database, Supabase, NITC or legacy databases.
- No claim is made that the local PostgreSQL mode, Flutter end-to-end flow or release APK is complete.
- No tests were executed as part of this source-level audit.

## Next implementation boundary

The next code change should be a new isolated implementation branch based on the current canonical integration commit, not a merge of either diverged local PostgreSQL branch. Port only individually reviewed files and tests, then validate each increment against disposable PostgreSQL.
