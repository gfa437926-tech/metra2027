# PostgreSQL-only Android trial integration map

Status: repository inspection and integration plan. This document supersedes any earlier SQLite migration plan. No runtime behavior or existing database was changed.

## Existing Flutter persistence paths inspected

### Observation drafts
The file lib/core/drafts/observation_draft_store.dart currently keeps an in-memory map keyed by station, form type, and active account scope, and persists a JSON snapshot through SharedPreferences. It validates loaded records, serializes writes, and performs read-back checks. This is application preference persistence, not PostgreSQL. It must not be presented as a database implementation.

### Submission retry identities
The file lib/core/observations/observation_submission_identity_store.dart persists protected retry identity data through the secure-storage abstraction. Keep secrets in platform secure storage; define any server-side idempotency lifecycle through the API contract rather than blindly copying secrets into database tables.

### Local API authentication
The file lib/core/auth/metra_local_auth.dart stores a bearer token in Flutter secure storage and obtains it from the .NET API. It is server authentication, not a local database administrator or PostgreSQL provisioning mechanism.

## PostgreSQL-only target

- Flutter communicates with the .NET API.
- The .NET API accesses PostgreSQL using its approved server-side configuration.
- PostgreSQL is the only relational database engine in every supported mode.
- A Connection Manager selects a reachable local or institution-hosted API/server profile.
- Phone-only mode is possible only after a separately engineered app-managed Android PostgreSQL runtime is built and verified. A Flutter plugin alone cannot supply the PostgreSQL server process.
- Until that runtime exists, phone testing must connect to a separately running PostgreSQL + .NET API host. Do not call this a self-contained offline phone trial.

## Safe implementation sequence

1. Replace the earlier SQLite plan and enforce PostgreSQL-only policy. Do not add SQLite adapters or create a shadow local database.
2. Complete the Android PostgreSQL runtime feasibility spike before promising phone-only server operation.
3. Implement the Connection Manager profile model and health-check integration through existing, verified .NET API contracts. Do not invent endpoints.
4. Define and approve an authenticated server-side bootstrap/provisioning contract before creating an administrator or database automatically.
5. Route observation draft save/read/delete operations through the existing .NET API and PostgreSQL persistence contract. Preserve station, form type, active account, write ordering, and fail-closed validation.
6. Define server-side idempotency/retry handling for submissions; preserve the current secure-storage boundary for tokens and secrets.
7. Add tests for account/station isolation, restart persistence, duplicate submission, API outage, database outage, authorization failure, schema mismatch, interrupted setup, and explicit connection switching.
8. Only advertise a PostgreSQL-backed workflow after integration tests and a real-device acceptance run prove it.

## Non-negotiable separation

- No SQLite, alternative embedded database, JSON snapshot, SharedPreferences, or in-memory map may be described as METRA's database.
- Preferences may hold non-authoritative UI settings; secure storage may hold credentials/tokens. Neither replaces PostgreSQL.
- No direct database credentials or superuser access in Flutter.
- No automatic upload or silent database switching.
- PostgreSQL schema and .NET API contracts remain unchanged unless separately approved.
- Never report a record as officially submitted, reviewed, approved, or synchronized unless the server confirms it.
