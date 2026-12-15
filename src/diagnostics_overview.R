# =============================================================================
# diagnostics_overview.R  --  Compare fits > "Diagnostics overview" mode
# -----------------------------------------------------------------------------
# One grid for a whole experiment: a row per plate fit, a column per pattern card
# (upper end P1-P9, lower end L2-L10) and per curve-quality check, the colour of a
# cell is the evidence level the pattern engine gave that plate. With more than one
# standard source, a summary per source sits above the grid.
#
# The functions here draw a long table (one row per plate fit and column); stored_overview.R builds that
# table from the stored check and runs the little Shiny module. No calculation, no database.
#
# Needs fit_diag_display.R (PATTERN_IDS).
# Levels: detected, indicated, not_detected, not_assessed. not_assessed is drawn
# hatched and is never presented as "fine".
# =============================================================================

OV_LEVELS <- c("detected", "indicated", "not_detected", "not_assessed")
OV_LEVEL_LABEL <- c(detected = "Detected", indicated = "Partly present (indicated)",
                    not_detected = "Not detected", not_assessed = "Not assessed (data missing)")
OV_LEVEL_COLOUR <- c(detected = "#b2182b", indicated = "#f4a582",
                     not_detected = "#d6e6d8", not_assessed = "#bdbdbd")
OV_LEVEL_GLYPH <- c(detected = "D", indicated = "I", not_detected = "", not_assessed = "?")
OV_GROUP_LABEL <- c(upper = "Upper end of the curve", lower = "Lower end of the curve",
                    quality = "Curve quality (fit checks)")

.ov_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a


# ---- columns -----------------------------------------------------------------
# One row per column of the grid, in card order (upper P1-P9, lower L2-L10, then the
# quality checks in order of appearance). title and in_brief come from the cards
# (rep$patterns$brief); a quality check's title is its short message. `all_na` is
# TRUE when no plate could be assessed; such columns are dropped unless
# keep_unassessed (they are then listed by ov_unassessed_note).
ov_columns <- function(long, brief = list(), keep_unassessed = FALSE) {
  if (is.null(long) || !nrow(long)) return(NULL)
  ids <- unique(long$col_id)
  ord <- c(PATTERN_IDS[PATTERN_IDS %in% ids], setdiff(ids, PATTERN_IDS))
  cols <- do.call(rbind, lapply(ord, function(id) {
    x <- long[long$col_id == id, , drop = FALSE]
    b <- brief[[id]]
    title <- if (!is.null(b$title)) b$title else if (id %in% PATTERN_IDS) id else .fd_short_msg(id, x$reason[1])
    data.frame(col_id = id, group = x$group[1], title = as.character(title),
               in_brief = as.character(.ov_or(b$in_brief, "")),
               all_na = all(x$level == "not_assessed"),
               reason = as.character(.ov_or(x$reason[x$level == "not_assessed"], "")[1]),
               needs = as.character(.ov_or(x$needs[nzchar(x$needs)], "")[1]), stringsAsFactors = FALSE)
  }))
  if (!keep_unassessed) cols <- cols[!cols$all_na, , drop = FALSE]
  rownames(cols) <- NULL
  cols
}

# A sentence naming the pattern columns that could not be assessed for any plate.
ov_unassessed_note <- function(long, brief = list()) {
  all_cols <- ov_columns(long, brief, keep_unassessed = TRUE)
  if (is.null(all_cols)) return(NULL)
  na <- all_cols[all_cols$all_na, , drop = FALSE]
  if (!nrow(na)) return(NULL)
  items <- sprintf("%s %s%s", na$col_id, na$title,
                   ifelse(nzchar(na$needs), sprintf(" (needs: %s)", na$needs),
                          ifelse(nzchar(na$reason), sprintf(" (%s)", na$reason), "")))
  shiny::tags$p(class = "text-muted ov-unassessed",
    shiny::strong("Not assessed for any plate in view, so not shown in the grid: "),
    paste(items, collapse = "; "),
    ". A missing column is not a clean result; the check could not be run with the data that are loaded.")
}

# ---- hover text ----------------------------------------------------------------
.ov_tip <- function(row, col) {
  paste(c(sprintf("%s: %s", col$col_id, col$title),
          sprintf("Plate: %s", row$row_label),
          sprintf("Result: %s", OV_LEVEL_LABEL[[row$level]]),
          if (nzchar(row$key)) sprintf("Key number: %s", row$key),
          if (nzchar(row$reason)) sprintf("Why: %s", row$reason),
          if (nzchar(col$in_brief)) sprintf("In brief: %s", col$in_brief),
          if (identical(row$level, "not_assessed") && nzchar(row$needs)) sprintf("Needs: %s", row$needs)),
        collapse = "\n")
}

# ---- the legend --------------------------------------------------------------
ov_legend <- function() {
  shiny::div(class = "ov-legend",
    lapply(OV_LEVELS, function(l) shiny::span(class = "ov-key",
      shiny::span(class = paste("ov-swatch", paste0("ov-", gsub("_", "-", l)))), OV_LEVEL_LABEL[[l]])))
}

# ---- the grid ----------------------------------------------------------------
# `long` from ov_long (optionally filtered), `cols` from ov_columns. When `click_id`
# is given (the namespaced Shiny input name), a click on a cell reports the plate
# fit as list(curve_id, method, nonce); without it the cells are plain.
ov_grid <- function(long, cols, click_id = NULL) {
  if (is.null(long) || is.null(cols) || !nrow(cols))
    return(shiny::div(class = "alert alert-info", "There is nothing to show: no pattern could be assessed for these plates."))
  rows <- unique(long[order(long$source, long$antigen, long$feature, long$plate, long$method),
                      c("row_key", "row_label", "source", "unit", "curve_id", "method", "plate")])
  multi <- length(unique(rows$source)) > 1L
  lv <- split(long, long$row_key)
  grp_runs <- rle(cols$group)
  head1 <- shiny::tags$tr(
    shiny::tags$th(class = "ov-rowhead", rowspan = 2L, "Plate fit"),
    if (multi) shiny::tags$th(rowspan = 2L, "Source"),
    mapply(function(g, n) shiny::tags$th(class = "ov-grouphead", colspan = n, OV_GROUP_LABEL[[g]]),
           grp_runs$values, grp_runs$lengths, SIMPLIFY = FALSE, USE.NAMES = FALSE))
  head2 <- shiny::tags$tr(lapply(seq_len(nrow(cols)), function(j) shiny::tags$th(class = "ov-colhead",
    title = paste0(cols$col_id[j], ": ", cols$title[j]),
    if (cols$group[j] == "quality") .fd_short_label(cols$col_id[j]) else cols$col_id[j])))
  body <- lapply(seq_len(nrow(rows)), function(i) {
    r <- rows[i, ]
    x <- lv[[r$row_key]]
    cells <- lapply(seq_len(nrow(cols)), function(j) {
      cx <- x[x$col_id == cols$col_id[j], , drop = FALSE]
      if (!nrow(cx)) cx <- data.frame(row_label = r$row_label, level = "not_assessed", key = "",
                                      reason = "No result for this plate.", needs = "", stringsAsFactors = FALSE)
      cx <- cx[1, , drop = FALSE]
      attrs <- list(class = paste("ov-cell", paste0("ov-", gsub("_", "-", cx$level))),
                    title = .ov_tip(cx, cols[j, ]),
                    `data-level` = cx$level, `data-col` = cols$col_id[j])
      if (!is.null(click_id)) {
        attrs$class <- paste(attrs$class, "ov-click")
        attrs$onclick <- sprintf("Shiny.setInputValue('%s', {curve_id: '%s', method: '%s', nonce: Math.random()}, {priority: 'event'});",
                                 click_id, gsub("'", "", r$curve_id), gsub("'", "", r$method))
      }
      do.call(shiny::tags$td, c(attrs, list(OV_LEVEL_GLYPH[[cx$level]])))
    })
    shiny::tags$tr(shiny::tags$th(class = "ov-rowlabel", scope = "row", r$row_label),
                   if (multi) shiny::tags$td(r$source), cells)
  })
  shiny::tagList(ov_style(),
    shiny::div(class = "ov-wrap", shiny::tags$table(class = "ov-grid",
      shiny::tags$thead(head1, head2), shiny::tags$tbody(body))))
}

# Short header text for a quality column (the id, cut at 12 characters).
.fd_short_label <- function(id) if (nchar(id) > 12L) paste0(substr(id, 1L, 11L), "...") else id

# The legend of column names: id and title of each column shown, once (titles from the cards).
ov_column_key <- function(cols) {
  if (is.null(cols) || !nrow(cols)) return(NULL)
  shiny::tags$details(class = "ov-colkey", shiny::tags$summary("What each column means"),
    shiny::tags$ul(lapply(seq_len(nrow(cols)), function(j) shiny::tags$li(
      shiny::strong(cols$col_id[j]), " ", cols$title[j],
      if (nzchar(cols$in_brief[j])) shiny::tags$span(class = "text-muted", " - ", cols$in_brief[j])))))
}

# ---- across sources ------------------------------------------------------------
# One row per source x column: plates, and how many plates were detected, indicated,
# not detected and not assessed.
ov_source_counts <- function(long) {
  if (is.null(long) || !nrow(long)) return(NULL)
  keys <- unique(long[c("source", "col_id", "group")])
  do.call(rbind, lapply(seq_len(nrow(keys)), function(i) {
    x <- long[long$source == keys$source[i] & long$col_id == keys$col_id[i], , drop = FALSE]
    n <- function(l) sum(x$level == l)
    data.frame(source = keys$source[i], col_id = keys$col_id[i], group = keys$group[i], plates = nrow(x),
               detected = n("detected"), indicated = n("indicated"),
               not_detected = n("not_detected"), not_assessed = n("not_assessed"), stringsAsFactors = FALSE)
  }))
}

# Worst level of a count row (detected > indicated > not_assessed only if nothing was assessed > not_detected).
.ov_worst <- function(cn) {
  ifelse(cn$detected > 0, "detected", ifelse(cn$indicated > 0, "indicated",
    ifelse(cn$not_detected > 0, "not_detected", "not_assessed")))
}

# Side-by-side summary: one block per source (its plates and the patterns it fired),
# then a table of counts, row per source, column per pattern (detected + indicated of
# plates; hatched where nothing could be assessed). NULL for fewer than two sources.
ov_source_summary <- function(long, cols) {
  cn <- ov_source_counts(long)
  if (is.null(cn) || length(unique(cn$source)) < 2L || is.null(cols) || !nrow(cols)) return(NULL)
  cn <- cn[cn$col_id %in% cols$col_id, , drop = FALSE]
  srcs <- sort(unique(cn$source))
  blocks <- lapply(srcs, function(s) {
    x <- cn[cn$source == s, , drop = FALSE]
    fired <- x[x$detected + x$indicated > 0, , drop = FALSE]
    fired <- fired[order(match(fired$col_id, cols$col_id)), , drop = FALSE]
    shiny::div(class = "ov-block",
      shiny::strong(s), shiny::span(class = "text-muted", sprintf(" - %d plate fit%s", max(x$plates), if (max(x$plates) == 1) "" else "s")),
      if (nrow(fired)) shiny::tags$ul(lapply(seq_len(nrow(fired)), function(i) shiny::tags$li(
        shiny::span(class = paste("ov-swatch", paste0("ov-", gsub("_", "-", .ov_worst(fired[i, ])))), ""),
        sprintf(" %s: %d of %d plate fits", fired$col_id[i], fired$detected[i] + fired$indicated[i], fired$plates[i]))))
      else shiny::p(class = "text-muted", "No pattern detected or indicated among the checks that could be assessed."))
  })
  head <- shiny::tags$tr(shiny::tags$th("Source"), shiny::tags$th("Plate fits"),
                         lapply(cols$col_id, function(id) shiny::tags$th(class = "ov-colhead", id)))
  body <- lapply(srcs, function(s) {
    x <- cn[cn$source == s, , drop = FALSE]
    cells <- lapply(cols$col_id, function(id) {
      r <- x[x$col_id == id, , drop = FALSE]
      if (!nrow(r)) return(shiny::tags$td(class = "ov-cell ov-not-assessed", title = "No result for this source.", "?"))
      lvl <- .ov_worst(r)
      shiny::tags$td(class = paste("ov-cell", paste0("ov-", gsub("_", "-", lvl))), `data-level` = lvl,
        title = sprintf("%s, source %s: %d detected, %d indicated, %d not detected, %d not assessed (of %d plate fits)",
                        id, s, r$detected, r$indicated, r$not_detected, r$not_assessed, r$plates),
        if (lvl == "not_assessed") "?" else if (r$detected + r$indicated > 0) r$detected + r$indicated else "")
    })
    shiny::tags$tr(shiny::tags$th(class = "ov-rowlabel", s), shiny::tags$td(max(x$plates)), cells)
  })
  shiny::tagList(ov_style(),
    shiny::h5("Across sources"),
    shiny::div(class = "ov-blocks", blocks),
    shiny::div(class = "ov-wrap", shiny::tags$table(class = "ov-grid ov-counts",
      shiny::tags$thead(head), shiny::tags$tbody(body))),
    shiny::p(class = "text-muted",
      "Each cell counts the plate fits of that source on which the pattern was detected or indicated."))
}


# ---- filters -------------------------------------------------------------------
ov_filter <- function(long, source = NULL, only_findings = FALSE) {
  if (is.null(long)) return(NULL)
  if (!is.null(source) && nzchar(source) && !identical(source, "__all__")) long <- long[long$source == source, , drop = FALSE]
  if (only_findings && nrow(long)) {
    hit <- unique(long$row_key[long$level %in% c("detected", "indicated")])
    long <- long[long$row_key %in% hit, , drop = FALSE]
  }
  if (!nrow(long)) NULL else long
}


# ---- style (scoped to the overview classes) -----------------------------------------
ov_style <- function() shiny::tags$style(shiny::HTML("
.ov-wrap{max-height:560px;overflow:auto;border:1px solid #ddd;margin:8px 0}
.ov-grid{border-collapse:collapse;font-size:12px}
.ov-grid th,.ov-grid td{border:1px solid #fff;padding:2px 4px;text-align:center}
.ov-grid thead th{position:sticky;top:0;background:#f5f5f5;z-index:1}
.ov-rowlabel,.ov-rowhead{text-align:left!important;white-space:nowrap;background:#f5f5f5}
.ov-cell{min-width:26px;height:22px;font-weight:600}
.ov-click{cursor:pointer}
.ov-detected{background:#b2182b;color:#fff}
.ov-indicated{background:#f4a582}
.ov-not-detected{background:#d6e6d8}
.ov-not-assessed{background:repeating-linear-gradient(45deg,#bdbdbd,#bdbdbd 3px,#ececec 3px,#ececec 6px);color:#444}
.ov-legend{margin:6px 0}.ov-key{margin-right:14px;white-space:nowrap}
.ov-swatch{display:inline-block;width:14px;height:14px;vertical-align:middle;margin-right:4px;border:1px solid #999}
.ov-blocks{display:flex;flex-wrap:wrap;gap:12px;margin:6px 0}
.ov-block{border:1px solid #ddd;padding:6px 10px;min-width:220px;flex:1}
.ov-block ul{list-style:none;padding-left:0;margin:4px 0 0}
"))

# =============================================================================
# Shiny module: build on demand (the report reads many result tables), then render.
# =============================================================================
diagOverviewUI <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::div(class = "help-block", style = "margin:8px 0;",
      shiny::strong("Upper end, lower end and curve quality for every plate fit."),
      help_icon("data.results.diagnostics_overview", function(x) x),
      " Each row is a plate fit and each column a named pattern (P1 to P9 at the upper end of the curve, ",
      "L2 to L10 at the lower end) or a check of the fit itself. Hatched grey means the check could not be run."),
    shiny::fluidRow(
      shiny::column(3, shiny::actionButton(ns("build"), "Build overview", icon = shiny::icon("table-cells"),
                                           class = "btn-primary")),
      shiny::column(3, shiny::uiOutput(ns("source_pick"))),
      shiny::column(3, shiny::checkboxInput(ns("only_findings"), "Only plate fits with a finding", FALSE)),
      shiny::column(3, shiny::checkboxInput(ns("keep_unassessed"), "Keep columns that could not be assessed", FALSE))),
    shiny::uiOutput(ns("view")))
}

