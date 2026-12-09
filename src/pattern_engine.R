# =============================================================================
# pattern_engine.R  --  which of the 19 frozen pattern cards (P1-P9 upper end,
# L1-L10 lower end) apply to each fit unit and curve.
#
# Pure R: no database, no Shiny, no global state. Built on the same frames that
# fit_diagnostics_findings.R already works with (.fd_unit), reusing its helpers.
#
#   d     <- fit_diag_fetch(pool, project, study, experiment)        # as the report
#   extra <- list(std_wells = <calib_standards rows>,                # optional frames
#                 samples = <calib_samples rows>,                    # the report does
#                 diagnostics = <calib_diagnostics rows>)            # not fetch
#   ctxs  <- pattern_ctx_all(d, extra)       # one context list per fit unit
#   df    <- pattern_evaluate(ctxs)          # one row per unit x pattern (+ curve rows)
#   pattern_summary(df)                      # counts, per unit lines, notice text
#
# Levels returned by every detector (an extension of the three in the design):
#   detected      the card's signature is present (all its conditions hold)
#   indicated     part of the signature is present (defined per detector below)
#   not_detected  assessed, and the signature is absent
#   not_assessed  the data needed were not available (see needs_missing / reason)
# 'not_assessed' is never silence: the reason and the missing data are always given.
#
# Detector contract:  detect_X(ctx, thresh = PATTERN_THRESH) ->
#   list(level, evidence (named list, units in the names), reason (text),
#        needs_missing (character), by_curve (optional named list, one entry per
#        curve id: list(level, evidence, reason, needs_missing)))
# The unit-level level of a curve-level pattern is the strongest level over the
# curves (detected > indicated > not_detected > not_assessed).
#
# Evidence labels: the thresholds are Conventions accepted by the owner; the
# patterns themselves carry the label of their card.
# =============================================================================

# ---- locate and load the findings engine (pure functions) ----------------------
.pe_src_dir <- local({
  cand <- c(".", "src", "..", "../src")
  hit <- cand[file.exists(file.path(cand, "fit_diagnostics_findings.R"))][1]
  if (is.na(hit)) NA_character_ else hit
})
if (!exists("FD_THRESH") || !exists(".fd_unit")) {
  if (is.na(.pe_src_dir)) stop("pattern_engine.R: cannot find fit_diagnostics_findings.R (run from src/)")
  source(file.path(.pe_src_dir, "fit_diagnostics_findings.R"))
}

PATTERN_RULE_VERSION <- "cards-1.0"

# Rule version of the cards and detectors (recorded with every evaluation).
pattern_rule_version <- function() PATTERN_RULE_VERSION

# ---- accepted thresholds ---------------------------------------------------------
# Every cut-off of the accepted threshold proposals. One entry per number:
#   value   the number            source  where it lives (FD_THRESH$..., FD_WEAK_THRESH$...
#   label   evidence label        desc    meaning        status  who accepted it
# Numbers that already exist in fit_diagnostics_findings.R are taken from there by
# reference (never typed twice).
.pt <- function(value, source, desc, label = "Convention", status = "accepted by owner")
  list(value = value, source = source, label = label, desc = desc, status = status)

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

# Value of one threshold (stops with a clear message when the name is wrong).
.th <- function(thresh, name) {
  e <- thresh[[name]]
  if (is.null(e)) stop(sprintf("threshold '%s' is not defined in PATTERN_THRESH", name))
  e$value
}

# ---- cards -------------------------------------------------------------------------
PATTERN_IDS <- c(paste0("P", 1:9), paste0("L", 1:10))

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

# ---- small helpers -----------------------------------------------------------------
.pe_eps <- 1e-9
.pe_gt <- function(a, b) is.finite(a) && a > b + .pe_eps           # strictly above (float safe)
.pe_ge <- function(a, b) is.finite(a) && a >= b - .pe_eps
.pe_lt <- function(a, b) is.finite(a) && a < b - .pe_eps
.pe_le <- function(a, b) is.finite(a) && a <= b + .pe_eps
.pe_r  <- function(x, d = 3) if (is.numeric(x)) round(x, d) else x
.pe_lvl_rank <- c(detected = 4L, indicated = 3L, not_detected = 2L, not_assessed = 1L)

.pe_res <- function(level, evidence = list(), reason = "", needs_missing = character(0), by_curve = NULL) {
  stopifnot(level %in% names(.pe_lvl_rank))
  out <- list(level = level, evidence = evidence, reason = reason, needs_missing = unique(needs_missing))
  if (!is.null(by_curve)) out$by_curve <- by_curve
  out
}
.pe_na <- function(reason, needs = character(0), evidence = list()) .pe_res("not_assessed", evidence, reason, needs)

# Rows of a frame that belong to the unit (curve_id in the unit); NULL stays NULL.
.pe_sub <- function(ctx, name) {
  x <- ctx[[name]]
  if (!is.data.frame(x)) return(NULL)
  if ("curve_id" %in% names(x)) x[as.character(x$curve_id) %in% ctx$curve_ids, , drop = FALSE] else x
}
.pe_plate <- function(ctx, cid) {
  p <- ctx$plates
  if (is.null(p)) return(cid)
  v <- unname(p[cid]); if (length(v) != 1L || is.na(v)) cid else v
}

# Standard wells of one curve with the columns the engine reads, as plain types:
# dilution (factor, the smallest is the most concentrated), raw (response as
# measured), included (in the fit), excl (exclusion reason; 'none' when absent).
.pe_wells <- function(ctx, cid = NULL, from = "std_wells") {
  w <- ctx[[from]]
  if (!is.data.frame(w) || !nrow(w) || !all(c("curve_id", "dilution", "assay_response_raw") %in% names(w))) return(NULL)
  # Rows are picked by index and the columns built directly: the same frame as
  # data.frame(...) of the filtered rows, without the per-call cost of subsetting and
  # constructing a data frame (this runs for every curve in many detectors).
  cv <- as.character(w$curve_id)
  i <- if (!is.null(cid)) which(cv == cid) else if (identical(from, "std_wells")) which(cv %in% ctx$curve_ids) else seq_len(nrow(w))
  n <- length(i)
  if (!n) return(NULL)
  structure(list(curve_id = cv[i],
                 well = if ("well" %in% names(w)) as.character(w$well[i]) else rep(NA_character_, n),
                 dilution = .fd_n(w$dilution[i]), raw = .fd_n(w$assay_response_raw[i]),
                 included = if ("included" %in% names(w)) w$included[i] %in% TRUE else rep(TRUE, n),
                 excl = if ("exclusion_reason" %in% names(w)) ifelse(is.na(w$exclusion_reason[i]), "none", as.character(w$exclusion_reason[i])) else rep("none", n)),
            class = "data.frame", row.names = .set_row_names(n))
}

# Level means of one curve's wells, most concentrated level first.
#   use = "fit"      wells in the fit or masked by the hook rule (as the weak-standard query)
#   use = "included" wells in the fit only
#   use = "all"      every well
# Only positive responses enter (the strength rule works on positive raw values).
.pe_levels <- function(w, use = "fit") {
  empty <- data.frame(dilution = numeric(0), mean_raw = numeric(0), n = integer(0))
  if (is.null(w)) return(empty)
  w <- w[is.finite(w$raw) & w$raw > 0 & is.finite(w$dilution), , drop = FALSE]
  keep <- switch(use, fit = w$included | w$excl == "prozone", included = w$included, rep(TRUE, nrow(w)))
  w <- w[keep, , drop = FALSE]
  if (!nrow(w)) return(empty)
  g <- split(w$raw, w$dilution)
  out <- data.frame(dilution = as.numeric(names(g)), mean_raw = vapply(g, mean, numeric(1)),
                    n = vapply(g, length, integer(1)), stringsAsFactors = FALSE)
  out <- out[order(out$dilution), , drop = FALSE]; rownames(out) <- NULL
  out
}

# Gap (log10) between the top two included levels; NA when fewer than two levels.
.pe_top_gap <- function(w) {
  lv <- .pe_levels(w, "included")
  if (nrow(lv) < 2L) return(NA_real_)
  abs(log10(lv$mean_raw[1]) - log10(lv$mean_raw[2]))
}

# Strength row (per curve) from the context.
.pe_strength_row <- function(ctx, cid) {
  s <- ctx$std_strength
  if (!.fd_has(s, "curve_id")) return(NULL)
  r <- s[as.character(s$curve_id) == cid, , drop = FALSE]
  if (!nrow(r)) NULL else r[1, , drop = FALSE]
}

# Unit-level result from per-curve results. Level: the strongest over curves.
# `extra` is merged into the evidence; `what` completes the reason text.
.pe_agg <- function(ctx, cres, what = "show the pattern", extra = list()) {
  lv <- vapply(cres, function(r) r$level, character(1))
  n <- length(lv)
  nd <- sum(lv == "detected"); ni <- sum(lv == "indicated"); nn <- sum(lv == "not_detected"); na <- sum(lv == "not_assessed")
  level <- if (nd) "detected" else if (ni) "indicated" else if (nn) "not_detected" else "not_assessed"
  pl <- function(k) paste(vapply(names(cres)[lv == k], function(c) .pe_plate(ctx, c), character(1)), collapse = ", ")
  ev <- c(list(n_curves = n, n_detected = nd, n_indicated = ni, n_not_detected = nn, n_not_assessed = na,
               plates_detected = if (nd) pl("detected") else NULL,
               plates_indicated = if (ni) pl("indicated") else NULL), extra)
  needs <- unique(unlist(lapply(cres, function(r) r$needs_missing)))
  reason <- if (level == "not_assessed") {
    r1 <- unique(unlist(lapply(cres, function(r) r$reason))); paste(utils::head(r1, 2), collapse = " ")
  } else if (nd) {
    sprintf("%d of %d curve(s) %s%s.", nd, n, what, if (ni) sprintf(" (%d more only in part)", ni) else "")
  } else if (ni) {
    sprintf("%d of %d curve(s) %s, in part only.", ni, n, what)
  } else {
    sprintf("None of the %d assessed curve(s) %s%s.", n - na, what,
            if (na) sprintf("; %d curve(s) could not be assessed", na) else "")
  }
  .pe_res(level, ev, reason, if (level %in% c("not_assessed", "indicated") || na) needs else character(0), by_curve = cres)
}

# One per-curve result list (no unit wrapper).
.pe_cr <- function(level, evidence = list(), reason = "", needs = character(0))
  list(level = level, evidence = evidence, reason = reason, needs_missing = needs)

# Platform label of the unit: bead_array, ELISA, ECL, flow (as the weak-standard rule).
.pe_platform <- function(ctx) {
  p <- ctx$platform
  if (is.null(p) || is.na(p)) "bead_array" else p
}

# ---- existing-finding bridge -----------------------------------------------------------
# Severity of an existing finding of this unit (NA when the finding table was not
# built or the finding is absent), shown in the evidence as `existing_finding`.
.pe_finding <- function(ctx, id) {
  f <- ctx$findings
  if (!.fd_has(f, c("finding", "severity"))) return(NA_character_)
  s <- f$severity[f$finding == id]
  if (length(s)) s[1] else NA_character_
}
.pe_ev_finding <- function(ctx, id) {
  s <- .pe_finding(ctx, id)
  if (is.na(s)) list() else stats::setNames(list(s), paste0("existing_finding_", gsub("-", "_", id)))
}

# =============================================================================
# CONTEXT
# =============================================================================
# pattern_ctx(u, d, extra, TH, with_findings): the context of ONE fit unit.
#   u      rows of .fd_units(d) for the unit (one per curve)
#   d      the frames of fit_diag_fetch() (fit, groups, std_hook, std_strength, blanks,
#          param, gate, run, settings, header, ...)
#   extra  frames the report does not fetch (all optional; NULL when absent):
#            std_wells    fetch_calib_standards_scoped(): one row per standard well
#                         (curve_id, method, well, dilution, assay_response_raw,
#                          included, exclusion_reason)
#            samples      fetch_calib_samples_scoped() (curve_id, method, sampleid,
#                         patientid, timeperiod, dilution, final_concentration,
#                         predicted_log10_concentration, censor_class)
#            diagnostics  fetch_calib_diagnostics_scoped() (curve_id, method, lloq_log10,
#                         uloq_log10, lloq_conc, uloq_conc)
#            other_plates standard wells (as std_wells) of plates of the same group that
#                         are not in this unit (optional reference for L8)
# Returns a list; a frame that is not available is NULL, so detectors can say
# 'not assessed'. Fields: unit, curve_ids, plates (named by curve id), method, model,
# platform, platform_assumed, header, settings, run (the unit's run record: hook and
# low_end), std_wells, std_strength (class per curve), std_hook, blanks, params,
# gate, diag, samples, other_plates, findings (the existing findings), pooled.
# The frames are filtered to the unit's curves and method.
pattern_ctx <- function(u, d, extra = list(), TH = FD_THRESH, with_findings = TRUE, info = NULL) {
  cids <- as.character(u$curve_id); n <- length(cids)
  method <- u$method[1]
  model  <- names(sort(table(u$model), decreasing = TRUE))[1]
  plates <- ifelse(is.na(u$plateid), cids, u$plateid)
  names(plates) <- cids
  by_unit <- function(x, model_filter = FALSE) {
    if (!is.data.frame(x)) return(NULL)
    if (!"curve_id" %in% names(x)) return(x)
    x <- x[as.character(x$curve_id) %in% cids, , drop = FALSE]
    if ("method" %in% names(x)) x <- x[x$method == method, , drop = FALSE]
    if (model_filter && "model_name" %in% names(x)) x <- x[x$model_name == model, , drop = FALSE]
    x
  }
  # run record of this unit's job (hook and low-end records)
  job_params <- NULL
  rn <- d$run
  if (.fd_has(rn, c("job_id", "params")) && u$job_id[1] %in% as.character(rn$job_id))
    job_params <- as.character(rn$params[match(u$job_id[1], as.character(rn$job_id))])
  rmeta <- .fd_run_meta(job_params, curve_ids = cids)
  # settings of this feature / antigen (as .fd_unit)
  st <- d$settings; settings <- NULL
  if (.fd_has(st, c("param", "value"))) {
    st <- st[(is.na(u$antigen[1]) | st$antigen == u$antigen[1]) & (is.na(u$feature[1]) | st$feature == u$feature[1]), , drop = FALSE]
    settings <- stats::setNames(st$value, st$param)
  }
  pf <- .fd_platform(d$header)
  sst <- .fd_standard_strength(d$std_strength, pf$platform)
  if (!is.null(sst)) {
    sst <- sst[sst$curve_id %in% cids & (is.na(sst$method) | sst$method == method), , drop = FALSE]
    sst <- sst[!duplicated(sst$curve_id), , drop = FALSE]
  }
  pm <- by_unit(d$param, TRUE)
  if (.fd_has(pm, "term")) pm <- pm[pm$term %in% c("a", "b", "c", "d", "g"), , drop = FALSE]
  ctx <- list(unit = u$unit[1], curve_ids = cids, plates = plates, method = method, model = model,
              group = u$group[1], job_id = u$job_id[1], feature = u$feature[1], antigen = u$antigen[1],
              platform = pf$platform, platform_assumed = pf$assumed, header = d$header,
              settings = settings, run = rmeta,
              std_wells = by_unit(extra$std_wells), std_strength = sst, std_hook = by_unit(d$std_hook),
              blanks = by_unit(d$blanks), params = pm, gate = by_unit(d$gate, TRUE),
              diag = by_unit(extra$diagnostics, FALSE), samples = by_unit(extra$samples),
              other_plates = extra$other_plates, findings = NULL, pooled = FALSE)
  if (with_findings) {
    if (is.null(info)) info <- .fd_unit(u, d, TH)     # `info`: the unit's own run, when the caller has it
    ctx$findings <- info$findings
    ctx$pooled <- identical(method, "bayesian") && !grepl("^per-plate", .fd_or(info$fit_mode, "")) && n >= 1L
  }
  ctx
}

# pattern_ctx_all(d, extra): a context per fit unit of the experiment, named by unit.
# Normalises the curve ids once (as fit_diag_build). NULL when there are no fit units.
pattern_ctx_all <- function(d, extra = list(), TH = FD_THRESH, with_findings = TRUE, unit_info = NULL) {
  fix <- function(x) { if (is.data.frame(x) && "curve_id" %in% names(x)) x$curve_id <- .fd_id(x$curve_id); x }
  d <- lapply(d, fix); extra <- lapply(extra, fix)
  units <- .fd_units(d)
  if (is.null(units)) return(NULL)
  out <- lapply(unique(units$unit), function(k)
    pattern_ctx(units[units$unit == k, , drop = FALSE], d, extra, TH, with_findings, info = unit_info[[k]]))
  stats::setNames(out, unique(units$unit))
}

# =============================================================================
# UPPER END
# =============================================================================

# ---- shared by P1, P2, P3: samples above a strong standard ---------------------------------
# Per curve, from the weak-standard strength row (class 'samples_above' = the existing
# samples-above-standard finding). `which` is "P1", "P2" or "P3". Returns a per-curve result.
.pe_sa_curve <- function(ctx, thresh, cid, which) {
  pf <- .pe_platform(ctx)
  r <- .pe_strength_row(ctx, cid)
  base_needs <- c("standards", "samples", "header")
  if (is.null(r) || is.na(r$class) || identical(r$class, "not_judged"))
    return(.pe_cr("not_assessed", list(plate = .pe_plate(ctx, cid)),
                  "The strength of the standard against its plate could not be measured (no standard, blank or samples).", base_needs))
  ev <- list(plate = .pe_plate(ctx, cid), class = r$class, signal_to_blank_x = .pe_r(r$signal_to_blank, 2),
             pct_samples_above = .pe_r(r$pct_above, 1), plate_headroom_x = .pe_r(r$plate_headroom, 2))
  if (!identical(r$class, "samples_above"))
    return(.pe_cr("not_detected", ev, sprintf("Not the samples-above-standard case (class: %s).", r$class)))
  hr <- r$plate_headroom
  w <- .pe_wells(ctx, cid)
  gap <- .pe_top_gap(w)
  ev$top_two_levels_gap_log10 <- .pe_r(gap, 3)
  elisa <- identical(pf, "ELISA")
  h3 <- .th(thresh, "p3_headroom_max")
  if (which == "P3") {
    if (!is.finite(hr)) return(.pe_cr("indicated", ev, "Samples are above the standard, but the plate maximum is missing so the ceiling test (below 3 times the top standard) cannot be made.", "samples"))
    return(if (.pe_lt(hr, h3)) .pe_cr("detected", ev, sprintf("The plate maximum is %.2f times the top standard (below %g): the absorbance itself tops out.", hr, h3))
           else .pe_cr("not_detected", ev, sprintf("The plate maximum is %.2f times the top standard (at least %g): the samples are above a good standard (P2).", hr, h3)))
  }
  if (elisa) {                      # P1 not applicable on ELISA; P2 = at or above the ceiling headroom
    if (which == "P1") return(.pe_cr("not_assessed", ev, "Not applicable to ELISA: the absorbance ceiling is P3.", character(0)))
    if (!is.finite(hr)) return(.pe_cr("indicated", ev, "Samples are above a strong standard, but the plate maximum is missing so the headroom cannot be checked.", "samples"))
    return(if (.pe_ge(hr, h3)) .pe_cr("detected", ev, sprintf("The plate maximum is %.2f times the top standard (at least %g): the samples are simply above a good standard.", hr, h3))
           else .pe_cr("not_detected", ev, sprintf("The plate maximum is %.2f times the top standard (below %g): absorbance ceiling (P3).", hr, h3)))
  }
  h1 <- .th(thresh, "p1_headroom_max"); fl <- .th(thresh, "flat_log10")
  if (!is.finite(hr)) {
    return(if (which == "P2") .pe_cr("indicated", ev, "Samples are above a strong standard, but the plate maximum is missing so the headroom cannot be checked.", "samples")
           else .pe_cr("not_assessed", ev, "The plate maximum is missing, so the headroom test cannot be made.", "samples"))
  }
  if (.pe_gt(hr, h1))
    return(if (which == "P2") .pe_cr("detected", ev, sprintf("The plate maximum is %.2f times the top standard (between %g and %g): the samples are more concentrated than the standard.", hr, h1, .th(thresh, "p2_headroom_max_bead")))
           else .pe_cr("not_detected", ev, sprintf("The plate maximum is %.2f times the top standard (more than %g): not a shared ceiling.", hr, h1)))
  # headroom at most h1: shared ceiling when the top two levels are flat
  if (!is.finite(gap))
    return(.pe_cr("indicated", ev, sprintf("The plate maximum is %.2f times the top standard (at most %g) but flatness of the top levels could not be tested: P1 or P2, undecided.", hr, h1), "standards"))
  flat <- .pe_le(gap, fl)
  ev$flat <- flat
  if (which == "P1")
    return(if (flat) .pe_cr("detected", ev, sprintf("Plate maximum %.2f times the top standard and the top two levels within %.3f log10: standards and samples flatten at the same height.", hr, gap))
           else .pe_cr("not_detected", ev, "The top two standard levels are not flat: the samples are simply more concentrated (P2)."))
  if (flat) .pe_cr("not_detected", ev, "The top levels are flat and the plate maximum is close to the top standard: a shared ceiling (P1).")
  else .pe_cr("detected", ev, sprintf("Plate maximum %.2f times the top standard, top levels still rising (gap %.3f log10): samples above a good standard.", hr, gap))
}

.pe_sa_detect <- function(ctx, thresh, which) {
  pf <- .pe_platform(ctx)
  if (pf %in% c("flow", "ECL"))
    return(.pe_na(sprintf("Not judged: no thresholds for %s.", pf), "header"))
  if (identical(which, "P3") && !identical(pf, "ELISA"))
    return(.pe_na("ELISA (absorbance) only; this unit is a bead array.", character(0), list(platform = pf)))
  if (identical(which, "P1") && identical(pf, "ELISA"))
    return(.pe_na("Not applicable to ELISA: the absorbance ceiling is P3.", character(0), list(platform = pf)))
  if (!.fd_has(ctx$std_strength, "curve_id"))
    return(.pe_na("No standard strength rows (standards and samples of the plate) for this unit.", c("standards", "samples", "header")))
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) .pe_sa_curve(ctx, thresh, cid, which))
  ex <- c(list(platform = pf), .pe_ev_finding(ctx, "samples-above-standard"))
  det <- vapply(cres, function(r) r$level == "detected", logical(1))
  if (identical(which, "P2") && pf == "bead_array") {
    s <- ctx$std_strength; s <- s[s$class %in% "samples_above", , drop = FALSE]
    if (nrow(s)) ex$n_plates_at_or_above_warn_share <- sum(s$above_warn)
  }
  .pe_agg(ctx, cres, "have many samples above the top standard", ex)
}

# P1 Shared high ceiling (saturation).  assess: partial.
#   detected  samples above the top standard (10% or more) on a strong standard
#             (top over blank at least 10), plate maximum at most 1.5 times the top
#             standard AND the top two included levels within 0.05 log10 (flat).
#   indicated same, but the flatness of the top levels could not be tested.
#   Bead array only. Not assessed: ELISA (P3 covers it), flow, ECL, no strength rows,
#   plate maximum missing. Not implemented: telling reader, reagent and bead capacity apart.
detect_P1 <- function(ctx, thresh = PATTERN_THRESH) .pe_sa_detect(ctx, thresh, "P1")

# P2 Samples above a good standard.  assess: auto.
#   detected  the samples-above-standard finding is raised for a strong standard and the
#             headroom is 1.5 to 10 times (bead array), or the top levels are not flat
#             at a headroom of 1.5 or less; ELISA: headroom of 3 or more.
#   indicated the plate maximum is missing, or flatness could not be tested at a
#             headroom of 1.5 or less (P1 or P2 undecided).
detect_P2 <- function(ctx, thresh = PATTERN_THRESH) .pe_sa_detect(ctx, thresh, "P2")

# P3 ELISA absorbance ceiling.  assess: auto.
#   detected  ELISA, samples above a strong standard (top over blank at least 5, 10% or more
#             of samples above) and the plate maximum below 3 times the top standard.
#   indicated samples above, but the plate maximum is missing (ceiling test not possible).
#   ELISA only; the very-weak ELISA class (top over blank below 3) goes to P4.
detect_P3 <- function(ctx, thresh = PATTERN_THRESH) .pe_sa_detect(ctx, thresh, "P3")

# P4 Weak standard.  assess: auto.  Existing finding: weak-standard.
#   detected  the strength class of the plate is very weak, weak or below samples (top over
#             blank below 5 / 10 bead, 3 / 5 ELISA; or 10% or more of samples above while
#             the plate reads 10 or more times higher).
#   indicated not used (the class is decided by the numbers).
#   Not assessed: flow, ECL (not judged), strength not measurable.
detect_P4 <- function(ctx, thresh = PATTERN_THRESH) {
  pf <- .pe_platform(ctx)
  if (pf %in% c("flow", "ECL")) return(.pe_na(sprintf("Not judged: no thresholds for %s.", pf), "header"))
  if (!.fd_has(ctx$std_strength, "curve_id"))
    return(.pe_na("No standard strength rows for this unit.", c("standards", "samples", "blanks", "header")))
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    r <- .pe_strength_row(ctx, cid)
    if (is.null(r) || is.na(r$class) || identical(r$class, "not_judged"))
      return(.pe_cr("not_assessed", list(plate = .pe_plate(ctx, cid)), "Standard strength not measurable for this plate.", c("standards", "blanks")))
    ev <- list(plate = .pe_plate(ctx, cid), class = r$class, signal_to_blank_x = .pe_r(r$signal_to_blank, 2),
               pct_samples_above = .pe_r(r$pct_above, 1), plate_headroom_x = .pe_r(r$plate_headroom, 2))
    if (r$class %in% c("very_weak", "weak_signal", "below_samples"))
      .pe_cr("detected", ev, sprintf("Weak standard (%s): top standard %.1f times the blank.", r$class, r$signal_to_blank))
    else .pe_cr("not_detected", ev, "The standard is strong enough for its plate.")
  })
  s <- ctx$std_strength; n <- nrow(s)
  ex <- c(list(platform = pf, share_very_weak = .pe_r(sum(s$class %in% "very_weak") / n, 2),
               share_weak_or_worse = .pe_r(sum(s$class %in% c("very_weak", "weak_signal", "below_samples")) / n, 2)),
          .pe_ev_finding(ctx, "weak-standard"))
  .pe_agg(ctx, cres, "have a weak standard", ex)
}

# ---- hook (P5, P6) ----------------------------------------------------------------------
# One row per curve: source of the evidence ("worker record" under hook handling mask, or
# "standards drop" from the standards' own peak), hooked, depth (levels above the peak),
# unresolved, at_bound, max_drop_sd, drop_log10, guard. NULL when neither exists.
.pe_hook_table <- function(ctx, thresh) {
  hk <- ctx$run$hook
  rec <- if (!is.null(hk) && identical(hk$handling, "mask") && .fd_has(hk$curves, "curve_id")) hk$curves else NULL
  sh <- ctx$std_hook
  thr <- .th(thresh, "hook_drop_log10")
  gt <- ctx$gate
  atb <- if (.fd_has(gt, c("curve_id", "gate", "passed")))
    unique(as.character(gt$curve_id[gt$gate == "at_bound" & !(gt$passed %in% TRUE)])) else character(0)
  has_sh <- .fd_has(sh, c("curve_id", "peak_rank", "drop_log10"))
  # One list per curve, then one frame (same columns and types as binding one-row frames).
  rows <- lapply(ctx$curve_ids, function(cid) {
    r <- if (!is.null(rec)) rec[rec$curve_id == cid, , drop = FALSE] else NULL
    if (!is.null(r) && nrow(r)) {
      depth <- .fd_or(.fd_n(r$n_affected[1]), .fd_n(r$peak_rank[1]) - 1)
      if (is.na(depth) && is.finite(.fd_n(r$peak_rank[1]))) depth <- .fd_n(r$peak_rank[1]) - 1
      hooked <- r$hook_detected[1] %in% TRUE
      return(list(curve_id = cid, source = "worker record", hooked = hooked, depth = if (hooked) depth else 0,
                  unresolved = r$unresolved[1] %in% TRUE, at_bound = hooked && cid %in% atb,
                  max_drop_sd = .fd_n(r$max_drop_sd[1]), drop_log10 = NA_real_,
                  guard = as.character(.fd_or(r$guard[1], NA))))
    }
    i <- if (has_sh) which(sh$curve_id == cid) else integer(0)
    if (length(i)) {
      pr <- .fd_n(sh$peak_rank[i[1]]); dr <- .fd_n(sh$drop_log10[i[1]])
      hooked <- is.finite(pr) && pr > 1 && is.finite(dr) && dr > thr
      return(list(curve_id = cid, source = "standards drop", hooked = hooked, depth = if (hooked) pr - 1 else 0,
                  unresolved = FALSE, at_bound = hooked && cid %in% atb, max_drop_sd = NA_real_, drop_log10 = dr,
                  guard = NA_character_))
    }
    list(curve_id = cid, source = NA_character_, hooked = NA, depth = NA_real_, unresolved = NA, at_bound = NA,
         max_drop_sd = NA_real_, drop_log10 = NA_real_, guard = NA_character_)
  })
  if (!length(rows)) return(NULL)
  col <- function(k) unlist(lapply(rows, `[[`, k), use.names = FALSE)
  structure(list(curve_id = col("curve_id"), source = col("source"), hooked = col("hooked"), depth = col("depth"),
                 unresolved = col("unresolved"), at_bound = col("at_bound"), max_drop_sd = col("max_drop_sd"),
                 drop_log10 = col("drop_log10"), guard = col("guard")),
            class = "data.frame", row.names = .set_row_names(length(rows)))
}

.pe_hook_detect <- function(ctx, thresh, which) {
  ht <- .pe_hook_table(ctx, thresh)
  if (all(is.na(ht$source)))
    return(.pe_na("No hook record from the worker (hook handling mask) and no standards peak table: only the standards themselves could show it.",
                  c("run_params", "standards", "settings")))
  lvl_max <- .th(thresh, "hook_levels_max"); lvl_deep <- .th(thresh, "hook_levels_deep")
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    r <- ht[ht$curve_id == cid, , drop = FALSE]
    pl <- .pe_plate(ctx, cid)
    if (is.na(r$source)) return(.pe_cr("not_assessed", list(plate = pl), "No hook record or standards peak for this curve.", c("run_params", "standards")))
    ev <- list(plate = pl, evidence_source = r$source, levels_affected = r$depth, unresolved = r$unresolved,
               upper_asymptote_at_bound = r$at_bound, max_drop_sd = .pe_r(r$max_drop_sd, 2),
               top_level_drop_log10 = .pe_r(r$drop_log10, 3), guard = r$guard)
    if (!r$hooked) return(.pe_cr("not_detected", ev, "No hook found."))
    deep <- r$depth >= lvl_deep || isTRUE(r$unresolved) || isTRUE(r$at_bound)
    rec <- identical(r$source, "worker record")
    if (which == "P5") {
      if (deep) return(.pe_cr("not_detected", ev, "A deep or unresolved hook (P6)."))
      return(if (rec) .pe_cr("detected", ev, sprintf("Shallow hook: %g top level(s) past the peak (worker record).", r$depth))
             else .pe_cr("indicated", ev, sprintf("The top level reads %.3f log10 below the peak (%g level(s)); the worker's noise-based test was not run, so this is the standards' own drop only.",
                                                  r$drop_log10, r$depth), "run_params"))
    }
    if (!deep) return(.pe_cr("not_detected", ev, "A shallow hook (P5)."))
    why <- c(if (r$depth >= lvl_deep) sprintf("%g levels affected", r$depth), if (isTRUE(r$unresolved)) "hook unresolved after masking",
             if (isTRUE(r$at_bound)) "upper asymptote at its bound")
    if (rec) .pe_cr("detected", ev, paste0("Deep or unresolved hook: ", paste(why, collapse = "; "), "."))
    else .pe_cr("indicated", ev, sprintf("Deep hook on the standards' own drop (%g levels); no worker record to confirm.", r$depth), "run_params")
  })
  fid <- if (which == "P5") c("hook-masked", "hook-corrector-used") else "hook-unresolved"
  ex <- c(list(hook_handling = .fd_or(ctx$run$hook$handling, NA_character_)),
          do.call(c, lapply(fid, function(i) .pe_ev_finding(ctx, i))))
  .pe_agg(ctx, cres, if (which == "P5") "have a shallow hook (one or two levels)" else "have a deep or unresolved hook", ex)
}

# P5 Shallow hook (one or two levels).  assess: auto.  Existing: hook-masked, hook-corrector-used.
#   detected  the worker's hook record (hook handling mask) marks a hook of at most two top
#             levels, resolved by masking (not unresolved, upper asymptote not at its bound).
#   indicated the standards' own peak shows a drop of the top level (more than 0.05 log10) over one
#             or two levels, but there is no worker record (handling none or correct, older run).
#   Not assessed: neither a worker record nor the standards' peak table.
detect_P5 <- function(ctx, thresh = PATTERN_THRESH) .pe_hook_detect(ctx, thresh, "P5")

# P6 Deep hook, or no plateau after masking.  assess: auto.  Existing: hook-unresolved.
#   detected  worker record: three or more levels affected, or hook unresolved (the guard or cap
#             stopped the rule), or the upper asymptote still at its bound after masking.
#   indicated standards' own peak shows three or more levels above the peak, no worker record.
#   Not implemented: curves that still climb with no hook (the catalogue has no flag for them).
detect_P6 <- function(ctx, thresh = PATTERN_THRESH) .pe_hook_detect(ctx, thresh, "P6")

# P7 Sample past the peak.  assess: manual.  Always not assessed.
detect_P7 <- function(ctx, thresh = PATTERN_THRESH)
  .pe_na("Manual: no sample-side hook flag exists. It needs the same sample at a second, higher dilution and a flag for samples in the hook zone, which I-SPI does not hold.",
         c("samples_two_dilutions", "samples", "standards", "grid"))

# ---- sample pairs (P8, L9) ------------------------------------------------------------------
# Numeric dilution factor from a text such as "1:100", "1/100", "100" (the factor, larger =
# more dilute). Values below 1 are read as fractions and inverted. NA when not readable.
.pe_dil_factor <- function(x) {
  s <- as.character(x)
  v <- suppressWarnings(as.numeric(ifelse(grepl("[:/]", s), sub("^.*[:/]", "", s), s)))
  v <- ifelse(is.finite(v) & v > 0 & v < 1, 1 / v, v)
  v
}

# Pairs of readings of one sample (same plate, sample, patient, time) at two dilutions, both
# quantified: gap = log10(more dilute) - log10(more concentrated) of final_concentration (the
# dilution-corrected concentration); position = the more dilute reading's curve-scale
# concentration (log10, before dilution correction) minus the LLOQ (log10). The pair belongs
# to L9 when position <= 0.5, otherwise to P8; NA when the LLOQ is unknown.
# Returns NULL when there are no usable samples; a data frame (possibly empty) otherwise.
.pe_pairs <- function(ctx, thresh) {
  s <- ctx$samples
  if (!.fd_has(s, c("curve_id", "sampleid", "dilution", "final_concentration"))) return(NULL)
  s <- s[as.character(s$curve_id) %in% ctx$curve_ids, , drop = FALSE]
  if (!nrow(s)) return(NULL)
  s$conc <- .fd_n(s$final_concentration)
  s$fac <- .pe_dil_factor(s$dilution)
  ok <- is.finite(s$conc) & s$conc > 0 & is.finite(s$fac)
  if ("censor_class" %in% names(s)) ok <- ok & s$censor_class %in% "quantified"
  s <- s[ok, , drop = FALSE]
  chr <- function(col) if (col %in% names(s)) as.character(s[[col]]) else rep("", nrow(s))
  s$key <- paste(s$curve_id, s$sampleid, chr("patientid"), chr("timeperiod"), sep = "|")
  pre <- if ("predicted_log10_concentration" %in% names(s)) .fd_n(s$predicted_log10_concentration) else rep(NA_real_, nrow(s))
  s$pre <- ifelse(is.finite(pre), pre, log10(s$conc) - log10(s$fac))
  dg <- ctx$diag
  lloq <- if (.fd_has(dg, c("curve_id", "lloq_log10"))) stats::setNames(.fd_n(dg$lloq_log10), as.character(dg$curve_id)) else NULL
  empty <- data.frame(curve_id = character(0), key = character(0), gap = numeric(0), position = numeric(0),
                      flagged = logical(0), class = character(0), stringsAsFactors = FALSE)
  if (!nrow(s)) return(empty)
  # One row per sample key with at least two different dilution factors: the more dilute
  # reading (first row of the largest factor) against the more concentrated one (first row
  # of the smallest). Computed for all keys at once; the keys keep the order of their sorted
  # levels, as before.
  idx <- as.integer(factor(s$key))
  o_hi <- order(idx, -s$fac); hi <- o_hi[!duplicated(idx[o_hi])]
  o_lo <- order(idx, s$fac);  lo <- o_lo[!duplicated(idx[o_lo])]
  keep <- s$fac[hi] != s$fac[lo]
  if (!any(keep)) return(empty)
  hi <- hi[keep]; lo <- lo[keep]
  gap <- log10(s$conc[hi]) - log10(s$conc[lo])
  ll <- if (!is.null(lloq)) unname(lloq[as.character(s$curve_id[hi])]) else rep(NA_real_, length(hi))
  pos <- ifelse(is.finite(ll), s$pre[hi] - ll, NA_real_)
  out <- data.frame(curve_id = as.character(s$curve_id[hi]), key = s$key[hi], gap = gap, position = pos,
                    stringsAsFactors = FALSE)
  out$flagged <- out$gap > .th(thresh, "pair_gap_log10") + .pe_eps
  band <- .th(thresh, "pair_lloq_band_log10")
  out$class <- ifelse(is.finite(out$position), ifelse(out$position <= band + .pe_eps, "L9", "P8"), NA_character_)
  rownames(out) <- NULL
  out
}

.pe_pair_detect <- function(ctx, thresh, which) {
  pr <- .pe_pairs(ctx, thresh)
  needs <- c("samples_two_dilutions", "samples")
  if (is.null(pr)) return(.pe_na("No samples (or no dilution-corrected concentrations) for this unit.", needs))
  if (!nrow(pr)) return(.pe_na("No sample of the unit was read at two dilutions with both readings quantified.", "samples_two_dilutions"))
  if (all(is.na(pr$class))) return(.pe_na("The pairs cannot be placed at the low end or not: the LLOQ is unknown.", c("diagnostics", "samples_two_dilutions")))
  mine <- pr[pr$class %in% which, , drop = FALSE]
  minp <- .th(thresh, "pair_min_pairs"); sh <- .th(thresh, "pair_unit_share")
  ev <- list(n_pairs_total = nrow(pr), n_pairs_in_class = nrow(mine),
             pair_gap_threshold_log10 = .th(thresh, "pair_gap_log10"))
  if (!nrow(mine))
    return(.pe_res("not_detected", ev, sprintf("No pair belongs to %s (none has the more dilute reading %s the LLOQ).", which,
                                               if (which == "L9") "within 0.5 log10 of" else "further than 0.5 log10 above"), needs_missing = character(0)))
  nf <- sum(mine$flagged); share <- nf / nrow(mine)
  ev <- c(ev, list(n_pairs_flagged = nf, share_flagged = .pe_r(share, 3), median_gap_log10 = .pe_r(stats::median(mine$gap), 3),
                   min_pairs = minp, min_share = sh))
  if (nrow(mine) >= minp && .pe_ge(share, sh))
    return(.pe_res("detected", ev, sprintf("%d of %d pairs (%.0f%%) read higher at the higher dilution by more than %.2f log10. Most probably non-parallelism; not proof.",
                                           nf, nrow(mine), 100 * share, .th(thresh, "pair_gap_log10"))))
  if (nrow(mine) < minp && .pe_ge(share, sh))
    return(.pe_res("indicated", ev, sprintf("%d of %d pairs (%.0f%%) exceed the gap, but fewer than %d pairs: too few to flag the unit.", nf, nrow(mine), 100 * share, minp)))
  .pe_res("not_detected", ev, sprintf("%d of %d pairs (%.0f%%) exceed the gap: below the unit share of %.0f%%.%s", nf, nrow(mine), 100 * share, 100 * sh,
                                       if (nrow(mine) < minp) sprintf(" Only %d pairs (fewer than %d).", nrow(mine), minp) else ""))
}

# P8 Samples that do not behave like the standard.  assess: partial.
#   Needs samples read at two dilutions (most studies have none). Pair statistic: the more dilute
#   reading is higher by more than 0.15 log10 (both quantified). A pair whose more dilute reading
#   lies more than 0.5 log10 above the LLOQ belongs to P8 (within it: L9).
#   detected  25% or more of the unit's P8 pairs exceed the gap, with 10 or more pairs.
#   indicated 25% or more exceed the gap but fewer than 10 pairs.
#   Not assessed: no samples; no sample at two dilutions; LLOQ unknown (cannot place the pairs).
#   Not implemented: parallelism checks at several dilutions (bench).
detect_P8 <- function(ctx, thresh = PATTERN_THRESH) .pe_pair_detect(ctx, thresh, "P8")

# L9 Samples at high dilution do not behave like the standard.  assess: partial.
#   The same pair statistic as P8, for pairs whose more dilute reading lies within 0.5 log10 of
#   the LLOQ. Levels as P8.
detect_L9 <- function(ctx, thresh = PATTERN_THRESH) .pe_pair_detect(ctx, thresh, "L9")

# P9 A single aberrant top well.  assess: partial.
#   Top level (most concentrated) with exactly two wells, both in the fit; pair gap
#   d = |log10 y1 - log10 y2|. Pair noise sigma = max(1.4826 * median|d_all - median d_all| / sqrt 2, 0.03),
#   d_all = gaps of all duplicate levels of the unit; flagged when d > 4 * sqrt 2 * sigma
#   (0.17 log10 at the floor).
#   detected  flagged, and dropping the odd well (the one further from the level below) moves the level
#             mean nearer to the level below.
#   indicated flagged, but dropping either well does not move the mean nearer the level below.
#   Not assessed: single-well standards, no included second level, or only triplicates.
#   Hooked curves are skipped (the job of P5).
detect_P9 <- function(ctx, thresh = PATTERN_THRESH) {
  W <- .pe_wells(ctx)
  if (is.null(W)) return(.pe_na("No standard wells for this unit.", "standards"))
  floor_sd <- .th(thresh, "p9_floor_sd"); mult <- .th(thresh, "p9_sd_mult")
  lw <- function(x) log10(x)
  # duplicate levels of the unit: exactly two included positive wells
  dl <- do.call(rbind, lapply(split(W, W$curve_id), function(w) {
    w <- w[w$included & is.finite(w$raw) & w$raw > 0, , drop = FALSE]
    if (!nrow(w)) return(NULL)
    do.call(rbind, lapply(split(w, w$dilution), function(x)
      if (nrow(x) == 2L) data.frame(curve_id = x$curve_id[1], dilution = x$dilution[1], d = abs(lw(x$raw[1]) - lw(x$raw[2]))) else NULL))
  }))
  if (is.null(dl) || !nrow(dl))
    return(.pe_na("The standards are single wells (or not duplicates): there is no partner to compare.", "standards"))
  sigma <- if (nrow(dl) >= 3L) max(1.4826 * stats::median(abs(dl$d - stats::median(dl$d))) / sqrt(2), floor_sd) else floor_sd
  cut <- mult * sqrt(2) * sigma
  ht <- .pe_hook_table(ctx, thresh)
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid)
    w <- W[W$curve_id == cid, , drop = FALSE]
    if (!nrow(w)) return(.pe_cr("not_assessed", list(plate = pl), "No standard wells for this curve.", "standards"))
    w <- w[is.finite(w$raw) & w$raw > 0, , drop = FALSE]
    dils <- sort(unique(w$dilution))
    if (length(dils) < 2L) return(.pe_cr("not_assessed", list(plate = pl), "Fewer than two positive standard levels.", "standards"))
    top <- w[w$dilution == dils[1], , drop = FALSE]
    hk <- ht[ht$curve_id == cid, , drop = FALSE]
    if (nrow(hk) && isTRUE(hk$hooked)) return(.pe_cr("not_detected", list(plate = pl), "The top level is hooked: the job of P5."))
    if (any(top$excl == "prozone")) return(.pe_cr("not_detected", list(plate = pl), "The top level was masked as a hook: the job of P5."))
    if (nrow(top) == 1L) return(.pe_cr("not_assessed", list(plate = pl), "The top level is a single well: no partner.", "standards"))
    if (nrow(top) != 2L || !all(top$included)) return(.pe_cr("not_assessed", list(plate = pl), "The top level is not two wells both in the fit.", "standards"))
    below <- w[w$dilution == dils[2] & w$included, , drop = FALSE]
    if (!nrow(below)) return(.pe_cr("not_assessed", list(plate = pl), "No included well at the second level to compare with.", "standards"))
    y <- lw(top$raw); m2 <- mean(lw(below$raw)); d <- abs(y[1] - y[2])
    ev <- list(plate = pl, pair_gap_log10 = .pe_r(d, 3), cut_off_log10 = .pe_r(cut, 3), pair_noise_sd_log10 = .pe_r(sigma, 3))
    if (!.pe_gt(d, cut)) return(.pe_cr("not_detected", ev, sprintf("The top pair differs by %.3f log10, within the cut-off %.3f.", d, cut)))
    odd <- which.max(abs(y - m2)); partner <- y[-odd]
    ev$odd_well <- top$well[odd]
    nearer <- abs(partner - m2) < abs(mean(y) - m2) - .pe_eps
    if (nearer) .pe_cr("detected", ev, sprintf("One top well lies %.3f log10 from its partner (cut-off %.3f); the partner is nearer the level below.", d, cut))
    else .pe_cr("indicated", ev, sprintf("The top pair differs by %.3f log10 (cut-off %.3f), but dropping a well does not bring the level nearer the level below.", d, cut))
  })
  .pe_agg(ctx, cres, "have a top well far from its partner", list(pair_noise_sd_log10 = .pe_r(sigma, 3), cut_off_log10 = .pe_r(cut, 3)))
}

# =============================================================================
# LOWER END
# =============================================================================

# Low-end flags (record of the worker) per curve for one side ("high" = spike, "low" = dip).
.pe_lowend_detect <- function(ctx, thresh, side) {
  le <- ctx$run$low_end
  needs <- c("run_params", "other_plates", "settings")
  if (is.null(le) || identical(le$handling, "none"))
    return(.pe_na("Low-end handling is none or the run has no low-end record (needs a run of i-spi-compute 1.6.0 or later with low_end_handling set).", needs))
  sides <- tolower(.fd_or(if (!is.null(ctx$settings) && "low_end_sides" %in% names(ctx$settings)) ctx$settings[["low_end_sides"]] else NULL, "both"))
  if (side == "low" && grepl("^high", sides)) return(.pe_na("Dips are not checked: low_end_sides is high only.", "settings"))
  if (side == "high" && grepl("^low", sides)) return(.pe_na("Spikes are not checked: low_end_sides is low only.", "settings"))
  fl <- if (.fd_has(le$flags, c("curve_id", "dilution", "z"))) le$flags[le$flags$curve_id %in% ctx$curve_ids, , drop = FALSE] else NULL
  na <- if (.fd_has(le$not_assessed, c("curve_id", "reason"))) le$not_assessed[le$not_assessed$curve_id %in% ctx$curve_ids, , drop = FALSE] else NULL
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid)
    if (!is.null(na) && cid %in% na$curve_id)
      return(.pe_cr("not_assessed", list(plate = pl), sprintf("Not checked: %s.", na$reason[na$curve_id == cid][1]), needs))
    f <- if (!is.null(fl)) fl[fl$curve_id == cid & fl$side == side, , drop = FALSE] else NULL
    if (!is.null(f) && nrow(f))
      return(.pe_cr("detected", list(plate = pl, wells = nrow(f), dilutions = paste(f$dilution, collapse = ", "),
                                     robust_sd = .pe_r(max(abs(.fd_n(f$z))), 1),
                                     fold = .pe_r(stats::median(10^abs(.fd_n(f$deviation))), 2),
                                     masked = any(f$masked %in% TRUE)),
                    sprintf("%d dilute-end well(s) %s the same dilution on the other plates (%s).", nrow(f),
                            if (side == "high") "read far above" else "read far below",
                            if (identical(le$handling, "mask")) "left out of the fit" else "kept in the fit")))
    .pe_cr("not_detected", list(plate = pl), "No flagged well on this side.")
  })
  nfc <- if (!is.null(fl)) length(unique(fl$curve_id[fl$side == side])) else 0L
  share <- nfc / max(length(ctx$curve_ids), 1L)
  ex <- c(list(low_end_handling = le$handling, share_curves_flagged = .pe_r(share, 3),
               warn_share = .th(thresh, "low_end_warn_share"), low_end_sd = le$low_end_sd),
          .pe_ev_finding(ctx, "low-end-spike"))
  .pe_agg(ctx, cres, if (side == "high") "have an isolated high dilute-end well (spike)" else "have an isolated low dilute-end well (dip)", ex)
}

# L2 Isolated spike.  assess: auto.  Existing: low-end-spike (side = high), low-end-not-assessed.
#   detected  the worker's low-end record flags a dilute-end standard well above the same dilution on
#             the other plates (low_end_sd robust SDs).
#   indicated not used.
#   Not assessed: low-end handling none or no record; the curve was not checkable (fewer than
#   low_end_min_plates plates share the series, or fewer than 3 levels); low_end_sides is low only.
detect_L2 <- function(ctx, thresh = PATTERN_THRESH) .pe_lowend_detect(ctx, thresh, "high")

# L3 Isolated dip.  assess: auto.  Existing: low-end-spike (side = low).
#   As L2 for wells below the same dilution on the other plates; not assessed also when low_end_sides is
#   high only (the within-curve check is poor at dips).
detect_L3 <- function(ctx, thresh = PATTERN_THRESH) .pe_lowend_detect(ctx, thresh, "low")

# lowest raw standard and the blank reference per curve
.pe_lowest_raw <- function(w) {
  if (is.null(w)) return(NA_real_)
  w <- w[is.finite(w$raw) & is.finite(w$dilution), , drop = FALSE]
  if (!nrow(w)) return(NA_real_)
  mean(w$raw[w$dilution == max(w$dilution)])
}
.pe_blank_row <- function(ctx, cid) {
  b <- ctx$blanks
  if (!is.data.frame(b)) return(NULL)
  i <- if (nrow(b)) which(as.character(b$curve_id) == cid) else seq_len(nrow(b))
  # plain-list frames (as .pe_wells): same result as data.frame(...) without its per-call cost
  mk <- function(n_blank, blank_mean, blank_sd)
    structure(list(n_blank = n_blank, blank_mean = blank_mean, blank_sd = blank_sd), class = "data.frame", row.names = .set_row_names(1L))
  if (!length(i)) return(mk(0, NA_real_, NA_real_))
  mk(sum(.fd_n(b$n_blank[i]), na.rm = TRUE), .fd_n(b$blank_mean[i][1]), .fd_n(.fd_or(b$blank_sd[i][1], NA)))
}

# L4 Noisy low plateau.  assess: partial.  Existing: blank-spread, low-end-spike (share only).
#   Per curve detected when the blank wells scatter by more than 0.25 of the lowest raw standard (SD of the
#   included blanks over the lowest standard). The unit level is raised to 'indicated' when no curve
#   shows it but 25% or more of the curves carry a flagged dilute-end well.
#   Not assessed: no blank wells (and the flagged-share part below its limit); the spread of the
#   floor across plates is NOT implemented (the guide gives no rule).
detect_L4 <- function(ctx, thresh = PATTERN_THRESH) {
  frac <- .th(thresh, "blank_sd_frac")
  have_blank <- is.data.frame(ctx$blanks) && nrow(ctx$blanks) > 0 && !is.null(.pe_wells(ctx))
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid)
    w <- .pe_wells(ctx, cid); b <- .pe_blank_row(ctx, cid)
    lo <- if (!is.null(w)) min(w$raw[is.finite(w$raw)], na.rm = TRUE) else NA_real_
    if (is.null(b) || is.null(w) || !is.finite(lo) || b$n_blank < 1)
      return(.pe_cr("not_assessed", list(plate = pl), "No blank wells (or no standards) to measure the scatter of the floor.", c("blanks", "standards")))
    ratio <- b$blank_sd / lo
    ev <- list(plate = pl, blank_sd = .pe_r(b$blank_sd, 2), lowest_raw_standard = .pe_r(lo, 2), blank_sd_over_lowest = .pe_r(ratio, 3))
    if (!is.finite(ratio)) return(.pe_cr("not_assessed", ev, "The blank scatter is not defined (one blank well, or a non-positive lowest standard).", "blanks"))
    if (lo > 0 && ratio > frac + .pe_eps) .pe_cr("detected", ev, sprintf("Blank scatter is %.0f%% of the lowest standard (limit %.0f%%): the low end sits near the background noise.", 100 * ratio, 100 * frac))
    else .pe_cr("not_detected", ev, "The blank wells scatter little against the lowest standard.")
  })
  res <- .pe_agg(ctx, cres, "have a noisy floor (blank scatter)", .pe_ev_finding(ctx, "blank-spread"))
  # flagged share of dilute-end wells (spike or dip)
  le <- ctx$run$low_end
  fl <- if (!is.null(le) && !identical(le$handling, "none") && .fd_has(le$flags, c("curve_id", "z")))
    le$flags[le$flags$curve_id %in% ctx$curve_ids, , drop = FALSE] else NULL
  share <- if (!is.null(le) && !identical(le$handling, "none")) (if (is.null(fl)) 0 else length(unique(fl$curve_id)) / max(length(ctx$curve_ids), 1L)) else NA_real_
  res$evidence$share_curves_with_flagged_low_end_well <- .pe_r(share, 3)
  res$evidence$low_end_share_limit <- .th(thresh, "low_end_warn_share")
  if (res$level %in% c("not_detected", "not_assessed") && .pe_ge(share, .th(thresh, "low_end_warn_share"))) {
    res$level <- "indicated"
    res$reason <- sprintf("%.0f%% of the curves carry a flagged dilute-end well (limit %.0f%%); the blank scatter itself does not show it%s.",
                          100 * share, 100 * .th(thresh, "low_end_warn_share"),
                          if (res$evidence$n_not_assessed > 0) " or could not be measured" else "")
  } else if (res$level == "not_detected" && res$evidence$n_not_assessed == 0) {
    res$reason <- paste(res$reason, "The spread of the floor across plates is not assessed (no rule).")
  }
  res
}

# L5 The standard series stops above the blank.  assess: auto.
#   Lowest standard level (mean of its wells) over the blank mean (blank wells in the fit).
#   detected  more than 5 times the blank.   indicated  more than 1.2 and at most 5 times.
#   (The guide gives the two numbers; using them as detected / indicated is an implementation
#   choice.) Evidence only: samples below the limit of detection, floor at its bound.
#   Not assessed: no blank wells (the ratio would compare the lowest standard with itself).
detect_L5 <- function(ctx, thresh = PATTERN_THRESH) {
  lo1 <- .th(thresh, "l5_lowest_over_blank"); lo2 <- .th(thresh, "l5_lowest_over_blank_strong")
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid); w <- .pe_wells(ctx, cid); b <- .pe_blank_row(ctx, cid)
    if (is.null(b) || is.null(w) || b$n_blank < 1 || !is.finite(b$blank_mean) || b$blank_mean <= 0)
      return(.pe_cr("not_assessed", list(plate = pl), "No usable blank wells: the lowest standard cannot be compared with the blank.", c("blanks", "standards")))
    lo <- .pe_lowest_raw(w); ratio <- lo / b$blank_mean
    ev <- list(plate = pl, lowest_standard = .pe_r(lo, 2), blank_mean = .pe_r(b$blank_mean, 2), lowest_over_blank_x = .pe_r(ratio, 2))
    if (.pe_gt(ratio, lo2)) .pe_cr("detected", ev, sprintf("The lowest standard is %.1f times the blank (more than %g): the series stops well above the floor.", ratio, lo2))
    else if (.pe_gt(ratio, lo1)) .pe_cr("indicated", ev, sprintf("The lowest standard is %.2f times the blank (more than %g, at most %g).", ratio, lo1, lo2))
    else .pe_cr("not_detected", ev, "The lowest standard is close to the blank.")
  })
  ex <- list()
  sm <- .pe_sub(ctx, "samples")
  if (.fd_has(sm, "censor_class")) ex$share_samples_below_lod <- .pe_r(mean(sm$censor_class %in% c("below_lod", "no_response")), 3)
  .pe_agg(ctx, cres, "have a standard series that stops above the blank", ex)
}

# L6 Standards or samples read below the blank.  assess: auto.
#   detected  the lowest standard level (mean of its wells) is below the blank mean.
#   indicated not used.
#   Not implemented: the sample side (lowest samples below the blank): the raw sample responses are not in the
#   context. Not assessed: no blank wells.
detect_L6 <- function(ctx, thresh = PATTERN_THRESH) {
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid); w <- .pe_wells(ctx, cid); b <- .pe_blank_row(ctx, cid)
    if (is.null(b) || is.null(w) || b$n_blank < 1 || !is.finite(b$blank_mean))
      return(.pe_cr("not_assessed", list(plate = pl), "No blank wells to compare with.", c("blanks", "standards")))
    lo <- .pe_lowest_raw(w)
    ev <- list(plate = pl, lowest_standard = .pe_r(lo, 2), blank_mean = .pe_r(b$blank_mean, 2),
               lowest_over_blank_x = .pe_r(if (b$blank_mean > 0) lo / b$blank_mean else NA_real_, 3))
    if (.pe_lt(lo, b$blank_mean * .th(thresh, "l6_lowest_vs_blank")))
      .pe_cr("detected", ev, "The lowest standard reads below the blank.")
    else .pe_cr("not_detected", ev, "The lowest standard reads at or above the blank.")
  })
  r <- .pe_agg(ctx, cres, "read below the blank", .pe_ev_finding(ctx, "response-offset"))
  r$reason <- paste(r$reason, "Samples below the blank were not assessed (sample responses not in the context).")
  r
}

# L7 No blank wells.  assess: auto.  detected: the curve has no blank wells. Not assessed only when the blank
# summary was not supplied at all (a fetch failure); an empty summary means no blanks.
detect_L7 <- function(ctx, thresh = PATTERN_THRESH) {
  if (!is.data.frame(ctx$blanks)) return(.pe_na("The blank wells were not fetched for this unit.", "blanks"))
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    b <- .pe_blank_row(ctx, cid); pl <- .pe_plate(ctx, cid)
    if (b$n_blank < 1) .pe_cr("detected", list(plate = pl, blank_wells = 0), "The plate has no blank wells.")
    else .pe_cr("not_detected", list(plate = pl, blank_wells = b$n_blank), "Blank wells are present.")
  })
  .pe_agg(ctx, cres, "lack blank wells")
}

# L8 The whole low end of one plate reads high or low.  assess: partial.  Existing: heterogeneity-outlier (a).
#   Plate offsets from a median polish of the plate x dilution matrix (log10 of the mean raw response of the
#   included wells) over the 3 most dilute dilutions shared by 6 or more plates. z = (offset - median offset) /
#   max(robust SD of offsets, 0.03).
#   detected  |z| > 4 and at least 2 of the 3 levels deviate from the other plates in the direction of the offset.
#   indicated the plate's lower asymptote is an outlier among the plates (robust z above 3.5, pooled Bayesian fit
#             of 5 or more plates: the existing rule) but the offset test is not flagged or could not be made.
#   Not assessed: fewer than 6 plates sharing 3 levels (and no outlier test either); no standard wells.
#   Offsets are recomputed here from the standards; the worker stores none.
detect_L8 <- function(ctx, thresh = PATTERN_THRESH) {
  minp <- .th(thresh, "l8_min_plates"); nlev <- .th(thresh, "l8_levels"); zc <- .th(thresh, "l8_z")
  fl <- .th(thresh, "l8_floor_sd"); same <- .th(thresh, "l8_levels_same_direction")
  W <- .pe_wells(ctx)
  Wo <- .pe_wells(ctx, NULL, "other_plates")
  off <- NULL; why <- NULL
  if (is.null(W)) why <- "No standard wells for this unit."
  else {
    A <- rbind(W, if (!is.null(Wo)) Wo)
    A <- A[A$included & is.finite(A$raw) & A$raw > 0 & is.finite(A$dilution), , drop = FALSE]
    pl <- tapply(A$curve_id, A$dilution, function(x) length(unique(x)))
    ok <- as.numeric(names(pl))[pl >= minp]
    if (length(ok) < nlev) why <- sprintf("Fewer than %d dilution levels are shared by %d or more plates.", nlev, minp)
    else {
      lv <- utils::head(sort(ok, decreasing = TRUE), nlev)
      A <- A[A$dilution %in% lv, , drop = FALSE]
      A$y <- log10(A$raw)
      cell <- stats::aggregate(y ~ curve_id + dilution, data = A, FUN = mean)
      cid_all <- sort(unique(cell$curve_id))
      M <- matrix(NA_real_, length(cid_all), length(lv), dimnames = list(cid_all, as.character(lv)))
      for (i in seq_len(nrow(cell))) M[cell$curve_id[i], as.character(cell$dilution[i])] <- cell$y[i]
      M <- M[rowSums(is.finite(M)) >= 2L, , drop = FALSE]
      if (nrow(M) < minp) why <- sprintf("Fewer than %d plates share the lowest %d levels.", minp, nlev)
      else {
        mp <- stats::medpolish(M, na.rm = TRUE, trace.iter = FALSE)
        o <- mp$row; o <- o - stats::median(o)
        sdo <- max(stats::mad(o), fl)
        colmed <- apply(M, 2, stats::median, na.rm = TRUE)
        dev <- sweep(M, 2, colmed)
        nsame <- vapply(seq_along(o), function(i) sum(sign(dev[i, ]) == sign(o[i]) & abs(dev[i, ]) > 0, na.rm = TRUE), numeric(1))
        off <- list(plates = rownames(M), o = stats::setNames(o, rownames(M)), z = stats::setNames(o / sdo, rownames(M)),
                    same = stats::setNames(nsame, rownames(M)), sd = sdo, n = nrow(M))
      }
    }
  }
  # existing outlier rule on the lower asymptote
  pa <- NULL
  pm <- ctx$params
  n <- length(ctx$curve_ids)
  if (isTRUE(ctx$pooled) && n >= .th(thresh, "outlier_min_plates") && .fd_has(pm, c("term", "estimate"))) {
    a <- pm[pm$term == "a", , drop = FALSE]
    if (nrow(a) >= 2L) { z <- .fd_rz(a$estimate); pa <- stats::setNames(z, as.character(a$curve_id)) }
  }
  if (is.null(off) && is.null(pa))
    return(.pe_na(paste(why, "The lower-asymptote outlier rule (pooled Bayesian fit of 5 or more plates) was not available either."),
                  c("standards", "other_plates", "params")))
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid)
    po <- !is.null(pa) && cid %in% names(pa) && isTRUE(abs(pa[[cid]]) > .th(thresh, "outlier_z"))
    if (!is.null(off) && cid %in% off$plates) {
      z <- off$z[[cid]]; sm <- off$same[[cid]]
      ev <- list(plate = pl, offset_log10 = .pe_r(off$o[[cid]], 3), robust_z = .pe_r(z, 2), levels_same_direction = sm,
                 n_plates = off$n, robust_sd_log10 = .pe_r(off$sd, 3), lower_asymptote_robust_z = if (!is.null(pa) && cid %in% names(pa)) .pe_r(pa[[cid]], 2) else NULL)
      if (.pe_gt(abs(z), zc) && sm >= same)
        return(.pe_cr("detected", ev, sprintf("The lowest levels of this plate lie %.2f log10 %s the other plates (%.1f robust SDs); %d of %d levels move the same way.",
                                              abs(off$o[[cid]]), if (off$o[[cid]] > 0) "above" else "below", abs(z), sm, nlev)))
      if (po) return(.pe_cr("indicated", ev, "The plate's lower asymptote is an outlier among the plates, but the low-end offset test does not flag it."))
      return(.pe_cr("not_detected", ev, "The low-end offset of this plate is within the spread of the other plates."))
    }
    if (po) return(.pe_cr("indicated", list(plate = pl, lower_asymptote_robust_z = .pe_r(pa[[cid]], 2)),
                          paste("The plate's lower asymptote is an outlier among the plates; the low-end offset test could not be made:", why), "standards"))
    .pe_cr("not_assessed", list(plate = pl), paste(.fd_or(why, "This plate lacks the levels shared with the other plates."), "No outlier test either."), c("standards", "other_plates"))
  })
  .pe_agg(ctx, cres, "have the whole low end shifted", c(list(plates_in_offset_test = if (is.null(off)) 0L else off$n), .pe_ev_finding(ctx, "heterogeneity-outlier")))
}

# L10 No dose response at the low end, or a weak series.  assess: auto.  Existing: weak-standard.
#   Signal range of the series = log10(highest level mean / lowest level mean) of the standards in the fit.
#   detected  range below 0.5 log10 (a flat series).
#   indicated the strength class is very weak or weak (the weak-standard finding) but the range is 0.5 or more,
#             or the range could not be computed.
#   Not assessed: flow, ECL; no strength row and no standards.
detect_L10 <- function(ctx, thresh = PATTERN_THRESH) {
  pf <- .pe_platform(ctx)
  if (pf %in% c("flow", "ECL")) return(.pe_na(sprintf("Not judged: no thresholds for %s.", pf), "header"))
  rng_min <- .th(thresh, "l10_signal_range_log10")
  cres <- lapply(stats::setNames(ctx$curve_ids, ctx$curve_ids), function(cid) {
    pl <- .pe_plate(ctx, cid)
    r <- .pe_strength_row(ctx, cid); lv <- .pe_levels(.pe_wells(ctx, cid), "fit")
    rng <- if (nrow(lv) >= 2L) log10(max(lv$mean_raw) / min(lv$mean_raw)) else NA_real_
    cls <- if (is.null(r)) NA_character_ else r$class
    weak <- cls %in% c("very_weak", "weak_signal")
    if (!is.finite(rng) && is.na(cls))
      return(.pe_cr("not_assessed", list(plate = pl), "Neither the standard series nor its strength could be measured.", c("standards", "blanks", "diagnostics")))
    ev <- list(plate = pl, signal_range_log10 = .pe_r(rng, 3), class = cls)
    if (.pe_lt(rng, rng_min)) return(.pe_cr("detected", ev, sprintf("The series spans only %.2f log10 (limit %.1f): no dose response.", rng, rng_min)))
    if (weak) return(.pe_cr("indicated", ev, sprintf("The standard is weak (class %s) but the series spans %s log10.", cls, if (is.finite(rng)) sprintf("%.2f", rng) else "an unknown number of")))
    .pe_cr("not_detected", ev, if (is.finite(rng)) "The series has a clear dose response." else "The series strength is adequate (range not computed).")
  })
  .pe_agg(ctx, cres, "have a flat or very weak series", .pe_ev_finding(ctx, "weak-standard"))
}

# L1 Clean floor: derived, never a finding.  assess: auto.
#   detected      L2 to L10 are all not_detected (all assessed, none found).
#   indicated     none of L2 to L10 detected or indicated, but some could not be assessed
#                 ('no fault found', not 'clean'), provided at least one lower-end check on the standards
#                 or blanks (L2, L3, L5, L6, L10) was assessed.
#   not_detected  at least one of L2 to L10 is detected or indicated.
#   not_assessed  nothing could be assessed.
# `results` = named list of the detector results for L2..L10 (computed when NULL).
detect_L1 <- function(ctx, thresh = PATTERN_THRESH, results = NULL) {
  ids <- paste0("L", 2:10)
  if (is.null(results)) results <- stats::setNames(lapply(ids, function(i) get(paste0("detect_", i), mode = "function")(ctx, thresh)), ids)
  lv <- vapply(results[ids], function(r) r$level, character(1))
  ev <- as.list(lv)
  names(ev) <- paste0("level_", ids)
  found <- ids[lv %in% c("detected", "indicated")]
  na <- ids[lv == "not_assessed"]
  if (length(found))
    return(.pe_res("not_detected", ev, sprintf("Not a clean floor: %s found.", paste(found, collapse = ", "))))
  if (!length(na)) return(.pe_res("detected", ev, "None of L2 to L10 is present and all were assessed: a clean floor."))
  core <- c("L2", "L3", "L5", "L6", "L10")
  if (any(lv[core] != "not_assessed"))
    return(.pe_res("indicated", ev, sprintf("No fault found in the lower-end checks that could run; not assessed: %s. This is 'no fault found', not 'clean'.", paste(na, collapse = ", ")),
                   unique(unlist(lapply(results[na], function(r) r$needs_missing)))))
  .pe_na(sprintf("None of the core lower-end checks could be assessed (%s not assessed).", paste(na, collapse = ", ")),
         unique(unlist(lapply(results[na], function(r) r$needs_missing))), ev)
}

# =============================================================================
# EVALUATION
# =============================================================================
.pe_json <- function(x) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("pattern_evaluate() needs the jsonlite package")
  as.character(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null", digits = NA))
}

# pattern_evaluate(ctx_list, cards): applies the 19 detectors to every unit. ctx_list is a list of
# contexts (from pattern_ctx_all) or one context. Returns a data frame with one row per unit x pattern
# (curve_id NA) plus one row per curve where a curve-level pattern is detected or indicated:
#   unit, curve_id, pattern, title, end, level, evidence_json, reason, needs_missing (collapsed with ', '),
#   rule_version, assess (from the card).
# A detector that fails returns not_assessed with the error in `reason` (nothing is dropped silently).
pattern_evaluate <- function(ctx_list, cards = pattern_cards(), thresh = PATTERN_THRESH) {
  if (!is.null(ctx_list$curve_ids)) ctx_list <- list(ctx_list)     # a single context
  acc <- list()      # one entry per output row, filled by add() below, then made into one data frame
  for (ctx in ctx_list) {
    res <- list()
    for (id in setdiff(PATTERN_IDS, "L1")) {
      fn <- get(cards[[id]]$detector$fn, mode = "function")
      res[[id]] <- tryCatch(fn(ctx, thresh), error = function(e)
        .pe_na(paste("Detector error:", conditionMessage(e)), "standards"))
    }
    res[["L1"]] <- tryCatch(detect_L1(ctx, thresh, results = res[paste0("L", 2:10)]), error = function(e)
      .pe_na(paste("Detector error:", conditionMessage(e))))
    for (id in PATTERN_IDS) {
      r <- res[[id]]; cd <- cards[[id]]
      add <- function(cid, level, ev, reason, needs) {
        n <- length(acc$unit) + 1L
        acc$unit[n] <<- ctx$unit; acc$curve_id[n] <<- cid; acc$pattern[n] <<- id; acc$title[n] <<- cd$title
        acc$end[n] <<- cd$end; acc$level[n] <<- level; acc$evidence_json[n] <<- .pe_json(ev)
        acc$reason[n] <<- reason; acc$needs_missing[n] <<- paste(needs, collapse = ", ")
        acc$assess[n] <<- cd$detector$assess
      }
      add(NA_character_, r$level, r$evidence, r$reason, r$needs_missing)
      for (cid in names(r$by_curve))
        if (r$by_curve[[cid]]$level %in% c("detected", "indicated")) {
          b <- r$by_curve[[cid]]
          add(cid, b$level, b$evidence, b$reason, b$needs_missing)
        }
    }
  }
  if (!length(acc$unit)) return(NULL)
  out <- data.frame(unit = acc$unit, curve_id = acc$curve_id, pattern = acc$pattern, title = acc$title,
                    end = acc$end, level = acc$level, evidence_json = acc$evidence_json, reason = acc$reason,
                    needs_missing = acc$needs_missing, rule_version = pattern_rule_version(),
                    assess = acc$assess, stringsAsFactors = FALSE)
  rownames(out) <- NULL
  out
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

# =============================================================================
# FINDING -> CARD MAP
# =============================================================================
# finding_card_map(file): src/help/patterns/finding_map.yaml as a data frame, one row per finding id of
# fit_diagnostics_findings.R: finding, cards (list column: card ids, empty when the finding belongs to no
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
