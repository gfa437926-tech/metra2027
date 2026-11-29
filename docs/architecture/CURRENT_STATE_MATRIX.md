# METRA 2027 — Current State Matrix (evidence-based)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**HEAD at audit:** see latest commit on branch  
**Audit date:** 2026-11-29  
**Scope:** Code and contracts that exist in the repository only. No invented capabilities.

Classification legend:
- **Verified:** implemented and covered by tests or clear contract alignment
- **Partial:** implemented path exists; gaps or limited verification
- **UI-only / local:** client-side only; no server write path
- **Needs API:** requires approved contract before implementation
- **Needs hosting:** blocked on production environment / secrets / network
- **Needs approval:** architectural or DB change requires explicit owner approval

## Flutter (`mobile/metra_mobile`)

| Component | Classification | Evidence / notes |
|-----------|----------------|------------------|
| Auth (Supabase session, secure storage) | Partial → Verified path | `metra_auth.dart`, secure storage; needs live env to fully verify |
| Access context (fail-closed, active only) | Verified (client) | `MetraAccessContext`, tests; server is source of truth |
| Station directory + map + mineOnly | Partial | API client + UI present; live catalogue depends on API |
| Hourly / daily / phenomenon validate+submit | Partial | Client + .NET validators/endpoints exist |
| Review queue (approve / return) | Partial | Client + ObservationQueue endpoints |
| Station administration | Partial | Users, registration, assignments, audit endpoints + UI |
| Authorities access review | Partial | Flutter screen + `AuthorityAccessEndpoints` |
| Account hub / registration request | Partial | Registration submission endpoints + UI |
| Settings / notifications (local) | Partial / local | Local stores account-scoped |
| 7 local catalogue forms | UI-only / local | Explicit pending-contract UX; no server submit |
| Placeholder workspaces (CLIMATOL, reports, AI, ops) | UI-only | Unavailable messaging; no fake success |
| Workspace period validation | Verified (unit) | Inclusive 5-year limit + tests (recent commits) |
| RTL / Arabic UX | Partial | Directionality used; not full a11y audit |

## .NET (`backend/Metra.Api`)

| Component | Classification | Evidence / notes |
|-----------|----------------|------------------|
| JWT auth (Supabase authority) | Partial | Program.cs FallbackPolicy RequireAuthenticatedUser |
| Station authorization service | Partial | Tests under Security/ |
| Access context service | Partial | SupabaseAccessContextService + endpoint |
| Observation validate (hourly/daily/phenomenon) | Partial | Domain validators + endpoints + tests |
| Observation submit + workflow | Partial | Submission endpoints + ObservationWorkflow tests |
| Review queue / decision | Partial | ObservationQueueEndpoints |
| Station directory | Partial | StationDirectoryEndpoints |
| Station users / assignments / audit | Partial | Feature endpoints present |
| Registration submit / review | Partial | Endpoints present |
| Authority access | Partial | AuthorityAccessEndpoints |
| Health / ready | Needs verification | Confirm on deployed env |
| Rate limiting / full audit trail export | Needs API / hosting | Not claimed complete |

## Cross-cutting

| Area | Classification | Notes |
|------|----------------|-------|
| CI workflows | Partial | `.github/workflows` present (backend-ci, client-ci, publish-api-container, flutter-web-release) — status on latest SHA not asserted here |
| Secrets in repo | Verified constraint | Must remain absent; use env / vault at host |
| DB schema / RLS / migrations | Needs approval | No changes without explicit owner approval |
| 7-forms server persistence | Needs API + approval | Contracts drafted under `docs/api-contracts/`; not implemented as production write path |
| GIS / heatmaps / national layers | Needs API + hosting | Client map tiles for stations only today |
| Automated station ingestion | Needs API + hosting | Architecture TBD with NITC constraints |
| Government hosting (NITC) | Needs hosting | See `docs/infrastructure/HOSTING_REQUIREMENTS_NITC.md` |

## Honest completion (contract-bound mobile + existing API)

Approximate **operational mobile + existing API surface: high for core flows**, not 100% product-complete until:
1. CI green on current SHA verified in Actions
2. Device/staging smoke tests recorded
3. Approved contracts for remaining modules (7 forms, feeds, CLIMATOL, GIS advanced)
4. Production hosting + secrets + DNS/TLS under NITC
