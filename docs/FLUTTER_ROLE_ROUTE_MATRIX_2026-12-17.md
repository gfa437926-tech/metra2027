# METRA 2027 Flutter role-to-route matrix — 2026-12-17

Scope: canonical Flutter client at `flutter-app/`, branch `work/flutter-canonical-consolidation`. This is a source-level acceptance matrix, not a claim that every role is live in the deployment database.

## Authorization rules

- The authenticated session/account-state gate runs before protected workspace use.
- Station operations are shown only after selecting a station and successfully loading that station's server-derived capabilities.
- Missing, malformed, unavailable, or mismatched capability responses fail closed.
- The client does not infer permissions from a role label or grant permissions locally.
- Authority-access capabilities are evaluated separately against the selected authority and are not interchangeable with station capabilities.
- A role catalogue entry is descriptive navigation metadata; it is not proof of an effective server grant.

## Current route and capability matrix

| Flutter role code | Server role catalogue | Currently documented route/action | Permission evidence | Acceptance |
|---|---|---|---|---|
| `observer` | Yes | No operational station action; observation entry remains hidden | No effective observation create/submit mapping demonstrated | Blocked |
| `station_auditor` | Yes | No operational review action | No effective observation review/return mapping demonstrated | Blocked |
| `chief_auditor` | Yes | No final-approval route | No effective observation approval mapping demonstrated | Blocked |
| `network_director` | Yes | Station directory → station catalogue review | `stations.catalogue.review` | Partial; station capability route tested |
| `statistics_director` | Yes | No statistics/report workspace action | No active statistics permission/contract demonstrated | Blocked |
| `aftn_operator` | Yes | No AFTN operational route | No active AFTN permission/transport contract demonstrated | Blocked |
| `station_head` | Yes | Station directory → station registration review; station users/assignments; station audit log | `registrations.station.approve`, `users.station.view`, `users.station.manage` | Partial; station capability route tested |
| `observation_dept_head` | No | No operational route | Client catalogue alias only | Blocked |
| `communications_head` | No | No operational route | Client catalogue alias only | Blocked |
| `networks_head` | No | No operational route; label is distinct from `network_director` | Client catalogue alias only | Blocked |
| `system_admin` | Yes | Station directory → system-stage registration review; scoped station users/assignments and audit; separate authority-access workspace | `registrations.system.approve`, `users.station.view`, `users.station.manage`; authority access separately requires `authority.access.review` / `authority.access.revoke` | Partial; station route tested; authority scope requires separate live verification |
| `forecaster` | No | Read-only station catalogue/comparison screen is a shared product view, not a role grant | No role-specific permission contract | Not a role-authorized workspace |
| `aftn_recipient` | No | No operational route | Client catalogue alias only | Blocked |
| `climatol_officer` | No | No operational Climatol route | Client catalogue alias only | Blocked |
| `register_uploader` | No | No operational record/image upload route | Client catalogue alias only | Blocked |
| `electronic_auditor` | No | No electronic-audit route | Client catalogue alias only | Blocked |
| `audit_approver` | No | No audit-decision route | Client catalogue alias only | Blocked |
| `ai_analyst` | No | No operational AI analysis route | Client catalogue alias only | Blocked |
| `model_manager` | No | No model-management route | Client catalogue alias only | Blocked |
| `model_approver` | No | No model-release approval route | Client catalogue alias only | Blocked |
| `aftn_sender` | No | No operational AFTN send route | Client catalogue alias only | Blocked |

## What is actually tested

- Empty effective station capabilities hide station actions.
- A network-director-like server response exposes only station catalogue review.
- Station capability service failure (503) hides protected actions.
- Station-head-like server response exposes station-stage registration review and station-scoped user/assignment/audit actions only.
- System-admin-like server response exposes system-stage registration review and station-scoped user/assignment/audit actions only.
- Station and authority capability payloads are rejected if the returned scope identifier does not match the requested identifier.
- Capability values must be booleans; unknown permission keys do not grant access.
- The role catalogue asserts unique role codes and unique Arabic titles.

The Client CI run for the station-head/system-admin route tests is [49926601862](https://github.com/gfa437926-tech/metra2027/actions/runs/49926601862), and completed successfully:
- `flutter pub get`: passed.
- `flutter analyze`: passed with `No issues found`.
- `flutter test`: **118 tests passed**.
- Android NDK preparation: passed.
- Android debug APK build: passed.
- Artifact upload: passed.
- Angular job: skipped intentionally.

The uploaded Flutter debug artifact is GitHub artifact `17058692850`, ZIP size 81,134,267 bytes, artifact digest `sha256:ec7363ee3afd44978be18dfd51f285984ac3b82ab31fd1f04856624330ea49d1`. The extracted `app-debug.apk` is 162,050,340 bytes with SHA-256 `1df21ebb51c2e0070d6ceecece406f59833991527cd1a634568429f238d34e87`. This is a Debug configuration-shell, not a signed production Release and not proof of a device/live-login test. The APK was built from test commit `def8505fe022a112fa031a6d741f5c9d5b36b9f4`; subsequent branch changes are documentation-only.

## Remaining acceptance gaps

1. Full login-to-logout end-to-end test for each of the eight server-seeded roles, with actual user identity, active account state, approved membership/assignment, time-valid individual grant, and station/authority scope.
2. Positive and negative API calls for every action, including expired/revoked grants, wrong station, wrong authority, missing assignment, unauthorized status transitions and idempotent retries.
3. Durable observation lifecycle verification against an isolated database: create/draft, submit, queue/read, approve/return, resubmit, audit event and rollback.
4. Full contract parity for every Flutter API method against backend routes, request DTOs, response DTOs and status/error mapping.
5. Live target database inventory and migration reconciliation. The connected active Supabase project named `INSERT` is not confirmed as the intended METRA2027 target; its previously observed RLS findings remain scoped to that project only.
6. Device installation and authenticated smoke tests on the final signed Android Release build.

## Database and deployment boundary

The repository contains the numbered `database/migrations/003..029` stream and a separate `supabase/migrations/` stream. The previously inspected active connected Supabase project recorded only legacy fieldclimate/classic-view migrations and did not establish deployment of the current role/authority schema.

The current `.github/workflows/backend-ci.yml` has two distinct limits:
- Its disposable PostgreSQL job bootstraps an operations test schema and applies five named `supabase/migrations/20261107030000...` through `20261108020000...` operations migrations, then checks operations-role grants and station isolation.
- Its backend build job runs shell/static SQL-contract checks for the numbered role/authority migration family, .NET build/tests, and container liveness/readiness. It does **not** apply all `database/migrations/003..029` to a disposable database as an integrated schema test.

The numbered role/authority migration stream is separate from the Supabase CLI migration stream. Thus neither the current CI job nor a green API build proves that the intended hosted database contains every METRA2027 role table, permission row, RPC, grant, RLS policy or operational record. A full migration bootstrap/upgrade test against a disposable baseline schema and a separately verified live-target inventory remain required.

No production migration, table, RLS policy, RPC, grant, row, or database secret was changed during this audit. No branch merge was performed.
