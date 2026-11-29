# Baseline audit — 2026-11-29

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**HEAD at audit:** `d9dfd1f9e324e1396275d2613e24e16ecd84ccd8`

## CI (SHA-matched)

| SHA | Client CI | CodeQL |
|-----|-----------|--------|
| `0af2b36` | **success** | success |
| `d9dfd1f` (tip) | **must re-check** before treating as stable | must re-check |

Tip is **NOT** accepted as stable until Client CI + CodeQL conclude success on the tip SHA.

## Proven integrated (server-backed)

- Login/session (Supabase + secure storage)
- Access context (fail-closed when `accountState != active`)
- Stations directory
- Hourly / daily / phenomenon validate+submit (+ fieldErrors + draft retain)
- Review queue + approve/return
- Admin registration/user paths present
- Authorities API client paths present

## Local-only (not server integrated)

- Seven catalogue forms: local validate + device store; **BLOCKED** without approved write API

## Partial / shell

- CLIMATOL UI + offline R package; live jobs **BLOCKED**
- Reports / ops / archive-AI shells: honest offline labels
- Heatmaps / national GIS: **NOT STARTED** operational data

## Hard blockers (need owner)

1. accountState source of truth
2. Catalogue write APIs + any DB change
3. CLIMATOL job API + worker host
4. NITC hosting / secrets / merge to main

## Security (evidence)

- HTTPS-only API base; JWT on operational routes; CodeQL on branch; no homemade crypto
- **NOT** claimed: pen-test complete, zero dependencies, absolute encryption strength
