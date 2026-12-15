# =============================================================================
# fit_diagnostics_module.R  --  Data > Results > Fit diagnostics
#
# One button builds the diagnostics report for the selected experiment (see
# fit_diagnostics_report.R), shows the verdict in plain language, previews the
# full text and offers it as Markdown (three layers) / JSON / an LLM export (the
# same report plus the full text of the pattern cards that fired).
# Built on demand rather than on tab open: it reads seven result tables.
# =============================================================================

fitDiagnosticsUI <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::div(class = "help-block", style = "margin:8px 0;",
      shiny::strong("Why a fit looks odd, in one place."),
      help_icon("data.results.fit_diagnostics", function(x) x),
      " Gathers the sampler statistics, population parameters, per-plate curve parameters, ",
      "quantification gates and LOO results for the selected experiment, assesses them, ",
      "and suggests what to do. The download is written so it can be pasted straight into an LLM."),
    if (exists("storedStatusUI", mode = "function")) storedStatusUI(ns("stored")),
    shiny::actionButton(ns("build"), "Build diagnostics report", icon = shiny::icon("stethoscope"),
                        class = "btn-primary"),
    shiny::uiOutput(ns("verdict")),
    shiny::uiOutput(ns("weak_standard")),
    shiny::uiOutput(ns("pattern_help")),
    shiny::uiOutput(ns("actions")),
    shiny::uiOutput(ns("preview_ui")))
}

#' @param scope  reactive -> list(study, experiment, project_id)
#' @param fetch  function(pool, project, study, experiment) -> list of frames
#'               (injectable for tests)
#' @param build_report  NULL (the report is calculated from the result tables: fetch + fit_diag_build) or
#'               function(pool, scope) -> report object, read from the stored check (stored_report.R sr_build)
fitDiagnosticsServer <- function(id, scope, pool, reload_trigger = NULL,
                                 fetch = fit_diag_fetch, api = NULL, build_report = NULL) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns

    # The stored status line and Recompute (stored_status_module.R); needs the compute client.
    if (exists("storedStatusServer", mode = "function"))
      storedStatusServer("stored", scope = scope, pool = pool, api = api, reload_trigger = reload_trigger)

    rpt <- shiny::reactiveVal(NULL)
    # A new experiment or a reload makes the previous report stale: clear it.
    shiny::observeEvent(list(scope(), if (!is.null(reload_trigger)) reload_trigger()), rpt(NULL),
                        ignoreInit = TRUE)

    shiny::observeEvent(input$build, {
      s <- scope()
      shiny::withProgress(message = if (is.null(build_report)) "Collecting fit diagnostics..." else "Reading the stored check...", value = 0.3, {
        res <- tryCatch({
          if (!is.null(build_report)) {
            build_report(pool, s)
          } else {
            d <- fetch(pool, s$project_id, s$study, s$experiment)
            shiny::incProgress(0.4)
            fit_diag_build(d, list(project_id = s$project_id, study = s$study, experiment = s$experiment),
                           patterns = pattern_cards_enabled())
          }
        }, error = function(e) e)
      })
      if (inherits(res, "error"))
        shiny::showNotification(paste("Diagnostics failed:", conditionMessage(res)), type = "error")
      else rpt(res)
    })

    text <- shiny::reactive({ r <- rpt(); if (is.null(r)) NULL else fit_diag_report_text(r) })

    output$verdict <- shiny::renderUI({
      r <- rpt(); if (is.null(r)) return(NULL)
      if (!length(r$units))
        return(shiny::div(class = "alert alert-info", "No fitted curves were found for this experiment."))
      n <- fit_diag_notice(r)
      if (is.null(n))
        return(shiny::div(class = "alert alert-success",
          shiny::icon("check"), " No problems detected in the stored fit diagnostics."))
      # n$text is the short notice (pattern counts, or at most three short messages);
      # the report's layer 2 lists the patterns and layer 3 the detail.
      shiny::div(class = if (identical(n$severity, "error")) "alert alert-danger" else "alert alert-warning",
        shiny::strong(if (identical(n$severity, "error")) "Problems found" else "Check these fits"),
        shiny::tags$ul(lapply(n$text, shiny::tags$li)))
    })

    # Weak standard: what was found, in plain words, with the way to the full
    # note (why it happens, what to do, literature). The help link fires the
    # app-level help_show input like every help_icon() in the Data tab.
    output$weak_standard <- shiny::renderUI({
      r <- rpt(); if (is.null(r)) return(NULL)
      fit_diag_weak_standard_panel(r$weak_standard)
    })

    # Help topics of the patterns that fired (generated from the cards); nothing when there
    # is none or the topics are not in the help registry.
    output$pattern_help <- shiny::renderUI({
      r <- rpt(); if (is.null(r)) return(NULL)
      fit_diag_pattern_help_links(tryCatch(.fd_fired(r), error = function(e) character(0)))
    })

    output$actions <- shiny::renderUI({
      if (is.null(rpt())) return(NULL)
      shiny::div(style = "margin:6px 0;",
        shiny::downloadButton(ns("dl_md"), "Report (.md)", class = "btn-xs"),
        shiny::downloadButton(ns("dl_json"), "Report (.json)", class = "btn-xs"),
        shiny::downloadButton(ns("dl_llm"), "LLM export (.md)", class = "btn-xs"),
        shiny::checkboxInput(ns("include_cards"), "Include full pattern cards", value = TRUE),
        shiny::tags$button(type = "button", class = "btn btn-default btn-xs",
          onclick = sprintf("navigator.clipboard.writeText(document.getElementById('%s').innerText)", ns("preview")),
          shiny::icon("copy"), " Copy text"))
    })

    output$preview_ui <- shiny::renderUI({
      if (is.null(text())) return(NULL)
      shiny::tags$pre(id = ns("preview"),
        style = "max-height:480px; overflow:auto; white-space:pre-wrap; font-size:11px;", text())
    })

    fname <- function(ext) {
      s <- scope()
      sprintf("fit_diagnostics_%s_%s_%s.%s", gsub("[^A-Za-z0-9]+", "_", s$study),
              gsub("[^A-Za-z0-9]+", "_", s$experiment), format(Sys.Date(), "%Y%m%d"), ext)
    }
    output$dl_md   <- shiny::downloadHandler(filename = function() fname("md"),
      content = function(file) writeLines(text(), file, useBytes = TRUE))
    # LLM export: the report with the full text of the cards that fired. The checkbox
    # (default on) leaves the cards out; the export is self-contained either way.
    output$dl_llm <- shiny::downloadHandler(filename = function() fname("llm.md"),
      content = function(file) {
        cards <- if (isFALSE(input$include_cards)) NULL else tryCatch(pattern_cards(), error = function(e) NULL)
        writeLines(fit_diag_report_llm(rpt(), cards = cards), file, useBytes = TRUE)
      })
    output$dl_json <- shiny::downloadHandler(filename = function() fname("json"),
      content = function(file) writeLines(as.character(fit_diag_report_json(rpt())), file, useBytes = TRUE))

    list(report = rpt)
  })
}


# The Weak standard panel of the Fit diagnostics tab, or NULL when every
# standard is fine (or nothing was measured). `ws` = rep$weak_standard.
fit_diag_weak_standard_panel <- function(ws) {
  if (!is.data.frame(ws) || !nrow(ws)) return(NULL)
  weak_v <- c("very weak standard", "weak standard", "weak on some plates")
  bad <- ws[!ws$verdict %in% c("ok", "not judged"), , drop = FALSE]
  if (!nrow(bad)) return(NULL)
  n_weak <- sum(bad$verdict %in% weak_v)
  # rows in the order of the verdict list (very weak first)
  ord <- if (exists("FD_WEAK_VERDICTS")) match(bad$verdict, FD_WEAK_VERDICTS) else !bad$verdict %in% weak_v
  bad <- bad[order(ord), , drop = FALSE]
  col <- function(nm, i) if (nm %in% names(bad)) bad[[nm]][i] else NA
  affected <- function(i) .fd_or_na(col("weak", i), 0) + .fd_or_na(col("samples_above", i), .fd_or_na(col("assay_ceiling", i), 0))
  open_note <- "Shiny.setInputValue('help_show', 'data.results.weak_standard', {priority:'event'}); return false;"
  cell <- function(x) shiny::tags$td(if (length(x) != 1L || is.na(x)) "" else as.character(x))
  plat <- function(x) if (is.na(x)) NA else switch(x, bead_array = "bead array", x)
  rows <- lapply(seq_len(nrow(bad)), function(i) shiny::tags$tr(
    cell(bad$feature[i]), cell(bad$antigen[i]), cell(col("source", i)), cell(plat(col("platform", i))),
    shiny::tags$td(shiny::strong(bad$verdict[i])),
    cell(sprintf("%d of %d", as.integer(affected(i)), as.integer(bad$plates[i]))),
    cell(bad$median_signal_to_blank[i]), cell(bad$median_pct_samples_above_top[i]),
    cell(bad$median_plate_reads_x_higher[i])))
  shiny::div(class = if (n_weak) "alert alert-warning" else "alert alert-info", style = "margin-top:8px;",
    shiny::strong(if (n_weak) sprintf("Weak standard for %d antigen/feature/standard combination(s)", n_weak)
                  else "Samples above the standard"),
    help_icon("data.results.weak_standard", function(x) x),
    shiny::p(style = "margin:6px 0;",
      "A standard curve can only turn a signal into a concentration within the signal range the standard itself produces. ",
      if (n_weak) paste0("Here the standard reads too little above the blank (bead arrays: very weak below 5x, weak below 10x; ",
                         "ELISA: below 3x and 5x), or many samples read above it while the plate reads 10x or more higher. ",
                         "Samples above the standard get only a lower bound, and values inside its range are relative to this standard. ",
                         "Refitting or changing models cannot fix this; the remedy is a stronger standard, a higher sample dilution, ",
                         "or analysing these features as signal or relative values. ")
      else "",
      "Where samples are simply above a good standard (or, on ELISA plates, at the assay's ceiling), dilute them further; ",
      "with 30% or more of the samples above, the curves break down."),
    shiny::tags$table(class = "table table-condensed", style = "background:transparent; margin-bottom:6px;",
      shiny::tags$thead(shiny::tags$tr(lapply(c("Feature", "Antigen", "Standard", "Platform", "Verdict", "Plates affected",
        "Top standard / blank (median)", "% samples above top standard (median)", "Plate reads x higher (median)"),
        shiny::tags$th))),
      shiny::tags$tbody(rows)),
    shiny::tags$a(href = "#", onclick = open_note,
      "Why this happens, what to do, and the literature \u2192"))
}

# Links to the help topics (patterns.<id>) of the given pattern ids, opened by the app-level
# help_show input like every help_icon(). NULL when no id has a topic in the help registry.
fit_diag_pattern_help_links <- function(ids, help = NULL) {
  ids <- as.character(ids)
  if (!length(ids) || !exists("help_entry_for_id", mode = "function")) return(NULL)
  links <- lapply(ids, function(p) {
    e <- tryCatch(help_entry_for_id(paste0("patterns.", p), help), error = function(e) NULL)
    if (is.null(e)) return(NULL)
    shiny::tags$li(shiny::tags$a(href = "#", class = "fd-pattern-help",
      onclick = sprintf("Shiny.setInputValue('help_show', 'patterns.%s', {priority:'event'}); return false;", p),
      paste0(p, ". ", e$title)))
  })
  links <- Filter(Negate(is.null), links)
  if (!length(links)) return(NULL)
  shiny::div(style = "margin:6px 0;", shiny::strong("Help topics for the patterns found"),
    shiny::tags$ul(links))
}

# NA/NULL-safe default for the panel's counts.
.fd_or_na <- function(x, default) if (is.null(x) || length(x) != 1L || is.na(x)) default else x
