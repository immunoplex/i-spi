# =============================================================================
# test-stored-strip.R
# Tests for stored_strip.R: the card strip and the fit-group banner built from stored rows.
# Run: testthat::test_file("src/test-stored-strip.R")
# =============================================================================

.ss_find <- function(f) { cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
  h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
library(testthat); library(shiny)
for (f in c("compute_queue_view.R", "stored_diagnostics.R", "diagnostics_overview.R", "fit_diag_display.R",
            "fit_diagnostics_report.R", "card_strip.R", "stored_strip.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status", diagnostics_overview.R = "ov_long",
           fit_diag_display.R = "FD_PATTERN_KEYS", fit_diagnostics_report.R = ".fd_key_evidence",
           card_strip.R = "cs_strip", stored_strip.R = "ss_view")[[f]]
  if (!exists(chk)) source(.ss_find(f))
}

keys <- c(L4 = "blank_sd_over_lowest", P1 = "plate_headroom_x")
ids <- PATTERN_IDS
mk_pat <- function(curve, method, over = list()) {
  d <- data.frame(curve_id = curve, method = method, pattern = ids, basis = "curve", level = "not_detected",
                  evidence_label = "shown", evidence_json = NA_character_, reason = "ok", needs_missing = NA_character_,
                  assess = "x", stringsAsFactors = FALSE)
  for (p in names(over)) for (k in names(over[[p]])) d[d$pattern == p, k] <- over[[p]][[k]]
  d
}
mk_rows <- function(pat, group_json = NULL) list(
  pattern = pat,
  curve = data.frame(curve_id = 7, method = "frequentist", fit_job_id = "job1", multiplate_group_id = "g1", stringsAsFactors = FALSE),
  group = data.frame(multiplate_group_id = "g1", method = "frequentist", fit_job_id = "job1", n_curves = 3,
                     group_json = if (is.null(group_json)) NA_character_ else group_json, stringsAsFactors = FALSE))
sd_ok <- list(runs = list(current = list(run_id = 1, rule_version = "cards-1.1")),
              curve_status = data.frame(curve_id = 7, method = "frequentist", status = "available", stringsAsFactors = FALSE),
              text = list(headline = "Checked", detail = "", severity = "ok"))

test_that("the key number is the published evidence field, else the first single number", {
  expect_identical(ss_key_text(list(blank_sd_over_lowest = 0.4, n = 3), "L4", keys), "blank_sd_over_lowest = 0.4")
  expect_identical(ss_key_text(list(n = 3, other = "a"), "L4", keys), "n = 3")
  expect_identical(ss_key_text(list(), "L4", keys), "")
  expect_identical(ss_key_text(list(a = list(1, 2)), "L9", keys), "")
})

test_that("a curve's cards come from its stored rows, fired first, with key numbers", {
  pat <- mk_pat(7, "frequentist", list(L4 = list(level = "detected", reason = "low blank spread",
          evidence_json = '{"blank_sd_over_lowest":0.4,"n_curves":3}'), P1 = list(level = "not_assessed", needs_missing = "samples")))
  v <- ss_view(sd_ok, mk_rows(pat), 7, "frequentist", keys)
  expect_identical(v$status, "ok")
  expect_identical(v$cards$id[1], "L4")
  expect_identical(v$cards$key[v$cards$id == "L4"], "blank_sd_over_lowest = 0.4")
  expect_identical(v$cards$needs[v$cards$id == "P1"], "samples")
  expect_identical(v$cards$level[2], "not_assessed")
  expect_identical(v$rule_version, "cards-1.1")
  expect_equal(nrow(v$cards), length(ids))
  # drawn by the existing strip without a report
  h <- as.character(cs_strip(v, NULL))
  expect_match(h, "1 detected or indicated")
  expect_match(h, "Rules cards-1.1")
})

test_that("another curve or method does not pick up these rows", {
  pat <- mk_pat(7, "frequentist")
  expect_identical(ss_view(sd_ok, mk_rows(pat), 8, "frequentist", keys)$status, "no_curve")
  expect_identical(ss_view(sd_ok, mk_rows(pat), 7, "bayesian", keys)$status, "no_curve")
})

test_that("states without rows say why, in words", {
  none <- list(runs = list(current = NULL), curve_status = NULL, text = list(headline = "Not checked yet", detail = "Run the check.", severity = "info"))
  v <- ss_view(none, NULL, 7, "frequentist", keys)
  expect_identical(v$status, "no_report"); expect_match(v$message, "Not checked yet")
  nf <- sd_ok; nf$curve_status$status <- "no_fit"
  expect_match(ss_view(nf, mk_rows(mk_pat(9, "frequentist")), 7, "frequentist", keys)$message, "no stored fit")
  expect_identical(ss_view(NULL, NULL, 7, "frequentist", keys)$status, "no_report")
})

test_that("the unit-level result is in the group banner once, not on the curve", {
  gj <- '{"patterns":{"L4":{"level":"detected","reason":"blank spread is large"},"L5":{"level":"not_detected","reason":"x"},"L8":{"level":"not_assessed","reason":"y"}}}'
  v <- ss_view(sd_ok, mk_rows(mk_pat(7, "frequentist"), gj), 7, "frequentist", keys)
  expect_identical(v$cards$level[v$cards$id == "L4"], "not_detected")   # the curve carries only its own verdict
  b <- as.character(ss_group_banner(v$group, NULL))
  expect_match(b, "Judged on the whole fit group"); expect_match(b, "L4"); expect_match(b, "blank spread is large")
  expect_false(grepl("L5|L8", b))
  expect_null(ss_group_banner(NULL)); expect_null(ss_group_banner(list(L5 = list(level = "not_detected"))))
})

test_that("the module reads the curve's rows only when the strip is on, and shows the banner", {
  reads <- 0L
  gj <- '{"patterns":{"L4":{"level":"indicated","reason":"unit result"}}}'
  testServer(cardStripStoredServer, args = list(pool = NULL,
      scope = reactive(list(study = "s", experiment = "e", project_id = 1L)),
      curve_id = reactive("7"), method = reactive("frequentist"), enabled = function() TRUE,
      read_status = function(...) sd_ok, read_keys = function(...) keys,
      read_rows = function(pool, run_id, curve_ids) { reads <<- reads + 1L; expect_identical(curve_ids, 7); mk_rows(mk_pat(7, "frequentist"), gj) },
      cards = function() NULL, help_id = NULL), {
    session$flushReact()
    h <- paste(output$strip$html)
    expect_match(h, "Pattern cards for this curve"); expect_match(h, "Judged on the whole fit group")
    expect_equal(reads, 1L)
  })
  testServer(cardStripStoredServer, args = list(pool = NULL,
      scope = reactive(list(study = "s", experiment = "e", project_id = 1L)),
      curve_id = reactive("7"), method = reactive("frequentist"), enabled = function() FALSE,
      read_status = function(...) stop("must not read"), cards = function() NULL, help_id = NULL), {
    session$flushReact()
    expect_null(output$strip$html)
  })
})

test_that("the card text is read from the stored library of the run's rule version", {
  asked <- character(0)
  lib <- list(L4 = list(id = "L4", title = "Blank spread from the library", end = "lower", summary = "s", first_checks = list("c1", "c2"),
                        signature = "sig", rows = list(in_brief = "brief", mechanisms = list(), distinguish = list(), ispi_shows = "x", response = list()),
                        detector = list(assess = "auto"), references = list()))
  testServer(cardStripStoredServer, args = list(pool = NULL,
      scope = reactive(list(study = "s", experiment = "e", project_id = 1L)),
      curve_id = reactive("7"), method = reactive("frequentist"), enabled = function() TRUE,
      read_status = function(...) sd_ok, read_keys = function(...) keys,
      read_rows = function(...) mk_rows(mk_pat(7, "frequentist", list(L4 = list(level = "detected", evidence_json = '{"n":1}')))),
      read_cards = function(pool, rv) { asked <<- c(asked, rv); lib }, help_id = NULL), {
    session$flushReact()
    expect_match(paste(output$strip$html), "Blank spread from the library")
  })
  expect_true(length(asked) >= 1L && all(asked == "cards-1.1"))
})
