# =============================================================================
# test-stored-overview.R
# Tests for stored_overview.R: the overview grid built from stored rows.
# Run: testthat::test_file("src/test-stored-overview.R")
# =============================================================================

.so_find <- function(f) { cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
  h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
library(testthat); library(shiny)
for (f in c("compute_queue_view.R", "stored_diagnostics.R", "diagnostics_overview.R", "fit_diagnostics_findings.R",
            "fit_diagnostics_report.R", "pattern_engine.R", "card_strip.R", "stored_strip.R", "stored_overview.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status", diagnostics_overview.R = "ov_long",
           fit_diagnostics_findings.R = "FD_PATTERN_KEYS", fit_diagnostics_report.R = ".fd_key_evidence",
           pattern_engine.R = "PATTERN_IDS", card_strip.R = "cs_strip", stored_strip.R = "ss_view",
           stored_overview.R = "ov_long_stored")[[f]]
  if (!exists(chk)) source(.so_find(f))
}

keys <- c(L4 = "blank_sd_over_lowest")
# two plate fits of one group (curves 1 and 2, frequentist), one curve (3) of another group, bayesian has curve 1 only
ov <- list(
  curve = data.frame(curve_id = c(1, 2, 3, 1), method = c("frequentist", "frequentist", "frequentist", "bayesian"),
                     fit_job_id = c("J1", "J1", "J1", "J2"), multiplate_group_id = c("gA", "gA", "gB", "gA"),
                     plate = c("p1", "p2", "p3", "p1"), stringsAsFactors = FALSE),
  group = data.frame(multiplate_group_id = c("gA", "gB", "gA"), method = c("frequentist", "frequentist", "bayesian"),
                     fit_job_id = c("J1", "J1", "J2"), antigen = c("agA", "agB", "agA"), feature = c("f", "f", "f"),
                     source = c("s1", "s2", "s1"), stringsAsFactors = FALSE),
  pattern = rbind(
    data.frame(curve_id = c(1, 2), method = "frequentist", pattern = "L4", level = c("detected", "not_detected"),
               reason = c("spread", "ok"), needs_missing = NA_character_,
               evidence_json = c('{"blank_sd_over_lowest":0.4}', NA), stringsAsFactors = FALSE),
    data.frame(curve_id = 1, method = "frequentist", pattern = "P1", level = "not_assessed", reason = "no samples",
               needs_missing = "samples", evidence_json = NA, stringsAsFactors = FALSE),
    data.frame(curve_id = 2, method = "frequentist", pattern = "P1", level = "not_assessed", reason = "no samples",
               needs_missing = "samples", evidence_json = NA, stringsAsFactors = FALSE)),
  finding = data.frame(curve_id = c(1, 3), method = "frequentist", finding = c("eligibility", "eligibility"),
                       severity = c("warn", "info"), card = NA_character_, message = "m", short_message = c("few plates", "few plates"),
                       stringsAsFactors = FALSE))

test_that("the long table has one row per plate fit and column, with labels from the group and plate", {
  l <- ov_long_stored(ov, keys, function(x) toupper(x))
  expect_setequal(unique(l$col_id), c("P1", "L4", "eligibility"))
  expect_equal(length(unique(l$row_key)), 4L)                       # curve 1 appears once per method
  r <- l[l$curve_id == "3" & l$col_id == "L4", ]
  expect_identical(r$antigen, "agB"); expect_identical(r$source, "S2"); expect_identical(r$plate, "p3")
  expect_identical(r$level, "not_assessed")                          # no stored row for curve 3: said, not "fine"
  expect_match(r$reason, "no result")
  expect_true(all(c("unit", "curve_id", "plate", "method", "antigen", "feature", "source", "row_label", "row_key",
                    "col_id", "group", "level", "key", "reason", "needs") %in% names(l)))
})

test_that("each cell is the curve's own verdict, with the key number and needs", {
  l <- ov_long_stored(ov, keys)
  a <- l[l$curve_id == "1" & l$method == "frequentist", ]
  expect_identical(a$level[a$col_id == "L4"], "detected")
  expect_identical(a$key[a$col_id == "L4"], "blank_sd_over_lowest = 0.4")
  expect_identical(a$needs[a$col_id == "P1"], "samples")
  expect_identical(l$level[l$curve_id == "2" & l$col_id == "L4"], "not_detected")
  expect_identical(l$group[l$col_id == "P1"][1], "upper"); expect_identical(l$group[l$col_id == "L4"][1], "lower")
})

test_that("a finding no card claims is a quality column: warn indicates, others do not", {
  l <- ov_long_stored(ov, keys)
  q <- l[l$col_id == "eligibility" & l$method == "frequentist", ]
  expect_identical(q$group[1], "quality")
  expect_identical(q$level[q$curve_id == "1"], "indicated"); expect_identical(q$level[q$curve_id == "3"], "not_detected")
  expect_identical(q$reason[q$curve_id == "1"], "few plates")
})

test_that("the shared grid code draws it, and states without rows are said in words", {
  l <- ov_long_stored(ov, keys)
  sd <- list(runs = list(current = list(run_id = 1)), text = list(headline = "Checked", detail = "", severity = "ok"))
  h <- as.character(ov_view_stored(sd, l, brief = list(L4 = list(title = "Blank spread", in_brief = "x"))))
  expect_match(h, "Blank spread"); expect_match(h, "4 plate fits in the stored check")
  none <- list(runs = list(current = NULL), text = list(headline = "Not checked yet", detail = "Run the check.", severity = "info"))
  expect_match(as.character(ov_view_stored(none, NULL)), "Not checked yet")
  expect_match(as.character(ov_view_stored(NULL, NULL)), "could not be read")
  expect_null(ov_long_stored(list(curve = data.frame()), keys))
})

test_that("the module reads only when Build overview is pressed", {
  reads <- 0L
  testServer(diagOverviewStoredServer, args = list(pool = NULL,
      scope = reactive(list(study = "s", experiment = "e", project_id = 1L)),
      read_status = function(...) list(runs = list(current = list(run_id = 1, rule_version = "cards-1.1")),
                                       text = list(headline = "Checked", detail = "", severity = "ok")),
      read_overview = function(...) { reads <<- reads + 1L; ov }, read_keys = function(...) keys, cards = function() NULL), {
    session$flushReact()
    expect_match(paste(output$view$html), "Press Build overview"); expect_equal(reads, 0L)
    session$setInputs(build = 1, only_findings = FALSE, keep_unassessed = FALSE)
    expect_equal(reads, 1L); expect_match(paste(output$view$html), "plate fits in the stored check")
  })
})
