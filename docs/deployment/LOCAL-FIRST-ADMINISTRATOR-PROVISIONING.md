# METRA local first-administrator provisioning decision

Status: implementation design; no database objects or credentials changed.

## Findings from the current repository

1. `LocalAuthenticationEndpoints` issues a short-lived token only for an already configured `BootstrapUserId` and `BootstrapPassword`. It confirms that the UUID is already active in `metra_account_states`; it does not create an account.
2. `LocalSetupStatusEndpoints` currently returns `canCreateAdministrator = false` even when PostgreSQL and the schema are ready.
3. The local PostgreSQL baseline creates `metra_account_states` and `metra_user_profiles`, but no password table or independent local identity-provider table.
4. `metra_user_profiles` requires first, father, and last names. The account-state row only stores a UUID and lifecycle state.
5. The current `setup-runtime-role.ps1` ends by invoking interactive `psql \\password metra_local_api`. It therefore cannot satisfy unattended installation and must not be used unchanged by a graphical installer.
6. The local schema README explicitly says Supabase migrations 003–029 are not local baseline scripts. The installer must use the reviewed local baseline and seed assets only, never apply those hosted migrations to the local trial.

## Required separation of identities

The installer must distinguish two concepts:

- **Local installation administrator:** a machine-local identity used to enter the first-run desktop trial and manage local installation settings. Its one-time credential is generated automatically, shown once in the installer completion screen, and rotated/activated at first sign-in.
- **METRA operational authority:** a domain role or station/authority permission that controls observations, approvals, audit, and institutional operations. The installer must not silently grant `system_admin`, station-head, auditor, or authority permissions merely because someone installed the software.

The first local installation account may be marked active only within the isolated, newly created trial database. Operational access remains fail-closed until the approved METRA authorization workflow assigns the necessary authority membership, station assignment, and permissions.

## Provisioning sequence for a future installer

1. Create a fresh trial database only after confirming that the target PostgreSQL cluster is the installer-owned trial cluster. If `metra_local` already exists and is not positively identified as this installer's managed database, stop and request a GUI decision; never reuse or reset it silently.
2. Apply, in order, the reviewed local-only scripts: `000_create_metra_local.sql` (database creation), `002_core_baseline.sql`, `seeds/001_role_catalogue.sql`, and the read-only operational verification script. Run the transactional `006_registration_review_smoke.sql` only in an isolated test/acceptance database, not as persistent application data.
3. Do not apply `database/migrations/003–029` to this local baseline; the repository documents them as Supabase-era migrations.
4. Replace the current interactive runtime-role setup with a provisioning component that creates a dedicated non-superuser role, applies only the reviewed grants, generates a random password, and passes it directly to PostgreSQL through a protected in-process API or a carefully reviewed secure channel. Do not put passwords in command-line arguments, shell history, logs, or source files.
5. Generate a UUID for the local installation administrator. Collect the required profile names in the GUI, or use an explicitly approved neutral installation profile. Insert only the account state and profile rows required by the local schema. This is not a production identity and must not be synchronized to an institution.
6. Generate an independent random one-time bootstrap password and API signing key. Store API secrets under the Windows service identity using DPAPI. The current token issuer's configured-password mechanism is a transitional mechanism; a durable implementation must enforce first-use rotation and prevent the bootstrap credential from remaining valid indefinitely.
7. Expose a loopback-only, one-time bootstrap operation protected by an installation nonce with short expiry, single-use semantics, and atomic consumption. Do not expose a general unauthenticated administrator-creation endpoint.
8. Display the one-time credential once in the graphical completion view. Do not write it to log files, ordinary configuration files, crash reports, or telemetry. Require credential rotation/activation before normal sign-in.
9. Validate API readiness and the intended account state. Do not report the operational API as ready while required station catalogue, identity, or authorization providers remain incomplete.

## Acceptance and failure conditions

- Re-running setup must be idempotent and must not rotate or reveal an existing administrator password.
- An interrupted setup must resume safely or stop with a precise repair action; it must not drop or reset the database.
- Wrong cluster, non-loopback connection, unexpected existing database, or missing schema contract must fail closed.
- Tests must verify that secrets never appear in process arguments, logs, artifacts, or normal config files.
- Tests must prove that the generated local administrator cannot approve its own requests and has no implicit institutional authority.
- Backup and uninstall flows must preserve user data unless the user explicitly chooses deletion.

## Explicit non-goals

- No SQLite or alternative database.
- No production database or legacy database modification.
- No automatic grant of institutional or station permissions.
- No use of Supabase migrations as a substitute for the local baseline.
- No claim that this provisioning flow or installer is implemented by this design document.


## 2026-12-22 — read-only first-run diagnostics

The loopback-only setup endpoint now reports non-secret configuration presence flags and blocker codes. It distinguishes a missing signing key, missing bootstrap password, missing bootstrap UUID, inactive bootstrap account, invalid issuer/audience, unavailable PostgreSQL, and incompatible local schema. Flutter displays these blockers in Arabic and continues to hide the password field until the server confirms an active configured identity.

The Windows trial currently generates and stores an API signing key and bootstrap password inside the machine-protected DPAPI vault, but it deliberately does not populate `Authentication:Local:BootstrapUserId`. Therefore a new Windows installation remains `administrator_setup_required` and cannot issue a local token. The generated secret is not a substitute for a METRA user identity.

The status response explicitly continues to return:
- `canCreateAdministrator = false`
- `firstAdministratorProvisioningAvailable = false`
- `multiUserCredentialStoreAvailable = false`

It also identifies the remaining review items: a server-side first-admin endpoint, a durable multi-user credential store, a single-use setup-state record, selection of the initial meteorological-authority scope, and approval of the authority-scoped `system_admin` assignment. The `system_admin` catalogue role is not treated as a global superuser.

This diagnostic/UI work is read-only. It does not create database rows, users, account states, password hashes, memberships, grants, roles, setup records, SQL functions, migrations, RLS policies or schema objects. The installer remains unchanged and continues to preserve the first-administrator gate.
