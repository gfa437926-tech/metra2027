# METRA PostgreSQL migration assessment

## Current verified architecture

The ASP.NET API is not provider-neutral today:

- `Program.cs` registers concrete `Supabase*Service` implementations.
- Those services call Supabase PostgREST RPC endpoints over HTTP and require
  `Supabase:Url` plus the server-only `Supabase:ServiceRoleKey`.
- JWT authentication validates Supabase Auth tokens and uses the Supabase Auth
  issuer/JWKS configuration.
- Operational observation migrations reference `auth.users` and
  `public.station_catalogue`; they are not a standalone PostgreSQL schema.
- Authorization SQL depends on METRA account, station, authority, country,
  membership, assignment, role, role-permission, and permission-grant tables.
- Several workflows rely on PostgreSQL-specific atomic RPC behavior, row locks,
  append-only audit events, unique/exclusion constraints, and server-only
  execution privileges.

## What the native local setup provides

The Windows setup provisions only:
- PostgreSQL 17 service on loopback.
- Empty database `metra_local`.
- Non-superuser login `metra_local_app`.

It intentionally creates no business tables and imports no production or
legacy data. The API remains on its existing provider until a complete
PostgreSQL implementation passes parity tests.

## Required design decisions before data-layer implementation

### 1. Identity and authentication

The current database migrations reference `auth.users`, and the API trusts
Supabase Auth JWTs. A plain PostgreSQL installation does not provide either
Supabase Auth or its `auth.users` table.

Choose one explicit model before schema work:
- Keep Supabase Auth as the external identity provider while METRA operational
  data moves to local PostgreSQL. The API must map verified JWT subjects to
  local user records safely and remain unavailable if identity verification
  cannot be completed.
- Replace Supabase Auth with a separately designed local identity provider and
  account lifecycle. This is a larger security-sensitive change and requires
  explicit password/session/token, recovery, MFA, revocation, and audit design.

Do not create a fake `auth.users` table or accept client-supplied user IDs as a
shortcut.

### 2. Schema baseline and ownership

Before producing PostgreSQL migrations, identify and approve the complete
baseline DDL for stations, countries, authorities, accounts, roles, role
permissions, memberships, station assignments, permission grants, registration
requests, audit tables, and observation workflows. Existing migration fragments
are not sufficient to bootstrap an empty PostgreSQL database by themselves.

### 3. Authorization and transaction parity

The PostgreSQL implementation must preserve:
- fail-closed active-account and station/authority scope checks;
- distinct create, submit, review, and assignment permissions;
- idempotency keys scoped to the correct account/station/request identity;
- atomic observation plus audit writes;
- row-lock and stale-state conflict behavior for review decisions;
- append-only audit semantics and least-privilege DB roles;
- concurrent retry, account-switch, and station-switch behavior.

### 4. API provider boundary

Introduce explicit repository interfaces and PostgreSQL implementations behind
the existing endpoint contracts. Do not replace the current Supabase services
until PostgreSQL implementations pass the same contract and security tests.
A deliberate environment/provider switch must fail closed if the selected
provider is incomplete or misconfigured.

### 5. Verification gates

Required before declaring local PostgreSQL operational:
1. Bootstrap a disposable PostgreSQL database from approved migrations.
2. Run backend build and all existing tests.
3. Add PostgreSQL integration tests for identity mapping, cross-account and
   cross-station denial, role/permission revocation, draft/submit idempotency,
   concurrent duplicate requests, review races, and audit immutability.
4. Run the Windows setup and verification scripts against PostgreSQL 17.
5. Run Angular and Flutter end-to-end flows against the local HTTPS API.
6. Verify backup/restore and document recovery.
7. Keep production hosting and release separate from local development.

## Current status

The local PostgreSQL installer guide, provisioning script, and verification
query are committed on the feature branch. This assessment is documentation
only. No application schema, migration, API provider switch, or data movement
has been performed. The draft pull request is not merged.
