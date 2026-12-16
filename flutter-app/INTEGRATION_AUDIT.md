# METRA 2027 Flutter Integration Audit

Audit date: 2026-12-17  
Flutter branch: `work/flutter-canonical-consolidation`  
Flutter commit audited: `d7149116cf2153842edf750705cfcb08860a64b9`  
Separate local PostgreSQL backend branch inspected: `migration/remove-supabase-postgresql` at `f5b02124458f1de49fee99656987c55092a5431a`

## Verified CI result

GitHub Actions run [49912927611](https://github.com/gfa437926-tech/metra2027/actions/runs/49912927611) completed successfully on the Flutter commit above:
- Flutter dependency resolution: passed.
- `flutter analyze`: passed.
- `flutter test`: passed.
- Android debug APK build: passed.
- Android debug APK artifact upload: passed.
- Angular job: skipped by design.

The artifact is named `metra-flutter-android-debug-config-shell`. It is an unsigned/configuration-dependent debug build artifact, not a production-signed release. CI success does not prove that a real local PostgreSQL instance, provisioned identity, or deployed API has been exercised.

## Confirmed integration blocker: authentication contract mismatch

The Flutter branch currently:
- Initializes `supabase_flutter` when Supabase build-time settings exist.
- Authenticates with Supabase email/password.
- Supplies the current Supabase access token as the Bearer token to `MetraApiClient`.
- Requires both Supabase settings and API base URL before showing the login screen.

The separate `migration/remove-supabase-postgresql` backend branch instead:
- Exposes local login, refresh and logout endpoints at `/api/v1/auth/*`.
- Issues JWTs with issuer `metra-local` and audience `metra-api`.
- Validates locally signed JWTs and uses local PostgreSQL-backed services.
- Keeps `LocalIdentityLifecycleReady = false`; its readiness endpoint therefore remains fail-closed until provisioning and recovery lifecycle work is completed.

These are different token issuers and login/session contracts. The current Flutter Supabase token provider cannot be treated as compatible with the local JWT backend. Do not disable JWT validation, accept arbitrary tokens, or silently fall back between providers.

## Role and workspace findings

The Flutter role catalog is deliberately fail-closed and describes navigation/capability status; it is not the authorization authority. The backend and database permission checks must remain authoritative.

The catalog currently blocks operational actions for roles whose permissions are not assigned or whose server role code/API contract is not established. It lists limited capabilities for `network_director`, `station_head`, and `system_admin`, while explicitly restricting actions outside their granted station/authority scope.

This is a useful safety baseline, but it is not yet a completed end-to-end role acceptance test. Each role still needs a verified matrix connecting:
1. persisted role and scope assignments;
2. effective server permission decision;
3. endpoint authorization and station/authority boundary;
4. Flutter workspace and visible actions;
5. success, denied, loading, empty, and error states;
6. audit event and persisted database effect.

## Flutter feature inventory observed in the audited tree

The Flutter source includes workspaces/screens for account state, authentication, observations and review, stations, registration and authority administration, station assignments and audit, operations, reports, maintenance/support, AFTN, CLIMATOL, AI, electronic auditing, and record matching.

File presence and widget tests do not prove that every feature has a working backend contract, real data, persistence, or role access. In particular, the Flutter README itself marks live weather feed, alerts, operational reports, and station selection integration as pending/not fully connected. Several specialist roles are explicitly blocked in the role catalog until server roles, permissions, and APIs exist.

## Local PostgreSQL branch status and limitations

The inspected local branch contains local PostgreSQL schema scripts `000` through `009`, local Npgsql services, local JWT validation, and local authentication endpoints. Its readiness gate is intentionally disabled while the identity lifecycle is incomplete.

The local database scripts have not been applied or queried against the user's actual Windows PostgreSQL instance in this audit. No claim is made that the user's database exists, that all migrations have been applied, or that operational rows and indexes are present. Schema changes and migration execution remain outside this audit.

## Required sequence before calling the Flutter edition operational

1. Select and document one canonical backend branch and API/authentication contract. Do not merge branches blindly.
2. Complete local identity provisioning, first-admin bootstrap with an approved secure procedure, account activation/deactivation, password recovery, refresh rotation, logout/revocation, and audit coverage. Keep readiness fail-closed until then.
3. Implement the matching Flutter local-auth client and secure token/session storage, including login, refresh, logout, expired-token handling, password recovery, and account access context.
4. Generate an API contract inventory from the actual mapped endpoints and compare every Flutter request/response model to it.
5. Build role acceptance tests from the database permission seed and server authorization rules, including cross-station and cross-authority denial tests.
6. Run backend unit/integration tests against an isolated PostgreSQL test database, apply only approved migrations there, and verify real parameterized SELECT/INSERT/UPDATE paths and audit records.
7. Verify each Flutter workflow end-to-end against the local API and PostgreSQL: observation submission, review/return/resubmit, station catalogue review, registration lifecycle, assignments, authority access, audit, reports, maintenance, support, and any specialist module that is enabled.
8. Add a release build with production signing handled outside source control, install it on a real Android device, and run smoke tests with configured API/database services.

## Explicit non-claims

- No branch merge was performed.
- No database schema, migration, RLS, RPC, or production data was changed.
- No real local PostgreSQL connection or query was executed.
- No production-signed APK was produced or verified.
- No feature is declared complete solely because its screen or test file exists.
