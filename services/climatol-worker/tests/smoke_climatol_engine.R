args <- commandArgs(trailingOnly=TRUE)
worker <- if (length(args)) args[[1]] else "services/climatol-worker/run_climatol.R"
source(worker, local=TRUE)

stopifnot(requireNamespace("climatol", quietly=TRUE))
fixture <- new.env(parent=baseenv())
utils::data("climatol_data", package="climatol", envir=fixture)
stopifnot(exists("Temp.dat", envir=fixture, inherits=FALSE))
stopifnot(exists("Temp.est", envir=fixture, inherits=FALSE))

root <- tempfile("metra-climatol-smoke-")
dir.create(root)
input <- file.path(root, "input")
output <- file.path(root, "output")
dir.create(input)

base <- "TM_1961-2005"
dat_path <- file.path(input, paste0(base, ".dat"))
est_path <- file.path(input, paste0(base, ".est"))
write(fixture$Temp.dat, file=dat_path, ncolumns=12)
write.table(fixture$Temp.est, file=est_path, row.names=FALSE, col.names=FALSE)
before <- digest::digest(file=dat_path, algo="sha256", serialize=FALSE)
before_est <- digest::digest(file=est_path, algo="sha256", serialize=FALSE)

manifest <- list(
  schemaVersion=1L,
  jobId="550e8400-e29b-41d4-a716-446655440000",
  stationId="public-climatol-fixture",
  variableCode="TM",
  frequency="monthly",
  startYear=1961L,
  endYear=2005L
)
manifest_path <- file.path(root, "manifest.json")
jsonlite::write_json(manifest, manifest_path, auto_unbox=TRUE, pretty=TRUE)

main(c(manifest_path, input, output))
result_path <- file.path(output, "metra-worker-result.json")
stopifnot(file.exists(result_path))
result <- jsonlite::fromJSON(result_path, simplifyVector=FALSE)
stopifnot(identical(result$status, "completed"))
stopifnot(identical(result$frequency, "monthly"))
stopifnot(identical(result$requestedFrequency, "monthly"))
stopifnot(identical(result$climatolVersion, as.character(utils::packageVersion("climatol"))))
stopifnot(length(result$sourceFiles) == 2L)
stopifnot(identical(result$sourceFiles[[1]]$name, paste0(base, ".dat")))
stopifnot(identical(result$sourceFiles[[1]]$sha256, before))
stopifnot(identical(result$sourceFiles[[2]]$name, paste0(base, ".est")))
stopifnot(identical(result$sourceFiles[[2]]$sha256, before_est))
stopifnot(isTRUE(result$originalSeriesModified == FALSE))
stopifnot(isTRUE(result$requiresHumanReview == TRUE))
stopifnot(file.exists(file.path(output, paste0(base, ".rda"))))
stopifnot(file.exists(file.path(output, paste0(base, ".txt"))))
stopifnot(identical(before, digest::digest(file=dat_path, algo="sha256", serialize=FALSE)))
stopifnot(identical(before_est, digest::digest(file=est_path, algo="sha256", serialize=FALSE)))

# A monthly engine result must never be accepted as a requested daily run.
mismatch_output <- file.path(root, "mismatch-output")
dir.create(mismatch_output)
manifest$frequency <- "daily"
mismatch_manifest <- file.path(root, "mismatch-manifest.json")
jsonlite::write_json(manifest, mismatch_manifest, auto_unbox=TRUE, pretty=TRUE)
mismatch_error <- tryCatch({
  main(c(mismatch_manifest, input, mismatch_output))
  NA_character_
}, error=function(e) conditionMessage(e))
stopifnot(identical(mismatch_error, "climatol_frequency_mismatch"))
mismatch_result <- jsonlite::fromJSON(
  file.path(mismatch_output, "metra-worker-result.json"),
  simplifyVector=FALSE
)
stopifnot(identical(mismatch_result$status, "failed"))
stopifnot(identical(mismatch_result$errorCode, "climatol_frequency_mismatch"))
stopifnot(identical(mismatch_result$requestedFrequency, "daily"))
stopifnot(identical(mismatch_result$detectedFrequency, "monthly"))
stopifnot(identical(before, digest::digest(file=dat_path, algo="sha256", serialize=FALSE)))
stopifnot(identical(before_est, digest::digest(file=est_path, algo="sha256", serialize=FALSE)))

cat("CLIMATOL engine smoke run: PASS (monthly fixture, fail-closed mismatch, immutable source; not METRA production data)\\n")
unlink(root, recursive=TRUE)
