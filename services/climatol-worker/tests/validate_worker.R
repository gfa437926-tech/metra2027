args <- commandArgs(trailingOnly=TRUE)
worker <- if (length(args)) args[[1]] else "services/climatol-worker/run_climatol.R"
source(worker, local=TRUE)
valid <- list(schemaVersion=1L, jobId="550e8400-e29b-41d4-a716-446655440000",
  stationId="station-01", variableCode="TX", frequency="daily",
  startYear=1991L, endYear=2020L)
stopifnot(inherits(validate_manifest(valid), "list"))
expect_error <- function(x, code) {
  actual <- tryCatch({ validate_manifest(x); NA_character_ },
    error=function(e) conditionMessage(e))
  stopifnot(identical(actual, code))
}
bad <- valid; bad$variableCode <- "EXEC"; expect_error(bad, "unsupported_variable_code")
bad <- valid; bad$frequency <- "hourly"; expect_error(bad, "unsupported_frequency")
bad <- valid; bad$startYear <- 2021L; bad$endYear <- 1991L; expect_error(bad, "invalid_year_range")
bad <- valid; bad$jobId <- "../../etc/passwd"; expect_error(bad, "invalid_job_id")
bad <- valid; bad$stationId <- ""; expect_error(bad, "invalid_station_id")
bad <- valid; bad$schemaVersion <- 2L; expect_error(bad, "unsupported_manifest_schema_version")
# JSON schemaVersion is an integer, not a coercible string or a vector.
bad <- valid; bad$schemaVersion <- "1"; expect_error(bad, "unsupported_manifest_schema_version")
bad <- valid; bad$schemaVersion <- c(1L, 1L); expect_error(bad, "unsupported_manifest_schema_version")
bad <- valid; bad$unexpected <- TRUE; expect_error(bad, "unsupported_manifest_field")
# Reject out-of-range values before integer conversion can overflow.
bad <- valid; bad$startYear <- 1e20; expect_error(bad, "invalid_year_range")
cat("CLIMATOL worker manifest validation: PASS\n")
