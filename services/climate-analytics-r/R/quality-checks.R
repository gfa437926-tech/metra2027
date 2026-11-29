# Pure series quality diagnostics for METRA climate analytics.
# Does not modify input series; returns structured findings only.
# Physical bounds are conservative defaults for SI-like units and must be
# overridden by the approved METRA variable dictionary when wired.

metra_series_quality_report <- function(values,
                                        timestamps = NULL,
                                        variable_code = "unknown",
                                        bounds = NULL,
                                        max_gap_days = 31L) {
  if (!is.numeric(values)) {
    stop("values must be numeric.", call. = FALSE)
  }
  n <- length(values)
  if (n < 1L) {
    stop("values must contain at least one observation slot.", call. = FALSE)
  }

  missing_idx <- which(is.na(values))
  finite_vals <- values[is.finite(values)]
  n_finite <- length(finite_vals)
  completeness <- if (n == 0L) 0 else n_finite / n

  physical_outliers <- integer(0)
  if (!is.null(bounds)) {
    if (!is.list(bounds) || is.null(bounds$min) || is.null(bounds$max)) {
      stop("bounds must be a list with min and max.", call. = FALSE)
    }
    physical_outliers <- which(
      is.finite(values) & (values < bounds$min | values > bounds$max)
    )
  }

  soft_outliers <- integer(0)
  if (n_finite >= 8L) {
    med <- stats::median(finite_vals)
    mad <- stats::mad(finite_vals, constant = 1)
    if (is.finite(mad) && mad > 0) {
      mz <- 0.6745 * (values - med) / mad
      soft_outliers <- which(is.finite(mz) & abs(mz) > 3.5)
    }
  }

  gaps <- list()
  if (!is.null(timestamps)) {
    if (length(timestamps) != n) {
      stop("timestamps length must match values.", call. = FALSE)
    }
    ts <- as.Date(timestamps)
    if (anyNA(ts)) {
      stop("timestamps must be coercible to Date without NA.", call. = FALSE)
    }
    ord <- order(ts)
    ts <- ts[ord]
    diffs <- as.integer(diff(ts))
    gap_pos <- which(diffs > as.integer(max_gap_days))
    for (i in gap_pos) {
      gaps[[length(gaps) + 1L]] <- list(
        after = as.character(ts[i]),
        before = as.character(ts[i + 1L]),
        gap_days = diffs[i]
      )
    }
  }

  list(
    variable_code = as.character(variable_code)[1],
    n_slots = n,
    n_finite = n_finite,
    completeness = completeness,
    missing_indices = as.integer(missing_idx),
    n_missing = length(missing_idx),
    physical_outlier_indices = as.integer(physical_outliers),
    n_physical_outliers = length(physical_outliers),
    soft_outlier_indices = as.integer(soft_outliers),
    n_soft_outliers = length(soft_outliers),
    gaps = gaps,
    n_gaps = length(gaps),
    note = paste0(
      "Findings are diagnostic only. Original values are unchanged. ",
      "Human review required before exclusion or homogenization."
    )
  )
}

metra_default_physical_bounds <- function(variable_code) {
  code <- toupper(as.character(variable_code)[1])
  switch(
    code,
    "TX" = list(min = -80, max = 60),
    "TN" = list(min = -90, max = 45),
    "TM" = list(min = -85, max = 50),
    "RR" = list(min = 0, max = 800),
    "RH" = list(min = 0, max = 100),
    "SLP" = list(min = 870, max = 1085),
    "FF" = list(min = 0, max = 120),
    "SS" = list(min = 0, max = 24),
    NULL
  )
}
