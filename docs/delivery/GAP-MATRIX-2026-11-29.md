# METRA 2027 — Gap matrix (branch `fix/flutter-quality-gates-2026-11-23`)

**Verified branch HEAD:** `f0bab320bc0e63fa3c7ac17b59eb6788e27587f8`  
**Verification date:** 2026-11-30

## CI / CodeQL on HEAD `f0bab32`

| Workflow / job | Result | Evidence |
|---|---|---|
| CodeQL — C#, JavaScript/TypeScript, GitHub Actions | **success** | https://github.com/gfa437926-tech/metra2027/actions/runs/46316381425 |
| Client CI — .NET API build and tests | **success** | https://github.com/gfa437926-tech/metra2027/actions/runs/46316381424 |
| Client CI — Angular build | **success** | same run |
| Client CI — Flutter analyze and test | **in progress at last check** | same run |
| Client CI — Flutter iOS unsigned validation | **in progress at last check** | same run |

The preceding Client CI on `3eacb5c` failed because one CLIMATOL widget assertion expected the offline-engine title. Commit `f0bab32` restores the title and updates the widget test. The fix is committed; its Flutter test result must not be called green until the run above completes.

## Flutter feature matrix

| Area | Status | Notes |
|---|---|---|
| Login / session | Implemented | Supabase + native secure storage; deployment configuration still required |
| Access / permissions | Implemented, fail-closed | Operational access remains blocked unless server account state is active |
| Stations directory + map | Implemented baseline | Station list/map markers; not a national GIS/heatmap platform |
| Hourly / daily / phenomenon | Implemented | Server submission paths; integration depends on configured API |
| Seven local catalogue forms | Local only | No approved server contract; do not imply server persistence |
| Review / approve / return | Implemented | API-backed flows and tests |
| Admin / registration / audit | Implemented baseline | API-backed flows; production identity and roles require deployment verification |
| Authorities | Implemented baseline | API-backed |
| Notifications | Partial | Local/session preferences; no verified server push feed |
| Settings | Implemented baseline | Production configuration still required |
| Reports / operations / records-AI | Shell / disabled actions | No verified service contracts for live processing |
| CLIMATOL UI | Job builder / offline state | Run remains disabled until approved API and isolated R-worker integration exist |
| Heatmaps / national GIS | Not implemented | Requires authoritative spatial/time-series data and service |
| Forecast live feeds | Not connected | No verified live data provider integration |

## Backend

| Area | Status |
|---|---|
| Observation submit / validate / review | Implemented baseline; .NET build and tests passed in CI on this SHA |
| Stations directory | Implemented baseline; deployment integration not established by CI alone |
| Users / assignment / registration | Implemented baseline; identity-provider configuration remains external |
| Climate homogenization jobs API | **Not implemented**; proposal/design only |
| Reports / operations / AI archive services | **Not implemented as live services** without approved contracts |
| Database migrations in this workstream | **Not performed; approval required before any schema/RLS/RPC/migration change** |

## Security

| Control | State |
|---|---|
| CodeQL on `f0bab32` | Pass |
| Native secure storage | Uses platform-backed secure-storage package; device-level integration still needs release-device verification |
| Web session persistence | Sensitive session persistence intentionally disabled pending approved secure web design |
| Operational authorization | Fail-closed application checks; verify against deployed identity and API configuration |
| Cryptographic implementation | No homemade cryptography; policy forbids custom algorithms |
| KMS/HSM, production key custody and rotation | Hosting-dependent; not verified |
| Full independent penetration test | Not performed / not claimed |
| Production signing and release validation | Not established by unsigned CI build |

## External mobile dependencies

Current direct dependency inventory recorded during this review: `material_ui`, `http`, `supabase_flutter`, `flutter_secure_storage`, `flutter_map`, `latlong2`, `shared_preferences` (+ Flutter SDK). This is not a claim of zero third-party dependencies. Keep the lockfile enforced and review dependency provenance, licenses and advisories.

## Owner / deployment blockers

1. Confirm the authoritative server source and lifecycle for `accountState`; do not weaken fail-closed behavior to bypass `unknown`.
2. Approve the CLIMATOL job API contract, worker isolation, job lifecycle, result/export mapping and any required persistence changes before implementation.
3. Provide approved hosting / identity-provider / TLS / KMS-HSM deployment decisions and evidence.
4. Confirm the create-versus-submit HTTP product contract before changing API semantics.
5. Approve contracts and data sources for reports, operational devices, AI archive, forecasts and national GIS/heatmaps.

## Delivery statement

This branch is **not a 100% complete national operational platform** and is not certified for government production. CI validates selected builds, static analysis and automated tests; it does not prove production deployment, full end-to-end operation, cryptographic certification or penetration-test completion. Do not merge to `main` or change database contracts without owner approval.
