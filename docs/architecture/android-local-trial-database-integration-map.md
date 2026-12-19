# Local trial database integration map

Status: repository inspection and migration plan. This document does not change runtime behavior or existing stored data.

## Existing persistence paths inspected

### Observation drafts
`lib/core/drafts/observation_draft_store.dart` currently:
- Keeps an in-memory map keyed by station, form type, and active account scope.
- Persists a JSON snapshot under the SharedPreferences key `metra2027.observation_drafts.v2`.
- Retains a legacy v1 key and validates loaded records and keys.
- Serializes writes and performs read-back checks before treating persistence as durable.

This is a useful behavioral contract to preserve, but it is not a relational SQLite implementation. Replacing it must preserve account/station isolation, write ordering, malformed-data fail-closed behavior, and durable completion semantics.

### Submission retry identities
`lib/core/observations/observation_submission_identity_store.dart` currently:
- Persists retry identities as a protected JSON snapshot through the secure storage abstraction.
- Serializes access and validates identity scope before reuse.
- Is intentionally separate from server database schema and submission contracts.

Do not blindly move bearer tokens, passwords, or other secrets into SQLite. Keep authentication secrets in platform secure storage. Evaluate whether retry identity records belong in the local database only after their lifecycle and privacy requirements are documented.

### Local API authentication
`lib/core/auth/metra_local_auth.dart` stores a bearer token in Flutter secure storage and obtains it from the .NET API. This is server authentication, not local trial administrator authentication. Do not reuse it as the local-device administrator mechanism.

## Safe migration sequence

1. Add the SQLite adapter and update the exact dependency allowlist, lockfile, and policy tests in one change.
2. Implement a database service with an injected database factory so unit tests can use an isolated in-memory database while Android uses app-private durable storage.
3. Add schema metadata and transactional, idempotent migrations. A failed migration must roll back and expose a repair-required state; it must not delete the existing SharedPreferences snapshot.
4. Add a repository for local trial observations with explicit `trial_installation_id`, `local_account_id`, `station_id`, `form_type`, `payload_json`, `created_at_utc`, and `updated_at_utc`. Enforce non-empty identifiers and composite uniqueness/lookup indexes in code and tests.
5. Implement a one-time, transactional import of eligible existing draft snapshots. Validate every key and payload against the existing store rules. Preserve the original snapshot until import verification succeeds; never clear the source merely because the database opened.
6. Route one real draft save/read/delete path through the repository behind an interface. Keep server submission disabled in offline trial mode until a real API is configured.
7. Add restart, account-switch, station-switch, duplicate-save, malformed-source, failed-import, and migration rollback tests.
8. Only after the first vertical slice passes CI and Android device acceptance should the app advertise local trial observations as ready.

## Non-negotiable separation

- Local trial administrator IDs are device-local and cannot be treated as server account GUIDs.
- Trial records are not institution records and are not automatically uploaded.
- The PostgreSQL schema and server API contracts remain unchanged by this Android-local milestone.
- The local trial path must never report an observation as officially submitted, reviewed, approved, or synchronized.
- Keep existing server/API mode available; choose the storage/provider mode explicitly and fail closed if configuration is ambiguous.
