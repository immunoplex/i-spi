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

test_that("queue_is_patterns is TRUE only for a patterns job", {
  expect_true(queue_is_patterns(job("a", t1, "patterns")))
  expect_true(queue_is_patterns(job("a", t1, "Patterns", "low")))
  expect_false(queue_is_patterns(job("a", t1, "frequentist")))
  expect_false(queue_is_patterns(job("a", t1, "weights_bayesian")))
  expect_false(queue_is_patterns(list(job_id = "a")))
})

# a stand-in for the compute API client that records what it is asked
fake_client <- function(running = list(), queued = list(), total = NULL, fail = FALSE) {
  calls <- list()
  list(
    calls = function() calls,
    list_jobs = function(status = NULL, limit = NULL, study = NULL) {
      calls[[length(calls) + 1L]] <<- list(status = status, limit = limit)
      if (fail) stop("API down")
      switch(status, running = list(jobs = running, total = length(running)),
                     queued  = list(jobs = queued,  total = total %||% length(queued)))
    })
}

test_that("queue_snapshot asks for the full page, orders the queued jobs and keeps the service's total", {
  cl <- fake_client(running = list(job("R", t1)),
                    queued  = list(job("P", t1, "patterns", "low"), job("F2", t3), job("F1", t2)), total = 7L)
  s <- queue_snapshot(cl)
  expect_equal(ids(s$running), "R")
  expect_equal(ids(s$queued), c("F1", "F2", "P"))
  expect_equal(s$queued_total, 7L)
  expect_s3_class(s$at, "POSIXct")
  expect_true(all(vapply(cl$calls(), function(k) identical(k$limit, QUEUE_LIST_LIMIT), logical(1))))
  expect_equal(sort(vapply(cl$calls(), function(k) k$status, character(1))), c("queued", "running"))
})

test_that("queue_snapshot: total never undercounts the listing; an API failure gives an empty snapshot", {
  s <- queue_snapshot(fake_client(queued = list(job("a", t1), job("b", t2)), total = 1L))
  expect_equal(s$queued_total, 2L)
  e <- queue_snapshot(fake_client(fail = TRUE))
  expect_equal(length(e$running), 0L); expect_equal(length(e$queued), 0L); expect_equal(e$queued_total, 0L)
})

# --- guards: the two modules must use the helpers (they are closures, so they are read as text) ---
src_text <- function(f) {
  cand <- c(f, file.path("src", f), file.path("../..", f), file.path("../../../src", f))
  hit <- cand[file.exists(cand)][1]
  if (is.na(hit)) skip(paste("cannot find", f))
  paste(readLines(hit, warn = FALSE), collapse = "\n")
}

test_that("both modules fetch and order the queue through the helpers", {
  for (f in c("std_curve_calc_module.R", "std_curve_weights_module.R")) {
    s <- src_text(f)
    expect_match(s, "fetch_queue_view <- function\\(\\) queue_snapshot\\(api\\(\\)\\)", info = f)
    expect_match(s, "queue_split\\(queued\\)", info = f)
    expect_match(s, "queue_approach_label\\(x\\)", info = f)
    expect_false(grepl("queued\\[order\\(key\\)\\]", s), info = paste(f, "still sorts by creation time alone"))
  }
})

test_that("the calculation module's resume skips patterns jobs and its position uses the two-queue order", {
  s <- src_text("std_curve_calc_module.R")
  expect_match(s, "if \\(queue_is_patterns\\(j\\)\\) next")
  expect_match(s, "queue_position\\(st, job_api\\(\\)\\$list_jobs")
  expect_equal(length(gregexpr("limit = QUEUE_LIST_LIMIT", s, fixed = TRUE)[[1]]) >= 4L, TRUE)
})

test_that("app.R sources the helper after the API client", {
  s <- src_text("app.R")
  a <- regexpr('source\\("compute_api_client.R"', s); b <- regexpr('source\\("compute_queue_view.R"', s)
  expect_true(a > 0 && b > a)
})
