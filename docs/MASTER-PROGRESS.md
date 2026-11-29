# METRA 2027 — Master progress (honest)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Updated:** 2026-11-29  

| Domain | Status | Notes |
|--------|--------|-------|
| Flutter core flows | High / RC | Auth, fail-closed access, stations, obs, review, admin, authorities, local catalog |
| Contract alignment | Documented | create/submit clarified; accountState blocked |
| .NET API | Partial / high | Existing endpoints; no invented climate job API |
| accountState | **Blocked** | Server returns unknown; client fail-closed |
| CLIMATOL | Partial | R worker + Flutter job builder; no live API/DB |
| Testing (agent shell) | Not run | No Flutter/R SDK in agent; run locally |
| CI | Unverified on tip | Check Actions for final SHA |
| NITC hosting | Docs only | Awaits formal access |

## Security / crypto (2026-11-29)

- Policy: `docs/security/CRYPTO-AND-DEPENDENCY-POLICY.md`
- Baseline: `docs/security/CRYPTOGRAPHIC-BASELINE.md`
- Homemade encryption rejected; platform AEAD + TLS only
- Full cyber “complete tested” not claimed without local test evidence + hosting

## Delivery stance

Ship as **release candidate for integration testing** against a configured API + Supabase project.  
Do **not** treat as national production go-live until blockers and hosting are resolved.
