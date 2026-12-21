# METRA first-administrator bootstrap — design proposal

**Status: PROPOSAL ONLY — NOT IMPLEMENTED.**

This document defines a safe candidate for first-run account setup in the local PostgreSQL trial. It does not authorize any schema change, migration, SQL function, role mapping, permission grant, account creation, or secret creation. Apply nothing from this document until the database/authentication contract is explicitly approved.

## 1. Current verified state

The local baseline currently provides:

- `countries` and `meteorological_authorities` catalogues, but the clean local trial does not seed an initial country or meteorological authority row.
- `metra_account_states` and `metra_user_profiles`.
- A role catalogue and role-to-permission catalogue.
- Authority-scoped `authority_memberships`, `station_assignments`, and `permission_grants`.
- A loopback-only setup-status endpoint and a legacy single-bootstrap-token issuer.

It does **not** currently provide:

- A multi-user local password credential store.
- A durable, single-use local setup-state record.
- A first-administrator provisioning endpoint/transaction.
- A configured bootstrap user UUID in a fresh installation.
- A verified initial meteorological authority row.

The Windows trial installer creates a machine-protected signing key and bootstrap password, but does not create a METRA user or populate `BootstrapUserId`. The runtime role is deliberately not granted direct write access to authority memberships or permission grants.

## 2. Recommended scope

Create exactly one initial METRA account, assigned the existing `system_admin` role **inside one explicitly selected meteorological authority only**. The role remains authority-scoped; it is not a global superuser and does not imply rights in any other authority.

The operator must confirm the initial authority details in a local first-run wizard. Do not guess country/authority identifiers, display names, or institutional ownership. If the approved authority catalogue is empty, the wizard must collect the required authority metadata under a separately reviewed validation contract before it can proceed.

The bootstrap operator is the human running the local installer/setup ceremony. Record that actor as a local installation actor, not as a fabricated pre-existing METRA user and not as a normal authority approver.

## 3. Proposed database objects (names are provisional)

### A. Versioned local credentials

A private-schema credential table, for example `private.metra_local_user_credentials`, should contain:

- `user_id` as a unique reference to one METRA account.
- A versioned password-hash string and hash-format/version metadata.
- Creation/update/password-change timestamps.
- Failed-attempt counter and lockout-until timestamp, if account lockout is included in the first release.

It must not store plaintext or reversibly encrypted passwords. Select a reviewed password-hashing implementation and parameters before implementation; keep the stored format versioned so it can be upgraded. Credential hashes must never be returned by APIs, diagnostics, logs, or the Flutter client.

### B. Single-use setup state

A private singleton record, for example `private.metra_local_setup_state`, should represent the installation ceremony:

- Exactly one row per local installation.
- State constrained to `required` or `completed`.
- Hash of a cryptographically random, high-entropy, one-time setup nonce.
- Nonce expiry, consumed timestamp, and completed timestamp.
- Created administrator user ID and selected authority ID after successful completion.
- A monotonically increasing version or equivalent row-locking field to make concurrent requests serialize.

The plaintext nonce belongs only in the machine-protected installer vault and transient local API/client memory. Store only its digest in PostgreSQL. Never pass it in process command-line arguments or write it to logs.

### C. Installation bootstrap audit

Add a separate append-only bootstrap audit stream (provisional name `private.metra_local_setup_audit_events`) so the installer actor is not misrepresented as an existing METRA user. It should record:

- Installation identifier.
- Actor kind `local_installer_operator`.
- Action code, target user ID and authority ID.
- Timestamp and outcome.
- Non-secret metadata such as setup-contract version.

Do not store the nonce, password, signing key, password hash, or other credentials in audit metadata.

## 4. Atomic first-administrator operation

Expose one local-only setup API operation, protected by loopback binding plus the one-time nonce. The server must perform one transaction that:

1. Locks the singleton setup-state row (or uses an equivalent proven serialization primitive).
2. Confirms setup state is `required`, nonce digest matches, nonce has not expired, and no first administrator was already created.
3. Validates the selected country/authority metadata and confirms that the target authority is active and belongs to the selected country.
4. Validates the human profile and unique local login identity.
5. Creates the account state as active, the profile, and the password hash.
6. Creates exactly one authority membership with the approved initial role and validity window, scoped to the selected authority.
7. Records a bootstrap audit event with the local installer actor and the selected authority.
8. Marks setup state `completed`, consumes the nonce, and stores the created user/authority IDs.
9. Commits only if every step succeeds; otherwise rolls back all rows and leaves setup available only while the original nonce remains valid.

Two concurrent requests must not create two initial administrators. A replayed, expired, malformed, or already-consumed nonce must fail closed. A second administrator must use the normal authority-scoped membership approval workflow, not the bootstrap endpoint.

## 5. SQL privilege boundary

The runtime role must not receive broad direct INSERT/UPDATE/DELETE rights over credentials, accounts, memberships, permissions, or setup state.

A narrowly scoped database function or equivalent transaction boundary may be required. If using a `SECURITY DEFINER` function, it must have a pinned safe `search_path`, explicit input validation, no dynamic SQL derived from user input, revoked default/public execution, narrowly granted execution only to the intended local API role, and tests proving the caller cannot alter other authorities or create a second bootstrap account.

Do not grant any new role or execute grant until the final contract and exact function signature are reviewed.

## 6. Required tests before enabling the wizard

- Fresh installation: setup is required; no token can be issued before provisioning.
- Correct one-time nonce and valid authority: exactly one account, credential, membership and audit event are created atomically.
- Wrong/expired/replayed nonce: no writes and no token.
- Two concurrent first-admin submissions: exactly one succeeds.
- Inactive or wrong-country authority: no writes.
- Credential hash verification succeeds; plaintext password never appears in DB, API output, logs or diagnostics.
- First account receives only the intended role/permissions within its selected authority.
- The account receives no permissions in a different authority.
- Subsequent administrator requests use the normal approval workflow.
- Setup status changes to completed and the nonce is no longer accepted.
- Installer upgrade/restart cannot silently recreate or reset completed setup.

## 7. Operator experience

The Windows/Flutter first-run wizard should:

1. Verify PostgreSQL and operational schema readiness.
2. Ask the operator for the initial country/meteorological authority details using an approved catalogue.
3. Ask for the first administrator's profile and local login secret.
4. Explain clearly that the resulting `system_admin` role is restricted to the chosen authority.
5. Require an explicit final confirmation before the one-time transaction.
6. Show the outcome and then enable sign-in only after the server confirms the active account and authority membership.

The installer itself must not silently choose the authority, create the account, or grant the role merely because PostgreSQL was installed.

## 8. Decisions required before implementation

The following must be approved together as one database/authentication contract:

- The initial country and meteorological authority, and the approved source for its identifiers/names.
- Confirmation that the first account is `system_admin` scoped to that one authority (recommended), not a global administrator.
- The local-installer operator as the trusted one-time bootstrap actor, with a separate audit identity.
- The credential-storage and password-hashing implementation.
- The exact singleton setup state, credential and audit objects and their retention/recovery behaviour.
- The exact one-time API/database function boundary and the least-privilege grants.

Until these decisions are approved, the currently implemented read-only diagnostics remain the correct behaviour: `canCreateAdministrator=false`, `firstAdministratorProvisioningAvailable=false`, and `multiUserCredentialStoreAvailable=false`.
