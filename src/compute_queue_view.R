# =============================================================================
# compute_queue_view.R  --  pure helpers for the "This compute queue" box
# -----------------------------------------------------------------------------
# The i-spi-compute service keeps TWO Redis queues. Fit jobs (and every job type except
# "patterns") go on the fit queue; "patterns" jobs go on a low-priority queue. A worker asks for
# both keys in that order, so it takes a patterns job only when no other job is waiting. A job
# already running is never interrupted. The true wait order is therefore:
#
#     fit-queue jobs by creation time, THEN low-queue jobs by creation time
#
# not creation time alone. These functions give that order, a job's position in it, and the
# labels, for both the Standard Curve (calculation) module and the Precision Weights module.
# They are pure (no Shiny, no database, no API) so they are tested on their own
# (test-compute-queue-view.R).
#
# A job record from GET /jobs carries `queue` ("fit" or "low"). An older service does not; then
# a job is "low" only when its script_type is "patterns" (what the service would have chosen).
#
# DEPENDS: nothing.
# =============================================================================

if (!exists("%||%", mode = "function"))
  `%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a

# How many jobs the queue box asks the service for (the service's maximum per request).
QUEUE_LIST_LIMIT <- 200L

#' Which queue a job is on: "fit" or "low".
#' @param j one job record (a list from GET /jobs).
queue_of_job <- function(j) {
  q <- tolower(as.character((j$queue %||% "")[1]))
  if (!is.na(q) && q %in% c("fit", "low")) return(q)
  st <- tolower(as.character((j$script_type %||% "")[1]))
  if (!is.na(st) && identical(st, "patterns")) "low" else "fit"
}

#' TRUE for a patterns job. It is never the user's own calibration or weights job, even though
#' it carries the same curve_ids as the fit that queued it.
queue_is_patterns <- function(j) {
  st <- tolower(as.character((j$script_type %||% "")[1]))
  !is.na(st) && identical(st, "patterns")
}

#' ISO-8601 time (as the service writes it) -> POSIXct (UTC), or NULL when it cannot be read.
queue_parse_time <- function(x) {
  x <- as.character((x %||% "")[1])
  if (is.na(x) || !nzchar(x)) return(NULL)
  x2 <- sub("([+-][0-9]{2}):?([0-9]{2})$", "", sub("Z$", "", x))   # the service writes UTC; drop the offset
  t <- suppressWarnings(as.POSIXct(x2, format = "%Y-%m-%dT%H:%M:%OS", tz = "UTC"))
  if (is.na(t)) NULL else t
}

#' Jobs in the order a worker will take them: fit queue first, then low queue, each by creation
#' time (a job whose time cannot be read goes last in its queue; ties keep the order given).
#' @param jobs a list of job records. Returns the same records, reordered.
queue_order <- function(jobs) {
  jobs <- jobs %||% list()
  if (length(jobs) < 2L) return(jobs)
  low <- vapply(jobs, function(j) identical(queue_of_job(j), "low"), logical(1))
  tm  <- vapply(jobs, function(j) {
    t <- queue_parse_time(j$created_at); if (is.null(t)) Inf else as.numeric(t)
  }, numeric(1))
  jobs[order(low, tm, seq_along(jobs))]
}

#' The queued jobs split into the two queues, each in order: list(fit = , low = ).
queue_split <- function(jobs) {
  jobs <- queue_order(jobs)
  low <- vapply(jobs, function(j) identical(queue_of_job(j), "low"), logical(1))
  list(fit = jobs[!low], low = jobs[low])
}

#' Position of one job among the queued jobs, in the true order.
#' @param job the job record (it need not be in `queued`; it is added when it is not, so a job
#'   that fell outside a truncated listing still gets a position).
#' @param queued the queued jobs from GET /jobs?status=queued.
#' @return list(pos, total), or NULL when the job has no id.
queue_position <- function(job, queued) {
  id <- as.character((job$job_id %||% "")[1])
  if (is.na(id) || !nzchar(id)) return(NULL)
  queued <- queued %||% list()
  ids <- vapply(queued, function(j) as.character((j$job_id %||% "")[1]), character(1))
  if (!(id %in% ids)) queued <- c(queued, list(job))
  ordered <- queue_order(queued)
  ids <- vapply(ordered, function(j) as.character((j$job_id %||% "")[1]), character(1))
  list(pos = match(id, ids), total = length(ordered))
}

#' Short label of a job's approach, for the queue box.
queue_approach_label <- function(x) {
  a <- tolower(as.character((x %||% "")[1]))
  if (is.na(a)) a <- ""
  switch(a,
    bayesian = "Bayesian",
    frequentist = "Frequentist",
    weights_bayesian = "Weights (Bayesian)",
    weights_frequentist = "Weights (Frequentist)",
    patterns = "Patterns (low priority)",
    if (nzchar(a)) a else "?")
}

#' Running and queued jobs from the compute service, for the queue box.
#'
#' Error-guarded: a transient API failure gives an empty snapshot rather than an error.
#' `queued` is in the order a worker takes the jobs (see queue_order); `queued_total` is the
#' service's own count, so the box can say when the listing is shorter than the queue.
#' @param client the compute API client (needs list_jobs(status =, limit =)).
queue_snapshot <- function(client, limit = QUEUE_LIST_LIMIT) {
  get <- function(status) tryCatch(client$list_jobs(status = status, limit = limit), error = function(e) NULL)
  run <- get("running"); que <- get("queued")
  running <- run$jobs %||% list()
  queued  <- que$jobs %||% list()
  total   <- suppressWarnings(as.integer((que$total %||% length(queued))[1]))
  if (is.na(total) || total < length(queued)) total <- length(queued)
  list(running = running, queued = queue_order(queued), queued_total = total, at = Sys.time())
}
