# =============================================================================
# stored_overview.R  --  Compare fits > "Diagnostics overview", from the stored check
#
# The grid of diagnostics_overview.R (a row per plate fit, a column per pattern and per
# curve-quality check) built from what the compute service stored: calib_diag_pattern,
# calib_diag_finding, and the labels of calib_diag_curve and calib_diag_group. Nothing is
# calculated here. ov_long_stored() returns the long table that ov_long() returns, so the
# summary, grid, legend and column key of diagnostics_overview.R are used unchanged.
#
# A curve's cell is its own stored verdict; a pattern judged on the whole fit group is not
# copied onto the plates (it is shown in the group banner of the strip).
# Needs diagnostics_overview.R, stored_diagnostics.R and stored_strip.R (ss_key_text).
# =============================================================================

# One experiment's stored rows, lean (no JSON blobs beyond the labels and the key evidence).
sd_fetch_overview <- function(pool, run_id) {
  rid <- as.numeric(run_id)
  curve <- .calib_q(pool, sprintf("SELECT x.curve_id::float8 AS curve_id, x.method, x.fit_job_id::text AS fit_job_id,
      cl.multiplate_group_id::text AS multiplate_group_id, x.detail_json->>'plate' AS plate
    FROM %s x LEFT JOIN %s cl ON cl.curve_id = x.curve_id WHERE x.run_id = $1", .tbl("calib_diag_curve"), .tbl("curve_lookup")), params = list(rid))
  group <- .calib_q(pool, sprintf("SELECT g.multiplate_group_id::text AS multiplate_group_id, g.method, g.fit_job_id::text AS fit_job_id,
      g.group_json->>'antigen' AS antigen, g.group_json->>'feature' AS feature, g.group_json->>'source' AS source
    FROM %s g WHERE g.run_id = $1", .tbl("calib_diag_group")), params = list(rid))
  pattern <- .calib_q(pool, sprintf("SELECT x.curve_id::float8 AS curve_id, x.method, x.pattern, x.level, x.reason, x.needs_missing,
      CASE WHEN x.level IN ('detected', 'indicated') THEN x.evidence_json::text END AS evidence_json
    FROM %s x WHERE x.run_id = $1", .tbl("calib_diag_pattern")), params = list(rid))
  finding <- .calib_q(pool, sprintf("SELECT x.curve_id::float8 AS curve_id, x.method, x.finding, x.severity, x.card, x.message, x.short_message
    FROM %s x WHERE x.run_id = $1", .tbl("calib_diag_finding")), params = list(rid))
  list(curve = curve, group = group, pattern = pattern, finding = finding)
}

# The long table of ov_long(), from the stored rows. `ov` = sd_fetch_overview(); `keys` = the published key
# list; `source_map` = function(raw source) -> canonical source.
ov_long_stored <- function(ov, keys = character(0), source_map = as.character) {
  cv <- ov$curve
  if (is.null(cv) || !nrow(cv)) return(NULL)
  gk <- paste(ov$group$multiplate_group_id, ov$group$method, ov$group$fit_job_id)
  gi <- match(paste(cv$multiplate_group_id, cv$method, cv$fit_job_id), gk)
  pick <- function(col) if (is.null(ov$group[[col]])) rep(NA_character_, nrow(cv)) else as.character(ov$group[[col]])[gi]
  un <- data.frame(unit = paste(cv$fit_job_id, cv$multiplate_group_id, sep = "/"), curve_id = as.character(cv$curve_id),
                   plate = ifelse(is.na(cv$plate), as.character(cv$curve_id), cv$plate), method = as.character(cv$method),
                   antigen = pick("antigen"), feature = pick("feature"), raw_source = pick("source"), stringsAsFactors = FALSE)
  src <- source_map(un$raw_source)
  un$source <- ifelse(is.na(src), "(source not recorded)", as.character(src))
  un$row_label <- sprintf("%s / %s @ %s, %s", ifelse(is.na(un$antigen), "?", un$antigen),
                          ifelse(is.na(un$feature), "?", un$feature), un$plate, un$method)
  un$row_key <- paste(un$unit, un$curve_id, un$method, sep = "|")
  ck <- paste(un$curve_id, un$method)
  out <- list()

  pt <- ov$pattern
  pt <- pt[pt$pattern != "L1", , drop = FALSE]                 # L1 is the absence of L2-L10, not a column
  for (p in PATTERN_IDS[PATTERN_IDS %in% pt$pattern]) {
    x <- pt[pt$pattern == p, , drop = FALSE]
    i <- match(ck, paste(sprintf("%.0f", x$curve_id), x$method))
    lv <- ifelse(is.na(i), "not_assessed", x$level[i])
    rs <- ifelse(is.na(i), "The stored check has no result for this pattern on this plate fit.", .ss_or(x$reason[i], ""))
    rs[is.na(rs)] <- ""
    nd <- ifelse(is.na(i) | is.na(x$needs_missing[i]), "", as.character(x$needs_missing[i]))
    ky <- vapply(seq_along(ck), function(k) {
      if (is.na(i[k]) || !lv[k] %in% c("detected", "indicated") || is.na(x$evidence_json[i[k]])) return("")
      e <- tryCatch(jsonlite::fromJSON(x$evidence_json[i[k]], simplifyVector = FALSE), error = function(e) NULL)
      if (is.null(e) || is.null(names(e))) "" else ss_key_text(e, p, keys)
    }, character(1))
    out[[length(out) + 1L]] <- cbind(un, col_id = p, group = if (substr(p, 1, 1) == "P") "upper" else "lower",
                                     level = lv, key = ky, reason = rs, needs = nd, stringsAsFactors = FALSE)
  }

  # curve quality: findings that no pattern card claims; error -> detected, warn -> indicated
  f <- ov$finding
  if (!is.null(f) && nrow(f)) {
    card <- ifelse(is.na(f$card), "", as.character(f$card))
    q <- f[!nzchar(card) & f$severity %in% c("warn", "error"), , drop = FALSE]
    for (id in unique(q$finding)) {
      qi <- q[q$finding == id, , drop = FALSE]
      j <- match(ck, paste(sprintf("%.0f", qi$curve_id), qi$method))
      sev <- ifelse(is.na(j), "", qi$severity[j])
      sv <- .ss_or(qi$short_message[!is.na(qi$short_message)][1], id)
      out[[length(out) + 1L]] <- cbind(un, col_id = id, group = "quality",
        level = ifelse(sev == "error", "detected", ifelse(sev == "warn", "indicated", "not_detected")),
        key = ifelse(nzchar(sev), paste("severity =", sev), ""),
        reason = ifelse(nzchar(sev), sv, "No warning or error from this check."), needs = "", stringsAsFactors = FALSE)
    }
  }
  if (!length(out)) return(NULL)
  res <- do.call(rbind, out); rownames(res) <- NULL
  res
}

# The card titles and "In brief" lines the grid uses for its column heads (from the card text the app has).
ov_brief_from_cards <- function(cards) {
  if (!length(cards)) return(list())
  lapply(cards, function(cd) list(title = cd$title, in_brief = if (!is.null(cd$rows$in_brief)) as.character(cd$rows$in_brief) else ""))
}

# The header: the stored status in words and the counts of this view. `sd` = stored_diagnostics() result.
ov_header_stored <- function(sd, long) {
  t <- sd$text
  cls <- switch(.ss_or(t$severity, "info"), ok = "alert alert-success", warn = "alert alert-warning", "alert alert-info")
  n <- if (is.null(long)) 0L else length(unique(long$row_key))
  hit <- if (is.null(long)) 0L else length(unique(long$row_key[long$level %in% c("detected", "indicated")]))
  shiny::div(class = cls, shiny::strong(t$headline),
    shiny::tags$ul(
      if (nzchar(.ss_or(t$detail, ""))) shiny::tags$li(t$detail),
      if (n) shiny::tags$li(sprintf("%d plate fit%s in the stored check; %d with a detected or indicated pattern or finding.", n, if (n == 1L) "" else "s", hit))),
    shiny::p(class = "text-muted", style = "margin:4px 0 0;",
      "Read from the stored check; nothing is calculated here. The group-level results are in the strip under the plot on Explore fits."))
}

# The body of the mode, from the stored check.
ov_view_stored <- function(sd, long_all, brief = list(), source = NULL, only_findings = FALSE,
                           keep_unassessed = FALSE, click_id = NULL) {
  if (is.null(sd)) return(shiny::div(class = "alert alert-warning", "The stored check could not be read."))
  if (is.null(sd$runs$current) || is.null(long_all))
    return(shiny::div(class = "alert alert-info", shiny::strong(sd$text$headline), " ", sd$text$detail))
  head <- ov_header_stored(sd, long_all)
  long <- ov_filter(long_all, source, only_findings)
  cols <- ov_columns(if (is.null(long)) long_all else long, brief, keep_unassessed)
  shiny::tagList(head,
    ov_source_summary(long_all, ov_columns(long_all, brief, keep_unassessed)),
    ov_legend(),
    if (is.null(long)) shiny::p(class = "text-muted", "No plate fit matches these filters.")
    else shiny::tagList(ov_grid(long, cols, click_id), ov_unassessed_note(long, brief), ov_column_key(cols)))
}

#' Same arguments as diagOverviewServer; reads the stored check when "Build overview" is pressed.
diagOverviewStoredServer <- function(id, pool, scope, reload_trigger = NULL, source_map = function() as.character,
                                     on_select = NULL, read_status = stored_diagnostics, read_overview = sd_fetch_overview,
                                     read_keys = sd_fetch_pattern_keys,
                                     cards = NULL, read_cards = sc_cards) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    state <- shiny::reactiveVal(NULL)    # list(sd, long)
    err <- shiny::reactiveVal(NULL)
    shiny::observeEvent(list(scope(), if (!is.null(reload_trigger)) reload_trigger()), { state(NULL); err(NULL) }, ignoreInit = TRUE)

    shiny::observeEvent(input$build, {
      s <- scope(); err(NULL)
      shiny::withProgress(message = "Reading the stored check...", value = 0.3, {
        res <- tryCatch({
          sd <- read_status(pool, s$project_id, s$study, s$experiment, with_rows = FALSE)
          long <- NULL
          if (!is.null(sd$runs$current)) {
            shiny::incProgress(0.3)
            keys <- tryCatch(read_keys(pool, sd$runs$current$rule_version), error = function(e) character(0))
            smap <- tryCatch(source_map(), error = function(e) as.character)
            long <- ov_long_stored(read_overview(pool, sd$runs$current$run_id), keys, smap)
          }
          list(sd = sd, long = long)
        }, error = function(e) e)
      })
      if (inherits(res, "error")) { state(NULL); err(conditionMessage(res)) } else state(res)
    })

    output$source_pick <- shiny::renderUI({
      st <- state(); l <- st$long; if (is.null(l)) return(NULL)
      src <- sort(unique(l$source)); if (length(src) < 2L) return(NULL)
      shiny::selectInput(ns("source"), "Source", choices = c("All sources" = "__all__", stats::setNames(src, src)))
    })

    output$view <- shiny::renderUI({
      if (!is.null(err())) return(shiny::div(class = "alert alert-danger", paste("The overview could not be read:", err())))
      st <- state()
      if (is.null(st)) return(shiny::div(class = "alert alert-info", "Press Build overview to read the stored check of this experiment."))
      ov_view_stored(st$sd, st$long,
                     ov_brief_from_cards(if (!is.null(cards)) cards() else tryCatch(read_cards(pool, st$sd$runs$current$rule_version), error = function(e) NULL)), source = input$source,
                     only_findings = isTRUE(input$only_findings), keep_unassessed = isTRUE(input$keep_unassessed), click_id = ns("cell"))
    })

    shiny::observeEvent(input$cell, {
      c <- input$cell
      if (!is.null(on_select) && !is.null(c$curve_id)) on_select(as.character(c$curve_id), as.character(c$method))
    })
    list(state = state)
  })
}
