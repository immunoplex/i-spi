# =============================================================================
# stored_postfit.R  --  the notice after a fit job, from the stored check
#
# When a fit job finishes, the compute service queues a patterns job (low priority) that checks
# the whole experiment and stores the result. This file waits for that stored result and then
# says, from the stored rows only, whether the fresh fits look unreliable. Nothing is calculated
# in the app. The words follow the old on-screen notice: how many patterns need attention, then
# at most three short messages of warnings no fired pattern accounts for.
# Needs stored_diagnostics.R (sd_status words and readers).
# =============================================================================

.spf_or <- function(a, b) if (is.null(a) || !length(a) || all(is.na(a))) b else a

# The notice for a job's curves, from sd_fetch_rows(run, curve_ids) rows. NULL when there is nothing to say,
# else list(severity = "warning"|"error", text = character).
spf_notice <- function(rows) {
  pt <- rows$pattern; f <- rows$finding
  pt <- if (is.null(pt)) data.frame() else pt[pt$level %in% "detected" & pt$pattern != "L1", , drop = FALSE]
  cnt <- if (nrow(pt)) table(pt$pattern) else integer(0)
  # a pattern judged on the whole fit group and not on its curves: count the groups that detected it
  if (!is.null(rows$group) && nrow(rows$group)) {
    gp <- lapply(rows$group$group_json, function(j) sd_group_json(j)$patterns)
    gcnt <- table(unlist(lapply(gp, function(p) names(p)[vapply(p, function(x) identical(x$level, "detected"), logical(1))])))
    gcnt <- gcnt[setdiff(names(gcnt), c(names(cnt), "L1"))]
    if (length(gcnt)) cnt <- c(as.list(cnt), as.list(gcnt)) |> unlist()
  }
  cnt <- cnt[cnt > 0]
  ids <- names(cnt)[order(match(names(cnt), PATTERN_IDS))]
  att <- if (length(ids)) sprintf("%d pattern%s need%s attention: %s. Open Fit diagnostics.", length(ids),
           if (length(ids) == 1L) "" else "s", if (length(ids) == 1L) "s" else "",
           paste(sprintf("%s x %d", ids, as.integer(cnt[ids])), collapse = ", ")) else ""
  w <- if (is.null(f) || !nrow(f)) data.frame() else f[f$severity %in% c("warn", "error"), , drop = FALSE]
  if (nrow(w)) {
    w$short <- ifelse(is.na(w$short_message) | !nzchar(w$short_message), w$finding, w$short_message)
    w <- w[order(w$severity != "error"), , drop = FALSE]
  }
  sev <- if (nrow(w) && any(w$severity == "error")) "error" else if (nrow(w)) "warn" else "none"
  if (!nzchar(att) && sev == "none") return(NULL)
  if (nzchar(att)) {
    other <- if (nrow(w)) w[!vapply(strsplit(ifelse(is.na(w$card), "", as.character(w$card)), ", ", fixed = TRUE),
                                   function(cc) any(cc %in% ids), logical(1)), , drop = FALSE] else w
    lines <- att
    if (nrow(other)) {
      sh <- unique(other$short)
      lines <- c(lines, sprintf("Also: %s%s", paste(utils::head(sh, 3L), collapse = " "),
                                if (length(sh) > 3L) sprintf(" (and %d more)", length(sh) - 3L) else ""))
    }
    return(list(severity = if (sev == "error") "error" else "warning", text = lines))
  }
  key <- paste(w$method, w$finding)
  agg <- do.call(rbind, lapply(unique(key), function(k) { x <- w[key == k, , drop = FALSE]
    data.frame(method = x$method[1], short = x$short[1], n = length(unique(x$curve_id)), err = any(x$severity == "error"), stringsAsFactors = FALSE) }))
  agg <- agg[order(!agg$err, -agg$n), , drop = FALSE]
  lines <- sprintf("%d plate fit%s, %s: %s", agg$n, if_else_s(agg$n), agg$method, agg$short)
  n <- length(lines); lines <- utils::head(lines, 3L)
  if (n > 3L) lines[3L] <- sprintf("%s (and %d more)", lines[3L], n - 3L)
  list(severity = if (sev == "error") "error" else "warning", text = lines)
}
if_else_s <- function(n) ifelse(n == 1L, "", "s")

# One look at the stored check while waiting for the result of a finished fit job.
#   ready    the stored check is current for the fits, so the notice can be built
#   waiting  a patterns job for these curves is queued or running
#   idle     no such job and no current result: counted, and after `max_idle` looks the wait is given up
# Returns list(state, idle).
spf_step <- function(sd, idle = 0L, max_idle = 3L) {
  st <- sd$status
  ok <- !is.null(sd$runs$current) && (identical(st$base, "fresh") || (identical(st$base, "stale") && !"fits" %in% st$reasons))
  if (ok) return(list(state = "ready", idle = 0L))
  if (!is.null(st$job)) return(list(state = "waiting", idle = 0L))
  idle <- idle + 1L
  list(state = if (idle >= max_idle) "gave_up" else "idle", idle = idle)
}
