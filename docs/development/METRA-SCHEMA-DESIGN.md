# METRA 2027 — Core schema design (local baseline)

**Status:** Defined for **local Supabase / new empty databases only**.  
**Does not** authorize changes to legacy or production databases.

## Design method

The baseline is reverse-engineered from repository contracts only:

| Source | What it constrains |
|---|---|
| `database/migrations/003_station_permission_rpc.sql` | Join graph + column predicates for authorization |
| `supabase/migrations/20261103164003_*` | `metra_observations` + submit RPC |
| `StationDirectoryEndpoints` | Catalogue projection + `station_coordinates` embed |
| `AccessContextEndpoints` | `station_assignments` / `authority_memberships` shape |
| `database/seeds/001_role_catalogue.sql` | Role catalogue rows |

Missing foundational migrations (`001`/`002`) are replaced by this explicit design so a **new** local database can host the existing RPCs.

## Domain layers

```
Identity (Supabase Auth)
  auth.users(id)
      │
Account
  metra_account_states(user_id, account_state)
      │
Geography / org
  countries → meteorological_authorities → station_catalogue
                                          ↘ station_coordinates
Authorization
  metra_role_catalogue → metra_role_permissions
  authority_memberships, station_assignments, permission_grants
Operations
  metra_observations (+ audit events)  [existing supabase migrations]
```

## Authorization rules (fail closed)

`metra_user_has_station_permission` requires **all** of:

1. Account `active`
2. Station `approved` + `operational_status = active` + `is_demo = false`
3. Authority and country active; authority owns station in same country
4. Approved, time-valid **authority membership**
5. Approved, time-valid **station assignment** with active role
6. Role allows the permission (`metra_role_permissions`)
7. Explicit **permission_grant** approved, not revoked, time-valid

Grant alone or role alone is insufficient.

## Table summary

| Table | Purpose |
|---|---|
| `countries` | Country catalogue |
| `meteorological_authorities` | Owning authority per country |
| `station_catalogue` | Stations (classic / automatic / synoptic) |
| `station_coordinates` | Current coordinates (`valid_to IS NULL`) |
| `metra_account_states` | Account lifecycle (`active` / suspended / …) |
| `metra_role_catalogue` | Role definitions |
| `metra_role_permissions` | Role → permission allow-list |
| `authority_memberships` | User ↔ authority |
| `station_assignments` | User ↔ station (+ authority + role) |
| `permission_grants` | Explicit user permission grants |
| `metra_observations` | Defined in existing supabase migration |

## Identity

- Primary key of users remains `auth.users(id)` (Supabase Auth).
- API never trusts a client-supplied user id for authorization without JWT `sub`.
- Local baseline does **not** create a fake `auth.users` table; local `supabase start` provides Auth.

## Application order (local only)

1. `supabase start`
2. Baseline: `supabase/migrations/20261101000000_metra_core_baseline.sql`
3. Existing observation migrations (`20261103…`)
4. `database/migrations/003` … `029` (RPCs / workflows) when compatible
5. Optional local seed: `database/baseline/002_local_dev_seed.sql`

Stop on first error. Never point these files at legacy or cloud production.

## Explicit non-goals

- No data migration from legacy INSERT database
- No Render / NITC deployment in this design step
- No weakening of RLS or service-role boundaries
- Seven local mobile-only form types remain offline; no new observation_type values beyond daily/hourly/phenomenon without a separate contract
