# Historical archive security review — PR #35 (2026-11-15)

**Status:** historical design note retained for context. It describes an earlier hosted/Supabase archive proposal and is not the current local PostgreSQL implementation contract.

The current METRA branch restores a station-scoped archive reader directly over the existing PostgreSQL `public.metra_observations` table. It reads only approved rows and requires the existing station-scoped `observation.review` permission. It does not use the Supabase RPC proposals referenced in the older PR #35 work.

## Historical security concerns to preserve

1. Archive reads must be bound to the exact station identifier; a permission for one station must not imply access to another station under the same authority.
2. Authorization and data retrieval must not be separated by a broad, reusable query path that permits a time-of-check/time-of-use gap.
3. Runtime credentials must remain least-privilege and server-side.
4. Any new archive schema, grant or read function requires independent approval and isolated security tests before deployment.

The former PR #35 blockers and SQL proposals remain historical evidence only. They are not instructions to apply those migrations or enable those hosted RPCs.
