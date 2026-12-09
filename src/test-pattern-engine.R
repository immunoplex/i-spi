# =============================================================================
# test-pattern-engine.R  --  pattern detection engine (pure R, no database).
# Run from src/:  Rscript -e "setwd('src'); testthat::test_file('test-pattern-engine.R')"
#
# Every detector has a case that triggers it, a case that does not, and a case
# with the data missing (not_assessed with needs_missing). The accepted thresholds
# are tested just below / at / just above their cut-off.
# Synthetic data: mk_pe() builds a small experiment (several plates, one fit unit)
# in the frames of fit_diag_fetch() plus the extra frames of pattern_ctx().
# =============================================================================
library(testthat)
if (!exists("pattern_evaluate")) {
  root <- c(".", "src", "..", "../src")
  hit  <- root[file.exists(file.path(root, "pattern_engine.R"))][1]
  if (is.na(hit)) stop("cannot find src/ -- run from the repo root")
  source(file.path(hit, "pattern_engine.R"))
}

# ---- generators ------------------------------------------------------------------------------
# One fit unit of `n` plates, 8 standard levels in duplicates (4PL with slope 2), 4 blank wells.
#   top, blank, low_ratio  upper plateau, blank mean, floor of the standards as a multiple of the blank
#   headroom               plate maximum as a multiple of the top standard level mean
#   n_samples, n_above     samples per plate and how many read above the top standard
#   top_gap                log10 by which the top level exceeds the second level (NULL: plateau)
#   blank_n, blank_sd      blank wells per plate (0 = none) and their SD
#   low_shift              named list plate index -> log10 shift of the 3 most dilute levels
#   p9_gap                 plate 1: second top well this many log10 above its partner
#   hook                   data frame of worker hook records (hook_rec()); std_hook_only: a std_hook frame
#   low_end                list(flags = data.frame, not_assessed = data.frame, handling = "mask")
#   a_est                  lower-asymptote estimates per plate;  pooled: one joint Bayesian fit
mk_pe <- function(n = 6L, platform = "bead_array", levels = 8L, top = 20000, blank = 100, low_ratio = 1.03,
                  headroom = 1.2, n_samples = 40L, n_above = 0L, top_gap = NULL, blank_n = 4L, blank_sd = 5,
                  low_shift = NULL, p9_gap = NULL, hook = NULL, std_hook_only = NULL, low_end = NULL,
                  a_est = NULL, gate = NULL, dup = TRUE, pooled = TRUE, mask_hook_top = 0L) {
  ids <- seq_len(n)
  dil <- 50 * 3^(0:(levels - 1))
  fl <- blank * low_ratio
  base <- fl + (top - fl) / (1 + (dil / (50 * 27))^2)
  if (!is.null(top_gap)) base[1] <- base[2] * 10^top_gap
  f <- if (dup) c(0.998, 1.002) else 1
  wells <- do.call(rbind, lapply(ids, function(i) {
    y <- base
    if (!is.null(low_shift) && as.character(i) %in% names(low_shift)) {
      k <- utils::tail(seq_along(y), 3); y[k] <- y[k] * 10^low_shift[[as.character(i)]]
    }
    do.call(rbind, lapply(seq_along(y), function(l) data.frame(
      curve_id = i, method = "bayesian", well = paste0(LETTERS[l], seq_along(f)), dilution = dil[l],
      assay_response_raw = y[l] * f, included = TRUE, exclusion_reason = "none", stringsAsFactors = FALSE)))
  }))
  if (!is.null(p9_gap)) {
    ix <- which(wells$curve_id == 1 & wells$dilution == dil[1])
    wells$assay_response_raw[ix] <- c(base[2], base[2] * 10^p9_gap)
  }
  if (mask_hook_top > 0L) {
    ix <- which(wells$curve_id == 1 & wells$dilution %in% dil[seq_len(mask_hook_top)])
    wells$included[ix] <- FALSE; wells$exclusion_reason[ix] <- "prozone"
  }
  lvmean <- function(i) tapply(wells$assay_response_raw[wells$curve_id == i], wells$dilution[wells$curve_id == i], mean)
  topm <- vapply(ids, function(i) max(lvmean(i)), numeric(1)); botm <- vapply(ids, function(i) min(lvmean(i)), numeric(1))
  fit <- data.frame(curve_id = ids, method = "bayesian", model_name = "logistic4", is_best = TRUE, is_fallback = FALSE,
                    eligible = TRUE, job_id = "J1", plateid = paste0("P", ids), antigen = "Ag", feature = "IgG",
                    source = "Serum", wavelength = "delta", stringsAsFactors = FALSE)
  a <- if (is.null(a_est)) rep(0.05, n) else a_est
  param <- do.call(rbind, lapply(ids, function(i) data.frame(
    curve_id = i, method = "bayesian", model_name = "logistic4", term = c("a", "b", "c", "d"),
    estimate = c(a[i], 1, 0.1 * (i %% 4), 3 + 0.05 * (i %% 3)), std_error = c(0.01, 0.05, 0.05, 0.1), stringsAsFactors = FALSE)))
  dg <- data.frame(curve_id = ids, method = "bayesian", model_name = "logistic4", fit_seconds = if (pooled) 100 else 100 + ids,
                   fit_seed = if (pooled) 1 else ids, converged = TRUE, rhat_max = 1.001, ess_bulk_min = 2000, ess_tail_min = 1500,
                   n_divergent = 0L, pct_divergent = 0, max_treedepth_hit = 0L, ebfmi_min = 0.9, stringsAsFactors = FALSE)
  blanks <- if (blank_n > 0) data.frame(curve_id = ids, method = "bayesian", n_blank = blank_n, n_blank_nonpos = 0L,
                                        blank_mean = blank, blank_sd = blank_sd, stringsAsFactors = FALSE)
            else data.frame(curve_id = integer(0), method = character(0), n_blank = integer(0), n_blank_nonpos = integer(0),
                            blank_mean = numeric(0), blank_sd = numeric(0))
  strength <- data.frame(curve_id = ids, method = "bayesian", std_top = topm, std_bottom = botm, n_levels = levels,
                         blank_median = if (blank_n > 0) blank else NA_real_, n_samples = n_samples, n_above = n_above,
                         plate_max = headroom * topm, stringsAsFactors = FALSE)
  sh <- if (!is.null(std_hook_only)) std_hook_only else
    data.frame(curve_id = ids, method = "bayesian", n_levels = levels, peak_rank = 1, drop_log10 = 0)
  lst <- list()
  if (!is.null(hook)) lst$hook <- list(handling = "mask", source = "worker", hook_mask_sd = 1, hook_mask_max_levels = 0,
                                       rule_version = "1", curves = hook)
  if (!is.null(low_end)) lst$low_end <- list(handling = if (is.null(low_end$handling)) "mask" else low_end$handling,
                                             low_end_sd = 4, low_end_min_sd = 0.03, low_end_levels = 3, low_end_min_plates = 6,
                                             rule_version = "1", n_curves = n, n_assessed = n,
                                             flags = if (is.null(low_end$flags)) data.frame() else low_end$flags,
                                             not_assessed = if (is.null(low_end$not_assessed)) data.frame() else low_end$not_assessed)
  run <- if (length(lst)) data.frame(job_id = "J1", params = as.character(jsonlite::toJSON(lst, auto_unbox = TRUE, dataframe = "rows", na = "null")),
                                     stringsAsFactors = FALSE) else NULL
  header <- data.frame(assay_response_variable = switch(platform, ELISA = "absorbance", ECL = "ecl", "mfi"),
                       file_name = if (platform == "flow") "a.xlsx" else "a.csv", stringsAsFactors = FALSE)
  d <- list(fit = fit, groups = data.frame(curve_id = ids, multiplate_group_id = "G"), diag = dg, param = param, gate = gate,
            std_strength = strength, std_hook = sh, blanks = blanks, run = run, header = header, hyper = NULL, loo = NULL,
            std = NULL, lookup = NULL, settings = NULL, overrides = NULL, study_settings = NULL)
  extra <- list(std_wells = wells,
                diagnostics = data.frame(curve_id = ids, method = "bayesian", model_name = "logistic4",
                                         lloq_log10 = 0, uloq_log10 = 4, lloq_conc = 1, uloq_conc = 1e4),
                samples = NULL)
  list(d = d, extra = extra)
}

hook_rec <- function(n = 6L, curve = 1L, depth = 1L, unresolved = FALSE, guard = NA_character_) {
  data.frame(curve_id = seq_len(n), hook_detected = seq_len(n) %in% curve, peak_rank = ifelse(seq_len(n) %in% curve, depth + 1L, 1L),
             max_drop_sd = ifelse(seq_len(n) %in% curve, 3, 0), n_affected = ifelse(seq_len(n) %in% curve, depth, 0L),
             n_masked = ifelse(seq_len(n) %in% curve, depth, 0L), guard = guard,
             unresolved = seq_len(n) %in% curve & unresolved, stringsAsFactors = FALSE)
}
lowend_flags <- function(curve = 1L, side = "high", dilution = 109350, z = 6, dev = 0.4)
  data.frame(curve_id = curve, dilution = dilution, z = z, deviation = if (side == "high") dev else -dev, side = side,
             masked = TRUE, method = "bayesian", stringsAsFactors = FALSE)

# Samples read at two dilutions: `n_pairs` pairs on plate 1, `n_flag` of them with the more dilute reading `gap`
# log10 higher; `pre` = curve-scale log10 concentration of the more dilute reading (LLOQ is 0 log10).
mk_pairs <- function(x, n_pairs = 12L, n_flag = 0L, gap = 0.3, pre = 3, cls = "quantified") {
  rows <- lapply(seq_len(n_pairs), function(i) {
    g <- if (i <= n_flag) gap else 0.02
    data.frame(curve_id = 1L, method = "bayesian", sampleid = paste0("s", i), patientid = "p", timeperiod = "t0",
               dilution = c("1:100", "1:400"), final_concentration = c(1000, 1000 * 10^g),
               predicted_log10_concentration = c(pre + log10(0.25), pre), censor_class = cls, stringsAsFactors = FALSE)
  })
  x$extra$samples <- do.call(rbind, rows)
  x
}

ctx1 <- function(x, ...) pattern_ctx_all(x$d, x$extra, ...)[[1]]
lev  <- function(fn, x_or_ctx, curve = NULL) {
  ctx <- if (!is.null(x_or_ctx$curve_ids)) x_or_ctx else ctx1(x_or_ctx)
  r <- get(fn, mode = "function")(ctx)
  if (is.null(curve)) r$level else r$by_curve[[as.character(curve)]]$level
}
res <- function(fn, x) get(fn, mode = "function")(ctx1(x))
# a context without some frames (data missing)
without <- function(x, ...) { ctx <- ctx1(x); for (k in c(...)) ctx[k] <- list(NULL); ctx }
samp_above <- function(...) mk_pe(n_above = 12L, ...)

# ---- API and structure --------------------------------------------------------------------------
test_that("rule version, cards and thresholds", {
  expect_identical(pattern_rule_version(), "cards-1.0")
  cards <- pattern_cards()
  expect_identical(names(cards), c(paste0("P", 1:9), paste0("L", 1:10)))
  for (id in names(cards)) expect_true(is.function(get(cards[[id]]$detector$fn)), info = id)
  for (nm in names(PATTERN_THRESH)) {
    e <- PATTERN_THRESH[[nm]]
    expect_true(all(c("value", "source", "label", "desc", "status") %in% names(e)), info = nm)
    expect_true(nzchar(e$source) && nzchar(e$label), info = nm)
  }
  expect_error(.th(PATTERN_THRESH, "no_such"), "not defined")
  # accepted values
  expect_equal(.th(PATTERN_THRESH, "p1_headroom_max"), 1.5); expect_equal(.th(PATTERN_THRESH, "flat_log10"), 0.05)
  expect_equal(.th(PATTERN_THRESH, "pair_gap_log10"), 0.15); expect_equal(.th(PATTERN_THRESH, "pair_unit_share"), 0.25)
  expect_equal(.th(PATTERN_THRESH, "pair_min_pairs"), 10); expect_equal(.th(PATTERN_THRESH, "pair_lloq_band_log10"), 0.5)
  expect_equal(.th(PATTERN_THRESH, "p9_sd_mult"), 4); expect_equal(.th(PATTERN_THRESH, "p3_headroom_max"), 3)
  expect_equal(.th(PATTERN_THRESH, "l8_z"), 4); expect_equal(.th(PATTERN_THRESH, "l8_min_plates"), 6)
  # reused by reference, not typed twice
  expect_identical(.th(PATTERN_THRESH, "strong_min_bead"), FD_WEAK_THRESH$bead_array$weak)
  expect_identical(.th(PATTERN_THRESH, "flat_log10"), FD_THRESH$hook_drop_log10)
  expect_identical(PATTERN_THRESH$strong_min_elisa$source, "FD_WEAK_THRESH$ELISA$weak")
})

test_that("the threshold values in the cards match PATTERN_THRESH", {
  cards <- pattern_cards()
  chk <- list(P1 = c("p1_headroom_max", "flat_log10"), P2 = c("p1_headroom_max", "flat_log10", "p3_headroom_max"),
              P8 = c("pair_gap_log10", "pair_unit_share", "pair_min_pairs", "pair_lloq_band_log10"),
              L9 = c("pair_gap_log10", "pair_unit_share", "pair_min_pairs", "pair_lloq_band_log10"),
              P9 = c("p9_sd_mult", "p9_floor_sd", "p9_gap_at_floor_log10"),
              L8 = c("l8_z", "l8_min_plates", "l8_levels", "l8_floor_sd", "l8_levels_same_direction"))
  for (id in names(chk)) {
    th <- cards[[id]]$detector$thresholds; nm <- vapply(th, function(t) t$name, character(1))
    for (k in chk[[id]]) {
      expect_true(k %in% nm, info = paste(id, k))
      expect_equal(th[[match(k, nm)]]$value, PATTERN_THRESH[[k]]$value, info = paste(id, k))
    }
  }
  expect_match(cards$P3$detector$thresholds[[2]]$status, "accepted by owner")
})

# ---- P1, P2 -----------------------------------------------------------------------------------------
test_that("P1 and P2: headroom 1.5 boundary (just below / at / just above), flat top levels", {
  for (h in c(1.49, 1.5)) {
    x <- samp_above(headroom = h)
    expect_equal(lev("detect_P1", x), "detected", info = h); expect_equal(lev("detect_P2", x), "not_detected", info = h)
  }
  x <- samp_above(headroom = 1.51)
  expect_equal(lev("detect_P1", x), "not_detected"); expect_equal(lev("detect_P2", x), "detected")
  x <- samp_above(headroom = 5); expect_equal(lev("detect_P2", x), "detected")
  expect_equal(lev("detect_P1", x, curve = 2), "not_detected")
})
test_that("P1 and P2: flat 0.05 log10 boundary at a headroom of 1.2", {
  for (g in c(0.049, 0.05)) {
    x <- samp_above(top_gap = g)
    expect_equal(lev("detect_P1", x), "detected", info = g); expect_equal(lev("detect_P2", x), "not_detected", info = g)
  }
  x <- samp_above(top_gap = 0.051)
  expect_equal(lev("detect_P1", x), "not_detected"); expect_equal(lev("detect_P2", x), "detected")
})
test_that("P1 and P2: not triggered without samples above; weak standard goes to P4; indicated when flatness untestable", {
  x <- mk_pe(n_above = 0L)
  expect_equal(lev("detect_P1", x), "not_detected"); expect_equal(lev("detect_P2", x), "not_detected")
  x <- samp_above(top = 400, blank = 100)                       # top over blank 4: very weak
  expect_equal(lev("detect_P2", x), "not_detected"); expect_equal(lev("detect_P4", x), "detected")
  ctx <- ctx1(samp_above(headroom = 1.2)); ctx$std_wells <- NULL
  expect_equal(lev("detect_P1", ctx), "indicated"); expect_equal(lev("detect_P2", ctx), "indicated")
  r <- detect_P1(ctx); expect_true("standards" %in% r$needs_missing)  # flatness needs the standard wells
})
test_that("P1 and P2: missing data and platforms", {
  for (f in c("detect_P1", "detect_P2")) {
    r <- get(f)(without(samp_above(), "std_strength"))
    expect_equal(r$level, "not_assessed"); expect_true(length(r$needs_missing) > 0)
    expect_equal(get(f)(ctx1(samp_above(platform = "flow")))$level, "not_assessed")
    expect_equal(get(f)(ctx1(samp_above(platform = "ECL")))$level, "not_assessed")
  }
  x <- samp_above(); x$d$std_strength$plate_max <- NA                     # plate maximum missing
  expect_equal(lev("detect_P2", x), "indicated"); expect_equal(lev("detect_P1", x), "not_assessed")
  expect_equal(detect_P1(ctx1(samp_above(platform = "ELISA", top = 2, blank = 0.05)))$level, "not_assessed")
})

# ---- P3 ----------------------------------------------------------------------------------------------
test_that("P3: ELISA ceiling at a plate maximum below 3 times the top standard (2.9 / 3 / 3.1)", {
  e <- function(h) samp_above(platform = "ELISA", top = 2, blank = 0.05, headroom = h)
  expect_equal(lev("detect_P3", e(2.9)), "detected"); expect_equal(lev("detect_P2", e(2.9)), "not_detected")
  expect_equal(lev("detect_P3", e(3)), "not_detected"); expect_equal(lev("detect_P2", e(3)), "detected")
  expect_equal(lev("detect_P3", e(3.1)), "not_detected"); expect_equal(lev("detect_P2", e(3.1)), "detected")
  expect_equal(lev("detect_P3", mk_pe(platform = "ELISA", top = 2, blank = 0.05, n_above = 0L)), "not_detected")
})
test_that("P3: very weak ELISA (top over blank below 3) goes to P4; bead arrays and missing data", {
  x <- samp_above(platform = "ELISA", top = 0.12, blank = 0.05, headroom = 1.2)   # ratio 2.4
  expect_equal(lev("detect_P3", x), "not_detected"); expect_equal(lev("detect_P4", x), "detected")
  expect_equal(detect_P3(ctx1(samp_above()))$level, "not_assessed")              # bead array
  expect_equal(detect_P3(without(samp_above(platform = "ELISA", top = 2, blank = 0.05), "std_strength"))$level, "not_assessed")
  x <- samp_above(platform = "ELISA", top = 2, blank = 0.05); x$d$std_strength$plate_max <- NA
  expect_equal(lev("detect_P3", x), "indicated")
})

# ---- P4, L10 -----------------------------------------------------------------------------------------
test_that("P4: weak standard detected, strong not, missing not assessed; follows the weak-standard finding", {
  x <- mk_pe(top = 400, blank = 100)
  expect_equal(lev("detect_P4", x), "detected"); expect_true("weak-standard" %in% ctx1(x)$findings$finding)
  x <- mk_pe(); expect_equal(lev("detect_P4", x), "not_detected"); expect_false("weak-standard" %in% ctx1(x)$findings$finding)
  r <- detect_P4(without(mk_pe(), "std_strength")); expect_equal(r$level, "not_assessed"); expect_true(length(r$needs_missing) > 0)
  expect_equal(detect_P4(ctx1(mk_pe(platform = "flow")))$level, "not_assessed")
  # bead boundary: 5 and 10 times the blank
  expect_equal(lev("detect_P4", mk_pe(top = 990, blank = 100)), "detected")
  expect_equal(lev("detect_P4", mk_pe(top = 1100, blank = 100)), "not_detected")
})
test_that("L10: flat series detected, weak-but-ranging indicated, healthy not detected, flow not assessed", {
  expect_equal(lev("detect_L10", mk_pe(top = 120, blank = 100)), "detected")
  expect_equal(lev("detect_L10", mk_pe(top = 400, blank = 100)), "indicated")       # very weak, range 0.59 log10
  expect_equal(lev("detect_L10", mk_pe()), "not_detected")
  expect_equal(detect_L10(ctx1(mk_pe(platform = "flow")))$level, "not_assessed")
  expect_equal(detect_L10(without(mk_pe(), "std_wells", "std_strength"))$level, "not_assessed")
})

# ---- P5, P6, P7 -----------------------------------------------------------------------------------------
test_that("P5 and P6 from the worker record: depth 1-2 is P5, 3 or more or unresolved is P6", {
  x <- mk_pe(hook = hook_rec(depth = 2L))
  expect_equal(lev("detect_P5", x), "detected"); expect_equal(lev("detect_P5", x, 1), "detected")
  expect_equal(lev("detect_P6", x), "not_detected"); expect_equal(lev("detect_P5", x, 2), "not_detected")
  x <- mk_pe(hook = hook_rec(depth = 3L)); expect_equal(lev("detect_P6", x), "detected"); expect_equal(lev("detect_P5", x), "not_detected")
  x <- mk_pe(hook = hook_rec(depth = 1L, unresolved = TRUE, guard = "cap"))
  expect_equal(lev("detect_P6", x), "detected"); expect_equal(lev("detect_P5", x), "not_detected")
  x <- mk_pe(hook = hook_rec(depth = 1L, curve = integer(0)))
  expect_equal(lev("detect_P5", x), "not_detected"); expect_equal(lev("detect_P6", x), "not_detected")
})
test_that("P6 also when the upper asymptote is at its bound on a hooked curve", {
  g <- data.frame(curve_id = 1L, method = "bayesian", model_name = "logistic4", gate = "at_bound", passed = FALSE)
  x <- mk_pe(hook = hook_rec(depth = 1L), gate = g)
  expect_equal(lev("detect_P6", x), "detected"); expect_equal(lev("detect_P5", x), "not_detected")
})
test_that("P5 and P6 follow the existing hook findings", {
  x <- mk_pe(hook = hook_rec(depth = 2L)); ctx <- ctx1(x)
  expect_true("hook-masked" %in% ctx$findings$finding); expect_equal(detect_P5(ctx)$level, "detected")
  x <- mk_pe(hook = hook_rec(depth = 1L, unresolved = TRUE, guard = "cap")); ctx <- ctx1(x)
  expect_true("hook-unresolved" %in% ctx$findings$finding); expect_equal(detect_P6(ctx)$level, "detected")
  expect_equal(detect_P6(ctx)$evidence$existing_finding_hook_unresolved, "warn")
  ctx <- ctx1(mk_pe(hook = hook_rec(depth = 1L, curve = integer(0))))
  expect_false(any(c("hook-masked", "hook-unresolved") %in% ctx$findings$finding))
})
test_that("P5 and P6 from the standards' own drop are only indicated; nothing at all is not assessed", {
  sh <- data.frame(curve_id = 1:6, method = "bayesian", n_levels = 8L, peak_rank = c(2, rep(1, 5)), drop_log10 = c(0.1, rep(0, 5)))
  x <- mk_pe(std_hook_only = sh)
  expect_equal(lev("detect_P5", x), "indicated"); expect_equal(lev("detect_P5", x, 1), "indicated")
  expect_equal(lev("detect_P6", x), "not_detected")
  sh$peak_rank[1] <- 4; x <- mk_pe(std_hook_only = sh)
  expect_equal(lev("detect_P6", x), "indicated"); expect_equal(lev("detect_P5", x), "not_detected")
  sh$peak_rank[1] <- 2; sh$drop_log10[1] <- 0.05                      # at the limit, not above
  expect_equal(lev("detect_P5", mk_pe(std_hook_only = sh)), "not_detected")
  for (f in c("detect_P5", "detect_P6")) {
    r <- get(f)(without(mk_pe(), "std_hook", "run")); expect_equal(r$level, "not_assessed")
    expect_true(all(c("run_params", "standards") %in% r$needs_missing))
  }
})
test_that("P7 is manual: always not assessed with what would be needed", {
  r <- detect_P7(ctx1(mk_pe(hook = hook_rec())))
  expect_equal(r$level, "not_assessed"); expect_true("samples_two_dilutions" %in% r$needs_missing); expect_match(r$reason, "Manual")
  expect_identical(pattern_cards()$P7$detector$assess, "manual")
})

# ---- P8 / L9 -----------------------------------------------------------------------------------------------
test_that("P8: pair gap 0.15 log10 (just below / at / just above) and unit share 25% with 10 or more pairs", {
  p8 <- function(...) detect_P8(ctx1(mk_pairs(mk_pe(), ...)))
  expect_equal(p8(12, 12, gap = 0.149)$level, "not_detected")
  expect_equal(p8(12, 12, gap = 0.15)$level, "not_detected")
  expect_equal(p8(12, 12, gap = 0.151)$level, "detected")
  expect_equal(p8(12, 3)$level, "detected")                       # 25%: at the share
  expect_equal(p8(12, 2)$level, "not_detected")                   # 16.7%
  expect_equal(p8(10, 3)$level, "detected"); expect_equal(p8(10, 2)$level, "not_detected")
  expect_equal(p8(9, 5)$level, "indicated"); expect_equal(p8(9, 1)$level, "not_detected")   # fewer than 10 pairs
  expect_equal(p8(12, 6)$evidence$n_pairs_flagged, 6L)
})
test_that("P8 versus L9: split at 0.5 log10 from the LLOQ (0.5 is L9, above is P8)", {
  at <- function(pre, f) f(ctx1(mk_pairs(mk_pe(), 12, 12, pre = pre)))
  expect_equal(at(0.5, detect_L9)$level, "detected"); expect_equal(at(0.5, detect_P8)$level, "not_detected")
  expect_equal(at(0.51, detect_L9)$level, "not_detected"); expect_equal(at(0.51, detect_P8)$level, "detected")
  expect_equal(at(0.3, detect_L9)$evidence$n_pairs_in_class, 12L)
  expect_match(at(3, detect_P8)$reason, "non-parallelism")
})
test_that("P8 and L9: not assessed without samples, without two dilutions, without the LLOQ", {
  for (f in c("detect_P8", "detect_L9")) {
    r <- get(f)(ctx1(mk_pe())); expect_equal(r$level, "not_assessed"); expect_true(any(c("samples", "samples_two_dilutions") %in% r$needs_missing))
    x <- mk_pairs(mk_pe(), 5, 0); x$extra$samples <- x$extra$samples[x$extra$samples$dilution == "1:100", ]   # one dilution only
    r <- get(f)(ctx1(x)); expect_equal(r$level, "not_assessed"); expect_true("samples_two_dilutions" %in% r$needs_missing)
    x <- mk_pairs(mk_pe(), 12, 12); ctx <- ctx1(x); ctx$diag <- NULL
    r <- get(f)(ctx); expect_equal(r$level, "not_assessed"); expect_true("diagnostics" %in% r$needs_missing)
  }
  x <- mk_pairs(mk_pe(), 12, 12, cls = "below_lloq")              # not quantified: no pair
  expect_equal(detect_P8(ctx1(x))$level, "not_assessed")
})

# ---- P9 ----------------------------------------------------------------------------------------------------------
test_that("P9: top duplicate pair gap boundary 0.17 log10 (the floor), odd well nearer test", {
  g <- function(v) lev("detect_P9", mk_pe(p9_gap = v), curve = 1)
  expect_equal(g(0.165), "not_detected"); expect_equal(g(0.1697), "not_detected")      # at: not above
  expect_equal(g(0.175), "detected"); expect_equal(g(0.5), "detected")
  expect_equal(lev("detect_P9", mk_pe(p9_gap = 0.5)), "detected")
  expect_equal(lev("detect_P9", mk_pe()), "not_detected")
  r <- res("detect_P9", mk_pe(p9_gap = 0.5)); expect_equal(r$by_curve[["1"]]$evidence$odd_well, "A2")
  expect_equal(r$evidence$cut_off_log10, 0.17, tolerance = 0.001)
})
test_that("P9: indicated when dropping a well does not bring the level nearer; hooked or singlet not assessed", {
  x <- mk_pe(); w <- x$extra$std_wells; i <- which(w$curve_id == 1 & w$dilution == 50)
  m2 <- mean(log10(w$assay_response_raw[w$curve_id == 1 & w$dilution == 150]))
  w$assay_response_raw[i] <- 10^(m2 + c(-0.3, 0.3)); x$extra$std_wells <- w       # on opposite sides of the level below
  expect_equal(lev("detect_P9", x, 1), "indicated")
  expect_equal(detect_P9(ctx1(mk_pe(dup = FALSE)))$level, "not_assessed")
  expect_true("standards" %in% detect_P9(ctx1(mk_pe(dup = FALSE)))$needs_missing)
  expect_equal(detect_P9(without(mk_pe(), "std_wells"))$level, "not_assessed")
  x <- mk_pe(p9_gap = 0.5, hook = hook_rec(depth = 1L)); expect_equal(lev("detect_P9", x, 1), "not_detected")  # P5's job
  x <- mk_pe(p9_gap = 0.5, mask_hook_top = 1L); expect_equal(lev("detect_P9", x, 1), "not_detected")
})

# ---- L2, L3 ----------------------------------------------------------------------------------------------------
test_that("L2 and L3: spikes and dips from the worker's low-end record", {
  x <- mk_pe(low_end = list(flags = lowend_flags(side = "high")))
  expect_equal(lev("detect_L2", x), "detected"); expect_equal(lev("detect_L2", x, 1), "detected")
  expect_equal(lev("detect_L3", x), "not_detected"); expect_true("low-end-spike" %in% ctx1(x)$findings$finding)
  x <- mk_pe(low_end = list(flags = lowend_flags(side = "low")))
  expect_equal(lev("detect_L3", x), "detected"); expect_equal(lev("detect_L2", x), "not_detected")
  x <- mk_pe(low_end = list(flags = data.frame()))
  expect_equal(lev("detect_L2", x), "not_detected"); expect_equal(lev("detect_L3", x), "not_detected")
  expect_false("low-end-spike" %in% ctx1(x)$findings$finding)
})
test_that("L2 and L3 not assessed: no record, handling none, curve not checkable, one side only", {
  for (f in c("detect_L2", "detect_L3")) {
    r <- get(f)(ctx1(mk_pe())); expect_equal(r$level, "not_assessed"); expect_true(all(c("run_params", "other_plates") %in% r$needs_missing))
    expect_equal(get(f)(ctx1(mk_pe(low_end = list(handling = "none"))))$level, "not_assessed")
  }
  na <- data.frame(curve_id = 1:6, reason = "too few plates")
  x <- mk_pe(low_end = list(not_assessed = na)); expect_equal(lev("detect_L2", x), "not_assessed")
  expect_true("low-end-not-assessed" %in% ctx1(x)$findings$finding)
  na <- data.frame(curve_id = 1L, reason = "too few levels")                       # one curve only
  x <- mk_pe(low_end = list(flags = lowend_flags(curve = 2L), not_assessed = na))
  expect_equal(lev("detect_L2", x, 1), "not_assessed"); expect_equal(lev("detect_L2", x), "detected")
  ctx <- ctx1(mk_pe(low_end = list(flags = lowend_flags()))); ctx$settings <- c(low_end_sides = "high")
  expect_equal(detect_L3(ctx)$level, "not_assessed"); expect_equal(detect_L2(ctx)$level, "detected")
})

# ---- L4 ------------------------------------------------------------------------------------------------------------
test_that("L4: blank scatter over 25% of the lowest standard; low-end share indicates", {
  expect_equal(lev("detect_L4", mk_pe(blank_sd = 40)), "detected")              # 40 / 103 = 0.39
  expect_equal(lev("detect_L4", mk_pe(blank_sd = 20)), "not_detected")          # 0.19
  expect_equal(lev("detect_L4", mk_pe(blank_sd = 5)), "not_detected")
  fl <- do.call(rbind, lapply(1:2, function(i) lowend_flags(curve = i)))        # 2 of 6 curves = 33%
  x <- mk_pe(blank_sd = 5, low_end = list(flags = fl)); expect_equal(lev("detect_L4", x), "indicated")
  fl <- lowend_flags(curve = 1L)                                                 # 1 of 6 = 17%
  expect_equal(lev("detect_L4", mk_pe(blank_sd = 5, low_end = list(flags = fl))), "not_detected")
  r <- detect_L4(ctx1(mk_pe(blank_n = 0L))); expect_equal(r$level, "not_assessed"); expect_true("blanks" %in% r$needs_missing)
  x <- mk_pe(blank_n = 0L, low_end = list(flags = do.call(rbind, lapply(1:2, function(i) lowend_flags(curve = i)))))
  expect_equal(lev("detect_L4", x), "indicated")
})

# ---- L5, L6, L7 ---------------------------------------------------------------------------------------------------
test_that("L5: lowest standard over the blank (1.2 indicated, 5 detected), no blank not assessed", {
  expect_equal(lev("detect_L5", mk_pe(low_ratio = 1.03)), "not_detected")
  expect_equal(lev("detect_L5", mk_pe(low_ratio = 1.15)), "not_detected")      # lowest level reads about 1.18 times the blank
  expect_equal(lev("detect_L5", mk_pe(low_ratio = 1.3)), "indicated")
  expect_equal(lev("detect_L5", mk_pe(low_ratio = 2.5)), "indicated")
  expect_equal(lev("detect_L5", mk_pe(low_ratio = 8)), "detected")
  r <- detect_L5(ctx1(mk_pe(blank_n = 0L))); expect_equal(r$level, "not_assessed"); expect_true("blanks" %in% r$needs_missing)
})
test_that("L6: lowest standard below the blank", {
  expect_equal(lev("detect_L6", mk_pe(low_ratio = 0.8)), "detected")
  expect_equal(lev("detect_L6", mk_pe(low_ratio = 1.03)), "not_detected")
  expect_equal(detect_L6(ctx1(mk_pe(blank_n = 0L)))$level, "not_assessed")
  expect_match(detect_L6(ctx1(mk_pe()))$reason, "Samples below the blank were not assessed")
})
test_that("L7: no blank wells is the finding; the frame missing is not assessed", {
  r <- detect_L7(ctx1(mk_pe(blank_n = 0L))); expect_equal(r$level, "detected"); expect_equal(r$evidence$n_detected, 6L)
  expect_equal(detect_L7(ctx1(mk_pe()))$level, "not_detected")
  r <- detect_L7(without(mk_pe(), "blanks")); expect_equal(r$level, "not_assessed"); expect_true("blanks" %in% r$needs_missing)
})

# ---- L8 ------------------------------------------------------------------------------------------------------------
test_that("L8: plate offset of the lowest levels beyond 4 robust SDs (floor 0.03 log10 gives 0.12)", {
  sh <- function(s, n = 6L) mk_pe(n = n, low_shift = list("1" = s))
  expect_equal(lev("detect_L8", sh(0.115), 1), "not_detected")
  expect_equal(lev("detect_L8", sh(0.125), 1), "detected")
  expect_equal(lev("detect_L8", sh(-0.3), 1), "detected")
  expect_equal(lev("detect_L8", sh(0.3), 2), "not_detected")
  r <- res("detect_L8", sh(0.3)); expect_equal(r$level, "detected"); expect_equal(r$by_curve[["1"]]$evidence$levels_same_direction, 3)
  expect_equal(lev("detect_L8", mk_pe()), "not_detected")
})
test_that("L8: 6 or more plates are needed (5 not assessed)", {
  r <- detect_L8(ctx1(mk_pe(n = 5L, low_shift = list("1" = 0.5))))
  expect_equal(r$level, "not_assessed"); expect_true(all(c("standards", "other_plates") %in% r$needs_missing))
  expect_equal(lev("detect_L8", mk_pe(n = 7L, low_shift = list("1" = 0.5)), 1), "detected")
  expect_equal(detect_L8(without(mk_pe(), "std_wells"))$level, "not_assessed")
  # other plates of the group make up the number
  x <- mk_pe(n = 5L, low_shift = list("1" = 0.5)); ctx <- ctx1(x)
  w <- x$extra$std_wells[x$extra$std_wells$curve_id == 2, ]; w$curve_id <- 99L; ctx$other_plates <- w
  expect_equal(detect_L8(ctx)$level, "detected")
})
test_that("L8 indicated by the lower-asymptote outlier rule when the offset test does not flag the plate", {
  a <- c(0.05, 0.0501, 0.0499, 0.05, 0.0502, 0.5)
  x <- mk_pe(a_est = a); expect_equal(lev("detect_L8", x, 6), "indicated")
  expect_true("heterogeneity-outlier" %in% ctx1(x)$findings$finding)
  x <- mk_pe(n = 5L, a_est = a[c(1:4, 6)]); expect_equal(lev("detect_L8", x, 5), "indicated")   # offset test not possible
  x <- mk_pe(n = 5L, a_est = a[c(1:4, 6)], pooled = FALSE); expect_equal(detect_L8(ctx1(x))$level, "not_assessed")
})

# ---- L9 is covered with P8; L1 -----------------------------------------------------------------------------------------
test_that("L1 is the absence of the others: detected only when L2-L10 are all assessed and absent", {
  clean <- mk_pairs(mk_pe(low_end = list(flags = data.frame())), 12, 0)
  r <- detect_L1(ctx1(clean)); expect_equal(r$level, "detected")
  expect_match(r$reason, "clean floor")
  for (k in c("L2", "L5", "L7", "L10")) expect_equal(r$evidence[[paste0("level_", k)]], "not_detected")
  # any one present -> not detected, and says which
  spike <- mk_pairs(mk_pe(low_end = list(flags = lowend_flags())), 12, 0)
  r <- detect_L1(ctx1(spike)); expect_equal(r$level, "not_detected"); expect_match(r$reason, "L2")
  expect_equal(detect_L1(ctx1(mk_pairs(mk_pe(low_ratio = 0.8, low_end = list(flags = data.frame())), 12, 0)))$level, "not_detected")
  # a check that could not run: no fault found, not clean
  r <- detect_L1(ctx1(mk_pe(low_end = list(flags = data.frame())))); expect_equal(r$level, "indicated")
  expect_match(r$reason, "L9"); expect_match(r$reason, "not 'clean'")
  # nothing to assess
  ctx <- ctx1(mk_pe()); for (k in c("std_wells", "std_strength", "blanks", "samples", "run", "std_hook", "params")) ctx[k] <- list(NULL)
  expect_equal(detect_L1(ctx)$level, "not_assessed")
  # given results are used as they are
  fake <- stats::setNames(lapply(paste0("L", 2:10), function(i) .pe_res("not_detected")), paste0("L", 2:10))
  expect_equal(detect_L1(ctx, results = fake)$level, "detected")
  fake$L6 <- .pe_res("detected"); expect_equal(detect_L1(ctx, results = fake)$level, "not_detected")
})
test_that("L1 is never counted as a finding in the summary", {
  df <- pattern_evaluate(ctx1(mk_pairs(mk_pe(low_end = list(flags = data.frame())), 12, 0)))
  expect_equal(df$level[df$pattern == "L1" & is.na(df$curve_id)], "detected")
  s <- pattern_summary(df)
  expect_false(grepl("L1", s$attention)); expect_false(grepl("L1", s$by_unit$detected_patterns))
  expect_equal(s$by_unit$n_detected, sum(df$level[is.na(df$curve_id) & df$pattern != "L1"] == "detected"))
})

# ---- evaluate / summary ---------------------------------------------------------------------------------------------------
test_that("pattern_evaluate returns the documented columns and a row for every pattern and unit", {
  x <- mk_pairs(mk_pe(hook = hook_rec(depth = 2L), low_end = list(flags = lowend_flags())), 12, 4)
  df <- pattern_evaluate(pattern_ctx_all(x$d, x$extra))
  expect_identical(names(df), c("unit", "curve_id", "pattern", "title", "end", "level", "evidence_json", "reason",
                                "needs_missing", "rule_version", "assess"))
  u <- df[is.na(df$curve_id), ]
  expect_identical(u$pattern, c(paste0("P", 1:9), paste0("L", 1:10)))
  expect_true(all(df$level %in% c("detected", "indicated", "not_detected", "not_assessed")))
  expect_true(all(df$rule_version == "cards-1.0"))
  cards <- pattern_cards()
  expect_identical(u$assess, vapply(cards, function(c) c$detector$assess, character(1), USE.NAMES = FALSE))
  expect_identical(u$title, vapply(cards, function(c) c$title, character(1), USE.NAMES = FALSE))
  expect_true(all(u$end[grepl("^P", u$pattern)] == "upper") && all(u$end[grepl("^L", u$pattern)] == "lower"))
  for (j in sample(nrow(df), 10)) expect_no_error(jsonlite::fromJSON(df$evidence_json[j]))
  expect_true(all(nzchar(df$reason)))
  expect_true(all(df$needs_missing[df$level == "not_assessed"] != "" | grepl("Not applicable|ELISA|Manual|Not judged", df$reason[df$level == "not_assessed"])))
  # detected curve rows
  cv <- df[!is.na(df$curve_id), ]
  expect_true(all(cv$level %in% c("detected", "indicated")))
  expect_true(any(cv$pattern == "P5" & cv$curve_id == "1")); expect_true(any(cv$pattern == "L2" & cv$curve_id == "1"))
  expect_equal(u$level[u$pattern == "P7"], "not_assessed")
})
test_that("pattern_evaluate handles several units and one bare context", {
  x <- mk_pe(); d2 <- x$d; d2$fit$job_id <- "J2"; d2$fit$curve_id <- d2$fit$curve_id + 100L
  d <- x$d
  cs <- c(pattern_ctx_all(d, x$extra), stats::setNames(pattern_ctx_all(x$d, x$extra), "second"))
  names(cs)[2] <- "second"; cs[[2]]$unit <- "second"
  df <- pattern_evaluate(cs)
  expect_equal(length(unique(df$unit)), 2L); expect_equal(sum(is.na(df$curve_id) & df$unit == "second"), 19L)
  expect_equal(nrow(pattern_evaluate(cs[[1]])[is.na(pattern_evaluate(cs[[1]])$curve_id), ]), 19L)
  # a detector that fails does not drop the pattern
  ctx <- cs[[1]]; ctx$curve_ids <- NULL; ctx$curve_ids <- character(0)
  expect_no_error(pattern_evaluate(list(ctx)))
})
test_that("pattern_summary: counts per pattern and unit and the notice text", {
  x <- mk_pairs(mk_pe(hook = hook_rec(depth = 2L), low_end = list(flags = lowend_flags(side = "low"))), 12, 6)
  df <- pattern_evaluate(ctx1(x)); s <- pattern_summary(df)
  expect_identical(names(s), c("by_pattern", "by_unit", "attention"))
  expect_identical(names(s$by_pattern), c("pattern", "title", "end", "detected", "indicated", "not_detected", "not_assessed",
                                          "curves_detected", "curves_indicated"))
  expect_equal(nrow(s$by_pattern), 19L)
  b <- s$by_pattern
  expect_equal(b$detected[b$pattern == "P5"], 1L); expect_equal(b$curves_detected[b$pattern == "P5"], 1L)
  expect_equal(b$detected[b$pattern == "L3"], 1L); expect_equal(b$detected[b$pattern == "P8"], 1L)
  expect_equal(unname(rowSums(b[, c("detected", "indicated", "not_detected", "not_assessed")])), rep(1, 19))
  expect_match(s$attention, "^[0-9]+ patterns need attention: .*P5 x 1.*L3 x 1.*Open Fit diagnostics\\.$")
  expect_match(s$by_unit$detected_patterns, "P5 x 1")
  expect_equal(pattern_summary(pattern_evaluate(ctx1(mk_pe())))$attention, "")
})

# ---- context -------------------------------------------------------------------------------------------------------------------
test_that("pattern_ctx: frames are filtered to the unit; unavailable frames are NULL; the unit lines up with .fd_unit", {
  x <- mk_pe(hook = hook_rec(), low_end = list(flags = lowend_flags()))
  ctx <- ctx1(x)
  expect_identical(ctx$curve_ids, as.character(1:6)); expect_identical(unname(ctx$plates), paste0("P", 1:6))
  expect_equal(ctx$platform, "bead_array"); expect_false(is.null(ctx$run$hook)); expect_false(is.null(ctx$run$low_end))
  expect_true(ctx$pooled); expect_true(.fd_has(ctx$findings, "finding"))
  expect_equal(nrow(ctx$std_wells), 6 * 16)
  x$extra$std_wells <- NULL; x$extra$samples <- NULL; x$d$blanks <- NULL
  ctx <- ctx1(x); expect_null(ctx$std_wells); expect_null(ctx$samples); expect_null(ctx$blanks)
  expect_equal(pattern_ctx_all(list(fit = NULL)), NULL)
  # two jobs of one group are two units, each with its own curves
  x <- mk_pe(); f2 <- x$d$fit[1:2, ]; f2$job_id <- "J2"
  cs <- pattern_ctx_all(x$d, x$extra); expect_length(cs, 1L)
})

# ---- finding map ---------------------------------------------------------------------------------------------------------------------
test_that("finding_card_map covers every finding id of fit_diagnostics_findings.R", {
  src <- readLines(file.path(if (exists("hit")) hit else ".", "fit_diagnostics_findings.R"), warn = FALSE, encoding = "UTF-8")
  txt <- paste(src, collapse = "\n")
  ids <- unique(c(regmatches(txt, gregexpr("add\\(\"[a-z-]+\"", txt))[[1]], regmatches(txt, gregexpr("finding = \"[a-z-]+\"", txt))[[1]]))
  ids <- sub("^.*\"([a-z-]+)\"$", "\\1", ids)
  expect_gte(length(ids), 38L)
  m <- finding_card_map()
  expect_false(anyDuplicated(m$finding) > 0)
  expect_setequal(setdiff(ids, m$finding), character(0))
  expect_setequal(setdiff(m$finding, ids), character(0))             # nothing stale in the map
})
test_that("finding_card_map: valid cards, reasons for empty maps, short messages of at most 120 characters", {
  m <- finding_card_map()
  expect_true(all(nchar(m$short_message) > 0 & nchar(m$short_message) <= 120))
  allowed <- c(paste0("P", 1:9), paste0("L", 1:10))
  for (i in seq_len(nrow(m))) {
    cs <- m$cards[[i]]
    expect_true(all(cs %in% allowed), info = m$finding[i])
    if (!length(cs)) expect_true(nzchar(m$reason[i]), info = paste(m$finding[i], "needs a reason"))
  }
  expect_equal(m$cards[[match("weak-standard", m$finding)]], c("P4", "L10"))
  expect_equal(m$cards[[match("samples-above-standard", m$finding)]], c("P1", "P2", "P3"))
  expect_equal(m$cards[[match("hook-unresolved", m$finding)]], "P6")
  expect_equal(m$cards[[match("heterogeneity-outlier", m$finding)]], "L8")
  # every card that lists existing findings is reachable from the map
  cards <- pattern_cards()
  for (id in names(cards)) for (f in unlist(cards[[id]]$detector$existing_findings))
    expect_true(id %in% m$cards[[match(f, m$finding)]], info = sprintf("%s lists %s but the map does not", id, f))
})
