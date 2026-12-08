# =============================================================================
# test-cards-docs.R
# -----------------------------------------------------------------------------
# The pattern documentation is generated from the 19 pattern cards
# (src/help/patterns/*.yaml) by tools/cards_docs.R. These tests check that the
# committed generated files are exactly what a fresh run produces (drift), that
# every card has a help topic whose title is the card's title, that every
# see_also id resolves, that every finding of finding_map.yaml that names a card
# names an existing one, and that the two links to the topics (card strip, Fit
# diagnostics) appear only when the topic exists.
#
# Run from src/ (same as the rest of the suite):
#   Rscript -e "setwd('src'); testthat::test_file('test-cards-docs.R')"
# Line endings: a checkout on Windows may turn LF into CRLF, so carriage returns
# are removed before the files are compared; everything else is compared byte for byte.
# =============================================================================

library(testthat)
if (!exists("load_help_merged")) source("help_utils.R")

ROOT <- c("..", ".", "../..")[file.exists(file.path(c("..", ".", "../.."), "tools", "cards_docs.R"))][1]
skip_if(is.na(ROOT), "tools/cards_docs.R not found (run from src/ inside the repository checkout)")
source(file.path(ROOT, "tools", "cards_docs.R"))

CARD_DIR <- file.path(ROOT, "src", "help", "patterns")
cards <- cd_read_cards(CARD_DIR)

read_bytes <- function(f) {
  b <- readBin(f, "raw", file.info(f)$size)
  b[b != as.raw(13L)]
}

fresh <- local({
  tmp <- tempfile("cards_docs_"); dir.create(tmp)
  list(dir = tmp, files = cards_docs_build(ROOT, tmp))
})

test_that("the generator writes 19 topics, the index and the reference document", {
  expect_length(fresh$files, 21L)
  expect_true(all(file.exists(file.path(fresh$dir, fresh$files))))
  expect_true(all(c("docs/patterns.md", "src/help/pattern_notes/index.md") %in% fresh$files))
})

test_that("drift: the committed generated files are identical to a fresh run", {
  for (f in fresh$files) {
    committed <- file.path(ROOT, f)
    expect_true(file.exists(committed), info = paste("missing:", f))
    if (file.exists(committed))
      expect_identical(read_bytes(committed), read_bytes(file.path(fresh$dir, f)),
                       info = paste("out of date, run Rscript tools/cards_docs.R:", f))
  }
  expect_equal(sort(list.files(file.path(ROOT, "src", "help", "pattern_notes"))),
               sort(basename(grep("pattern_notes", fresh$files, value = TRUE))))
})

test_that("every generated file carries the generated-file header", {
  for (f in fresh$files) {
    txt <- readLines(file.path(ROOT, f), warn = FALSE, n = 3L, encoding = "UTF-8")
    expect_true(any(grepl("Generated from src/help/patterns by tools/cards_docs.R; do not edit", txt, fixed = TRUE)), info = f)
  }
})

reg <- load_help_merged(HELP_CONTENT_DIRS)

test_that("the notes folder is read by the help registry without warnings", {
  expect_true("help/pattern_notes" %in% HELP_CONTENT_DIRS)
  expect_no_warning(load_help_merged(HELP_CONTENT_DIRS))
})

test_that("every card has a topic patterns.<id> whose title is the card's title", {
  for (id in names(cards)) {
    e <- reg[[paste0("patterns.", id)]]
    expect_false(is.null(e), info = id)
    expect_identical(e$title, cards[[id]]$title, info = id)
    expect_identical(e$category, "conceptual")
    expect_identical(e$audience, "user")
    expect_true(nzchar(e$body))
  }
  expect_false(is.null(reg[["patterns.index"]]))
})

test_that("every see_also id of the generated topics resolves in the registry", {
  ids <- c(paste0("patterns.", names(cards)), "patterns.index")
  for (id in ids) for (s in reg[[id]]$see_also)
    expect_true(s %in% names(reg), info = sprintf("%s -> %s", id, s))
})

test_that("the text of a card is copied into its topic and the document", {
  doc <- paste(readLines(file.path(ROOT, "docs", "patterns.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  for (id in names(cards)) {
    cd <- cards[[id]]
    brief <- .cd_one(cd$rows$in_brief)
    expect_true(grepl(brief, reg[[paste0("patterns.", id)]]$body, fixed = TRUE), info = id)
    expect_true(grepl(brief, doc, fixed = TRUE), info = id)
    expect_true(grepl(sprintf("### %s. %s", id, cd$title), doc, fixed = TRUE), info = id)
    for (t in cd$detector$thresholds)
      expect_true(grepl(.cd_one(t$source), reg[[paste0("patterns.", id)]]$body, fixed = TRUE), info = paste(id, t$name))
  }
  # the index lists all 19 with the one-line In brief, grouped by end
  idx <- reg[["patterns.index"]]$body
  expect_true(regexpr("Upper end of the curve", idx) < regexpr("Lower end of the curve", idx))
  for (id in names(cards)) expect_true(grepl(sprintf("[[patterns.%s|", id), idx, fixed = TRUE), info = id)
  expect_false(grepl("[[", doc, fixed = TRUE))   # links are plain text in the document
})

test_that("every finding of finding_map.yaml that names a card names an existing card", {
  fm <- yaml::read_yaml(file.path(CARD_DIR, "finding_map.yaml"))$findings
  used <- unique(unlist(lapply(fm, function(f) as.character(unlist(f$cards)))))
  expect_gt(length(used), 0L)
  expect_true(all(used %in% names(cards)), info = paste(setdiff(used, names(cards)), collapse = ", "))
  for (f in fm) if (!length(f$cards)) expect_true(nzchar(.cd_one(f$reason)), info = f$id)
})

test_that("the card strip links to the topic only when the topic is in the registry", {
  skip_if_not(file.exists("card_strip.R"))
  e <- new.env(); sys.source("card_strip.R", envir = e)
  on.exit(if (exists("HELP_REGISTRY", globalenv())) rm("HELP_REGISTRY", envir = globalenv()), add = TRUE)
  expect_null(e$.cs_topic_link("P5", identity)) # no registry: nothing added
  assign("HELP_REGISTRY", reg, envir = globalenv())
  lk <- e$.cs_topic_link("P5", function(x) paste0("m-", x))
  expect_match(as.character(lk), "m-help_show", fixed = TRUE)
  expect_match(as.character(lk), "patterns.P5", fixed = TRUE)
  rm("HELP_REGISTRY", envir = globalenv())
})

test_that("the Fit diagnostics links to the topics list only the ids that have one", {
  skip_if_not(file.exists("fit_diagnostics_module.R"))
  skip_if_not_installed("shiny")
  e <- new.env(); sys.source("fit_diagnostics_module.R", envir = e)
  expect_null(e$fit_diag_pattern_help_links(character(0), help = reg))
  expect_null(e$fit_diag_pattern_help_links("P5", help = list()))
  expect_null(e$fit_diag_pattern_help_links("P99", help = reg))
  h <- as.character(e$fit_diag_pattern_help_links(c("P5", "P99", "L2"), help = reg))
  expect_match(h, "patterns.P5", fixed = TRUE)
  expect_match(h, "patterns.L2", fixed = TRUE)
  expect_no_match(h, "P99", fixed = TRUE)
})
