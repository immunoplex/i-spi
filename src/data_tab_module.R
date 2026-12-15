# =============================================================================
# data_tab_module.R  --  the Data tab: transparent, per-table view of everything
#                        stored for the selected study/experiment, plus export.
# -----------------------------------------------------------------------------
# DESIGN
#   * FLAT, not a Shiny NS module -- deliberately. The plate-operations slice
#     reads input$stored_header_rows_selected and the app-level
#     stored_plates_data / selected_studyexpplate directly, so we keep the ids
#     un-namespaced and leave plate-ops untouched. (When plate-ops is extracted
#     later, this can become a proper module.)
#   * STATIC SNAPSHOT, not fine-grained reactivity. One load per {scope,
#     reload_trigger}; everything renders/exports from that frozen snapshot with
#     no re-querying. reload_trigger is bumped by: experiment change (via scope),
#     the Refresh button, and -- later -- a mask save.
#   * Reads BASE xmap_* tables so masked/mask_reason are visible; calib_* rows
#     come NK-denormalized. No best_*/bayes_* anywhere.
#
# DEPENDS: shiny, DT; calib_data_access.R (fetch_raw_*, fetch_calib_*_scoped,
#          fetch_curve_lookup_scoped, fetch_calib_run_scoped), data_dictionary.R
#          (CALIB_TABLE_ORDER, table_doc).
#
# The Plates table keeps the id "stored_header" with single-row selection so the
# plate-ops observers keep firing on input$stored_header_rows_selected.
# =============================================================================

# bigint (integer64) -> character for safe CSV/RData export.
.dt_coerce_int64 <- function(df) {
  if (is.null(df) || !is.data.frame(df) || !nrow(df)) return(df)
  df[] <- lapply(df, function(col)
    if (inherits(col, "integer64")) bit64::as.character.integer64(col) else col)
  df
}

# Coerce a frame to JSON-safe columns: integer64 -> character (above), then any
# POSIXct/Date, factor, or list-column (Postgres arrays/jsonb come back as
# lists) -> character. jsonlite::toJSON() defaults to force=FALSE and ABORTS on
# a class it doesn't recognise -- that thrown error is what made the download
# return Shiny's HTML error page (the empty .htm) instead of a file.
.json_safe_df <- function(df) {
  df <- .dt_coerce_int64(df)
  if (is.null(df) || !is.data.frame(df) || !nrow(df)) return(df)
  df[] <- lapply(df, function(col) {
    if (inherits(col, c("POSIXct", "POSIXt", "Date"))) return(as.character(col))
    if (is.factor(col)) return(as.character(col))
    if (is.list(col)) return(vapply(col, function(x)
      if (length(x)) paste(as.character(x), collapse = ",") else NA_character_,
      character(1)))
    col
  })
  df
}

# Physical table -> the output id used to render it. The Plates table is special
# (keeps "stored_header" + selection for plate-ops); everything else is dt_<tbl>.
# ---- long cells (JSON params, manifests) in the interactive tables ----------
# A cell such as calib_run.params holds several kB of JSON; shown in full it
# makes one row taller than the screen. In the interactive table such columns
# show a one-line summary and a "View" link; the link opens the full value,
# pretty-printed, in a modal (input$data_tab_cell_view, observed in
# dataTabServer). Downloads and bundles are untouched: they keep full values.
DT_LONG_CELL_CHARS <- 120L

# A column as character: jsonb/array list-cells serialised, NULL -> NA.
.dt_cell_text <- function(col) {
  if (is.list(col)) return(vapply(col, function(x) {
    if (is.null(x) || !length(x)) return(NA_character_)
    if (is.character(x) && length(x) == 1L) return(x)
    as.character(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", digits = NA))
  }, character(1)))
  as.character(col)
}

# Names of the character/list columns with any cell longer than n characters.
.dt_long_cols <- function(df, n = DT_LONG_CELL_CHARS) {
  if (is.null(df) || !is.data.frame(df) || !nrow(df)) return(character(0))
  names(df)[vapply(df, function(col) {
    if (!(is.character(col) || is.list(col))) return(FALSE)
    v <- .dt_cell_text(col)
    any(!is.na(v) & nchar(v, type = "chars") > n)
  }, logical(1))]
}

# One-line summary of a long cell: "{14 keys} 3.2 kB" for a JSON object,
# "[8 items] 1.1 kB" for an array, else its first 60 characters.
.dt_cell_summary <- function(x) {
  if (is.na(x) || !nzchar(x)) return("")
  size <- nchar(x, type = "bytes")
  sz <- if (size >= 1024) sprintf("%.1f kB", size / 1024) else sprintf("%d B", size)
  p <- if (grepl("^\\s*[[{]", x)) tryCatch(jsonlite::fromJSON(x, simplifyVector = FALSE),
                                         error = function(e) NULL) else NULL
  if (is.list(p) && !is.null(names(p))) return(sprintf("{%d key%s} %s", length(p), if (length(p) == 1L) "" else "s", sz))
  if (is.list(p)) return(sprintf("[%d item%s] %s", length(p), if (length(p) == 1L) "" else "s", sz))
  paste0(substr(x, 1L, 60L), "\u2026 ", sz)
}

# Replace the long columns of df (rows as get_table() returns them) with
# "View" links + summary. Returns list(df, escape): escape = the column indices
# DT must still HTML-escape (every column except the link columns).
.dt_compact_long_cols <- function(df, tb, n = DT_LONG_CELL_CHARS) {
  long <- .dt_long_cols(df, n)
  if (!length(long)) return(list(df = df, escape = TRUE))
  for (cl in long) {
    v <- .dt_cell_text(df[[cl]])
    df[[cl]] <- vapply(seq_along(v), function(i) {
      if (is.na(v[i]) || !nzchar(v[i])) return("")
      sprintf(paste0("<a href=\"#\" class=\"dt-cell-view\" onclick=\"Shiny.setInputValue(",
                     "'data_tab_cell_view', {table: '%s', col: '%s', row: %d}, ",
                     "{priority: 'event'}); return false;\">View</a> ",
                     "<span class=\"text-muted\">%s</span>"),
              tb, cl, i, htmltools::htmlEscape(.dt_cell_summary(v[i])))
    }, character(1))
  }
  list(df = df, escape = which(!names(df) %in% long))
}

# The modal for one long cell: the value pretty-printed when it is JSON.
.dt_cell_modal <- function(tb, col, value, key = NULL) {
  txt <- if (is.na(value)) "" else value
  if (grepl("^\\s*[[{]", txt))
    txt <- tryCatch(as.character(jsonlite::prettify(txt, indent = 2)), error = function(e) txt)
  shiny::modalDialog(
    title = paste0(table_doc(tb)$label, " \u00b7 ", col, if (!is.null(key)) paste0(" \u00b7 ", key)),
    shiny::tags$pre(style = "max-height:65vh; overflow:auto; white-space:pre-wrap; word-break:break-word; font-size:12px;",
                    txt),
    size = "l", easyClose = TRUE, footer = shiny::modalButton("Close"))
}

.dt_output_id <- function(tb) if (identical(tb, "xmap_header")) "stored_header" else paste0("dt_", tb)

# The settings cascade for export: settings_editor_view() gives one row per
# editable param (set or not) with BOTH metadata (group, label, control type,
# choices, data type) AND data (effective value + text), plus provenance
# (tier_rank = which tier the value came from) and is_overridden_here. Resolved
# at the Data-tab scope (project + study + experiment). Any list-columns (the
# derived effective_value, array-valued choices) are flattened to strings so
# the frame serializes identically into RData and JSON. Returns NULL on error
# so a settings hiccup never blocks a data download.
.settings_for_export <- function(pool, s) {
  ev <- tryCatch(
    settings_editor_view(pool, project = s$project_id, study = s$study,
                         experiment = s$experiment),
    error = function(e) NULL)
  if (is.null(ev) || !nrow(ev)) return(ev)
  ev[] <- lapply(ev, function(col)
    if (is.list(col))
      vapply(col, function(x)
        if (length(x)) paste(as.character(x), collapse = ",") else NA_character_,
        character(1))
    else col)
  ev
}

# The settings sheet above is resolved for the experiment, but a setting can
# also be set per feature or per feature + antigen (the layout upload writes
# Top Standard Concentration at that level), and a fit uses the value resolved
# at its own curve's full key. .settings_by_antigen() compares the two.
#   base     : the settings sheet (.settings_for_export)
#   resolved : resolve_settings_for_curves() for the exported curves
#   curves   : curve_lookup (curve_id, experiment_accession, antigen, feature)
# Returns list(
#   settings = base plus `antigen_feature_values`: for each setting whose value
#              differs for some antigen x feature, which value and where;
#              NA where every curve uses the sheet's value,
#   by_antigen = one row per experiment x antigen x feature x setting for the
#              settings that differ anywhere, with the value, where it was set
#              and whether it differs from the settings sheet).
# Pure (no database) so it can be tested.
.SETTINGS_LIST_MAX <- 8L

.settings_value_same <- function(a, b, type) {
  na_a <- is.na(a); na_b <- is.na(b)
  if (na_a || na_b) return(na_a && na_b)
  if (type %in% c("numeric", "integer")) {
    x <- suppressWarnings(as.numeric(a)); y <- suppressWarnings(as.numeric(b))
    if (!is.na(x) && !is.na(y)) return(isTRUE(all.equal(x, y)))
  }
  if (identical(type, "boolean")) return(identical(.settings_as_bool(a), .settings_as_bool(b)))
  identical(trimws(as.character(a)), trimws(as.character(b)))
}

.settings_by_antigen <- function(base, resolved, curves) {
  empty <- data.frame(experiment_accession = character(), antigen = character(),
                      feature = character(), param_name = character(),
                      param_label = character(), value = character(),
                      set_at = character(), settings_sheet_value = character(),
                      differs_from_settings_sheet = logical(),
                      stringsAsFactors = FALSE)
  if (is.null(base) || !nrow(base)) return(list(settings = base, by_antigen = empty))
  base$antigen_feature_values <- NA_character_
  need <- c("curve_id", "experiment_accession", "antigen", "feature")
  if (is.null(resolved) || !nrow(resolved) || is.null(curves) || !nrow(curves) ||
      !all(need %in% names(curves)))
    return(list(settings = base, by_antigen = empty))

  cv <- unique(data.frame(curve_id = as.numeric(curves$curve_id),
                          experiment_accession = as.character(curves$experiment_accession),
                          antigen = as.character(curves$antigen),
                          feature = as.character(curves$feature),
                          stringsAsFactors = FALSE))
  r <- data.frame(curve_id = as.numeric(resolved$curve_id),
                  param_name = as.character(resolved$param_name),
                  value = as.character(resolved$value_text),
                  tier_rank = suppressWarnings(as.integer(resolved$tier_rank)),
                  stringsAsFactors = FALSE)
  r <- r[r$param_name %in% base$param_name, , drop = FALSE]
  r <- merge(cv, r, by = "curve_id")
  if (!nrow(r)) return(list(settings = base, by_antigen = empty))
  # Settings are uniform over the plates of one experiment x antigen x feature.
  r <- r[!duplicated(r[, c("experiment_accession", "antigen", "feature", "param_name")]), ,
         drop = FALSE]
  r$curve_id <- NULL

  bi <- match(r$param_name, base$param_name)
  type <- if ("param_data_type" %in% names(base)) as.character(base$param_data_type) else
            rep("character", nrow(base))
  r$settings_sheet_value <- as.character(base$effective_text)[bi]
  r$differs_from_settings_sheet <- mapply(function(v, b, t) !.settings_value_same(v, b, t),
                                          r$value, r$settings_sheet_value, type[bi],
                                          USE.NAMES = FALSE)
  varying <- unique(r$param_name[r$differs_from_settings_sheet])
  if (!length(varying)) return(list(settings = base, by_antigen = empty))

  multi_exp <- length(unique(r$experiment_accession)) > 1L
  where <- if (multi_exp) paste0(r$experiment_accession, " ", r$antigen, "/", r$feature)
           else paste0(r$antigen, "/", r$feature)
  r$set_at <- settings_tier_label(r$tier_rank)

  for (p in varying) {
    rp <- r[r$param_name == p, , drop = FALSE]
    wp <- where[r$param_name == p]
    d  <- rp$differs_from_settings_sheet
    parts <- vapply(unique(rp$value[d]), function(v) {
      k  <- d & rp$value %in% v
      ws <- sort(wp[k])
      shown <- if (length(ws) > .SETTINGS_LIST_MAX)
        paste0(paste(ws[seq_len(.SETTINGS_LIST_MAX)], collapse = ", "),
               " and ", length(ws) - .SETTINGS_LIST_MAX, " more")
      else paste(ws, collapse = ", ")
      sprintf("%s (set at %s): %s", if (is.na(v)) "unset" else v,
              paste(unique(rp$set_at[k]), collapse = "/"), shown)
    }, character(1))
    base$antigen_feature_values[base$param_name == p] <-
      sprintf("differs for %d of %d antigen x feature: %s", sum(d), nrow(rp),
              paste(parts, collapse = "; "))
  }

  out <- r[r$param_name %in% varying, , drop = FALSE]
  out$param_label <- as.character(base$param_label)[match(out$param_name, base$param_name)]
  out <- out[order(out$param_name, out$experiment_accession, out$antigen, out$feature), , drop = FALSE]
  out <- out[, names(empty), drop = FALSE]
  rownames(out) <- NULL
  list(settings = base, by_antigen = out)
}

# Both settings frames for a bundle: the experiment-level sheet (with the
# per-antigen x feature summary column) and the detail. NULL-safe like
# .settings_for_export: a hiccup never blocks a data download.
.settings_frames_for_export <- function(pool, s, curves) {
  base <- .settings_for_export(pool, s)
  resolved <- tryCatch(resolve_settings_for_curves(pool, curves$curve_id),
                       error = function(e) NULL)
  tryCatch(.settings_by_antigen(base, resolved, curves),
           error = function(e) list(settings = base, by_antigen = NULL))
}

# Annotation rows for the Data-tab bundle, scoped to (project, study, experiment)
# — the same scope as .settings_for_export. Returns list(analyte, level, order).
# NULL-safe: a hiccup yields empty blocks, never blocks a data download.
.annotations_for_export <- function(pool, s) {
  ann <- tryCatch(export_annotations_scoped(pool, project = s$project_id, study = s$study),
                  error = function(e) NULL)
  if (is.null(ann)) return(list(analyte = NULL, level = NULL, order = NULL))
  exp <- s$experiment
  lapply(ann, function(df)
    if (is.data.frame(df) && "experiment_accession" %in% names(df) &&
        !is.null(exp) && !is.na(exp))
      df[df$experiment_accession == exp, , drop = FALSE] else df)
}

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
#' Build the Data-tab UI: Refresh + RData Bundle, a status line, then a grouped
#' tabset (Raw inputs / Registry / Results) driven by CALIB_TABLE_ORDER, each
#' table captioned from the data dictionary.
#' table name -> help_id. Every table in CALIB_TABLE_ORDER has a help entry as
#' of the round-2 content pass; kept as an explicit lookup rather than a naming
#' convention so a future table added here without a note just gets no icon
#' (help_icon() itself returns NULL for an id with no entry) instead of a
#' broken link.
.DATA_TAB_HELP_ID <- c(
  xmap_header       = "data.raw.plates",
  xmap_standard     = "glossary.standard_wells",
  xmap_control      = "glossary.control_wells",
  xmap_buffer       = "glossary.blank_wells",
  xmap_sample       = "glossary.sample_wells",
  curve_lookup      = "data.registry.curve_lookup",
  calib_run         = "data.results.run",
  calib_fit         = "data.results.fit_model_selection",
  calib_param       = "data.results.parameters",
  calib_gate        = "data.results.eligibility_gates",
  calib_grid        = "data.results.fitted_grid",
  calib_samples     = "data.results.samples",
  calib_standards   = "data.results.standards",
  calib_controls    = "data.results.controls",
  calib_blanks      = "data.results.blanks",
  control_reference = "data.results.control_reference",
  calib_diagnostics = "data.results.diagnostics_loq",
  calib_loo         = "data.results.loo_comparison",
  calib_weights     = "data.results.precision_weights",
  calib_weights_fit = "data.results.precision_weights_fit"
)

# One table's tab: caption from the data dictionary, the DT, CSV download, and
# (Plates only) the plate-ops UI hooks so that slice keeps working untouched.
# Flat module (see file header) -- no NS, so help_icon()'s click event is
# unnamespaced; ui_handler.R's single shared observeEvent(input$help_show, ...)
# handles it (and every other flat module's help_icon(), e.g.
# delete_study_components_ui.R's -- one observer for the whole flat scope).
.data_tab_table_panel <- function(tb) {
  ns <- function(x) x
  doc <- table_doc(tb)
  extra <- if (identical(tb, "xmap_header")) shiny::tagList(
    shiny::uiOutput("header_actions"),
    shiny::uiOutput("split_plate_nominal_UI")
  ) else NULL
  help_id <- .DATA_TAB_HELP_ID[[tb]]
  shiny::tabPanel(
    title = doc$label,
    shiny::div(class = "help-block", style = "margin:8px 0;",
      shiny::strong(doc$what),
      if (!is.null(help_id)) help_icon(help_id, ns),
      shiny::br(),
      shiny::tags$small(sprintf("Grain: %s", doc$grain))),
    shinycssloaders::withSpinner(
      DT::dataTableOutput(.dt_output_id(tb)), type = 4, color = "#337ab7"),
    shiny::div(style = "margin-top:6px;",
      shiny::downloadButton(paste0("dl_", tb), "Download CSV", class = "btn-xs")),
    extra
  )
}

# Raw inputs tabset: the five raw tables, then (only when the selected experiment
# was read at 2+ wavelengths) "Subtract Wavelengths", then "Replicates".
# Rendered by the SERVER (output$raw_inputs_tabset) so the optional tab is part
# of the UI itself and survives dynamic_data_ui re-rendering the Data tab.
.data_tab_raw_tabset <- function(with_wavelength_tab) {
  tabs <- lapply(CALIB_TABLE_ORDER[["Raw inputs"]], .data_tab_table_panel)
  if (isTRUE(with_wavelength_tab))
    tabs <- c(tabs, list(shiny::tabPanel("Subtract Wavelengths", wavelengthSubtractUI("wsub"))))
  tabs <- c(tabs, list(shiny::tabPanel("Replicates", replicatesUI("replicates"))))
  do.call(shiny::tabsetPanel, c(list(id = "raw_inputs_tabs"), tabs))
}

dataTabUI <- function() {
  groups <- lapply(names(CALIB_TABLE_ORDER), function(grp) {
    if (identical(grp, "Raw inputs"))
      return(shiny::tabPanel(grp, shiny::uiOutput("raw_inputs_tabset")))
    tabs <- lapply(CALIB_TABLE_ORDER[[grp]], .data_tab_table_panel)
    if (identical(grp, "Results"))   # interpretation of the tables above, not a table itself
      tabs <- c(tabs, list(shiny::tabPanel("Fit diagnostics", fitDiagnosticsUI("fitdiag"))))
    shiny::tabPanel(grp, do.call(shiny::tabsetPanel, tabs))
  })

  shiny::tagList(
    shiny::fluidRow(style = "margin:6px 0 10px;",
      shiny::column(3,
        shiny::actionButton("data_refresh", "Refresh Data", icon = shiny::icon("sync")),
        help_icon("data.actions.refresh", function(x) x),
        shiny::div(shiny::tags$small(class = "param-desc",
          "Reload this tab from the database — after a new import or a recomputed fit."))),
      shiny::column(3,
        shiny::downloadButton("download_rdata_bundle", "RData Bundle"),
        help_icon("data.actions.rdata_bundle", function(x) x),
        shiny::div(shiny::tags$small(class = "param-desc",
          "Every table here, plus settings and annotations, as one .RData file for R."))),
      shiny::column(3,
        shiny::downloadButton("download_json_bundle", "Export (JSON + settings)"),
        help_icon("data.actions.json_bundle", function(x) x),
        shiny::div(shiny::tags$small(class = "param-desc",
          "The same bundle as plain JSON, readable outside R."))),
      shiny::column(3,
        shiny::downloadButton("download_excel_bundle", "Excel Bundle"),
        help_icon("data.actions.excel_bundle", function(x) x),
        shiny::div(shiny::tags$small(class = "param-desc",
          "The same bundle as an .xlsx workbook, one sheet per table.")))),
    shiny::uiOutput("data_snapshot_status"),
    do.call(shiny::tabsetPanel, groups)
  )
}

# ---------------------------------------------------------------------------
# Server (flat controller)
# ---------------------------------------------------------------------------
#' @param scope          reactive -> list(study, experiment, project_id)
#' @param reload_trigger app-level reactiveVal; bump to force a reload (Refresh
#'                        button here; mask-save later)
#' @param stored_plates_data optional app-level reactiveValues; if given, the raw
#'                        frames are mirrored into it to preserve the plate-ops
#'                        contract (stored_header/standard/control/buffer/sample)
dataTabServer <- function(input, output, session, conn, scope, reload_trigger,
                          stored_plates_data = NULL) {

  # ---- scope signature: everything below reloads when this changes ------
  scope_sig <- shiny::reactive({
    s <- scope()
    paste(c(s$project_id, s$study, s$experiment, reload_trigger()), collapse = "|")
  })

  # ---- per-table loaders (one closure each, built for the current scope) -
  make_steps <- function(s, p) list(
    xmap_header       = function() fetch_raw_header(db_pool,               project = p, study = s$study, experiment = s$experiment),
    xmap_standard     = function() fetch_raw_standard(db_pool,             project = p, study = s$study, experiment = s$experiment),
    xmap_control      = function() fetch_raw_control(db_pool,              project = p, study = s$study, experiment = s$experiment),
    xmap_buffer       = function() fetch_raw_blank(db_pool,                project = p, study = s$study, experiment = s$experiment),
    xmap_sample       = function() fetch_raw_sample(db_pool,               project = p, study = s$study, experiment = s$experiment),
    curve_lookup      = function() fetch_curve_lookup_scoped(db_pool,      project = p, study = s$study, experiment = s$experiment),
    calib_run         = function() fetch_calib_run_scoped(db_pool,         project = p, study = s$study, experiment = s$experiment),
    calib_fit         = function() fetch_calib_fit_scoped(db_pool,         project = p, study = s$study, experiment = s$experiment),
    calib_param       = function() fetch_calib_param_scoped(db_pool,       project = p, study = s$study, experiment = s$experiment),
    calib_gate        = function() fetch_calib_gate_scoped(db_pool,        project = p, study = s$study, experiment = s$experiment),
    calib_grid        = function() fetch_calib_grid_scoped(db_pool,        project = p, study = s$study, experiment = s$experiment),
    calib_samples     = function() fetch_calib_samples_scoped(db_pool,     project = p, study = s$study, experiment = s$experiment),
    calib_standards   = function() fetch_calib_standards_scoped(db_pool,   project = p, study = s$study, experiment = s$experiment),
    calib_controls    = function() fetch_calib_controls_scoped(db_pool,    project = p, study = s$study, experiment = s$experiment),
    calib_blanks      = function() fetch_calib_blanks_scoped(db_pool,      project = p, study = s$study, experiment = s$experiment),
    control_reference = function() fetch_control_reference_scoped(db_pool, project = p, study = s$study, experiment = s$experiment),
    calib_diagnostics = function() fetch_calib_diagnostics_scoped(db_pool, project = p, study = s$study, experiment = s$experiment),
    calib_loo         = function() fetch_calib_loo_scoped(db_pool,         project = p, study = s$study, experiment = s$experiment),
    calib_weights     = function() fetch_calib_weights_scoped(db_pool,     project = p, study = s$study, experiment = s$experiment),
    calib_weights_fit = function() fetch_calib_weights_fit_scoped(db_pool, project = p, study = s$study, experiment = s$experiment)
  )

  # Loaded UP FRONT: the raw frames feed the plate-ops contract
  # (stored_plates_data) and curve_lookup feeds the status header. Everything
  # else -- the calib_* Results tables, incl. the heavy calib_grid join -- loads
  # LAZILY on first view (see get_table), which took grid loading off the
  # critical path. Shiny suspends hidden outputs, so only the viewed table loads.
  EAGER_TABLES <- c("xmap_header", "xmap_standard", "xmap_control",
                    "xmap_buffer", "xmap_sample", "curve_lookup")

  # ---- one timed fetch, one console line per table (perf instrumentation) -
  .load_timed <- function(tb, s, p) {
    t0  <- Sys.time()
    # A warning during a load is logged with the table and the calling frames, so
    # its source can be found from the server log. (The preprod log shows
    # "NAs introduced by coercion to integer64 range" just before the first
    # calib_run load, which could not be reproduced outside the app.)
    val <- withCallingHandlers(
      tryCatch(make_steps(s, p)[[tb]](), error = function(e) {
        message(sprintf("[data-tab] load %-18s FAILED: %s", tb, conditionMessage(e))); NULL }),
      warning = function(w) {
        calls <- sys.calls()
        sig <- which(vapply(calls, function(cl) identical(cl[[1]], as.name(".signalSimpleWarning")) ||
                              identical(cl[[1]], as.name("warning")), logical(1)))
        if (length(sig)) calls <- calls[seq_len(min(sig) - 1L)]   # drop R's signalling frames
        frames <- vapply(utils::tail(calls, 8), function(cl)
          substr(paste(deparse(cl[[1]]), collapse = ""), 1, 60), character(1))
        message(sprintf("[data-tab] load %-18s WARNING in %s: %s | frames: %s", tb,
                        paste(deparse(conditionCall(w)), collapse = ""),
                        conditionMessage(w), paste(frames, collapse = " > ")))
        invokeRestart("muffleWarning")
      })
    message(sprintf("[data-tab] load %-18s %6.2fs  %12s rows", tb,
                    as.numeric(difftime(Sys.time(), t0, units = "secs")),
                    if (is.null(val)) "0" else format(nrow(val), big.mark = ",")))
    val
  }

  # ---- eager core: raw frames + curve_lookup, behind the progress bar ----
  core <- shiny::eventReactive(list(scope(), reload_trigger()), {
    s <- scope(); shiny::req(s$study, s$experiment); p <- s$project_id
    n <- length(EAGER_TABLES); t0 <- Sys.time()
    out <- vector("list", n); names(out) <- EAGER_TABLES
    shiny::withProgress(message = sprintf("Loading %s / %s", s$study, s$experiment),
      detail = "starting\u2026", value = 0, {
        for (i in seq_along(EAGER_TABLES)) {
          el <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")))
          shiny::setProgress(value = (i - 1) / n,
            detail = sprintf("%s  (%d of %d \u00b7 %ds elapsed)", EAGER_TABLES[i], i, n, el))
          out[[i]] <- .load_timed(EAGER_TABLES[i], s, p)
        }
        shiny::setProgress(value = 1, detail = "done")
      })
    if (!is.null(stored_plates_data)) {
      stored_plates_data$stored_header   <- out$xmap_header
      stored_plates_data$stored_standard <- out$xmap_standard
      stored_plates_data$stored_control  <- out$xmap_control
      stored_plates_data$stored_buffer   <- out$xmap_buffer
      stored_plates_data$stored_sample   <- out$xmap_sample
    }
    out
  }, ignoreNULL = FALSE)

  # ---- lazy per-table accessor, cached per scope in a plain env ----------
  .cache <- new.env(parent = emptyenv())
  get_table <- function(tb) {
    if (tb %in% EAGER_TABLES) return(core()[[tb]])
    key <- paste0(scope_sig(), "||", tb)     # scope_sig() -> re-render on scope/reload
    if (!exists(key, envir = .cache, inherits = FALSE)) {
      s <- scope(); assign(key, list(v = .load_timed(tb, s, s$project_id)), envir = .cache)
    }
    get(key, envir = .cache)$v
  }
  # Force-load every table (used ONLY by the RData/JSON bundle export).
  full_snapshot <- function() {
    tabs <- unlist(CALIB_TABLE_ORDER, use.names = FALSE)
    stats::setNames(lapply(tabs, get_table), tabs)
  }

  # How the precision weights in a bundle were produced (model, package version,
  # counts). Never lets a failure here break a download.
  weights_meta_for <- function(tables) {
    tryCatch(weights_bundle_meta(tables[["calib_weights"]], tables[["calib_weights_fit"]]),
             error = function(e) data.frame(
               message = paste("weights metadata unavailable:", conditionMessage(e)),
               stringsAsFactors = FALSE))
  }

  # Refresh button just bumps the shared trigger (same path a mask-save will use).
  shiny::observeEvent(input$data_refresh, {
    reload_trigger(reload_trigger() + 1)
  })

  # ---- status: what's loaded, and which Results tables are empty --------
  output$data_snapshot_status <- shiny::renderUI({
    s <- scope(); shiny::req(s$study, s$experiment)
    core_tbls <- core()                                  # raw frames + curve_lookup (eager)
    results <- CALIB_TABLE_ORDER$Results
    # Emptiness via ONE server-side COUNT probe (was: materialise every Results
    # table just to test nrow -- why the status blocked on grid/samples).
    cnts <- tryCatch(
      fetch_scoped_table_counts(db_pool, s$project_id, s$study, s$experiment, results),
      error = function(e) stats::setNames(rep(NA_integer_, length(results)), results))
    empty <- results[vapply(results, function(t)
      isTRUE(!is.na(cnts[[t]]) && cnts[[t]] == 0), logical(1))]
    tagList <- shiny::tagList(
      shiny::tags$b(sprintf("%s / %s", s$study, s$experiment)),
      shiny::tags$small(sprintf("  \u00b7  %s rows in Sample, %s curves registered",
        format(nrow(core_tbls$xmap_sample), big.mark = ","), nrow(core_tbls$curve_lookup))))
    if (length(empty))
      tagList <- shiny::tagAppendChild(tagList,
        shiny::div(class = "text-muted", style = "margin-top:4px;",
          sprintf("Not computed yet (empty): %s. Run an i-spi-compute job to populate.",
                  paste(vapply(empty, function(t) table_doc(t)$label, character(1)),
                        collapse = ", "))))
    tagList
  })

  # ---- render every table + its CSV download ----------------------------
  DISPLAY_CAP <- 5000L             # interactive-preview row cap for heavy audit tables
  CAP_TABLES  <- c("calib_grid")   # exports (CSV / RData / JSON) still pull the full table
  render_table <- function(tb) {
    oid <- .dt_output_id(tb)
    is_header <- identical(tb, "xmap_header")
    output[[oid]] <- DT::renderDataTable({
      cap_note <- NULL
      if (tb %in% CAP_TABLES) {
        # Heavy audit table (calib_grid: 132k x 28 ~= 40s over the VPN, all in the
        # column WIDTH). Show a capped preview for the interactive view; Download
        # CSV and the RData/JSON bundles still pull the COMPLETE table (get_table).
        s <- scope(); scope_sig()                       # deps: scope + reload
        df <- switch(tb,
          calib_grid = fetch_calib_grid_scoped(db_pool, s$project_id, s$study,
                         s$experiment, display_limit = DISPLAY_CAP),
          get_table(tb))
        total <- tryCatch(
          fetch_scoped_table_counts(db_pool, s$project_id, s$study, s$experiment, tb)[[tb]],
          error = function(e) NA_integer_)
        if (!is.null(df) && is.finite(total) && total > nrow(df))
          cap_note <- sprintf(
            "Showing first %s of %s rows \u2014 use Download CSV (or the RData/JSON bundle) for the full table.",
            format(nrow(df), big.mark = ","), format(total, big.mark = ","))
      } else {
        df <- get_table(tb)
      }
      esc <- TRUE
      if (is.null(df) || !nrow(df)) {
        df <- data.frame(Message = "No rows for this study/experiment (not computed yet).")
      } else if (!tb %in% CAP_TABLES) {
        # long JSON cells -> summary + "View" (modal); row i = get_table(tb)[i, ]
        cmp <- .dt_compact_long_cols(df, tb); df <- cmp$df; esc <- cmp$escape
      }
      DT::datatable(
        df, rownames = FALSE, filter = "top", caption = cap_note, escape = esc,
        selection = if (is_header) "single" else "none",   # Plates keeps selection for plate-ops
        options = list(scrollX = TRUE, pageLength = 15, lengthChange = TRUE)
      )
    }, server = TRUE)                                       # server-side paging (big tables)

    output[[paste0("dl_", tb)]] <- shiny::downloadHandler(
      filename = function() { s <- scope(); paste0(s$study, "_", s$experiment, "_", tb, ".csv") },
      content  = function(file)
        utils::write.csv(.dt_coerce_int64(get_table(tb)), file, row.names = FALSE)
    )
  }
  for (grp in names(CALIB_TABLE_ORDER)) for (tb in CALIB_TABLE_ORDER[[grp]]) render_table(tb)

  # "View" link of a long cell (see .dt_compact_long_cols): the full value in a
  # modal. Rows are indexed in get_table() order, which the cache keeps fixed.
  shiny::observeEvent(input$data_tab_cell_view, {
    ev <- input$data_tab_cell_view
    tb <- as.character(ev$table %||% ""); cl <- as.character(ev$col %||% "")
    i  <- suppressWarnings(as.integer(ev$row %||% NA))
    if (!tb %in% unlist(CALIB_TABLE_ORDER, use.names = FALSE) || is.na(i)) return()
    df <- get_table(tb)
    if (is.null(df) || !cl %in% names(df) || i < 1L || i > nrow(df)) return()
    key <- if ("job_id" %in% names(df)) paste("job", df$job_id[i]) else paste("row", i)
    shiny::showModal(.dt_cell_modal(tb, cl, .dt_cell_text(df[[cl]][i]), key))
  })

  # ---- RData bundle: denormalized frames + manifest ---------------------
  output$download_rdata_bundle <- shiny::downloadHandler(
    filename = function() { s <- scope(); paste0(s$study, "_", s$experiment, ".RData") },
    content  = function(file) {
      snap <- full_snapshot(); s <- scope()
      snap <- snap[names(snap) != "xmap_antigen_family"]   # retired from bundle (annotations now in annotation_*)
      tables <- lapply(snap, .dt_coerce_int64)          # one frame per table, NK already prepended on calib_*
      manifest <- data.frame(
        table       = names(tables),
        label       = vapply(names(tables), function(t) table_doc(t)$label, character(1)),
        n_rows      = vapply(tables, function(d) if (is.null(d)) 0L else nrow(d), integer(1)),
        description = vapply(names(tables), function(t) table_doc(t)$what, character(1)),
        stringsAsFactors = FALSE)
      sf <- .settings_frames_for_export(db_pool, s, snap$curve_lookup)  # cascade: metadata + values + provenance
      annotations <- .annotations_for_export(db_pool, s) # analyte/level/order for this experiment
      bundle <- list(
        study       = s$study,
        experiment  = s$experiment,
        project_id  = s$project_id,
        generated_at = as.character(Sys.time()),
        manifest    = manifest,
        weights_meta = weights_meta_for(tables),
        settings    = sf$settings,
        settings_by_antigen = sf$by_antigen,
        annotations = annotations,
        tables      = tables)
      save(bundle, file = file)
    }
  )

  # ---- JSON bundle: same content as the RData bundle in an open, cross-
  # language format (anything that reads JSON can consume it outside R). Plain
  # .json (no gzip binary-connection step to fail); every frame is coerced to
  # JSON-safe columns and toJSON runs with force=TRUE. The whole build is
  # guarded so a residual failure writes a readable {"error":...} INTO the file
  # rather than letting Shiny emit an HTML error page.
  output$download_json_bundle <- shiny::downloadHandler(
    filename = function() { s <- scope(); paste0(s$study, "_", s$experiment, "_bundle.json") },
    content  = function(file) {
      s <- scope()
      bundle <- tryCatch({
        snap     <- full_snapshot()
        snap     <- snap[names(snap) != "xmap_antigen_family"]   # retired from bundle
        tables   <- lapply(snap, .json_safe_df)
        sf       <- .settings_frames_for_export(db_pool, s, snap$curve_lookup)
        settings <- .json_safe_df(sf$settings)
        annotations <- lapply(.annotations_for_export(db_pool, s),
                              function(df) if (is.data.frame(df)) .json_safe_df(df) else df)
        manifest <- data.frame(
          table       = names(tables),
          label       = vapply(names(tables), function(t) table_doc(t)$label, character(1)),
          n_rows      = vapply(tables, function(d) if (is.null(d)) 0L else nrow(d), integer(1)),
          description = vapply(names(tables), function(t) table_doc(t)$what, character(1)),
          stringsAsFactors = FALSE)
        list(
          format       = "ispi-data-bundle/3",
          study        = s$study,
          experiment   = s$experiment,
          project_id   = s$project_id,
          generated_at = as.character(Sys.time()),
          manifest     = manifest,
          weights_meta = .json_safe_df(weights_meta_for(tables)),
          settings     = settings,
          settings_by_antigen = .json_safe_df(sf$by_antigen),
          annotations  = annotations,
          tables       = tables)
      }, error = function(e) list(error = paste("bundle build failed:", conditionMessage(e))))

      json <- tryCatch(
        jsonlite::toJSON(bundle, dataframe = "rows", na = "null", null = "null",
                         auto_unbox = TRUE, POSIXt = "ISO8601", force = TRUE),
        error = function(e)
          jsonlite::toJSON(list(error = paste("JSON serialization failed:", conditionMessage(e))),
                           auto_unbox = TRUE))
      writeLines(json, file)
    }
  )

  # ---- Excel bundle: same content as the RData/JSON bundles, one sheet per
  # table (+ manifest/settings/annotations), via openxlsx -- already a
  # project dependency, already used for an Excel round-trip elsewhere (see
  # std_curve_weights_module.R's agroup upload/download). Column coercion
  # reuses .json_safe_df(): int64/POSIXct/Date/factor/list columns need the
  # same "make it a plain character/numeric" treatment to write cleanly to a
  # cell as they do to serialize to JSON. The largest table in practice
  # (calib_grid) runs ~132k rows x 28 cols -- far under Excel's 1,048,576-row
  # / 16,384-column per-sheet limit, so no truncation is needed; a table that
  # somehow exceeded it would surface as a caught error below (a one-sheet
  # workbook explaining the failure) rather than a corrupt download.
  output$download_excel_bundle <- shiny::downloadHandler(
    filename = function() { s <- scope(); paste0(s$study, "_", s$experiment, "_bundle.xlsx") },
    content  = function(file) {
      s <- scope()
      sheets <- tryCatch({
        snap   <- full_snapshot()
        snap   <- snap[names(snap) != "xmap_antigen_family"]   # retired from bundle
        tables <- lapply(snap, function(df) {
          df <- .json_safe_df(df)
          if (is.null(df) || !nrow(df)) data.frame(Message = "Not computed yet.") else df
        })
        manifest <- data.frame(
          table       = names(tables),
          label       = vapply(names(tables), function(t) table_doc(t)$label, character(1)),
          n_rows      = vapply(tables, function(d) if (is.null(d)) 0L else nrow(d), integer(1)),
          description = vapply(names(tables), function(t) table_doc(t)$what, character(1)),
          stringsAsFactors = FALSE)
        sf <- .settings_frames_for_export(db_pool, s, snap$curve_lookup)
        settings <- .json_safe_df(sf$settings)
        if (is.null(settings) || !nrow(settings))
          settings <- data.frame(Message = "No settings resolved yet.")
        by_antigen <- .json_safe_df(sf$by_antigen)
        if (is.null(by_antigen) || !nrow(by_antigen))
          by_antigen <- data.frame(Message = paste(
            "Every antigen and feature uses the values on the settings sheet."))
        ann <- .annotations_for_export(db_pool, s)
        ann_sheets <- stats::setNames(
          lapply(ann, function(df) {
            df <- if (is.data.frame(df)) .json_safe_df(df) else NULL
            if (is.null(df) || !nrow(df)) data.frame(Message = "No annotations of this kind.") else df
          }),
          paste0("annotations_", names(ann)))
        c(list(manifest = manifest, weights_meta = .json_safe_df(weights_meta_for(tables)),
               settings = settings, settings_by_antigen = by_antigen), ann_sheets, tables)
      }, error = function(e)
        list(error = data.frame(message = paste("bundle build failed:", conditionMessage(e)))))

      ok <- tryCatch({ openxlsx::write.xlsx(sheets, file); TRUE }, error = function(e) FALSE)
      if (!ok)
        openxlsx::write.xlsx(
          list(error = data.frame(message = "Excel bundle could not be written.")), file)
    }
  )

  # ---- Replicates tab (Raw inputs): report + aggregated-experiment creator.
  # Reads the same frames as the tables above; a new experiment bumps the
  # shared reload trigger and the app's experiment list.
  refresh_exps <- get0("refresh_experiment_trigger", inherits = TRUE)
  replicatesServer("replicates", scope = scope, get_table = get_table, pool = db_pool,
                   reload_trigger = reload_trigger, refresh_experiments = refresh_exps)

  # ---- Results > Fit diagnostics: assessed report of the stored fit statistics
  fitDiagnosticsServer("fitdiag", scope = scope, pool = db_pool, reload_trigger = reload_trigger,
                       api = get0("compute_api", inherits = TRUE),
                       build_report = get0("sr_build", mode = "function", inherits = TRUE))

  # ---- Subtract Wavelengths tab: present only while the selected experiment has
  # 2+ wavelengths, placed just before Replicates (subtract first, then aggregate).
  # The raw tables' own outputs are the render_table() ones above.
  wsub <- wavelengthSubtractServer("wsub", scope = scope, get_table = get_table,
                                   pool = db_pool, reload_trigger = reload_trigger,
                                   refresh_experiments = refresh_exps)
  # (Rendered, not inserted: dynamic_data_ui re-renders the whole Data tab on
  # experiment / tab changes, which would drop an inserted tab.)
  output$raw_inputs_tabset <- shiny::renderUI({
    .data_tab_raw_tabset(isTRUE(tryCatch(wsub$multi(), error = function(e) FALSE)))
  })

  invisible(NULL)
}
