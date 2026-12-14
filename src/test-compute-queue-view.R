# =============================================================================
# test-compute-queue-view.R
# -----------------------------------------------------------------------------
# Tests for compute_queue_view.R (pure functions: no Shiny, no database, no API).
# Run: testthat::test_file("src/test-compute-queue-view.R")
# =============================================================================

if (!exists("queue_order")) {
  cand <- c("compute_queue_view.R", "src/compute_queue_view.R",
            "../../compute_queue_view.R", "../../../src/compute_queue_view.R")
  hit <- cand[file.exists(cand)][1]
  if (is.na(hit)) stop("cannot find compute_queue_view.R; edit the path in this test")
  source(hit)
}

library(testthat)

# a job record as GET /jobs returns it (the fields the helpers read)
job <- function(id, created, script_type = "frequentist", queue = NULL) {
  j <- list(job_id = id, created_at = created, script_type = script_type)
  if (!is.null(queue)) j$queue <- queue
  j
}
ids <- function(jobs) vapply(jobs, function(j) j$job_id, character(1))

t1 <- "2026-12-14T10:00:00.000000+00:00"
t2 <- "2026-12-14T10:05:00.000000+00:00"
t3 <- "2026-12-14T10:10:00.000000+00:00"
t4 <- "2026-12-14T10:15:00.000000+00:00"

test_that("queue_of_job reads the queue field, and falls back on script_type for an older service", {
  expect_equal(queue_of_job(job("a", t1, queue = "low")), "low")
  expect_equal(queue_of_job(job("a", t1, "patterns", queue = "fit")), "fit")   # the field wins
  expect_equal(queue_of_job(job("a", t1, "patterns")), "low")                  # no field: patterns is low
  expect_equal(queue_of_job(job("a", t1, "bayesian")), "fit")
  expect_equal(queue_of_job(job("a", t1, "weights_bayesian")), "fit")
  expect_equal(queue_of_job(list(job_id = "a")), "fit")                        # nothing to go on
  expect_equal(queue_of_job(job("a", t1, queue = "LOW")), "low")               # case
  expect_equal(queue_of_job(job("a", t1, queue = "weird")), "fit")             # unknown value
})

test_that("fit jobs come before patterns jobs whatever their creation times", {
  q <- list(job("P-early", t1, "patterns", "low"), job("F-late", t4, "frequentist", "fit"),
            job("F-mid", t3, "bayesian", "fit"), job("P-late", t4, "patterns", "low"))
  expect_equal(ids(queue_order(q)), c("F-mid", "F-late", "P-early", "P-late"))
})

test_that("order within a queue is by creation time, however the list arrives", {
  q <- list(job("c", t3), job("a", t1), job("b", t2))
  expect_equal(ids(queue_order(q)), c("a", "b", "c"))
  expect_equal(ids(queue_order(rev(q))), c("a", "b", "c"))
})

test_that("a job with an unreadable time goes last in its queue; ties keep the given order", {
  q <- list(job("x", ""), job("a", t1), job("y", NULL), job("p", t1, "patterns", "low"), job("z", "not a time"))
  expect_equal(ids(queue_order(q)), c("a", "x", "y", "z", "p"))
  tie <- list(job("one", t1), job("two", t1), job("three", t1))
  expect_equal(ids(queue_order(tie)), c("one", "two", "three"))
})

test_that("empty and one-element lists pass through", {
  expect_identical(queue_order(list()), list())
  expect_identical(queue_order(NULL), list())
  one <- list(job("a", t1)); expect_identical(queue_order(one), one)
})

test_that("an older service (no queue field) is ordered the same way", {
  q <- list(job("P", t1, "patterns"), job("F", t2, "frequentist"))
  expect_equal(ids(queue_order(q)), c("F", "P"))
})

test_that("queue_split returns the two queues, each in order", {
  s <- queue_split(list(job("P2", t3, "patterns"), job("F2", t2), job("P1", t1, "patterns"), job("F1", t1)))
  expect_equal(ids(s$fit), c("F1", "F2"))
  expect_equal(ids(s$low), c("P1", "P2"))
  e <- queue_split(list()); expect_equal(length(e$fit), 0L); expect_equal(length(e$low), 0L)
})

test_that("a fit job's position ignores patterns jobs created before it", {
  queued <- list(job("P0", t1, "patterns", "low"), job("F1", t2), job("F2", t3))
  expect_equal(queue_position(job("F2", t3), queued), list(pos = 2L, total = 3L))
  expect_equal(queue_position(job("F1", t2), queued), list(pos = 1L, total = 3L))
})

test_that("a patterns job's position counts every fit job first, then earlier patterns jobs", {
  queued <- list(job("F1", t3), job("P1", t1, "patterns", "low"), job("F2", t4), job("P2", t2, "patterns", "low"))
  expect_equal(queue_position(job("P1", t1, "patterns", "low"), queued)$pos, 3L)
  expect_equal(queue_position(job("P2", t2, "patterns", "low"), queued)$pos, 4L)
})

test_that("a job missing from a truncated listing still gets a position", {
  queued <- list(job("F9", t4), job("F8", t3))
  p <- queue_position(job("F1", t1), queued)           # older than everything listed
  expect_equal(p, list(pos = 1L, total = 3L))
  p2 <- queue_position(job("F10", "2026-12-14T11:00:00+00:00"), queued)
  expect_equal(p2, list(pos = 3L, total = 3L))
})

test_that("queue_position needs a job id and tolerates no queued jobs", {
  expect_null(queue_position(list(), list(job("a", t1))))
  expect_null(queue_position(list(job_id = ""), list()))
  expect_equal(queue_position(job("a", t1), NULL), list(pos = 1L, total = 1L))
})

test_that("queue_parse_time reads the service's timestamps", {
  expect_equal(as.numeric(queue_parse_time("2026-12-14T10:00:00+00:00")), as.numeric(as.POSIXct("2026-12-14 10:00:00", tz = "UTC")))
  expect_equal(as.numeric(queue_parse_time("2026-12-14T10:00:00Z")), as.numeric(as.POSIXct("2026-12-14 10:00:00", tz = "UTC")))
  expect_true(queue_parse_time("2026-12-14T10:00:00.250000+00:00") > queue_parse_time("2026-12-14T10:00:00+00:00"))
  expect_null(queue_parse_time("")); expect_null(queue_parse_time(NULL)); expect_null(queue_parse_time("soon"))
})

test_that("queue_approach_label names every job type, including patterns", {
  expect_equal(queue_approach_label("bayesian"), "Bayesian")
  expect_equal(queue_approach_label("Frequentist"), "Frequentist")
  expect_equal(queue_approach_label("weights_bayesian"), "Weights (Bayesian)")
  expect_equal(queue_approach_label("weights_frequentist"), "Weights (Frequentist)")
  expect_equal(queue_approach_label("patterns"), "Patterns (low priority)")
  expect_equal(queue_approach_label("something_new"), "something_new")
  expect_equal(queue_approach_label(NULL), "?")
  expect_equal(queue_approach_label(""), "?")
})
