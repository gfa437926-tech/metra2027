# METRA 2027 — Delivery status (remote-completable work)

**Branch:** `feature/local-postgresql-development`  
**As of CI run:** https://github.com/gfa437926-tech/metra2027/actions/runs/47588777925  
**HEAD (docs may lag one commit):** see branch tip

## CI evidence (no local machine required)

| Job | Result |
|---|---|
| .NET API build and tests | **success** |
| Angular build | **success** |
| Flutter iOS unsigned build | **success** |
| Flutter analyze | **success** |
| Flutter unit tests + APK | tracked on same workflow run |

## Completion percentages (honest)

Weighted against the approved field product: Flutter + API + local DB path (not Angular, not production publish).

| Area | % | Notes |
|---|---:|---|
| Flutter app code (screens, session, stations, drafts, core forms, RTL) | 88 | Analyze + iOS build green; tests/APK on CI |
| Backend API contracts (authz, submit, decision, registration, stations) | 95 | Full unit/integration suite green |
| Local Supabase URL policy (loopback HTTP) | 100 | All services + unit tests |
| DB baseline schema + seed + docs | 85 | Migrations/seed/runbook in repo; live apply needs workstation |
| End-to-end live loop (Flutter → API → Postgres) | 0 | Cannot be proven without `supabase start` on a machine |
| Production publish / PR merge to main | 0 | Explicitly out of scope without approval |

**Overall remote-completable product path: ~82–85%.**  
**Overall including live local E2E: ~75–80% until you run the runbook once.**

## What is done in the repository

- Observation submit/decision contracts restored (400/422/409/Fail Closed body checks)
- Loopback HTTP allowed only for `127.0.0.1` / `localhost` Supabase CLI
- Registration, review, station assignment, authority access wired for same policy
- Flutter catalogs restored; server bounds tests present
- `docs/development/LOCAL-INTEGRATED-RUNBOOK.md` for workstation bring-up
- `docs/development/METRA-SCHEMA-DESIGN.md` and baseline SQL under `supabase/migrations` + `database/baseline`

## What only the workstation can finish

1. `supabase start` + `supabase db reset`
2. Bind Auth user to account/station/grants (SQL in runbook)
3. Run API with local keys + Flutter with dart-defines
4. Submit hourly/daily/phenomenon and confirm rows in `metra_observations`

## Explicit non-goals until you approve

- Merge PR #56
- Production / NITC / cloud deploy
- Render
- Schema changes on any non-local database
- New observation types beyond server-approved daily/hourly/phenomenon
