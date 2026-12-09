# =============================================================================
# test-fit-diagnostics.R  --  fit-diagnostics report + assessment (pure R).
# Run: testthat::test_file("src/test-fit-diagnostics.R")
# =============================================================================
library(testthat)

if (!exists("fit_diag_notice")) {   # the text builders; they need the findings engine, loaded first below
  root <- c(".", "src", "..", "../src")
  hit  <- root[file.exists(file.path(root, "fit_diagnostics_report.R"))][1]
  if (is.na(hit)) stop("cannot find src/ -- run from the repo root")
  source(file.path(hit, "fit_diagnostics_findings.R"))
  source(file.path(hit, "fit_diagnostics_report.R"))
}

# Unit 1: 10 plates pooled in one job, P7 discordant and failing a gate, noisy sampler.
# Unit 2: 5 healthy plates from an earlier job.
mk_data <- function(bad_sampler = TRUE) {
  ids1 <- 1:10; ids2 <- 11:15
  ids  <- c(ids1, ids2)
  grp  <- c(rep("G", 10), rep("G", 5))             # same multiplate group, two jobs
  job  <- c(rep("J3", 10), rep("J1", 5))
  fit <- data.frame(curve_id = ids, method = "bayesian", model_name = "logistic4",
    is_best = TRUE, is_fallback = FALSE, eligible = ids != 7L, job_id = job,
    plateid = paste0("P", ids), antigen = "Ag", feature = "Abs", source = "Serum",
    wavelength = "delta", stringsAsFactors = FALSE)
  d_est <- ifelse(ids == 7L, 1.2, 3.0 + 0.05 * (ids %% 3))
  param <- do.call(rbind, lapply(seq_along(ids), function(i) data.frame(
    curve_id = ids[i], method = "bayesian", model_name = "logistic4",
    term = c("a", "b", "c", "d"),
    estimate = c(0.05, 1.0, 0.1 * (i %% 4), d_est[i]),
    std_error = c(0.01, 0.05, 0.05, if (ids[i] == 7L) 0.9 else 0.1), stringsAsFactors = FALSE)))
  diag <- data.frame(curve_id = ids, method = "bayesian", model_name = "logistic4",
    fit_seconds = ifelse(ids %in% ids1, 100, 40), fit_seed = ifelse(ids %in% ids1, 1, 2),
    converged = TRUE, rhat_max = ifelse(ids %in% ids1 & bad_sampler, 1.03, 1.001),
    ess_bulk_min = ifelse(ids %in% ids1 & bad_sampler, 250, 2000), ess_tail_min = 1500,
    n_divergent = ifelse(ids %in% ids1 & bad_sampler, 25L, 0L),
    pct_divergent = ifelse(ids %in% ids1 & bad_sampler, 0.6, 0),
    max_treedepth_hit = ifelse(ids %in% ids1 & bad_sampler, 12L, 0L), ebfmi_min = 0.9,
    stringsAsFactors = FALSE)
  hyper <- do.call(rbind, lapply(ids, function(cid) data.frame(
    curve_id = cid, method = "bayesian", model_name = "logistic4",
    term = c("mu_d", "sigma_d", "nu", "sigma_obs"),
    estimate = if (cid %in% ids1) c(2.9, 1.8, 3, 0.1) else c(3.0, 0.1, 30, 0.1),
    std_error = 0.1, q_lo = 0, q_hi = 1, stringsAsFactors = FALSE)))
  gate <- data.frame(curve_id = 7L, method = "bayesian", model_name = "logistic4",
    gate = "rel_se", passed = FALSE, detail = "SE/|est| 0.9 > 0.5", stringsAsFactors = FALSE)
  list(fit = fit, diag = diag, hyper = hyper, param = param, gate = gate,
       groups = data.frame(curve_id = ids, multiplate_group_id = grp), loo = NULL, run = NULL, lookup = NULL)
}

test_that("fit units are (group, job): the 1-5 / 1-10 overwrite case gives two units", {
  rep <- fit_diag_build(mk_data(), list(project_id = 92, study = "S", experiment = "ELISA"))
  expect_length(rep$units, 2L)
  expect_setequal(vapply(rep$units, `[[`, 0L, "n_plates"), c(10L, 5L))
})

test_that("pooled vs per-plate fit mode is inferred from the shared seed/runtime", {
  rep <- fit_diag_build(mk_data())
  big <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_match(big$fit_mode, "pooled")
  d <- mk_data(); d$diag$fit_seed <- seq_len(nrow(d$diag))
  big2 <- Filter(function(i) i$n_plates == 10L, fit_diag_build(d)$units)[[1]]
  expect_match(big2$fit_mode, "per-plate")
})

test_that("the discordant plate is found three ways: outlier, ineligible, weak", {
  rep <- fit_diag_build(mk_data())
  big <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_true("P7" %in% big$outlier_plates)
  expect_equal(big$ineligible_plates, "P7")
  expect_true("P7" %in% big$weak_plates)
  ids <- big$findings$finding
  expect_true(all(c("heterogeneity-outlier", "eligibility", "weak-plate",
                    "heterogeneity-signal-level", "population-wide") %in% ids))
  expect_match(big$findings$evidence[big$findings$finding == "eligibility"], "P7: rel_se")
})

test_that("sampler problems are reported with their numbers", {
  rep <- fit_diag_build(mk_data())
  f <- rep$findings
  expect_true(all(c("sampler-rhat", "sampler-ess", "sampler-divergences", "sampler-treedepth") %in% f$finding))
  expect_equal(f$severity[f$finding == "sampler-divergences"], "warn")   # 0.6% < 1%
  d <- mk_data(); d$diag$pct_divergent[d$diag$curve_id <= 10] <- 2
  expect_equal(fit_diag_build(d)$findings$severity[fit_diag_build(d)$findings$finding == "sampler-divergences"], "error")
})

test_that("the healthy unit raises nothing; pooled-size note only rides on real problems", {
  rep <- fit_diag_build(mk_data())
  healthy <- Filter(function(i) i$n_plates == 5L, rep$units)[[1]]
  expect_null(healthy$findings); expect_null(healthy$strategy)
  big <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_true("pooled-size" %in% big$findings$finding)
})

test_that("strategy: review the plate first, then batch/per-plate, then sampler knobs", {
  rep <- fit_diag_build(mk_data())
  s <- rep$strategy; s <- s[order(s$priority), ]
  expect_match(s$action[1], "P7"); expect_equal(s$priority[1], 1)
  expect_true(any(grepl("bayes_single_plate", s$action)))
  expect_true(any(grepl("adapt_delta", s$action)))
})

test_that("notice is NULL for a clean fit and names the cause for a bad one", {
  d <- mk_data(); d$fit <- d$fit[d$fit$curve_id %in% 11:15, ]
  expect_null(fit_diag_notice(fit_diag_build(d)))
  n <- fit_diag_notice(fit_diag_build(mk_data()))
  expect_equal(n$severity, "warn"); expect_match(paste(n$text, collapse = " "), "10 plate")
})

test_that("a finished job is only blamed for its own fits", {
  rep <- fit_diag_build(mk_data())
  expect_equal(fit_diag_notice(rep, "J3")$severity, "warn")      # the noisy 10-plate job
  expect_null(fit_diag_notice(rep, "J1"))                        # the healthy 5-plate job
  expect_null(fit_diag_notice(rep, "no-such-job"))
})

test_that("text report is self-contained and the JSON parses", {
  rep <- fit_diag_build(mk_data(), list(project_id = 92, study = "Bionet_new", experiment = "ELISA"))
  txt <- fit_diag_report_text(rep)
  for (h in c("# I-SPI compute-fit diagnostics report", "## How to read this", "## Automated assessment",
              "## Recommended strategy", "## Sampler / optimizer diagnostics", "Per-plate curve parameters"))
    expect_true(grepl(h, txt, fixed = TRUE), info = h)
  expect_true(grepl("Project: 92", txt, fixed = TRUE))
  j <- jsonlite::fromJSON(as.character(fit_diag_report_json(rep)))
  expect_equal(j$severity, "warn"); expect_true(nrow(j$findings) > 5)
})

test_that("the tab: build on click, verdict + preview + downloads, stale on scope change", {
  library(shiny)
  if (!exists("fitDiagnosticsServer")) source(file.path(hit, "fit_diagnostics_module.R"))
  sc <- reactiveVal(list(project_id = 92, study = "Bionet_new", experiment = "ELISA"))
  testServer(fitDiagnosticsServer,
             args = list(scope = reactive(sc()), pool = NULL, fetch = function(...) mk_data()), {
    expect_null(output$verdict)                       # nothing before the click
    session$setInputs(build = 1)
    expect_false(is.null(rpt()))
    expect_match(as.character(output$verdict$html), "Check these fits")
    expect_match(as.character(output$verdict$html), "10 plate")
    expect_match(as.character(output$preview_ui$html), "Recommended strategy")
    f <- output$dl_md
    expect_match(basename(f), "^fit_diagnostics_Bionet_new_ELISA_\\d{8}\\.md$")
    expect_true(grepl("Automated assessment", paste(readLines(f), collapse = "\n"), fixed = TRUE))
    j <- jsonlite::fromJSON(paste(readLines(output$dl_json), collapse = "\n"))
    expect_equal(j$scope$experiment, "ELISA")
    sc(list(project_id = 92, study = "Bionet_new", experiment = "Other"))
    session$flushReact()
    expect_null(rpt())                             # report belongs to the old experiment
  })
  testServer(fitDiagnosticsServer,
             args = list(scope = reactive(sc()), pool = NULL, fetch = function(...) stop("db down")), {
    session$setInputs(build = 1)
    expect_null(rpt())                             # error is surfaced, not thrown
  })
})

scale_frames <- function(d, raw_ids, log_ids, is_log_setting = "false", nu = 2.1) {
  ids <- d$fit$curve_id
  d$std <- data.frame(curve_id = ids, method = "bayesian", n_std = 8L, n_included = 8L,
    raw_min = 0.0075, raw_max = 3.65,
    dev_raw   = ifelse(ids %in% raw_ids, 0, 0.9),
    dev_log10 = ifelse(ids %in% log_ids, 0, 1.1), dev_ln = 2.5)
  d$settings <- data.frame(feature = "Abs", antigen = "Ag", param = "is_log_response",
                           value = is_log_setting, stringsAsFactors = FALSE)
  d$hyper$estimate[d$hyper$term == "nu"] <- nu
  d$run <- data.frame(job_id = c("J3", "J1"), params = c('{"use_heteroscedastic_noise": false}', "{}"))
  d
}

test_that("scale: raw-scale fit with nu pinned at 2 points to the log scale, not the plate count", {
  d <- scale_frames(mk_data(), raw_ids = 1:15, log_ids = integer(0))
  rep <- fit_diag_build(d)
  big <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_equal(big$scale, "raw")
  f <- big$findings[big$findings$finding == "noise-heavy-tails", ]
  expect_equal(f$severity, "warn"); expect_match(f$action, "is_log_response = true")
  s <- big$strategy[order(big$strategy$priority), ]
  expect_equal(s$priority[1], 0); expect_match(s$action[1], "log scale")
  expect_match(s$why[1], "Plate count is not the cause")
  expect_match(fit_diag_report_text(rep), "fitted on the **raw** scale", fixed = TRUE)
  expect_match(fit_diag_report_text(rep), "use_heteroscedastic_noise", fixed = TRUE)
})

test_that("scale: a stored fit that disagrees with the current setting is flagged stale", {
  d <- scale_frames(mk_data(), raw_ids = integer(0), log_ids = 1:15, is_log_setting = "false", nu = 25)
  rep <- fit_diag_build(d)
  expect_true("settings-stale" %in% rep$findings$finding)
  d2 <- scale_frames(mk_data(), raw_ids = integer(0), log_ids = 1:15, is_log_setting = "true", nu = 25)
  expect_false("settings-stale" %in% fit_diag_build(d2)$findings$finding)
})

test_that("scale: units fitted on different scales are flagged at experiment level", {
  d <- scale_frames(mk_data(), raw_ids = 1:10, log_ids = 11:15, nu = 25)
  rep <- fit_diag_build(d)
  expect_true("scale-mixed" %in% rep$findings$finding)
  expect_equal(rep$strategy$priority[rep$strategy$unit == "(experiment)"], 0)
  expect_match(rep$findings$evidence[rep$findings$finding == "scale-mixed"], "raw")
})

prov_frames <- function(assay = "absorbance", nu = 2.1) {
  d <- scale_frames(mk_data(), raw_ids = 1:15, log_ids = integer(0), is_log_setting = "false", nu = nu)
  d$header <- data.frame(experiment_accession = "E1", assay_response_variable = assay)
  d$study_settings <- data.frame(param = "is_log_response", value = "true")
  d$overrides <- data.frame(
    experiment = c("__none__", "E1"), feature = "__none__", antigen = "__none__",
    param = "is_log_response", value = c("true", "false"),
    set_by = c("me@x.org", "colleague@y.be"), set_at = c("2026-11-11 04:05", "2026-11-06 07:46"),
    stringsAsFactors = FALSE)
  d
}

test_that("provenance: an experiment override of the study value is named, with who and when", {
  rep <- fit_diag_build(prov_frames())
  big <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  p <- big$setting_prov[big$setting_prov$param == "is_log_response", ]
  expect_equal(p$source, "experiment"); expect_true(p$differs)
  expect_equal(p$set_by, "colleague@y.be"); expect_equal(p$study_value, "true")
  f <- big$findings[big$findings$finding == "setting-overridden", ]
  expect_equal(f$severity, "warn")
  expect_match(f$message, "overriding the study value \\(true\\)")
  expect_match(f$evidence, "colleague@y.be on 2026-11-06 07:46")
  expect_match(fit_diag_report_text(rep), "cascade tier", fixed = TRUE)
  # an override that matches the study value, or none at all, is not flagged
  d <- prov_frames(); d$overrides$value[2] <- "true"; d$settings$value <- "true"
  expect_false("setting-overridden" %in% fit_diag_build(d)$findings$finding)
  d2 <- prov_frames(); d2$overrides <- NULL
  expect_false("setting-overridden" %in% fit_diag_build(d2)$findings$finding)
})

test_that("provenance: a non-critical override is only informational; strategy names the override", {
  d <- prov_frames(); d$settings <- rbind(d$settings,
    data.frame(feature = "Abs", antigen = "Ag", param = "adapt_delta", value = "0.99"))
  d$overrides <- rbind(d$overrides, data.frame(experiment = "E1", feature = "__none__", antigen = "__none__",
    param = "adapt_delta", value = "0.99", set_by = "c@y.be", set_at = "2026-11-06 07:50"))
  d$study_settings <- rbind(d$study_settings, data.frame(param = "adapt_delta", value = "0.9"))
  big <- Filter(function(i) i$n_plates == 10L, fit_diag_build(d)$units)[[1]]
  f <- big$findings[big$findings$finding == "setting-overridden", ]
  expect_equal(f$severity[grepl("adapt_delta", f$message)], "info")
  s <- big$strategy[order(big$strategy$priority), ]
  expect_equal(s$priority[1], 0)
  expect_match(s$action[1], "experiment-level override.*colleague@y.be.*Revert that override")
})

test_that("assay-aware: absorbance on raw with nu pinned is flagged as the wrong setting for OD", {
  big <- Filter(function(i) i$n_plates == 10L, fit_diag_build(prov_frames())$units)[[1]]
  expect_equal(big$assay, "absorbance")
  f <- big$findings[big$findings$finding == "scale-vs-assay", ]
  expect_equal(f$severity, "warn"); expect_match(f$message, "probably wrong for OD data")
  # healthy noise model: only a gentle confirm-it note
  big2 <- Filter(function(i) i$n_plates == 10L, fit_diag_build(prov_frames(nu = 25))$units)[[1]]
  expect_equal(big2$findings$severity[big2$findings$finding == "scale-vs-assay"], "info")
  # bead data on the raw scale is not an ELISA concern
  big3 <- Filter(function(i) i$n_plates == 10L, fit_diag_build(prov_frames(assay = "mfi"))$units)[[1]]
  expect_false("scale-vs-assay" %in% big3$findings$finding)
})

test_that("strategy: when the setting is already true the advice is simply to recompute", {
  d <- prov_frames(); d$settings$value <- "true"; d$overrides <- NULL
  big <- Filter(function(i) i$n_plates == 10L, fit_diag_build(d)$units)[[1]]
  s <- big$strategy[order(big$strategy$priority), ]
  expect_match(s$action[1], "already true now")
})

test_that("frequentist: per-plate fits, no pooling advice, systematic gate failures summarised", {
  ids <- 1:38
  fit <- data.frame(curve_id = ids, method = "frequentist", model_name = "logistic4", is_best = TRUE,
    is_fallback = TRUE, eligible = FALSE, job_id = "F1", plateid = paste0("plate_", ids),
    antigen = "Ag", feature = "Abs", source = "S", wavelength = "0", stringsAsFactors = FALSE)
  par <- do.call(rbind, lapply(ids, function(i) data.frame(curve_id = i, method = "frequentist",
    model_name = "logistic4", term = c("a", "b", "c", "d"),
    estimate = c(0.3, 0.3, 2.8, 2 + 0.1 * i), std_error = 0.05, stringsAsFactors = FALSE)))
  gate <- rbind(
    data.frame(curve_id = ids[1:27], gate = "at_bound", detail = "d at upper bound"),
    data.frame(curve_id = ids[28:38], gate = "dynamic_range", detail = "dynamic range = 0 log10 (need >= 0.5)"))
  gate$method <- "frequentist"; gate$model_name <- "logistic4"; gate$passed <- FALSE
  diag <- data.frame(curve_id = ids, method = "frequentist", model_name = "logistic4", fit_seconds = NA_real_,
    fit_seed = NA_real_, converged = TRUE, hessian_condition_number = 4e5, stringsAsFactors = FALSE)
  rep <- fit_diag_build(list(fit = fit, param = par, gate = gate, diag = diag,
                             groups = data.frame(curve_id = ids, multiplate_group_id = "G")))
  u <- rep$units[[1]]
  expect_match(u$fit_mode, "per-plate")                       # NA seed/seconds must not read as pooled
  expect_false(any(grepl("^heterogeneity|^population", rep$findings$finding)))
  expect_false(any(grepl("bayes_single_plate|exchangeable", rep$strategy$action)))
  expect_match(rep$findings$evidence[rep$findings$finding == "eligibility"], "by gate: at_bound=27, dynamic_range=11")
  expect_match(rep$findings$evidence[rep$findings$finding == "eligibility"], "more, see table")
  s <- rep$strategy
  expect_true(any(grepl("upper plateau", s$action))); expect_true(any(grepl("dynamic_range", s$action)))
  expect_false(any(grepl("Review plate\\(s\\)", s$action)))   # no 38-plate list
})

test_that("integer64 curve ids are keyed correctly", {
  skip_if_not_installed("bit64")
  d <- mk_data(); for (n in names(d)) if (is.data.frame(d[[n]]) && "curve_id" %in% names(d[[n]]))
    d[[n]]$curve_id <- bit64::as.integer64(d[[n]]$curve_id)
  expect_length(fit_diag_build(d)$units, 2L)
})

test_that("missing pieces degrade instead of failing", {
  d <- mk_data(); d$diag <- NULL; d$hyper <- NULL; d$param <- NULL; d$gate <- NULL
  rep <- fit_diag_build(d)
  expect_true("no-sampler-diagnostics" %in% rep$findings$finding)
  expect_type(fit_diag_report_text(rep), "character")
  empty <- fit_diag_build(list(fit = NULL))
  expect_match(fit_diag_report_text(empty), "No fitted curves")
  expect_null(fit_diag_notice(empty))
})

# ---- noise model, response offset, blanks (ELISA project 118, 2026-11) ---------------
elisa_frames <- function(params, raw_min = -0.004, blank_sd = 0.01, scale = "log10") {
  d <- scale_frames(mk_data(), raw_ids = if (scale == "raw") 1:15 else integer(0),
                    log_ids = if (scale == "log10") 1:15 else integer(0),
                    is_log_setting = if (scale == "log10") "true" else "false", nu = 30)
  d$std$raw_min <- raw_min
  d$header <- data.frame(experiment_accession = "E1", assay_response_variable = "absorbance")
  d$run <- data.frame(job_id = c("J3", "J1"), params = params)
  d$blanks <- data.frame(curve_id = d$fit$curve_id, method = "bayesian", n_blank = 2L,
                         n_blank_nonpos = 1L, blank_mean = 0.001, blank_sd = blank_sd)
  d
}
LEGACY <- '{"use_heteroscedastic_noise": false}'
NEWRUN <- '{"noise_model": "add_prop", "response_offset": 0.006, "response_adjustment": {"offset": 0.006, "n_nonpositive": 3, "blank_value": 0}}'
codes <- function(rep, unit_plates = 10L) {
  u <- Filter(function(i) i$n_plates == unit_plates, rep$units)[[1]]
  u$findings$finding
}

test_that("legacy fit with standards <= 0 on log OD: floored values and blank likelihood are flagged", {
  rep <- fit_diag_build(elisa_frames(c(LEGACY, LEGACY)))
  f <- codes(rep)
  expect_true("nonpositive-floored" %in% f)
  expect_true("bayes-blank-likelihood" %in% f)            # J3 has the bad sampler and blanks
  expect_true("noise-model-absorbance" %in% f)
  expect_false("response-offset" %in% f)
  expect_false("bayes-blank-likelihood" %in% codes(rep, 5L))   # J1 sampler is healthy
})

test_that("current fit: offset reported, no legacy warnings, no add_prop recommendation", {
  rep <- fit_diag_build(elisa_frames(c(NEWRUN, NEWRUN)))
  f <- codes(rep)
  expect_true("response-offset" %in% f)
  ev <- rep$findings$evidence[rep$findings$finding == "response-offset"][1]
  expect_match(ev, "offset=0.006"); expect_match(ev, "n_nonpositive=3")
  expect_false(any(c("nonpositive-floored", "bayes-blank-likelihood", "noise-model-absorbance") %in% f))
  u <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_identical(u$noise_model, "add_prop")
})

test_that("blank spread near the lowest standard is reported; a tight blank is not", {
  f <- codes(fit_diag_build(elisa_frames(c(NEWRUN, NEWRUN), raw_min = 0.02, blank_sd = 0.01)))
  expect_true("blank-spread" %in% f)
  f2 <- codes(fit_diag_build(elisa_frames(c(NEWRUN, NEWRUN), raw_min = 0.02, blank_sd = 0.002)))
  expect_false("blank-spread" %in% f2)
})

test_that("raw-scale absorbance with add_prop is not called the wrong scale", {
  f <- codes(fit_diag_build(elisa_frames(c(NEWRUN, NEWRUN), raw_min = 0.02, scale = "raw")))
  expect_false("scale-vs-assay" %in% f)
  f2 <- codes(fit_diag_build(elisa_frames(c(LEGACY, LEGACY), raw_min = 0.02, scale = "raw")))
  expect_true("scale-vs-assay" %in% f2)
})

test_that("a curve that fails in Bayes but fits with the frequentist engine is flagged", {
  d <- mk_data()
  fr <- d$fit; fr$method <- "frequentist"; fr$job_id <- "F1"; fr$eligible <- TRUE
  d$fit$is_fallback[d$fit$job_id == "J3"] <- TRUE
  d$fit <- rbind(d$fit, fr)
  rep <- fit_diag_build(d)
  x <- rep$findings[rep$findings$finding == "bayes-fails-freq-passes", ]
  expect_equal(nrow(x), 1L)
  expect_match(x$message, "^10 curve")
  # no Bayesian failure -> no finding
  d2 <- mk_data(bad_sampler = FALSE); fr2 <- d2$fit; fr2$method <- "frequentist"; fr2$job_id <- "F1"
  d2$fit <- rbind(d2$fit, fr2)
  expect_false("bayes-fails-freq-passes" %in% fit_diag_build(d2)$findings$finding)
})

test_that("a sigma_add floor taken from the blanks is reported", {
  fl <- '{"noise_model": "add_prop", "response_adjustment": {"offset": 0}, "noise_params": {"sigma_add": 0.004, "cv": 0.06, "sigma_add_floor": 0.004, "floor_applied": true, "sigma_add_unfloored": 0.0002}}'
  rep <- fit_diag_build(elisa_frames(c(fl, fl), raw_min = 0.02, blank_sd = 0.002))
  expect_true("noise-floor-applied" %in% codes(rep))
  ev <- rep$findings$evidence[rep$findings$finding == "noise-floor-applied"][1]
  expect_match(ev, "sigma_add_floor=0.004")
  expect_false("noise-floor-applied" %in% codes(fit_diag_build(elisa_frames(c(NEWRUN, NEWRUN)))))
})

# ---- hook (prozone) handling (i-spi-compute 1.4.0; upper-asymptote study 2026-11) ----
hook_run <- function(handling, curves = NULL, cap = 0) {
  h <- list(handling = handling, source = "hook_handling", hook_mask_sd = 1,
            hook_mask_max_levels = cap)
  if (identical(handling, "mask")) {
    h$rule_version <- "1"; h$n_params <- 5L
    h$noise <- list(noise_model = "add_prop", sigma_add = 0.01, cv = 0.03)
    h$curves <- curves
  }
  as.character(jsonlite::toJSON(list(noise_model = "constant", hook = h), auto_unbox = TRUE))
}
hook_curves <- function() data.frame(
  curve_id = as.character(1:10), hook_detected = 1:10 %in% c(2, 3, 4), peak_rank = ifelse(1:10 %in% c(2, 3, 4), 3L, 1L),
  max_drop_sd = ifelse(1:10 %in% c(2, 3, 4), 6.2, 0), sd_source = "model",
  n_affected = ifelse(1:10 %in% c(2, 3, 4), 2L, 0L) + (1:10 == 3), n_masked = ifelse(1:10 %in% c(2, 3, 4), 2L, 0L),
  guard = ifelse(1:10 == 3, "cap", "none"), unresolved = 1:10 == 3, stringsAsFactors = FALSE)

test_that("hook masking is reported; a capped curve and a hooked curve at bound are unresolved", {
  d <- mk_data()
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(hook_run("mask", hook_curves(), cap = 2), hook_run("mask", NULL)))
  d$gate <- rbind(d$gate, data.frame(curve_id = 4L, method = "bayesian", model_name = "logistic4",
    gate = "at_bound", passed = FALSE, detail = "d at upper bound", stringsAsFactors = FALSE))
  rep <- fit_diag_build(d)
  f <- rep$findings[rep$findings$unit == Filter(function(i) i$n_plates == 10L, rep$units)[[1]]$unit, ]
  m <- f[f$finding == "hook-masked", ]
  expect_equal(nrow(m), 1L)
  expect_match(m$message, "^3 of 10 curves have a hook")
  expect_match(m$message, "6 standard level")
  expect_match(m$evidence, "hook_mask_max_levels=2"); expect_match(m$evidence, "noise=model")
  u <- f[f$finding == "hook-unresolved", ]
  expect_equal(nrow(u), 1L); expect_identical(u$severity, "warn")
  expect_match(u$message, "^2 hooked curve")
  expect_match(u$evidence, "P3: masking cap"); expect_match(u$evidence, "P4: d at bound after masking")
  unit <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_identical(unit$hook_handling, "mask")
  expect_equal(nrow(unit$tables$hook), 10L)
  expect_true(any(grepl("hook-unresolved|hooked wells", unit$strategy$action)))
  expect_match(fit_diag_report_text(rep), "Hook (prozone) masking per plate", fixed = TRUE)
  expect_false("hook-corrector-used" %in% f$finding)
  # no hook on any curve: nothing reported
  d2 <- mk_data(); hc <- hook_curves(); hc$hook_detected <- FALSE; hc$unresolved <- FALSE; hc$n_masked <- 0L
  d2$run <- data.frame(job_id = c("J3", "J1"), params = c(hook_run("mask", hc), hook_run("mask", NULL)))
  expect_false(any(c("hook-masked", "hook-unresolved") %in% fit_diag_build(d2)$findings$finding))
})

hook_std <- function() data.frame(curve_id = 1:15, method = "bayesian", n_levels = 10L,
  peak_rank = ifelse(1:15 %in% c(5, 6), 3L, 1L), drop_log10 = ifelse(1:15 %in% c(5, 6), 0.2, ifelse(1:15 == 8, 0.02, 0)))

test_that("the legacy prozone correction on hooked standards is called out", {
  d <- mk_data(); d$std_hook <- hook_std()
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(hook_run("correct"), hook_run("correct")))
  f <- codes(fit_diag_build(d))
  expect_true("hook-corrector-used" %in% f)
  rep <- fit_diag_build(d)
  x <- rep$findings[rep$findings$finding == "hook-corrector-used", ]
  expect_equal(nrow(x), 1L)                                # J1 (plates 11-15) has no hook
  expect_match(x$message, "^2 of 10 curves")
  expect_match(x$evidence, "P5, P6")                       # P8's 0.02 drop is within the noise
  # a run from before the setting with apply_prozone in effect (default true)
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(LEGACY, LEGACY))
  x2 <- fit_diag_build(d)$findings
  expect_match(x2$evidence[x2$finding == "hook-corrector-used"], "run predates the setting")
  # ... but not when apply_prozone is off
  d$settings <- data.frame(feature = "Abs", antigen = "Ag", param = c("is_log_response", "apply_prozone"),
                           value = c("true", "false"))
  expect_false("hook-corrector-used" %in% fit_diag_build(d)$findings$finding)
  # mask / none: not this rule
  d$settings <- NULL
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(hook_run("none"), hook_run("none")))
  expect_false("hook-corrector-used" %in% fit_diag_build(d)$findings$finding)
})

test_that("a job with several fit groups: each unit reads its own group's record", {
  # i-spi-compute >= 1.4.1: the top-level keys are the group saved LAST (here
  # another antigen with hook handling 'none'); params.groups has one record per
  # group, and hook.curves holds every group's per-curve rows.
  own <- jsonlite::fromJSON(hook_run("mask", hook_curves()), simplifyVector = FALSE)$hook
  own$curves <- NULL
  other_hook <- list(handling = "none", source = "hook_handling")
  j3 <- list(noise_model = "add_prop", response_adjustment = list(offset = 0.3),
             hook = c(other_hook, list(curves = hook_curves())),
             groups = list(list(curve_ids = as.list(1:10), noise_model = "constant", hook = own),
                           list(curve_ids = list(901, 902), noise_model = "add_prop",
                                response_adjustment = list(offset = 0.3), hook = other_hook)))
  d <- mk_data()
  d$run <- data.frame(job_id = c("J3", "J1"),
                      params = c(as.character(jsonlite::toJSON(j3, auto_unbox = TRUE)), hook_run("mask", NULL)))
  rep <- fit_diag_build(d)
  unit <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_identical(unit$hook_handling, "mask")
  expect_identical(unit$noise_model, "constant")
  expect_equal(unit$response_offset, 0)
  expect_true("hook-masked" %in% rep$findings$finding[rep$findings$unit == unit$unit])
  # the same params without the group records (a run of i-spi-compute 1.4.0):
  # the top-level keys are all there is
  j3$groups <- NULL
  d$run$params[1] <- as.character(jsonlite::toJSON(j3, auto_unbox = TRUE))
  unit0 <- Filter(function(i) i$n_plates == 10L, fit_diag_build(d)$units)[[1]]
  expect_identical(unit0$hook_handling, "none")
  expect_identical(unit0$noise_model, "add_prop")
  # the overlay itself: no curve_ids or no matching record leaves m unchanged
  js <- as.character(jsonlite::toJSON(c(j3, list(groups = list(list(curve_ids = list(100000), noise_model = "constant")))),
                                      auto_unbox = TRUE))
  m <- jsonlite::fromJSON(js)
  expect_identical(.fd_group_overlay(js, m, NULL), m)
  expect_identical(.fd_group_overlay(js, m, 5)$noise_model, "add_prop")
  expect_identical(.fd_group_overlay(js, m, "100000")$noise_model, "constant")   # 1e+05 formatting
  expect_null(.fd_group_overlay(js, m, 100000)$response_adjustment)              # not in the record -> absent
})

# ---- weak standard (GAPS IgG3 study 2026-11-30; help: data.results.weak_standard) ----
# Per-platform thresholds (FD_WEAK_THRESH): bead array very weak < 5x blank, weak
# < 10x, samples above >= 10% (info) / >= 30% (warn), headroom split at 10x;
# ELISA very weak < 3x, weak < 5x, samples above = assay ceiling; flow/ECL not judged.
# Unit J3 (plates 1-10): 1-2 very weak (4x), 3-4 weak signal (6x), 5-6 below the
# samples (42% above, plate 62x higher), 7-10 fine.
# Unit J1 (plates 11-15): 11-12 samples above a good standard (28%, plate 1.2x),
# 13 the same with 42% above (warning level), 14-15 fine.
strength <- function() {
  ids <- 1:15
  data.frame(curve_id = ids, method = "bayesian",
    std_top = ifelse(ids <= 2, 100, ifelse(ids <= 4, 150, ifelse(ids <= 6, 400, 12000))), std_bottom = 30,
    n_levels = 10L, blank_median = 25, n_samples = 72L,
    n_above = ifelse(ids %in% c(5, 6, 13), 30L, ifelse(ids %in% 11:12, 20L, 0L)),
    smp_p99 = 3000, plate_max = ifelse(ids %in% 5:6, 25000, ifelse(ids %in% 11:13, 14000, 15000)),
    stringsAsFactors = FALSE)
}
hdr <- function(arv, file = "plate.rbx") data.frame(assay_response_variable = arv, file_name = file)

test_that("platform comes from the plate header; no header assumes bead array", {
  expect_identical(.fd_platform(hdr("mfi"))$platform, "bead_array")
  expect_identical(.fd_platform(hdr("mfi", c("a.xlsx", "b.xlsx")))$platform, "flow")
  expect_identical(.fd_platform(hdr("absorbance"))$platform, "ELISA")
  expect_identical(.fd_platform(hdr("ecl"))$platform, "ECL")
  p <- .fd_platform(NULL); expect_identical(p$platform, "bead_array"); expect_true(p$assumed)
  expect_false(.fd_platform(hdr("mfi"))$assumed)
})

test_that("bead arrays: each plate is classified with the bead-array cut-offs", {
  s <- .fd_standard_strength(strength(), "bead_array")
  expect_identical(s$class[1:2], rep("very_weak", 2))        # 100 / 25 = 4x < 5
  expect_identical(s$class[3:4], rep("weak_signal", 2))      # 6x: 5 to 10
  expect_identical(s$class[5:6], rep("below_samples", 2))    # 42% above, plate 62x higher
  expect_identical(s$class[7:10], rep("ok", 4))
  expect_identical(s$class[11:13], rep("samples_above", 3))  # plate 1.2x higher: dilute
  expect_identical(s$above_warn[11:13], c(FALSE, FALSE, TRUE))  # 28%, 28%, 42%
  expect_equal(s$signal_to_blank[1], 4)
  # no blanks -> the lowest standard level is the baseline; nothing measurable -> NA
  nb <- strength()[1, ]; nb$blank_median <- NA
  expect_equal(.fd_standard_strength(nb)$signal_to_blank, 100 / 30)
  na <- strength()[1, ]; na$std_top <- NA
  expect_true(is.na(.fd_standard_strength(na)$class))
  expect_null(.fd_standard_strength(NULL))
  # weakness is reported before samples above
  both <- strength()[5, ]; both$std_top <- 100
  expect_identical(.fd_standard_strength(both)$class, "very_weak")
})

test_that("ELISA uses its own cut-offs and treats samples above as the assay ceiling", {
  s <- .fd_standard_strength(strength(), "ELISA")
  expect_identical(s$class[1:2], rep("weak_signal", 2))      # 4x: 3 to 5
  expect_identical(s$class[3:4], rep("ok", 2))               # 6x passes on ELISA
  expect_identical(s$class[5:6], rep("samples_above", 2))    # no headroom split on ELISA
  expect_false(any(s$above_warn))                            # no warning level on ELISA
  low <- strength()[1, ]; low$std_top <- 70                  # 2.8x
  expect_identical(.fd_standard_strength(low, "ELISA")$class, "very_weak")
})

test_that("flow cytometry and ECL are measured but not judged", {
  expect_true(all(.fd_standard_strength(strength(), "flow")$class == "not_judged"))
  expect_true(all(.fd_standard_strength(strength(), "ECL")$class == "not_judged"))
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength(); d$header <- hdr("mfi", "plate1.xlsx")
  rep <- fit_diag_build(d)
  expect_false(any(c("weak-standard", "samples-above-standard") %in% rep$findings$finding))
  expect_true(all(rep$weak_standard$verdict == "not judged"))
  u <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  expect_equal(nrow(u$tables$standard_strength), 10L)        # the measures are still shown
})

test_that("weak standard on most plates of a unit: warning, evidence, table, action", {
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength()
  rep <- fit_diag_build(d)
  u10 <- Filter(function(i) i$n_plates == 10L, rep$units)[[1]]
  f <- u10$findings[u10$findings$finding == "weak-standard", ]
  expect_equal(nrow(f), 1L); expect_identical(f$severity, "warn")            # 6 of 10, 2 very weak
  expect_match(f$message, "^Weak standard on 6 of 10 plates")
  expect_match(f$message, "on 2 plate\\(s\\) the top standard reads only 4x the blank \\(median; very weak, below 5x\\)")
  expect_match(f$message, "on 2 plate\\(s\\) the top standard reads 6x the blank \\(median; below 10x\\)")
  expect_match(f$message, "on 2 plate\\(s\\) a median 41.7% of the samples read above")
  expect_match(f$evidence, "bead array thresholds \\(platform not recorded; bead array assumed\\)")
  expect_match(f$evidence, "P1 \\(very_weak\\)"); expect_match(f$evidence, "P5 \\(below_samples\\)")
  expect_equal(nrow(u10$tables$standard_strength), 10L)
  expect_identical(u10$standard_strength$very_weak, 2L)
  expect_true(any(grepl("standard is weak", u10$strategy$action)))
  # half or more very weak: error
  d$std_strength$std_top[3:6] <- 100
  f2 <- fit_diag_build(d)$findings
  expect_identical(f2$severity[f2$finding == "weak-standard"], "error")
  # a minority of weak plates is information, not a warning
  d$std_strength <- strength(); d$std_strength$std_top[c(2:6)] <- 12000; d$std_strength$n_above[5:6] <- 0L
  f3 <- fit_diag_build(d)$findings
  expect_identical(f3$severity[f3$finding == "weak-standard"], "info")
  # no strength data: nothing reported, nothing breaks
  d$std_strength <- NULL
  expect_false(any(c("weak-standard", "samples-above-standard") %in% fit_diag_build(d)$findings$finding))
  expect_null(fit_diag_build(d)$weak_standard)
})

test_that("samples above a good standard: dilute; a warning when most plates reach 30%", {
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength()
  u5 <- Filter(function(i) i$n_plates == 5L, fit_diag_build(d)$units)[[1]]
  f <- u5$findings[u5$findings$finding == "samples-above-standard", ]
  expect_identical(f$severity, "info")                                       # 1 of 5 at 30%+
  expect_match(f$message, "the samples are simply above a good standard")
  expect_match(f$message, "On 1 plate\\(s\\) 30% or more are above")
  expect_false("weak-standard" %in% u5$findings$finding)
  d$std_strength$n_above[11:12] <- 30L                                       # 3 of 5 at 42%
  u5b <- Filter(function(i) i$n_plates == 5L, fit_diag_build(d)$units)[[1]]
  expect_identical(u5b$findings$severity[u5b$findings$finding == "samples-above-standard"], "warn")
  # ELISA: the same plates are an assay ceiling, information only
  d$header <- hdr("absorbance")
  u5c <- Filter(function(i) i$n_plates == 5L, fit_diag_build(d)$units)[[1]]
  fe <- u5c$findings[u5c$findings$finding == "samples-above-standard", ]
  expect_identical(fe$severity, "info"); expect_match(fe$message, "assay ceiling")
})

test_that("experiment summary: one row per feature x antigen x source, plates counted once", {
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength()
  # the same 10 plates also fitted by the frequentist engine
  fq <- d$fit[d$fit$job_id == "J3", ]; fq$method <- "frequentist"; fq$job_id <- "J4"
  d$fit <- rbind(d$fit, fq)
  sf <- strength()[1:10, ]; sf$method <- "frequentist"; d$std_strength <- rbind(d$std_strength, sf)
  ws <- fit_diag_build(d)$weak_standard
  expect_equal(nrow(ws), 1L)
  expect_equal(ws$plates, 15L)                                 # 15 plates, not 25
  expect_equal(ws$weak, 6L); expect_equal(ws$very_weak, 2L); expect_equal(ws$samples_above, 3L)
  expect_identical(ws$platform, "bead_array")
  expect_identical(ws$verdict, "weak on some plates")          # 6 of 15 < half
  expect_identical(ws$source, "Serum")
  # a second standard source on the same plates is its own row, not hidden by the first
  s2 <- d$fit[d$fit$method == "bayesian", ]; s2$source <- "NIBSC"; s2$curve_id <- s2$curve_id + 100L
  s2$job_id <- "J5"; d$fit <- rbind(d$fit, s2)
  d$groups <- rbind(d$groups, data.frame(curve_id = s2$curve_id, multiplate_group_id = "G2"))
  ss2 <- strength(); ss2$curve_id <- ss2$curve_id + 100L; ss2$std_top <- 12000; ss2$n_above <- 0L
  d$std_strength <- rbind(d$std_strength, ss2)
  ws2 <- fit_diag_build(d)$weak_standard
  expect_equal(nrow(ws2), 2L)
  expect_identical(ws2$verdict[ws2$source == "NIBSC"], "ok")
  expect_equal(ws2$plates[ws2$source == "Serum"], 15L)
  # verdicts at the unit share: very weak, and samples above (bead) vs assay ceiling (ELISA)
  one <- function(cls, platform) fit_diag_weak_standard_summary(list(units = list(list(
    feature = "F", antigen = "A", source = "S", platform = platform,
    tables = list(standard_strength = data.frame(plate = paste0("P", seq_along(cls)), class = cls,
      signal_to_blank = 50, pct_samples_above_top = 20, plate_reads_x_higher = 1.4))))))$verdict
  expect_identical(one(c("very_weak", "very_weak", "ok", "ok"), "bead_array"), "very weak standard")
  expect_identical(one(c("samples_above", "samples_above", "samples_above", "weak_signal"), "ELISA"), "assay ceiling")
  expect_identical(one(c("samples_above", "samples_above", "samples_above", "weak_signal"), "bead_array"), "samples above standard")
  expect_identical(one(c("samples_above", "ok", "ok", "ok"), "bead_array"), "samples above on some plates")
})

test_that("the report text states the per-platform thresholds and shows the references", {
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength()
  rep <- fit_diag_build(d)
  txt <- fit_diag_report_text(rep)
  expect_match(txt, "## Standard strength (weak-standard check)", fixed = TRUE)
  expect_match(txt, "below 5x the blank and *weak* below 10x", fixed = TRUE)
  expect_match(txt, "ELISA standards below 3x and 5x", fixed = TRUE)
  expect_match(txt, "data.results.weak_standard", fixed = TRUE)
  expect_match(txt, "Standard strength per plate", fixed = TRUE)
  expect_true(grepl("weak_standard", fit_diag_report_json(rep)))
  # references come from the help note when the registry is loaded
  assign(".help_registry", function(help = NULL) list(data.results.weak_standard = list(
    references = list(list(text = "Plikaytis et al. (1994).", url = "https://example.org/p")))), envir = globalenv())
  on.exit(rm(".help_registry", envir = globalenv()), add = TRUE)
  expect_match(fit_diag_report_text(rep), "- Plikaytis et al. (1994). <https://example.org/p>", fixed = TRUE)
})

test_that("the tab panel names the weak features and links to the note; nothing when all is well", {
  for (p in c("src/fit_diagnostics_module.R", "fit_diagnostics_module.R")) if (file.exists(p)) { source(p); break }
  if (!exists("help_icon", envir = globalenv())) {
    assign("help_icon", function(...) NULL, envir = globalenv())
    on.exit(rm("help_icon", envir = globalenv()), add = TRUE)
  }
  d <- mk_data(bad_sampler = FALSE); d$std_strength <- strength()
  ws <- fit_diag_build(d)$weak_standard
  html <- as.character(fit_diag_weak_standard_panel(ws))
  expect_match(html, "Weak standard for 1 antigen/feature/standard combination", fixed = TRUE)
  expect_match(html, "<td>Serum</td>", fixed = TRUE)
  expect_match(html, "<td>bead array</td>", fixed = TRUE)
  expect_match(html, "weak on some plates", fixed = TRUE)
  expect_match(html, "very weak below 5x", fixed = TRUE)
  expect_match(html, "Shiny.setInputValue(&#39;help_show&#39;, &#39;data.results.weak_standard&#39;", fixed = TRUE)
  expect_match(html, "Why this happens, what to do, and the literature", fixed = TRUE)
  expect_match(html, "9 of 15", fixed = TRUE)                    # 6 weak + 3 samples above
  ok <- ws; ok$verdict <- "ok"
  expect_null(fit_diag_weak_standard_panel(ok))
  nj <- ws; nj$verdict <- "not judged"
  expect_null(fit_diag_weak_standard_panel(nj))
  expect_null(fit_diag_weak_standard_panel(NULL))
  abv <- ws; abv$verdict <- "samples above standard"; abv$weak <- 0L
  expect_match(as.character(fit_diag_weak_standard_panel(abv)), "Samples above the standard", fixed = TRUE)
})

# ---- low-end (dilute-end) calibrator outliers (i-spi-compute 1.6.0; curveRcore 0.12.0) ----
low_run <- function(flag_ids, handling = "flag", na_ids = NULL, masked = FALSE) {
  l <- list(handling = handling, low_end_sd = 4, low_end_min_sd = 0.03, low_end_levels = 3, low_end_min_plates = 6,
            rule_version = "1", n_curves = 10, n_assessed = 10 - length(na_ids))
  if (length(flag_ids)) l$flags <- data.frame(curve_id = flag_ids, dilution = 1e5, rank_dilute = 1L,
    side = rep(c("high", "low"), length.out = length(flag_ids)), z = 6, deviation = 0.4,
    method = "cross_plate", masked = masked, guard = "none")
  if (length(na_ids)) l$not_assessed <- data.frame(curve_id = na_ids, reason = "fewer than 3 levels with enough plates")
  as.character(jsonlite::toJSON(list(noise_model = "constant", low_end = l), auto_unbox = TRUE))
}
unit10 <- function(rep) Filter(function(i) i$n_plates == 10L, rep$units)[[1]]

test_that("low-end findings: info for a few, warning at a quarter, not-assessed, silent otherwise", {
  d <- mk_data(); d$run <- data.frame(job_id = c("J3", "J1"), params = c(low_run(c(2, 4)), low_run(NULL)))
  rep <- fit_diag_build(d); u <- unit10(rep); f <- rep$findings[rep$findings$unit == u$unit, ]
  s <- f[f$finding == "low-end-spike", ]
  expect_equal(nrow(s), 1L); expect_identical(s$severity, "info")
  expect_match(s$message, "^2 dilute-end standard well\\(s\\) on 2 of 10 curves \\(20%\\)")
  expect_match(s$message, "kept in the fit"); expect_match(s$evidence, "low_end_sd=4")
  expect_equal(nrow(u$tables$low_end), 2L)
  expect_identical(u$low_end_handling, "flag")
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(low_run(c(1, 2, 3), "mask", masked = TRUE), low_run(NULL)))
  s <- fit_diag_build(d)$findings; s <- s[s$finding == "low-end-spike" & grepl("30%", s$message), ]
  expect_equal(nrow(s), 1L); expect_identical(s$severity, "warn"); expect_match(s$message, "left out of the fit")
  d$run <- data.frame(job_id = c("J3", "J1"), params = c(low_run(NULL, na_ids = c(8, 9)), low_run(NULL)))
  n <- fit_diag_build(d)$findings; n <- n[n$finding == "low-end-not-assessed", ]
  expect_equal(nrow(n), 1L); expect_match(n$message, "^2 curve\\(s\\) could not be checked")
  for (pj in list(low_run(NULL), low_run(c(2), "none"), "{\"noise_model\":\"constant\"}")) {
    d$run <- data.frame(job_id = c("J3", "J1"), params = c(pj, pj))
    expect_false(any(c("low-end-spike", "low-end-not-assessed") %in% fit_diag_build(d)$findings$finding))
  }
})
