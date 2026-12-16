# =============================================================================
# test-stored-topics.R  --  the pattern Help notes read from the stored library when opened (stored_topics.R)
# Run: testthat::test_file("src/test-stored-topics.R")
# =============================================================================
library(testthat); library(shiny)
.stt_find <- function(f) { cand <- c(f, file.path("src", f)); h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
for (f in c("fit_diag_display.R", "help_utils.R", "stored_diagnostics.R", "stored_cards.R", "stored_topics.R",
            "fit_diagnostics_report.R", "diagnostics_overview.R", "card_strip.R", "fit_diagnostics_module.R")) {
  chk <- c(fit_diag_display.R = "FD_PATTERN_KEYS", help_utils.R = "load_help_merged", stored_diagnostics.R = "sd_status",
           stored_cards.R = "sc_cards_parse", stored_topics.R = "st_topic_entry", fit_diagnostics_report.R = ".fd_key_evidence",
           diagnostics_overview.R = "ov_columns", card_strip.R = "cs_strip", fit_diagnostics_module.R = "fitDiagnosticsServer")[[f]]
  if (!exists(chk)) { if (f == "fit_diagnostics_module.R" && !exists("help_icon")) help_icon <- function(...) NULL; source(.stt_find(f)) }
}
cj <- jsonlite::fromJSON(.stt_find("testdata/pattern_cards.json"), simplifyVector = FALSE)
frame <- data.frame(card_id = vapply(cj, function(c) c$id, character(1)),
                    card_json = vapply(cj, function(c) as.character(jsonlite::toJSON(c, auto_unbox = TRUE, null = "null")), character(1)),
                    stringsAsFactors = FALSE)
cards <- sc_cards_parse(frame)
rc <- function(pool, rv) cards
topic_row <- function(id, rv) data.frame(topic_id = id, title = paste("Title of", id), category = "conceptual",
                                         body_md = "\nPattern text.\n\n**In brief.** A line.\n", stringsAsFactors = FALSE)
withr_opt <- function(val, code) { old <- options(ispi.help_topic_reader = val); on.exit(options(old)); force(code) }

test_that("the latest rule version is read once per ten minutes, and a failed read is not kept", {
  rm(list = ls(.st_cache), envir = .st_cache)
  n <- 0L; rd <- function(pool) { n <<- n + 1L; "cards-9" }
  t0 <- Sys.time()
  expect_identical(st_latest_rule_version(NULL, rd, t0), "cards-9"); expect_identical(st_latest_rule_version(NULL, rd, t0 + 5), "cards-9")
  expect_equal(n, 1L)
  expect_identical(st_latest_rule_version(NULL, rd, t0 + ST_RULE_TTL + 1), "cards-9"); expect_equal(n, 2L)
  rm(list = ls(.st_cache), envir = .st_cache)
  expect_true(is.na(st_latest_rule_version(NULL, function(pool) stop("db down"), t0)))
  expect_identical(st_latest_rule_version(NULL, rd, t0), "cards-9")
})

test_that("a pattern note becomes a help entry; see-also and references come from the stored card", {
  e <- st_entry(topic_row("patterns.P4"), cards$P4)
  expect_identical(e$id, "patterns.P4"); expect_identical(e$audience, "user"); expect_match(e$body, "^Pattern text")
  expect_true(length(e$references) >= 1L && all(vapply(e$references, function(r) nzchar(r$text), logical(1))))
  want <- unique(unlist(lapply(cards$P4$references, function(r) r$help_id)))
  expect_setequal(e$see_also, want[!is.na(want) & nzchar(want)])
  idx <- st_entry(topic_row("patterns.index"), NULL)
  expect_length(idx$see_also, 0L); expect_length(idx$references, 0L)
})

test_that("an id is read when asked, once per rule version, and only ids of the pattern notes", {
  rm(list = ls(.st_cache), envir = .st_cache)
  reads <- 0L; asked <- NULL
  rt <- function(pool, rv, id) { reads <<- reads + 1L; asked <<- c(asked, rv); topic_row(id) }
  a <- st_topic_entry(NULL, "patterns.P5", function(pool) "cards-9", rt, rc)
  b <- st_topic_entry(NULL, "patterns.P5", function(pool) "cards-9", rt, rc)
  expect_identical(a, b); expect_equal(reads, 1L); expect_identical(asked, "cards-9")
  expect_null(st_topic_entry(NULL, "glossary.something", function(pool) "cards-9", rt, rc))
  # a literature note the cards cite is read too; the weak-standard notes are files and are not asked for
  lit <- st_topic_entry(NULL, "data.results.lit.sanz_2017", function(pool) "cards-9", rt, rc)
  expect_identical(lit$id, "data.results.lit.sanz_2017"); expect_equal(lit$references, list()); expect_identical(lit$see_also, character(0))
  expect_null(st_topic_entry(NULL, "data.results.weak_standard.lit.brown_2012", function(pool) "cards-9", rt, rc))
  expect_null(st_topic_entry(NULL, "data.results.literature", function(pool) "cards-9", rt, rc))
  rm(list = ls(.st_cache), envir = .st_cache); reads <- 0L; asked <- NULL
  a <- st_topic_entry(NULL, "patterns.P5", function(pool) "cards-9", rt, rc)
  expect_null(st_topic_entry(NULL, c("patterns.P5", "patterns.P6"), function(pool) "cards-9", rt, rc))
  expect_equal(reads, 1L)
  rm(list = ls(.st_cache), envir = .st_cache)
  expect_null(st_topic_entry(NULL, "patterns.P6", function(pool) NA_character_, rt, rc))                  # no rule version: nothing
  expect_null(st_topic_entry(NULL, "patterns.P6", function(pool) "cards-9", function(...) stop("db down"), rc))
  expect_null(st_topic_entry(NULL, "patterns.P6", function(pool) "cards-9", function(...) topic_row("x")[0, ], rc))
  ok <- st_topic_entry(NULL, "patterns.P6", function(pool) "cards-9", function(pool, rv, id) topic_row(id), rc)
  expect_false(is.null(ok))                                                                              # the failures were not kept
})

test_that("help_entry_for_id asks the reader for a patterns note the registry lacks, and only then", {
  reg <- structure(list(a.b = list(id = "a.b", title = "A", body = "x", audience = "user")), by_param = list())
  seen <- character(0)
  rdr <- function(id) { seen <<- c(seen, id); list(id = id, title = "From the library", body = "b", audience = "user", see_also = character(0),
                                                    references = list(), schema_table = NA_character_, more = NULL) }
  withr_opt(rdr, {
    e <- help_entry_for_id("patterns.P5")
    expect_identical(e$title, "From the library")
    expect_identical(help_entry_for_id("a.b", reg)$title, "A")            # a registry hit never asks
    expect_null(help_entry_for_id("nonexistent.id", reg))
    expect_identical(seen, "patterns.P5")                                  # an explicit registry is not asked either
    expect_identical(help_entry_for_id("data.results.lit.sanz_2017")$title, "From the library")   # a cited literature note
    expect_null(help_entry_for_id("data.results.weak_standard.lit.brown_2012", reg))
    expect_null(help_entry_for_id("data.something.else"))
  })
  withr_opt(function(id) stop("db down"), expect_null(help_entry_for_id("patterns.P5")))
  expect_null(help_entry_for_id("patterns.P5"))                             # no reader: nothing
})

test_that("the modal for a pattern note is built from the library entry", {
  e <- st_entry(topic_row("patterns.P5"), cards$P5)
  withr_opt(function(id) e, {
    expect_identical(help_modal_title("patterns.P5"), "Title of patterns.P5")
    h <- paste(as.character(help_modal_body("patterns.P5", identity)), collapse = "\n")
    expect_match(h, "Pattern text"); expect_match(h, "In brief")
  })
})

test_that("the links to a pattern note show when the reader is set, without reading anything", {
  reads <- 0L
  withr_opt(function(id) { reads <<- reads + 1L; NULL }, {
    expect_match(as.character(.cs_topic_link("P5", identity)), "Help topic")
    l <- as.character(fit_diag_pattern_help_links(c("P5", "L2"), cards = cards))
    expect_match(l, "P5. Shallow hook"); expect_match(l, "L2. Isolated spike")
  })
  expect_equal(reads, 0L)                                                 # read when opened, not when drawn
  expect_null(.cs_topic_link("P5", identity)); expect_null(fit_diag_pattern_help_links("P5", cards = cards))
})

test_that("the pattern notes are no longer files", {
  expect_false(dir.exists(file.path(dirname(.stt_find("help_utils.R")), "help", "pattern_notes")))
  expect_false("help/pattern_notes" %in% HELP_CONTENT_DIRS)
})
