# =============================================================================
# stored_diagnostics.R  --  the STORED reader for fit diagnostics and pattern cards
# -----------------------------------------------------------------------------
# ONE PATH. The diagnostics and the pattern results of a fit are computed by the compute
# worker (a `patterns` job, curveRpatterns) and stored per curve_id in the calib_diag_* tables.
# This file only READS them. It computes nothing about the fits: no pattern, no finding, no
# threshold. When an experiment has not been evaluated, or the stored evaluation is out of date,
# or the compute service is still working on it, the reader says so in words.
#
# What is read (all keyed by curve_id, the basis of curve_lookup; nothing is keyed by plate):
#   calib_diag_run       the evaluation of one experiment: is_current, status ok|failed, error,
#                        the stamps of the fits and settings it saw, the rule version
#   calib_diag_curve     per curve and method: detail_json (plate, flags, per-plate tables)
#   calib_diag_group     per fit group, method and fit job (the part shared by its curves):
#                        group_json (antigen, feature, source, plates, tables) and, from
#                        curveRpatterns 0.4.0, group_json$patterns (the unit's own pattern results)
#   calib_diag_pattern   19 pattern rows (P1-P9, L1-L10) per curve and method
#   calib_diag_finding, calib_diag_action   findings and recommended actions per curve and method
#   calib_diag_card, calib_diag_topic       the card text, by rule version
#
# STATE of an experiment (sd_status) is two things, never mixed:
#   base  what is stored:  no_fit | not_checked | failed | stale | fresh
#   job   what the compute service is doing about it: NULL | queued (position) | running (progress)
# A stale or failed experiment still shows its stored rows; the status line says what to do.
#
# Pure functions over plain frames (sd_staleness, sd_status, sd_find_job, sd_status_text), plus
# the readers that run SELECTs (sd_fetch_*). They are tested without a database in
# test-stored-diagnostics.R.
#
# DEPENDS: calib_data_access.R (.calib_q, .tbl), compute_queue_view.R (queue_position, queue_split).
# =============================================================================

if (!exists("%||%", mode = "function"))
  `%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a

# Which settings make a stored evaluation out of date is NOT decided here: the worker publishes two lists
# with the card library (calib_diag_rules.thresholds_json -> settings$evaluation, settings$fit) and
# sd_fetch_settings_lists() reads them. evaluation = what the checks read; fit = what shapes a fit.
# A change to an evaluation setting makes the stored evaluation out of date; a fit older than a change
# to a fit setting was made under other settings (it needs a refit, not a new check).

SD_STAMP_TABLES <- c("calib_fit", "calib_standards", "calib_samples")

# ---- pure: is the stored run out of date? ---------------------------------------------------

.sd_time_eq <- function(a, b) {
  a <- suppressWarnings(as.numeric(as.POSIXct(a, tz = "UTC"))); b <- suppressWarnings(as.numeric(as.POSIXct(b, tz = "UTC")))
  if (is.na(a) && is.na(b)) return(TRUE)
  if (is.na(a) || is.na(b)) return(FALSE)
  abs(a - b) < 0.002                                  # a millisecond; the database keeps microseconds
}
.sd_num_eq <- function(a, b) {
  a <- suppressWarnings(as.numeric(a)); b <- suppressWarnings(as.numeric(b))
  (is.na(a) && is.na(b)) || (!is.na(a) && !is.na(b) && a == b)
}

#' Compare what a stored run saw with what the database holds now.
#'
#' @param run one row of calib_diag_run (list or one-row frame): fits_latest_at, fits_row_count,
#'   settings_latest_at, settings_row_count, rule_version.
#' @param now list from sd_fetch_stamps(): fits_latest_at, fits_row_count, settings_latest_at,
#'   settings_row_count; NULL when the stamps could not be read.
#' @param rule_version the newest published rule version (calib_diag_rules), or NULL when unknown.
#' @return list(stale = TRUE/FALSE/NA, reasons = subset of "fits", "settings", "rules", fit_behind =
#'   TRUE/FALSE). `stale` is NA when the comparison cannot be made: an unreadable stamp never means
#'   "fresh". `fit_behind` is TRUE when a fit-shaping setting changed after the latest fit
#'   (now$fit_settings_latest_at > now$fits_latest_at): the fits were made under other settings, which
#'   a new check cannot repair; they need a refit. It does not make the evaluation stale.
sd_staleness <- function(run, now, rule_version = NULL) {
  if (is.null(run) || is.null(now)) return(list(stale = NA, reasons = character(), fit_behind = NA))
  r <- as.list(run)
  why <- character()
  if (!.sd_time_eq(r$fits_latest_at, now$fits_latest_at) || !.sd_num_eq(r$fits_row_count, now$fits_row_count)) why <- c(why, "fits")
  if (!.sd_time_eq(r$settings_latest_at, now$settings_latest_at) || !.sd_num_eq(r$settings_row_count, now$settings_row_count)) why <- c(why, "settings")
  if (!is.null(rule_version) && length(rule_version) && !is.na(rule_version[1]) &&
      !identical(as.character(r$rule_version), as.character(rule_version[1]))) why <- c(why, "rules")
  fs <- suppressWarnings(as.numeric(as.POSIXct(now$fit_settings_latest_at, tz = "UTC")))
  fl <- suppressWarnings(as.numeric(as.POSIXct(now$fits_latest_at, tz = "UTC")))
  behind <- length(fs) == 1L && !is.na(fs) && (is.na(fl) || fs > fl + 0.002)
  list(stale = length(why) > 0L, reasons = why, fit_behind = behind)
}

# ---- pure: which job of the compute service concerns an experiment? ---------------------------

#' The patterns job that will (or does) evaluate an experiment.
#'
#' A patterns job evaluates the WHOLE experiment of the curves it carries, so it concerns an
#' experiment when its curve_ids share a curve with the experiment. Running beats queued.
#' @param jobs list of job records (queue_snapshot(): $running and $queued).
#' @param curve_ids the experiment's curve ids.
#' @return NULL, or list(state = "running"|"queued", job = the record).
sd_find_job <- function(snapshot, curve_ids) {
  ids <- as.numeric(curve_ids)
  hit <- function(j) {
    if (!identical(tolower(as.character((j$script_type %||% "")[1])), "patterns")) return(FALSE)
    any(as.numeric(unlist(j$curve_ids)) %in% ids)
  }
  run <- Filter(hit, snapshot$running %||% list())
  if (length(run)) return(list(state = "running", job = run[[1]]))
  que <- Filter(hit, snapshot$queued %||% list())
  if (length(que)) return(list(state = "queued", job = que[[1]]))
  NULL
}

# ---- pure: the status of one experiment ------------------------------------------------------

#' Combine what is stored, what changed, and what the service is doing.
#'
#' @param curve_status frame from sd_fetch_curve_status(): curve_id, method, status
#'   (available | not_evaluated | no_fit).
#' @param runs list(current = row or NULL, latest = row or NULL) from sd_fetch_runs().
#' @param staleness result of sd_staleness() for the current run (or NULL).
#' @param snapshot queue_snapshot() of the compute service, or NULL when it could not be read.
#' @param curve_ids the experiment's curve ids (to find its patterns job).
#' @return list(base, reasons, job, queue_known, error). base is one of
#'   no_fit | not_checked | failed | stale | fresh | unknown.
sd_status <- function(curve_status, runs, staleness = NULL, snapshot = NULL, curve_ids = NULL) {
  cs <- curve_status
  has_fit <- is.data.frame(cs) && nrow(cs) && any(cs$status %in% c("available", "not_evaluated"))
  cur <- runs$current; lat <- runs$latest
  base <- "fresh"; why <- character(); err <- NA_character_
  if (!has_fit) {
    base <- "no_fit"
  } else if (is.null(cur)) {
    if (!is.null(lat) && identical(as.character(lat$status), "failed")) {
      base <- "failed"; err <- as.character(lat$error %||% NA_character_)
    } else base <- "not_checked"
  } else if (isTRUE(staleness$stale)) {
    base <- "stale"; why <- staleness$reasons
  } else if (is.na(staleness$stale %||% NA)) {
    base <- "unknown"
  }
  # curves with a fit but no stored row after a current run: part of the experiment is not checked
  partial <- base %in% c("fresh", "stale") && is.data.frame(cs) && any(cs$status == "not_evaluated")
  job <- if (!is.null(snapshot) && !is.null(curve_ids)) sd_find_job(snapshot, curve_ids) else NULL
  if (!is.null(job) && identical(job$state, "queued")) {
    q <- tryCatch(queue_position(job$job, snapshot$queued), error = function(e) NULL)
    job$pos <- q$pos; job$total <- q$total
  }
  list(base = base, reasons = why, job = job, partial = partial, queue_known = !is.null(snapshot), error = err,
       fit_behind = isTRUE(staleness$fit_behind))
}

#' The status in words, for the app. Returns list(headline, detail, severity)
#' where severity is "ok", "info", "warn" or "none".
sd_status_text <- function(st) {
  j <- st$job
  jtxt <- if (is.null(j)) "" else if (identical(j$state, "running")) {
    pg <- as.character(j$job$progress %||% "")
    sprintf(" The compute service is checking it now%s.", if (nzchar(pg) && !identical(pg, "0/0")) sprintf(" (%s curves)", pg) else "")
  } else {
    sprintf(" It is queued for checking%s.", if (!is.null(j$pos)) sprintf(" (%d of %d in the queue, low priority)", j$pos, j$total) else "")
  }
  base <- st$base
  fb <- if (isTRUE(st$fit_behind)) " A fit setting was changed after the latest fit, so the fits were made under other settings: refit to apply it." else ""
  if (identical(base, "no_fit"))
    return(list(headline = "No fit yet", detail = "These curves have no stored fit, so there is nothing to check.", severity = "none"))
  if (identical(base, "not_checked"))
    return(list(headline = "Not checked yet",
                detail = paste0("The fits of this experiment have not been checked by the compute service.", jtxt,
                                if (is.null(j)) " Run the check to see the diagnostics." else ""),
                severity = "info"))
  if (identical(base, "failed"))
    return(list(headline = "The last check failed",
                detail = paste0("The compute service could not finish checking this experiment",
                                if (!is.na(st$error) && nzchar(st$error)) paste0(": ", st$error) else "", ".", jtxt),
                severity = "warn"))
  if (identical(base, "unknown"))
    return(list(headline = "Cannot tell if the check is current",
                detail = paste0("The stored check is shown, but the fits and settings could not be compared with it.", jtxt), severity = "info"))
  if (identical(base, "stale")) {
    what <- c(fits = "the fits", settings = "the settings or masking", rules = "the pattern rules")[st$reasons]
    return(list(headline = "Out of date",
                detail = paste0("The stored check was made before ", paste(what, collapse = " and "), " changed.", jtxt,
                                if (is.null(j)) " Confirm a recheck to update it." else "", fb),
                severity = "warn"))
  }
  list(headline = "Checked",
       detail = trimws(paste0(if (isTRUE(st$partial)) "Some curves with a fit were not part of the stored check. " else "", trimws(jtxt), fb)),
       severity = if (isTRUE(st$partial) || nzchar(fb)) "info" else "ok")
}

# ---- readers (SELECT only) -------------------------------------------------------------------

.sd_scope <- "cl.project_id = $1 AND cl.study_accession = $2 AND cl.experiment_accession = $3"

#' The curves of an experiment and, per method, whether a fit and a stored row exist.
#' Written as one SELECT so a failed fit (no calib_fit row) reads "no_fit".
sd_fetch_curve_status <- function(pool, project, study, experiment) {
  r <- .calib_q(pool, sprintf(
    "SELECT cl.curve_id::float8 AS curve_id, m.method,
            CASE WHEN d.curve_id IS NOT NULL THEN 'available'
                 WHEN f.curve_id IS NOT NULL THEN 'not_evaluated'
                 ELSE 'no_fit' END AS status
       FROM %s cl
       CROSS JOIN (VALUES ('bayesian'), ('frequentist')) AS m(method)
       LEFT JOIN (SELECT DISTINCT curve_id, method FROM %s) f ON f.curve_id = cl.curve_id AND f.method = m.method
       LEFT JOIN (SELECT DISTINCT c.curve_id, c.method FROM %s c JOIN %s r USING (run_id)
                   WHERE r.is_current AND r.status = 'ok') d ON d.curve_id = cl.curve_id AND d.method = m.method
      WHERE %s ORDER BY cl.curve_id, m.method",
    .tbl("curve_lookup"), .tbl("calib_fit"), .tbl("calib_diag_curve"), .tbl("calib_diag_run"), .sd_scope),
    params = list(project, study, experiment))
  if (nrow(r)) { r$curve_id <- as.numeric(r$curve_id); r$method <- as.character(r$method); r$status <- as.character(r$status) }
  r
}

#' The current ok run of an experiment and its latest run of any status.
#' @return list(current = one-row frame or NULL, latest = one-row frame or NULL)
sd_fetch_runs <- function(pool, project, study, experiment) {
  r <- .calib_q(pool, sprintf(
    "SELECT run_id, is_current, status, error, created_at, seconds, input_hash, fits_latest_at, fits_row_count,
            settings_latest_at, settings_row_count, rule_version, report_version, engine_version,
            n_curves, source_job_id, trigger, available_json, details_pruned
       FROM %s WHERE project_id = $1 AND study_accession = $2 AND experiment_accession = $3
      ORDER BY run_id DESC LIMIT 20", .tbl("calib_diag_run")), params = list(project, study, experiment))
  if (!nrow(r)) return(list(current = NULL, latest = NULL))
  cur <- r[r$is_current %in% TRUE & r$status == "ok", , drop = FALSE]
  list(current = if (nrow(cur)) cur[1, , drop = FALSE] else NULL, latest = r[1, , drop = FALSE])
}

#' The two settings lists published with the newest card library.
#' @return list(evaluation = chr, fit = chr), or NULL when the library or the lists are not there (a
#'   library published before the lists existed): the staleness of settings is then unknown.
sd_fetch_settings_lists <- function(pool) {
  r <- .calib_q(pool, sprintf("SELECT thresholds_json::text AS j FROM %s ORDER BY published_at DESC LIMIT 1", .tbl("calib_diag_rules")))
  if (!nrow(r)) return(NULL)
  th <- sd_group_json(r$j[1])
  ev <- unlist(th$settings$evaluation); ft <- unlist(th$settings$fit)
  if (!length(ev) || !length(ft)) return(NULL)
  list(evaluation = as.character(ev), fit = as.character(ft))
}

#' What the fits and settings are now (the same figures the worker stamps on a run).
#' @param lists from sd_fetch_settings_lists().
#' @return list(fits_latest_at, fits_row_count, settings_latest_at, settings_row_count,
#'   fit_settings_latest_at, fit_settings_row_count), or NULL when any query fails or the lists are
#'   missing: an unreadable stamp must never look like "nothing changed".
sd_fetch_stamps <- function(pool, project, study, experiment, lists = sd_fetch_settings_lists(pool)) {
  if (is.null(lists)) return(NULL)
  par <- list(project, study, experiment)
  one <- function(sql, p) tryCatch(DBI::dbGetQuery(pool, sql, params = p), error = function(e) {
    message("stored_diagnostics: stamp query failed: ", conditionMessage(e)); NULL })
  fit <- lapply(SD_STAMP_TABLES, function(tb) one(sprintf(
    "SELECT count(*)::bigint AS n, max(t.created_at) AS latest FROM %s t JOIN %s cl ON cl.curve_id = t.curve_id WHERE %s",
    .tbl(tb), .tbl("curve_lookup"), .sd_scope), par))
  set_stamp <- function(params) {
    ph <- paste0("$", 3L + seq_along(params), collapse = ", ")
    one(sprintf(
      "SELECT count(*)::bigint AS n, max(updated_at) AS latest FROM %s
        WHERE project_id IN (-1, $1) AND study_accession IN ('__none__', $2)
          AND experiment_accession IN ('__none__', $3) AND param_name IN (%s)", .tbl("calib_settings"), ph),
      c(par, as.list(params)))
  }
  st <- set_stamp(lists$evaluation); sf <- set_stamp(lists$fit)
  if (any(vapply(fit, is.null, logical(1))) || is.null(st) || is.null(sf)) return(NULL)
  lat <- do.call(c, lapply(fit, function(d) as.POSIXct(d$latest, tz = "UTC")))
  lat <- lat[!is.na(lat)]
  list(fits_latest_at = if (length(lat)) max(lat) else as.POSIXct(NA, tz = "UTC"),
       fits_row_count = sum(vapply(fit, function(d) as.numeric(d$n), numeric(1))),
       settings_latest_at = as.POSIXct(st$latest, tz = "UTC"), settings_row_count = as.numeric(st$n),
       fit_settings_latest_at = as.POSIXct(sf$latest, tz = "UTC"), fit_settings_row_count = as.numeric(sf$n))
}

#' The newest published rule version (calib_diag_rules), or NULL.
sd_fetch_rule_version <- function(pool) {
  r <- .calib_q(pool, sprintf("SELECT rule_version FROM %s ORDER BY published_at DESC LIMIT 1", .tbl("calib_diag_rules")))
  if (nrow(r)) as.character(r$rule_version[1]) else NULL
}

#' The stored rows of a run for some curves (or all of them), as plain frames.
#' @param curve_ids numeric vector or NULL for every curve of the run.
#' @return list(curve, group, pattern, finding, action); `detail_json` and `group_json` stay as
#'   JSON text; sd_group_json()/sd_detail_json() parse them.
sd_fetch_rows <- function(pool, run_id, curve_ids = NULL) {
  rid <- as.numeric(run_id)
  flt <- if (is.null(curve_ids)) "" else {
    ids <- unique(as.numeric(curve_ids)); stopifnot(!anyNA(ids), all(ids == round(ids)))
    sprintf(" AND x.curve_id IN (%s)", paste(sprintf("%.0f", ids), collapse = ","))
  }
  q <- function(tb, cols) .calib_q(pool, sprintf("SELECT %s FROM %s x WHERE x.run_id = $1%s", cols, .tbl(tb), flt), params = list(rid))
  # A fit job holds many fit groups, so a curve is tied to its group by the multiplate group of curve_lookup
  # (the stored curve row has none): group key = multiplate_group_id + method + fit_job_id.
  curve <- .calib_q(pool, sprintf("SELECT x.curve_id::float8 AS curve_id, x.method, x.fit_job_id, x.is_fallback, x.basis_group_size,
      x.detail_json::text AS detail_json, cl.multiplate_group_id::text AS multiplate_group_id
    FROM %s x LEFT JOIN %s cl ON cl.curve_id = x.curve_id WHERE x.run_id = $1%s", .tbl("calib_diag_curve"), .tbl("curve_lookup"), flt), params = list(rid))
  jobs <- unique(as.character(curve$fit_job_id))
  group <- .calib_q(pool, sprintf("SELECT g.multiplate_group_id, g.method, g.fit_job_id, g.n_curves, g.group_json::text AS group_json FROM %s g WHERE g.run_id = $1", .tbl("calib_diag_group")),
                    params = list(rid))
  if (!is.null(curve_ids) && nrow(group) && nrow(curve))
    group <- group[paste(group$multiplate_group_id, group$method, group$fit_job_id) %in%
                     paste(curve$multiplate_group_id, curve$method, curve$fit_job_id), , drop = FALSE]
  list(curve = curve, group = group,
       pattern = q("calib_diag_pattern", "x.curve_id::float8 AS curve_id, x.method, x.pattern, x.basis, x.level, x.evidence_label, x.evidence_json::text AS evidence_json, x.reason, x.needs_missing, x.assess"),
       finding = q("calib_diag_finding", "x.curve_id::float8 AS curve_id, x.method, x.finding, x.basis, x.severity, x.message, x.evidence, x.action, x.card, x.short_message"),
       action = q("calib_diag_action", "x.curve_id::float8 AS curve_id, x.method, x.priority, x.action, x.basis, x.why"))
}

#' The card and topic text of a rule version (what the strip and the help show).
sd_fetch_cards <- function(pool, rule_version) {
  list(card = .calib_q(pool, sprintf("SELECT card_id, card_end, title, in_brief, summary, first_check, evidence_labels, assess, card_json::text AS card_json FROM %s WHERE rule_version = $1", .tbl("calib_diag_card")), params = list(rule_version)),
       topic = .calib_q(pool, sprintf("SELECT topic_id, title, category, body_md FROM %s WHERE rule_version = $1", .tbl("calib_diag_topic")), params = list(rule_version)))
}

# ---- pure: shaping the stored JSON ------------------------------------------------------------

#' A group row's group_json as a list; the unit-level pattern results are `$patterns`
#' (NULL for a group written before curveRpatterns 0.4.0).
sd_group_json <- function(json) {
  if (is.null(json) || is.na(json) || !nzchar(json)) return(NULL)
  tryCatch(jsonlite::fromJSON(json, simplifyVector = FALSE), error = function(e) NULL)
}
sd_detail_json <- sd_group_json

#' The group a curve belongs to: the group row of its method and fit job. A curve finds its row by
#' its own fit_job_id (curves of one multiplate group fitted in two jobs have two rows).
sd_group_of_curve <- function(rows, curve_id, method) {
  cv <- rows$curve[as.numeric(rows$curve$curve_id) == as.numeric(curve_id) & rows$curve$method == method, , drop = FALSE]
  if (!nrow(cv)) return(NULL)
  mg <- cv$multiplate_group_id[1]
  if (is.null(mg) || is.na(mg)) return(NULL)             # never guess a group: a job holds many
  g <- rows$group[rows$group$method == method & as.character(rows$group$fit_job_id) == as.character(cv$fit_job_id[1]) &
                  as.character(rows$group$multiplate_group_id) == as.character(mg), , drop = FALSE]
  if (!nrow(g)) NULL else sd_group_json(g$group_json[1])
}

#' One call for a screen: status of the experiment, and the stored rows of its current run.
#'
#' @param snapshot queue_snapshot(client) or NULL (the compute service could not be asked).
#' @return list(status, text, runs, rows, curve_status). `rows` is NULL when there is no current run.
stored_diagnostics <- function(pool, project, study, experiment, snapshot = NULL, curve_ids = NULL, with_rows = TRUE) {
  cs <- sd_fetch_curve_status(pool, project, study, experiment)
  runs <- sd_fetch_runs(pool, project, study, experiment)
  now <- if (!is.null(runs$current)) sd_fetch_stamps(pool, project, study, experiment) else NULL
  stl <- if (!is.null(runs$current)) sd_staleness(runs$current, now, sd_fetch_rule_version(pool)) else NULL
  ids <- if (is.null(curve_ids)) unique(cs$curve_id) else curve_ids
  st <- sd_status(cs, runs, stl, snapshot, ids)
  list(status = st, text = sd_status_text(st), runs = runs, curve_status = cs,
       rows = if (with_rows && !is.null(runs$current)) sd_fetch_rows(pool, runs$current$run_id) else NULL)
}

# The key number of each pattern (pattern id -> the evidence field shown as "the key number"),
# published with the card library.
sd_fetch_pattern_keys <- function(pool, rule_version) {
  r <- .calib_q(pool, sprintf("SELECT pattern_keys_json::text AS j FROM %s WHERE rule_version = $1", .tbl("calib_diag_rules")),
                params = list(rule_version))
  if (!nrow(r) || is.na(r$j[1])) return(character(0))
  k <- tryCatch(jsonlite::fromJSON(r$j[1], simplifyVector = FALSE), error = function(e) NULL)
  if (!length(k)) character(0) else vapply(k, function(x) as.character(x)[1], character(1))
}
