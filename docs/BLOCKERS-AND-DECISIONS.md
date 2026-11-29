# Blockers and decisions needed

## BLOCKER-1 — accountState always `unknown`

- **Where:** `SupabaseAccessContextService.BuildAsync` returns `"unknown"`.
- **Impact:** Mobile withholds all operational destinations (observations, admin, authorities).
- **Forbidden without approval:** inventing RPC, table, or endpoint; defaulting to `active`.
- **Needed from owner:** approved source of account lifecycle state + permission to read it in AccessContext.

## DECISION-1 — HTTP submit vs domain `observation.submit`

- **Today:** POST submit requires `observation.create` only.
- **Domain policy:** Create ≠ Submit; Submit requires ownership.
- **Needed:** product decision whether HTTP should require `observation.submit` (and/or ownership) for production grants.

## BLOCKER-2 — Seven local catalogue forms

- Server write path requires approved contracts (`docs/api-contracts/`).
- UI remains local-only with explicit pending-contract messaging.

## BLOCKER-3 — Government hosting

- DB engine, IdP, TLS, sizing confirmation from NITC.
- No production deploy without formal access.
