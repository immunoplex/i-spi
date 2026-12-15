# =============================================================================
# test-stored-cards.R  --  the card text and the finding map read from the stored card library
# (stored_cards.R). No database: the library is the fixture src/testdata/pattern_cards.json and finding_map.json
# (a copy of the cards-1.1 library; equal to the stored card_json when it was made).
# Run: testthat::test_file("src/test-stored-cards.R")
# =============================================================================
library(testthat)
.sc_find <- function(f) { cand <- c(f, file.path("src", f)); h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
for (f in c("fit_diag_display.R", "help_utils.R", "stored_diagnostics.R", "stored_cards.R")) {
  chk <- c(fit_diag_display.R = "FD_PATTERN_KEYS", help_utils.R = "load_help_merged", stored_diagnostics.R = "sd_status",
           stored_cards.R = "sc_cards_parse")[[f]]
  if (!exists(chk)) source(.sc_find(f))
}
cj <- jsonlite::fromJSON(.sc_find("testdata/pattern_cards.json"), simplifyVector = FALSE)
frame <- data.frame(card_id = vapply(cj, function(c) c$id, character(1)),
                    card_json = vapply(cj, function(c) as.character(jsonlite::toJSON(c, auto_unbox = TRUE, null = "null")), character(1)),
                    stringsAsFactors = FALSE)
map_json <- paste(readLines(.sc_find("testdata/finding_map.json"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
cards <- sc_cards_parse(frame)

FROZEN <- c(P1 = "Shared high ceiling (saturation)", P2 = "Samples above a good standard", P3 = "ELISA absorbance ceiling",
  P4 = "Weak standard", P5 = "Shallow hook (one or two levels)", P6 = "Deep hook, or no plateau after masking",
  P7 = "Sample past the peak (hook on the sample side)", P8 = "Samples that do not behave like the standard",
  P9 = "A single aberrant top well", L1 = "Clean floor", L2 = "Isolated spike", L3 = "Isolated dip", L4 = "Noisy low plateau",
  L5 = "The standard series stops above the blank", L6 = "Standards or samples read below the blank", L7 = "No blank wells",
  L8 = "The whole low end of one plate reads high or low", L9 = "Samples at high dilution do not behave like the standard",
  L10 = "No dose response at the low end, or a weak series")
LABELS <- c("Shown", "Supported", "Hypothesis", "Convention", "stated, not shown", "not shown")

test_that("the 19 cards parse, in pattern order, with their frozen ids, titles and ends", {
  expect_identical(names(cards), PATTERN_IDS)
  expect_equal(vapply(cards, function(x) x$title, character(1))[names(FROZEN)], FROZEN)
  ends <- vapply(cards, function(x) x$end, character(1))
  expect_true(all(ends[grepl("^P", names(ends))] == "upper") && all(ends[grepl("^L", names(ends))] == "lower"))
})

test_that("every card has the parts the screens draw", {
  for (id in names(cards)) {
    x <- cards[[id]]
    expect_true(all(c("id", "title", "end", "summary", "first_checks", "signature", "detector", "rows", "references") %in% names(x)), info = id)
    expect_true(all(c("mechanisms", "distinguish", "ispi_shows", "response") %in% names(x$rows)), info = id)
    expect_true(nzchar(x$signature) && nzchar(x$rows$ispi_shows), info = id)
    expect_true(length(x$rows$mechanisms) >= 1L && length(x$rows$response) >= 1L, info = id)
    expect_lte(nchar(x$summary), 140L); expect_length(x$first_checks, 2L)
    for (m in x$rows$mechanisms) expect_true(all(unlist(m$labels) %in% LABELS) && nzchar(m$text), info = id)
    expect_true(x$detector$assess %in% c("auto", "partial", "manual"), info = id)
  }
})

test_that("every help_id a card references exists in the help registry", {
  reg <- load_help_merged(HELP_CONTENT_DIRS)
  for (id in names(cards)) for (r in cards[[id]]$references) {
    expect_true(nzchar(r$text), info = id)
    if (!is.null(r$help_id) && nzchar(r$help_id)) expect_true(r$help_id %in% names(reg), info = sprintf("%s -> %s", id, r$help_id))
  }
})

test_that("a card whose JSON does not parse or whose id does not match its row is left out", {
  bad <- frame; bad$card_json[2] <- "{not json"; bad$card_json[3] <- sub('"id":"P3"', '"id":"P9"', bad$card_json[3], fixed = TRUE)
  got <- sc_cards_parse(bad)
  expect_false(any(c(frame$card_id[2], frame$card_id[3]) %in% names(got)))
  expect_length(got, 17L)
  expect_null(sc_cards_parse(NULL)); expect_null(sc_cards_parse(frame[0, ]))
})

test_that("the finding map has one row per finding, with cards, a reason and a short message", {
  m <- sc_map_parse(map_json)
  expect_identical(names(m), c("finding", "cards", "reason", "short_message"))
  expect_equal(nrow(m), 38L); expect_false(anyDuplicated(m$finding) > 0)
  expect_identical(m$cards[[match("weak-standard", m$finding)]], c("P4", "L10"))
  expect_identical(m$cards[[match("mixed-models", m$finding)]], character(0))
  expect_true(all(nchar(m$short_message) > 0 & nchar(m$short_message) <= 120))
  expect_true(all(unlist(m$cards) %in% PATTERN_IDS))
  expect_null(sc_map_parse(NA_character_)); expect_null(sc_map_parse("[]")); expect_null(sc_map_parse("nope"))
})

test_that("the library is read once per rule version, and a failed read is not kept", {
  reads <- 0L
  rc <- function(pool, rv) { reads <<- reads + 1L; list(card = frame) }
  rm <- function(pool, rv) map_json
  rv <- paste0("test-", as.integer(Sys.time()))
  a <- sc_library(NULL, rv, rc, rm); b <- sc_library(NULL, rv, rc, rm)
  expect_equal(reads, 1L); expect_identical(a, b); expect_length(a$cards, 19L); expect_equal(nrow(a$map), 38L)
  rv2 <- paste0(rv, "-x")
  f1 <- sc_library(NULL, rv2, function(pool, rv) stop("db down"), rm)
  expect_null(f1$cards)
  f2 <- sc_library(NULL, rv2, rc, rm)
  expect_length(f2$cards, 19L)                                       # not cached as a failure
  expect_identical(sc_library(NULL, NA_character_, rc, rm), list(cards = NULL, map = NULL))
  expect_identical(sc_cards(NULL, NULL), NULL)
})
