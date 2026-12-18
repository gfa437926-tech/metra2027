# METRA Flutter role catalogue and PostgreSQL permission parity audit — 2026-12-18

## Branches and files reviewed

- Flutter: `integration/flutter-local-postgresql-2026-12-16`
  - `flutter-app/lib/features/roles/role_workspace_catalog.dart`
  - `flutter-app/lib/features/roles/metra_workspace_access.dart`
  - `flutter-app/test/role_workspace_catalog_test.dart`
- PostgreSQL reference: `migration/remove-supabase-postgresql`
  - `database/seeds/001_role_catalogue.sql`
  - `database/local/002_core_baseline.sql`
  - `database/local/004_seed_role_permissions.sql`

Source review only; no code, permission seed, schema, account, or database was changed.
No tests were executed in this review.

## 1. Role catalogue parity

The canonical Flutter role catalogue contains exactly these eight role codes, and its
test asserts the same eight codes as the SQL role seed:

| Role code | Arabic label | Seeded role permissions in local allow-list |
|---|---|---|
| `observer` | الراصد | None |
| `station_head` | رئيس المحطة | `registrations.station.approve`, `users.station.view`, `users.station.manage` |
| `station_auditor` | مدقق المحطة | None |
| `chief_auditor` | المدقق الرئيسي العام | None |
| `network_director` | رئيس دائرة الشبكات | `stations.catalogue.review` |
| `statistics_director` | رئيس دائرة الإحصاء | None |
| `aftn_operator` | مسؤول دائرة AFTN | None |
| `system_admin` | مدير النظام | `registrations.system.approve`, `users.station.view`, `users.station.manage`, `authority.access.review`, `authority.access.revoke` |

The database role catalogue includes the eight role definitions. The permission seed
contains nine explicit role-to-permission pairs. It does not give any user a permission;
an approved, current individual grant is still required.

## 2. Observation permissions intentionally remain unavailable

Flutter role catalogue comments and tests explicitly document that no observation
permission is seeded. In particular:
- observer has no `observation.create`, `observation.edit_own_draft`, or
  `observation.submit`;
- station_head has no `observation.review` or
  `observation.return_for_correction`;
- station_auditor has no review/return permission;
- chief_auditor has no approve/return permission.

The local SQL seed independently states that observation role mappings are omitted
because no approved role-to-observation mapping exists in checked-in source.

This is a deliberate deny-by-default state, not a missing permission to fill by
guesswork. No observation role should be enabled until METRA approves a role ×
permission × scope matrix and the corresponding individual-grant lifecycle.

## 3. Flutter access gates and API permission codes

`MetraWorkspaceAccess` is a presentation gate built from the server-returned
`account/access-context`. It does not grant access; every API operation must still
authorize independently.

Current UI permission predicates include:
- observation create: `observation.create`;
- observation review UI: `observation.review`, `observation.approve`, or
  `observation.return_for_correction`;
- reports/analytics: `reports.view` or `analytics.view`;
- forecasting: `forecasting.view`;
- maintenance: `maintenance.manage` or `maintenance.report.create`;
- CLIMATOL: `climatol.run`;
- AI: `ai.analyze`;
- AFTN: `aftn.send` or `aftn.receive`.

None of these latter capability families is in the nine-pair local permission seed.
The local account access-context projection therefore returns no effective permission
for them until an approved role mapping and approved current grant exist.

There is a specific contract item to resolve before observation UI activation:
the UI's broad `observation.review` alias is not itself one of the canonical
decision endpoint's permission codes (`observation.approve` and
`observation.return_for_correction`). Keep the exact endpoint-specific permission
checks authoritative; do not add an alias as a substitute for the two explicit
decisions.

## 4. What the current role test proves — and what it does not

`role_workspace_catalog_test.dart` asserts:
- exact eight role codes;
- exact allow-list values for station_head, network_director and system_admin;
- no observation permissions for observer/station_auditor/chief_auditor;
- deny-by-default for statistics_director and aftn_operator.

It is a source-level Flutter unit test. It does not verify live PostgreSQL role rows,
approved individual grants, API endpoint outcomes, or the screens/routes exposed
after a real login. CI evidence must be obtained from a workflow run, not inferred
from the presence of the test file.

## 5. Required next gate

Create an authority-approved role/permission matrix with explicit dimensions:
role code, permission code, authority vs station scope, target resource, operation,
approval actor, grant/revoke actor, validity window, separation-of-duties rule,
and corresponding negative tests.

Then:
1. reconcile the approved matrix with the eight SQL role definitions and Flutter
   display catalogue;
2. add only reviewed role mappings to the local seed and equivalent production
   migrations after approval;
3. define the independent request/approval/revoke workflow for individual grants;
4. test every positive and negative path against disposable PostgreSQL and HTTP API;
5. test that Flutter visibility matches returned access-context without treating
   hidden UI as a security boundary.

Until that gate is complete, the safe state is that these roles may sign in only if
their account has valid credentials and active account state, but operational
capabilities remain unavailable unless a reviewed permission is actually granted.

## 6. Status

Documentation-only audit. No permissions were added, no SQL was run, no CI/test
success is claimed, and no APK was built.
