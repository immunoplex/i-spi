# =============================================================================
# test-stored-diagnostics.R
# Tests for stored_diagnostics.R: the pure functions (staleness, job matching, status, words,
# JSON shaping). The SELECT readers are exercised against a database by the check at the end,
# which is skipped when there is none.
# Run: testthat::test_file("src/test-stored-diagnostics.R")
# =============================================================================

for (f in c("compute_queue_view.R", "stored_diagnostics.R")) {
  if (!exists(c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status")[[f]])) {
    cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
    hit <- cand[file.exists(cand)][1]
    if (is.na(hit)) stop("cannot find ", f)
    source(hit)
  }
}
library(testthat)

t0 <- as.POSIXct("2026-12-15 10:00:00", tz = "UTC")
run <- function(...) utils::modifyList(list(run_id = 1, is_current = TRUE, status = "ok", error = NA_character_,
  fits_latest_at = t0, fits_row_count = 100, settings_latest_at = t0 - 60, settings_row_count = 5,
  rule_version = "cards-1.0"), list(...))
now <- function(...) utils::modifyList(list(fits_latest_at = t0, fits_row_count = 100,
  settings_latest_at = t0 - 60, settings_row_count = 5), list(...))
cs <- function(...) data.frame(curve_id = c(1, 1, 2, 2), method = rep(c("bayesian", "frequentist"), 2),
                               status = c(...), stringsAsFactors = FALSE)
all_avail <- cs("available", "available", "available", "available")

test_that("a run that saw the same fits, settings and rules is fresh", {
  s <- sd_staleness(run(), now(), "cards-1.0")
  expect_false(s$stale); expect_length(s$reasons, 0)
})

test_that("changed fits, settings or rules each make it stale, and say which", {
  expect_equal(sd_staleness(run(), now(fits_row_count = 101))$reasons, "fits")
  expect_equal(sd_staleness(run(), now(fits_latest_at = t0 + 5))$reasons, "fits")
  expect_equal(sd_staleness(run(), now(settings_row_count = 6))$reasons, "settings")      # a mask saved
  expect_equal(sd_staleness(run(), now(settings_latest_at = t0))$reasons, "settings")     # a setting edited
  expect_equal(sd_staleness(run(), now(), "cards-1.1")$reasons, "rules")
  expect_equal(sd_staleness(run(), now(fits_row_count = 1, settings_row_count = 9), "cards-1.1")$reasons, c("fits", "settings", "rules"))
})

test_that("an unreadable stamp is never read as fresh", {
  expect_true(is.na(sd_staleness(run(), NULL)$stale))
  expect_true(is.na(sd_staleness(NULL, now())$stale))
  st <- sd_status(all_avail, list(current = run(), latest = run()), sd_staleness(run(), NULL))
  expect_equal(st$base, "unknown")
})

test_that("time stamps compare to the millisecond, so database microseconds do not make a run stale", {
  expect_false(sd_staleness(run(fits_latest_at = t0 + 0.0004), now())$stale)
  expect_true(sd_staleness(run(fits_latest_at = t0 + 0.01), now())$stale)
  expect_false(sd_staleness(run(settings_latest_at = as.POSIXct(NA, tz = "UTC"), settings_row_count = 0),
                            now(settings_latest_at = as.POSIXct(NA, tz = "UTC"), settings_row_count = 0))$stale)
})

jb <- function(id, curves, st = "patterns", progress = "0/0") list(job_id = id, script_type = st, curve_ids = as.list(curves),
                                                                   created_at = "2026-12-15T10:00:00.000000+00:00", progress = progress)

test_that("a patterns job concerns an experiment when it shares a curve; fit jobs never count", {
  snap <- list(running = list(jb("r", c(9, 10))), queued = list(jb("q", c(2, 3)), jb("f", c(1), "bayesian")))
  expect_equal(sd_find_job(snap, c(1, 2))$state, "queued")
  expect_equal(sd_find_job(snap, c(1, 2))$job$job_id, "q")
  expect_equal(sd_find_job(snap, c(10))$state, "running")
  expect_null(sd_find_job(snap, c(1)))                       # job f is a fit job, not a check
  expect_null(sd_find_job(list(running = list(), queued = list()), c(1)))
  snap2 <- list(running = list(jb("r", c(1))), queued = list(jb("q", c(1))))
  expect_equal(sd_find_job(snap2, 1)$state, "running")       # running beats queued
})

test_that("no fit, not checked, failed, stale, fresh: the base state", {
  none <- list(current = NULL, latest = NULL)
  expect_equal(sd_status(cs("no_fit", "no_fit", "no_fit", "no_fit"), none)$base, "no_fit")
  expect_equal(sd_status(cs("not_evaluated", "no_fit", "no_fit", "no_fit"), none)$base, "not_checked")
  failed <- list(current = NULL, latest = run(status = "failed", is_current = FALSE, error = "boom"))
  st <- sd_status(cs("not_evaluated", "no_fit", "no_fit", "no_fit"), failed)
  expect_equal(st$base, "failed"); expect_equal(st$error, "boom")
  ok <- list(current = run(), latest = run())
  expect_equal(sd_status(all_avail, ok, sd_staleness(run(), now(), "cards-1.0"))$base, "fresh")
  stl <- sd_status(all_avail, ok, sd_staleness(run(), now(settings_row_count = 6)))
  expect_equal(stl$base, "stale"); expect_equal(stl$reasons, "settings")
  # a current run that predates a new fit on some curve: stale on fits AND some curves unchecked
  p <- sd_status(cs("available", "not_evaluated", "available", "no_fit"), ok, sd_staleness(run(), now(), "cards-1.0"))
  expect_equal(p$base, "fresh"); expect_true(p$partial)
})

test_that("the job is reported next to the base state, with its place in the queue", {
  snap <- list(running = list(), queued = list(jb("q1", c(50)), jb("q", c(1, 2)), jb("q3", c(60))))
  snap$queued <- queue_order(snap$queued)
  st <- sd_status(cs("not_evaluated", "no_fit", "no_fit", "no_fit"), list(current = NULL, latest = NULL), NULL, snap, c(1, 2))
  expect_equal(st$base, "not_checked"); expect_equal(st$job$state, "queued"); expect_equal(st$job$pos, 2L); expect_equal(st$job$total, 3L)
  txt <- sd_status_text(st)
  expect_match(txt$detail, "queued"); expect_match(txt$detail, "2 of 3")
  run_snap <- list(running = list(jb("r", c(1), progress = "1/4")), queued = list())
  st2 <- sd_status(all_avail, list(current = run(), latest = run()), sd_staleness(run(), now(fits_row_count = 9)), run_snap, c(1))
  expect_equal(st2$base, "stale"); expect_equal(st2$job$state, "running")
  expect_match(sd_status_text(st2)$detail, "checking it now \\(1/4 curves\\)")
  # the queue could not be read: say nothing about a job rather than "none"
  st3 <- sd_status(all_avail, list(current = run(), latest = run()), sd_staleness(run(), now(fits_row_count = 9)), NULL, c(1))
  expect_false(st3$queue_known); expect_null(st3$job)
})

test_that("every state has words, and a stale one asks for a confirmation only when nothing is running", {
  tx <- function(base, ...) sd_status_text(modifyList(list(base = base, reasons = character(), job = NULL, partial = FALSE, error = NA_character_), list(...)))
  for (b in c("no_fit", "not_checked", "failed", "unknown", "stale", "fresh")) {
    t <- tx(b, reasons = "fits"); expect_true(nzchar(t$headline)); expect_true(t$severity %in% c("ok", "info", "warn", "none"))
  }
  expect_match(tx("stale", reasons = c("fits", "settings"))$detail, "the fits and the settings or masking")
  expect_match(tx("stale", reasons = "settings")$detail, "Confirm a recheck")
  expect_false(grepl("Confirm a recheck", tx("stale", reasons = "settings", job = list(state = "queued", job = list(), pos = 1L, total = 1L))$detail))
  expect_match(tx("failed", error = "no stored fits")$detail, "no stored fits")
  expect_match(tx("not_checked")$detail, "Run the check")
})

test_that("group_json is parsed, and a group stored before the unit patterns existed has none", {
  g <- sd_group_json('{"antigen":"A","patterns":{"L4":{"level":"detected","evidence":{"n_curves":3}}}}')
  expect_equal(g$patterns$L4$level, "detected"); expect_equal(g$patterns$L4$evidence$n_curves, 3L)
  expect_null(sd_group_json('{"antigen":"A"}')$patterns)
  expect_null(sd_group_json(NA_character_)); expect_null(sd_group_json("not json"))
})

test_that("a curve finds its group by its own method and fit job", {
  rows <- list(curve = data.frame(curve_id = c(1, 2), method = "bayesian", fit_job_id = c("J1", "J2"), multiplate_group_id = "g", stringsAsFactors = FALSE),
               group = data.frame(multiplate_group_id = "g", method = "bayesian", fit_job_id = c("J1", "J2"),
                                  group_json = c('{"antigen":"one"}', '{"antigen":"two"}'), stringsAsFactors = FALSE))
  expect_equal(sd_group_of_curve(rows, 1, "bayesian")$antigen, "one")
  expect_equal(sd_group_of_curve(rows, 2, "bayesian")$antigen, "two")
  expect_null(sd_group_of_curve(rows, 2, "frequentist"))
  expect_null(sd_group_of_curve(rows, 99, "bayesian"))
})

test_that("one fit job holds many groups: a curve gets the group of its own multiplate group, never the first", {
  rows <- list(curve = data.frame(curve_id = c(1, 2, 3), method = "bayesian", fit_job_id = "J1",
                                  multiplate_group_id = c("gB", "gA", NA), stringsAsFactors = FALSE),
               group = data.frame(multiplate_group_id = c("gA", "gB"), method = "bayesian", fit_job_id = "J1",
                                  group_json = c('{"antigen":"A"}', '{"antigen":"B"}'), stringsAsFactors = FALSE))
  expect_equal(sd_group_of_curve(rows, 1, "bayesian")$antigen, "B")
  expect_equal(sd_group_of_curve(rows, 2, "bayesian")$antigen, "A")
  expect_null(sd_group_of_curve(rows, 3, "bayesian"))      # no multiplate group known: no guess
})

test_that("the app keeps no list of settings of its own: the lists come from the published library", {
  expect_false(exists("SD_SETTINGS"))
  expect_true(is.function(sd_fetch_settings_lists))
})

test_that("a fit setting changed after the latest fit means the fits need a refit, not that the check is stale", {
  s <- sd_staleness(run(), now(fit_settings_latest_at = t0 + 100), "cards-1.0")
  expect_false(s$stale); expect_true(s$fit_behind)
  expect_false(sd_staleness(run(), now(fit_settings_latest_at = t0 - 100), "cards-1.0")$fit_behind)   # set before the fit
  expect_false(sd_staleness(run(), now(fit_settings_latest_at = as.POSIXct(NA, tz = "UTC")), "cards-1.0")$fit_behind)   # never set
  st <- sd_status(all_avail, list(current = run(), latest = run()), s)
  expect_equal(st$base, "fresh"); expect_true(st$fit_behind)
  txt <- sd_status_text(st)
  expect_match(txt$detail, "refit"); expect_equal(txt$severity, "info")
  expect_false(grepl("refit", sd_status_text(sd_status(all_avail, list(current = run(), latest = run()), sd_staleness(run(), now(), "cards-1.0")))$detail))
  # the unknown comparison says nothing about the fits
  expect_true(is.na(sd_staleness(run(), NULL)$fit_behind))
})
