# Proposed CLIMATOL Job API (not implemented)

**Status:** Proposal only — **no** database migrations, RPCs, or live endpoints in this change set.  
**Owner approval required** before schema or route implementation.

## Goals

- Authorize job create/cancel/read on the server.
- Export immutable Climatol `.dat` / `.est` pairs from METRA observations.
- Dispatch to isolated R worker (`services/climate-analytics-r`).
- Store job status, artifact inventory, and review decisions without overwriting originals.

## Suggested routes (draft)

| Method | Path | Purpose |
|--------|------|--------|
| POST | `/api/v1/stations/{stationId}/climate/homogenization-jobs` | Create job |
| GET | `/api/v1/stations/{stationId}/climate/homogenization-jobs` | List jobs for station |
| GET | `/api/v1/climate/homogenization-jobs/{jobId}` | Job status + metadata |
| POST | `/api/v1/climate/homogenization-jobs/{jobId}/cancel` | Cancel if pending/running |
| GET | `/api/v1/climate/homogenization-jobs/{jobId}/artifacts` | List derived files |
| POST | `/api/v1/climate/homogenization-jobs/{jobId}/review` | approve / reject derived version |

## Job status enum

`queued` | `running` | `completed` | `failed` | `cancelled` | `needs_review`

## Hard requirements

1. Server-side permission checks (not Flutter-only).
2. Resource limits: wall clock, memory, input size.
3. Worker has no DB credentials; receives staged files only.
4. Original observation series immutable; derived versions only.
5. Audit: who submitted, ran, reviewed, approved.

## Open decisions for owner

- Variable dictionary and units mapping to Climatol codes.
- Missing-value and accumulated precipitation codes.
- Multi-station job layout.
- Artifact storage (prefer object store).

## Related code

- R worker: `services/climate-analytics-r`
- Flutter job builder: `mobile/metra_mobile/lib/features/climatol/`
