# METRA 2027 — Master progress (honest)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Updated:** 2026-11-29 (CI evidence refreshed)  
**Source of truth:** the current branch HEAD on GitHub; do not pin a historical SHA in this rolling report.

| Domain | Status | Notes |
|--------|--------|-------|
| Flutter core flows | High / RC | Auth, fail-closed access, stations, obs, review, admin, authorities, local catalog |
| Contract alignment | Documented | create/submit clarified; accountState blocked |
| .NET API | Partial / high | Existing endpoints; no invented contracts this cycle |
| accountState | **Blocked** | Server returns unknown; client fail-closed |
| Local catalogue → server | Blocked | Needs approved API contracts |
| Testing | **PASS** | GitHub Actions run `46307787844`: Flutter analyze + 332 tests passed |
| CI | **PASS** | Run `46307787844` on `d7b76d1e27ee41cabdb6be195e1e25d17658a530`: Flutter analyze, 332 tests, Web release, generated Android runner, APK release, .NET build/tests, Angular build; artifacts uploaded |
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

**Verification evidence (2026-11-29):** GitHub Actions run `46307787844` completed all three jobs successfully on `d7b76d1e27ee41cabdb6be195e1e25d17658a530`. Flutter job completed analyze, 332 tests, Web release, generated Android runner, APK release, and artifact upload. Artifact `metra-ci-web-and-unsigned-android-apk-and-lockfile` is available until 2026-12-13. This evidence applies to the recorded SHA; a docs-only follow-up does not change the tested application source.
