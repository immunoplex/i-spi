# =============================================================================
# cards_docs.R  --  pattern documentation generated from the pattern cards
# -----------------------------------------------------------------------------
# Reads src/help/patterns/<id>.yaml (the 19 pattern cards) and writes, from them
# alone and without retyping any card text:
#   src/help/pattern_notes/<id>.md   one help topic per card   (id patterns.<id>)
#   src/help/pattern_notes/index.md  the index topic            (id patterns.index)
#   docs/patterns.md                 one reference document for the public documentation
#
# Run from anywhere:   Rscript tools/cards_docs.R
# Rerun after ANY edit of a card. The test src/test-cards-docs.R fails when the
# committed files differ from a fresh run. See tools/README.md.
#
# Needs only the yaml and jsonlite packages. The functions below are pure (card in,
# text out) so that the test can call them; nothing runs when the file is sourced.
# =============================================================================

CD_GENERATOR <- "tools/cards_docs.R"
CD_HEADER <- sprintf("Generated from src/help/patterns by %s; do not edit", CD_GENERATOR)
CD_ENDS <- c(upper = "Upper end of the curve", lower = "Lower end of the curve")
CD_LABEL_ORDER <- c("shown", "supported", "hypothesis", "convention")
# The four evidence labels, worded as in the Fit diagnostics report.
CD_LABEL_TEXT <- c(
  Shown = "measured in I-SPI data or reported in a source.",
  Supported = "a source describes the mechanism in a related setting.",
  Hypothesis = "the I-SPI team's reasoning, not yet tested.",
  Convention = "a rule, cut-off or choice made by agreement, not derived from data.")

.cd_one <- function(x) trimws(gsub("[[:space:]]*\n[[:space:]]*", " ", paste(as.character(unlist(x)), collapse = " ")))
.cd_cap <- function(x) paste0(toupper(substring(x, 1, 1)), substring(x, 2))
.cd_or <- function(a, b) if (is.null(a) || !length(a)) b else a
.cd_cell <- function(x) gsub("|", "\\|", .cd_one(x), fixed = TRUE)
.cd_q <- function(x) as.character(jsonlite::toJSON(as.character(x), auto_unbox = TRUE))   # a YAML double-quoted string
.cd_end_name <- function(cd) tolower(cd$end)

# ---- reading --------------------------------------------------------------------
cd_read_cards <- function(card_dir) {
  files <- list.files(card_dir, pattern = "^[PL][0-9]+[.]yaml$", full.names = TRUE)
  cards <- lapply(files, yaml::read_yaml)
  ids <- vapply(cards, function(x) x$id, character(1))
  names(cards) <- ids
  # upper end first, each end in numeric order
  ord <- order(match(vapply(cards, .cd_end_name, character(1)), names(CD_ENDS)),
               as.integer(sub("^[PL]", "", ids)))
  cards[ord]
}

# ---- small pieces of one card -------------------------------------------------------
# The evidence labels of a card: those of its likely causes, in the order Shown,
# Supported, Hypothesis, Convention (any other label after those), plus Convention when
# the detector has thresholds (the cut-offs of the detectors are Conventions).
cd_labels <- function(cd) {
  lab <- unlist(lapply(cd$rows$mechanisms, function(m) as.character(unlist(m$labels))))
  if (length(cd$detector$thresholds)) lab <- c(lab, "Convention")
  lab <- unique(.cd_cap(lab[nzchar(lab)]))
  lab[order(match(tolower(lab), CD_LABEL_ORDER, nomatch = length(CD_LABEL_ORDER) + 1L), seq_along(lab))]
}

cd_help_ids <- function(cd) {
  ids <- vapply(cd$references, function(r) if (is.list(r)) .cd_or(r$help_id, "") else "", character(1))
  unique(ids[nzchar(ids)])
}

.cd_bullets <- function(x) if (length(x)) paste0("- ", vapply(x, .cd_one, character(1))) else "- (none stated)"

.cd_threshold <- function(t) {
  lab <- sub("[.]$", "", .cd_one(t$label))
  val <- .cd_one(t$value)
  src <- .cd_one(t$source)
  st <- if (is.null(t$status)) "" else paste0(" Status: ", sub("[.]$", "", .cd_one(t$status)), ".")
  sprintf("- %s. Value: %s. Source: %s.%s", lab, val, src, st)
}

# The body of a card as Markdown lines. `links` TRUE: the references that name a help topic
# are written as [[id|text]] (resolved by the help window); FALSE: plain text (the document).
# `refs` TRUE: the card's references are listed at the end (the document); the help window
# lists them from the front matter instead.
cd_body <- function(cd, links = TRUE, refs = FALSE) {
  one <- .cd_one
  mech <- if (length(cd$rows$mechanisms)) vapply(cd$rows$mechanisms, function(m) {
    lab <- paste(.cd_cap(as.character(unlist(m$labels))), collapse = ", ")
    note <- if (is.null(m$label_note)) "" else paste0("; ", one(m$label_note))
    sprintf("- %s (Evidence label: %s%s)", one(m$text), if (nzchar(lab)) lab else "none", note)
  }, character(1)) else "- (none stated)"
  labs <- cd_labels(cd)
  labs_txt <- sprintf("- **%s**: %s", labs, CD_LABEL_TEXT[labs])
  labs_txt[is.na(CD_LABEL_TEXT[labs])] <- sprintf("- **%s**", labs[is.na(CD_LABEL_TEXT[labs])])
  thr <- cd$detector$thresholds
  na_txt <- c(
    if (identical(cd$detector$distinguishable_from_data, FALSE))
      "The likely causes of this pattern cannot be told apart from the stored data.",
    if (nzchar(one(cd$detector$not_assessed_note))) one(cd$detector$not_assessed_note))
  na_when <- one(cd$detector$not_assessed_when)
  ref_lines <- if (refs) c("", "**References.**", "",
    if (length(cd$references)) vapply(cd$references, function(r) paste0("- ", one(if (is.list(r)) r$text else r)), character(1)) else "- (none)")
  c(sprintf("Pattern %s, %s.", cd$id, tolower(CD_ENDS[[.cd_end_name(cd)]])), "",
    paste0("**In brief.** ", one(cd$rows$in_brief)), "",
    "**What it looks like.**", "", .cd_bullets(cd$rows$seen), "",
    "**Why it happens** (the likely causes, each with its evidence label):", "", mech, "",
    if (length(cd$rows$distinguish)) c("**How to tell the causes apart.**", "", .cd_bullets(cd$rows$distinguish), ""),
    "**What to check first.**", "", .cd_bullets(cd$first_checks), "",
    paste0("**What I-SPI shows.** ", one(cd$rows$ispi_shows)), "",
    "**What to do.**", "", .cd_bullets(cd$rows$response), "",
    "**Evidence labels of this card.**", "", labs_txt, "",
    "**Conventions** (the thresholds the detector of this card uses):", "",
    if (length(thr)) vapply(thr, .cd_threshold, character(1)) else "- The detector of this card uses no thresholds.", "",
    "**What cannot be told from the stored data.**", "",
    if (length(na_txt)) paste(na_txt, collapse = " ") else "Nothing further is stated for this card.",
    if (nzchar(na_when)) c("", paste0("**When I-SPI reports this pattern as not assessed.** ", na_when)),
    ref_lines)
}

# ---- one help topic per card ------------------------------------------------------------
cd_topic <- function(cd) {
  see <- c(cd_help_ids(cd), "patterns.index")
  refs <- if (length(cd$references)) unlist(lapply(cd$references, function(r) .cd_one(if (is.list(r)) r$text else r)))
  c("---",
    paste0("# ", CD_HEADER),
    paste0("id: patterns.", cd$id),
    paste0("title: ", .cd_q(cd$title)),
    "audience: user",
    "category: conceptual",
    paste0("see_also: [", paste(see, collapse = ", "), "]"),
    if (length(refs)) c("references:", paste0("  - text: ", vapply(refs, .cd_q, character(1)))),
    "---", "",
    cd_body(cd, links = TRUE, refs = FALSE))
}

# ---- the index ------------------------------------------------------------------------------
CD_INTRO <- c(
  "Each pattern card describes one way in which a standard curve can look, why it happens, what to check first and what I-SPI shows. The 19 patterns are grouped by the end of the curve they concern. Each entry gives the one-line summary of the card and the evidence labels that the card uses.",
  "",
  "**Evidence labels.**", "",
  sprintf("- **%s**: %s", names(CD_LABEL_TEXT), CD_LABEL_TEXT), "",
  "The cut-offs of the detectors are Conventions. A cause marked Hypothesis or Supported is a candidate explanation, not a diagnosis; I-SPI cannot tell the causes apart from stored data unless the card says so.")

CD_MADE <- paste("**How these pages are made.** The text of every pattern page and of this index is generated from the pattern cards in the folder src/help/patterns, without retyping.",
                 "To change a page, edit its card and run the generator again (see tools/README.md); the generated files are not edited by hand.")

cd_index_entry <- function(cd, link) {
  head <- if (link) sprintf("[[patterns.%s|%s. %s]]", cd$id, cd$id, cd$title) else sprintf("%s. %s", cd$id, cd$title)
  sprintf("- **%s** %s *Evidence labels: %s.*", head, .cd_one(cd$rows$in_brief), paste(cd_labels(cd), collapse = ", "))
}

cd_index_topic <- function(cards) {
  sections <- unlist(lapply(names(CD_ENDS), function(e) {
    x <- cards[vapply(cards, .cd_end_name, character(1)) == e]
    c(paste0("**", CD_ENDS[[e]], "**"), "", vapply(x, cd_index_entry, character(1), link = TRUE), "")
  }))
  c("---",
    paste0("# ", CD_HEADER),
    "id: patterns.index",
    "title: \"Pattern cards of the fit diagnostics\"",
    "audience: user",
    "category: conceptual",
    paste0("see_also: [", paste0("patterns.", names(cards), collapse = ", "), "]"),
    "---", "",
    CD_INTRO, "", sections, CD_MADE)
}

# ---- the reference document ------------------------------------------------------------------
cd_reference_doc <- function(cards) {
  tab <- unlist(lapply(names(CD_ENDS), function(e) {
    x <- cards[vapply(cards, .cd_end_name, character(1)) == e]
    c(paste0("## ", CD_ENDS[[e]]), "",
      "| Id | Title | In brief | Evidence labels |", "|---|---|---|---|",
      vapply(x, function(cd) sprintf("| %s | %s | %s | %s |", cd$id, .cd_cell(cd$title),
                                     .cd_cell(cd$rows$in_brief), paste(cd_labels(cd), collapse = ", ")), character(1)),
      "")
  }))
  det <- unlist(lapply(names(CD_ENDS), function(e) {
    x <- cards[vapply(cards, .cd_end_name, character(1)) == e]
    c(paste0("## ", CD_ENDS[[e]], ": the cards"), "",
      unlist(lapply(x, function(cd) c(sprintf("### %s. %s", cd$id, cd$title), "", cd_body(cd, links = FALSE, refs = TRUE), ""))))
  }))
  c(paste0("<!-- ", CD_HEADER, " -->"), "",
    "# Pattern reference", "", CD_INTRO, "", tab, det,
    paste("**How this document is made.** The text of this document is generated from the pattern cards in the folder src/help/patterns, without retyping.",
          "To change it, edit the card and run the generator again (see tools/README.md); this file is not edited by hand."), "")
}

# ---- writing ----------------------------------------------------------------------------------------
.cd_write <- function(lines, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  con <- file(path, "wb"); on.exit(close(con))
  writeBin(charToRaw(enc2utf8(paste0(paste(lines, collapse = "\n"), "\n"))), con)
  invisible(path)
}

# cards_docs_build(root_in, root_out): reads <root_in>/src/help/patterns and writes the files
# under <root_out> (the repository root by default, a temporary folder for the drift test).
# Returns the paths written, relative to root_out.
cards_docs_build <- function(root_in, root_out = root_in) {
  cards <- cd_read_cards(file.path(root_in, "src", "help", "patterns"))
  stopifnot(length(cards) == 19L)
  rel <- c(file.path("src", "help", "pattern_notes", paste0(names(cards), ".md")),
           file.path("src", "help", "pattern_notes", "index.md"), file.path("docs", "patterns.md"))
  for (i in seq_along(cards)) .cd_write(cd_topic(cards[[i]]), file.path(root_out, rel[i]))
  .cd_write(cd_index_topic(cards), file.path(root_out, rel[length(cards) + 1L]))
  .cd_write(cd_reference_doc(cards), file.path(root_out, rel[length(cards) + 2L]))
  rel
}

.cd_script_root <- function() {
  a <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (!length(a)) return(getwd())
  normalizePath(file.path(dirname(sub("^--file=", "", a[1])), ".."), winslash = "/")
}

if (sys.nframe() == 0L && !interactive()) {
  root <- .cd_script_root()
  out <- cards_docs_build(root)
  cat(sprintf("%d files written under %s\n", length(out), root))
}
