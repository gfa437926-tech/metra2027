# METRA 2027 — Gap matrix (branch `fix/flutter-quality-gates-2026-11-23`)

**Verified HEAD at analysis:** `3eacb5c1f20e6e4e8012e8ea6753236abb04ef1c`

## CI / CodeQL on HEAD `3eacb5c`

| Workflow | Result | Evidence |
|----------|--------|----------|
| CodeQL | **success** | https://github.com/gfa437926-tech/metra2027/actions/runs/46315846880 |
| Client CI overall | **failure** | https://github.com/gfa437926-tech/metra2027/actions/runs/46315846868 |
| Client CI — .NET API build and tests | **success** | same run |
| Client CI — Angular build | **success** | same run |
| Client CI — Flutter analyze | **success** | same run |
| Client CI — Flutter test | **failure** (338 passed, 1 failed) | `metra_workspaces_test` CLIMATOL banner title |

## Flutter feature matrix

| Area | Status | Notes |
|------|--------|-------|
| Login / session | Done | Supabase + secure storage (native) |
| Access / permissions | Done (fail-closed) | Blocked if `accountState != active` |
| Stations directory + map | Done | flutter_map markers |
| Hourly / daily / phenomenon | Done | Server submit paths |
| Seven local catalogue forms | Local only | No server contract |
| Review / approve / return | Done | API-backed |
| Admin / registration / audit | Done | API-backed |
| Authorities | Done | API-backed |
| Notifications (local) | Partial | Session-local; no server push feed |
| Settings | Done | |
| Reports / ops / records-AI | Shell only | Honest disabled actions |
| CLIMATOL UI | Job builder | Run disabled until API |
| Heatmaps / national GIS | Not started | No data service |
| Forecast live feeds | Not connected | Honest empty |

## Backend

| Area | Status |
|------|--------|
| Observation submit/validate/review | Implemented + tests green in CI |
| Stations directory | Implemented + tests |
| Users / assignment / registration | Implemented + tests |
| Climate homogenization jobs API | **Not implemented** (proposal only) |
| DB migrations this cycle | **Forbidden without approval** |

## Security

| Control | State |
|---------|--------|
| CodeQL on tip | Pass |
| Homemade crypto | Forbidden by policy |
| Secure storage (Android/iOS) | flutter_secure_storage |
| Server authz tests | Metra.Api.Tests |
| KMS/HSM production | Hosting-dependent — not claimed |
| Full pen-test | Not claimed |

## External mobile dependencies

material_ui, http, supabase_flutter, flutter_secure_storage, flutter_map, latlong2, shared_preferences (+ Flutter SDK).

## Owner blockers

1. accountState source
2. Climate job API + export mapping (+ optional DB)
3. NITC hosting / IdP / TLS
4. create vs submit HTTP product decision
