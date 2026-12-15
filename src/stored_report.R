# =============================================================================
# stored_report.R  --  the Fit diagnostics report, from the stored check
#
# The report builders of fit_diagnostics_report.R (text, JSON, LLM export, notice, weak-standard panel)
# read a report object. This file builds that object from the rows the compute service stored
# (calib_diag_group, _curve, _pattern, _finding, _action, _card) instead of calculating it in the app:
# the exact inverse of the writer's table layout (curveRpatterns fit_diag_tables): a fit unit is one group
# row (its shared part) plus the per-plate slices in its curves' detail; findings and actions that the writer
# copied onto each curve (basis 'fit group' / 'experiment') are folded back to one per unit / experiment;
# the unit's own pattern results come from group_json$patterns.
# Needs stored_diagnostics.R; the report builders it feeds are in fit_diagnostics_report.R.
# =============================================================================

.sr_parse <- function(json) {
  if (is.null(json) || is.na(json) || !nzchar(json)) return(NULL)
  tryCatch(jsonlite::fromJSON(json, simplifyVector = TRUE, simplifyDataFrame = TRUE), error = function(e) NULL)
}
.sr_chr <- function(x) ifelse(is.na(x), "", as.character(x))
.sr_cid <- function(x) sprintf("%.0f", as.numeric(x))
.sr_ev_json <- function(x) if (is.null(x) || !length(x)) NA_character_ else
  as.character(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null", digits = NA))

# Fold rows copied onto several curves back to one: unique on `cols`, first appearance first.
.sr_fold <- function(df, cols) {
  if (is.null(df) || !nrow(df)) return(NULL)
  df <- df[!duplicated(df[cols]), , drop = FALSE]; rownames(df) <- NULL; df
}

# `sd` = stored_diagnostics(); `rows` = sd_fetch_rows() of the whole run; `cards` = sd_fetch_cards()$card (data frame) or NULL.
sr_rep <- function(sd, rows, cards = NULL, scope = list(), thresholds = if (exists("FD_THRESH")) FD_THRESH else NULL) {
  run <- sd$runs$current
  out <- list(scope = scope, generated = format(.sr_when(run$created_at), "%Y-%m-%d %H:%M:%S %Z"), thresholds = thresholds,
              units = list(), findings = NULL, strategy = NULL, available = .sr_available(run$available_json),
              rule_version = run$rule_version)
  cv <- rows$curve; gr <- rows$group
  if (is.null(cv) || !nrow(cv) || is.null(gr) || !nrow(gr)) return(out)
  cv$cid <- .sr_cid(cv$curve_id)
  gkey <- paste(gr$multiplate_group_id, gr$method, gr$fit_job_id)
  ckey <- paste(cv$multiplate_group_id, cv$method, cv$fit_job_id)
  det <- lapply(cv$detail_json, .sr_parse)

  units <- list(); unit_of <- character(nrow(cv))
  for (g in seq_len(nrow(gr))) {
    gj <- .sr_parse(gr$group_json[g]); if (is.null(gj)) next
    k <- as.character(gj$unit %||% gkey[g])
    idx <- which(ckey == gkey[g])
    if (!length(idx)) next
    unit_of[idx] <- k
    u <- gj[setdiff(names(gj), c("patterns", "tables"))]
    if (is.list(u$sampler)) u$sampler <- .sr_reorder(lapply(u$sampler, function(v) if (is.null(v)) NA else v), SR_SAMPLER)   # JSON null -> NA
    if (is.list(u$standard_strength)) u$standard_strength <- .sr_reorder(u$standard_strength, SR_STRENGTH)
    if (is.data.frame(u$setting_prov)) {
      u$setting_prov <- u$setting_prov[, c(intersect(SR_PROV, names(u$setting_prov)), setdiff(names(u$setting_prov), SR_PROV)), drop = FALSE]
      # the writer stores a named vector as an array, so the names of `settings` are gone: they are the params of the provenance
      u$settings <- stats::setNames(as.character(u$setting_prov$value), u$setting_prov$param)
    }
    u$unit <- k; u$method <- gr$method[g]; u$job_id <- u$job_id %||% as.character(gr$fit_job_id[g])
    u$curve_ids <- cv$cid[idx]
    # the per-plate slices of the curves, rebuilt into the unit's tables
    nm <- unique(unlist(lapply(det[idx], function(d) names(d$tables))))
    # The writer slices a table by plate NAME, so two curves of one plate name each carry all rows of that
    # name: take the slice of the first curve per plate name (the rows of every curve of that name).
    pl <- vapply(det[idx], function(d) as.character(d$plate %||% NA_character_), character(1))
    first <- idx[!duplicated(pl)]
    per_plate <- lapply(nm, function(n) do.call(rbind, lapply(det[first], function(d) d$tables[[n]])))
    names(per_plate) <- nm
    u$tables <- .sr_order_tables(c(gj$tables, Filter(function(t) !is.null(t) && nrow(t) > 0L, per_plate)))
    u$fallback_ids <- cv$cid[idx][vapply(det[idx], function(d) isTRUE(d$is_fallback), logical(1))]
    units[[k]] <- u
  }
  # findings and actions: one per unit (basis 'fit group'), one per experiment (basis 'experiment')
  f <- rows$finding; a <- rows$action
  fcols <- c("finding", "severity", "message", "evidence", "action", "card")
  prep_f <- function(d, unit) { d <- d[, fcols, drop = FALSE]; d$card <- .sr_chr(d$card); d$evidence <- .sr_chr(d$evidence)
    data.frame(unit = unit, d, stringsAsFactors = FALSE) }
  ex <- NULL
  if (!is.null(f) && nrow(f)) {
    f$cid <- .sr_cid(f$curve_id)
    exr <- .sr_fold(f[f$basis %in% "experiment", , drop = FALSE], fcols)
    if (!is.null(exr)) ex <- prep_f(exr, "(experiment)")
  }
  acols <- c("priority", "action", "why")
  ex_a <- NULL
  if (!is.null(a) && nrow(a)) {
    a$cid <- .sr_cid(a$curve_id)
    ar <- .sr_fold(a[a$basis %in% "experiment", , drop = FALSE], acols)
    if (!is.null(ar)) ex_a <- data.frame(unit = "(experiment)", ar[acols], stringsAsFactors = FALSE)
  }
  for (k in names(units)) {
    ids <- units[[k]]$curve_ids; mth <- units[[k]]$method
    fk <- if (!is.null(f) && nrow(f)) f[f$cid %in% ids & f$method == mth & !f$basis %in% "experiment", , drop = FALSE] else NULL
    fk <- .sr_fold(fk, fcols)
    # the writer does not keep the engine's order of findings: most severe first, then by name
    if (!is.null(fk)) fk <- fk[order(-match(fk$severity, c("info", "warn", "error"), nomatch = 0L), fk$finding), , drop = FALSE]
    units[[k]]$findings <- if (is.null(fk)) NULL else prep_f(fk, k)
    ak <- if (!is.null(a) && nrow(a)) a[a$cid %in% ids & a$method == mth & !a$basis %in% "experiment", , drop = FALSE] else NULL
    ak <- .sr_fold(ak, acols)
    units[[k]]$strategy <- if (is.null(ak)) NULL else data.frame(unit = k, ak[acols], stringsAsFactors = FALSE)
  }
  out$units <- units
  out$findings <- rbind(ex, do.call(rbind, lapply(units, `[[`, "findings")))
  out$strategy <- rbind(ex_a, do.call(rbind, lapply(units, `[[`, "strategy")))
  out$patterns <- .sr_patterns(sd, rows, gr, gkey, cv, ckey, unit_of, cards)
  out$weak_standard <- if (exists("fit_diag_weak_standard_summary", mode = "function")) fit_diag_weak_standard_summary(out) else NULL
  out
}

# jsonb does not keep the order of an object's keys, so the columns of a stored table come back sorted by
# length and name. The writer's order, restored here, is the one the report prints.
SR_TABLE_COLS <- list(
  gate_failures = c("plate", "gate", "detail"),
  plate_params = c("plate", "a", "b", "c", "d", "g", "max_rel_se", "z_a", "z_c", "z_d"),
  population = c("term", "estimate", "sd", "q_lo", "q_hi"),
  hook = c("plate", "hook_detected", "peak_rank", "max_drop_sd", "levels_hooked", "levels_masked", "guard", "unresolved"),
  standard_strength = c("plate", "top_standard", "blank", "signal_to_blank", "samples", "pct_samples_above_top", "plate_reads_x_higher", "class"))
.sr_order_tables <- function(tb) {
  for (n in names(tb)) if (is.data.frame(tb[[n]]) && n %in% names(SR_TABLE_COLS)) {
    want <- SR_TABLE_COLS[[n]]; tb[[n]] <- tb[[n]][, c(intersect(want, names(tb[[n]])), setdiff(names(tb[[n]]), want)), drop = FALSE]
  }
  tb
}

# Fixed lists and frames of a unit, in the order the report prints them (jsonb sorts the keys of an object).
SR_SAMPLER <- c("n_fits", "rhat_max", "ess_bulk_min", "ess_tail_min", "n_divergent", "pct_divergent", "max_treedepth_hit",
                "ebfmi_min", "fit_seconds", "converged", "hessian_condition_number")
SR_STRENGTH <- c("platform", "platform_assumed", "plates", "weak", "very_weak", "weak_signal", "below_samples", "samples_above",
                 "not_judged", "median_signal_to_blank", "median_pct_above", "median_plate_headroom")
SR_PROV <- c("param", "value", "source", "set_by", "set_at", "study_value", "differs")
.sr_reorder <- function(x, want) x[c(intersect(want, names(x)), setdiff(names(x), want))]

.sr_when <- function(x) if (is.null(x) || is.na(x)) Sys.time() else x
.sr_available <- function(json) {
  a <- .sr_parse(json)
  if (is.null(a)) return(NULL)
  vapply(a, function(v) isTRUE(as.logical(v)), logical(1))
}

.sr_patterns <- function(sd, rows, gr, gkey, cv, ckey, unit_of, cards) {
  rv <- sd$runs$current$rule_version
  title <- if (!is.null(cards) && nrow(cards)) stats::setNames(cards$title, cards$card_id) else character(0)
  endof <- if (!is.null(cards) && nrow(cards)) stats::setNames(cards$card_end, cards$card_id) else character(0)
  pt <- rows$pattern
  cur <- NULL
  if (!is.null(pt) && nrow(pt)) {
    # the engine's curve rows are the ones that fired; the unit's own results are rebuilt from group_json below
    pt <- pt[pt$basis %in% "curve" & pt$level %in% c("detected", "indicated"), , drop = FALSE]
    pk <- paste(.sr_cid(pt$curve_id), pt$method)
    ck <- paste(cv$cid, cv$method)
    pt$unit <- unit_of[match(pk, ck)]
    cur <- data.frame(unit = pt$unit, curve_id = .sr_cid(pt$curve_id), pattern = pt$pattern,
                      title = unname(title[pt$pattern]), end = unname(endof[pt$pattern]), level = pt$level,
                      evidence_json = pt$evidence_json, reason = pt$reason, needs_missing = .sr_chr(pt$needs_missing),
                      rule_version = rv, assess = pt$assess, stringsAsFactors = FALSE)
    cur <- cur[order(as.numeric(cur$curve_id)), , drop = FALSE]   # a tie between equally strong curves resolves the same way each time
  }
  un <- do.call(rbind, lapply(seq_len(nrow(gr)), function(g) {
    gj <- sd_group_json(gr$group_json[g]); p <- gj$patterns; if (!length(p)) return(NULL)
    k <- as.character(gj$unit %||% gkey[g])
    do.call(rbind, lapply(names(p), function(id) data.frame(unit = k, curve_id = NA_character_, pattern = id,
      title = unname(title[id]), end = unname(endof[id]), level = as.character(p[[id]]$level %||% "not_assessed"),
      evidence_json = .sr_ev_json(p[[id]]$evidence), reason = as.character(p[[id]]$reason %||% NA_character_),
      needs_missing = as.character(p[[id]]$needs_missing %||% ""), rule_version = rv,
      assess = as.character(p[[id]]$assess %||% NA_character_), stringsAsFactors = FALSE)))
  }))
  ev <- rbind(un, cur)
  if (is.null(ev) || !nrow(ev)) return(list(ok = FALSE, error = "The stored check has no pattern results.", rule_version = rv))
  rownames(ev) <- NULL
  brief <- if (!is.null(cards) && nrow(cards)) lapply(stats::setNames(seq_len(nrow(cards)), cards$card_id), function(i)
    list(title = cards$title[i], end = cards$card_end[i], first = .sr_chr(cards$first_check[i]),
         in_brief = .sr_chr(cards$in_brief[i]), summary = .sr_chr(cards$summary[i]))) else list()
  list(ok = TRUE, eval = ev, summary = if (exists("pattern_summary", mode = "function")) pattern_summary(ev) else NULL,
       error = NULL, rule_version = rv, brief = brief)
}

# The report of an experiment, read from the stored check: sr_rep() over the rows of the current run.
# Stops with the stored status in words when there is no current check.
sr_build <- function(pool, scope) {
  sd <- stored_diagnostics(pool, scope$project_id, scope$study, scope$experiment, with_rows = FALSE)
  if (is.null(sd$runs$current)) stop(paste0(sd$text$headline, ". ", sd$text$detail), call. = FALSE)
  rows <- sd_fetch_rows(pool, sd$runs$current$run_id)
  cards <- sd_fetch_cards(pool, sd$runs$current$rule_version)$card
  rep <- sr_rep(sd, rows, cards, scope = list(project_id = scope$project_id, study = scope$study, experiment = scope$experiment))
  lib <- sc_library(pool, sd$runs$current$rule_version)
  rep$cards <- lib$cards; rep$finding_map <- lib$map
  rep
}
