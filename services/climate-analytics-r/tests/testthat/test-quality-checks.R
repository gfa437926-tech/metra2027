test_that("missing values and completeness are reported without mutation", {
  vals <- c(1, NA, 3, NA, 5)
  original <- vals
  report <- metra_series_quality_report(vals, variable_code = "TM")
  expect_identical(vals, original)
  expect_equal(report$n_missing, 2)
  expect_equal(report$completeness, 0.6)
  expect_equal(report$missing_indices, c(2L, 4L))
})

test_that("physical bounds flag impossible temperatures", {
  vals <- c(10, 12, 999, -120, 11)
  report <- metra_series_quality_report(
    vals,
    variable_code = "TX",
    bounds = metra_default_physical_bounds("TX")
  )
  expect_true(3L %in% report$physical_outlier_indices)
  expect_true(4L %in% report$physical_outlier_indices)
})

test_that("calendar gaps are detected", {
  ts <- as.Date(c("2020-01-01", "2020-01-02", "2020-03-01"))
  vals <- c(1, 2, 3)
  report <- metra_series_quality_report(
    vals,
    timestamps = ts,
    max_gap_days = 10L
  )
  expect_equal(report$n_gaps, 1)
  expect_equal(report$gaps[[1]]$gap_days, as.integer(as.Date("2020-03-01") - as.Date("2020-01-02")))
})

test_that("homogeneous finite series has no soft outliers under tight noise", {
  set.seed(1)
  vals <- rnorm(40, mean = 15, sd = 0.2)
  report <- metra_series_quality_report(vals, variable_code = "TM")
  expect_equal(report$n_soft_outliers, 0)
})
