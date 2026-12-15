# =============================================================================
# card_strip.R  --  Explore fits > "Pattern cards for this curve" strip
# -----------------------------------------------------------------------------
# A compact strip under the curve plot that lists the pattern cards (P1-P9 at the
# upper end of the curve, L2-L10 at the lower end) that fired for the plate fit on
# screen. Detected and indicated cards are chips that open to the card's "In brief"
# line, the numbers the engine found for this curve, what to check first, the
# evidence labels and the limits. Cards that could not be assessed are summarised in
# one line (never as "fine"); cards that were checked and not found are only a
# collapsed count.
#
# The functions here draw the state that stored_strip.R builds from the stored check (ss_view); they need
# no Shiny session and no database. Titles, "In brief" lines, first checks, evidence labels
# and notes are read from the stored card library (stored_cards.R); nothing is retyped here.
# Levels and colours come from diagnostics_overview.R (OV_LEVEL_*).
#
# Needs: fit_diag_display.R, fit_diagnostics_report.R, diagnostics_overview.R.
# The cards themselves are not help topics, so "Full card text" opens a window built
# from the same card text that the Fit diagnostics report prints (.fd_card_md); the references
# link to help topics where a card names one that exists. The help topic copied from
# each card (patterns.<id>, read from the stored library when opened) is offered as a second link, "Help topic",
# when it is in the help registry.
# =============================================================================

CS_LABEL_ORDER <- c("shown", "supported", "hypothesis", "convention")
CS_SHORT_LEVEL <- c(detected = "Detected", indicated = "Indicated",
                    not_detected = "Not detected", not_assessed = "Not assessed")

.cs_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a
.cs_one <- function(x) paste(as.character(unlist(x)), collapse = " ")
.cs_cap <- function(x) paste0(toupper(substring(x, 1, 1)), substring(x, 2))

# Plain text with the **bold** marks of the card text turned into <strong>.
.cs_md <- function(txt) {
  h <- htmltools::htmlEscape(.cs_one(txt))
  htmltools::HTML(gsub("\\*\\*(.+?)\\*\\*", "<strong>\\1</strong>", h, perl = TRUE))
}

# "levels_affected = 2" -> "levels affected = 2"
cs_pretty_key <- function(key) gsub("_", " ", key, fixed = TRUE)


# ---- card text (from the stored library) -----------------------------------------------------------
# The evidence labels of a card: those of its mechanisms, in the order Shown, Supported,
# Hypothesis, Convention (others as the card words them, after those), plus Convention when
# the card has detector thresholds (the cut-offs of the detectors are Conventions).
cs_card_labels <- function(cd) {
  lab <- unlist(lapply(cd$rows$mechanisms, function(m) as.character(unlist(m$labels))))
  if (length(cd$detector$thresholds)) lab <- c(lab, "Convention")
  lab <- unique(lab[nzchar(lab)])
  key <- tolower(lab)
  lab <- lab[order(match(key, CS_LABEL_ORDER, nomatch = length(CS_LABEL_ORDER) + 1L), seq_along(lab))]
  vapply(lab, .cs_cap, character(1), USE.NAMES = FALSE)
}

# One line per mechanism: the name (the text before the bold label) and its labels.
cs_mechanisms <- function(cd) {
  lapply(cd$rows$mechanisms, function(m) {
    t <- .cs_one(m$text)
    nm <- if (grepl(": **", t, fixed = TRUE)) sub(": \\*\\*.*$", "", t)
          else if (grepl(": ", substr(t, 1, 150), fixed = TRUE)) sub(": .*$", "", t)
          else paste0(gsub("**", "", substr(t, 1, 110), fixed = TRUE), "...")
    list(name = nm, labels = vapply(as.character(unlist(m$labels)), .cs_cap, character(1), USE.NAMES = FALSE))
  })
}

.cs_label_badges <- function(labels)
  lapply(labels, function(l) htmltools::tags$span(class = paste("cs-lab", paste0("cs-lab-", gsub("[^a-z]+", "-", tolower(l)))), l))

# ---- the strip -----------------------------------------------------------------------------
.cs_evidence_table <- function(ev) {
  if (!length(ev)) return(NULL)
  htmltools::tags$table(class = "cs-ev",
    htmltools::tags$tbody(lapply(names(ev), function(k)
      htmltools::tags$tr(htmltools::tags$th(cs_pretty_key(k)),
                         htmltools::tags$td(paste(unlist(ev[[k]]), collapse = ", "))))))
}

.cs_full_link <- function(id, ns) htmltools::tags$a(href = "#", class = "cs-full",
  onclick = sprintf("Shiny.setInputValue('%s', {id: '%s', nonce: Math.random()}, {priority:'event'}); return false;",
                    ns("full_card"), id), "Full card text")

# The link to the card's help topic (patterns.<id>, read from the stored library when it is opened). Shown when the
# topic reader is set (the card itself came from the same library); without it, only when the registry holds the
# topic. NULL otherwise: the strip is then unchanged.
.cs_topic_link <- function(id, ns) {
  hid <- paste0("patterns.", id)
  ok <- is.function(getOption("ispi.help_topic_reader")) ||
    (exists("help_entry_for_id", mode = "function") &&
       !is.null(tryCatch(help_entry_for_id(hid), error = function(e) NULL)))
  if (!ok) return(NULL)
  htmltools::tagList(" ", htmltools::tags$a(href = "#", class = "cs-topic",
    onclick = sprintf("Shiny.setInputValue('%s', '%s', {priority:'event'}); return false;", ns("help_show"), hid),
    "Help topic"))
}

# One chip: a details element whose summary is the chip and whose body is the card for this curve.
cs_chip <- function(row, cd, ns = identity) {
  lvl <- row$level; id <- row$id
  title <- .cs_or(cd$title, id)
  head <- htmltools::tags$summary(class = paste("cs-chip", paste0("cs-", gsub("_", "-", lvl))),
    title = paste0(OV_LEVEL_LABEL[[lvl]], ". Select to read the card for this curve."),
    htmltools::tags$span(class = "cs-id", id),
    htmltools::tags$span(class = "cs-title", title),
    htmltools::tags$span(class = "cs-level", paste0("[", OV_LEVEL_GLYPH[[lvl]], "] ", CS_SHORT_LEVEL[[lvl]])),
    if (nzchar(.cs_or(row$key, ""))) htmltools::tags$span(class = "cs-key", cs_pretty_key(row$key)))
  brief <- .cs_or(cd$rows$in_brief, "")
  checks <- if (length(cd$first_checks)) cd$first_checks else cd$rows$distinguish
  mech <- cs_mechanisms(cd)
  body <- htmltools::tags$div(class = "cs-body",
    if (nzchar(.cs_one(brief))) htmltools::tags$p(htmltools::tags$strong("In brief. "), .cs_md(brief)),
    htmltools::tags$p(htmltools::tags$strong("What the data show for this curve. "),
      paste0(OV_LEVEL_LABEL[[lvl]], if (nzchar(.cs_or(row$reason, ""))) paste0(": ", row$reason) else "."),
      .cs_evidence_table(row$evidence[[1]])),
    if (length(checks)) htmltools::tags$div(htmltools::tags$strong("What to check first"),
      htmltools::tags$ul(lapply(checks, function(x) htmltools::tags$li(.cs_md(x))))),
    htmltools::tags$div(htmltools::tags$strong("Evidence labels of this card. "),
      .cs_label_badges(cs_card_labels(cd)),
      if (length(mech)) htmltools::tags$ul(class = "cs-mech", lapply(mech, function(m)
        htmltools::tags$li(m$name, " ", .cs_label_badges(m$labels))))),
    if (identical(cd$detector$distinguishable_from_data, FALSE) || nzchar(.cs_one(cd$detector$not_assessed_note)))
      htmltools::tags$p(class = "cs-limit", htmltools::tags$strong("What cannot be told from the stored data. "),
        if (identical(cd$detector$distinguishable_from_data, FALSE))
          "The likely causes of this pattern cannot be told apart from the stored data. ",
        .cs_md(.cs_or(cd$detector$not_assessed_note, ""))),
    htmltools::tags$p(.cs_full_link(id, ns), .cs_topic_link(id, ns)))
  htmltools::tags$details(class = "cs-card", head, body)
}

# The line for the cards that could not be assessed, expandable to the list.
cs_unassessed <- function(rows, cards) {
  if (!nrow(rows)) return(NULL)
  hum <- function(x) gsub("_", " ", x, fixed = TRUE)
  needs <- unique(hum(unlist(strsplit(rows$needs[nzchar(rows$needs)], ", ", fixed = TRUE))))
  why <- if (length(needs)) sprintf("the data they need are missing (%s)", paste(needs, collapse = ", "))
         else {
           r <- unique(rows$reason[nzchar(rows$reason)])
           if (length(r) == 1L) sub("\\.$", "", paste0(tolower(substr(r, 1, 1)), substring(r, 2)))
           else "the stored data do not allow it, or the check needs the bench (reasons below)"
         }
  htmltools::tags$details(class = "cs-na",
    htmltools::tags$summary(class = "cs-na-line",
      htmltools::tags$span(class = "cs-level-na", "[?]"),
      sprintf(" %d pattern%s could not be assessed: %s. This is not a clean result.",
              nrow(rows), if (nrow(rows) == 1L) "" else "s", why)),
    htmltools::tags$ul(lapply(seq_len(nrow(rows)), function(i) {
      cd <- cards[[rows$id[i]]]
      htmltools::tags$li(htmltools::tags$strong(rows$id[i]), " ", .cs_or(cd$title, ""), ". ",
        .cs_or(rows$reason[i], ""),
        if (nzchar(rows$needs[i])) paste0(" Needs: ", hum(rows$needs[i]), "."),
        if (nzchar(.cs_one(cd$detector$not_assessed_note))) htmltools::tags$span(class = "text-muted", " ", .cs_md(cd$detector$not_assessed_note)))
    })))
}

# The collapsed count of the cards that were checked and not found.
cs_not_detected <- function(rows, cards) {
  if (!nrow(rows)) return(NULL)
  htmltools::tags$details(class = "cs-nd",
    htmltools::tags$summary(sprintf("%d pattern%s checked and not detected", nrow(rows), if (nrow(rows) == 1L) "" else "s")),
    htmltools::tags$ul(lapply(seq_len(nrow(rows)), function(i)
      htmltools::tags$li(htmltools::tags$strong(rows$id[i]), " ", .cs_or(cards[[rows$id[i]]]$title, "")))))
}

# The strip for the state returned by cs_view(). `cards` is pattern_cards() (a list named by
# card id, or NULL when the library could not be read: ids are then shown without text). `ns`
# is session$ns (the namespaced inputs of the links). `help_note` is an optional help icon.
cs_strip <- function(view, cards = NULL, ns = identity, help_note = NULL) {
  box <- function(...) htmltools::tags$div(class = "cs-strip", cs_style(), ...)
  head <- function(extra = NULL) htmltools::tags$div(class = "cs-head",
    htmltools::tags$strong("Pattern cards for this curve"), extra, help_note)
  if (!identical(view$status, "ok"))
    return(box(head(), htmltools::tags$div(class = "cs-note", view$message,
      " This is not a statement that the curve is free of problems.")))
  rows <- view$cards
  fired <- rows[rows$level %in% c("detected", "indicated"), , drop = FALSE]
  na <- rows[rows$level == "not_assessed", , drop = FALSE]
  nd <- rows[rows$level == "not_detected", , drop = FALSE]
  cards_l <- if (is.null(cards)) list() else cards
  box(
    head(htmltools::tags$span(class = "text-muted", sprintf(" %d detected or indicated; %d not assessed; %d not detected.%s",
      nrow(fired), nrow(na), nrow(nd), if (!is.na(view$rule_version)) paste0(" Rules ", view$rule_version, ".") else ""))),
    if (nrow(fired)) lapply(seq_len(nrow(fired)), function(i)
      cs_chip(fired[i, , drop = FALSE], .cs_card_of(cards, fired$id[i]), ns))
    else htmltools::tags$div(class = "cs-note",
      "No pattern was detected or indicated among the checks that could be run on this curve.",
      if (nrow(na)) " This is not a statement that the curve is free of problems: some checks could not be run."),
    cs_unassessed(na, cards_l),
    cs_not_detected(nd, cards_l))
}
.cs_card_of <- function(cards, id) if (!is.null(cards[[id]])) cards[[id]] else list(id = id, title = id)

# ---- the full card (modal body) -------------------------------------------------------------
cs_full_card <- function(cd, ns = identity) {
  one <- .cs_one
  sec <- function(h, ...) htmltools::tagList(htmltools::tags$h5(h), ...)
  bul <- function(x) if (length(x)) htmltools::tags$ul(lapply(x, function(i) htmltools::tags$li(.cs_md(i)))) else htmltools::tags$p("(none stated)")
  reg_ok <- function(id) !is.null(id) && exists("help_entry_for_id", mode = "function") &&
    !is.null(tryCatch(help_entry_for_id(id), error = function(e) NULL))
  refs <- lapply(cd$references, function(r) {
    if (is.character(r)) return(htmltools::tags$li(r))
    txt <- .cs_or(r$text, "")
    if (reg_ok(r$help_id))
      htmltools::tags$li(htmltools::tags$a(href = "#", class = "help-xlink",
        onclick = sprintf("Shiny.setInputValue('%s', '%s', {priority:'event'}); return false;", ns("help_show"), r$help_id), txt))
    else htmltools::tags$li(txt)
  })
  htmltools::tags$div(class = "cs-full-card", cs_style(),
    htmltools::tags$p(htmltools::tags$span(class = "text-muted", sprintf("%s end of the curve", .cs_cap(cd$end)))),
    sec("Summary", htmltools::tags$p(.cs_md(cd$summary))),
    sec("Signature", htmltools::tags$p(.cs_md(cd$signature))),
    sec("In brief", htmltools::tags$p(.cs_md(cd$rows$in_brief))),
    sec("Likely mechanisms and their evidence labels",
      if (length(cd$rows$mechanisms)) htmltools::tags$ul(lapply(cd$rows$mechanisms, function(m)
        htmltools::tags$li(.cs_md(m$text), " ", .cs_label_badges(vapply(as.character(unlist(m$labels)), .cs_cap, character(1), USE.NAMES = FALSE)),
          if (!is.null(m$label_note)) htmltools::tags$span(class = "text-muted", " (", one(m$label_note), ")"))))
      else htmltools::tags$p("(none stated)")),
    sec("How to tell them apart", bul(cd$rows$distinguish)),
    sec("What I-SPI shows", htmltools::tags$p(.cs_md(cd$rows$ispi_shows))),
    sec("Response", bul(cd$rows$response)),
    sec("References", if (length(refs)) htmltools::tags$ul(refs) else htmltools::tags$p("(none)")))
}

# ---- style (scoped to the strip classes) -------------------------------------------------------
cs_style <- function() htmltools::tags$style(htmltools::HTML("
.cs-strip{margin:6px 0 8px;font-size:12px}
.cs-head{margin-bottom:3px}
.cs-card{margin:2px 0}
.cs-chip{display:inline-flex;flex-wrap:wrap;gap:8px;align-items:baseline;padding:2px 8px;border-radius:12px;cursor:pointer;border:1px solid #999}
.cs-chip.cs-detected{background:#b2182b;color:#fff;border-color:#b2182b}
.cs-chip.cs-indicated{background:#f4a582;border-color:#d6804f}
.cs-id{font-weight:700}.cs-level{font-weight:600}.cs-key{font-style:italic}
.cs-body{margin:4px 0 6px 14px;padding-left:8px;border-left:3px solid #ddd}
.cs-ev{margin:2px 0 4px 12px;font-size:11px}.cs-ev th{font-weight:600;padding-right:10px;text-align:left}
.cs-lab{display:inline-block;padding:0 6px;margin:0 3px 0 0;border-radius:3px;font-size:11px;background:#eee;border:1px solid #ccc}
.cs-lab-shown{background:#d9ead3}.cs-lab-supported{background:#d9e6f2}.cs-lab-hypothesis{background:#fff2cc}.cs-lab-convention{background:#e6e0f0}
.cs-mech{margin:2px 0 4px;padding-left:18px}
.cs-na{margin:4px 0;padding:3px 8px;background:repeating-linear-gradient(45deg,#bdbdbd,#bdbdbd 3px,#ececec 3px,#ececec 6px);border-radius:3px}
.cs-na-line{cursor:pointer;font-weight:600}.cs-nd{margin:3px 0;color:#555}.cs-nd summary{cursor:pointer}
.cs-note{padding:3px 8px;background:#f5f5f5;border-radius:3px}
.cs-full-card .cs-lab{margin-left:2px}
"))

# =============================================================================
# Shiny module. The evaluation is on demand (a tick box), once per experiment and
# fit state, then re-used for every plate and method.
# =============================================================================
cardStripUI <- function(id) shiny::uiOutput(shiny::NS(id, "strip"))

