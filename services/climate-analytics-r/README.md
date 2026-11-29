# METRA Climate Analytics — R worker bootstrap

**Status:** executable worker slice; not connected to production databases or the mobile app runtime.

## Package

`services/climate-analytics-r` provides:

- Request and workspace path validation
- Immutable staging of Climatol `.dat` / `.est` pairs
- `climatol::homogen` wrapper with UTC timezone
- Daily climatology summaries with explicit completeness rules
- Series quality diagnostics (`metra_series_quality_report`) that never mutate inputs

## Run checks (developer machine with R)

```bash
cd services/climate-analytics-r
Rscript -e "devtools::check()"
```

Requires CRAN packages `climatol`, `jsonlite`, `testthat`.

## Integration boundary

- No HTTP server, no DB credentials, no automatic publication
- .NET must authorize, export files, enforce resource limits, and audit
- See `docs/api-contracts/PROPOSED-CLIMATOL-JOB-API.md` (proposal only)

## License note

Climatol is a CRAN package (GPL). Operators must comply with its license when deploying.
