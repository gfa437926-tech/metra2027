#!/usr/bin/env Rscript

# METRA isolated CLIMATOL worker. Original input files are never modified.
# This CLI boundary is not an HTTP API and does not create METRA jobs or permissions.

allowed_variables <- c("TX", "TN", "TM", "RR", "RH", "SLP", "FF", "SS")

validate_manifest <- function(x) {
  required <- c("schemaVersion", "jobId", "stationId", "variableCode",
                "frequency", "startYear", "endYear")
  if (!is.list(x) || is.null(names(x)) || anyDuplicated(names(x)) ||
      !all(required %in% names(x)))
    stop("manifest_missing_required_fields", call. = FALSE)
  if (any(!names(x) %in% required))
    stop("unsupported_manifest_field", call. = FALSE)
  if (!is.numeric(x$schemaVersion) || length(x$schemaVersion) != 1L ||
      !is.finite(x$schemaVersion) || x$schemaVersion != 1)
    stop("unsupported_manifest_schema_version", call. = FALSE)
  if (!is.character(x$jobId) || length(x$jobId) != 1L ||
      !grepl("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$", x$jobId))
    stop("invalid_job_id", call. = FALSE)
  if (!is.character(x$stationId) || length(x$stationId) != 1L ||
      !nzchar(trimws(x$stationId)) || nchar(x$stationId) > 128L)
    stop("invalid_station_id", call. = FALSE)
  if (!is.character(x$variableCode) || length(x$variableCode) != 1L ||
      !(x$variableCode %in% allowed_variables))
    stop("unsupported_variable_code", call. = FALSE)
  if (!is.character(x$frequency) || length(x$frequency) != 1L ||
      !(x$frequency %in% c("daily", "monthly")))
    stop("unsupported_frequency", call. = FALSE)
  years <- c(x$startYear, x$endYear)
  if (length(years) != 2L || any(!vapply(years, is.numeric, logical(1))) ||
      any(!is.finite(as.numeric(years))) ||
      any(as.numeric(years) != floor(as.numeric(years))))
    stop("invalid_year_range", call. = FALSE)
  first_numeric <- as.numeric(x$startYear)
  last_numeric <- as.numeric(x$endYear)
  if (first_numeric < 1800 || last_numeric > 2200 ||
      first_numeric > last_numeric)
    stop("invalid_year_range", call. = FALSE)
  first <- as.integer(first_numeric)
  last <- as.integer(last_numeric)
  invisible(list(jobId=x$jobId, stationId=x$stationId,
    variableCode=x$variableCode, frequency=x$frequency,
    startYear=first, endYear=last))
}

write_json_atomic <- function(value, path) {
  tmp <- paste0(path, ".tmp")
  jsonlite::write_json(value, tmp, auto_unbox=TRUE, pretty=TRUE,
                       null="null", na="null")
  if (!file.rename(tmp, path)) {
    unlink(tmp)
    stop("cannot_write_result_manifest", call. = FALSE)
  }
}

main <- function(args) {
  if (length(args) != 3L)
    stop("usage: Rscript run_climatol.R <manifest.json> <input-directory> <empty-output-directory>", call. = FALSE)
  for (pkg in c("jsonlite", "digest", "climatol"))
    if (!requireNamespace(pkg, quietly=TRUE))
      stop(paste0("required_R_package_missing_", pkg), call. = FALSE)
  if (as.character(utils::packageVersion("climatol")) != "4.5.0")
    stop("unsupported_climatol_package_version_expected_4.5.0", call. = FALSE)

  manifest_path <- normalizePath(args[[1]], winslash="/", mustWork=TRUE)
  input_dir <- normalizePath(args[[2]], winslash="/", mustWork=TRUE)
  if (!dir.exists(input_dir)) stop("input_directory_not_found", call. = FALSE)
  output_arg <- args[[3]]
  if (!dir.exists(output_arg) && !dir.create(output_arg, recursive=TRUE, showWarnings=FALSE))
    stop("cannot_create_output_directory", call. = FALSE)
  output_dir <- normalizePath(output_arg, winslash="/", mustWork=TRUE)
  if (identical(input_dir, output_dir) ||
      startsWith(paste0(output_dir, "/"), paste0(input_dir, "/")) ||
      startsWith(paste0(input_dir, "/"), paste0(output_dir, "/")))
    stop("input_and_output_directories_must_be_disjoint", call. = FALSE)
  if (length(list.files(output_dir, all.files=TRUE, no..=TRUE)) > 0L)
    stop("output_directory_must_be_empty", call. = FALSE)

  raw <- jsonlite::fromJSON(manifest_path, simplifyVector=FALSE)
  job <- validate_manifest(raw)
  base <- sprintf("%s_%d-%d", job$variableCode, job$startYear, job$endYear)
  expected <- paste0(base, c(".dat", ".est"))
  source_files <- file.path(input_dir, expected)
  if (!all(file.exists(source_files)) || any(file.info(source_files)$isdir) ||
      any(file.info(source_files)$size <= 0))
    stop("climatol_input_dat_and_est_files_required", call. = FALSE)
  normalized_inputs <- normalizePath(source_files, winslash="/", mustWork=TRUE)
  if (any(!startsWith(normalized_inputs, paste0(input_dir, "/"))))
    stop("input_file_resolves_outside_input_directory", call. = FALSE)
  source_records <- lapply(normalized_inputs, function(path) {
    info <- file.info(path)
    list(name=basename(path), bytes=unname(info$size),
      sha256=digest::digest(file=path, algo="sha256", serialize=FALSE))
  })
  if (!all(file.copy(normalized_inputs, output_dir, overwrite=FALSE, copy.mode=FALSE)))
    stop("cannot_stage_immutable_input_files", call. = FALSE)
  staged_inputs <- file.path(output_dir, expected)
  staged_hashes <- vapply(staged_inputs, function(path)
    digest::digest(file=path, algo="sha256", serialize=FALSE), character(1))
  if (!identical(unname(staged_hashes),
      unname(vapply(source_records, function(item) item$sha256, character(1)))))
    stop("staged_input_hash_mismatch", call. = FALSE)

  old_wd <- getwd()
  on.exit(setwd(old_wd), add=TRUE)
  setwd(output_dir)
  started <- format(Sys.time(), tz="UTC", usetz=TRUE)
  warnings_seen <- character()
  run_error <- NULL
  tryCatch(
    withCallingHandlers(
      climatol::homogen(varcli=job$variableCode, anyi=job$startYear,
        anyf=job$endYear, test="snht", graphics=TRUE, verb=TRUE, logf=TRUE),
      warning=function(w) {
        warnings_seen <<- c(warnings_seen, conditionMessage(w))
        invokeRestart("muffleWarning")
      }),
    error=function(e) run_error <<- conditionMessage(e)
  )
  if (!is.null(run_error)) {
    write_json_atomic(list(schemaVersion=1L, jobId=job$jobId,
      stationId=job$stationId, status="failed",
      errorCode="climatol_execution_failed",
      diagnostic=substr(run_error, 1L, 1000L), startedAtUtc=started,
      completedAtUtc=format(Sys.time(), tz="UTC", usetz=TRUE)),
      file.path(output_dir, "metra-worker-result.json"))
    stop("climatol_execution_failed", call. = FALSE)
  }

  required_outputs <- paste0(base, c(".rda", ".txt"))
  if (!all(file.exists(file.path(output_dir, required_outputs)))) {
    write_json_atomic(list(schemaVersion=1L, jobId=job$jobId,
      stationId=job$stationId, status="failed",
      errorCode="climatol_expected_outputs_missing", startedAtUtc=started,
      completedAtUtc=format(Sys.time(), tz="UTC", usetz=TRUE)),
      file.path(output_dir, "metra-worker-result.json"))
    stop("climatol_expected_outputs_missing", call. = FALSE)
  }
  # Read the engine's own temporal-frequency metadata; never trust the request field alone.
  engine_env <- new.env(parent=baseenv())
  loaded_names <- load(file.path(output_dir, paste0(base, ".rda")), envir=engine_env)
  if (!("nm" %in% loaded_names) || !is.numeric(engine_env$nm) ||
      length(engine_env$nm) != 1L) {
    stop("climatol_frequency_metadata_missing", call. = FALSE)
  }
  detected_frequency <- if (engine_env$nm == 0) "daily" else if (engine_env$nm == 12) "monthly" else NA_character_
  if (is.na(detected_frequency) || !identical(detected_frequency, job$frequency)) {
    write_json_atomic(list(schemaVersion=1L, jobId=job$jobId,
      stationId=job$stationId, status="failed",
      errorCode="climatol_frequency_mismatch",
      requestedFrequency=job$frequency, detectedFrequency=detected_frequency,
      startedAtUtc=started,
      completedAtUtc=format(Sys.time(), tz="UTC", usetz=TRUE)),
      file.path(output_dir, "metra-worker-result.json"))
    stop("climatol_frequency_mismatch", call. = FALSE)
  }

  final_source_hashes <- vapply(normalized_inputs, function(path)
    digest::digest(file=path, algo="sha256", serialize=FALSE), character(1))
  if (!identical(unname(final_source_hashes),
      unname(vapply(source_records, function(item) item$sha256, character(1))))) {
    stop("original_source_files_changed_during_execution", call. = FALSE)
  }

  output_files <- list.files(output_dir, full.names=TRUE, recursive=FALSE)
  output_files <- output_files[!dir.exists(output_files) & basename(output_files) != "metra-worker-result.json"]
  records <- lapply(output_files, function(path) {
    info <- file.info(path)
    list(name=basename(path), bytes=unname(info$size),
      sha256=digest::digest(file=path, algo="sha256", serialize=FALSE))
  })
  write_json_atomic(list(schemaVersion=1L, jobId=job$jobId,
    stationId=job$stationId, variableCode=job$variableCode,
    frequency=detected_frequency, requestedFrequency=job$frequency, startYear=job$startYear, endYear=job$endYear,
    climatolVersion=as.character(utils::packageVersion("climatol")),
    status="completed", startedAtUtc=started,
    completedAtUtc=format(Sys.time(), tz="UTC", usetz=TRUE),
    warnings=unique(warnings_seen), outputs=records,
    sourceFiles=source_records, sourceFilesCopiedUnmodified=expected, automaticPublication=FALSE,
    originalSeriesModified=FALSE, requiresHumanReview=TRUE),
    file.path(output_dir, "metra-worker-result.json"))
  invisible(0L)
}

if (sys.nframe() == 0L) {
  tryCatch(main(commandArgs(trailingOnly=TRUE)), error=function(e) {
    message("METRA_CLIMATOL_WORKER_ERROR: ", conditionMessage(e))
    quit(save="no", status=1L, runLast=FALSE)
  })
}
