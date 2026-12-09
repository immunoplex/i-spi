# =============================================================================
# test-pattern-cards.R
# -----------------------------------------------------------------------------
# Checks on the pattern cards (src/help/patterns/<id>.yaml): one YAML file per
# frozen pattern (P1..P9 upper end, L1..L10 lower end), generated from the two
# curve-end QC guides (dev/curve_ends_guides/cards_tools/).
#
# Run from src/ (like the rest of the suite):
#   Rscript -e "setwd('src'); testthat::test_file('test-pattern-cards.R')"
# =============================================================================

library(testthat)
if (!exists("load_help_merged")) source("help_utils.R")

CARD_DIR <- "help/patterns"

FROZEN_CARDS <- c(
  P1 = "Shared high ceiling (saturation)",
  P2 = "Samples above a good standard",
  P3 = "ELISA absorbance ceiling",
  P4 = "Weak standard",
  P5 = "Shallow hook (one or two levels)",
  P6 = "Deep hook, or no plateau after masking",
  P7 = "Sample past the peak (hook on the sample side)",
  P8 = "Samples that do not behave like the standard",
  P9 = "A single aberrant top well",
  L1 = "Clean floor",
  L2 = "Isolated spike",
  L3 = "Isolated dip",
  L4 = "Noisy low plateau",
  L5 = "The standard series stops above the blank",
  L6 = "Standards or samples read below the blank",
  L7 = "No blank wells",
  L8 = "The whole low end of one plate reads high or low",
  L9 = "Samples at high dilution do not behave like the standard",
  L10 = "No dose response at the low end, or a weak series"
)
CARD_LABELS  <- c("Shown", "Supported", "Hypothesis", "Convention", "stated, not shown", "not shown")
CARD_ASSESS  <- c("auto", "partial", "manual")
CARD_NEEDS   <- c("standards", "blanks", "grid", "params", "diagnostics", "samples",
                  "samples_two_dilutions", "other_plates", "settings", "run_params", "header")
CARD_TOP_KEYS <- c("id", "title", "end", "guide_section", "summary", "first_checks", "signature",
                   "detector", "rows", "references")

# finding_map.yaml (finding -> card map of the pattern engine) shares the folder; it is not a card
card_files <- list.files(CARD_DIR, pattern = "^[PL][0-9]+[.]yaml$", full.names = TRUE)
cards <- lapply(card_files, yaml::read_yaml)
names(cards) <- sub("[.]yaml$", "", basename(card_files))
fd_source <- paste(readLines("fit_diagnostics_findings.R", warn = FALSE, encoding = "UTF-8"), collapse = "\n")

test_that("help/patterns holds only .yaml files and every file parses", {
  expect_equal(sort(setdiff(list.files(CARD_DIR), "finding_map.yaml")), sort(basename(card_files)))
  expect_length(card_files, 19L)
  for (f in card_files) expect_no_error(yaml::read_yaml(f))
})

test_that("exactly the 19 frozen ids, with the frozen titles, unique, file name = id", {
  ids <- vapply(cards, function(x) x$id, character(1))
  expect_equal(sort(unname(ids)), sort(names(FROZEN_CARDS)))
  expect_false(anyDuplicated(ids) > 0)
  expect_equal(unname(ids), names(cards))
  titles <- vapply(cards, function(x) x$title, character(1))
  expect_equal(titles[names(FROZEN_CARDS)], FROZEN_CARDS)
  ends <- vapply(cards, function(x) x$end, character(1))
  expect_true(all(ends[grepl("^P", names(ends))] == "upper"))
  expect_true(all(ends[grepl("^L", names(ends))] == "lower"))
})

test_that("required keys are present", {
  for (id in names(cards)) {
    x <- cards[[id]]
    expect_true(all(CARD_TOP_KEYS %in% names(x)), info = paste(id, "top-level keys"))
    expect_true(all(c("fn", "assess", "needs", "thresholds") %in% names(x$detector)),
                info = paste(id, "detector keys"))
    expect_true(all(c("mechanisms", "distinguish", "ispi_shows", "response") %in% names(x$rows)),
                info = paste(id, "row keys"))
    expect_true(nzchar(x$guide_section) && nzchar(x$signature), info = id)
    expect_true(is.character(x$rows$ispi_shows) && nzchar(x$rows$ispi_shows), info = id)
    expect_true(length(x$rows$response) >= 1L, info = id)
    expect_true(length(x$rows$mechanisms) >= 1L, info = id)
  }
})

test_that("summary is at most 140 characters; first_checks has exactly two entries", {
  for (id in names(cards)) {
    x <- cards[[id]]
    expect_lte(nchar(x$summary), 140L, label = paste(id, "summary length"))
    expect_length(x$first_checks, 2L)
    expect_true(all(nzchar(unlist(x$first_checks))), info = id)
  }
})

test_that("mechanism labels: every label in `labels` is allowed and appears as bold text", {
  for (id in names(cards)) {
    for (m in cards[[id]]$rows$mechanisms) {
      labs <- unlist(m$labels)
      expect_true(length(labs) >= 1L, info = id)
      expect_null(m[["label"]], info = paste(id, "old single `label` key"))
      expect_true(all(labs %in% CARD_LABELS), info = sprintf("%s: labels %s", id, paste(labs, collapse = ", ")))
      expect_true(nzchar(m$text), info = id)
      if (is.null(m$label_note)) {
        for (l in labs)
          expect_true(grepl(sprintf("**%s**", tolower(l)), tolower(m$text), fixed = TRUE),
                      info = sprintf("%s: label '%s' is not bold text in the mechanism", id, l))
      } else {
        expect_identical(labs, "Convention")   # assigned by the editor; the guide gives none
      }
    }
  }
})

test_that("distinguishable_from_data: false carries a note; a card with no distinguish row has it", {
  for (id in names(cards)) {
    d <- cards[[id]]$detector
    if (isFALSE(d$distinguishable_from_data))
      expect_true(is.character(d$not_assessed_note) && nzchar(d$not_assessed_note), info = id)
    if (length(cards[[id]]$rows$distinguish) == 0L)
      expect_false(isTRUE(d$distinguishable_from_data %||% TRUE), info = paste(id, "no distinguish row"))
  }
})

test_that("detector: fn follows detect_<id>, assess and needs are in the allowed values", {
  for (id in names(cards)) {
    d <- cards[[id]]$detector
    expect_identical(d$fn, paste0("detect_", id))
    expect_true(d$assess %in% CARD_ASSESS, info = id)
    expect_true(length(d$needs) >= 1L && all(unlist(d$needs) %in% CARD_NEEDS),
                info = sprintf("%s needs: %s", id, paste(unlist(d$needs), collapse = ",")))
    for (th in d$thresholds)
      expect_true(all(c("name", "source", "value", "label") %in% names(th)), info = id)
  }
  # the design's explicit cases
  expect_identical(cards$L1$detector$assess, "auto")
  expect_identical(cards$L1$signature, "none of L2 to L10 detected")
  expect_true("samples_two_dilutions" %in% unlist(cards$L9$detector$needs))
  expect_identical(cards$P7$detector$assess, "manual")
})

test_that("every existing_findings id appears in fit_diagnostics_findings.R", {
  for (id in names(cards)) {
    for (f in unlist(cards[[id]]$detector$existing_findings))
      expect_true(grepl(sprintf("\"%s\"", f), fd_source, fixed = TRUE),
                  info = sprintf("%s: finding '%s' not in fit_diagnostics_findings.R", id, f))
  }
})

test_that("thresholds that point at FD_THRESH / FD_WEAK_THRESH name a key that exists", {
  for (id in names(cards)) {
    for (th in cards[[id]]$detector$thresholds) {
      if (grepl("^FD_(WEAK_)?THRESH[$]", th$source)) {
        key <- sub("^.*[$]", "", th$source)
        expect_true(grepl(sprintf("\\b%s\\s*=", key), fd_source),
                    info = sprintf("%s: %s", id, th$source))
      }
    }
  }
})

test_that("every help_id referenced exists in the help registry", {
  reg <- load_help_merged(HELP_CONTENT_DIRS)
  for (id in names(cards)) {
    for (r in cards[[id]]$references) {
      expect_true(nzchar(r$text), info = id)
      if (!is.null(r$help_id) && nzchar(r$help_id))
        expect_true(r$help_id %in% names(reg), info = sprintf("%s -> %s", id, r$help_id))
    }
  }
})

test_that("the help loader is unaffected by the patterns directory", {
  expect_false("help/patterns" %in% HELP_CONTENT_DIRS)
  expect_no_warning(load_help_merged(HELP_CONTENT_DIRS))
})
