# Settings in the Data-tab bundles: the settings sheet is resolved for the
# experiment, but a fit uses the value resolved at its curve's full key
# (experiment + feature + antigen). The bundle must show those per-antigen
# values. Case: Radboud StandardQC_test, where the layout upload set Top
# Standard Concentration to 100000 for every antigen x feature while the
# experiment-level sheet showed the system default of 10000. No database.
library(testthat)
for (p in c("src/settings_cascade_access.R", "settings_cascade_access.R")) if (file.exists(p)) { source(p); break }
for (p in c("src/data_dictionary.R", "data_dictionary.R")) if (file.exists(p)) { source(p); break }
for (p in c("src/data_tab_module.R", "data_tab_module.R")) if (file.exists(p)) { source(p); break }

base <- data.frame(
  param_name      = c("standard_curve_concentration", "pcov_threshold", "is_log_response"),
  param_group     = "calibration",
  param_label     = c("Top Standard Concentration", "pCoV threshold", "Log response"),
  param_data_type = c("numeric", "numeric", "boolean"),
  effective_text  = c("10000", "20", "true"),
  tier_rank       = c(0L, 0L, 0L),
  stringsAsFactors = FALSE)

curves <- data.frame(curve_id = c(11, 12, 13, 21, 22, 23),
                     experiment_accession = "Plate3comb",
                     plateid = rep(c("p1", "p2"), each = 3),
                     antigen = "PT", feature = rep(c("IgA", "IgG", "IgM"), 2),
                     stringsAsFactors = FALSE)

resolved_for <- function(sc, ids = curves$curve_id, tier = 5L) {
  do.call(rbind, lapply(ids, function(id) data.frame(
    curve_id = id,
    param_name = c("standard_curve_concentration", "pcov_threshold", "is_log_response",
                   "not_in_meta"),
    param_data_type = c("numeric", "numeric", "boolean", "character"),
    value_text = c(sc(id), "20.0", "TRUE", "x"),
    tier_rank = c(tier, 0L, 0L, 0L), stringsAsFactors = FALSE)))
}

test_that("per-antigen values that differ from the sheet are reported (Radboud case)", {
  out <- .settings_by_antigen(base, resolved_for(function(id) "100000"), curves)
  st  <- out$settings
  expect_identical(st$effective_text, base$effective_text)        # sheet value kept
  v <- st$antigen_feature_values[st$param_name == "standard_curve_concentration"]
  expect_match(v, "differs for 3 of 3 antigen x feature", fixed = TRUE)
  expect_match(v, "100000 (set at experiment + feature + antigen): PT/IgA, PT/IgG, PT/IgM",
               fixed = TRUE)
  # same value written differently ("20.0" vs "20", "TRUE" vs "true") is not a difference
  expect_true(all(is.na(st$antigen_feature_values[st$param_name != "standard_curve_concentration"])))

  ba <- out$by_antigen
  expect_identical(nrow(ba), 3L)                                   # one row per antigen x feature, not per plate
  expect_identical(unique(ba$param_name), "standard_curve_concentration")
  expect_identical(ba$feature, c("IgA", "IgG", "IgM"))
  expect_identical(unique(ba$value), "100000")
  expect_identical(unique(ba$settings_sheet_value), "10000")
  expect_identical(unique(ba$set_at), "experiment + feature + antigen")
  expect_true(all(ba$differs_from_settings_sheet))
  expect_identical(unique(ba$param_label), "Top Standard Concentration")
  expect_false("not_in_meta" %in% ba$param_name)                   # only editable settings
})

test_that("a partial override lists only the differing pairs but keeps all rows in the detail", {
  out <- .settings_by_antigen(base, resolved_for(function(id) if (id %in% c(12, 22)) "100000" else "10000"),
                              curves)
  v <- out$settings$antigen_feature_values[1]
  expect_match(v, "differs for 1 of 3 antigen x feature: 100000 (set at experiment + feature + antigen): PT/IgG",
               fixed = TRUE)
  expect_identical(nrow(out$by_antigen), 3L)
  expect_identical(out$by_antigen$differs_from_settings_sheet, c(FALSE, TRUE, FALSE))
})

test_that("nothing differs -> no summary and an empty detail", {
  out <- .settings_by_antigen(base, resolved_for(function(id) "10000", tier = 0L), curves)
  expect_true(all(is.na(out$settings$antigen_feature_values)))
  expect_identical(nrow(out$by_antigen), 0L)
  expect_true(all(c("antigen", "feature", "value", "set_at") %in% names(out$by_antigen)))
})

test_that("several experiments are named; long lists are shortened", {
  cv <- data.frame(curve_id = 1:20, experiment_accession = rep(c("E1", "E2"), each = 10),
                   antigen = paste0("A", rep(1:10, 2)), feature = "IgG", stringsAsFactors = FALSE)
  out <- .settings_by_antigen(base, resolved_for(function(id) "5e4", ids = cv$curve_id), cv)
  v <- out$settings$antigen_feature_values[1]
  expect_match(v, "differs for 20 of 20", fixed = TRUE)
  expect_match(v, "E1 A1/IgG", fixed = TRUE)
  expect_match(v, "and 12 more", fixed = TRUE)
  expect_identical(nrow(out$by_antigen), 20L)
})

test_that("missing inputs never fail a download", {
  e <- .settings_by_antigen(base, NULL, curves)
  expect_true(all(is.na(e$settings$antigen_feature_values)))
  expect_identical(nrow(e$by_antigen), 0L)
  expect_identical(nrow(.settings_by_antigen(base, resolved_for(function(id) "1"), NULL)$by_antigen), 0L)
  expect_null(.settings_by_antigen(NULL, NULL, NULL)$settings)
})

test_that("value comparison and tier labels", {
  expect_true(.settings_value_same("1e5", "100000", "numeric"))
  expect_false(.settings_value_same("1e5", "10000", "numeric"))
  expect_true(.settings_value_same("t", "TRUE", "boolean"))
  expect_true(.settings_value_same(NA, NA, "numeric"))
  expect_false(.settings_value_same(NA, "1", "numeric"))
  expect_true(.settings_value_same(" mask", "mask", "character"))
  expect_identical(settings_tier_label(c(0, 3, 5, NA, 9)),
                   c("system default", "experiment", "experiment + feature + antigen", NA, NA))
})

test_that("the per-curve resolver calls resolve_settings_batch with integer ids", {
  seen <- NULL
  old <- .settings_q
  assign(".settings_q", function(pool, sql, params = list()) { seen <<- sql; data.frame() },
         envir = globalenv())
  on.exit(assign(".settings_q", old, envir = globalenv()), add = TRUE)
  resolve_settings_for_curves(NULL, c(167868, "167869", NA, 167868))
  expect_match(seen, "resolve_settings_batch(ARRAY[167868,167869]::bigint[])", fixed = TRUE)
  seen <- NULL
  expect_identical(nrow(resolve_settings_for_curves(NULL, character(0))), 0L)
  expect_null(seen)
})

# ---- Layout templates: Top Standard Concentration is left blank ------------
# A value written into the layout becomes an experiment + feature + antigen
# setting at upload and overrides anything set higher in the cascade. The
# templates used to pre-fill 100000; blank means the cascade value applies
# (write_antigen_settings_to_cascade skips blank values).
test_that("generated layouts leave standard_curve_max_concentration blank", {
  src <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) { source(p); break }
  suppressWarnings(suppressMessages({ library(tibble); library(dplyr); library(purrr) }))
  if (!exists("clean_antigen_label")) clean_antigen_label <<- function(x) x   # lives in batch_layout_functions.R
  src("generate_layout_template_ref.R")
  plates <- data.frame(source_file = "f", Well = "A1", Type = "S", Description = "x",
                       plateid = "p", PT = 1, FHA = 2, check.names = FALSE)
  ag <- build_antigen_df(plates, "S", "E", 1L)
  expect_identical(nrow(ag), 2L)
  expect_true(all(is.na(ag$standard_curve_max_concentration)))

  src("reader_elisa_parsers.R")
  el <- build_elisa_antigen_list(data.frame(antigen = c("PT", "PT", NA)), "S", "E", 1L)
  expect_true(is.na(el$standard_curve_max_concentration))

  src("generate_flowjo_layout_template.R")
  dil <- data.frame(antibody = c("IgG", "IgA"), antigen = "PT", stype = "X", source = "src")
  fl <- suppressMessages(capture.output(x <- build_flowjo_antigen_list(dil, 1L, "S", "E")))
  expect_true(all(is.na(x$standard_curve_max_concentration)))
})
