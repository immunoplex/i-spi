# =============================================================================
# stored_status_module.R  --  the stored-diagnostics status line and Recompute
#
# Shown at the top of Data > Results > Fit diagnostics. It reads only what the
# compute service stored (stored_diagnostics.R) and says in words what state the
# check is in: checked, out of date, waiting in the queue, running, failed. It does
# no calculation. "Recompute" asks the compute service for a new patterns job, after
# the user confirms: users mask and change settings many times and recompute once,
# so nothing is sent automatically.
# =============================================================================

# Curves of an experiment that have a stored fit (an experiment is checked as a whole, so
# these are what a job names). `cs` = stored_diagnostics()$curve_status.
ssm_recompute_ids <- function(cs) {
  if (is.null(cs) || !nrow(cs)) return(integer(0))
  as.integer(sort(unique(cs$curve_id[cs$status != "no_fit"])))
}

# Send the job. A patterns job is forced: the user asked for it, so an unchanged input
# must not be skipped.
ssm_submit_recompute <- function(api, ids) {
  api$submit_job(curve_ids = ids, script_type = "patterns",
                 params = list(trigger = "recompute", force = TRUE))
}

# Whether to offer the button: there are fits to check and no job for them is waiting.
ssm_can_recompute <- function(sd) {
  !is.null(sd) && !identical(sd$status$base, "no_fit") && is.null(sd$status$job) &&
    length(ssm_recompute_ids(sd$curve_status)) > 0L
}

storedStatusUI <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(shiny::uiOutput(ns("banner")), shiny::uiOutput(ns("action")))
}

#' @param scope  reactive -> list(study, experiment, project_id)
#' @param pool   database pool (SELECT only)
#' @param api    reactive -> compute API client, or NULL
#' @param reload_trigger reactive that changes when results or settings were saved
#' @param read   injectable reader, default stored_diagnostics
storedStatusServer <- function(id, scope, pool, api = NULL, reload_trigger = NULL,
                               read = stored_diagnostics, poll_ms = 10000L) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    bump <- shiny::reactiveVal(0L)
    note <- shiny::reactiveVal(NULL)   # last submit message
    sd_last <- shiny::reactiveVal(NULL) # the latest reading, for the button handlers

    sd <- shiny::reactive({
      s <- scope(); if (is.null(s$experiment) || !nzchar(s$experiment %||% "")) return(NULL)
      if (!is.null(reload_trigger)) reload_trigger()
      bump()
      # Look again while a job is in flight; otherwise only on a scope change or a save.
      last <- shiny::isolate(sd_last())
      if (!is.null(last) && !is.null(last$status$job)) shiny::invalidateLater(poll_ms, session)
      snap <- tryCatch(if (!is.null(api)) queue_snapshot(api()) else NULL, error = function(e) NULL)
      res <- tryCatch(read(pool, s$project_id, s$study, s$experiment, snapshot = snap, with_rows = FALSE),
                      error = function(e) e)
      sd_last(if (inherits(res, "error")) NULL else res)
      res
    })

    output$banner <- shiny::renderUI({
      r <- sd(); if (is.null(r)) return(NULL)
      if (inherits(r, "error"))
        return(shiny::div(class = "alert alert-warning",
                          shiny::strong("The stored check could not be read."), " ", conditionMessage(r)))
      t <- r$text
      cls <- switch(t$severity, ok = "alert alert-success", warn = "alert alert-warning",
                    none = "alert alert-info", "alert alert-info")
      shiny::div(class = cls, shiny::strong(t$headline), shiny::tags$br(), t$detail,
                 if (!is.null(note())) shiny::tagList(shiny::tags$br(), shiny::tags$em(note())))
    })

    output$action <- shiny::renderUI({
      r <- sd(); if (is.null(r) || inherits(r, "error") || is.null(api)) return(NULL)
      if (!ssm_can_recompute(r)) return(NULL)
      stale <- identical(r$status$base, "stale")
      shiny::actionButton(ns("recompute"), if (stale) "Recompute..." else "Recheck...",
                          icon = shiny::icon("rotate"),
                          class = if (stale) "btn-warning" else "btn-default")
    })

    shiny::observeEvent(input$recompute, {
      r <- sd_last(); if (is.null(r) || !ssm_can_recompute(r)) return()
      n <- length(ssm_recompute_ids(r$curve_status))
      shiny::showModal(shiny::modalDialog(
        title = "Recompute the check?",
        shiny::p(sprintf("This sends one job to the compute service. It checks all %d curves with a fit in this experiment and replaces the stored check. It waits in the queue behind any fits.", n)),
        shiny::p("Masking and settings changes you have saved since the last check are applied. If you still have changes to make, do them first and recompute once."),
        footer = shiny::tagList(shiny::modalButton("Cancel"),
                                shiny::actionButton(ns("confirm"), "Recompute", class = "btn-primary")),
        easyClose = TRUE))
    })

    shiny::observeEvent(input$confirm, {
      shiny::removeModal()
      r <- sd_last(); if (is.null(r) || !ssm_can_recompute(r) || is.null(api)) return()
      res <- tryCatch(ssm_submit_recompute(api(), ssm_recompute_ids(r$curve_status)), error = function(e) e)
      if (inherits(res, "error")) {
        shiny::showNotification(paste("The recompute could not be sent:", conditionMessage(res)), type = "error")
        note(paste("Not sent:", conditionMessage(res)))
      } else {
        note(NULL)
        shiny::showNotification("Recompute sent. The check is waiting in the queue.", type = "message")
        bump(shiny::isolate(bump()) + 1L)
      }
    })

    list(status = sd)
  })
}
