# =============================================================================
# stored_strip.R  --  Explore fits > pattern card strip, from the stored check
#
# The strip under the curve plot (card_strip.R draws it) read from what the compute service
# stored: the pattern rows of the curve (calib_diag_pattern) and, once per fit group, the
# unit-level patterns (calib_diag_group.group_json$patterns). Nothing is calculated here.
# The result has the shape cs_view() returns, so cs_strip() draws it unchanged; `group`
# carries the fit group's own results for the banner.
#
# Each curve carries only its own verdict. A pattern that is judged on the whole fit unit
# (a unit-level result) is shown once, in the group banner, and is not copied onto curves.
# Pure functions first, then the small Shiny module. Needs card_strip.R and stored_diagnostics.R.
# =============================================================================

.ss_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a

# The key number of a pattern, as text: "<field> = <value>" from the evidence, the field
# named by the published key list, else the first single number of the evidence.
ss_key_text <- function(evidence, pattern, keys) {
  if (!length(evidence)) return("")
  key <- if (pattern %in% names(keys)) unname(keys[[pattern]]) else NA_character_
  if (is.na(key) || is.null(evidence[[key]])) {
    num <- names(evidence)[vapply(evidence, function(v) is.numeric(v) && length(v) == 1L, logical(1))]
    key <- if (length(num)) num[1] else NA_character_
  }
  if (is.na(key) || is.null(evidence[[key]])) return("")
  paste0(key, " = ", paste(unlist(evidence[[key]]), collapse = ","))
}

# The state of the cards for one plate fit, from stored rows.
#   sd    stored_diagnostics() result (status, runs, curve_status; rows not needed)
#   rows  sd_fetch_rows() result for this curve (pattern, group, curve frames)
#   keys  named character: pattern id -> key evidence field
# Returns the cs_view() shape plus `group` (list keyed by pattern id, or NULL) and `stored` (the status text).
ss_view <- function(sd, rows, curve_id, method, keys = character(0)) {
  mk <- function(status, message = "", ...) {
    out <- list(status = status, message = message, unit = NA_character_, cards = NULL,
                rule_version = NA_character_, rep = NULL, group = NULL, stored = if (is.null(sd)) NULL else sd$text)
    a <- list(...); for (k in names(a)) out[k] <- list(a[[k]])
    out
  }
  if (is.null(sd) || is.null(sd$runs$current))
    return(mk("no_report", if (!is.null(sd$text)) paste(sd$text$headline, "-", sd$text$detail)
                           else "No stored check of this experiment was found."))
  pr <- rows$pattern
  x <- if (is.null(pr) || !nrow(pr)) pr else
    pr[as.numeric(pr$curve_id) == as.numeric(curve_id) & pr$method == method, , drop = FALSE]
  if (is.null(x) || !nrow(x)) {
    cs <- sd$curve_status
    st <- if (is.null(cs) || !nrow(cs)) NA_character_ else
      cs$status[as.numeric(cs$curve_id) == as.numeric(curve_id) & cs$method == method][1]
    return(mk("no_curve", if (identical(st, "no_fit")) "This plate fit has no stored fit, so there is nothing to check."
                          else "The stored check has no result for this plate fit yet."))
  }
  x <- x[order(match(x$pattern, PATTERN_IDS)), , drop = FALSE]
  ev <- lapply(x$evidence_json, function(j)
    if (is.na(j)) list() else tryCatch({ e <- jsonlite::fromJSON(j, simplifyVector = FALSE); if (is.null(names(e))) list() else e },
                                       error = function(e) list()))
  cards <- data.frame(id = x$pattern, level = x$level, key = "", reason = .ss_or(x$reason, ""),
                      needs = ifelse(is.na(x$needs_missing), "", as.character(x$needs_missing)), stringsAsFactors = FALSE)
  cards$reason[is.na(cards$reason)] <- ""
  cards$key <- vapply(seq_len(nrow(cards)), function(i)
    if (cards$level[i] %in% c("detected", "indicated")) ss_key_text(ev[[i]], cards$id[i], keys) else "", character(1))
  cards$evidence <- ev
  cards <- cards[order(match(cards$level, c("detected", "indicated", "not_assessed", "not_detected")),
                       match(cards$id, PATTERN_IDS)), , drop = FALSE]
  rownames(cards) <- NULL
  g <- sd_group_of_curve(rows, curve_id, method)
  mk("ok", cards = cards, rule_version = .ss_or(sd$runs$current$rule_version, NA_character_), group = g$patterns,
     unit = NA_character_)
}

# The banner of the fit group: the unit-level patterns that were detected or indicated, once per group.
# `patterns` = group_json$patterns; `cards` = the card text (a list named by id) or NULL.
ss_group_banner <- function(patterns, cards = NULL) {
  if (!length(patterns)) return(NULL)
  lv <- vapply(patterns, function(p) as.character(.ss_or(p$level, "not_assessed")), character(1))
  hit <- names(patterns)[lv %in% c("detected", "indicated")]
  hit <- hit[order(match(hit, PATTERN_IDS))]
  if (!length(hit)) return(NULL)
  htmltools::tags$div(class = "cs-note cs-group",
    htmltools::tags$strong("Judged on the whole fit group"),
    htmltools::tags$span(class = "text-muted", " (all plates of this antigen, feature, source and method; shown once, not per curve)"),
    htmltools::tags$ul(lapply(hit, function(id) {
      p <- patterns[[id]]
      htmltools::tags$li(htmltools::tags$strong(id), " ", .ss_or(cards[[id]]$title, ""),
        " [", CS_SHORT_LEVEL[[lv[[id]]]], "]",
        if (nzchar(.ss_or(p$reason, ""))) paste0(": ", p$reason))
    })))
}

#' The strip, read from the stored check. Same arguments as cardStripServer plus the readers.
cardStripStoredServer <- function(id, pool, scope, curve_id, method, enabled = function() TRUE,
                                  calib_dirty = function() 0, read_status = stored_diagnostics,
                                  read_rows = sd_fetch_rows, read_keys = sd_fetch_pattern_keys,
                                  cards = NULL, read_cards = sc_cards,
                                  help_id = "compute.standard_curve.card_strip") {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    # the card text of the run's rule version (the stored library); `cards` overrides it
    card_defs <- function(rv = NULL) {
      if (!is.null(cards)) return(if (is.function(cards)) cards() else cards)
      if (is.null(rv)) NULL else tryCatch(read_cards(pool, rv), error = function(e) NULL)
    }

    # The state of the experiment's stored check: once per experiment and fit state, so choosing
    # another plate or method does not read it again.
    stat <- shiny::reactive({
      shiny::req(isTRUE(enabled()))
      s <- scope(); shiny::req(s$study, s$experiment)
      calib_dirty()
      sd <- tryCatch(read_status(pool, s$project_id, s$study, s$experiment, with_rows = FALSE), error = function(e) NULL)
      keys <- if (!is.null(sd$runs$current)) tryCatch(read_keys(pool, sd$runs$current$rule_version), error = function(e) character(0)) else character(0)
      list(sd = sd, keys = keys)
    })

    view <- shiny::reactive({
      st <- stat(); cid <- curve_id(); m <- method()
      shiny::req(cid, m)
      rows <- if (!is.null(st$sd$runs$current))
        tryCatch(read_rows(pool, st$sd$runs$current$run_id, curve_ids = as.numeric(cid)), error = function(e) NULL) else NULL
      if (is.null(st$sd))
        return(list(status = "no_report", message = "The stored check could not be read.", rep = NULL, group = NULL))
      ss_view(st$sd, rows, cid, m, st$keys)
    })

    output$strip <- shiny::renderUI({
      if (!isTRUE(enabled())) return(NULL)
      v <- view()
      defs <- card_defs(stat()$sd$runs$current$rule_version)
      note <- if (!is.null(v$stored) && !identical(v$stored$severity, "ok") && identical(v$status, "ok"))
        htmltools::tags$div(class = "cs-note text-muted", htmltools::tags$strong(v$stored$headline), ". ", v$stored$detail)
      htmltools::tagList(
        cs_strip(v, defs, ns, help_note = if (!is.null(help_id)) tryCatch(help_icon(help_id, ns), error = function(e) NULL)),
        note, ss_group_banner(v$group, defs))
    })

    shiny::observeEvent(input$full_card, {
      p <- input$full_card$id
      cd <- card_defs(stat()$sd$runs$current$rule_version)[[p]]
      if (is.null(cd)) return()
      tryCatch(shiny::showModal(shiny::modalDialog(title = sprintf("%s. %s", cd$id, cd$title),
        cs_full_card(cd, ns), easyClose = TRUE, size = "l", footer = shiny::modalButton("Close"))),
        error = function(e) NULL)
    })
    shiny::observeEvent(input$help_show, {
      hid <- input$help_show
      body <- help_modal_body(hid, ns)
      if (is.null(body)) return()
      shiny::showModal(shiny::modalDialog(title = help_modal_title(hid), body,
        easyClose = TRUE, size = "l", footer = shiny::modalButton("Close")))
    })
    list(view = view)
  })
}
