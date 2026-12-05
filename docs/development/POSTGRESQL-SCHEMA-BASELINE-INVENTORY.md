# PostgreSQL schema baseline inventory — METRA 2027

**Branch:** `feature/local-postgresql-development`  
**Purpose:** document the existing database contract before any PostgreSQL provider or data migration is implemented.  
**Status:** source inventory only; this document does not define or authorize a replacement schema.

## Executive finding

A newly provisioned, empty PostgreSQL database is not sufficient to run the current METRA API. The current backend is coupled to Supabase PostgREST/RPC and Supabase Auth, while the SQL migrations assume a pre-existing METRA operational schema and Supabase-managed identity objects. A PostgreSQL migration must preserve those contracts deliberately; it must not fabricate an `auth.users` table, trust user IDs supplied by a client, or weaken server-side authorization.

## 1. Identity and account lifecycle

The inspected SQL explicitly references `auth.users(id)` as the identity anchor for at least the authority-access audit records. The permission predicate also requires `public.metra_account_states` and accepts only `account_state = 'active'`.

Implications:

- The identity provider and immutable subject mapping must be decided before schema conversion.
- The PostgreSQL design must retain a trusted relationship between authenticated principal and METRA user identity.
- Account suspension/deactivation must continue to deny operations, including requests already queued for processing.
- A client-supplied `user_id` is not an authentication mechanism.

Evidence in repository:
- `database/migrations/003_station_permission_rpc.sql`
- `database/migrations/020_authority_membership_and_permission_grant_lifecycle.sql`
- `supabase/migrations/20261103164003_create_operational_observation_submission.sql`

## 2. Authorization dependency graph

The station permission predicate joins the following records and conditions:

| Entity / relation | Authorization responsibility |
|---|---|
| `metra_account_states` | User account must be active |
| `station_catalogue` | Requested station must exist, be approved, active, and not a demo station |
| `meteorological_authorities` | Owning authority must be active and match station country |
| `countries` | Country must be active |
| `authority_memberships` | User must have an approved, currently valid membership |
| `station_assignments` | User must have an approved, currently valid assignment to this station and authority |
| `metra_role_catalogue` | Assigned role must exist and be active |
| `metra_role_permissions` | The role itself must allow the requested permission |
| `permission_grants` | User must also hold an approved, current, non-revoked explicit grant |

The permission check is fail-closed: absence of any required join or condition returns false. Individual permission grants alone do not confer access without the role-permission relationship.

The authority-level permission predicate uses the corresponding account, authority, country, membership, role, role-permission, and grant checks.

Evidence:
- `database/migrations/003_station_permission_rpc.sql`
- `database/migrations/020_authority_membership_and_permission_grant_lifecycle.sql`

## 3. Assignment, membership, grant, and audit lifecycle

The inspected assignment workflow demonstrates that the schema is behavioral, not merely a collection of tables:

- Assignment requests validate actor/target separation, allowed roles, reason text, and validity intervals.
- A target account must be active and have an approved, valid membership in the station's authority.
- Station and authority state are checked under row locks.
- Assignment decisions lock the target assignment row and compare its expected pending state before changing it.
- Self-approval and approval by the original requester are rejected.
- Audit events are written as part of the same database transaction.
- Exclusion constraints are used to prevent overlapping active/pending grants for the same subject, authority, and permission.
- Authority access audit is protected by RLS/revokes and append-only triggers.

Implications for PostgreSQL:
- Preserve transaction boundaries, lock semantics, uniqueness/exclusion rules, and audit writes.
- Do not replace database-side atomic decisions with a sequence of independent API writes.
- Verify that the chosen PostgreSQL extensions and indexes required by exclusion constraints are available in the target environment.
- Preserve append-only audit behavior for every protected audit stream.

Evidence:
- `database/migrations/012_station_assignment_workflow.sql`
- `database/migrations/020_authority_membership_and_permission_grant_lifecycle.sql`
- `database/migrations/021_authority_permission_grant_lifecycle.sql`
- `database/migrations/022_harden_authority_access_revocation_and_audit_index.sql`

## 4. Observation submission and review contract

The operational observation migration defines a separate observation workflow with:

- Observation types constrained to `daily`, `hourly`, and `phenomenon`.
- Status distinction between `draft`, `submitted`, and subsequent review states.
- A station/user/idempotency-key uniqueness scope.
- Payload validation as a JSON object with a size ceiling.
- Authorization checks for create and submit as separate permissions.
- Replay behavior for an identical idempotency request.
- Rejection when the same idempotency key is reused with a different payload, timestamp, type, or initial status.
- An audit event inserted in the same transaction as the observation.
- Server-only execution of the submission RPC.

The review workflow:
- Locks the observation row with `FOR UPDATE`.
- Requires the observation to be in the submitted state.
- Checks the appropriate review permission.
- Updates the observation and inserts its audit event together.
- Does not permit a second decision to act on a row that has already left the submitted state.

The observation and authority audit streams have explicit immutability protections. PostgreSQL implementation must preserve the intended protection against update/delete and must test the exact privileges of the API runtime role.

Evidence:
- `supabase/migrations/20261103164003_create_operational_observation_submission.sql`
- `supabase/migrations/20261103164045_deny_client_access_to_operational_observations.sql`
- `supabase/migrations/20261103164638_index_operational_observation_foreign_keys.sql`
- `supabase/migrations/20261103215400_observation_review_decision.sql`
- `supabase/migrations/20261103220500_harden_observation_decision_null_validation.sql`

## 5. Migration ordering and baseline gap

The repository contains incremental migrations numbered `003` through `029` under `database/migrations`, plus a separate timestamped operational-observation sequence under `supabase/migrations`. The tracked tree does not contain `database/migrations/001` or `002`, and the inspected incremental files alter and reference existing METRA tables; they are not a self-contained initial schema. `database/seeds/001_role_catalogue.sql` seeds role definitions but assumes `public.metra_role_catalogue` already exists.

A production-grade PostgreSQL baseline therefore still requires a complete, ordered inventory of:
1. The original creation migrations for every referenced table, enum/domain, sequence, index, function, trigger, policy, and extension.
2. Every later alteration/backfill that those migrations assume has already run.
3. All RPC signatures and grants used by the API.
4. Supabase-specific objects and policies that must be translated to PostgreSQL-native equivalents or retained behind a deliberate compatibility boundary.
5. Seed/catalogue data required for roles, permissions, countries, authorities, and station records. The current `database/seeds/001_role_catalogue.sql` only seeds the role catalogue; it is not a complete operational seed set.

**No baseline schema has been generated from this inventory.** The full migration chain must be reviewed in dependency order before a clean PostgreSQL bootstrap can be declared complete.

## 6. Current API coupling

The current `backend/Metra.Api/Program.cs` registers concrete `Supabase*` implementations for authorization, observation submission/decision/queue, station directory, station assignments, authority access, registration, and audit services. Authentication is configured around a JWT issuer/authority and audience, with Supabase Auth as the documented current identity provider.

The current authorization service calls named Supabase RPC endpoints through PostgREST and uses a server-side service-role key. A PostgreSQL connection string alone cannot switch these services to PostgreSQL.

A provider transition needs:
- An explicit provider selection that fails closed for unknown/missing configuration.
- PostgreSQL implementations behind existing service interfaces (or a reviewed provider-neutral contract).
- A trusted identity validation strategy and subject mapping.
- Equivalent transaction, authorization, idempotency, audit, and concurrency behavior.
- Integration tests against a real PostgreSQL instance, not only mocks or compilation.

Evidence:
- `backend/Metra.Api/Program.cs`
- `backend/Metra.Api/Security/StationAuthorizationService.cs`
- `backend/Metra.Api/Features/Observations/ObservationSubmissionEndpoints.cs`

## 7. Required parity test matrix before switching providers

| Area | Required positive case | Required deny/conflict case |
|---|---|---|
| Identity | Valid authenticated subject maps to one METRA user | Missing, invalid, expired, or unmapped subject |
| Account | Active account can proceed when all scopes match | Suspended, disabled, or missing account state |
| Station scope | Approved active assigned station | Different station, demo, inactive, unapproved, or wrong-country station |
| Authority | Valid active authority membership | Missing, expired, revoked, or unapproved membership |
| Role/grant | Role and explicit grant both permit action | Grant without role permission; role without grant; revoked/expired grant |
| Draft creation | Authorized user creates draft | Cross-account or cross-station attempt |
| Submission | Authorized draft submits once | Submit permission missing; invalid state; malformed payload |
| Idempotency | Same key and identical request replays original result | Same key with altered payload/type/time/status |
| Review | Authorized reviewer decides submitted observation | Unauthorized reviewer; self-review where prohibited; stale state |
| Concurrency | Two competing decisions serialize safely | Second decision observes conflict and cannot overwrite first |
| Audit | State change and audit commit atomically | Runtime role cannot mutate/delete protected audit records |
| Runtime isolation | API role has only required privileges | Anonymous/client role cannot execute privileged RPC or read protected rows |

The repository's `database/tests/verify_*.sh` scripts are source-contract checks (for example, grep assertions over migration/API text); they are useful regression guards but are not substitutes for running migrations and exercising transactions against a real PostgreSQL server.

All negative tests must assert that no unauthorized state change or partial audit write occurred.

## 8. Decisions still required before implementation

The following decisions are intentionally not inferred:

1. **Identity transition:** retain Supabase Auth temporarily while moving METRA operational data to PostgreSQL, or design independent authentication before any provider migration.
2. **Schema baseline authority:** identify the approved canonical METRA schema/migration chain, including the original foundational migrations and required seed data.
3. **Target PostgreSQL version/extensions:** confirm the exact version and permitted extensions on the Windows development host and NITC environment.
4. **Data migration scope:** define which operational records and audit history are in scope, with source/target reconciliation and rollback criteria.

Until these are approved and the baseline is complete, the safe deliverable is documentation and non-destructive tooling only. No production schema, migration, data import, identity rewrite, or NITC deployment is performed by this change.

## 9. Current completion boundary

- Native PostgreSQL local provisioning documentation and scripts exist on this feature branch.
- The current branch's CI success validates the workflow run recorded in the PR; it does not prove a real PostgreSQL installation, SQL runtime execution, API provider parity, or NITC readiness.
- No METRA application schema has been installed into the local PostgreSQL database by this work.
- No Supabase data has been exported or imported.
- No credentials or secrets are included.
- The pull request remains draft and unmerged.
