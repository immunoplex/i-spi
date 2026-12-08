# =============================================================================
# fit_diagnostics_report.R  --  one experiment's compute-fit diagnostics, as
# something a person OR an LLM can read, plus a rule-based assessment.
#
# Why: a pooled (hierarchical) Bayesian fit can look "odd" for several different
# reasons -- sampler trouble, one plate that fails the quantification gates (a
# model is only eligible when EVERY plate passes), or plates that are not really
# exchangeable (different signal level / day). The numbers that separate those
# causes are all persisted (calib_fit, calib_fit_diag, calib_hyperparam,
# calib_param, calib_gate, calib_loo) but live in six tables nobody reads side by
# side. This puts them in one document, then says what they imply.
#
# Pure functions over plain data frames (so they are testable without a DB);
# only fit_diag_fetch() touches the pool.
#
#   d   <- fit_diag_fetch(pool, project, study, experiment)
#   rep <- fit_diag_build(d, scope)
#   fit_diag_report_text(rep)   # Markdown, written for an LLM to read
#   fit_diag_report_json(rep)   # the same content, structured
#   fit_diag_notice(rep)        # NULL, or list(severity, text) for the UI
#
# FIT UNIT = (multiplate_group_id, job_id), not the group alone. The worker saves
# per curve, so submitting plates 1-5, then 6-10, then 1-10 leaves one group whose
# rows come from several jobs; only the latest job's fit of each curve survives.
# Each unit is therefore assessed on its own, and the report says how many plates
# were pooled in it.
# =============================================================================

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

.fd_n  <- function(x) suppressWarnings(as.numeric(x))
.fd_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a
.fd_has <- function(x, cols = NULL) is.data.frame(x) && nrow(x) > 0L && all(cols %in% names(x))

# bigint ids arrive as integer64; as.character() on those is only right when bit64
# is attached, so go through it explicitly. Applied once, in fit_diag_build().
.fd_id <- function(x) {
  if (inherits(x, "integer64") && requireNamespace("bit64", quietly = TRUE)) bit64::as.character.integer64(x)
  else as.character(x)
}

# Settings that change what a fit means (and so whether two fits are comparable).
FD_SETTINGS <- c("is_log_response", "is_log_independent", "model_form_list", "apply_prozone",
                 "blank_option", "adapt_delta", "bayes_chains", "bayes_warmup", "bayes_sampling",
                 "bayes_single_plate", "pcov_threshold", "include_measurement_error",
                 "noise_model", "hook_handling", "hook_mask_sd", "hook_mask_max_levels",
                 "low_end_handling", "low_end_sd", "low_end_min_sd", "low_end_levels",
                 "low_end_sides", "low_end_max_per_curve", "low_end_min_plates",
                 "group_scale_rule", "group_scale_max_plates",
                 "posterior_estimates", "posterior_zero_prob", "posterior_min_samples")

# Assay type of the experiment, from the header's own record of what the response
# value MEANS ('absorbance' = ELISA, 'mfi' = bead arrays). Same rule as
# response_var_of() in assay_response.R, kept local so this file stays standalone.
.fd_response_var <- function(header) {
  if (!.fd_has(header, "assay_response_variable")) return(NA_character_)
  v <- unique(tolower(stats::na.omit(header$assay_response_variable)))
  if (length(v) == 1L) v else if (!length(v)) NA_character_ else paste(v, collapse = "|")
}

# Platform of the experiment for the weak-standard thresholds: absorbance = ELISA,
# ecl = ECL, MFI from a FlowJo export (.xlsx plate file) = flow, other MFI = bead
# array. list(platform, assumed): with no usable header the bead-array
# thresholds are used and `assumed` is TRUE.
.fd_platform <- function(header) {
  arv <- .fd_response_var(header)
  if (is.na(arv)) return(list(platform = "bead_array", assumed = TRUE))
  if (identical(arv, "absorbance")) return(list(platform = "ELISA", assumed = FALSE))
  if (identical(arv, "ecl")) return(list(platform = "ECL", assumed = FALSE))
  if (identical(arv, "mfi")) {
    fn <- if ("file_name" %in% names(header)) tolower(as.character(header$file_name)) else character(0)
    fn <- fn[!is.na(fn) & grepl("[.]", fn)]
    ext <- sub("^.*[.]", "", fn)
    flow <- length(ext) > 0 && mean(ext %in% c("xlsx", "wsp", "fcs")) > 0.5
    return(list(platform = if (flow) "flow" else "bead_array", assumed = FALSE))
  }
  list(platform = "bead_array", assumed = TRUE)
}

# Parsed params of a run. A job record can be large (per-curve hook rows) and every fit unit of
# the job reads it again, so the last few parses are kept (keyed by the text and the parse mode).
# fromJSON is a pure function of its input, so the result is the same as parsing again.
.fd_json_cache <- new.env(parent = emptyenv())
.fd_json_cache$items <- list()
.fd_json_parse <- function(json, simplify) {
  for (it in .fd_json_cache$items)
    if (identical(it$simplify, simplify) && identical(it$json, json)) return(it$value)
  value <- jsonlite::fromJSON(json, simplifyVector = simplify)    # an error is not cached
  .fd_json_cache$items <- c(utils::tail(.fd_json_cache$items, 7L), list(list(simplify = simplify, json = json, value = value)))
  value
}

# Noise model and response adjustment recorded in a run's params (worker with
# curveR >= 0.6.0). `recorded` is FALSE for older runs (no noise_model key):
# those fits used blanks in the Bayesian likelihood and floored values <= 0.
# With curve_ids, the fit group's own record (params.groups, i-spi-compute >=
# 1.4.1) replaces the top-level keys, which are the job's last group.
.fd_run_meta <- function(json, curve_ids = NULL) {
  out <- list(recorded = FALSE, noise_model = NA_character_, offset = NA_real_,
              n_nonpositive = NA_real_, blank_option = NA_character_,
              floor_applied = FALSE, sigma_add = NA_real_, sigma_add_floor = NA_real_,
              sigma_add_unfloored = NA_real_)
  if (is.null(json) || !length(json) || is.na(json[1]) || !nzchar(json[1])) return(out)
  m <- tryCatch(.fd_json_parse(json[1], TRUE), error = function(e) NULL)
  if (is.list(m)) m <- .fd_group_overlay(json[1], m, curve_ids)
  if (is.list(m)) out$hook <- .fd_hook_meta(m$hook)
  if (is.list(m)) out$low_end <- .fd_low_end_meta(m$low_end)
  if (!is.list(m) || is.null(m$noise_model)) return(out)
  ra <- m$response_adjustment
  out$recorded      <- TRUE
  out$noise_model   <- as.character(m$noise_model)[1]
  out$offset        <- .fd_n(.fd_or(ra$offset, .fd_or(m$response_offset, 0)))[1]
  out$n_nonpositive <- .fd_n(.fd_or(ra$n_nonpositive, NA))[1]
  out$blank_option  <- as.character(.fd_or(ra$blank_option, NA))[1]
  np <- m$noise_params
  if (is.list(np)) {
    out$floor_applied       <- isTRUE(np$floor_applied)
    out$sigma_add           <- .fd_n(.fd_or(np$sigma_add, NA))[1]
    out$sigma_add_floor     <- .fd_n(.fd_or(np$sigma_add_floor, NA))[1]
    out$sigma_add_unfloored <- .fd_n(.fd_or(np$sigma_add_unfloored, NA))[1]
  }
  out
}

# A job fits several groups (antigen x feature) into one calib_run row. From
# i-spi-compute 1.4.1, params.groups holds one record per group: curve_ids plus
# that group's noise_model, noise_params, response_offset, response_adjustment
# and hook settings (its per-curve hook rows stay in params.hook.curves, which
# then covers every group). Returns m with the record of the group containing
# curve_ids in place of those top-level keys; m unchanged when there is none.
.FD_GROUP_KEYS <- c("noise_model", "noise_params", "response_offset", "response_adjustment", "hook", "low_end")
.fd_group_overlay <- function(json, m, curve_ids) {
  if (!length(curve_ids)) return(m)
  gs <- tryCatch(.fd_json_parse(json, FALSE)$groups, error = function(e) NULL)
  if (!is.list(gs) || !length(gs)) return(m)
  key <- function(x) { x <- suppressWarnings(as.numeric(unlist(x))); format(x[is.finite(x)], scientific = FALSE, trim = TRUE) }
  want <- key(curve_ids)
  hit <- Filter(function(g) is.list(g) && any(key(g$curve_ids) %in% want), gs)
  if (!length(hit)) return(m)
  g <- tryCatch(jsonlite::fromJSON(jsonlite::toJSON(hit[[1]], auto_unbox = TRUE, null = "null", digits = NA),
                                   simplifyVector = TRUE), error = function(e) NULL)
  if (!is.list(g)) return(m)
  curves <- if (is.list(m$hook)) m$hook$curves else NULL
  for (k in .FD_GROUP_KEYS) m[k] <- list(g[[k]])
  if (is.list(m$hook) && !is.null(curves)) m$hook$curves <- curves
  m
}

# Hook (prozone) handling recorded in a run's params (i-spi-compute >= 1.4.0):
# list(handling, source, hook_mask_sd, hook_mask_max_levels, rule_version,
# noise_source, curves) or NULL for older runs. `curves` is one row per curve
# (curve_id as character) and is present only under "mask".
.fd_hook_meta <- function(h) {
  if (!is.list(h) || is.null(h$handling)) return(NULL)
  cv <- h$curves
  if (is.data.frame(cv) && nrow(cv) && "curve_id" %in% names(cv)) cv$curve_id <- as.character(cv$curve_id)
  else cv <- NULL
  list(handling = as.character(h$handling)[1], source = as.character(.fd_or(h$source, NA))[1],
       hook_mask_sd = .fd_n(.fd_or(h$hook_mask_sd, NA))[1],
       hook_mask_max_levels = .fd_n(.fd_or(h$hook_mask_max_levels, NA))[1],
       rule_version = as.character(.fd_or(h$rule_version, NA))[1],
       noise_source = if (is.list(h$noise)) "model" else "replicate SD",
       curves = cv)
}

# Low-end (dilute-end) outlier record in a run's params (i-spi-compute >= 1.6.0):
# list(handling, low_end_sd, ..., n_curves, n_assessed, flags, not_assessed) or
# NULL for older runs. `flags` / `not_assessed` are data frames (curve_id as
# character) or NULL.
.fd_low_end_meta <- function(l) {
  if (!is.list(l) || is.null(l$handling)) return(NULL)
  df <- function(x) if (is.data.frame(x) && nrow(x) && "curve_id" %in% names(x)) {
    x$curve_id <- as.character(x$curve_id); x } else NULL
  list(handling = as.character(l$handling)[1], low_end_sd = .fd_n(.fd_or(l$low_end_sd, NA))[1],
       low_end_min_sd = .fd_n(.fd_or(l$low_end_min_sd, NA))[1],
       low_end_levels = .fd_n(.fd_or(l$low_end_levels, NA))[1],
       low_end_min_plates = .fd_n(.fd_or(l$low_end_min_plates, NA))[1],
       rule_version = as.character(.fd_or(l$rule_version, NA))[1],
       n_curves = .fd_n(.fd_or(l$n_curves, NA))[1], n_assessed = .fd_n(.fd_or(l$n_assessed, NA))[1],
       flags = df(l$flags), not_assessed = df(l$not_assessed))
}

# Strength of each plate's standard against its own plate (help:
# data.results.weak_standard). `ss` = fetch_calib_standard_strength_scoped()
# rows; `platform` picks the cut-offs (FD_WEAK_THRESH). One row per curve with
#   signal_to_blank  top standard / median blank (lowest standard level if no blanks)
#   pct_above        % of the plate's test samples reading above the top standard
#   plate_headroom   highest response on the plate / top standard
#   class            very_weak | weak_signal | below_samples | samples_above | ok |
#                    not_judged (no thresholds for the platform) | NA (not measurable)
#   above_warn       TRUE when the share above reaches the platform's warning level
# The first class that applies wins, in that order.
.fd_standard_strength <- function(ss, platform = "bead_array", W = FD_WEAK_THRESH) {
  if (!.fd_has(ss, c("curve_id", "std_top"))) return(NULL)
  top <- .fd_n(ss$std_top)
  blank <- .fd_n(.fd_or(ss$blank_median, NA)); bottom <- .fd_n(.fd_or(ss$std_bottom, NA))
  base <- ifelse(is.finite(blank) & blank > 0, blank, bottom)
  sb <- ifelse(is.finite(top) & is.finite(base) & base > 0, top / base, NA_real_)
  ns <- .fd_n(.fd_or(ss$n_samples, NA)); na <- .fd_n(.fd_or(ss$n_above, NA))
  ex <- ifelse(is.finite(ns) & ns > 0, na / ns, NA_real_)
  hr <- ifelse(is.finite(top) & top > 0, .fd_n(.fd_or(ss$plate_max, NA)) / top, NA_real_)
  t <- W[[platform]]
  if (is.null(t)) {
    cls <- ifelse(is.finite(sb), "not_judged", NA_character_)
    warn <- rep(FALSE, length(cls))
  } else {
    above <- is.finite(ex) & ex >= t$above_info
    cls <- ifelse(is.finite(sb) & sb < t$very_weak, "very_weak",
           ifelse(is.finite(sb) & sb < t$weak, "weak_signal",
           ifelse(above & is.finite(hr) & hr >= t$headroom, "below_samples",
           ifelse(above, "samples_above",
           ifelse(is.finite(sb), "ok", NA_character_)))))
    warn <- is.finite(.fd_n(t$above_warn)) & is.finite(ex) & ex >= .fd_n(t$above_warn)
  }
  data.frame(curve_id = as.character(ss$curve_id),
             method = if ("method" %in% names(ss)) as.character(ss$method) else NA_character_,
             std_top = top, blank = base, signal_to_blank = sb, samples = ns,
             pct_above = 100 * ex, plate_headroom = hr, class = cls, above_warn = warn,
             stringsAsFactors = FALSE)
}

# Which cascade tier supplies each setting for one (feature, antigen), who set it and
# when, and whether it differs from the study-level value. Tiers: study < experiment <
# feature < antigen (deepest non-wildcard column of the override row); no override row
# means the value is inherited (project / system default).
.fd_prov <- function(settings, overrides, study_settings, feature, antigen) {
  if (!length(settings)) return(NULL)
  tier_of <- function(o) ifelse(o$antigen != "__none__", "antigen",
               ifelse(o$feature != "__none__", "feature",
                 ifelse(o$experiment != "__none__", "experiment", "study")))
  rank <- c(study = 2L, experiment = 3L, feature = 4L, antigen = 5L)
  rows <- lapply(names(settings), function(p) {
    o <- if (.fd_has(overrides, c("param", "value"))) overrides[overrides$param == p &
           overrides$feature %in% c("__none__", feature) & overrides$antigen %in% c("__none__", antigen), , drop = FALSE] else NULL
    win <- if (.fd_has(o)) { o$tier <- tier_of(o); o[which.max(rank[o$tier]), , drop = FALSE] } else NULL
    sv <- if (.fd_has(study_settings, c("param", "value"))) study_settings$value[match(p, study_settings$param)] else NA_character_
    v  <- as.character(settings[[p]])
    src <- if (is.null(win)) "default" else win$tier
    data.frame(param = p, value = v, source = src,
               set_by = if (is.null(win)) NA_character_ else win$set_by,
               set_at = if (is.null(win)) NA_character_ else win$set_at,
               study_value = sv,
               differs = !is.null(win) && rank[[win$tier]] >= 3L && !is.na(sv) && !identical(tolower(v), tolower(sv)),
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

# Scale each stored curve was fitted on, from deviations measured in SQL.
.fd_scale <- function(dev_raw, dev_log10, dev_ln, tol = 1e-6) {
  vapply(seq_along(dev_raw), function(i) {
    v <- c(raw = dev_raw[i], log10 = dev_log10[i], ln = dev_ln[i]); v <- v[is.finite(v)]
    if (!length(v)) return(NA_character_)
    k <- names(v)[which.min(v)]
    if (v[[k]] < tol) k else "other"
  }, character(1))
}

.fd_fmt <- function(x, digits = 4) {
  x <- .fd_n(x)
  vapply(x, function(v) if (is.na(v)) "NA" else trimws(formatC(signif(v, digits), format = "fg", digits = digits)),
         character(1))
}

# Robust z (median / MAD); NA when the spread is zero or there is too little to say.
.fd_rz <- function(x) {
  x <- .fd_n(x); m <- stats::median(x, na.rm = TRUE)
  s <- 1.4826 * stats::mad(x, constant = 1, na.rm = TRUE)
  if (!is.finite(s) || s == 0) rep(NA_real_, length(x)) else (x - m) / s
}

.fd_md_table <- function(df, max_rows = 120L) {
  if (!is.data.frame(df) || !nrow(df)) return("_(none)_")
  cut <- nrow(df) > max_rows
  df  <- utils::head(df, max_rows)
  df[] <- lapply(df, function(col) {
    if (is.numeric(col)) .fd_fmt(col)
    else ifelse(is.na(col), "NA", gsub("|", "/", as.character(col), fixed = TRUE))
  })
  c(paste0("| ", paste(names(df), collapse = " | "), " |"),
    paste0("|", paste(rep("---", ncol(df)), collapse = "|"), "|"),
    vapply(seq_len(nrow(df)), function(i) paste0("| ", paste(unlist(df[i, ]), collapse = " | "), " |"),
           character(1)),
    if (cut) "_(truncated)_")
}

# ---- fetch ------------------------------------------------------------------
# Every piece is optional: an older database may lack calib_fit_diag /
# calib_hyperparam, and the report should degrade to "not available", not fail.
fit_diag_fetch <- function(pool, project, study, experiment) {
  try1 <- function(f) tryCatch(f(), error = function(e) { message("[fit-diag] ", conditionMessage(e)); NULL })
  groups <- try1(function() .calib_q(pool, sprintf(
    "SELECT curve_id, multiplate_group_id FROM %s
      WHERE project_id = $1 AND study_accession = $2 AND experiment_accession = $3",
    .tbl("curve_lookup")), params = list(project, study, experiment)))
  lookup <- try1(function() fetch_curve_lookup_scoped(pool, project, study, experiment))
  # Effective settings per (feature, antigen): the cascade can differ by antigen.
  settings <- try1(function() {
    fa <- unique(lookup[intersect(c("feature", "antigen"), names(lookup))])
    do.call(rbind, lapply(seq_len(nrow(fa)), function(i) {
      r <- resolve_settings_scoped(pool, project, study, experiment, feature = fa$feature[i], antigen = fa$antigen[i])
      r <- r[r$param_name %in% FD_SETTINGS, , drop = FALSE]
      if (!nrow(r)) return(NULL)
      data.frame(feature = fa$feature[i], antigen = fa$antigen[i], param = r$param_name,
                 value = as.character(r$value_text), stringsAsFactors = FALSE)
    }))
  })
  # Provenance: the override rows that exist for this experiment (any tier, with who/when)
  # and what the STUDY-level value is, so an experiment/feature/antigen override that
  # differs from it can be called out.
  overrides <- try1(function() {
    o <- export_settings_scoped(pool, project, study)
    o <- o[o$param_name %in% FD_SETTINGS & o$experiment_accession %in% c("__none__", experiment), , drop = FALSE]
    if (!nrow(o)) return(NULL)
    val <- vapply(seq_len(nrow(o)), function(i) {
      if (!is.na(o$param_boolean_value[i])) tolower(as.character(o$param_boolean_value[i]))
      else if (!is.na(o$param_character_value[i])) as.character(o$param_character_value[i])
      else if (!is.na(o$param_numeric_value[i])) as.character(o$param_numeric_value[i])
      else as.character(o$param_integer_value[i])
    }, character(1))
    data.frame(experiment = o$experiment_accession, feature = o$feature, antigen = o$antigen,
               param = o$param_name, value = val, set_by = as.character(o$param_user),
               set_at = format(o$updated_at, "%Y-%m-%d %H:%M"), stringsAsFactors = FALSE)
  })
  study_settings <- try1(function() {
    r <- resolve_settings_scoped(pool, project, study)
    r <- r[r$param_name %in% FD_SETTINGS, , drop = FALSE]
    data.frame(param = r$param_name, value = as.character(r$value_text), stringsAsFactors = FALSE)
  })
  list(
    lookup = lookup, settings = settings, overrides = overrides, study_settings = study_settings,
    header = try1(function() fetch_raw_header(pool, project, study, experiment)),
    std    = try1(function() fetch_calib_standards_summary_scoped(pool, project, study, experiment)),
    std_hook = try1(function() fetch_calib_standards_hook_scoped(pool, project, study, experiment)),
    std_strength = try1(function() fetch_calib_standard_strength_scoped(pool, project, study, experiment)),
    blanks = try1(function() fetch_calib_blanks_summary_scoped(pool, project, study, experiment)),
    groups = groups,
    fit    = try1(function() fetch_calib_fit_scoped(pool, project, study, experiment)),
    diag   = try1(function() fetch_calib_fit_diag_scoped(pool, project, study, experiment)),
    hyper  = try1(function() fetch_calib_hyperparam_scoped(pool, project, study, experiment)),
    param  = try1(function() fetch_calib_param_scoped(pool, project, study, experiment)),
    gate   = try1(function() fetch_calib_gate_scoped(pool, project, study, experiment)),
    loo    = try1(function() fetch_calib_loo_scoped(pool, project, study, experiment)),
    run    = try1(function() fetch_calib_run_scoped(pool, project, study, experiment)),
    # Frames for the pattern engine (pattern_engine.R). Each is optional: a pattern
    # that needs a missing one is reported as 'not assessed', never skipped silently.
    std_wells   = try1(function() fetch_calib_standards_scoped(pool, project, study, experiment)),
    samples     = try1(function() fetch_calib_samples_scoped(pool, project, study, experiment)),
    diagnostics = try1(function() fetch_calib_diagnostics_scoped(pool, project, study, experiment)))
}

# ---- fit units --------------------------------------------------------------
# One row per (curve, method): which fit unit it belongs to and its selected model.
.fd_units <- function(d) {
  fit <- d$fit
  if (!.fd_has(fit, c("curve_id", "method"))) return(NULL)
  fit$curve_id <- as.character(fit$curve_id)
  best <- fit[fit$is_best %in% TRUE, , drop = FALSE]
  if (!nrow(best)) return(NULL)
  best <- best[!duplicated(best[c("curve_id", "method")]), , drop = FALSE]
  grp <- if (.fd_has(d$groups, c("curve_id", "multiplate_group_id")))
           stats::setNames(as.character(d$groups$multiplate_group_id), as.character(d$groups$curve_id))
         else character(0)
  g <- unname(grp[best$curve_id]); g[is.na(g)] <- "ungrouped"
  job <- as.character(.fd_or(best$job_id, "unknown")); job[is.na(job)] <- "unknown"
  data.frame(
    curve_id = best$curve_id, method = best$method, model = best$model_name,
    group = g, job_id = job, unit = paste(best$method, substr(g, 1, 8), substr(job, 1, 8), sep = "/"),
    is_fallback = best$is_fallback %in% TRUE,
    plateid  = if ("plateid"  %in% names(best)) as.character(best$plateid)  else NA_character_,
    antigen  = if ("antigen"  %in% names(best)) as.character(best$antigen)  else NA_character_,
    feature  = if ("feature"  %in% names(best)) as.character(best$feature)  else NA_character_,
    source   = if ("source"   %in% names(best)) as.character(best$source)   else NA_character_,
    wavelength = if ("wavelength" %in% names(best)) as.character(best$wavelength) else NA_character_,
    stringsAsFactors = FALSE)
}

# ---- one unit ---------------------------------------------------------------
.fd_unit <- function(u, d, TH) {
  cids <- u$curve_id; n <- length(cids)
  method <- u$method[1]
  model  <- names(sort(table(u$model), decreasing = TRUE))[1]
  plates <- ifelse(is.na(u$plateid), u$curve_id, u$plateid)
  F <- list(); add <- function(id, sev, msg, evidence = "", action = "")
    F[[length(F) + 1L]] <<- data.frame(unit = u$unit[1], finding = id, severity = sev,
      message = msg, evidence = evidence, action = action, stringsAsFactors = FALSE)
  info <- list(unit = u$unit[1], method = method, group = u$group[1], job_id = u$job_id[1],
               model = model, n_plates = n, plates = plates,
               antigen = u$antigen[1], feature = u$feature[1], source = u$source[1],
               wavelength = u$wavelength[1], mixed_models = length(unique(u$model)) > 1L,
               fallback = any(u$is_fallback))
  tabs <- list()
  if (info$mixed_models)
    add("mixed-models", "info", "Plates in this fit unit selected different models.",
        paste(names(table(u$model)), table(u$model), sep = ":", collapse = ", "))

  # -- response scale actually fitted, run parameters, and settings drift ---------------
  sm <- d$std
  if (.fd_has(sm, c("curve_id", "dev_raw"))) {
    sm <- sm[sm$curve_id %in% cids & sm$method == method, , drop = FALSE]
    if (nrow(sm)) {
      sc <- .fd_scale(.fd_n(sm$dev_raw), .fd_n(sm$dev_log10), .fd_n(sm$dev_ln))
      info$scale <- names(sort(table(sc), decreasing = TRUE))[1]
      info$n_std <- sum(.fd_n(sm$n_std)); info$n_std_included <- sum(.fd_n(sm$n_included))
      info$raw_range <- c(min(.fd_n(sm$raw_min), na.rm = TRUE), max(.fd_n(sm$raw_max), na.rm = TRUE))
    }
  }
  info$assay <- .fd_response_var(d$header)
  nu_val <- NA_real_
  rn <- d$run
  if (.fd_has(rn, c("job_id", "params")) && u$job_id[1] %in% as.character(rn$job_id))
    info$job_params <- as.character(rn$params[match(u$job_id[1], as.character(rn$job_id))])
  st <- d$settings
  if (.fd_has(st, c("param", "value"))) {
    st <- st[(is.na(u$antigen[1]) | st$antigen == u$antigen[1]) & (is.na(u$feature[1]) | st$feature == u$feature[1]), , drop = FALSE]
    info$settings <- stats::setNames(st$value, st$param)
    info$setting_prov <- .fd_prov(info$settings, d$overrides, d$study_settings, u$feature[1], u$antigen[1])
    # An override that changes a setting away from the study value is the usual reason
    # "I changed the setting but nothing happened"; say where it lives and who set it.
    ov <- info$setting_prov[info$setting_prov$differs, , drop = FALSE]
    for (k in seq_len(nrow(ov))) {
      crit <- ov$param[k] %in% c("is_log_response", "is_log_independent")
      add("setting-overridden", if (crit) "warn" else "info",
          sprintf("%s=%s is set at the %s level here, overriding the study value (%s).",
                  ov$param[k], ov$value[k], ov$source[k], ov$study_value[k]),
          sprintf("set by %s on %s", .fd_or(ov$set_by[k], "?"), .fd_or(ov$set_at[k], "?")),
          "If this is not intended, revert it in Change Study Settings at this scope, then recompute.")
    }
    lr <- info$settings[["is_log_response"]]
    if (!is.null(info$scale) && info$scale %in% c("raw", "log10") && !is.null(lr) && !is.na(lr)) {
      want <- if (identical(tolower(lr), "true")) "log10" else "raw"
      if (!identical(info$scale, want))
        add("settings-stale", "warn",
            sprintf("This fit used the %s response scale, but the current setting is_log_response=%s (%s). The stored results do not reflect the current setting.",
                    info$scale, lr, want),
            sprintf("fitted scale=%s; current setting expects=%s", info$scale, want),
            "Recompute so the stored fit matches the intended scale, or restore the setting that produced it.")
    }
  }

  # -- sampler / optimizer -----------------------------------------------------
  dg <- d$diag
  dg <- if (.fd_has(dg, "curve_id")) dg[as.character(dg$curve_id) %in% cids & dg$method == method, , drop = FALSE] else NULL
  if (.fd_has(dg)) {
    key <- paste(dg$fit_seed, round(.fd_n(dg$fit_seconds), 2))
    n_fits <- length(unique(key))
    info$fit_mode <- if (n > 1L && n_fits == 1L) "pooled (one joint fit)"
                     else if (n_fits == n) "per-plate (independent fits)" else "mixed"
    one <- dg[!duplicated(key), , drop = FALSE]
    mx <- function(c) suppressWarnings(max(.fd_n(one[[c]]), na.rm = TRUE))
    mn <- function(c) suppressWarnings(min(.fd_n(one[[c]]), na.rm = TRUE))
    fin <- function(v) if (is.finite(v)) v else NA_real_
    s <- list(n_fits = n_fits, rhat_max = fin(mx("rhat_max")),
              ess_bulk_min = fin(mn("ess_bulk_min")), ess_tail_min = fin(mn("ess_tail_min")),
              n_divergent = fin(sum(.fd_n(one$n_divergent), na.rm = TRUE)),
              pct_divergent = fin(mx("pct_divergent")),
              max_treedepth_hit = fin(sum(.fd_n(one$max_treedepth_hit), na.rm = TRUE)),
              ebfmi_min = fin(mn("ebfmi_min")),
              fit_seconds = fin(mx("fit_seconds")),
              converged = if (any(one$converged %in% FALSE)) FALSE else if (all(is.na(one$converged))) NA else TRUE,
              hessian_condition_number = fin(mx("hessian_condition_number")))
    info$sampler <- s
    if (identical(method, "bayesian")) {
      ev <- function(...) paste(sprintf(...), collapse = "; ")
      if (isFALSE(s$converged)) add("sampler-not-converged", "error", "The fit reports it did not converge.")
      if (!is.na(s$rhat_max) && s$rhat_max > TH$rhat_err)
        add("sampler-rhat", "error", "Chains disagree (R-hat well above 1).", ev("rhat_max=%s", .fd_fmt(s$rhat_max)),
            "Do not trust these estimates; refit with more warmup/sampling and a higher adapt_delta.")
      else if (!is.na(s$rhat_max) && s$rhat_max > TH$rhat_warn)
        add("sampler-rhat", "warn", "R-hat slightly above 1.", ev("rhat_max=%s", .fd_fmt(s$rhat_max)),
            "Refit with more sampling iterations.")
      ess <- suppressWarnings(min(s$ess_bulk_min, s$ess_tail_min, na.rm = TRUE))
      if (is.finite(ess) && ess < TH$ess_err)
        add("sampler-ess", "error", "Effective sample size is very low.", ev("ess_min=%s", .fd_fmt(ess)),
            "Intervals and tail probabilities are unreliable; refit with more iterations.")
      else if (is.finite(ess) && ess < TH$ess_warn)
        add("sampler-ess", "warn", "Effective sample size is low.", ev("ess_min=%s", .fd_fmt(ess)),
            "Refit with more sampling iterations.")
      if (!is.na(s$n_divergent) && s$n_divergent > 0) {
        sev <- if (!is.na(s$pct_divergent) && s$pct_divergent >= TH$div_pct_err) "error" else "warn"
        add("sampler-divergences", sev, "Divergent transitions: the sampler struggled with the posterior geometry.",
            ev("n_divergent=%s; pct_divergent=%s", .fd_fmt(s$n_divergent), .fd_fmt(s$pct_divergent)),
            "Raise adapt_delta (0.95-0.99). If it persists the data do not support one pooled hierarchy (see heterogeneity).")
      }
      if (!is.na(s$max_treedepth_hit) && s$max_treedepth_hit > 0)
        add("sampler-treedepth", "warn", "Sampler hit the maximum tree depth (inefficient exploration).",
            ev("max_treedepth_hit=%s", .fd_fmt(s$max_treedepth_hit)),
            "Usually a symptom of weakly identified or conflicting plates; check heterogeneity and weak plates.")
      if (!is.na(s$ebfmi_min) && s$ebfmi_min < TH$ebfmi_warn)
        add("sampler-ebfmi", "warn", "Low E-BFMI: energy transitions are poorly explored.", ev("ebfmi_min=%s", .fd_fmt(s$ebfmi_min)))
    } else {
      if (isFALSE(s$converged)) add("freq-not-converged", "error", "The optimizer did not converge.")
      if (!is.na(s$hessian_condition_number) && s$hessian_condition_number > TH$hess_cond_warn)
        add("freq-hessian", "warn", "Near-singular covariance matrix (standard errors unreliable).",
            sprintf("hessian_condition_number=%s", .fd_fmt(s$hessian_condition_number)))
    }
  } else {
    info$fit_mode <- NA_character_
    add("no-sampler-diagnostics", "info", "No sampler/optimizer diagnostics are stored for this unit (older run, or table missing).")
  }

  # curveRfreq fits every plate on its own (no shared population, fit_seed/fit_seconds
  # are NA), so the "same seed + runtime = one joint fit" inference only holds for
  # Bayesian. Pooling-specific findings below are gated on pooled_fit.
  if (identical(method, "frequentist")) info$fit_mode <- "per-plate (independent fits)"
  pooled_fit <- !identical(method, "frequentist") && !grepl("^per-plate", .fd_or(info$fit_mode, ""))

  # -- eligibility: a model passes only if EVERY plate passes ---------------------
  ft <- d$fit
  ft <- ft[as.character(ft$curve_id) %in% cids & ft$method == method & ft$model_name == model, , drop = FALSE]
  if (.fd_has(ft, "eligible") && n > 0L) {
    bad <- ft[ft$eligible %in% FALSE, , drop = FALSE]
    info$n_ineligible <- nrow(bad)
    if (nrow(bad)) {
      gt <- d$gate
      fails <- if (.fd_has(gt, c("curve_id", "gate", "passed")))
        gt[as.character(gt$curve_id) %in% as.character(bad$curve_id) & gt$method == method &
           gt$model_name == model & gt$passed %in% FALSE, , drop = FALSE] else NULL
      pf <- if (.fd_has(fails)) sprintf("%s: %s", plates[match(as.character(fails$curve_id), cids)], fails$gate) else character(0)
      info$gate_counts <- if (.fd_has(fails)) { tb <- table(fails$gate); stats::setNames(as.integer(tb), names(tb)) } else NULL
      # Many failing plates: lead with counts per gate, list only the first few.
      gtxt <- if (!length(pf)) "gate detail unavailable" else
        paste0("by gate: ", paste(sprintf("%s=%d", names(info$gate_counts), info$gate_counts), collapse = ", "),
               "; ", if (length(pf) > 12L) paste0(paste(utils::head(pf, 12L), collapse = ", "), ", ... (+", length(pf) - 12L, " more, see table)")
                     else paste(pf, collapse = ", "))
      tabs$gate_failures <- if (.fd_has(fails)) data.frame(
        plate = plates[match(as.character(fails$curve_id), cids)], gate = fails$gate,
        detail = if ("detail" %in% names(fails)) fails$detail else NA_character_, stringsAsFactors = FALSE) else NULL
      add("eligibility", if (nrow(bad) == n) "error" else "warn",
          sprintf("%d of %d plates fail the quantification gates for the selected model%s.", nrow(bad), n,
                  if (pooled_fit) "; a pooled model counts as ineligible if any plate fails" else ""),
          gtxt, "Inspect or mask the failing plate(s)' standards, or fit them separately from the rest.")
      info$ineligible_plates <- plates[match(as.character(bad$curve_id), cids)]
    }
    if (any(u$is_fallback)) add("fallback", "warn",
      "No model passed eligibility on all plates, so the best available model was used as a fallback.")
  }

  # -- per-plate parameters: heterogeneity and weak plates (Bayesian) -----------------
  pm <- d$param
  pm <- if (.fd_has(pm, c("curve_id", "term"))) pm[as.character(pm$curve_id) %in% cids & pm$method == method &
                                                    pm$model_name == model & pm$term %in% c("a", "b", "c", "d", "g"), , drop = FALSE] else NULL
  if (.fd_has(pm)) {
    pm$plate <- plates[match(as.character(pm$curve_id), cids)]
    terms <- intersect(c("a", "b", "c", "d", "g"), unique(pm$term))
    wide <- data.frame(plate = plates, stringsAsFactors = FALSE)
    for (t in terms) wide[[t]] <- .fd_n(pm$estimate[match(paste(plates, t), paste(pm$plate, pm$term))])
    pm$rel_se <- abs(.fd_n(pm$std_error) / .fd_n(pm$estimate))
    wide$max_rel_se <- vapply(plates, function(p) suppressWarnings(max(pm$rel_se[pm$plate == p & is.finite(pm$rel_se)], -Inf)), numeric(1))
    wide$max_rel_se[!is.finite(wide$max_rel_se)] <- NA_real_
    for (t in intersect(c("a", "c", "d"), terms)) wide[[paste0("z_", t)]] <- .fd_rz(wide[[t]])
    tabs$plate_params <- wide
    if (pooled_fit && n >= TH$outlier_min_plates) {
      zc <- intersect(paste0("z_", c("a", "c", "d")), names(wide))
      out <- which(apply(wide[zc], 1, function(r) any(abs(r) > TH$outlier_z, na.rm = TRUE)))
      if (length(out)) {
        info$outlier_plates <- wide$plate[out]
        add("heterogeneity-outlier", "warn",
            sprintf("%d plate(s) differ sharply from the rest on a curve parameter (robust z > %.1f).", length(out), TH$outlier_z),
            paste(vapply(out, function(i) sprintf("%s: %s", wide$plate[i],
                  paste(sprintf("%s z=%s", sub("^z_", "", zc), .fd_fmt(unlist(wide[i, zc]), 3)), collapse = ", ")),
                  character(1)), collapse = " | "),
            "A pooled hierarchy shrinks every plate toward a shared mean; exclude or separately fit the outlier plate(s).")
      }
    }
    if (pooled_fit && n >= 2L && "d" %in% terms) {
      dd <- wide$d[is.finite(wide$d)]
      sp <- if (length(dd) >= 2L && stats::median(abs(dd)) > 0) (max(dd) - min(dd)) / stats::median(abs(dd)) else NA_real_
      info$d_spread <- sp
      if (!is.na(sp) && sp > TH$d_spread_warn)
        add("heterogeneity-signal-level", "warn",
            "Upper asymptote differs a lot between plates (different signal level / run).",
            sprintf("(max-min)/median of d = %s across %d plates", .fd_fmt(sp, 3), length(dd)),
            "Plates from different days/lots are not exchangeable; fit similar plates together or per plate.")
    }
    if (pooled_fit && n >= 2L && "c" %in% terms) {
      cc <- wide$c[is.finite(wide$c)]
      if (length(cc) >= 2L && diff(range(cc)) > TH$c_spread_warn)
        add("heterogeneity-inflection", "warn", "Inflection point shifts a lot between plates.",
            sprintf("range of c = %s (fit-scale units)", .fd_fmt(diff(range(cc)), 3)))
    }
    weak <- which(is.finite(wide$max_rel_se) & wide$max_rel_se > TH$rel_se_warn)
    if (length(weak)) {
      info$weak_plates <- wide$plate[weak]
      add("weak-plate", "warn", "Some plates have poorly determined parameters (SE comparable to the estimate).",
          paste(sprintf("%s: max SE/estimate=%s", wide$plate[weak], .fd_fmt(wide$max_rel_se[weak], 3)), collapse = "; "),
          "Check that plate's standards (range, masked wells, saturation).")
    }
  }

  # -- population parameters + noise (Bayesian) -----------------------------------
  hy <- d$hyper
  hy <- if (.fd_has(hy, c("curve_id", "term"))) hy[as.character(hy$curve_id) %in% cids & hy$method == method, , drop = FALSE] else NULL
  if (.fd_has(hy)) {
    hy <- hy[as.character(hy$curve_id) == hy$curve_id[1], , drop = FALSE]
    tabs$population <- data.frame(term = hy$term, estimate = .fd_n(hy$estimate), sd = .fd_n(hy$std_error),
                                  q_lo = .fd_n(hy$q_lo), q_hi = .fd_n(hy$q_hi), stringsAsFactors = FALSE)
    g <- function(t) .fd_n(hy$estimate[hy$term == t])[1]
    if (all(is.finite(c(g("sigma_d"), g("mu_d")))) && g("mu_d") != 0 && g("sigma_d") / abs(g("mu_d")) > TH$hyper_cv_warn)
      add("population-wide", "warn", "Between-plate spread of the upper asymptote is large relative to its mean.",
          sprintf("sigma_d/mu_d = %s", .fd_fmt(g("sigma_d") / abs(g("mu_d")), 3)),
          "The pooled population is describing plates that differ more than a single hierarchy should.")
    nu <- g("nu"); nu_val <- nu
    if (is.finite(nu) && nu < TH$nu_warn)
      add("noise-heavy-tails", "warn",
          "Student-t degrees of freedom sit at their lower bound (2): the noise model cannot describe the scatter, so the fit is absorbing misfit as 'outliers'.",
          sprintf("nu=%s (bounded below at 2)", .fd_fmt(nu, 3)),
          if (identical(info$scale, "raw"))
            "The response was fitted on the raw scale, where noise grows with the signal (typical for OD). Fit on the log scale (is_log_response = true) or use the additive + proportional noise model (noise_model = add_prop)."
          else "Check masked/saturated or mislabeled standard wells, and whether noise grows with the signal (noise_model = add_prop).")
    else if (is.finite(nu) && nu < TH$nu_info)
      add("noise-heavy-tails", "info", "Student-t degrees of freedom are low: some outlying wells.",
          sprintf("nu=%s", .fd_fmt(nu, 3)))
  }

  # -- assay-aware: absorbance (ELISA) on the raw scale ---------------------------------
  # Absorbance noise grows with the signal just like MFI, and the log scale is the
  # system default. Raw is allowed, but with the noise model pinned it is the likely cause.
  # Not with the additive + proportional noise model: it describes OD noise on
  # either scale, so raw is then a legitimate choice.
  rmeta <- .fd_run_meta(info$job_params, curve_ids = cids)
  info$noise_model <- if (rmeta$recorded) rmeta$noise_model else NA_character_
  info$response_offset <- rmeta$offset
  if (identical(info$assay, "absorbance") && identical(info$scale, "raw") &&
      !identical(info$noise_model, "add_prop")) {
    if (is.finite(nu_val) && nu_val < TH$nu_warn)
      add("scale-vs-assay", "warn",
          "This is an absorbance (ELISA) experiment fitted on the raw scale, and the noise model is pinned at its limit: this setting is probably wrong for OD data.",
          sprintf("assay_response_variable=absorbance; scale=raw; nu=%s", .fd_fmt(nu_val, 3)),
          "Use the log scale (is_log_response = true), or keep raw with noise_model = add_prop, and recompute.")
    else
      add("scale-vs-assay", "info",
          "Absorbance (ELISA) data fitted on the raw scale; the system default is the log scale. Confirm that raw is intended.",
          "assay_response_variable=absorbance; scale=raw")
  }

  # -- noise model, response offset, blanks (curveR >= 0.6.0; ELISA project 118) -------
  # Absorbance noise is a near-constant floor near the blank plus a few percent of
  # the reading. A constant noise model over-trusts the low standards on log OD and
  # loses them on linear OD; the additive + proportional model fits both.
  if (identical(info$assay, "absorbance") && !identical(info$noise_model, "add_prop"))
    add("noise-model-absorbance", "info",
        "Absorbance (ELISA) data fitted with constant noise. OD noise is a near-constant floor plus a part proportional to the reading; a constant model misweights the low or the high standards and so moves the LLOQ/ULOQ.",
        sprintf("assay_response_variable=absorbance; noise_model=%s; scale=%s",
                .fd_or(info$noise_model, "constant (run predates the setting)"), .fd_or(info$scale, "?")),
        "Set noise_model = add_prop (Change Study Settings, or Compute fits for one job) and recompute.")
  if (rmeta$recorded && is.finite(rmeta$offset) && rmeta$offset > 0)
    add("response-offset", "info",
        sprintf("Some included responses were <= 0, so c = %s was added to every well of the fit group before the log transform (all wells kept and estimated).",
                .fd_fmt(rmeta$offset, 3)),
        sprintf("offset=%s; n_nonpositive=%s", .fd_fmt(rmeta$offset, 3), .fd_fmt(rmeta$n_nonpositive)),
        "Nothing required. If many wells are <= 0, check the blank or wavelength correction of the plate reader export.")
  if (rmeta$recorded && isTRUE(rmeta$floor_applied))
    add("noise-floor-applied", "info",
        sprintf("The standards alone put the additive noise term sigma_add at %s, below the floor from the blank wells, so the floor %s was used. The lowest standards say little about the noise near zero here.",
                .fd_fmt(rmeta$sigma_add_unfloored, 3), .fd_fmt(rmeta$sigma_add_floor, 3)),
        sprintf("sigma_add_unfloored=%s; sigma_add_floor=%s (0.5 x pooled within-plate blank SD)",
                .fd_fmt(rmeta$sigma_add_unfloored, 3), .fd_fmt(rmeta$sigma_add_floor, 3)),
        "Nothing required; the floor keeps the lowest standards from being over-weighted. Lower standards (above the blank spread) would let the data decide.")
  rr <- info$raw_range
  if (!rmeta$recorded && !is.null(info$job_params) && identical(info$scale, "log10") &&
      length(rr) == 2L && is.finite(rr[1]) && rr[1] <= 0)
    add("nonpositive-floored", "warn",
        "Some standards are <= 0 and this fit predates the response-offset rule: they were floored at a tiny value before the log transform, which drags the lower asymptote down and distorts the low end.",
        sprintf("lowest raw standard=%s; run has no response_adjustment", .fd_fmt(rr[1], 3)),
        "Recompute: the current worker adds one small offset to every well instead of flooring.")
  bk <- d$blanks
  bk <- if (.fd_has(bk, c("curve_id", "method"))) bk[as.character(bk$curve_id) %in% cids & bk$method == method, , drop = FALSE] else NULL
  if (.fd_has(bk)) {
    info$n_blank <- sum(.fd_n(bk$n_blank), na.rm = TRUE)
    nbp <- sum(.fd_n(bk$n_blank_nonpos), na.rm = TRUE)
    bsd <- suppressWarnings(stats::median(.fd_n(bk$blank_sd), na.rm = TRUE))
    lo_std <- if (length(rr) == 2L) rr[1] else NA_real_
    if (is.finite(bsd) && is.finite(lo_std) && lo_std > 0 && bsd > TH$blank_sd_frac * lo_std)
      add("blank-spread", "info",
          "The blank wells scatter by a sizeable fraction of the lowest standard: the lowest standards are close to the background noise, so the low end of the curve is weakly determined.",
          sprintf("median blank SD=%s; lowest raw standard=%s; blanks <= 0: %d of %d",
                  .fd_fmt(bsd, 3), .fd_fmt(lo_std, 3), as.integer(nbp), as.integer(info$n_blank)),
          "Expect a higher LLOQ; add a lower standard only if it is clearly above the blank spread.")
    if (identical(method, "bayesian") && !rmeta$recorded && !is.null(info$job_params) && info$n_blank > 0) {
      s <- info$sampler
      bad <- !is.null(s) && (isFALSE(s$converged) || (!is.na(s$rhat_max) && s$rhat_max > TH$rhat_warn) ||
                             (!is.na(s$n_divergent) && s$n_divergent > 0))
      if (bad)
        add("bayes-blank-likelihood", "warn",
            "This Bayesian fit predates the removal of blanks from the Bayesian likelihood. With blanks in the fit (especially blanks <= 0 on the log scale) the lower asymptote is pulled between the blanks and the standards, and the chains can disagree.",
            sprintf("n_blank=%d; rhat_max=%s; n_divergent=%s", as.integer(info$n_blank),
                    .fd_fmt(s$rhat_max), .fd_fmt(s$n_divergent)),
            "Recompute with the current worker: blanks are now used for QA and plotting only, as in the frequentist engine.")
    }
  }

  # -- hook (prozone) handling (i-spi-compute >= 1.4.0; upper-asymptote study 2026-11) --
  # mask: report what the rule masked, and curves where a hook remains (a guard or
  # the cap stopped the rule, or d is still at its bound on a hooked curve).
  # correct: the legacy reflection is in use although the standards show a hook.
  hk <- rmeta$hook
  info$hook_handling <- if (!is.null(hk)) hk$handling else NA_character_
  if (!is.null(hk) && identical(hk$handling, "mask") && .fd_has(hk$curves, "curve_id")) {
    hc <- hk$curves[hk$curves$curve_id %in% cids, , drop = FALSE]
    hooked <- hc[hc$hook_detected %in% TRUE, , drop = FALSE]
    pl <- function(ids) plates[match(ids, cids)]
    if (nrow(hc)) tabs$hook <- data.frame(plate = pl(hc$curve_id), hook_detected = hc$hook_detected,
      peak_rank = hc$peak_rank, max_drop_sd = hc$max_drop_sd, levels_hooked = hc$n_affected,
      levels_masked = hc$n_masked, guard = hc$guard, unresolved = hc$unresolved,
      stringsAsFactors = FALSE)
    if (nrow(hooked))
      add("hook-masked", "info",
          sprintf("%d of %d curves have a hook (prozone): %d standard level(s) past the peak were masked automatically (exclusion reason 'prozone').",
                  nrow(hooked), nrow(hc), as.integer(sum(.fd_n(hooked$n_masked), na.rm = TRUE))),
          sprintf("hook_mask_sd=%s; hook_mask_max_levels=%s; noise=%s; rule v%s; plates: %s",
                  .fd_fmt(hk$hook_mask_sd), .fd_fmt(hk$hook_mask_max_levels), hk$noise_source,
                  .fd_or(hk$rule_version, "?"), paste(pl(hooked$curve_id), collapse = ", ")),
          "Nothing required. To keep those points in the fit, set Hook handling = none for this scope and recompute.")
    gt <- d$gate
    atb <- if (.fd_has(gt, c("curve_id", "gate", "passed")) && nrow(hooked))
      unique(as.character(gt$curve_id[as.character(gt$curve_id) %in% hooked$curve_id &
                                      gt$gate == "at_bound" & !(gt$passed %in% TRUE) &
                                      (!("method" %in% names(gt)) | gt$method == method) &
                                      (!("model_name" %in% names(gt)) | gt$model_name == model)]))
    else character(0)
    unres <- unique(c(hooked$curve_id[hooked$unresolved %in% TRUE], atb))
    if (length(unres)) {
      gd <- hooked$guard[match(unres, hooked$curve_id)]
      why <- ifelse(unres %in% atb & !(gd %in% c("cap", "min_levels", "min_below_peak")), "d at bound after masking",
               ifelse(gd == "cap", "masking cap", ifelse(gd == "min_levels", "too few levels would remain",
                 ifelse(gd == "min_below_peak", "too few levels below the peak", "guard"))))
      add("hook-unresolved", "warn",
          sprintf("%d hooked curve(s) still carry the hook after automatic masking: the rule was stopped, or the upper asymptote is still at its bound, so the top of the curve, the ULOQ and high samples may be too low.",
                  length(unres)),
          paste(sprintf("%s: %s", pl(unres), why), collapse = "; "),
          "Review the top standards of these plates by hand (mask the hooked wells, or check the dilution series). If the cap stopped the rule, raise or remove hook_mask_max_levels and recompute.")
    }
  }
  # -- low-end (dilute-end) calibrator outliers (i-spi-compute >= 1.6.0) --
  # Single dilute-end wells far from the same dilution on the other plates of the
  # fit group. Informational; a warning when a quarter or more of the unit's
  # curves carry one (then the dilution series or the plates deserve a look).
  le <- rmeta$low_end
  info$low_end_handling <- if (!is.null(le)) le$handling else NA_character_
  if (!is.null(le) && !identical(le$handling, "none")) {
    pl2 <- function(ids) plates[match(ids, cids)]
    lf <- if (.fd_has(le$flags, c("curve_id", "dilution", "z")))
      le$flags[le$flags$curve_id %in% cids, , drop = FALSE] else NULL
    if (.fd_has(lf)) {
      nfc <- length(unique(lf$curve_id)); share <- nfc / max(length(cids), 1L)
      fold <- stats::median(10^abs(.fd_n(lf$deviation)), na.rm = TRUE)
      tabs$low_end <- data.frame(plate = pl2(lf$curve_id), dilution = lf$dilution, side = lf$side,
        robust_sd = round(.fd_n(lf$z), 1), fold = round(10^(.fd_n(lf$deviation)), 2),
        method = lf$method, masked = lf$masked, stringsAsFactors = FALSE)
      add("low-end-spike", if (share >= 0.25) "warn" else "info",
          sprintf("%d dilute-end standard well(s) on %d of %d curves (%.0f%%) sit far from the same dilution on the other plates (%d spike, %d dip); %s.",
                  nrow(lf), nfc, length(cids), 100 * share, sum(lf$side == "high"), sum(lf$side == "low"),
                  if (identical(le$handling, "mask")) "they were left out of the fit (exclusion reason 'low_spike')" else "they were kept in the fit"),
          sprintf("low_end_sd=%s; low_end_levels=%s; median size %.2gx; rule v%s; plates: %s",
                  .fd_fmt(le$low_end_sd), .fd_fmt(le$low_end_levels), fold, .fd_or(le$rule_version, "?"),
                  paste(utils::head(unique(pl2(lf$curve_id)), 12), collapse = ", ")),
          if (share >= 0.25) "A quarter or more of these curves are affected: check the standard dilution at the end of the series and the plates' lowest standards before relying on the lower asymptote and LLOQ. Low-end handling = mask leaves the wells out of the fit."
          else "Nothing required. Low-end handling = mask leaves the wells out of the fit; none removes the flags.")
    }
    na <- if (.fd_has(le$not_assessed, c("curve_id", "reason")))
      le$not_assessed[le$not_assessed$curve_id %in% cids, , drop = FALSE] else NULL
    if (.fd_has(na))
      add("low-end-not-assessed", "info",
          sprintf("%d curve(s) could not be checked for dilute-end outliers: %s.", nrow(na),
                  paste(unique(na$reason), collapse = "; ")),
          sprintf("plates: %s", paste(utils::head(pl2(na$curve_id), 12), collapse = ", ")),
          "Nothing required. The check needs the same dilution series on enough plates of the fit group (low_end_min_plates).")
  }
  legacy_correct <- is.null(hk) && !is.null(info$job_params) &&
    identical(tolower(.fd_or(if ("apply_prozone" %in% names(info$settings)) info$settings[["apply_prozone"]] else NULL, "true")), "true")
  if ((!is.null(hk) && identical(hk$handling, "correct")) || legacy_correct) {
    sh <- d$std_hook
    sh <- if (.fd_has(sh, c("curve_id", "method", "drop_log10")))
      sh[as.character(sh$curve_id) %in% cids & sh$method == method, , drop = FALSE] else NULL
    hooked_c <- if (.fd_has(sh)) sh[.fd_n(sh$peak_rank) > 1 & .fd_n(sh$drop_log10) > TH$hook_drop_log10, , drop = FALSE] else NULL
    if (.fd_has(hooked_c))
      add("hook-corrector-used", "info",
          sprintf("%d of %d curves peak below their top standard (hook), and this fit used the legacy prozone correction, which replaces the points past the peak with made-up rising values. Masking the hooked levels gave better curves at every hook depth.",
                  nrow(hooked_c), nrow(sh)),
          sprintf("hook_handling=%s; top level more than %.0f%% below the peak on plates %s",
                  if (legacy_correct) "correct (run predates the setting; apply_prozone=true)" else "correct",
                  100 * (1 - 10^-TH$hook_drop_log10),
                  paste(plates[match(as.character(hooked_c$curve_id), cids)], collapse = ", ")),
          "Set Hook handling = mask (Change Study Settings, or Compute fits for one job) and recompute.")
  }

  # -- weak standard (help: data.results.weak_standard) --------------------------------
  # Is the standard strong enough for the samples on its plate? Measured on the raw
  # response, per plate, with the platform's cut-offs; the same for both engines.
  pf <- .fd_platform(d$header)
  info$platform <- pf$platform; info$platform_assumed <- pf$assumed
  sst <- .fd_standard_strength(d$std_strength, pf$platform)
  if (!is.null(sst)) {
    sst <- sst[sst$curve_id %in% cids & (is.na(sst$method) | sst$method == method), , drop = FALSE]
    sst <- sst[!duplicated(sst$curve_id), , drop = FALSE]
  }
  if (.fd_has(sst)) {
    pl <- function(ids) plates[match(ids, cids)]
    r1 <- function(x) round(x, 1)
    tabs$standard_strength <- data.frame(plate = pl(sst$curve_id), top_standard = r1(sst$std_top),
      blank = r1(sst$blank), signal_to_blank = r1(sst$signal_to_blank), samples = sst$samples,
      pct_samples_above_top = r1(sst$pct_above), plate_reads_x_higher = r1(sst$plate_headroom),
      class = sst$class, stringsAsFactors = FALSE)
    med <- function(x) stats::median(x, na.rm = TRUE)
    cnt <- function(k) sum(sst$class %in% k)
    weak <- sst[sst$class %in% c("very_weak", "weak_signal", "below_samples"), , drop = FALSE]
    abv  <- sst[sst$class %in% "samples_above", , drop = FALSE]
    info$standard_strength <- list(platform = pf$platform, platform_assumed = pf$assumed,
      plates = nrow(sst), weak = nrow(weak), very_weak = cnt("very_weak"),
      weak_signal = cnt("weak_signal"), below_samples = cnt("below_samples"),
      samples_above = nrow(abv), not_judged = cnt("not_judged"),
      median_signal_to_blank = med(sst$signal_to_blank),
      median_pct_above = med(sst$pct_above), median_plate_headroom = med(sst$plate_headroom))
    t <- FD_WEAK_THRESH[[pf$platform]]
    plat_txt <- sprintf("%s thresholds%s", sub("_", " ", pf$platform),
                        if (pf$assumed) " (platform not recorded; bead array assumed)" else "")
    if (!is.null(t) && nrow(weak)) {
      grp <- function(k) weak[weak$class == k, , drop = FALSE]
      g1 <- grp("very_weak"); g2 <- grp("weak_signal"); g3 <- grp("below_samples")
      parts <- c(
        if (nrow(g1))
          sprintf("on %d plate(s) the top standard reads only %sx the blank (median; very weak, below %sx)",
                  nrow(g1), .fd_fmt(med(g1$signal_to_blank), 3), t$very_weak),
        if (nrow(g2))
          sprintf("on %d plate(s) the top standard reads %sx the blank (median; below %sx)",
                  nrow(g2), .fd_fmt(med(g2$signal_to_blank), 3), t$weak),
        if (nrow(g3))
          sprintf("on %d plate(s) a median %s%% of the samples read above the top standard while the plate reads %sx higher elsewhere",
                  nrow(g3), .fd_fmt(med(g3$pct_above), 3), .fd_fmt(med(g3$plate_headroom), 3)))
      sev <- if (nrow(g1) / nrow(sst) >= TH$weak_unit_share) "error"
             else if (nrow(weak) / nrow(sst) >= TH$weak_unit_share) "warn" else "info"
      add("weak-standard", sev,
          sprintf("Weak standard on %d of %d plates: %s. The standard levels off because of what the standard serum contains, not because the assay cannot read higher: samples above it get only a lower bound, and values inside its range are relative to this standard.",
                  nrow(weak), nrow(sst), paste(parts, collapse = "; ")),
          sprintf("%s: very weak < %sx, weak < %sx the blank; or >= %s%% samples above with the plate >= %sx higher; plates: %s",
                  plat_txt, t$very_weak, t$weak, 100 * t$above_info, t$headroom,
                  paste(sprintf("%s (%s)", pl(weak$curve_id), weak$class), collapse = ", ")),
          "See the Weak standard note (Data > Results > Fit diagnostics). Use a standard richer in what is measured (a pool of high-responding samples, or subclass-matched standards), run samples at a higher dilution, or analyse this feature as signal or relative values with samples above the standard treated as censored.")
    }
    if (!is.null(t) && nrow(abv)) {
      ceiling_pf <- !is.finite(t$headroom)
      nwarn <- sum(abv$above_warn)
      sev <- if (!ceiling_pf && nwarn / nrow(sst) >= TH$weak_unit_share) "warn" else "info"
      msg <- if (ceiling_pf)
        sprintf("On %d of %d plates %s%% of the samples (median) read above the top standard, and the standard already reaches close to the highest signal on the plate (%sx): absorbance itself tops out (assay ceiling).",
                nrow(abv), nrow(sst), .fd_fmt(med(abv$pct_above), 3), .fd_fmt(med(abv$plate_headroom), 3))
      else
        sprintf("On %d of %d plates %s%% of the samples (median) read above the top standard, but the plate reads less than %sx higher (median %sx): the samples are simply above a good standard.%s",
                nrow(abv), nrow(sst), .fd_fmt(med(abv$pct_above), 3), t$headroom,
                .fd_fmt(med(abv$plate_headroom), 3),
                if (nwarn) sprintf(" On %d plate(s) %s%% or more are above, where curves break down.", nwarn, 100 * t$above_warn) else "")
      add("samples-above-standard", sev, msg,
          sprintf("%s; plates: %s", plat_txt, paste(sprintf("%s (%s%%)", pl(abv$curve_id), r1(abv$pct_above)), collapse = ", ")),
          "Run the samples at a higher dilution so they fall inside the standard's range; samples above it get only a lower bound.")
    }
  }

  # -- LOO ----------------------------------------------------------------------------
  lo <- d$loo
  lo <- if (.fd_has(lo, c("curve_id", "pareto_k_bad"))) lo[as.character(lo$curve_id) %in% cids & lo$model_name == model, , drop = FALSE] else NULL
  if (.fd_has(lo)) {
    kb <- sum(.fd_n(lo$pareto_k_bad), na.rm = TRUE) + sum(.fd_n(lo$pareto_k_vbad), na.rm = TRUE)
    info$pareto_k_bad <- kb
    if (kb > 0) add("loo-pareto-k", "info", "Some observations have high Pareto-k (LOO model comparison is unreliable for them).",
                    sprintf("bad+very_bad=%s", .fd_fmt(kb)))
  }

  # -- size: only noteworthy when something else is already wrong ---------------------
  if (identical(method, "bayesian") && n >= TH$big_group && length(F) &&
      any(vapply(F, function(r) r$severity %in% c("warn", "error"), logical(1))))
    add("pooled-size", "info", sprintf("%d plates are pooled in one fit: one discordant plate affects all of them.", n))

  info$curve_ids <- cids
  info$findings <- if (length(F)) do.call(rbind, F) else NULL
  info$tables <- tabs
  info
}

# ---- strategy ---------------------------------------------------------------
# Turns a unit's findings into ordered actions. The causes are not exclusive; the
# order puts the cheapest, most targeted remedy first.
.fd_strategy <- function(info) {
  f <- info$findings; ids <- if (is.null(f)) character(0) else f$finding
  sev <- if (is.null(f)) character(0) else f$severity
  has <- function(p) any(grepl(p, ids))
  A <- list(); act <- function(pri, what, why) A[[length(A) + 1L]] <<- data.frame(
    unit = info$unit, priority = pri, action = what, why = why, stringsAsFactors = FALSE)
  pooled <- grepl("^pooled", .fd_or(info$fit_mode, ""))
  het <- has("^heterogeneity|^population-wide|^weak-plate|^eligibility")
  if (!any(sev %in% c("warn", "error"))) return(NULL)

  # Scale first: if the model is fitted on the wrong scale, nothing downstream
  # (heterogeneity, sampler knobs, plate count) is interpretable.
  if (any(ids == "noise-heavy-tails" & sev == "warn") && identical(info$scale, "raw")) {
    pv  <- info$setting_prov
    lrp <- if (.fd_has(pv, "param")) pv[pv$param == "is_log_response", , drop = FALSE] else NULL
    what <-
      if (!is.null(lrp) && nrow(lrp) && isTRUE(lrp$differs))
        sprintf("is_log_response=%s is an %s-level override (set by %s on %s; study value is %s). Revert that override in Change Study Settings at this scope, then recompute the Bayesian fit and rebuild this report.",
                lrp$value, lrp$source, .fd_or(lrp$set_by, "?"), .fd_or(lrp$set_at, "?"), lrp$study_value)
      else if (!is.null(lrp) && nrow(lrp) && identical(tolower(lrp$value), "true"))
        "is_log_response is already true now, so this fit predates it: recompute the Bayesian fit and rebuild this report."
      else "Fit on the log scale: set is_log_response = true for this experiment, then recompute the Bayesian fit and rebuild this report."
    act(0, what,
        "The Student-t df is pinned at its lower bound on the raw response scale, the signature of noise that grows with the signal. Plate count is not the cause.")
  }
  if (has("^settings-stale"))
    act(0, "Recompute so the stored fit matches the intended response scale (or restore the previous setting).",
        "Stored results and current settings disagree, so comparisons with other runs are not like-for-like.")

  many <- length(info$ineligible_plates) > max(5L, 0.25 * info$n_plates)
  if (many && !is.null(info$gate_counts)) {
    # A systematic failure, not a few bad plates: say what the gate means.
    gc <- info$gate_counts
    if ("at_bound" %in% names(gc))
      act(1, sprintf("%d gate failure(s) are 'at_bound' (usually the upper asymptote d at its allowed maximum): the standard series does not reach an upper plateau on those plates. Check whether the top standards are masked or the top concentration is too low to saturate; the curve above the last standard is extrapolation.", gc[["at_bound"]]),
          "A parameter pinned at its bound is not identified, so its uncertainty and the quantification limits are unreliable. This is a property of the standards, not of pooling.")
    if ("dynamic_range" %in% names(gc))
      act(1, sprintf("%d plate(s) fail 'dynamic_range': no concentration range meets the precision (pcov) threshold. Inspect those plates' standards (flat, noisy or mostly masked) before trusting their sample estimates.", gc[["dynamic_range"]]),
          "Zero dynamic range means the fitted curve cannot quantify any sample on that plate.")
  } else if (!is.null(info$outlier_plates) || !is.null(info$ineligible_plates)) {
    bad <- unique(c(info$outlier_plates, info$ineligible_plates))
    act(1, sprintf("Review plate(s) %s: unmask/inspect their standards, or exclude them and refit.", paste(bad, collapse = ", ")),
        "These plates are discordant with the rest or fail the gates; in a pooled fit they affect all plates.")
  }
  if (has("^hook-unresolved"))
    act(1, "Review the top standards of the plates listed under hook-unresolved: mask the hooked wells by hand, or raise hook_mask_max_levels if the cap stopped the rule, then recompute.",
        "A hook left in the fit pulls the top of the curve down, which lowers the ULOQ and makes high samples read low.")
  if (any(ids == "weak-standard" & sev %in% c("warn", "error")))
    act(1, "The standard is weak for this antigen/feature: use a standard richer in what is measured (a pool of high-responding samples, or subclass-matched standards) or a higher sample dilution; until then analyse it as signal or relative values, with samples above the standard treated as censored.",
        "Above the standard's own signal no curve gives a concentration; changing the fit or model settings cannot fix a standard that does not reach the samples.")
  if (pooled && info$n_plates >= 2L && het)
    act(2, "Fit similar plates together (same run/day/lot) in separate batches, or use independent per-plate Bayesian fits (bayes_single_plate).",
        "The hierarchy assumes plates are exchangeable; the per-plate parameters show they are not. Per-plate fits cannot be dragged by another plate.")
  if (has("^sampler-(divergences|treedepth|ebfmi)"))
    act(3, "Raise adapt_delta to 0.95-0.99 and rerun; keep warmup >= 1000.",
        "Divergences/treedepth hits indicate hard posterior geometry; this is cheap to try, but does not fix real plate heterogeneity.")
  if (has("^sampler-(rhat|ess)|not-converged"))
    act(4, "Rerun with more warmup/sampling iterations (e.g. 2000/2000) and check R-hat < 1.01.",
        "Chains have not mixed or the effective sample size is too small for reliable intervals.")
  if (pooled && info$n_plates >= FD_THRESH$big_group && !het && any(sev %in% c("warn", "error")))
    act(5, "Try fitting the plates in two smaller batches and compare with the full run.",
        "Pooled size increases sampler difficulty even when plates look comparable.")
  if (!length(A)) act(9, "Review the findings above.", "No automatic remedy applies.")
  do.call(rbind, A)
}

# ---- build ------------------------------------------------------------------
# The pattern cards are switched off by default in the app (they are slow and wait in the shared
# R process); `patterns = FALSE` skips the pattern engine and says so in the report.
pattern_cards_enabled <- function() {
  opt <- getOption("ispi.enable_pattern_cards")
  if (!is.null(opt)) return(isTRUE(opt))
  tolower(trimws(Sys.getenv("ISPI_ENABLE_PATTERN_CARDS", ""))) %in% c("true", "1", "yes")
}

fit_diag_build <- function(d, scope = list(), patterns = TRUE) {
  d <- lapply(d, function(x) {
    if (is.data.frame(x) && "curve_id" %in% names(x)) x$curve_id <- .fd_id(x$curve_id)
    x
  })
  units <- .fd_units(d)
  out <- list(scope = scope, generated = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"),
              thresholds = FD_THRESH, units = list(), findings = NULL, strategy = NULL,
              available = vapply(d, .fd_has, logical(1)), run = d$run)
  if (is.null(units)) return(out)
  unit_info <- list()     # findings and fit mode of each unit, reused by the pattern contexts
  for (k in unique(units$unit)) {
    info <- .fd_unit(units[units$unit == k, , drop = FALSE], d, FD_THRESH)
    unit_info[[k]] <- list(findings = info$findings, fit_mode = info$fit_mode)
    info$strategy <- .fd_strategy(info)
    info$findings <- .fd_add_card(info$findings)
    out$units[[k]] <- info
  }
  out$patterns <- if (isTRUE(patterns)) .fd_patterns(d, unit_info = unit_info)
                  else list(ok = FALSE, error = "The pattern cards are switched off in this installation.")
  # Experiment-level: units fitted on different response scales are not comparable.
  sc <- vapply(out$units, function(i) .fd_or(i$scale, NA_character_), character(1))
  sc <- sc[!is.na(sc)]
  extra <- NULL
  if (length(unique(sc)) > 1L) {
    extra <- data.frame(unit = "(experiment)", finding = "scale-mixed", severity = "warn",
      message = "Fits in this experiment were computed on different response scales, so their parameters and intervals are not comparable.",
      evidence = paste(sprintf("%s=%s", names(sc), sc), collapse = "; "),
      action = "Recompute everything under one is_log_response setting.", card = "", stringsAsFactors = FALSE)
    out$strategy <- data.frame(unit = "(experiment)", priority = 0,
      action = "Recompute all fits under one is_log_response setting.",
      why = "Mixed response scales within one experiment.", stringsAsFactors = FALSE)
  }
  # Experiment-level: a curve whose Bayesian fit fails while its frequentist fit
  # of the same curve is fine points at the Bayesian model (likelihood terms,
  # noise model, pooling), not at the standards.
  bad_unit <- function(i) isTRUE(i$fallback) || any(.fd_or(i$findings$severity, character(0)) == "error")
  by_m <- function(m) Filter(function(i) identical(i$method, m), out$units)
  bc <- unlist(lapply(Filter(bad_unit, by_m("bayesian")), `[[`, "curve_ids"))
  fc <- unlist(lapply(Filter(Negate(bad_unit), by_m("frequentist")), `[[`, "curve_ids"))
  both <- intersect(bc, fc)
  if (length(both)) {
    extra <- rbind(extra, data.frame(unit = "(experiment)", finding = "bayes-fails-freq-passes", severity = "warn",
      message = sprintf("%d curve(s) fail in the Bayesian fit (errors or fallback model) but fit cleanly with the frequentist engine: the standards can be fitted, so look at the Bayesian model rather than the data.", length(both)),
      evidence = sprintf("curve_id: %s", paste(utils::head(both, 10), collapse = ", ")),
      action = "Check the Bayesian unit's findings. Fits from before curveR 0.6.0 used blanks in the Bayesian likelihood: recompute. For absorbance use noise_model = add_prop.",
      card = "", stringsAsFactors = FALSE))
  }
  out$findings <- rbind(extra, do.call(rbind, lapply(out$units, `[[`, "findings")))
  out$strategy <- rbind(out$strategy, do.call(rbind, lapply(out$units, `[[`, "strategy")))
  out$weak_standard <- fit_diag_weak_standard_summary(out)
  out
}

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

# References of the Weak standard help note, as Markdown lines (empty when the
# help registry is not loaded, e.g. in unit tests that source this file alone).
.fd_weak_refs <- function() {
  reg <- tryCatch(.help_registry(), error = function(e) NULL)
  refs <- if (is.list(reg)) reg[["data.results.weak_standard"]]$references else NULL
  if (!length(refs)) return(character(0))
  vapply(refs, function(r) {
    if (is.character(r)) return(paste0("- ", r))
    url <- .fd_or(r$url, if (!is.null(r$doi)) paste0("https://doi.org/", r$doi) else NULL)
    paste0("- ", .fd_or(r$text, ""), if (!is.null(url)) paste0(" <", url, ">") else "")
  }, character(1))
}

FD_WEAK_STANDARD_TEXT <- paste(
  "A standard curve converts a signal into a concentration only within the signal range the standard itself produces.",
  "Per plate, on the raw signal: bead-array standards are *very weak* when the top standard reads below 5x the blank and *weak* below 10x;",
  "ELISA standards below 3x and 5x. A bead-array standard is also weak when 10% or more of the samples read above it while the plate reads at least 10x higher elsewhere.",
  "The standard then levels off because of what the standard serum contains (for example little of one IgG subclass, competition from more abundant antibodies, matrix at its strongest dilutions), not because the assay cannot read higher.",
  "Samples above it are reported with a lower bound only, and values inside its range are relative to this standard (by default its top is 10,000 arbitrary units for every feature).",
  "*Samples above standard* (bead arrays, plate less than 10x higher) means the samples are simply above a good standard; it becomes a warning when 30% or more of the samples are above, where curves break down. On ELISA plates samples above the standard are an *assay ceiling* (absorbance tops out). In both cases dilute the samples further.",
  "Flow cytometry and ECL plates are measured but not judged (no thresholds yet).",
  "Remedies: a standard richer in what is measured (a pool of high-responding samples, or subclass-matched standards), a higher sample dilution, or analysing the feature as signal or relative values with samples above the standard treated as censored.",
  "The thresholds are I-SPI conventions set from every standard curve in the I-SPI database (help: data.results.weak_standard.evidence); no published guideline gives numbers for them.")

.fd_sev_rank <- function(s) match(s, c("info", "warn", "error"), nomatch = 0L)

fit_diag_severity <- function(rep) {
  f <- rep$findings
  if (is.null(f) || !nrow(f)) return("ok")
  c("ok", "info", "warn", "error")[max(.fd_sev_rank(f$severity)) + 1L]
}

# ---- patterns, cards and short messages ----------------------------------------
# The three-layer report and the notice lean on the pattern engine (pattern_engine.R:
# pattern_ctx_all, pattern_evaluate, pattern_summary, finding_card_map, pattern_cards).
# This file does not depend on it: when the engine is not loaded, or fails, the
# report says so and falls back to the findings and their own text.
FD_REPORT_VERSION <- "fit-diagnostics-report/3.0"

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

.fd_cards_of <- function(ids) {
  m <- .fd_card_map()
  vapply(as.character(ids), function(i) {
    k <- if (is.null(m)) NA_integer_ else match(i, m$finding)
    if (is.na(k)) "" else paste(m$cards[[k]], collapse = ", ")
  }, character(1), USE.NAMES = FALSE)
}

# The first n sentences of x (at most max characters).
.fd_first_sentence_n <- function(x, n = 2L, max = 240L) {
  x <- gsub("\\s+", " ", trimws(as.character(x)))
  x <- gsub("e.g. ", "e.g.\001", x, fixed = TRUE); x <- gsub("i.e. ", "i.e.\001", x, fixed = TRUE)   # not a sentence end
  s <- strsplit(x, "(?<=[.!?])\\s+", perl = TRUE)[[1]]
  s <- gsub("\001", " ", paste(utils::head(s, n), collapse = " "), fixed = TRUE)
  ifelse(nchar(s) > max, paste0(substr(s, 1L, max - 3L), "..."), s)
}
# First sentence of a text, cut to `max` characters.
.fd_first_sentence <- function(x, max = 120L) {
  x <- gsub("\\s+", " ", trimws(as.character(x)))
  x <- gsub("e.g. ", "e.g.\001", x, fixed = TRUE); x <- gsub("i.e. ", "i.e.\001", x, fixed = TRUE)   # not a sentence end
  s <- sub("^(.*?[.!?])(\\s.*)?$", "\\1", x, perl = TRUE)
  s <- gsub("\001", " ", s, fixed = TRUE)
  ifelse(nchar(s) > max, paste0(substr(s, 1L, max - 3L), "..."), s)
}

# Short message of a finding: the map's (at most 120 characters), else the first
# sentence of its own message.
.fd_short_msg <- function(ids, msgs = rep("", length(ids))) {
  m <- .fd_card_map()
  vapply(seq_along(ids), function(j) {
    k <- if (is.null(m)) NA_integer_ else match(ids[j], m$finding)
    if (!is.na(k)) m$short_message[k] else .fd_first_sentence(msgs[j], 120L)
  }, character(1))
}

.fd_add_card <- function(f) {
  if (!is.data.frame(f) || !nrow(f)) return(f)
  f$card <- .fd_cards_of(f$finding)
  f
}

# Runs the pattern engine on the fetched frames. Never throws: list(ok = FALSE, error)
# when the engine is absent or fails. `brief` keeps what layer 2 needs from each card
# (title, first check, summary) so that the text does not need the cards again.
.fd_patterns <- function(d, unit_info = NULL) {
  need <- c("pattern_ctx_all", "pattern_evaluate", "pattern_summary", "pattern_cards")
  # exists() is called inside a wrapper on purpose: passed straight to vapply it would look
  # only in the global environment, and app.R sources the engine into the server's local one.
  if (!all(vapply(need, function(n) exists(n, mode = "function"), logical(1))))
    return(list(ok = FALSE, error = "The pattern engine (pattern_engine.R) is not loaded."))
  tryCatch({
    ctx <- pattern_ctx_all(d, extra = list(std_wells = d$std_wells, samples = d$samples,
                                           diagnostics = d$diagnostics), unit_info = unit_info)
    if (is.null(ctx)) stop("no fit units")
    cards <- pattern_cards()
    ev <- pattern_evaluate(ctx, cards = cards)
    list(ok = TRUE, eval = ev, summary = pattern_summary(ev), error = NULL,
         rule_version = if (exists("pattern_rule_version", mode = "function")) pattern_rule_version() else NA_character_,
         brief = lapply(cards, function(cd) list(title = cd$title, end = cd$end,
           first = if (length(cd$first_checks)) as.character(cd$first_checks[[1]]) else "",
           in_brief = if (!is.null(cd$rows$in_brief)) as.character(cd$rows$in_brief) else "",
           summary = .fd_or(cd$summary, ""))))
  }, error = function(e) list(ok = FALSE, error = conditionMessage(e)))
}

.fd_pat_ok <- function(rep) isTRUE(rep$patterns$ok) && is.data.frame(rep$patterns$eval) && nrow(rep$patterns$eval) > 0L

FD_LEVEL_RANK <- c(detected = 4L, indicated = 3L, not_detected = 2L, not_assessed = 1L)

# One row per pattern: its strongest unit-level result over the units, the number of
# units and curves where it fired (detected or indicated), and the reason / data
# missing of the strongest row. L1 (a derived "no fault found" card) is kept in the
# table; callers drop it when they want the fault patterns only.
.fd_pat_levels <- function(ev) {
  u <- ev[is.na(ev$curve_id), , drop = FALSE]
  cv <- ev[!is.na(ev$curve_id), , drop = FALSE]
  ids <- PATTERN_IDS[PATTERN_IDS %in% u$pattern]
  do.call(rbind, lapply(ids, function(p) {
    x <- u[u$pattern == p, , drop = FALSE]
    k <- which.max(FD_LEVEL_RANK[x$level])
    fired <- x$level %in% c("detected", "indicated")
    data.frame(pattern = p, title = x$title[1], end = x$end[1], level = x$level[k],
               n_units = sum(fired), n_curves = sum(cv$pattern == p),
               reason = x$reason[k], needs_missing = paste(unique(unlist(strsplit(x$needs_missing[x$level == "not_assessed"], ", ", fixed = TRUE))), collapse = ", "),
               stringsAsFactors = FALSE)
  }))
}

# The key number of a fired pattern, as "name = value", from the strongest curve row
# (else the unit row).
FD_PATTERN_KEYS <- c(P1 = "plate_headroom_x", P2 = "plate_headroom_x", P3 = "plate_headroom_x",
                     P4 = "signal_to_blank_x", P5 = "levels_affected", P6 = "levels_affected",
                     P8 = "share_flagged", L9 = "share_flagged", P9 = "pair_gap_log10",
                     L2 = "robust_sd", L3 = "robust_sd", L4 = "blank_sd_over_lowest",
                     L5 = "lowest_over_blank_x", L6 = "lowest_standard", L7 = "blank_wells",
                     L8 = "robust_z", L10 = "signal_range_log10")
.fd_key_evidence <- function(ev, p) {
  rows <- ev[ev$pattern == p & ev$level %in% c("detected", "indicated"), , drop = FALSE]
  if (!nrow(rows)) return("")
  rows <- rows[order(is.na(rows$curve_id), -FD_LEVEL_RANK[rows$level]), , drop = FALSE]
  e <- tryCatch(jsonlite::fromJSON(rows$evidence_json[1], simplifyVector = FALSE), error = function(e) NULL)
  if (!length(e)) return("")
  key <- FD_PATTERN_KEYS[p]
  if (is.na(key) || is.null(e[[key]])) {
    num <- names(e)[vapply(e, function(v) is.numeric(v) && length(v) == 1L, logical(1))]
    key <- if (length(num)) num[1] else NA_character_
  }
  if (is.na(key) || is.null(e[[key]])) return("")
  paste0(key, " = ", paste(unlist(e[[key]]), collapse = ","))
}

# evidence_json as "key=value; key=value".
.fd_ev_text <- function(json) {
  e <- tryCatch(jsonlite::fromJSON(json, simplifyVector = FALSE), error = function(e) NULL)
  if (!length(e) || is.null(names(e))) return("")
  paste(vapply(names(e), function(k) paste0(k, "=", paste(unlist(e[[k]]), collapse = ",")), character(1)),
        collapse = "; ")
}

# Patterns that fired (detected or indicated; L1 is derived and never a fired pattern).
.fd_fired <- function(rep) {
  if (!.fd_pat_ok(rep)) return(character(0))
  pl <- .fd_pat_levels(rep$patterns$eval)
  pl <- pl[pl$pattern != "L1" & pl$level %in% c("detected", "indicated"), , drop = FALSE]
  pl <- pl[order(-FD_LEVEL_RANK[pl$level], match(pl$pattern, PATTERN_IDS)), , drop = FALSE]
  pl$pattern
}

# One-line action of a fired pattern: the card's "In brief" line (an instruction, not
# a mechanism check); else the first check; else the short message of a finding that
# maps to the card; else the card's summary.
.fd_pat_action <- function(rep, p) {
  b <- rep$patterns$brief[[p]]
  if (!is.null(b) && nzchar(.fd_or(b$in_brief, ""))) return(.fd_first_sentence_n(b$in_brief, 2L, 240L))
  if (!is.null(b) && nzchar(b$first)) return(.fd_first_sentence(b$first, 200L))
  m <- .fd_card_map(); f <- rep$findings
  if (!is.null(m) && .fd_has(f, "finding")) {
    hit <- m$finding[vapply(m$cards, function(cc) p %in% cc, logical(1))]
    hit <- intersect(f$finding, hit)
    if (length(hit)) return(.fd_short_msg(hit[1]))
  }
  if (!is.null(b)) .fd_first_sentence(b$summary, 200L) else ""
}

# The most important actions of the strategy (lowest priority number first), each
# cut to a short sentence, with identical actions of several units merged.
.fd_top_actions <- function(rep, n = 3L) {
  s <- rep$strategy
  if (!.fd_has(s, c("action", "priority"))) return(character(0))
  s <- s[order(s$priority), , drop = FALSE]
  key <- .fd_first_sentence(s$action, 170L)
  ord <- unique(key)
  out <- vapply(utils::head(ord, n), function(k) {
    us <- unique(s$unit[key == k])
    sprintf("%s%s", k, if (length(us) > 1L) sprintf(" (%d units)", length(us)) else sprintf(" (%s)", us))
  }, character(1))
  unname(out)
}

# ---- notice -----------------------------------------------------------------

# Short, user-facing (also the job-completion notification and the tab's verdict).
# NULL when there is nothing to say. With the pattern engine: line 1 is
# pattern_summary()$attention ("N patterns need attention: P5 x 12, L3 x 4. Open Fit
# diagnostics."); line 2, only when warnings remain that no fired pattern accounts
# for (sampler, settings, plates), gives at most three of their SHORT messages.
# Without the engine, or when no pattern was detected but warnings exist: at most
# three lines, one short message each (never the long messages).
# With `job_id`, only that job's fit units count (a finished job should not be blamed
# for an older job's problems); experiment-level findings are then left out too.
fit_diag_notice <- function(rep, job_id = NULL) {
  if (!is.null(job_id)) {
    rep$units <- Filter(function(i) identical(as.character(i$job_id), as.character(job_id)), rep$units)
    rep$findings <- do.call(rbind, lapply(rep$units, `[[`, "findings"))
    if (.fd_pat_ok(rep)) {
      ev <- rep$patterns$eval; rep$patterns$eval <- ev[ev$unit %in% names(rep$units), , drop = FALSE]
    }
  }
  sev <- fit_diag_severity(rep)
  att <- if (.fd_pat_ok(rep)) tryCatch(pattern_summary(rep$patterns$eval)$attention, error = function(e) "") else ""
  att <- .fd_or(att, "")
  quiet <- !sev %in% c("warn", "error")
  if (!nzchar(att) && quiet) return(NULL)
  f <- rep$findings
  f <- if (.fd_has(f, c("finding", "severity"))) f[f$severity %in% c("warn", "error"), , drop = FALSE] else NULL
  if (!is.null(f) && nrow(f)) {
    f <- f[order(-.fd_sev_rank(f$severity)), , drop = FALSE]
    f$short <- .fd_short_msg(f$finding, f$message)
  }
  if (nzchar(att)) {
    # warnings that no fired pattern covers
    fired <- .fd_fired(rep)
    other <- if (!is.null(f) && nrow(f)) f[!vapply(strsplit(.fd_or(f$card, ""), ", ", fixed = TRUE), function(cc) any(cc %in% fired), logical(1)), , drop = FALSE] else NULL
    lines <- att
    if (!is.null(other) && nrow(other)) {
      sh <- unique(other$short)
      lines <- c(lines, sprintf("Also: %s%s", paste(utils::head(sh, 3L), collapse = " "),
                                if (length(sh) > 3L) sprintf(" (and %d more)", length(sh) - 3L) else ""))
    }
    return(list(severity = if (identical(sev, "error")) "error" else "warn", text = lines))
  }
  lines <- unlist(lapply(rep$units, function(i) {
    fi <- i$findings
    if (is.null(fi) || !any(fi$severity %in% c("warn", "error"))) return(NULL)
    top <- fi[fi$severity %in% c("warn", "error"), , drop = FALSE]
    top <- top[order(-.fd_sev_rank(top$severity)), , drop = FALSE]
    lab <- sprintf("%s plate(s), %s%s", i$n_plates, i$method,
                   if (!is.na(.fd_or(i$antigen, NA))) sprintf(", %s", i$antigen) else "")
    sprintf("%s: %s", lab, paste(unique(.fd_short_msg(top$finding, top$message))[1], collapse = " "))
  }))
  ex <- if (!is.null(f) && nrow(f)) f[f$unit == "(experiment)", , drop = FALSE] else NULL
  if (!is.null(ex) && nrow(ex)) lines <- c(lines, paste("Experiment:", ex$short[1]))
  n <- length(lines)
  lines <- utils::head(lines, 3L)
  if (n > 3L) lines[3L] <- sprintf("%s (and %d more unit(s))", lines[3L], n - 3L)
  list(severity = sev, text = lines)
}

# ---- text / json ------------------------------------------------------------
# The Markdown report has three layers (verdict and counts; patterns; detail) after a
# short header. The detail layer holds everything the older report held, plus the
# "How to read this report" text. fit_diag_report_llm() adds the preamble, the full
# text of the cards that fired and the evidence tables.

.fd_layer1 <- function(rep) {
  f <- rep$findings
  sv <- table(factor(if (is.null(f)) character(0) else f$severity, levels = c("error", "warn", "info")))
  np <- sum(vapply(rep$units, function(i) i$n_plates, numeric(1)))
  L <- c("## Layer 1. Verdict and counts", "",
         sprintf("- Units assessed: %d (%d plate fits); overall severity: **%s**.", length(rep$units), np, fit_diag_severity(rep)),
         sprintf("- Findings: %d error, %d warn, %d info.", sv[["error"]], sv[["warn"]], sv[["info"]]))
  if (.fd_pat_ok(rep)) {
    pl <- .fd_pat_levels(rep$patterns$eval)
    l1 <- pl$level[pl$pattern == "L1"]; pl <- pl[pl$pattern != "L1", , drop = FALSE]
    n <- function(lv) sum(pl$level == lv)
    L <- c(L, sprintf("- Patterns (%d fault cards): %d detected, %d indicated, %d not detected, %d not assessed; L1 clean floor: %s.",
                      nrow(pl), n("detected"), n("indicated"), n("not_detected"), n("not_assessed"),
                      if (!length(l1)) "not evaluated" else switch(l1, detected = "detected", indicated = "no fault found (not all lower-end cards assessed)",
                        not_detected = "not detected", "not assessed")))
    att <- .fd_or(rep$patterns$summary$attention, "")
    if (nzchar(att)) L <- c(L, paste0("- Attention: ", sub(" Open Fit diagnostics[.]$", "", att)))
  } else
    L <- c(L, sprintf("- Patterns: not evaluated (%s).", .fd_or(rep$patterns$error, "no pattern results")))
  act <- .fd_top_actions(rep)
  L <- c(L, if (!length(act)) "- Most important actions: none." else c("- Most important actions:", sprintf("  %d. %s", seq_along(act), act)))
  c(L, sprintf("- Versions: report format %s; pattern rules %s.", FD_REPORT_VERSION, .fd_or(rep$patterns$rule_version, "not run")), "")
}

.fd_layer2 <- function(rep) {
  L <- c("## Layer 2. Patterns", "")
  if (!.fd_pat_ok(rep))
    return(c(L, sprintf("Patterns were not evaluated: %s", .fd_or(rep$patterns$error, "no pattern results.")), "",
             .fd_other_findings(rep, character(0))))
  ev <- rep$patterns$eval
  pl <- .fd_pat_levels(ev); pl <- pl[pl$pattern != "L1", , drop = FALSE]
  fired <- .fd_fired(rep)
  if (length(fired)) {
    tb <- do.call(rbind, lapply(fired, function(p) {
      r <- pl[pl$pattern == p, ]
      data.frame(pattern = paste(p, r$title), level = r$level, units = r$n_units,
                 curves = if (r$n_curves > 0L) as.character(r$n_curves) else "-",
                 key_evidence = .fd_key_evidence(ev, p), action = .fd_pat_action(rep, p), card = p,
                 stringsAsFactors = FALSE)
    }))
    L <- c(L, .fd_md_table(tb), "")
  } else L <- c(L, "No pattern was detected or indicated.", "")
  na <- pl[pl$level == "not_assessed", , drop = FALSE]
  nf <- pl$pattern[pl$level == "not_detected"]
  L <- c(L, "### Not assessed", "")
  nm <- c("std_wells", "samples", "diagnostics")
  miss <- nm[!vapply(nm, function(k) unname(rep$available[k]) %in% TRUE, logical(1))]
  if (length(miss))
    L <- c(L, sprintf("Frames not available in this build: %s (per-well standards, samples, LLOQ/ULOQ diagnostics). Patterns that need them are listed here or indicated only in part.",
                      paste(miss, collapse = ", ")), "")
  if (nrow(na))
    L <- c(L, sprintf("- **%s** %s: %s%s", na$pattern, na$title, .fd_first_sentence(na$reason, 200L),
                      ifelse(nzchar(na$needs_missing), paste0(" Needs: ", na$needs_missing, "."), "")), "")
  else L <- c(L, "Every pattern was assessed.", "")
  if (length(nf)) L <- c(L, "### Assessed, not found", "", paste(nf, collapse = ", "), "")
  c(L, .fd_other_findings(rep, fired))
}

# Warnings and errors that no fired pattern accounts for, one line per finding id.
.fd_other_findings <- function(rep, fired) {
  f <- rep$findings
  if (!.fd_has(f, c("finding", "severity"))) return(character(0))
  f <- f[f$severity %in% c("warn", "error"), , drop = FALSE]
  cc <- strsplit(.fd_or(f$card, rep("", nrow(f))), ", ", fixed = TRUE)
  f <- f[!vapply(cc, function(x) any(x %in% fired), logical(1)), , drop = FALSE]
  if (!nrow(f)) return(character(0))
  f <- f[order(-.fd_sev_rank(f$severity)), , drop = FALSE]
  g <- f[!duplicated(paste(f$finding, f$severity)), , drop = FALSE]
  cnt <- vapply(seq_len(nrow(g)), function(i) sum(f$finding == g$finding[i] & f$severity == g$severity[i]), numeric(1))
  c("### Other warnings and errors (not part of a fired pattern)", "",
    sprintf("- %s: `%s` x %d - %s%s", g$severity, g$finding, cnt, .fd_short_msg(g$finding, g$message),
            ifelse(nzchar(.fd_or(g$card, "")), paste0(" (card ", g$card, ")"), "")), "")
}

.fd_pattern_rows <- function(rep, only_fired = TRUE) {
  ev <- rep$patterns$eval
  if (only_fired) ev <- ev[ev$level %in% c("detected", "indicated") & ev$pattern != "L1", , drop = FALSE]
  if (!nrow(ev)) return(NULL)
  data.frame(unit = ev$unit, curve_id = ifelse(is.na(ev$curve_id), "(unit)", ev$curve_id), pattern = ev$pattern,
             level = ev$level, reason = ev$reason, needs_missing = ev$needs_missing,
             evidence = vapply(ev$evidence_json, .fd_ev_text, character(1), USE.NAMES = FALSE),
             stringsAsFactors = FALSE)
}

FD_HOW_TO_READ <- c(
  "A *fit unit* is one (multiplate group, job): the plates that were fitted together in one job. A pooled Bayesian fit is ONE joint hierarchical model over all plates in the unit: priors, the noise terms (sigma_obs, nu) and the population means/spreads are shared, and a model is called eligible only if EVERY plate passes the quantification gates (relative SE, dynamic range). Results are stored per curve and each new job overwrites the previous fit of the same curves, so earlier runs of a different plate subset are not recoverable from this data.",
  "Thresholds used by the automated assessment: R-hat > 1.01 warn / > 1.05 error; min ESS < 400 warn / < 100 error; any divergence warns, >= 1% of draws is an error; E-BFMI < 0.3 warns; |robust z| > 3.5 flags an outlier plate (needs >= 5 plates); (max-min)/median of d > 0.5 flags signal-level heterogeneity; SE/|estimate| > 0.5 flags a weak plate.",
  "The response scale each fit used (raw / log10 / ln) is MEASURED from calib_standards, not assumed. Settings shown are those in effect now; the run record does not store them, so a mismatch with the fitted scale means the setting changed after the fit ran.",
  "Settings cascade study < experiment < feature < antigen and the most specific row wins, so a value shown in the study settings screen can be overridden for one experiment; the settings tables name the tier, who set it and when. The assay type is the header's assay_response_variable (absorbance = ELISA, mfi = bead arrays).",
  "Not available here: the data-adaptive priors, per-plate sampler statistics when the fit was pooled (one set for the unit), and the raw standard-curve wells. Do not infer values that are not shown; say what extra data you would need.")

# Layer 3: everything per unit, as the report held it before the three layers.
.fd_layer3 <- function(rep, llm = FALSE) {
  L <- c("## Layer 3. Detail", "",
         "### How to read this report", "",
         "The report has three layers: layer 1 (verdict and counts), layer 2 (one line per pattern that fired, and the patterns that could not be assessed) and this detail layer. Each finding row carries a `card` field naming the pattern card it belongs to (empty when it belongs to none).", "",
         as.vector(rbind(FD_HOW_TO_READ, "")))
  if (.fd_has(rep$weak_standard))
    L <- c(L, "Standard strength (weak-standard check), explained:", "", FD_WEAK_STANDARD_TEXT, "")
  L <- c(L, "### Versions, settings and provenance", "",
         sprintf("- Report format: %s; pattern rules: %s; generated: %s.", FD_REPORT_VERSION, .fd_or(rep$patterns$rule_version, "not run"), rep$generated),
         sprintf("- Settings that change what a fit means (FD_SETTINGS): %s.", paste(FD_SETTINGS, collapse = ", ")),
         "- The settings in effect now, their cascade tier, who set them and when are listed per unit below.", "")
  if (llm && exists("PATTERN_THRESH")) {
    th <- do.call(rbind, lapply(names(PATTERN_THRESH), function(k) { e <- PATTERN_THRESH[[k]]
      data.frame(name = k, value = paste(e$value, collapse = ","), label = .fd_or(e$label, ""), source = .fd_or(e$source, ""),
                 meaning = .fd_or(e$desc, ""), stringsAsFactors = FALSE) }))
    L <- c(L, "Pattern thresholds (PATTERN_THRESH):", "", .fd_md_table(th, 500L), "")
  }
  L <- c(L, "### Automated assessment", "")
  if (is.null(rep$findings) || !nrow(rep$findings)) L <- c(L, "No findings: all checks passed.", "")
  else {
    ord <- order(-.fd_sev_rank(rep$findings$severity))
    cols <- intersect(c("severity", "unit", "finding", "card", "message", "evidence", "action"), names(rep$findings))
    L <- c(L, .fd_md_table(rep$findings[ord, cols, drop = FALSE], if (llm) 2000L else 120L), "")
  }
  if (.fd_pat_ok(rep) && !llm) {
    pr <- .fd_pattern_rows(rep, TRUE)
    L <- c(L, "### Pattern results (rows that fired)", "", if (is.null(pr)) "_(none)_" else .fd_md_table(pr), "")
  }
  L <- c(L, "### Recommended strategy (ordered)", "")
  L <- c(L, if (is.null(rep$strategy)) "No action needed." else .fd_md_table(rep$strategy[order(rep$strategy$unit, rep$strategy$priority), ]), "")

  ws <- rep$weak_standard
  if (.fd_has(ws)) {
    L <- c(L, "### Standard strength (weak-standard check)", "",
           "The cut-offs and the reasons are in *How to read this report* above.", "",
           .fd_md_table(ws), "",
           "Full explanation in the I-SPI help note *Weak standard* (data.results.weak_standard).", "")
    refs <- .fd_weak_refs()
    if (length(refs)) L <- c(L, "References:", "", refs, "")
  }
  L <- c(L, "### Fit units", "")
  su <- do.call(rbind, lapply(rep$units, function(i) data.frame(
    unit = i$unit, method = i$method, plates = i$n_plates, model = i$model,
    fit_mode = .fd_or(i$fit_mode, NA_character_), assay = .fd_or(i$assay, NA_character_),
    response_scale = .fd_or(i$scale, NA_character_),
    ineligible = .fd_or(i$n_ineligible, NA_integer_), fallback = i$fallback,
    antigen = .fd_or(i$antigen, NA_character_), feature = .fd_or(i$feature, NA_character_),
    wavelength = .fd_or(i$wavelength, NA_character_), stringsAsFactors = FALSE)))
  L <- c(L, .fd_md_table(su), "")

  L <- c(L, "### Sampler / optimizer diagnostics (per unit)", "")
  sd_ <- do.call(rbind, lapply(rep$units, function(i) if (is.null(i$sampler)) NULL else
    data.frame(unit = i$unit, i$sampler, stringsAsFactors = FALSE)))
  L <- c(L, .fd_md_table(sd_), "")

  for (i in rep$units) {
    L <- c(L, sprintf("### Unit `%s` (%d plates: %s)", i$unit, i$n_plates, paste(i$plates, collapse = ", ")), "")
    if (!is.null(i$job_params)) L <- c(L, sprintf("Job parameters recorded for this run: `%s`", i$job_params))
    if (!is.null(i$raw_range)) L <- c(L, sprintf("Raw standard responses span %s to %s (%s standard wells, %s included); fitted on the **%s** scale.",
                                                 .fd_fmt(i$raw_range[1]), .fd_fmt(i$raw_range[2]),
                                                 .fd_fmt(i$n_std), .fd_fmt(i$n_std_included), .fd_or(i$scale, "unknown")))
    if (!is.null(i$setting_prov))
      L <- c(L, "", "Settings in effect NOW for this antigen/feature, with the cascade tier each value comes from (the run record does not store settings; differs=TRUE means an override here changes the study-level value):",
             .fd_md_table(i$setting_prov))
    else if (!is.null(i$settings))
      L <- c(L, sprintf("Settings in effect NOW for this antigen/feature (the run record does not store them): %s",
                        paste(sprintf("%s=%s", names(i$settings), i$settings), collapse = ", ")))
    L <- c(L, "")
    if (!is.null(i$tables$population)) L <- c(L, "Population / noise parameters (selected model):", .fd_md_table(i$tables$population), "")
    if (!is.null(i$tables$plate_params)) L <- c(L, "Per-plate curve parameters (z_* = robust z across plates):", .fd_md_table(i$tables$plate_params), "")
    if (!is.null(i$tables$gate_failures)) L <- c(L, "Gate failures:", .fd_md_table(i$tables$gate_failures), "")
    if (!is.null(i$tables$hook)) L <- c(L, "Hook (prozone) masking per plate (hook handling = mask):", .fd_md_table(i$tables$hook), "")
    if (!is.null(i$tables$low_end)) L <- c(L, "Low-end (dilute-end) outlier wells:", .fd_md_table(i$tables$low_end), "")
    if (!is.null(i$tables$standard_strength)) L <- c(L, "Standard strength per plate (raw response; see Standard strength above):", .fd_md_table(i$tables$standard_strength), "")
  }
  L
}

.fd_header <- function(rep) {
  sc <- rep$scope
  c("# I-SPI compute-fit diagnostics report", "",
    sprintf("- Project: %s | Study: %s | Experiment: %s", .fd_or(sc$project_id, "?"), .fd_or(sc$study, "?"), .fd_or(sc$experiment, "?")),
    sprintf("- Generated: %s", rep$generated),
    sprintf("- Overall severity: **%s**", fit_diag_severity(rep)), "")
}

fit_diag_report_text <- function(rep) {
  L <- .fd_header(rep)
  if (!length(rep$units)) return(paste(c(L, "## Result", "", "No fitted curves were found for this experiment.", "",
    "Tables available: ", paste(names(rep$available)[rep$available], collapse = ", ")), collapse = "\n"))
  paste(c(L, .fd_layer1(rep), .fd_layer2(rep), .fd_layer3(rep)), collapse = "\n")
}

# ---- LLM export ---------------------------------------------------------------
FD_LLM_PREAMBLE <- c(
  "## About this document", "",
  "This is a diagnostics report of the stored standard-curve fits of ONE experiment in I-SPI (a platform for multiplex immunoassay analysis), written to be pasted into a language model. It states what was fitted, how healthy the fits are, and which of 19 named curve patterns (P1 to P9 at the upper end of the curve, L1 to L10 at the lower end) apply to which fit units and curves. Read it from the top: layer 1 gives the verdict and counts, layer 2 one line per pattern that fired, then the full text of each card that fired, the evidence tables and the detail layer. Use only what is in this document; do not infer values that are not shown, and say what extra data you would need.", "",
  "**Levels.** `detected`: the card's signature is present (all the conditions of its rule hold). `indicated`: part of the signature is present. `not_detected`: assessed, and the signature is absent. `not_assessed`: the data the rule needs were not available; the reason and the missing data are given, and absence of a finding there is NOT evidence that the pattern is absent. L1 (clean floor) is derived: it is the absence of L2 to L10 and is never raised as a finding.", "",
  "**Evidence labels** in the cards. *Shown*: measured in I-SPI data or reported in a source. *Supported*: a source describes the mechanism in a related setting. *Hypothesis*: the I-SPI team's reasoning, not yet tested. *Convention*: a rule, cut-off or choice made by agreement, not derived from data. The cut-offs of the detectors are Conventions. A mechanism marked Hypothesis or Supported is a candidate explanation, not a diagnosis; the report cannot tell the mechanisms apart from stored data unless the card says so.", "")

.fd_ref_md <- function(r) {
  if (is.character(r)) return(paste0("- ", r))
  paste0("- ", .fd_or(r$text, ""), if (!is.null(r$help_id)) sprintf(" (I-SPI help: %s)", r$help_id) else "")
}

# The full text of one card as Markdown (summary, signature, mechanisms with all their
# evidence labels, how to distinguish, what I-SPI shows, response, references).
.fd_card_md <- function(cd) {
  one <- function(x) paste(as.character(unlist(x)), collapse = " ")
  bul <- function(x) if (length(x)) paste0("- ", vapply(x, one, character(1))) else "- (none stated)"
  mech <- if (length(cd$rows$mechanisms)) vapply(cd$rows$mechanisms, function(m) {
    lab <- paste(as.character(unlist(m$labels)), collapse = ", ")
    paste0("- ", one(m$text), " [Evidence label: ", if (nzchar(lab)) lab else "none",
           if (!is.null(m$label_note)) paste0("; ", one(m$label_note)) else "", "]")
  }, character(1)) else "- (none stated)"
  c(sprintf("### %s. %s (%s end)", cd$id, cd$title, cd$end), "",
    paste0("**Summary.** ", one(cd$summary)), "",
    paste0("**Signature.** ", one(cd$signature)), "",
    paste0("**In brief.** ", one(cd$rows$in_brief)), "",
    "**Likely mechanisms**, each with its evidence label:", "", mech, "",
    "**How to distinguish them:**", "", bul(cd$rows$distinguish), "",
    paste0("**What I-SPI shows.** ", one(cd$rows$ispi_shows)), "",
    "**Response:**", "", bul(cd$rows$response), "",
    "**References:**", "",
    if (length(cd$references)) vapply(cd$references, .fd_ref_md, character(1)) else "- (none)", "")
}

# One self-contained Markdown string: preamble, layer 1, layer 2, the FULL text of every
# card that fired (once each; none when `cards` is NULL), the evidence tables
# (evidence_json expanded, reasons, data missing), settings and versions, and layer 3.
fit_diag_report_llm <- function(rep, cards = pattern_cards()) {
  cards <- tryCatch(cards, error = function(e) NULL)
  L <- .fd_header(rep)
  if (!length(rep$units)) return(paste(c(L, FD_LLM_PREAMBLE, "## Result", "", "No fitted curves were found for this experiment."), collapse = "\n"))
  L <- c(L, FD_LLM_PREAMBLE, .fd_layer1(rep), .fd_layer2(rep))
  fired <- .fd_fired(rep)
  L <- c(L, "## Pattern cards for the patterns that fired", "")
  if (!length(fired)) L <- c(L, "No pattern fired, so no card is reproduced.", "")
  else if (is.null(cards)) L <- c(L, "The full cards were not included in this export (the option was off or the cards could not be read). The card ids are in layer 2.", "")
  else for (p in fired) if (!is.null(cards[[p]])) L <- c(L, .fd_card_md(cards[[p]]))
  L <- c(L, "## Pattern evidence tables", "")
  if (.fd_pat_ok(rep)) {
    pr <- .fd_pattern_rows(rep, FALSE)
    L <- c(L, "Every unit x pattern result and every detected or indicated curve (`evidence` is the detector's evidence expanded; `needs_missing` lists the data a not-assessed pattern lacked):", "",
           .fd_md_table(pr, 5000L), "")
  } else L <- c(L, sprintf("Not available: %s", .fd_or(rep$patterns$error, "no pattern results.")), "")
  paste(c(L, .fd_layer3(rep, llm = TRUE)), collapse = "\n")
}

fit_diag_report_json <- function(rep) {
  fired <- .fd_fired(rep)
  act <- .fd_top_actions(rep)
  sv <- if (is.null(rep$findings)) integer(0) else table(rep$findings$severity)
  slim <- list(scope = rep$scope, generated = rep$generated, severity = fit_diag_severity(rep),
               thresholds = rep$thresholds, findings = rep$findings, strategy = rep$strategy,
               weak_standard = rep$weak_standard,
               units = lapply(rep$units, function(i) i[setdiff(names(i), c("findings", "strategy"))]),
               rule_versions = list(report = FD_REPORT_VERSION, pattern_rules = .fd_or(rep$patterns$rule_version, NA_character_)),
               card_ids = as.list(fired),
               verdict = list(units = length(rep$units), findings_by_severity = as.list(sv),
                              patterns_attention = .fd_or(rep$patterns$summary$attention, ""),
                              top_actions = as.list(act)))
  if (.fd_pat_ok(rep)) {
    slim$patterns <- rep$patterns$eval
    slim$pattern_summary <- rep$patterns$summary
  } else slim$pattern_error <- .fd_or(rep$patterns$error, "no pattern results")
  jsonlite::toJSON(slim, auto_unbox = TRUE, na = "null", digits = 6, pretty = TRUE, dataframe = "rows")
}
