# =============================================================================
# fit_diag_display.R  --  what the report, strip and overview need to DISPLAY a stored check
#
# The fit diagnostics are calculated by the compute service (curveRpatterns) and stored; the app only
# reads and shows them. This file holds the small, pure pieces of the old in-app engine that display code
# still needs: the pattern ids and thresholds the report prints, the weak-standard summary over the stored
# standard-strength tables, the key-number list, the report format version, the card and finding-card
# files, and a few helpers. Nothing here reads a database or fits anything.
#
# The card YAML files (help/patterns) are still read here (pattern_cards(), finding_card_map()) for the card
# text and the help topics; the stored card library (calib_diag_card) carries the same text.
# =============================================================================

.fd_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a

.fd_has <- function(x, cols = NULL) is.data.frame(x) && nrow(x) > 0L && all(cols %in% names(x))

.fd_n  <- function(x) suppressWarnings(as.numeric(x))

.fd_fmt <- function(x, digits = 4) {
  x <- .fd_n(x)
  vapply(x, function(v) if (is.na(v)) "NA" else trimws(formatC(signif(v, digits), format = "fg", digits = digits)),
         character(1))
}

.fd_sev_rank <- function(s) match(s, c("info", "warn", "error"), nomatch = 0L)

FD_LEVEL_RANK <- c(detected = 4L, indicated = 3L, not_detected = 2L, not_assessed = 1L)

# The key number of a fired pattern, as "name = value", from the strongest curve row
# (else the unit row).
FD_PATTERN_KEYS <- c(P1 = "plate_headroom_x", P2 = "plate_headroom_x", P3 = "plate_headroom_x",
                     P4 = "signal_to_blank_x", P5 = "levels_affected", P6 = "levels_affected",
                     P8 = "share_flagged", L9 = "share_flagged", P9 = "pair_gap_log10",
                     L2 = "robust_sd", L3 = "robust_sd", L4 = "blank_sd_over_lowest",
                     L5 = "lowest_over_blank_x", L6 = "lowest_standard", L7 = "blank_wells",
                     L8 = "robust_z", L10 = "signal_range_log10")

# ---- patterns, cards and short messages ----------------------------------------
# The three-layer report and the notice read the stored pattern results (calib_diag_*);
# pattern_summary, finding_card_map and pattern_cards below only format and describe them.
FD_REPORT_VERSION <- "fit-diagnostics-report/3.0"

# Settings that change what a fit means (and so whether two fits are comparable).
FD_SETTINGS <- c("is_log_response", "is_log_independent", "model_form_list", "apply_prozone",
                 "blank_option", "adapt_delta", "bayes_chains", "bayes_warmup", "bayes_sampling",
                 "bayes_single_plate", "pcov_threshold", "include_measurement_error",
                 "noise_model", "hook_handling", "hook_mask_sd", "hook_mask_max_levels",
                 "low_end_handling", "low_end_sd", "low_end_min_sd", "low_end_levels",
                 "low_end_sides", "low_end_max_per_curve", "low_end_min_plates",
                 "group_scale_rule", "group_scale_max_plates",
                 "posterior_estimates", "posterior_zero_prob", "posterior_min_samples")

FD_THRESH <- list(
  rhat_warn = 1.01, rhat_err = 1.05,     # split R-hat
  ess_warn = 400, ess_err = 100,         # min bulk/tail effective sample size
  ebfmi_warn = 0.3,
  div_pct_err = 1,                       # % divergent draws that makes it an error
  big_group = 8L,                        # pooled plates at/after which size is mentioned
  outlier_z = 3.5, outlier_min_plates = 5L,
  d_spread_warn = 0.5,                   # (max-min)/median|d| across plates
  c_spread_warn = 1.0,                   # range of inflection c, fit-scale units
  rel_se_warn = 0.5,                     # SE/|estimate| of a plate parameter
  hyper_cv_warn = 0.5,                   # sigma_d / |mu_d|
  nu_warn = 3, nu_info = 6,              # Student-t df (bounded below at 2): ~2 = likelihood absorbing misfit
  hess_cond_warn = 1e8,                  # frequentist vcov condition number
  blank_sd_frac = 0.25,                  # blank SD / lowest raw standard: low end near background
  hook_drop_log10 = 0.05,                # top standard level this far below the peak (log10, ~11%):
                                         # a hook, for runs without the worker's own detection
  # Weak standard: per-platform cut-offs are in FD_WEAK_THRESH below.
  weak_unit_share = 0.5                  # share of a unit's plates that makes it 'warn'
                                         # ('error' when that share is very weak)
)

# Weak standard (help: data.results.weak_standard; evidence:
# data.results.weak_standard.evidence). Per plate, on the raw response:
#   very_weak / weak   top standard / blank below these: very weak / weak signal
#   above_info / _warn share of the plate's samples above the top standard
#   headroom           with samples above: plate max / top standard at or above
#                      this = the standard is below the samples (weak); below it
#                      = the samples are simply above a good standard (dilute)
# Set from every standard curve in the I-SPI database (2026-11): on bead arrays
# curve quality rises steeply to ~10x and is poor below 5x; curves break down past
# 30% of samples above; dynamic range halves from 10x headroom. Absorbance tops
# out by nature (ELISA: samples above the standard are an assay ceiling). Flow
# cytometry and ECL have no thresholds yet (no outcome data): not judged.
FD_WEAK_THRESH <- list(
  bead_array = list(very_weak = 5, weak = 10, above_info = 0.10, above_warn = 0.30, headroom = 10),
  ELISA      = list(very_weak = 3, weak = 5,  above_info = 0.10, above_warn = NA,   headroom = Inf)
)

# Experiment-level view of the weak-standard check: one row per (feature,
# antigen, standard source), plates counted once even when both engines fitted
# them. verdict, first that applies (share = weak_unit_share of the plates):
# not judged (no thresholds for the platform) | very weak standard | weak
# standard | assay ceiling (ELISA) or samples above standard (bead) at that share
# | weak on some plates | ceiling / samples above on some plates | ok.
# NULL when nothing was measured.
FD_WEAK_VERDICTS <- c("very weak standard", "weak standard", "weak on some plates",
                      "assay ceiling", "samples above standard", "ceiling on some plates",
                      "samples above on some plates", "not judged", "ok")

# ---- cards -------------------------------------------------------------------------
PATTERN_IDS <- c(paste0("P", 1:9), paste0("L", 1:10))

# ---- accepted thresholds ---------------------------------------------------------
# Every cut-off of the accepted threshold proposals. One entry per number:
#   value   the number            source  where it lives (FD_THRESH$..., FD_WEAK_THRESH$...
#   label   evidence label        desc    meaning        status  who accepted it
# Numbers that already exist in FD_THRESH are taken from there by
# reference (never typed twice).
.pt <- function(value, source, desc, label = "Convention", status = "accepted by owner")
  list(value = value, source = source, label = label, desc = desc, status = status)

# Value of one threshold (stops with a clear message when the name is wrong).
.th <- function(thresh, name) {
  e <- thresh[[name]]
  if (is.null(e)) stop(sprintf("threshold '%s' is not defined in PATTERN_THRESH", name))
  e$value
}

PATTERN_THRESH <- list(
  # P1 versus P2 (proposal a)
  p1_headroom_max  = .pt(1.5, "convention", "Plate maximum no more than this multiple of the top standard: P1 (with flat top levels)"),
  flat_log10       = .pt(FD_THRESH$hook_drop_log10, "FD_THRESH$hook_drop_log10",
                         "Top two included standard levels within this many log10 of each other: flat"),
  p2_headroom_max_bead = .pt(FD_WEAK_THRESH$bead_array$headroom, "FD_WEAK_THRESH$bead_array$headroom",
                         "Bead array: plate maximum below this multiple of the top standard (otherwise weak standard, P4)"),
  strong_min_bead  = .pt(FD_WEAK_THRESH$bead_array$weak, "FD_WEAK_THRESH$bead_array$weak",
                         "Bead array: top standard at least this multiple of the blank is a strong standard"),
  strong_min_elisa = .pt(FD_WEAK_THRESH$ELISA$weak, "FD_WEAK_THRESH$ELISA$weak",
                         "ELISA: top standard at least this multiple of the blank is a strong standard"),
  above_info_bead  = .pt(FD_WEAK_THRESH$bead_array$above_info, "FD_WEAK_THRESH$bead_array$above_info",
                         "Share of samples above the top standard that raises the finding (bead array)"),
  above_info_elisa = .pt(FD_WEAK_THRESH$ELISA$above_info, "FD_WEAK_THRESH$ELISA$above_info",
                         "Share of samples above the top standard that raises the finding (ELISA)"),
  above_warn_bead  = .pt(FD_WEAK_THRESH$bead_array$above_warn, "FD_WEAK_THRESH$bead_array$above_warn",
                         "Share of samples above on one plate that counts toward a warning (bead array)"),
  weak_unit_share  = .pt(FD_THRESH$weak_unit_share, "FD_THRESH$weak_unit_share",
                         "Share of a unit's plates that makes the weak-standard finding a warning or an error"),
  # P3 (proposal d)
  p3_headroom_max  = .pt(3, "convention", "ELISA: plate maximum below this multiple of the top standard is an absorbance ceiling (P3)"),
  # P4 / L10
  very_weak_bead   = .pt(FD_WEAK_THRESH$bead_array$very_weak, "FD_WEAK_THRESH$bead_array$very_weak", "Bead array: top standard over blank below this is very weak"),
  weak_bead        = .pt(FD_WEAK_THRESH$bead_array$weak, "FD_WEAK_THRESH$bead_array$weak", "Bead array: top standard over blank below this is weak"),
  very_weak_elisa  = .pt(FD_WEAK_THRESH$ELISA$very_weak, "FD_WEAK_THRESH$ELISA$very_weak", "ELISA: top standard over blank below this is very weak (routed to P4)"),
  weak_elisa       = .pt(FD_WEAK_THRESH$ELISA$weak, "FD_WEAK_THRESH$ELISA$weak", "ELISA: top standard over blank below this is weak"),
  l10_signal_range_log10 = .pt(0.5, "guide Section 5, pattern L10", "Standard series whose top-to-bottom range is below this many log10 is flat (L10)",
                               label = "Convention", status = "accepted by owner (guide value)"),
  # P5 / P6
  hook_drop_log10  = .pt(FD_THRESH$hook_drop_log10, "FD_THRESH$hook_drop_log10",
                         "Top standard level this far below the peak (log10) is a hook, when the worker record is absent"),
  hook_levels_max  = .pt(2L, "guide Section 5, pattern P5", "A hook of at most this many top levels is P5 (shallow)", status = "accepted by owner (guide value)"),
  hook_levels_deep = .pt(3L, "guide Section 5, pattern P6", "A hook of this many top levels or more is P6 (deep)", status = "accepted by owner (guide value)"),
  # P8 / L9 (proposal b)
  pair_gap_log10   = .pt(0.15, "convention", "More dilute reading higher than the more concentrated one by more than this (log10, dilution-corrected)"),
  pair_unit_share  = .pt(0.25, "convention", "A unit is flagged when this share of its pairs (or more) exceed the gap"),
  pair_min_pairs   = .pt(10L, "convention", "... and it holds at least this many pairs"),
  pair_lloq_band_log10 = .pt(0.5, "convention", "A more dilute reading within this many log10 of the LLOQ places the pair at the low end (L9); otherwise P8"),
  # P9 (proposal c)
  p9_sd_mult       = .pt(4, "convention", "A top duplicate pair differing by more than this many pair-noise SDs is aberrant"),
  p9_floor_sd      = .pt(0.03, "convention", "Floor of the pair-noise SD (log10), the same floor as the low-end rule (setting low_end_min_sd)"),
  p9_gap_at_floor_log10 = .pt(0.17, "convention", "Resulting cut-off at the floor, 4 x sqrt(2) x 0.03 = 0.1697 (the exact value is used)"),
  # L8 (proposal e)
  l8_z             = .pt(4, "convention", "Plate offset of the lowest levels beyond this many robust SDs of the plate offsets"),
  l8_min_plates    = .pt(6L, "convention", "Plates sharing the series needed (the same as low_end_min_plates)"),
  l8_levels        = .pt(3L, "setting low_end_levels", "Most dilute levels examined"),
  l8_floor_sd      = .pt(0.03, "convention", "Floor on the robust SD of the plate offsets (log10)"),
  l8_levels_same_direction = .pt(2L, "convention", "At least this many of the levels move in the direction of the offset"),
  outlier_z        = .pt(FD_THRESH$outlier_z, "FD_THRESH$outlier_z", "Robust z of a plate's lower asymptote (existing heterogeneity rule)"),
  outlier_min_plates = .pt(FD_THRESH$outlier_min_plates, "FD_THRESH$outlier_min_plates", "Plates needed before an outlier is judged (existing rule)"),
  # L2 / L3 / L4
  low_end_warn_share = .pt(0.25, "code .fd_unit (low-end-spike warning share)", "Share of curves with a flagged dilute-end well that makes a warning", status = "existing rule"),
  blank_sd_frac    = .pt(FD_THRESH$blank_sd_frac, "FD_THRESH$blank_sd_frac", "Blank SD over the lowest raw standard above this: low end near background (L4)"),
  # L5 / L6
  l5_lowest_over_blank = .pt(1.2, "guide Section 5, pattern L5", "Lowest standard more than this multiple of the blank: the series stops above the blank (indicated)",
                             status = "accepted by owner (guide value)"),
  l5_lowest_over_blank_strong = .pt(5, "guide Section 5, pattern L5", "... more than this multiple of the blank: detected",
                                    status = "accepted by owner (guide value); split between indicated and detected is an implementation choice"),
  l6_lowest_vs_blank = .pt(1, "guide Section 5, pattern L6", "Lowest standard below this multiple of the blank: reads below the blank",
                           status = "accepted by owner (guide value)")
)

# Folder of the pattern cards (src/help/patterns), found from the working directory.
.pe_card_dir <- function(dir = NULL) {
  if (!is.null(dir)) return(dir)
  cand <- c("help/patterns", "src/help/patterns", "../help/patterns", "../src/help/patterns")
  hit <- cand[dir.exists(cand)][1]
  if (is.na(hit)) stop("pattern_cards(): cannot find help/patterns (run from src/ or pass dir)")
  hit
}

# pattern_cards(dir): reads and validates the 19 cards. Returns a named list
# (P1..P9, L1..L10) of the parsed YAML. Stops when a file is missing, an id does
# not match its file, a detector function does not exist, or an assess value is
# not one of auto / partial / manual.
pattern_cards <- function(dir = NULL) {
  dir <- .pe_card_dir(dir)
  if (!requireNamespace("yaml", quietly = TRUE)) stop("pattern_cards() needs the yaml package")
  cards <- lapply(PATTERN_IDS, function(id) {
    f <- file.path(dir, paste0(id, ".yaml"))
    if (!file.exists(f)) stop(sprintf("pattern card %s is missing (%s)", id, f))
    x <- yaml::read_yaml(f)
    if (!identical(x$id, id)) stop(sprintf("card file %s holds id '%s'", id, x$id))
    for (k in c("title", "end", "detector"))
      if (is.null(x[[k]])) stop(sprintf("card %s has no '%s'", id, k))
    if (!x$detector$assess %in% c("auto", "partial", "manual"))
      stop(sprintf("card %s: assess '%s' is not auto, partial or manual", id, x$detector$assess))
    if (!identical(x$detector$fn, paste0("detect_", id)))
      stop(sprintf("card %s: detector.fn is '%s'", id, x$detector$fn))
    x
  })
  stats::setNames(cards, PATTERN_IDS)
}

# =============================================================================
# FINDING -> CARD MAP
# =============================================================================
# finding_card_map(file): src/help/patterns/finding_map.yaml as a data frame, one row per finding id: finding, cards (list column: card ids, empty when the finding belongs to no
# card), reason (why there is no card, or a note), short_message (at most 120 characters, for the shorter
# report).
finding_card_map <- function(file = NULL) {
  if (is.null(file)) file <- file.path(.pe_card_dir(), "finding_map.yaml")
  if (!requireNamespace("yaml", quietly = TRUE)) stop("finding_card_map() needs the yaml package")
  x <- yaml::read_yaml(file)$findings
  data.frame(finding = vapply(x, function(f) f$id, character(1)),
             cards = I(lapply(x, function(f) as.character(unlist(f$cards)))),
             reason = vapply(x, function(f) as.character(.fd_or(f$reason, "")), character(1)),
             short_message = vapply(x, function(f) f$short_message, character(1)),
             stringsAsFactors = FALSE)
}

# pattern_summary(df): for the report. Returns a list:
#   by_pattern  one row per pattern: units detected / indicated / not_detected / not_assessed, and the
#               number of curves detected and indicated (curve rows)
#   by_unit     one row per unit: counts of detected, indicated and not_assessed patterns and the text
#               of the detected ones, e.g. "P5 x 3; L3 x 1" (L1 is never counted: it is not a finding)
#   attention   one line, "N patterns need attention: P5 x 12, L3 x 4." ('' when none); counts are
#               curves where the pattern is curve-level, units otherwise; detected only
pattern_summary <- function(df) {
  lv <- c("detected", "indicated", "not_detected", "not_assessed")
  u <- df[is.na(df$curve_id), , drop = FALSE]
  cv <- df[!is.na(df$curve_id), , drop = FALSE]
  ids <- PATTERN_IDS[PATTERN_IDS %in% df$pattern]
  bp <- do.call(rbind, lapply(ids, function(p) {
    x <- u[u$pattern == p, , drop = FALSE]
    data.frame(pattern = p, title = df$title[match(p, df$pattern)], end = df$end[match(p, df$pattern)],
               detected = sum(x$level == "detected"), indicated = sum(x$level == "indicated"),
               not_detected = sum(x$level == "not_detected"), not_assessed = sum(x$level == "not_assessed"),
               curves_detected = sum(cv$pattern == p & cv$level == "detected"),
               curves_indicated = sum(cv$pattern == p & cv$level == "indicated"), stringsAsFactors = FALSE)
  }))
  count_of <- function(p, unit = NULL) {
    cvx <- cv[cv$pattern == p & cv$level == "detected" & (is.null(unit) | cv$unit %in% unit), , drop = FALSE]
    ux  <- u[u$pattern == p & u$level == "detected" & (is.null(unit) | u$unit %in% unit), , drop = FALSE]
    if (nrow(cvx)) nrow(cvx) else nrow(ux)
  }
  fid <- setdiff(ids, "L1")
  bu <- do.call(rbind, lapply(unique(df$unit), function(k) {
    x <- u[u$unit == k & u$pattern != "L1", , drop = FALSE]
    det <- vapply(fid, function(p) count_of(p, k), numeric(1)); det <- det[det > 0]
    data.frame(unit = k, n_detected = sum(x$level == "detected"), n_indicated = sum(x$level == "indicated"),
               n_not_assessed = sum(x$level == "not_assessed"),
               detected_patterns = paste(sprintf("%s x %d", names(det), det), collapse = "; "), stringsAsFactors = FALSE)
  }))
  tot <- vapply(fid, function(p) count_of(p), numeric(1)); tot <- tot[tot > 0]
  att <- if (length(tot)) sprintf("%d pattern%s need%s attention: %s. Open Fit diagnostics.", length(tot), if (length(tot) == 1L) "" else "s",
                                  if (length(tot) == 1L) "s" else "", paste(sprintf("%s x %d", names(tot), tot), collapse = ", ")) else ""
  list(by_pattern = bp, by_unit = bu, attention = att)
}

.fd_cache <- new.env(parent = emptyenv())

# Finding id -> cards and short message (help/patterns/finding_map.yaml); NULL when
# the engine is not loaded. A successful read is kept for the session.
.fd_card_map <- function() {
  if (!is.null(.fd_cache$map)) return(.fd_cache$map)
  if (!exists("finding_card_map", mode = "function")) return(NULL)
  m <- tryCatch(finding_card_map(), error = function(e) NULL)
  if (!is.null(m)) .fd_cache$map <- m
  m
}

fit_diag_severity <- function(rep) {
  f <- rep$findings
  if (is.null(f) || !nrow(f)) return("ok")
  c("ok", "info", "warn", "error")[max(.fd_sev_rank(f$severity)) + 1L]
}

fit_diag_weak_standard_summary <- function(rep, TH = FD_THRESH) {
  rows <- do.call(rbind, lapply(rep$units, function(i) {
    t <- i$tables$standard_strength
    if (!.fd_has(t)) return(NULL)
    data.frame(feature = .fd_or(i$feature, NA_character_), antigen = .fd_or(i$antigen, NA_character_),
               source = .fd_or(i$source, NA_character_), platform = .fd_or(i$platform, "bead_array"),
               t, stringsAsFactors = FALSE)
  }))
  if (!.fd_has(rows)) return(NULL)
  rows$source[is.na(rows$source)] <- ""
  rows <- rows[!duplicated(rows[c("feature", "antigen", "source", "plate")]), , drop = FALSE]
  med <- function(x) round(stats::median(x, na.rm = TRUE), 1)
  share <- TH$weak_unit_share
  out <- do.call(rbind, lapply(split(rows, list(rows$feature, rows$antigen, rows$source), drop = TRUE), function(g) {
    n <- nrow(g); k <- function(x) sum(g$class %in% x)
    vw <- k("very_weak"); w <- k(c("very_weak", "weak_signal", "below_samples")); sa <- k("samples_above")
    elisa <- identical(g$platform[1], "ELISA")
    verdict <- if (k("not_judged") == n) "not judged"
      else if (vw / n >= share) "very weak standard"
      else if (w / n >= share) "weak standard"
      else if (sa / n >= share) (if (elisa) "assay ceiling" else "samples above standard")
      else if (w) "weak on some plates"
      else if (sa) (if (elisa) "ceiling on some plates" else "samples above on some plates")
      else "ok"
    data.frame(feature = g$feature[1], antigen = g$antigen[1], source = g$source[1],
      platform = g$platform[1], plates = n, weak = w, very_weak = vw,
      weak_signal = k("weak_signal"), below_samples = k("below_samples"), samples_above = sa,
      median_signal_to_blank = med(g$signal_to_blank),
      median_pct_samples_above_top = med(g$pct_samples_above_top),
      median_plate_reads_x_higher = med(g$plate_reads_x_higher),
      verdict = verdict, stringsAsFactors = FALSE)
  }))
  out <- out[order(match(out$verdict, FD_WEAK_VERDICTS), out$feature, out$antigen, out$source), , drop = FALSE]
  rownames(out) <- NULL
  out
}

