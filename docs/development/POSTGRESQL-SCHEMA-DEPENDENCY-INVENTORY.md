# PostgreSQL schema and migration dependency inventory

**Branch:** `feature/local-postgresql-development`  
**Scope:** read-only inventory of the checked-in SQL migration files. This document does not authorize applying migrations, creating a schema, moving data, or changing identity/authentication.

## Executive finding

The local PostgreSQL provisioning script creates only an empty database and a restricted login. It does **not** create a runnable METRA database.

The checked-in migration material is not currently a self-contained, ordered PostgreSQL bootstrap for an empty database:

- `database/migrations/` contains a numbered series beginning at 003 and continuing through 029 in the inspected branch listing. The folder listing does not provide a complete clean-install baseline for the tables and functions those migrations alter or query.
- `database/README.md` explicitly describes these database assets as seed assets for the new METRA 2027 Supabase project; the only listed seed is the role catalogue. It does not document a PostgreSQL-native bootstrap sequence.
- `supabase/migrations/` contains the operational observation submission/review migrations, which assume Supabase roles, Supabase Auth's `auth.users`, and pre-existing METRA catalogue/authorization objects.
- Several functions and constraints depend on objects created or maintained elsewhere, including `private` schema routines, role/permission catalogues, account state, authority memberships, station assignments, registration workflows, audit tables, and station/country/authority catalogues.

Therefore, do not run the currently visible migration files in isolation against the newly provisioned local database. A complete, reviewed baseline and an explicit identity design are prerequisites.

## Inventory by capability

| Capability | Checked-in migration evidence | Dependencies / portability notes |
|---|---|---|
| Station-scoped permission evaluation | `003_station_permission_rpc.sql`, later replacement in `020_authority_membership_and_permission_grant_lifecycle.sql` | Requires account states, station catalogue, authority/country catalogue, memberships, assignments, role catalogue, role permissions, permission grants. |
| Station and registration review | `004`–`009`, `016`–`019`, `023`, `025` | Depends on registration request tables, station catalogue, authority and account checks, review functions, audit logging, and private-schema functions. |
| Read models / directory | `008`, `010`, `014`, `026`–`029` | Depends on underlying station, authority, membership, assignment, permission, and audit data. Must preserve existing server authorization boundaries. |
| Station assignment lifecycle | `012_station_assignment_workflow.sql`, `013_station_assignment_revocation.sql` | Uses `metra_user_has_station_permission`, active account/membership checks, station audit log, role catalogue and assignment tables; relies on transaction locks and exclusion-conflict handling. |
| Authority membership and permission grants | `015`, `020`–`025` | Uses authority-scoped permission checks, `auth.users` foreign keys, validity windows, audit events, row locks, and range exclusion constraints. |
| Operational observation create/submit | `20261103164003_create_operational_observation_submission.sql` | Creates `metra_observations` and append-only audit events; foreign keys reference `public.station_catalogue` and `auth.users`; calls `metra_user_has_station_permission`. |
| Observation review | `20261103215400_observation_review_decision.sql`, hardened by `20261103220500_harden_observation_decision_null_validation.sql` | Uses `FOR UPDATE`, server-side permission checks, status transition validation, and audit insertion. |
| Client access denial | `20261103164045_deny_client_access_to_operational_observations.sql` plus RLS statements in the create migration | Uses Supabase roles (`anon`, `authenticated`, `service_role`, `metra_api_runtime`) and Supabase RLS conventions. Not a drop-in PostgreSQL role model. |

## Specific portability blockers

1. **Identity foreign keys:** multiple migration objects reference `auth.users(id)`. PostgreSQL by itself does not provide this schema or its lifecycle. Do not create a fake `auth.users` table or trust a user ID supplied by the Flutter client.
2. **Supabase database roles and RLS:** migrations refer to `anon`, `authenticated`, `service_role`, and `metra_api_runtime`, and use Supabase RLS policies/grants. A PostgreSQL deployment needs an explicitly designed role model and equivalent server-only access controls.
3. **Foundational METRA objects:** the visible migrations alter or query tables/functions that are not created in this inventory, including station/authority/country catalogues, account state, registration requests, membership/assignment/permission tables, audit tables, and private routines.
4. **Extensions and specialized constraints:** authority permission validity uses range types and GiST exclusion constraints. The target PostgreSQL baseline must explicitly verify the required extension/operator-class support (including equality operator classes for UUID/text range exclusions) and version compatibility before applying anything.
5. **Transactional behavior:** review and access lifecycle functions rely on row-level locks, guarded state transitions, and audit writes in the same transaction. These semantics must be preserved, not approximated in application code.
6. **Function security:** several routines are `SECURITY DEFINER`; their ownership, fixed `search_path`, execute grants, and access to private schemas must be re-designed and audited for the target role model.

## Required next engineering sequence

1. Obtain or reconstruct the authoritative, complete METRA schema baseline and its intended migration order. Verify all referenced tables, sequences, types, extensions, functions, triggers, policies, and grants.
2. Decide the identity boundary explicitly:
   - temporary Supabase Auth validation with PostgreSQL as the operational data store; or
   - a separately designed METRA identity provider and user lifecycle.
   
   Neither option is implemented by this inventory. The choice affects user IDs, token issuer/audience/JWKS validation, foreign keys, account lifecycle, and migration strategy.
3. Create a provider-neutral backend persistence boundary only after the identity and schema contracts are approved. Keep the existing API contracts stable unless a separately reviewed change is required.
4. Port migrations deliberately: remove Supabase-only assumptions only where an equivalent PostgreSQL security boundary is implemented and tested. Do not bulk-copy migration files and call that a port.
5. Add disposable PostgreSQL integration tests for clean bootstrap, upgrade path, rollback, account/station isolation, permission denial, idempotent submit/retry, review race, concurrent assignment/revocation, and append-only audit.
6. Run the full backend and Flutter quality gates; then perform a real local Windows PostgreSQL smoke test and a separate NITC staging test before declaring release readiness.

## Current verified boundary

- The branch's local setup script provisions a database and restricted app role only.
- The API remains wired to Supabase-specific persistence and Supabase Auth JWT validation according to the current migration assessment.
- No METRA schema bootstrap, identity migration, data import, PostgreSQL provider integration, or NITC deployment is claimed by this document.
- No database was modified by this inventory.
