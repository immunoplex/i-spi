# =============================================================================
# test-stored-status.R
# Tests for stored_status_module.R: which curves a recompute names, when the button is offered,
# what is sent, and that the module sends nothing until the user confirms.
# Run: testthat::test_file("src/test-stored-status.R")
# =============================================================================

for (f in c("compute_queue_view.R", "stored_diagnostics.R", "stored_status_module.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status",
           stored_status_module.R = "ssm_recompute_ids")[[f]]
  if (!exists(chk)) {
    cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
    hit <- cand[file.exists(cand)][1]
    if (is.na(hit)) stop("cannot find ", f)
    source(hit)
  }
}
library(testthat)
library(shiny)

cs_mixed <- data.frame(curve_id = c(3, 3, 1, 1, 2, 2), method = rep(c("bayesian", "frequentist"), 3),
                       status = c("available", "no_fit", "no_fit", "no_fit", "not_evaluated", "available"),
                       stringsAsFactors = FALSE)
mk_sd <- function(base = "stale", job = NULL, cs = cs_mixed)
  list(status = list(base = base, job = job, reasons = "settings", partial = FALSE, error = NA_character_),
       text = list(headline = "Out of date", detail = "x", severity = "warn"), curve_status = cs)

test_that("a recompute names the curves that have a fit, sorted and whole", {
  expect_identical(ssm_recompute_ids(cs_mixed), c(2L, 3L))
  expect_identical(ssm_recompute_ids(NULL), integer(0))
  expect_identical(ssm_recompute_ids(cs_mixed[cs_mixed$status == "no_fit", ]), integer(0))
})

test_that("the button is offered only with a fit and no waiting job", {
  expect_true(ssm_can_recompute(mk_sd("stale")))
  expect_true(ssm_can_recompute(mk_sd("fresh")))
  expect_false(ssm_can_recompute(mk_sd("stale", job = list(state = "queued"))))
  expect_false(ssm_can_recompute(mk_sd("no_fit")))
  expect_false(ssm_can_recompute(mk_sd("stale", cs = cs_mixed[cs_mixed$status == "no_fit", ])))
  expect_false(ssm_can_recompute(NULL))
})

test_that("the job is a forced patterns job with the recompute trigger", {
  got <- NULL
  api <- list(submit_job = function(...) { got <<- list(...); list(job_id = "j1") })
  ssm_submit_recompute(api, c(2L, 3L))
  expect_identical(got$script_type, "patterns")
  expect_identical(got$curve_ids, c(2L, 3L))
  expect_identical(got$params, list(trigger = "recompute", force = TRUE))
})

test_that("patterns is an accepted script type of the API client", {
  if (!exists("VALID_SCRIPTS")) {
    cand <- c("compute_api_client.R", "src/compute_api_client.R", "../../compute_api_client.R")
    hit <- cand[file.exists(cand)][1]
    skip_if(is.na(hit)); source(hit)
  }
  expect_true("patterns" %in% VALID_SCRIPTS)
})

test_that("nothing is sent until the user confirms, then one job goes out", {
  sent <- list()
  api <- list(submit_job = function(...) { sent[[length(sent) + 1L]] <<- list(...); list(job_id = "j1") },
              list_jobs = function(...) list(jobs = list(), total = 0))
  testServer(storedStatusServer,
    args = list(scope = reactive(list(study = "s", experiment = "e", project_id = 1L)), pool = NULL,
                api = function() api, read = function(...) mk_sd("stale")), {
      session$flushReact()
      expect_match(paste(output$banner$html), "Out of date")
      expect_match(paste(output$action$html), "Recompute")
      session$setInputs(recompute = 1)
      expect_length(sent, 0)                       # the dialog only asks
      session$setInputs(confirm = 1)
      expect_length(sent, 1)
      expect_identical(sent[[1]]$script_type, "patterns")
      expect_identical(sent[[1]]$curve_ids, c(2L, 3L))
    })
})

test_that("a refused submit is shown and does not crash", {
  api <- list(submit_job = function(...) stop("HTTP 503"), list_jobs = function(...) list(jobs = list(), total = 0))
  testServer(storedStatusServer,
    args = list(scope = reactive(list(study = "s", experiment = "e", project_id = 1L)), pool = NULL,
                api = function() api, read = function(...) mk_sd("stale")), {
      session$flushReact()
      session$setInputs(recompute = 1); session$setInputs(confirm = 1)
      expect_match(paste(output$banner$html), "Not sent")
    })
})

test_that("no button without a compute client, and a read error is said in words", {
  testServer(storedStatusServer,
    args = list(scope = reactive(list(study = "s", experiment = "e", project_id = 1L)), pool = NULL,
                api = NULL, read = function(...) mk_sd("stale")), {
      session$flushReact()
      expect_null(output$action$html)
    })
  testServer(storedStatusServer,
    args = list(scope = reactive(list(study = "s", experiment = "e", project_id = 1L)), pool = NULL,
                api = NULL, read = function(...) stop("db down")), {
      session$flushReact()
      expect_match(paste(output$banner$html), "could not be read")
    })
})
