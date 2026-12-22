# METRA CLIMATOL worker foundation

This is an isolated local command-line worker, not an HTTP endpoint and not a completed production integration. It runs the CRAN climatol package on staged input files and produces a result manifest. The original input directory is never used as the working/output directory.

## Runtime

- R >= 4.3 recommended
- climatol exactly 4.5-0
- jsonlite
- digest

Install support packages and the engine:

```r
install.packages(c("jsonlite", "digest", "climatol"))
stopifnot(as.character(packageVersion("climatol")) == "4.5.0")
```

The worker deliberately rejects other CLIMATOL versions until qualified.

## Input layout

The calling process must obtain source data through an approved METRA data service and stage it into a private per-job directory. The worker does not connect to PostgreSQL, Supabase, the network, or the METRA API.

For a TX daily job from 1991 through 2020, the input directory must contain:

- TX_1991-2020.dat
- TX_1991-2020.est

These are native CLIMATOL data and station-estimation files. They must be generated from an approved export mapping and contain the station series and metadata expected by CLIMATOL. The worker checks presence, size, and path containment; CLIMATOL parses the file format.

## Manifest

```json
{
  "schemaVersion": 1,
  "jobId": "550e8400-e29b-41d4-a716-446655440000",
  "stationId": "station-01",
  "variableCode": "TX",
  "frequency": "daily",
  "startYear": 1991,
  "endYear": 2020
}
```

stationId is traceability metadata; the actual .dat/.est may contain multiple neighbouring stations because relative homogenization requires spatial references. A user-selected reference station list is not silently imposed on the CLIMATOL algorithm. Station export and reference selection rules require a separately approved domain mapping.

## Execute

```powershell
Rscript services/climatol-worker/run_climatol.R .\job-manifest.json .\private-job-input .\private-job-output
```

The output directory must be empty and separate from the input directory. The worker copies both input files, runs climatol::homogen(test="snht") in the output directory, and writes metra-worker-result.json with output file names, byte lengths and SHA-256 hashes, plus SHA-256 provenance for each original input. It verifies that staged input hashes match the originals and that the original files remain unchanged throughout execution. The manifest also records engine version, warnings, and review flags.

## Windows local setup

From the repository root in PowerShell:

```powershell
.\services\climatol-worker\scripts\install-runtime.ps1
.\services\climatol-worker\scripts\run-worker.ps1 -Manifest .\job-manifest.json -InputDirectory .\private-job-input -OutputDirectory .\private-job-output
```

The Windows runner enforces an empty output folder and a configurable process timeout (60 minutes by default). Standard output/error logs are written beside the output folder, not inside it.

A successful worker run is not an approved operational result. It does not publish corrected observations, replace source data, create a METRA job record, or approve any break/correction. Human review and a server-side, permission-checked API are required before any result can be adopted.

## Tests

```powershell
Rscript services/climatol-worker/tests/validate_worker.R services/climatol-worker/run_climatol.R
Rscript services/climatol-worker/tests/smoke_climatol_engine.R services/climatol-worker/run_climatol.R
```

CI also executes the engine on the package's published Temp.dat/Temp.est example fixture (mapped to TM) and verifies the .rda/.txt outputs, original input provenance hashes, staged-copy integrity, source immutability, and fail-closed behavior when requested frequency disagrees with the engine's output metadata. This is an engine smoke test only, not METRA station-data validation or a scientific acceptance test. Full qualification requires representative authorized station datasets, known reference results, meteorological review, and performance/resource limits in the production worker host.

## Safety and licensing

- Run each job in a separate unprivileged process/container with CPU, memory, disk, and wall-clock limits.
- Do not accept arbitrary R expressions, package names, client-supplied paths, or worker arguments from HTTP requests.
- Keep original observations immutable; retain source hashes and every derived output version.
- CRAN climatol is GPL (>= 3). Review licensing obligations before redistributing a bundled runtime or modified package.
- This worker is not yet connected to Flutter or the backend API.
