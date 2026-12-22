# Local PostgreSQL observation archive read contract

## Scope

This read-only archive surface restores the station-scoped archive UI from the earlier METRA Flutter branch, but uses the current local PostgreSQL schema rather than the prior Supabase/PostgREST implementation.

It reads only rows already present in `public.metra_observations` with `status = 'approved'`. It does not create a new table, import legacy rows, modify observations, or change review decisions.

## API

- `GET /api/v1/stations/{stationId}/observation-archive`
  - Optional `fromUtc`, `toUtc`, `observationType`, `limit`, and opaque `cursor`.
  - Time range is UTC and half-open: `observed_at >= fromUtc` and `observed_at < toUtc`.
  - Supported types match the current local schema: `hourly`, `daily`, `phenomenon`.
  - Page size is limited to 100.
  - Stable descending keyset pagination uses `(observed_at, id)`.
- `GET /api/v1/stations/{stationId}/observation-archive/{observationId}`
  - Returns a single approved observation belonging to the selected station.

Both routes require the existing station-scoped `observation.review` permission before the archive reader executes. The authenticated subject is read from the verified JWT, never from request data. The same permission predicate is repeated inside the PostgreSQL data SELECT, so the station/permission predicate and row retrieval share one statement snapshot; the reader remains fail-closed if authorization is missing or revoked before that query.

## Data provenance

The response identifies the actual PostgreSQL source as `metra_local_postgresql` / `public.metra_observations`. `createdAtUtc` is the row creation timestamp, not an imported-at timestamp. The source record identifier is the real row UUID. The original JSONB payload is returned unchanged.

## Permission gate

The local SQL seed intentionally does not grant observation permissions to roles because no approved role-to-observation mapping is present in the checked-in source. Therefore the endpoint will return 403 for accounts without an independently approved `observation.review` grant. Do not add role mappings or user grants as part of this archive restoration without the required authorization decision.

## Explicit exclusions

- No Supabase endpoint, RPC, service-role key, or PostgREST connection is used by this archive reader.
- No legacy archive table or migration proposal is applied.
- Legacy imports and categories not represented by the current local schema (climate, soil, agricultural, fieldclimate) are not fabricated or exposed as available filters.
- No image/OCR/digitization result is generated or attached to an observation.
- The service is read-only and fails closed on database/configuration errors.
