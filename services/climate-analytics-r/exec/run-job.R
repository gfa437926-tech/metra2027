#!/usr/bin/env Rscript
# CLI entry: reads a JSON request path from argv and runs homogenization.
# No network, no database. Requires METRA_CLIMATE_WORK_ROOT.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) {
  stop("Usage: run-job.R <request.json>", call. = FALSE)
}
request_path <- args[[1]]
if (!file.exists(request_path)) {
  stop("Request file not found: ", request_path, call. = FALSE)
}
request <- jsonlite::fromJSON(request_path, simplifyVector = FALSE)
result <- metraClimate::metra_run_homogenization(request)
cat(jsonlite::toJSON(result, auto_unbox = TRUE, pretty = TRUE), sep = "\n")
