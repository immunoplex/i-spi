# =============================================================================
# test-stored-postfit.R
# Tests for stored_postfit.R: the notice after a fit job (from stored rows) and the wait for it.
# Run: testthat::test_file("src/test-stored-postfit.R")
# =============================================================================

.sp_find <- function(f) { cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
  h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
library(testthat)
for (f in c("compute_queue_view.R", "stored_diagnostics.R", "fit_diagnostics_findings.R", "fit_diagnostics_report.R",
            "pattern_engine.R", "stored_postfit.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status", fit_diagnostics_findings.R = "FD_PATTERN_KEYS",
           fit_diagnostics_report.R = ".fd_key_evidence", pattern_engine.R = "PATTERN_IDS", stored_postfit.R = "spf_notice")[[f]]
  if (!exists(chk)) source(.sp_find(f))
}

pat <- function(curve, pattern, level, method = "frequentist")
  data.frame(curve_id = curve, method = method, pattern = pattern, level = level, stringsAsFactors = FALSE)
fnd <- function(curve, finding, severity, card = NA_character_, short = NA_character_, method = "frequentist")
  data.frame(curve_id = curve, method = method, finding = finding, severity = severity, card = card, short_message = short, stringsAsFactors = FALSE)
nogrp <- data.frame(multiplate_group_id = character(), group_json = character(), stringsAsFactors = FALSE)

test_that("nothing to say gives NULL", {
  expect_null(spf_notice(list(pattern = pat(1:3, "P1", "not_detected"), finding = fnd(1, "x", "info"), group = nogrp)))
  expect_null(spf_notice(list(pattern = NULL, finding = NULL, group = NULL)))
})

test_that("detected patterns are counted per plate fit, ordered by pattern id; indicated is not counted", {
  p <- rbind(pat(1:3, "L4", "detected"), pat(1:2, "P5", "detected"), pat(1, "L3", "indicated"), pat(1, "L1", "detected"))
  n <- spf_notice(list(pattern = p, finding = fnd(1, "x", "info"), group = nogrp))
  expect_identical(n$severity, "warning")
  expect_identical(n$text, "2 patterns need attention: P5 x 2, L4 x 3. Open Fit diagnostics.")
})

test_that("a pattern judged only on the fit group is counted once per group", {
  g <- data.frame(multiplate_group_id = c("a", "b"), group_json = c('{"patterns":{"L8":{"level":"detected"},"L4":{"level":"detected"}}}',
                                                                   '{"patterns":{"L8":{"level":"detected"}}}'), stringsAsFactors = FALSE)
  n <- spf_notice(list(pattern = pat(1, "L4", "detected"), finding = NULL, group = g))
  expect_match(n$text[1], "L4 x 1"); expect_match(n$text[1], "L8 x 2")      # L4 stays the curve count, not also a group count
})

test_that("warnings no fired pattern covers are added as 'Also', at most three", {
  f <- rbind(fnd(1, "sampler", "warn", short = "Sampler did not converge."), fnd(1, "plates", "warn", card = "L4", short = "Few plates."),
             fnd(1, "a", "warn", short = "A."), fnd(1, "b", "warn", short = "B."), fnd(1, "c", "warn", short = "C."))
  n <- spf_notice(list(pattern = pat(1, "L4", "detected"), finding = f, group = nogrp))
  expect_length(n$text, 2)
  expect_match(n$text[2], "^Also: Sampler did not converge. A. B. \\(and 1 more\\)$")
  expect_false(grepl("Few plates", n$text[2]))                         # covered by the fired L4
})

test_that("with no pattern, the warnings are listed by plate fits and method; an error makes it an error", {
  f <- rbind(fnd(1:3, "sampler", "warn", short = "Sampler did not converge."), fnd(2, "scale", "error", short = "Wrong scale.", method = "bayesian"))
  n <- spf_notice(list(pattern = pat(1, "P1", "not_detected"), finding = f, group = nogrp))
  expect_identical(n$severity, "error")
  expect_identical(n$text, c("1 plate fit, bayesian: Wrong scale.", "3 plate fits, frequentist: Sampler did not converge."))
})

sdx <- function(base, reasons = character(), job = NULL, has_run = TRUE)
  list(status = list(base = base, reasons = reasons, job = job), runs = list(current = if (has_run) data.frame(run_id = 1) else NULL))

test_that("the wait: ready when the stored check is current for the fits, waiting while a job is queued, else given up", {
  expect_identical(spf_step(sdx("fresh"))$state, "ready")
  expect_identical(spf_step(sdx("stale", "settings"))$state, "ready")      # settings staleness does not hold the notice back
  expect_identical(spf_step(sdx("stale", "fits", job = list(state = "queued")))$state, "waiting")
  expect_identical(spf_step(sdx("stale", "fits", job = list(state = "running")))$state, "waiting")
  expect_identical(spf_step(sdx("not_checked", has_run = FALSE, job = list(state = "queued")))$state, "waiting")
  a <- spf_step(sdx("stale", "fits")); expect_identical(a$state, "idle"); expect_equal(a$idle, 1L)
  b <- spf_step(sdx("stale", "fits"), idle = 2L); expect_identical(b$state, "gave_up")
  expect_identical(spf_step(sdx("stale", "fits", job = list(state = "queued")), idle = 2L)$idle, 0L)   # a job resets the count
})
