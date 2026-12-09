# Tests for the plumbing of the prior-based posterior estimates (i-spi-compute 1.8.0,
# curveRcore 0.14.1, curveRbayes 0.9.2; migration 017): the Compute-fits choice, the
# sample columns the data layer asks for, the settings the diagnostics report lists,
# the column documentation, and the bundle format. No database needed.
library(testthat)
.pp_src <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) return(invisible(source(p)))
.pp_path <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) return(p)
.pp_cols <- c("post_mean", "post_mean_below_lloq", "post_q_lo", "post_q_med", "post_q_hi",
              "post_p_below_lloq", "post_status", "prior_source", "prior_location",
              "prior_sd", "prior_zero_prob", "noise_factor")
suppressMessages(library(plotly))
if (!exists("posterior_estimates_param")) .pp_src("std_curve_calc_module.R")
if (!exists("CALIB_SAMPLES_OOR_COLS")) .pp_src("calib_data_access.R")
if (!exists("FD_SETTINGS")) .pp_src("fit_diagnostics_findings.R")

test_that("Compute fits sends posterior_estimates only for an explicit choice", {
  expect_null(posterior_estimates_param("settings"))       # the cascade decides
  expect_null(posterior_estimates_param(NULL)); expect_null(posterior_estimates_param("yes"))
  expect_identical(posterior_estimates_param("on"), "on")
  expect_identical(posterior_estimates_param("none"), "none")
  expect_identical(unname(POSTERIOR_ESTIMATES_CHOICES), c("settings", "none", "on"))
})

test_that("the sample fetch asks for the twelve posterior columns when the table has them", {
  expect_true(all(.pp_cols %in% CALIB_SAMPLES_OOR_COLS))
  expect_identical(CALIB_SAMPLES_POSTERIOR_COLS, .pp_cols)
  # the existing columns are still there
  expect_true(all(c("censor_class", "conc_q_lo", "p_below_lloq", "frac_draws_above_d") %in% CALIB_SAMPLES_OOR_COLS))
})

test_that("the diagnostics report lists the settings that change what a fit means", {
  expect_true(all(c("group_scale_rule", "group_scale_max_plates", "posterior_estimates",
                    "posterior_zero_prob", "posterior_min_samples") %in% FD_SETTINGS))
})

test_that("the column documentation of calib_samples covers the posterior columns", {
  y <- yaml::read_yaml(.pp_path("help/schema/calib_samples.yaml"))
  nm <- vapply(y$columns, function(x) x$name, "")
  expect_true(all(.pp_cols %in% nm))
  expect_equal(sum(duplicated(nm)), 0)
})

test_that("the new settings have help notes that the settings editor can find", {
  skip_if(!exists("load_help_merged") && !file.exists(.pp_path("help_utils.R")))
  if (!exists("load_help_merged")) .pp_src("help_utils.R")
  reg <- load_help_merged(HELP_CONTENT_DIRS)
  expect_true("settings.posterior_estimates" %in% names(reg))
  expect_true("settings.group_scale_rule" %in% names(reg))
  for (p in c("posterior_estimates", "posterior_zero_prob", "posterior_min_samples"))
    expect_identical(help_concept_for_param(p, reg)$id, "settings.posterior_estimates", info = p)
  for (p in c("group_scale_rule", "group_scale_max_plates"))
    expect_identical(help_concept_for_param(p, reg)$id, "settings.group_scale_rule", info = p)
})

test_that("the bundle format is version 3", {
  src <- paste(readLines(.pp_path("data_tab_module.R"), warn = FALSE), collapse = "\n")
  expect_true(grepl("ispi-data-bundle/3", src, fixed = TRUE)); expect_false(grepl("ispi-data-bundle/2", src, fixed = TRUE))
})
