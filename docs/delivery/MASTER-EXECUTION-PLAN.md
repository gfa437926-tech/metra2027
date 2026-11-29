# METRA 2027 — Master Execution Plan (live)

**Branch:** `fix/flutter-quality-gates-2026-11-23`  
**Baseline HEAD (CI green):** `0af2b36851806688c9586322dd9ae47637fd4f7c`  
**Client CI:** https://github.com/gfa437926-tech/metra2027/actions/runs/46318065474 (**success**)  
**CodeQL:** success on same SHA family

## Mandatory constraints

- Repo: `gfa437926-tech/metra2027` only; Flutter path `mobile/metra_mobile/`
- No `metra-old`, no DB schema/RLS/RPC/migrations without explicit approval
- No invented APIs; .NET is authority for authz/validation
- Fail-closed; no merge to `main` without approval

## Phase status

| Phase | Status |
|-------|--------|
| 0 Baseline / CI pin | **Done** for `0af2b36` |
| 1 Inventory & gaps | **In progress** (matrices in this folder) |
| 2 Flutter UX completion | Ongoing |
| 3 Workspaces / forms | Server types Integrated+Tested; local types local-only |
| Security hardening | Partial (tests + CodeQL; no homemade crypto) |
| CLIMATOL live engine | **Blocked** on approved job API |
| National GIS / heatmaps | **Blocked** on data services |
| Gov hosting | External |

## Next executable work (no approval needed)

1. Field-level catalogue validation UX (`fieldErrors`)
2. Draft/error consistency on observation screens
3. Expand security boundary tests without new endpoints
4. Keep CI green on every push
