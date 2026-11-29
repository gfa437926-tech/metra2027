# METRA 2027 — Master progress (honest)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Updated:** 2026-11-29  
**Source of truth:** the current branch HEAD on GitHub; do not pin a historical SHA in this rolling report.

| Domain | Status | Notes |
|--------|--------|-------|
| Flutter core flows | High / RC | Auth, fail-closed access, stations, obs, review, admin, authorities, local catalog |
| Contract alignment | Documented | create/submit clarified; accountState blocked |
| .NET API | Partial / high | Existing endpoints; no invented contracts this cycle |
| accountState | **Blocked** | Server returns unknown; client fail-closed |
| Local catalogue → server | Blocked | Needs approved API contracts |
| Testing | GitHub Actions | Flutter analysis failed on `80a197c`; fixes committed afterward; verify the newest run before marking green |
| CI | Active | `client-ci.yml` runs Flutter analyze, tests, Web build, and Android APK build; latest SHA must pass all jobs |
| NITC hosting | Docs only | Awaits formal access |

## Delivery stance

Ship as **release candidate for integration testing** against a configured API + Supabase project.  
Do **not** treat as national production go-live until BLOCKER-1 and hosting are resolved.


## Repository-side quality work (2026-11-29)

- Added the missing registration API client methods against the existing .NET routes:
  `GET /api/v1/registration-roles`, `GET /api/v1/account/registration-status`, and `POST /api/v1/registration-requests`.
- Corrected the notification UI to read the model's existing `read` property.
- Repaired the malformed draft-count interpolation in the observation workspace.
- Removed three analyzer-reported unused imports.
- Extended Client CI to build both Flutter Web and an unconfigured Android release APK after analyze and tests. The APK is a build-validation artifact, not a production-configured release.
- These changes do not alter database schema, RPCs, server authorization, or the blocked account-state behavior.

**Verification rule:** do not mark Flutter green until the latest run on the current branch tip completes analyze, tests, Web build, and APK build successfully.
