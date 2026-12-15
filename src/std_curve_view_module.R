# =============================================================================
# std_curve_view_module.R  --  the calibration-curve VIEWER (read + plot).
#
# Split out of the former monolithic std_curve_module.R (pure refactor: behavior
# unchanged). This half OWNS viewing: antigen/curve/method/model selectors, the
# plot (+ overlays, legend, diagnostics), and the result tables. Masking will be
# added here later (it lives in the plot, in the context of the fit).
#
# Contract with the parent / sibling calc module (shared reactiveVals):
#   scope        : reactive(list(study, experiment, project_id))  -- app scope
#   calib_dirty  : reactiveVal(int)  -- bumped when calib_* changes (job done /
#                  future mask); this module re-reads calib_* when it changes.
#   selected_curve : reactiveVal(list(curve_id, method) | NULL) -- this module
#                  WRITES the current selection so a heatmap click (later) or a
#                  sibling can observe/drive it.
# Returns list(curve_id, method, bundle) for other consumers.
# =============================================================================

# Test-sample styling by censoring class (calib_samples.censor_class, curveR >=
# 0.5.0). Hues match the Plates-gating palette (plate_gating_module.R); darker
# shades mark the beyond-LOD classes. Rows with no class (older fits) keep the
# original neutral grey.
.SC_CENSOR_STYLE <- data.frame(
  class = c("quantified", "lod_to_lloq", "below_lloq", "below_lod",
            "above_uloq", "saturated", "no_response"),
  label = c("Quantified", "Below LLOQ, above LOD", "Below LLOQ", "Below LOD",
            "Above ULOQ", "Saturated (at/above upper LOD)", "No response"),
  color = c("#21be21", "#375ace", "#375ace", "#1f3a8a",
            "#ffa500", "#b36b00", "#999999"),
  stringsAsFactors = FALSE)
.SC_LOW_CLASSES  <- c("lod_to_lloq", "below_lloq", "below_lod")
.SC_HIGH_CLASSES <- c("above_uloq", "saturated")

.sc_fmt <- function(x) ifelse(is.finite(x), trimws(formatC(x, format = "g", digits = 3)), "–")

.SC_SAME_AS_WELL <- "(same as well)"

# The specimen id for display. The layout often supplies no separate sample id and
# the importer then stores the well label as `sampleid`; show that as
# "(same as well)" rather than letting it pass for a specimen id.
.sc_specimen <- function(sampleid, well) {
  s <- as.character(sampleid); w <- as.character(well)
  same <- !is.na(s) & !is.na(w) & nzchar(s) & toupper(trimws(s)) == toupper(trimws(w))
  s[same] <- .SC_SAME_AS_WELL
  s
}

# Control wells for the Explore-fits "Controls" trace (fetch_calib_controls rows).
# Keeps included wells with a finite position on the curve's axes
# (x = predicted_log10_concentration, y = response_model). Replicates are the
# wells of this curve (one plate) with the same name, control source and
# dilution: rep_n counts them, cv_resp_pct / cv_conc_pct are 100 * sd / mean of
# the raw response and of the final concentration (NA below 2 wells). This is
# the observed spread of the wells, not pcov. Returns the rows with x, y, label,
# control_source and hover; NULL when there is nothing to draw.
.sc_control_points <- function(ctl) {
  if (is.null(ctl) || !is.data.frame(ctl) || !nrow(ctl)) return(NULL)
  n <- nrow(ctl)
  col <- function(nm) if (nm %in% names(ctl)) suppressWarnings(as.numeric(ctl[[nm]])) else rep(NA_real_, n)
  chr <- function(nm) if (nm %in% names(ctl)) as.character(ctl[[nm]]) else rep(NA_character_, n)
  x <- col("predicted_log10_concentration")
  if (all(!is.finite(x))) x <- col("predicted_concentration")
  d <- data.frame(x = x, y = col("response_model"), well = chr("well"),
                  dilution = col("dilution"), raw = col("assay_response_raw"),
                  conc = col("final_concentration"), stringsAsFactors = FALSE)
  inc <- if ("included" %in% names(ctl)) !(as.logical(ctl$included) %in% FALSE) else rep(TRUE, n)
  lab <- lin_control_label(chr("sampleid"), d$well, chr("source"), NULL, d$dilution)
  src <- trimws(chr("source"))
  src[is.na(src) | src %in% c("", "__none__") | toupper(src) == toupper(trimws(lab))] <- NA_character_
  d$label <- lab; d$control_source <- src
  d <- d[inc & is.finite(d$x) & is.finite(d$y), , drop = FALSE]
  if (!nrow(d)) return(NULL)
  cv <- function(v) { v <- v[is.finite(v)]; if (length(v) < 2L || mean(v) <= 0) NA_real_ else 100 * stats::sd(v) / mean(v) }
  key <- paste(d$label, ifelse(is.na(d$control_source), "", d$control_source), d$dilution, sep = "\r")
  d$rep_n <- as.integer(ave(seq_len(nrow(d)), key, FUN = length))
  d$cv_resp_pct <- as.numeric(tapply(d$raw, key, cv)[key])
  d$cv_conc_pct <- as.numeric(tapply(d$conc, key, cv)[key])
  dil <- ifelse(is.finite(d$dilution), paste0("1:", format(d$dilution, trim = TRUE, scientific = FALSE)), "–")
  pct <- function(v) ifelse(is.finite(v), sprintf("%.1f%%", v), "–")
  d$hover <- paste0(
    "Control: ", d$label,
    "<br>control source: ", ifelse(is.na(d$control_source), "–", d$control_source),
    "<br>dilution: ", dil, " | well ", ifelse(is.na(d$well), "–", d$well),
    "<br>response: ", .sc_fmt(d$raw),
    "<br>concentration (x dilution): ", .sc_fmt(d$conc),
    ifelse(d$rep_n >= 2L,
           paste0("<br>replicates on this plate: ", d$rep_n,
                  "<br>CV% response: ", pct(d$cv_resp_pct), " | CV% concentration: ", pct(d$cv_conc_pct)),
           ""))
  rownames(d) <- NULL
  d
}

# The Back-calculated samples table: the curve's identity (experiment, plate,
# antigen, feature, method), the plate well, the specimen id (replacing sampleid),
# then the rest of the stored columns.
.sc_samples_view <- function(smp, id) {
  n <- nrow(smp)
  lead <- id[rep(1L, n), c("experiment", "plate"), drop = FALSE]
  well <- if ("well" %in% names(smp)) as.character(smp$well) else rep(NA_character_, n)
  sid  <- if ("sampleid" %in% names(smp)) smp$sampleid else rep(NA_character_, n)
  front <- cbind(lead, well = well,
                 id[rep(1L, n), c("antigen", "feature", "method"), drop = FALSE],
                 specimen_id = .sc_specimen(sid, well), row.names = NULL)
  rest <- smp[, setdiff(names(smp), c("sampleid", "well")), drop = FALSE]
  cbind(front, rest, row.names = NULL)
}

# Curve plot: standards masked automatically by the hook rule. A falling
# (downward) open triangle, so it reads apart from manual masks (open circles)
# and from the filled fit points.
SC_HOOK_STYLE <- list(label = "Standard (masked: hook)", color = "#E66101",
                      symbol = "triangle-down-open")

# Low-end (dilute-end) calibrator outliers (i-spi-compute >= 1.6.0). A purple
# open diamond: a ring around a flagged well that stays in the fit (handling =
# flag), and the point itself when the rule left it out of the fit (= mask).
SC_LOW_STYLE <- list(flag_label = "Low-end outlier (flagged, in fit)",
                     mask_label = "Standard (masked: low-end outlier)",
                     color = "#7B3294", symbol = "diamond-open")

# Plot-side view of the low-end record: which standard rows are flagged, with a
# hover sentence. `sp` = the curve's standards (dilution), `le` =
# fetch_calib_low_end(). Returns list(flagged = logical, hover = character),
# both of length nrow(sp); everything FALSE/"" without a record.
.sc_low_end_rows <- function(sp, le) {
  n <- if (is.null(sp)) 0L else nrow(sp)
  out <- list(flagged = rep(FALSE, n), hover = rep("", n))
  if (!n || is.null(le) || is.null(le$flags) || !nrow(le$flags) || !("dilution" %in% names(sp))) return(out)
  key <- round(suppressWarnings(as.numeric(sp$dilution)), 6)
  m <- match(key, round(le$flags$dilution, 6))
  out$flagged <- !is.na(m)
  f <- le$flags[m[out$flagged], , drop = FALSE]
  fold <- 10^f$deviation
  what <- ifelse(f$side == "high", "spike", "dip")
  how <- ifelse(f$method %in% "within_curve", "against the curve's own other dilute levels",
                "against the same dilution on the other plates of the fit group")
  out$hover[out$flagged] <- sprintf(
    " — LOW-END OUTLIER (%s): %.2g× the expected value, %.1f robust SD %s. %s",
    what, fold, abs(f$z), how,
    if (identical(le$handling, "mask") && any(f$masked %in% TRUE))
      "Left out of the fit; set Low-end handling to flag or none and recompute to keep it"
    else "Kept in the fit; set Low-end handling to none and recompute to drop the flag, or to mask to leave it out")
  out
}

# Parameters-tab caption fragment for the low-end rule. NULL for runs that
# predate the setting so their caption is unchanged.
.sc_low_end_caption <- function(le) {
  if (is.null(le) || is.null(le$handling) || is.na(le$handling) || !nzchar(le$handling)) return(NULL)
  if (identical(le$handling, "none")) return("Low-end handling: none")
  if (!is.na(le$not_assessed) && nzchar(le$not_assessed))
    return(sprintf("Low-end handling: %s — not assessed (%s)", le$handling, le$not_assessed))
  nf <- if (is.null(le$flags)) 0L else nrow(le$flags)
  if (!nf) return(sprintf("Low-end handling: %s — no outlier at the dilute end", le$handling))
  nm <- sum(le$flags$masked %in% TRUE)
  fb <- any(le$flags$method %in% "within_curve")
  sprintf("Low-end handling: %s — %d dilute-end well%s flagged%s%s", le$handling, nf,
          if (nf == 1L) "" else "s",
          if (identical(le$handling, "mask")) sprintf(", %d left out of the fit", nm) else ", kept in the fit",
          if (fb) " (within-curve check: small fit group)" else "")
}

# Parameters tab: the stored terms plus a plain-language meaning for the noise
# terms (curveR >= 0.6.0 stores sigma_add and cv instead of sigma_resid /
# sigma_obs under the additive + proportional noise model).
.SC_TERM_MEANING <- c(
  sigma_resid = "Residual SD of the standards around the curve (fitting scale)",
  sigma_obs   = "Observation noise SD (fitting scale)",
  nu          = "Degrees of freedom of the Student-t observation noise",
  sigma_add   = "Additive noise floor, raw response units (additive + proportional model)",
  cv          = "Proportional noise: SD as a fraction of the response (additive + proportional model)")
.sc_params_view <- function(p) {
  if (is.null(p) || !nrow(p)) return(p)
  meaning <- unname(.SC_TERM_MEANING[as.character(p$term)])
  cbind(p, meaning = ifelse(is.na(meaning), "", meaning), stringsAsFactors = FALSE)
}

# One-line caption: the fit's noise model and the response adjustment
# (offset c added because some responses were <= 0; blank value subtracted).
# NULL/zero-row `resp` (older fits) gives the constant-noise caption.
.sc_response_caption <- function(resp, le = NULL) {
  nm  <- if (!is.null(resp) && nrow(resp)) as.character(resp$noise_model[1]) else "constant"
  off <- if (!is.null(resp) && nrow(resp)) suppressWarnings(as.numeric(resp$response_offset[1])) else 0
  bv  <- if (!is.null(resp) && nrow(resp)) suppressWarnings(as.numeric(resp$blank_value[1])) else 0
  if (is.na(nm) || !nzchar(nm)) nm <- "constant"
  lbl <- if (identical(nm, "add_prop")) "additive + proportional (sigma_add, cv)" else "constant"
  parts <- sprintf("Noise model: %s", lbl)
  if (is.finite(bv) && bv != 0)  parts <- c(parts, sprintf("blank value subtracted: %s", signif(bv, 4)))
  if (is.finite(off) && off > 0) parts <- c(parts, sprintf("response offset c = %s added to every well (some responses were ≤ 0)", signif(off, 4)))
  else                            parts <- c(parts, "no response offset")
  hk <- .sc_hook_caption(resp)
  if (!is.null(hk)) parts <- c(parts, hk)
  lc <- .sc_low_end_caption(le)
  if (!is.null(lc)) parts <- c(parts, lc)
  paste(parts, collapse = " · ")
}

# Hook (prozone) handling of the fit, for the caption (i-spi-compute >= 1.4.0).
# NULL for runs that predate the setting (no hook key) so their caption is
# unchanged.
.sc_hook_caption <- function(resp) {
  if (is.null(resp) || !nrow(resp) || !("hook_handling" %in% names(resp))) return(NULL)
  hh <- as.character(resp$hook_handling[1])
  if (is.na(hh) || !nzchar(hh)) return(NULL)
  if (identical(hh, "correct")) return("Hook handling: prozone correction (legacy)")
  if (identical(hh, "none"))    return("Hook handling: none")
  col <- function(nm) if (nm %in% names(resp)) resp[[nm]][1] else NA
  det <- col("hook_detected"); nm <- suppressWarnings(as.integer(col("hook_n_masked")))
  na  <- suppressWarnings(as.integer(col("hook_n_affected")))
  dr  <- suppressWarnings(as.numeric(col("hook_max_drop_sd")))
  # No per-curve row (runs of i-spi-compute 1.4.0 kept only one fit group's
  # rows): the handling is known, the outcome is not -- the plot's hook
  # symbols still show what was masked.
  if (is.na(as.logical(det))) return("Hook handling: mask")
  if (!isTRUE(as.logical(det))) return("Hook handling: mask \u2014 no hook detected")
  txt <- sprintf("Hook handling: mask \u2014 hook detected, %s standard level%s masked automatically%s",
                 .sc_fmt_int(nm), if (identical(nm, 1L)) "" else "s",
                 if (is.finite(dr)) sprintf(" (peak drop %.1f noise SD)", dr) else "")
  if (isTRUE(as.logical(col("hook_unresolved"))))
    txt <- sprintf("%s; HOOK UNRESOLVED: %s of %s hooked levels masked (%s)", txt,
                   .sc_fmt_int(nm), .sc_fmt_int(na),
                   switch(as.character(col("hook_guard")), cap = "masking cap",
                          min_levels = "too few levels would remain",
                          min_below_peak = "too few levels below the peak", "guard"))
  txt
}
.sc_fmt_int <- function(x) if (length(x) && is.finite(x)) as.character(x) else "?"

# Natural-unit label of a log10 fitting-scale response: undo the offset and add
# back the blank value, so the axis reads in the assay's own units.
.sc_y_natural <- function(v, offset = 0, blank_value = 0) {
  10^v - (if (is.finite(offset)) offset else 0) + (if (is.finite(blank_value)) blank_value else 0)
}

# Hover text for back-calculated samples: class, point estimate, the asymmetric
# 95% predictive interval, and the threshold probabilities. Every piece is
# optional so older rows (no out-of-range columns) still get a sensible tooltip.
.sc_sample_hover <- function(smp) {
  n   <- nrow(smp)
  col <- function(nm) if (nm %in% names(smp)) suppressWarnings(as.numeric(smp[[nm]]))
                      else rep(NA_real_, n)
  cls <- if ("censor_class" %in% names(smp)) as.character(smp$censor_class) else rep(NA_character_, n)
  lab <- .SC_CENSOR_STYLE$label[match(cls, .SC_CENSOR_STYLE$class)]
  lab[is.na(lab)] <- "Test sample"
  lo <- col("conc_q_lo"); hi <- col("conc_q_hi")
  up_unb <- (!is.finite(hi) & col("frac_draws_above_d") > 0.025) %in% TRUE
  ivl <- ifelse(is.finite(lo) | is.finite(hi) | up_unb,
                paste0("<br>95% interval [",
                       ifelse(is.finite(lo), .sc_fmt(lo), "above the curve"), ", ",
                       ifelse(up_unb, "unbounded", .sc_fmt(hi)), "]"), "")
  pr <- function(nm, txt) { v <- col(nm); ifelse(is.finite(v), sprintf("<br>%s %.2f", txt, v), "") }
  sid <- if ("sampleid" %in% names(smp)) as.character(smp$sampleid) else rep("", n)
  # Lead with the plate well; the specimen id follows only when it says something
  # other than the well (it is often the well label itself).
  wl <- if ("well" %in% names(smp)) as.character(smp$well) else rep(NA_character_, n)
  spec <- .sc_specimen(sid, wl)
  head_txt <- ifelse(is.na(wl) | !nzchar(wl), ifelse(is.na(sid), "", sid),
                     paste0(wl, ifelse(is.na(spec) | spec == .SC_SAME_AS_WELL, "", paste0(" (specimen ", spec, ")"))))
  # What identifies the sample: its patient and timeperiod (blank when not recorded).
  idv <- function(nm) {
    v <- if (nm %in% names(smp)) as.character(smp[[nm]]) else rep(NA_character_, n)
    ifelse(is.na(v) | v %in% c("", "__none__"), "–", v)
  }
  who <- paste0("<br>patientid ", idv("patientid"), " · timeperiod ", idv("timeperiod"))
  paste0("<b>", head_txt, "</b> — ", lab, who,
         "<br>Concentration ", .sc_fmt(col("final_concentration")), ivl,
         pr("p_below_lloq", "P(< LLOQ)"), pr("p_above_uloq", "P(> ULOQ)"),
         pr("p_below_cutoff", "P(< cutoff)"),
         "<br>%CV ", .sc_fmt(col("pcov")))
}

stdCurveViewUI <- function(id) {
  ns <- shiny::NS(id)
  shiny::fluidRow(
    shiny::column(
      width = 3,
      shiny::wellPanel(
        shiny::h4("Standard curve"),
        shiny::uiOutput(ns("current_experiment_label")),
        shiny::uiOutput(ns("scope_debug")),
        shiny::uiOutput(ns("antigen_ui")),
        shiny::uiOutput(ns("source_ui")),
        shiny::uiOutput(ns("curve_ui")),
        shiny::tags$hr(),
        shiny::uiOutput(ns("method_ui")),
        shiny::uiOutput(ns("estimate_view_ui")),
        shiny::uiOutput(ns("model_ui")),
        if (pattern_cards_enabled()) shiny::tagList(
          shiny::checkboxInput(ns("show_cards"), "Show pattern cards for this curve", value = FALSE),
          help_icon("compute.standard_curve.card_strip", ns)),
        shiny::tags$hr(),
        shiny::tags$div(
          shiny::checkboxInput(ns("precision_smooth"),
            "Smooth precision profile (LOESS)", value = FALSE),
          help_icon("compute.standard_curve.bayes_draws", ns),
          shiny::tags$div(style = "font-size:11px;color:#787878;",
            "A cosmetic smoother over the precision profile for presentation. It does ",
            "not change the fit or the estimates \u2014 raise Bayesian sampling on the ",
            "Compute-fits tab to reduce real Monte-Carlo variability first.")
        )
      )
    ),
    shiny::column(
      width = 9,
      shiny::uiOutput(ns("sc_status")),
      shiny::uiOutput(ns("sc_plot_area"))
    )
  )
}

stdCurveViewServer <- function(id, pool, scope = NULL,
                               calib_dirty = shiny::reactiveVal(0),
                               selected_curve = shiny::reactiveVal(NULL)) {
  shiny::moduleServer(id, function(input, output, session) {
    `%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
    ns <- session$ns

    is_valid_sel <- function(x) !is.null(x) && length(x) && !is.na(x[1]) &&
                                nzchar(x[1]) && !(x[1] %in% c("Click here"))
    cur <- shiny::reactive({
      if (!is.null(scope)) scope() else list(study = NULL, experiment = NULL, project_id = NA)
    })

    lookup <- shiny::reactive({
      s <- cur()
      if (!is_valid_sel(s$study) || !is_valid_sel(s$experiment))
        return(fetch_curve_lookup(pool, study = "__no_such_study__"))   # DB -> 0 rows, no whole-table load
      # DB-side scope filter (was: whole curve_lookup pulled to R then filtered).
      fetch_curve_lookup(pool, study = s$study, experiment = s$experiment,
                         project = if (is.na(s$project_id)) NULL else s$project_id)
    })

    response_lbl <- shiny::reactive({
      s <- cur(); shiny::req(is_valid_sel(s$study), is_valid_sel(s$experiment))
      response_label(response_var_of(fetch_raw_header(pool, project = s$project_id, study = s$study, experiment = s$experiment)))
    })

    output$current_experiment_label <- shiny::renderUI({
      s <- cur()
      if (!is_valid_sel(s$study) || !is_valid_sel(s$experiment))
        return(shiny::helpText("Select a study and experiment to view standard curves."))
      shiny::tagList(
        shiny::tags$b(sprintf("%s / %s", s$study, s$experiment)),
        shiny::br(), shiny::tags$small(sprintf("Assay response: %s", response_lbl())),
        shiny::tags$hr())
    })

    output$scope_debug <- shiny::renderUI({
      if (!isTRUE(getOption("ispi.std_curve_debug", FALSE))) return(NULL)
      s <- cur()
      lk <- tryCatch(lookup(), error = function(e) structure(data.frame(), err = conditionMessage(e)))
      shiny::tags$pre(style = "font-size:11px;background:#f6f6f6;padding:6px;border:1px solid #ddd;",
        paste(collapse = "\n", c(
          sprintf("cur = [%s / %s / %s]", s$study %||% "NULL", s$experiment %||% "NULL", s$project_id %||% "NULL"),
          sprintf("lookup(): %s rows", if (is.null(lk)) "NULL" else nrow(lk)),
          sprintf("antigens = [%s]", if (!is.null(lk) && nrow(lk)) paste(sort(unique(lk$antigen)), collapse=", ") else ""),
          sprintf("input antigen/curve/method = [%s / %s / %s]",
                  input$antigen %||% "NULL", input$curve %||% "NULL", input$method %||% "NULL"))))
    })

    # Antigen selector choices: plain antigen names when every antigen in scope
    # has exactly one feature (today's behavior, unchanged); otherwise
    # feature/antigen composite keys so curves sharing one antigen across
    # several analytes (e.g. a combined flow experiment) stay distinguishable.
    # Same "\u001f"-joined composite-key convention as
    # std_curve_weights_module.R's fit_target selector.
    antigen_choices <- shiny::reactive({
      lk <- lookup()
      if (is.null(lk) || !nrow(lk)) return(setNames(character(0), character(0)))
      pairs <- unique(lk[, c("feature", "antigen")])
      pairs <- pairs[order(pairs$feature, pairs$antigen), , drop = FALSE]
      if (length(unique(pairs$feature)) <= 1) {
        ags <- sort(unique(pairs$antigen))
        return(setNames(ags, ags))
      }
      vals <- paste(pairs$feature, pairs$antigen, sep = "\u001f")
      labs <- sprintf("%s / %s", pairs$feature, pairs$antigen)
      setNames(vals, labs)
    })

    # Parse an antigen_ui selection back into (feature, antigen); feature is
    # NA when the plain (non-composite) form is in use.
    .parse_antigen_sel <- function(x) {
      if (is.null(x) || !nzchar(x)) return(list(feature = NA_character_, antigen = NA_character_))
      if (grepl("\u001f", x, fixed = TRUE)) {
        fa <- strsplit(x, "\u001f", fixed = TRUE)[[1]]
        list(feature = fa[1], antigen = fa[2])
      } else {
        list(feature = NA_character_, antigen = x)
      }
    }

    output$antigen_ui <- shiny::renderUI({
      ags <- antigen_choices()
      keep <- shiny::isolate(input$antigen)
      sel <- if (!is.null(keep) && nzchar(keep) && keep %in% ags) keep
             else if (length(ags)) ags[1] else NULL
      shiny::selectizeInput(session$ns("antigen"), "Antigen", choices = ags, selected = sel)
    })

    # Pretty-print the `source` natural-key value: the '__none__' sentinel (and
    # blanks) mean "no source recorded".
    src_label <- function(x) {
      x <- as.character(x)
      ifelse(is.na(x) | x %in% c("__none__", ""), "(no source)", x)
    }

    # All curves for the selected antigen, BEFORE any source narrowing. `source`
    # is part of the 10-column curve natural key, so one antigen can carry
    # several curves that differ only by source; those are indistinguishable in
    # the Curve dropdown without the dedicated selector below.
    antigen_curves <- shiny::reactive({
      shiny::req(input$antigen)
      lk <- lookup()
      if (is.null(lk) || !nrow(lk)) return(lk[0, , drop = FALSE])
      sel <- .parse_antigen_sel(input$antigen)
      if (!is.na(sel$feature))
        lk[lk$antigen == sel$antigen & lk$feature == sel$feature, , drop = FALSE]
      else
        lk[lk$antigen == sel$antigen, , drop = FALSE]
    })

    # Distinct standard-curve sources present for the current antigen.
    antigen_sources <- shiny::reactive({
      ac <- antigen_curves()
      if (is.null(ac) || !nrow(ac)) character(0)
      else sort(unique(as.character(ac$source)))
    })

    # Source selector -- rendered ONLY when the antigen actually has more than
    # one source to choose between (a lone source needs no picker).
    output$source_ui <- shiny::renderUI({
      srcs <- antigen_sources()
      if (length(srcs) < 2) return(NULL)
      choices <- stats::setNames(srcs, src_label(srcs))
      keep <- shiny::isolate(input$source)
      sel  <- if (!is.null(keep) && keep %in% srcs) keep else srcs[[1]]
      shiny::selectizeInput(session$ns("source"), "Standard curve source",
                            choices = choices, selected = sel)
    })

    # Curves for the selected antigen AND source. With >1 source we pin to the
    # chosen one (defaulting to the first until the selector initialises); with a
    # single source the antigen set is used unchanged.
    matching_curves <- shiny::reactive({
      ac <- antigen_curves()
      if (is.null(ac) || !nrow(ac)) return(ac)
      srcs <- antigen_sources()
      if (length(srcs) >= 2) {
        ssel <- input$source
        if (is.null(ssel) || !(ssel %in% srcs)) ssel <- srcs[[1]]
        ac <- ac[as.character(ac$source) == ssel, , drop = FALSE]
      }
      ac
    })

    output$curve_ui <- shiny::renderUI({
      mc <- matching_curves()
      if (is.null(mc) || !nrow(mc))
        return(shiny::selectizeInput(session$ns("curve"), "Curve", choices = character(0)))
      # Fold source into the label too, so curves stay distinguishable even when
      # the source picker is hidden (single source) or ignored.
      labels <- with(mc, {
        base <- paste0("plate=", plateid, " | feat=", feature,
                       " | dil=", nominal_sample_dilution, " | \u03bb=", wavelength)
        has_src <- !(is.na(source) | source %in% c("__none__", ""))
        ifelse(has_src, paste0(base, " | src=", source), base)
      })
      choices <- setNames(as.character(mc$curve_id), labels)
      keep <- shiny::isolate(input$curve)
      sel <- if (!is.null(keep) && keep %in% choices) keep
             else if (length(choices)) choices[[1]] else NULL
      shiny::selectizeInput(session$ns("curve"), "Curve", choices = choices, selected = sel)
    })

    curve_id <- shiny::reactive({ shiny::req(input$curve); input$curve })
    method   <- shiny::reactive(input$method)

    # Pattern cards for the plate fit on screen (card_strip.R): evaluated on demand,
    # once per experiment and fit state, never part of the plot.
    # From the stored check when stored_strip.R is loaded (the card_strip.R engine path is the fallback).
    if (exists("cardStripStoredServer", mode = "function"))
      cardStripStoredServer("cards", pool = pool, scope = cur, curve_id = curve_id, method = method,
                            enabled = function() isTRUE(input$show_cards), calib_dirty = calib_dirty)
    else if (exists("cardStripServer", mode = "function"))
      cardStripServer("cards", pool = pool, scope = cur, curve_id = curve_id, method = method,
                      enabled = function() isTRUE(input$show_cards), calib_dirty = calib_dirty)

    output$method_ui <- shiny::renderUI({
      cid <- curve_id()
      meths <- tryCatch(fetch_calib_methods(pool, cid), error = function(e) character(0))
      pretty <- c(bayesian = "Bayesian", frequentist = "Frequentist")
      labs <- ifelse(meths %in% names(pretty), pretty[meths], meths)
      choices <- if (length(meths)) stats::setNames(meths, labs) else character(0)
      keep <- shiny::isolate(input$method)
      sel  <- if (!is.null(keep) && keep %in% meths) keep
              else if (length(meths)) meths[1] else NULL
      shiny::selectInput(session$ns("method"), "Method (view)", choices = choices, selected = sel)
    })

    # Sample estimates shown on the curve: Classic (default), the prior-based
    # (posterior) values, or both. The control exists only when the loaded
    # samples carry prior-based values (posterior_display.R); otherwise the plot
    # is the classic plot, unchanged.
    has_posterior <- shiny::reactive({
      if (!isTRUE(has_calib())) return(FALSE)
      pd_has_posterior(bundle()$samples)
    })
    output$estimate_view_ui <- shiny::renderUI({
      if (!isTRUE(has_posterior())) return(NULL)
      keep <- shiny::isolate(input$estimate_view)
      shiny::tagList(
        shiny::radioButtons(session$ns("estimate_view"), "Sample estimates",
          choices = PD_VIEW_CHOICES,
          selected = if (!is.null(keep) && keep %in% PD_VIEW_CHOICES) keep else "classic",
          inline = TRUE),
        help_icon("compute.standard_curve.posterior_view", ns))
    })
    estimate_view <- shiny::reactive({
      v <- input$estimate_view
      if (isTRUE(has_posterior()) && !is.null(v) && v %in% PD_VIEW_CHOICES) v else "classic"
    })

    # Publish the current selection for sibling modules (heatmap click, etc.).
    shiny::observe({
      cid <- tryCatch(curve_id(), error = function(e) NULL)
      m   <- tryCatch(method(),  error = function(e) NULL)
      if (!is.null(cid) && !is.null(m)) selected_curve(list(curve_id = cid, method = m))
    })

    # -- the one bundle every panel reads from. calib_dirty() forces a refetch
    #    when a sibling changes calib_* (job completes; future: mask save).
    bundle <- shiny::reactive({
      calib_dirty()
      shiny::req(curve_id(), method())
      fetch_calib_bundle(pool, curve_id(), method())
    })

    has_calib <- shiny::reactive({
      if (!shiny::isTruthy(curve_id()) || !shiny::isTruthy(method())) return(FALSE)
      b <- bundle(); nrow(b$fit_best) > 0 && nrow(b$grid) > 0
    })

    # Curve-level staleness (calib_recalc_flag): set when a batched mask/unmask
    # save deferred its recompute (see keep_fits_input / apply_mask/apply_unmask
    # delete_fits = FALSE). Method-agnostic by design -- both the frequentist and
    # Bayesian fits for this curve are equally out of date, so the same flag
    # drives the banner/border regardless of which method tab is selected.
    # calib_dirty() refreshes it after any mask/unmask save or completed job.
    stale_info <- shiny::reactive({
      calib_dirty()
      cid <- tryCatch(curve_id(), error = function(e) NULL)
      if (!shiny::isTruthy(cid)) return(list(stale = FALSE))
      tryCatch(curve_recalc_flag(pool, cid), error = function(e) list(stale = FALSE))
    })

    # Big red border + label wrapper, applied around the plot area whenever the
    # viewed curve is flagged stale -- independent of has_calib() (the whole
    # point of deferring is that the OLD fit stays visible while stale).
    stale_wrap <- function(...) {
      si <- stale_info()
      if (!isTRUE(si$stale)) return(shiny::tagList(...))
      shiny::tags$div(
        style = paste("border: 4px solid #D32F2F; border-radius: 4px;",
                      "padding: 8px; background: #FFF5F5;"),
        shiny::tags$div(
          style = "color:#D32F2F;font-weight:bold;font-size:14px;margin-bottom:6px;",
          "\u26a0 FITS OUT OF DATE \u2014 masking changes are pending recalculation ",
          "(frequentist and Bayesian). Submit a fit job on the Compute-fits tab to refresh."),
        if (!is.na(si$reason) && nzchar(si$reason))
          shiny::tags$div(style = "color:#a33;font-size:11px;margin-bottom:6px;",
                          sprintf("Reason: %s", si$reason)),
        ...)
    }

    # -- status banner (per-curve) ----------------------------------------
    output$sc_status <- shiny::renderUI({
      if (!isTRUE(has_calib())) {
        return(shiny::div(class = "well", style = "background:#f5f5f5;",
          shiny::strong("No fitted calibration for this curve/method yet."),
          shiny::br(),
          shiny::span("Use the ", shiny::strong("Compute fits"), " tab to submit a fit; ",
                      "results appear here when done.")))
      }
      b <- bundle(); resp <- response_lbl()
      shiny::div(style = "margin:4px 0 8px;",
        shiny::strong("Fitted: "), family_label(b$fit_best$model_name[1]),
        shiny::span(sprintf("  \u00b7  %s  \u00b7  response: %s", method(), resp)))
    })

    output$sc_plot_area <- shiny::renderUI({
      if (!isTRUE(has_calib())) return(NULL)
      stale_wrap(
        shiny::tabsetPanel(
          shiny::tabPanel("Curve",
            shinycssloaders::withSpinner(
              plotly::plotlyOutput(ns("curve_plot"), height = "460px"), type = 4, color = "#337ab7"),
            shiny::tags$div(style = "font-size:11px;color:#787878;margin:2px 0 4px;",
              "Test samples are coloured by censoring class; hover one for its 95% interval ",
              "and threshold probabilities. Samples beyond the curve's asymptotes sit at the plot edges. ",
              "Click \"Controls\" in the legend to show the control wells (hover: control source, dilution, replicate CV%).",
              help_icon("compute.standard_curve.out_of_range", ns)),
            shiny::uiOutput(ns("posterior_notes")),
            if (exists("cardStripUI", mode = "function")) cardStripUI(ns("cards")),
            shiny::uiOutput(ns("fda_ribbon_area")),
            shiny::uiOutput(ns("mask_selection")),
            shiny::uiOutput(ns("unmask_selection")),
            shiny::uiOutput(ns("diagnostics_panel"))),
          shiny::tabPanel("Precision",
            shinycssloaders::withSpinner(
              plotly::plotlyOutput(ns("precision_plot"), height = "460px"), type = 4, color = "#337ab7"),
            shiny::uiOutput(ns("precision_panel"))),
          shiny::tabPanel("Model selection", DT::DTOutput(ns("fits_table"))),
          shiny::tabPanel("Parameters",      DT::DTOutput(ns("params_table"))),
          shiny::tabPanel("Back-calculated samples",
            shiny::div(style = "margin:6px 0;",
              shiny::downloadButton(ns("dl_samples_csv"), "Samples (.csv)", class = "btn-xs"),
              shiny::downloadButton(ns("dl_curve_xlsx"), "All data for this curve (.xlsx)", class = "btn-xs"),
              shiny::tags$small(class = "text-muted", style = "margin-left:8px;",
                "The workbook has the samples, standards, blanks, model selection, parameters, gates, LOQ/LOD limits and fitted grid of the selected plate, antigen and method.")),
            DT::DTOutput(ns("samples_table")))
        ))
    })

    # -- curve plot: ONE visualization for both methods, from the shared
    #    calib_* contract. Fitted line + CI band from calib_grid; observed
    #    standards from calib_standards (split on `included`); INDIVIDUAL blanks
    #    parked at the left edge (blanks have no concentration -- x is plotting
    #    only). X-range = padded union of standard + sample concentrations. Axis
    #    positions are log10 (decade spacing); tick LABELS are natural units.
    #    Every point carries customdata (type|well|dilution) so clicks can
    #    identify it for masking.
    # TRUE once curve_plot has rendered and registered its click event; the click
    # observer waits for it (mask_click_data) so plotly does not warn at sign-in.
    click_ready <- shiny::reactiveVal(FALSE)

    # Notes under the plot for the prior-based view (flat prior, high noise,
    # samples not drawn). Nothing in Classic or without prior-based values.
    output$posterior_notes <- shiny::renderUI({
      if (estimate_view() == "classic") return(NULL)
      notes <- pd_notes(bundle()$samples)
      shiny::tagList(
        shiny::tags$div(style = "font-size:11px;color:#787878;margin:2px 0 4px;",
          "Prior-based view: a diamond at the median with a bar for the 95% interval; a cross inside the ",
          "diamond marks a value that rests mostly on the prior. The strip below the curve shows, for each ",
          "sample, the probability of being below the LLOQ.",
          help_icon("compute.standard_curve.posterior_view", ns)),
        lapply(notes, function(nt)
          shiny::tags$details(style = "margin:2px 0 4px;font-size:12px;",
            shiny::tags$summary(shiny::span(class = "label label-warning", nt$label), " ",
              if (nt$id == "flat_prior") "Read the prior-based values with care in this fit group."
              else "Details"),
            shiny::tags$div(style = "margin:4px 0 4px 12px;", nt$text, help_icon(nt$help, ns)))))
    })

    output$curve_plot <- plotly::renderPlotly({
      prog <- shiny::Progress$new(session = session); on.exit(prog$close())
      prog$set(message = "Loading curve data\u2026", value = 0.2)
      b <- bundle(); shiny::req(nrow(b$grid) > 0)
      g    <- b$grid[order(b$grid$log10_concentration), ]
      resp <- response_lbl()
      cid  <- curve_id(); meth <- method()
      num  <- function(x) suppressWarnings(as.numeric(x))

      # Standards (already on the fit scale).
      sp <- tryCatch(fetch_calib_standards(pool, cid, meth), error = function(e) NULL)
      if (!is.null(sp) && nrow(sp)) {
        sp$log10_concentration <- num(sp$log10_concentration)
        sp$response_model      <- num(sp$response_model)
        sp <- sp[is.finite(sp$log10_concentration) & is.finite(sp$response_model), , drop = FALSE]
      }
      # Samples -- back-calculated concentration on x; y = the fitted response at
      # that concentration (a back-calc sample lies ON the curve by construction:
      # c = f^-1(r) so (c, r) = (c, f(c))). Interpolate the grid for y.
      smp <- tryCatch(fetch_calib_samples(pool, cid, meth), error = function(e) NULL)
      # smp_x <- if (!is.null(smp) && nrow(smp)) {
      #   cc <- num(smp$predicted_concentration); cc[!is.finite(cc) | cc <= 0] <- NA
      #   cc2 <- num(smp$predicted_concentration); cc2[!is.finite(cc2) | cc2 <= 0] <- NA
      #   log10(ifelse(is.na(cc), cc2, cc))
      # } else numeric(0)
      # smp_x <- smp_x[is.finite(smp_x)]
      smp_df <- if (!is.null(smp) && nrow(smp)) {
        data.frame(x = num(smp$predicted_concentration),   # already log10(conc) = x-hat
                   cls = if ("censor_class" %in% names(smp)) as.character(smp$censor_class)
                         else NA_character_,
                   hover = .sc_sample_hover(smp), stringsAsFactors = FALSE)
      } else data.frame(x = numeric(0), cls = character(0), hover = character(0))
      smp_x <- smp_df$x[is.finite(smp_df$x)]
      # X-range = padded union of ACTUAL data (standards + samples); grid excluded.
      std_x <- if (!is.null(sp) && nrow(sp)) sp$log10_concentration else numeric(0)
      xs <- c(std_x, smp_x)
      # Prior-based layers (Posterior / Both): keep the medians inside the range.
      view <- estimate_view()
      pdp <- NULL
      if (view != "classic") {
        lq <- if (!is.null(b$diagnostics) && nrow(b$diagnostics) && "lloq_log10" %in% names(b$diagnostics))
                suppressWarnings(as.numeric(b$diagnostics$lloq_log10[1])) else NA_real_
        pdp <- pd_prepare(smp, lq)
        xs <- c(xs, pdp$x_med[pdp$drawn])
      }
      xs <- xs[is.finite(xs)]
      if (!length(xs)) xs <- c(0, 1)
      xmin <- min(xs); xmax <- max(xs)
      span <- max(xmax - xmin, 0.5); pad <- 0.04 * span
      xlo <- xmin - pad; xhi <- xmax + pad
      # Blanks sit just inside the (data-driven) left edge, in their own gutter.
      blank_x <- xlo + 0.015 * (xhi - xlo)
      decs <- seq(ceiling(xlo), floor(xhi))
      if (!length(decs)) decs <- round(c(xlo, xhi))
      dec_label <- function(k) { v <- 10^k
        if (v >= 1e5 || v < 1e-2) formatC(v, format = "g", digits = 2)
        else formatC(v, format = "fg", big.mark = ",", drop0trailing = TRUE) }
      ticktext <- vapply(decs, dec_label, character(1))

      # y-scale: determine whether response_model is log10(raw) from the persisted
      # data (the actual fit output), so tick LABELS can show natural units.
      # The raw response is first put through the fit's response adjustment
      # (blank value subtracted, offset c added when some responses were <= 0).
      rs <- b$response
      y_off <- if (!is.null(rs) && nrow(rs)) num(rs$response_offset[1]) else 0
      y_bv  <- if (!is.null(rs) && nrow(rs)) num(rs$blank_value[1]) else 0
      if (!is.finite(y_off)) y_off <- 0
      if (!is.finite(y_bv))  y_bv  <- 0
      y_is_log <- TRUE
      if (!is.null(sp) && nrow(sp)) {
        raw <- num(sp$assay_response_raw); mod <- sp$response_model
        adj <- raw - y_bv + y_off
        ok <- is.finite(adj) & adj > 0 & is.finite(mod)
        if (sum(ok) >= 3)
          y_is_log <- isTRUE(mean(abs(mod[ok] - log10(adj[ok])), na.rm = TRUE) < 0.05)
      }

      prog$set(message = "Rendering plot\u2026", value = 0.75)
      p <- plotly::plot_ly(source = session$ns("curve_plot"))
      p <- plotly::add_ribbons(p, data = g, x = ~log10_concentration,
                               ymin = ~ci_lower, ymax = ~ci_upper,
                               name = "95% band", line = list(width = 0),
                               opacity = 0.25, hoverinfo = "skip")
      p <- plotly::add_lines(p, data = g, x = ~log10_concentration,
                             y = ~predicted_response, name = "Fitted")

      # Samples on the curve: y interpolated from the grid at each sample's x,
      # one trace per censoring class (legend doubles as the key). A sample whose
      # response was beyond an asymptote has no finite estimate but a known side
      # (censor_class), so it is parked at that plot edge instead of dropped.
      # No customdata: samples are not maskable, so clicks on them are ignored.
      if (nrow(smp_df) && view != "posterior") {
        px <- smp_df$x
        px[!is.finite(px) & smp_df$cls %in% .SC_LOW_CLASSES]  <- xlo + 0.035 * (xhi - xlo)
        px[!is.finite(px) & smp_df$cls %in% .SC_HIGH_CLASSES] <- xhi - 0.01  * (xhi - xlo)
        sy <- tryCatch(stats::approx(g$log10_concentration, g$predicted_response,
                                     xout = px, rule = 2)$y,
                       error = function(e) rep(NA_real_, length(px)))
        keep <- is.finite(px) & is.finite(sy)
        grp  <- ifelse(is.na(smp_df$cls), "", smp_df$cls)
        for (k in unique(grp[keep])) {
          sel <- keep & grp == k
          st  <- .SC_CENSOR_STYLE[.SC_CENSOR_STYLE$class == k, , drop = FALSE]
          p <- plotly::add_markers(p, x = px[sel], y = sy[sel],
                 name = if (nrow(st)) paste("Sample:", st$label) else "Test sample",
                 marker = list(color = if (nrow(st)) st$color else "rgba(80,80,80,0.45)",
                               opacity = if (nrow(st)) 0.7 else 1, symbol = "circle", size = 5),
                 text = smp_df$hover[sel], hoverinfo = "text")
        }
      }

      # Prior-based estimates (Posterior / Both): marker at the median, bar for
      # the 95% interval, cross for values that rest mostly on the prior.
      if (!is.null(pdp))
        p <- pd_add_layers(p, pdp, pd_hover(smp, pdp), g, xlo, xhi)

      # Controls: hidden until clicked in the legend. Observed response (y) at the
      # back-calculated concentration (x), so a control beyond an asymptote sits off
      # the curve. Not maskable here (no customdata). Their x does not widen the
      # axis range, so showing/hiding the trace never moves the axes.
      ctl_pts <- tryCatch(.sc_control_points(fetch_calib_controls(pool, cid, meth)),
                          error = function(e) NULL)
      if (!is.null(ctl_pts) && nrow(ctl_pts)) {
        p <- plotly::add_markers(p, x = ctl_pts$x, y = ctl_pts$y, name = "Controls",
               visible = "legendonly",
               marker = list(color = "#B15928", symbol = "square", size = 7, opacity = 0.85,
                             line = list(color = "#ffffff", width = 0.5)),
               text = ctl_pts$hover, hoverinfo = "text")
      }

      # Standards: COLOUR = FDA 2018 verdict (frequentist-pinned, identical on both
      # method tabs); SHAPE = mask state (filled = in fit, hollow = masked). Staged
      # points get the ring overlay below. One trace per verdict -> colour legend;
      # symbol varies within a trace. customdata unchanged so click-masking is intact.
      # No frequentist fit -> fall back to the plain fit/masked scheme.
      #
      # masked/reason come from the LIVE xmap flags (fetch_live_mask_state), NOT
      # from sp$included/sp$mask_reason -- those are the calib_standards SNAPSHOT
      # from the last fit and go stale the instant a mask/unmask save defers its
      # recompute (delete_fits = FALSE). Using the live flags means a just-saved
      # mask shows as hollow (and unmask as filled) immediately, even while the
      # curve sits flagged stale awaiting recomputation.
      live <- tryCatch(fetch_live_mask_state(pool, cid),
                       error = function(e) list(std_masked_wells = character(0),
                                                 blk_masked_wells = character(0),
                                                 std_reason = character(0),
                                                 blk_reason = character(0)))
      if (!is.null(sp) && nrow(sp)) {
        sp$masked <- as.character(sp$well) %in% live$std_masked_wells
        live_std_reason <- unname(live$std_reason[as.character(sp$well)])
        sp$mask_reason  <- ifelse(!is.na(live_std_reason) & nzchar(live_std_reason),
                                  live_std_reason, sp$mask_reason)
        mask_note <- function(row_masked, reason, base) {
          if (!row_masked) return(base)
          if (!is.na(reason) && nzchar(reason)) paste0(base, " \u2014 MASKED: ", reason)
          else paste0(base, " \u2014 MASKED")
        }
        prog$set(message = "Classifying FDA 2018 (cross-plate)\u2026", value = 0.5)
        fc <- if (isTRUE(has_freq())) tryCatch(fda_class(), error = function(e) NULL) else NULL
        have_fda <- !is.null(fc) && nrow(fc$levels) > 0
        if (have_fda) {
          lv  <- fc$levels
          idx <- match(round(sp$log10_concentration, 4), round(num(lv$log10c), 4))
          sp$fda <- ifelse(is.na(idx), "NA", lv$flag[idx])
          cvv <- lv$cv[idx]; recv <- lv$recovery[idx]
          cvt  <- ifelse(is.na(cvv),  "n/a", sprintf("%.1f%%", cvv))
          rect <- ifelse(is.na(recv), "n/a", sprintf("%.0f%%", recv))
          base <- sprintf("standard | well %s | dil %s | FDA: %s | level CV %s | recovery %s",
                          sp$well, sp$dilution, FDA_LABEL[sp$fda], cvt, rect)
        } else {
          sp$fda <- "NA"
          base <- sprintf("standard | well %s | dil %s", sp$well, sp$dilution)
        }
        sp$hover <- vapply(seq_len(nrow(sp)),
          function(i) mask_note(sp$masked[i], sp$mask_reason[i], base[i]), character(1))

        # Automatically masked by the hook rule (exclusion_reason 'prozone' in the
        # fit's snapshot) and not masked by hand now: own trace and symbol.
        # They are not in the fit, but the live flags do not know about them,
        # so a click still stages them for a manual mask (harmless; the rule's
        # masks are undone by changing Hook handling and recomputing).
        sp$hook <- (as.character(sp$exclusion_reason) %in% "prozone") & !sp$masked
        if (any(sp$hook))
          sp$hover[sp$hook] <- paste0(sp$hover[sp$hook],
            " \u2014 MASKED AUTOMATICALLY: hook (prozone); set Hook handling to none and recompute to keep it")
        # Low-end outliers (i-spi-compute >= 1.6.0): flagged wells get a hover
        # sentence and a ring; wells the rule left out of the fit (exclusion
        # reason 'low_spike', not masked by hand) get their own trace like the hook.
        lw <- .sc_low_end_rows(sp, b$low_end)
        sp$lowflag <- lw$flagged
        sp$hover[lw$flagged] <- paste0(sp$hover[lw$flagged], lw$hover[lw$flagged])
        sp$lowm <- (as.character(sp$exclusion_reason) %in% "low_spike") & !sp$masked
        sp$hook <- sp$hook | sp$lowm   # kept off the verdict/fit traces below
        draw_std <- function(p, d, nm, col) {
          if (!nrow(d)) return(p)
          plotly::add_markers(p, x = d$log10_concentration, y = d$response_model, name = nm,
            marker = list(color = col, size = 9,
              symbol = ifelse(d$masked, "circle-open", "circle"),
              line = list(color = col, width = 1.5)),
            customdata = paste("std", d$well, d$dilution, sep = "|"),
            hovertext = d$hover, hoverinfo = "text")
        }
        if (have_fda) {
          for (fl in names(FDA_COLORS)) {
            d <- sp[sp$fda == fl & !sp$hook, , drop = FALSE]
            p <- draw_std(p, d, FDA_LABEL[[fl]], FDA_COLORS[[fl]])
          }
        } else {
          p <- draw_std(p, sp[!sp$masked & !sp$hook, , drop = FALSE], "Standard (fit)",    "#1F78B4")
          p <- draw_std(p, sp[ sp$masked, , drop = FALSE], "Standard (masked)", "#B2182B")
        }
        lo <- sp[sp$lowflag & !sp$lowm, , drop = FALSE]
        if (nrow(lo))
          p <- plotly::add_markers(p, x = lo$log10_concentration, y = lo$response_model,
                 name = SC_LOW_STYLE$flag_label,
                 marker = list(color = SC_LOW_STYLE$color, size = 16, symbol = SC_LOW_STYLE$symbol,
                               line = list(color = SC_LOW_STYLE$color, width = 1.5)),
                 customdata = paste("std", lo$well, lo$dilution, sep = "|"),
                 hovertext = lo$hover, hoverinfo = "text")
        lm <- sp[sp$lowm, , drop = FALSE]
        if (nrow(lm))
          p <- plotly::add_markers(p, x = lm$log10_concentration, y = lm$response_model,
                 name = SC_LOW_STYLE$mask_label,
                 marker = list(color = SC_LOW_STYLE$color, size = 10, symbol = SC_LOW_STYLE$symbol,
                               line = list(color = SC_LOW_STYLE$color, width = 1.5)),
                 customdata = paste("std", lm$well, lm$dilution, sep = "|"),
                 hovertext = lm$hover, hoverinfo = "text")
        hk <- sp[sp$hook & !sp$lowm, , drop = FALSE]
        if (nrow(hk))
          p <- plotly::add_markers(p, x = hk$log10_concentration, y = hk$response_model,
                 name = SC_HOOK_STYLE$label,
                 marker = list(color = SC_HOOK_STYLE$color, size = 10, symbol = SC_HOOK_STYLE$symbol,
                               line = list(color = SC_HOOK_STYLE$color, width = 1.5)),
                 customdata = paste("std", hk$well, hk$dilution, sep = "|"),
                 hovertext = hk$hover, hoverinfo = "text")
      }

      # Individual blanks parked at the left gutter, own color; masked = lighter.
      # Split on the LIVE xmap_buffer flag (see `live` above), not bl$included --
      # same staleness reasoning as the standards block.
      bl <- tryCatch(fetch_calib_blanks(pool, cid, meth), error = function(e) NULL)
      if (!is.null(bl) && nrow(bl)) {
        bl$response_model <- num(bl$response_model)
        bl <- bl[is.finite(bl$response_model), , drop = FALSE]
        bl$x <- blank_x
        bl$masked <- as.character(bl$well) %in% live$blk_masked_wells
        live_blk_reason <- unname(live$blk_reason[as.character(bl$well)])
        bl$mask_reason   <- ifelse(!is.na(live_blk_reason) & nzchar(live_blk_reason),
                                   live_blk_reason, bl$mask_reason)
        binc <- bl[!bl$masked, , drop = FALSE]
        bexc <- bl[ bl$masked, , drop = FALSE]
        if (nrow(binc))
          p <- plotly::add_markers(p, data = binc, x = ~x, y = ~response_model,
                 name = "Blank", marker = list(color = "#6A3D9A", symbol = "diamond", size = 8),
                 customdata = ~paste("blk", well, "", sep = "|"),
                 hovertext = ~sprintf("blank | well %s", well), hoverinfo = "text")
        if (nrow(bexc))
          p <- plotly::add_markers(p, data = bexc, x = ~x, y = ~response_model,
                 name = "Blank (masked)", marker = list(color = "#CAB2D6", symbol = "diamond-open", size = 9),
                 customdata = ~paste("blk", well, "", sep = "|"),
                 hovertext = ~sprintf("blank MASKED | well %s%s", well,
                     ifelse(is.na(mask_reason) | mask_reason == "", "", paste0(" \u2014 ", mask_reason))),
                 hoverinfo = "text")
      }

      # -- reference overlays as TOGGLEABLE TRACES (not layout shapes), so each
      #    appears in the plotly legend and the user can turn it on/off. All are
      #    strictly finite-guarded. d = b$diagnostics row.
      d <- b$diagnostics
      dv <- function(col) { if (!is.null(d) && nrow(d) && col %in% names(d)) {
                              v <- suppressWarnings(as.numeric(d[[col]][1]))
                              if (is.finite(v)) v else NA_real_ } else NA_real_ }
      # y-extent for vertical lines / x-extent for horizontals (data-space).
      yext <- range(c(num(g$predicted_response),
                      if (!is.null(sp)) sp$response_model), na.rm = TRUE)
      add_vline <- function(p, x, nm, col, dash, grp)
        plotly::add_lines(p, x = c(x, x), y = yext, name = nm, legendgroup = grp,
          line = list(color = col, dash = dash, width = 1.2), hoverinfo = "name")
      add_hline <- function(p, y, nm, col, dash, grp)
        plotly::add_lines(p, x = c(xlo, xhi), y = c(y, y), name = nm, legendgroup = grp,
          line = list(color = col, dash = dash, width = 1.2), hoverinfo = "name")

      # LLOQ / ULOQ -- concentration limits (VERTICAL, red dotted).
      if (!is.na(dv("lloq_log10"))) p <- add_vline(p, dv("lloq_log10"), "LLOQ", "#B2182B", "dot", "loq")
      if (!is.na(dv("uloq_log10"))) p <- add_vline(p, dv("uloq_log10"), "ULOQ", "#B2182B", "dot", "loq")
      # Shape-based LOQ (second-derivative flatness limits from curveRcore).
      # Distinct hue + dash, own legend group so it toggles independently of the
      # precision LOQ. Columns: shape_{l,u}loq_log10 (x-axis == log10 conc).
      if (!is.na(dv("shape_lloq_log10"))) p <- add_vline(p, dv("shape_lloq_log10"), "Shape LLOQ", "#E7298A", "longdash", "shape_loq")
      if (!is.na(dv("shape_uloq_log10"))) p <- add_vline(p, dv("shape_uloq_log10"), "Shape ULOQ", "#E7298A", "longdash", "shape_loq")
      # LOD lower/upper -- RESPONSE limits (HORIZONTAL, teal dash).
      if (!is.na(dv("lower_lod_response"))) p <- add_hline(p, dv("lower_lod_response"), "LOD lower", "#1B9E77", "dash", "lod")
      if (!is.na(dv("upper_lod_response"))) p <- add_hline(p, dv("upper_lod_response"), "LOD upper", "#1B9E77", "dash", "lod")
      # RDL lower/upper -- concentration (VERTICAL) + corresponding response read
      # off the fitted curve (HORIZONTAL), orange dash-dot, one legend group.
      rdl_proj <- function(xv) if (is.na(xv)) NA_real_ else
        tryCatch(stats::approx(g$log10_concentration, g$predicted_response, xout = xv, rule = 2)$y,
                 error = function(e) NA_real_)
      for (lohi in c("lower", "upper")) {
        xv <- dv(paste0("rdl_", lohi, "_log10"))
        if (!is.na(xv)) {
          p <- add_vline(p, xv, sprintf("RDL %s", lohi), "#D95F02", "dashdot", "rdl")
          yv <- rdl_proj(xv)
          if (is.finite(yv)) p <- add_hline(p, yv, sprintf("RDL %s (resp)", lohi), "#D95F02", "dashdot", "rdl")
        }
      }

      # Inflection -- toggleable marker. NOTE: inflect_x/inflect_y scale vs the
      # log10_concentration axis is still being confirmed; only plot it when it
      # actually falls within the visible window so a mis-scaled value can't sit
      # off-canvas or distort. (Placement to be verified against curveRcore.)
      ix <- dv("inflect_x"); iy <- dv("inflect_y")
      if (!is.na(ix) && !is.na(iy) && ix >= xlo && ix <= xhi)
        p <- plotly::add_markers(p, x = ix, y = iy, name = "Inflection",
               marker = list(color = "#000000", symbol = "star", size = 12,
                             line = list(color = "#FFFFFF", width = 1)),
               hovertext = sprintf("inflection | x=%.3g y=%.3g", ix, iy), hoverinfo = "text")

      # Y-axis: response_model is log-positioned when y_is_log. Relabel ticks to
      # NATURAL units at each decade + its rounded log-midpoint (1, 3, 10, 30, ...).
      yaxis <- list(title = resp, zeroline = FALSE)
      if (isTRUE(y_is_log)) {
        yvals <- num(if (!is.null(sp)) sp$response_model else NULL)
        yvals <- c(yvals, num(g$predicted_response))
        yvals <- yvals[is.finite(yvals)]
        if (length(yvals)) {
          d0 <- floor(min(yvals)); d1 <- ceiling(max(yvals))
          decs_y <- seq(d0, d1)
          mids_y <- decs_y + 0.5                      # log10(sqrt(10)) ~ 0.5 -> "3"
          ytv <- sort(c(decs_y, mids_y))
          ytv <- ytv[ytv >= d0 & ytv <= d1]
          ynat <- function(v) {
            n <- .sc_y_natural(v, y_off, y_bv)
            if (y_off != 0 || y_bv != 0) return(formatC(signif(n, 2), format = "g", digits = 2))
            if (n >= 1e5 || n < 1e-2) formatC(n, format = "g", digits = 1)
            else formatC(signif(n, 1), format = "fg", big.mark = ",", drop0trailing = TRUE)
          }
          yaxis <- list(title = resp, zeroline = FALSE, tickmode = "array",
                        tickvals = as.list(ytv),
                        ticktext = as.list(vapply(ytv, ynat, character(1))))
        }
      }

      # Staged-point highlight (user-controlled): outline the snapshot captured
      # at the last "Highlight selected" press. Depends on highlight_tick so it
      # only re-renders on demand, not on every click.
      highlight_tick()
      hs <- shiny::isolate(highlight_set())
      if (length(hs)) {
        hx <- c(); hy <- c()
        if (!is.null(sp) && nrow(sp)) {
          key_s <- paste("std", sp$well, sp$dilution, sep = "|")
          m <- key_s %in% hs
          if (any(m)) { hx <- c(hx, sp$log10_concentration[m]); hy <- c(hy, sp$response_model[m]) }
        }
        if (exists("bl") && !is.null(bl) && nrow(bl)) {
          key_b <- paste("blk", bl$well, "", sep = "|")
          m <- key_b %in% hs
          if (any(m)) { hx <- c(hx, bl$x[m]); hy <- c(hy, bl$response_model[m]) }
        }
        ok <- is.finite(hx) & is.finite(hy)
        if (any(ok))
          p <- plotly::add_markers(p, x = hx[ok], y = hy[ok], name = "Staged to mask",
                 marker = list(color = "rgba(0,0,0,0)", size = 16,
                               line = list(color = "#E31A1C", width = 3)),
                 hoverinfo = "skip")
      }

      # Unmask-staged highlight: same snapshot mechanism (shared highlight_tick),
      # a GREEN ring to signal "coming back into the fit" vs the red mask ring.
      uhs <- shiny::isolate(unhighlight_set())
      if (length(uhs)) {
        hx <- c(); hy <- c()
        if (!is.null(sp) && nrow(sp)) {
          key_s <- paste("std", sp$well, sp$dilution, sep = "|")
          m <- key_s %in% uhs
          if (any(m)) { hx <- c(hx, sp$log10_concentration[m]); hy <- c(hy, sp$response_model[m]) }
        }
        if (exists("bl") && !is.null(bl) && nrow(bl)) {
          key_b <- paste("blk", bl$well, "", sep = "|")
          m <- key_b %in% uhs
          if (any(m)) { hx <- c(hx, bl$x[m]); hy <- c(hy, bl$response_model[m]) }
        }
        ok <- is.finite(hx) & is.finite(hy)
        if (any(ok))
          p <- plotly::add_markers(p, x = hx[ok], y = hy[ok], name = "Staged to unmask",
                 marker = list(color = "rgba(0,0,0,0)", size = 16,
                               line = list(color = "#33A02C", width = 3)),
                 hoverinfo = "skip")
      }

      p <- plotly::layout(p,
        xaxis = list(title = "Concentration", zeroline = FALSE,
                     range = c(xlo, xhi), tickmode = "array",
                     tickvals = as.list(decs), ticktext = as.list(ticktext)),
        yaxis = yaxis,
        legend = list(orientation = "v", x = 1.02, y = 1, xanchor = "left"),
        margin = list(r = 10))
      if (!is.null(pdp)) {
        if (any(.pd_num(smp, "prior_sd") >= PD_FLAT_SD & .pd_chr(smp, "post_status") %in% "ok", na.rm = TRUE))
          p <- plotly::layout(p, title = list(text = PD_FLAT_PRIOR_SUBTITLE, x = 0, xanchor = "left",
                                              font = list(size = 11, color = "#B15928")))
        p <- pd_compose(p, pd_rail(pdp, pd_hover(smp, pdp), xlo, xhi, lq), xlo, xhi, decs, ticktext)
      }
      # Register click events (source id scoped to this module) for masking.
      # doubleClick = FALSE: we own the double-click gesture (unmask) below, so
      # stop plotly's default double-click axis-reset from firing with it.
      p <- plotly::config(p, doubleClick = FALSE)
      p <- plotly::event_register(p, "plotly_click")
      click_ready(TRUE)   # the observer below may now read clicks (mask_click_data)
      # Double-click a MASKED point to stage it for UNMASKING. plotly emits no
      # per-point double-click event (plotly_doubleclick carries no point), so we
      # detect it ourselves: pair two plotly_click events on the SAME point within
      # 500 ms and push that point's customdata to a Shiny input. Single clicks
      # still drive mask-staging via event_data() above; the mask observer ignores
      # already-masked points so the two gestures don't collide.
      htmlwidgets::onRender(p, "
        function(el, x, inputId) {
          var lastKey = null, lastT = 0;
          el.on('plotly_click', function(d) {
            if (!d || !d.points || !d.points.length) return;
            var cd = d.points[0].customdata;
            if (cd === undefined || cd === null) return;
            var now = Date.now();
            if (cd === lastKey && (now - lastT) < 500) {
              Shiny.setInputValue(inputId, {key: cd, nonce: now}, {priority: 'event'});
              lastKey = null; lastT = 0;
            } else { lastKey = cd; lastT = now; }
          });
        }", data = session$ns("pt_dblclick"))
    })

    # =====================================================================
    # MASKING -- step 1: read-only point selection (no DB writes yet).
    # Clicks accumulate a staged set of points (by their customdata identity:
    # "std|well|dilution" or "blk|well|"). Shown as a list with a Clear button.
    # =====================================================================
    staged <- shiny::reactiveVal(character(0))  # customdata keys, staged to mask
    unstaged <- shiny::reactiveVal(character(0)) # customdata keys, staged to UNMASK
    # Highlight is USER-CONTROLLED: the plot only draws staged outlines for the
    # snapshot captured at the last "Highlight selected" press -- so ordinary
    # clicks stage silently (no re-render) and the user pays the re-render only
    # when they ask. highlight_set is that snapshot; highlight_tick forces the
    # plot to re-read it on demand. unhighlight_set is the parallel snapshot for
    # unmask staging; both share the one tick (one re-render redraws both rings).
    highlight_set   <- shiny::reactiveVal(character(0))
    unhighlight_set <- shiny::reactiveVal(character(0))
    highlight_tick  <- shiny::reactiveVal(0)

    # The customdata keys of the points that are CURRENTLY masked on this curve+
    # method, from the LIVE xmap flags (fetch_live_mask_state) -- NOT from
    # calib_standards/calib_blanks.included, which is the last-fit SNAPSHOT and
    # goes stale the moment a mask/unmask save defers its recompute (see
    # fetch_live_mask_state's doc). sp/bl here only supply the well<->dilution
    # pairs already on the plot (for the customdata key shape); which of them
    # are masked is decided live. Drives the click routing below: a masked
    # point is unmasked (double-click), not masked (single-click). Refreshes
    # with calib_dirty so it tracks the plot after any mask/unmask save.
    masked_keys <- shiny::reactive({
      calib_dirty()
      cid <- curve_id(); meth <- method()
      if (!shiny::isTruthy(cid) || !shiny::isTruthy(meth)) return(character(0))
      keys <- character(0)
      live <- tryCatch(fetch_live_mask_state(pool, cid),
                       error = function(e) list(std_masked_wells = character(0),
                                                 blk_masked_wells = character(0)))
      sp <- tryCatch(fetch_calib_standards(pool, cid, meth), error = function(e) NULL)
      if (!is.null(sp) && nrow(sp)) {
        m <- as.character(sp$well) %in% live$std_masked_wells
        if (any(m)) keys <- c(keys, paste("std", sp$well[m], sp$dilution[m], sep = "|"))
      }
      bl <- tryCatch(fetch_calib_blanks(pool, cid, meth), error = function(e) NULL)
      if (!is.null(bl) && nrow(bl)) {
        m <- as.character(bl$well) %in% live$blk_masked_wells
        if (any(m)) keys <- c(keys, paste("blk", bl$well[m], "", sep = "|"))
      }
      unique(keys)
    })

    # A single click toggles an INCLUDED point in/out of the mask-staged set.
    # Masked points are ignored here -- they are unmasked via double-click (the
    # onRender shim -> input$pt_dblclick) so the two gestures never fight over the
    # same point. Only real data points carry customdata; lines/legend give NULL.
    shiny::observeEvent(mask_click_data(session$ns("curve_plot"), click_ready), {
      # The click event is registered ONCE on the plot object in the render
      # (plotly::event_register(p, ...) above); it must NOT be re-registered here.
      # Just read the payload, and never let a malformed click be fatal: guard the
      # read, require a customdata identity, and take the first if several arrive.
      ev <- tryCatch(
        mask_click_data(session$ns("curve_plot"), click_ready),
        error = function(e) { message("sc_view: plotly_click read failed: ", conditionMessage(e)); NULL })
      cd <- if (is.data.frame(ev) && "customdata" %in% names(ev)) ev$customdata else NULL
      cd <- as.character(cd); cd <- cd[!is.na(cd) & nzchar(cd)]
      if (!length(cd)) return()
      cd <- cd[[1]]
      if (cd %in% masked_keys()) return()   # masked -> unmasked via double-click
      cur_set <- staged()
      staged(if (cd %in% cur_set) setdiff(cur_set, cd) else c(cur_set, cd))
    }, ignoreInit = TRUE)

    # A DOUBLE click toggles a MASKED point in/out of the unmask-staged set. The
    # onRender shim fires input$pt_dblclick = list(key, nonce) only on a genuine
    # double-click on a point; we still verify the point is currently masked
    # (double-clicking an included point does nothing to unmask).
    shiny::observeEvent(input$pt_dblclick, {
      ev <- input$pt_dblclick
      cd <- if (is.list(ev)) ev$key else ev
      cd <- as.character(cd); cd <- cd[!is.na(cd) & nzchar(cd)]
      if (!length(cd)) return()
      cd <- cd[[1]]
      if (!(cd %in% masked_keys())) return()  # only masked points can be unmasked
      cur_set <- unstaged()
      unstaged(if (cd %in% cur_set) setdiff(cur_set, cd) else c(cur_set, cd))
    }, ignoreInit = TRUE)

    # Clear helpers. bump() forces ONE plot re-render so rings appear/disappear.
    # clear_mask/clear_unmask clear one side; reset_stage clears BOTH (used when
    # the viewed curve/method changes -- a staged set only makes sense for the
    # curve it was selected on).
    bump <- function() highlight_tick(highlight_tick() + 1)
    clear_mask   <- function() { staged(character(0));   highlight_set(character(0));   bump() }
    clear_unmask <- function() { unstaged(character(0)); unhighlight_set(character(0)); bump() }
    reset_stage  <- function() {
      staged(character(0)); highlight_set(character(0))
      unstaged(character(0)); unhighlight_set(character(0))
      bump()
    }
    shiny::observeEvent(list(curve_id(), method()), reset_stage(), ignoreInit = TRUE)
    shiny::observeEvent(input$mask_clear,   clear_mask(),   ignoreInit = TRUE)
    shiny::observeEvent(input$unmask_clear, clear_unmask(), ignoreInit = TRUE)

    # "Highlight selected": snapshot the current staging and force ONE re-render.
    shiny::observeEvent(input$mask_highlight, {
      highlight_set(staged())
      highlight_tick(highlight_tick() + 1)
    })
    shiny::observeEvent(input$unmask_highlight, {
      unhighlight_set(unstaged())
      highlight_tick(highlight_tick() + 1)
    })

    # Human-readable staged list + Highlight (snapshot) + Clear + Save controls.
    output$mask_selection <- shiny::renderUI({
      sel <- staged()
      if (!length(sel)) {
        # If unmask staging is active, its own panel is showing -- don't repeat
        # the help here. Otherwise show the combined mask/unmask instructions.
        if (length(unstaged())) return(NULL)
        return(shiny::helpText(
          "Click an included point to stage it for masking (click it again to unstage). ",
          "Double-click a masked (hollow) point to stage it for unmasking."))
      }
      pretty <- vapply(sel, function(k) {
        parts <- strsplit(k, "|", fixed = TRUE)[[1]]
        typ <- if (identical(parts[1], "blk")) "blank" else "standard"
        w   <- if (length(parts) > 1) parts[2] else "?"
        d   <- if (length(parts) > 2 && nzchar(parts[3])) sprintf(" | dil %s", parts[3]) else ""
        sprintf("%s: well %s%s", typ, w, d)
      }, character(1))
      # Is the on-plot highlight snapshot current with the staged set?
      hs <- highlight_set()
      hint <- if (!length(hs)) {
        "Not highlighted on plot yet \u2014 press \u201cHighlight selected\u201d to ring them."
      } else if (!setequal(hs, sel)) {
        sprintf("Plot shows an OLDER highlight (%d point(s)); selection changed \u2014 press \u201cHighlight selected\u201d to refresh.",
                length(hs))
      } else {
        "Plot highlight is current."
      }
      shiny::tagList(
        shiny::tags$strong(sprintf("%d point(s) staged to mask:", length(sel))),
        shiny::tags$ul(lapply(pretty, shiny::tags$li)),
        shiny::tags$div(style = "color:#787878;font-size:11px;margin-bottom:6px;", hint),
        shiny::div(
          shiny::actionButton(session$ns("mask_highlight"), "Highlight selected",
                              class = "btn-default btn-sm"),
          shiny::actionButton(session$ns("mask_clear"), "Clear selection",
                              class = "btn-default btn-sm"),
          shiny::span(style = "float:right;",
            shiny::actionButton(session$ns("mask_save"), "Save / Apply mask",
                                class = "btn-warning btn-sm"))
        )
      )
    })


    # -- MASKING step 2: reason prompt + DRY-RUN preview (still no writes) ----
    parse_key <- function(k) strsplit(k, "|", fixed = TRUE)[[1]]

    # Scope selector shared by the mask and unmask modals. "antigen" = the viewed
    # feature/antigen only (original behavior); "plate" = the same well across
    # every feature/antigen on this plate (project/study/experiment, plateid+
    # plate, nominal_sample_dilution, source, wavelength all held fixed). Rebuilt
    # fresh with each modal, so it always defaults back to the safe "antigen".
    scope_input <- function(id) {
      shiny::radioButtons(session$ns(id), "Apply to:",
        choices = c(
          "This feature/antigen only" = "antigen",
          "All features/antigens in this well (whole plate)" = "plate"),
        selected = "antigen")
    }

    # Deferred-recalc control shared by the mask and unmask modals. Unchecked
    # (default) = original behavior: the affected group's calib_* fits are
    # deleted immediately on save. Checked = batch mode: the existing fits are
    # KEPT (still viewable) but flagged stale, so several plates' worth of
    # masking edits can be staged before paying for one recompute; the Explore
    # fits view marks any stale curve with a red border + label until then.
    keep_fits_input <- function(id) {
      shiny::tags$div(style = "margin-top:6px;",
        shiny::checkboxInput(session$ns(id),
          "Keep existing fits and mark them out of date instead of deleting now",
          value = FALSE),
        shiny::tags$div(style = "font-size:11px;color:#787878;",
          "Use this when staging masking changes across more than one plate. ",
          "Existing frequentist/Bayesian fits stay visible (marked stale) until ",
          "you submit a fit job on the Compute-fits tab; that recompute clears ",
          "the flag. Leave unchecked to delete the affected fits right away, as before."))
    }

    shiny::observeEvent(input$mask_save, {
      if (!length(staged())) return()
      shiny::showModal(shiny::modalDialog(
        title = "Apply mask",
        shiny::textAreaInput(session$ns("mask_reason_txt"),
          "Reason (required) \u2014 applies to all points in this save",
          placeholder = "e.g. plate-edge contamination; implausible replicate", rows = 2),
        scope_input("mask_scope"),
        keep_fits_input("mask_keep_fits"),
        shiny::uiOutput(session$ns("mask_dryrun")),
        shiny::uiOutput(session$ns("mask_diag")),
        footer = shiny::tagList(
          shiny::modalButton("Cancel"),
          shiny::actionButton(session$ns("mask_apply"), "Apply mask",
                              class = "btn-danger")),
        easyClose = FALSE, size = "l"))
    })

    # Shared, scope-aware DRY-RUN plan builder for BOTH mask and unmask. Pure
    # (read-only): resolve staged wells -> xmap ids at the requested scope, then
    # compute the calib_* delete blast radius. In "antigen" scope the standard
    # side stays within the viewed curve's multiplate group (original behavior);
    # in "plate" scope every analyte's group the masked wells feed is included
    # (curve_ids_for_standards / curve_ids_for_blanks fan-outs). The viewed
    # group is always a floor. `scope` flows straight into the resolvers.
    build_change_plan <- function(sel, cid, scope = "antigen") {
      if (!length(sel) || !shiny::isTruthy(cid)) return(NULL)
      scope <- if (identical(scope, "plate")) "plate" else "antigen"
      keys <- lapply(sel, parse_key)
      is_blk <- vapply(keys, function(p) identical(p[1], "blk"), logical(1))
      std_w <- vapply(keys[!is_blk], function(p) p[2], character(1))
      std_d <- vapply(keys[!is_blk], function(p) if (length(p) > 2) p[3] else "", character(1))
      blk_w <- vapply(keys[is_blk],  function(p) p[2], character(1))
      std_ids <- tryCatch(resolve_std_mask_ids(pool, cid, std_w, std_d, scope = scope),
                          error = function(e) integer(0))
      blk_ids <- tryCatch(resolve_blk_mask_ids(pool, cid, blk_w, scope = scope),
                          error = function(e) integer(0))
      grp <- tryCatch(curve_group_members(pool, cid), error = function(e) integer(0))  # floor
      # Plate scope: standards now span analytes, so every group each masked
      # standard row feeds is invalidated (antigen scope keeps the viewed group).
      if (identical(scope, "plate") && length(std_ids))
        grp <- c(grp, tryCatch(curve_ids_for_standards(pool, std_ids), error = function(e) integer(0)))
      # A masked blank invalidates EVERY group it feeds (source-less fan-out) in
      # BOTH scopes; plate scope also fanned it across analytes via the resolver.
      if (length(blk_ids))
        grp <- c(grp, tryCatch(curve_ids_for_blanks(pool, blk_ids), error = function(e) integer(0)))
      grp <- sort(unique(grp))
      counts <- tryCatch(calib_group_rowcounts(pool, grp), error = function(e) integer(0))
      list(std_ids = std_ids, blk_ids = blk_ids, grp = grp, counts = counts,
           n_std = length(std_w), n_blk = length(blk_w), scope = scope)
    }

    mask_plan <- shiny::reactive({
      build_change_plan(staged(), curve_id(), input$mask_scope %||% "antigen")
    })

    output$mask_dryrun <- shiny::renderUI({
      pl <- mask_plan(); if (is.null(pl)) return(NULL)
      total_del <- sum(pl$counts)
      keep <- isTRUE(input$mask_keep_fits)
      scope_banner <- if (identical(pl$scope, "plate"))
        shiny::tags$div(style = "color:#8a6d3b;background:#fcf8e3;border:1px solid #faebcc;padding:4px 6px;font-size:12px;",
          "Whole-plate scope: this masks the staged well(s) for EVERY feature/antigen on this plate ",
          "(same project/study/experiment, plateid, nominal dilution, source, wavelength), not just the viewed one.")
      else NULL
      fit_action_li <- if (keep)
        shiny::tags$li(sprintf(
          "KEEP the existing calib_* fits for %d affected curve%s (all groups touched, incl. every group a masked blank feeds: %d row(s)) and mark %s stale, pending recalculation",
          length(pl$grp), if (length(pl$grp) == 1) "" else "s", total_del,
          if (length(pl$grp) == 1) "it" else "them"))
      else
        shiny::tags$li(sprintf(
          "DELETE all calib_* fits for %d affected curve%s (all groups touched, incl. every group a masked blank feeds): %d row(s) total",
          length(pl$grp), if (length(pl$grp) == 1) "" else "s", total_del))
      shiny::tagList(
        shiny::tags$hr(),
        scope_banner,
        shiny::tags$strong("This will:"),
        shiny::tags$ul(
          shiny::tags$li(sprintf("set masked = true on %d standard row(s) [xmap_standard_id: %s]",
            length(pl$std_ids), paste(pl$std_ids, collapse = ", "))),
          shiny::tags$li(sprintf("set masked = true on %d blank row(s) [xmap_buffer_id: %s]",
            length(pl$blk_ids), paste(pl$blk_ids, collapse = ", "))),
          fit_action_li),
        if (length(pl$counts))
          shiny::tags$div(style = "font-size:11px;color:#787878;",
            paste(sprintf("%s: %d", names(pl$counts), as.integer(pl$counts)), collapse = "  \u00b7  ")),
        if ((length(pl$std_ids) + length(pl$blk_ids)) != (pl$n_std + pl$n_blk))
          shiny::tags$div(style = "color:#B2182B;",
            "\u26a0 Some staged points did not resolve to a unique row \u2014 review before applying."),
        shiny::tags$div(style = "margin-top:6px;color:#555;",
          if (keep)
            shiny::tags$em("The plot will keep showing the ", shiny::tags$b("existing"), " fit, ",
                           "ringed in red and labelled ", shiny::tags$b("out of date"),
                           ", until you submit a fit job (any scope covering this curve) on the Compute-fits tab.")
          else
            shiny::tags$em("After applying, this curve's fit is removed and its group shows ",
                           shiny::tags$b("needs calculation"),
                           ". Recompute on the Compute-fits tab to get a revised fit.")))
    })

    # Read-only diagnostic panel: shows exactly what the resolvers see, so a
    # "Nothing resolved to mask." can be understood at a glance. Compares the raw
    # NK-join wells (from xmap_*) against the staged wells and the calib_standards
    # wells the plot was built from. Remove once masking is confirmed stable.
    output$mask_diag <- shiny::renderUI({
      sel <- staged(); cid <- tryCatch(curve_id(), error = function(e) NULL)
      if (!length(sel) || is.null(cid)) return(NULL)
      keys <- lapply(sel, parse_key)
      is_blk <- vapply(keys, function(p) identical(p[1], "blk"), logical(1))
      std_w <- vapply(keys[!is_blk], function(p) p[2], character(1))
      blk_w <- vapply(keys[is_blk],  function(p) p[2], character(1))
      d <- tryCatch(diagnose_mask_resolution(pool, cid, std_w, blk_w,
                                             scope = input$mask_scope %||% "antigen"),
                    error = function(e) list(error = conditionMessage(e)))
      fmt <- function(v) if (!length(v)) "(none)" else paste(v, collapse = ", ")
      lines <- if (!is.null(d$error)) paste("diagnostic error:", d$error) else c(
        sprintf("curve_id staged ............ %s", d$curve_id),
        sprintf("curve_id in curve_lookup ... %s", if (isTRUE(d$curve_in_lookup)) "yes" else "NO"),
        "",
        sprintf("STANDARDS staged wells ..... %s", fmt(d$staged_std_wells)),
        sprintf("  xmap NK-join rows ........ %d", d$std_join_rows),
        sprintf("  xmap join wells .......... %s", fmt(d$std_join_wells)),
        sprintf("  calib_standards wells .... %s", fmt(d$calib_std_wells)),
        sprintf("  -> matched (will mask) ... %s", fmt(d$std_matched)),
        "",
        sprintf("BLANKS staged wells ........ %s", fmt(d$staged_blk_wells)),
        sprintf("  xmap NK-join rows ........ %d", d$blk_join_rows),
        sprintf("  xmap join wells .......... %s", fmt(d$blk_join_wells)),
        sprintf("  -> matched (will mask) ... %s", fmt(d$blk_matched)))
      shiny::tagList(
        shiny::tags$hr(),
        shiny::tags$strong("Mask resolution diagnostic"),
        shiny::tags$pre(
          style = "font-size:11px;background:#f6f6f6;padding:6px;border:1px solid #ddd;white-space:pre-wrap;",
          paste(lines, collapse = "\n")))
    })

    # -- MASKING step 3: APPLY (the one destructive step) ------------------
    shiny::observeEvent(input$mask_apply, {
      reason <- trimws(input$mask_reason_txt %||% "")
      if (!nzchar(reason)) {
        shiny::showNotification("A reason is required to apply a mask.",
                                type = "error", duration = NULL)
        return()
      }
      pl <- mask_plan()
      if (is.null(pl) || (!length(pl$std_ids) && !length(pl$blk_ids))) {
        shiny::showNotification("Nothing resolved to mask.", type = "error", duration = NULL); return()
      }
      keep <- isTRUE(input$mask_keep_fits)
      res <- tryCatch(
        apply_mask(pool, std_ids = pl$std_ids, blk_ids = pl$blk_ids,
                   group_curve_ids = pl$grp, reason = reason, set_masked = TRUE,
                   delete_fits = !keep),
        error = function(e) { shiny::showNotification(conditionMessage(e),
                                type = "error", duration = NULL); NULL })
      if (is.null(res)) return()
      shiny::removeModal()
      clear_mask()                     # clear mask staging + red rings
      calib_dirty(calib_dirty() + 1)   # plot/status re-reads (needs-calc, or stale banner)
      msg <- if (keep)
        sprintf("Masked %d point(s)%s; kept existing fits and flagged %d curve(s) out of date. Submit a fit job on the Compute-fits tab when you're done batching masking edits.",
                res$masked_std + res$masked_blk,
                if (identical(pl$scope, "plate")) " across all features/antigens in the well" else "",
                res$group_n)
      else
        sprintf("Masked %d point(s)%s; deleted fits for %d curve(s). Recompute on the Compute-fits tab to get a revised fit.",
                res$masked_std + res$masked_blk,
                if (identical(pl$scope, "plate")) " across all features/antigens in the well" else "",
                res$group_n)
      shiny::showNotification(msg, type = "message", duration = 10)
    })

    # =====================================================================
    # UNMASKING -- the inverse flow. Double-click stages masked points (above);
    # this section renders the staged list + Highlight/Clear/Save, previews the
    # change (DRY-RUN), and applies it. Mirrors the mask flow deliberately; the
    # resolvers and group/rowcount helpers are shared (they key on well and are
    # mask-state-agnostic). Unmasking needs no reason and CLEARS mask_reason.
    # =====================================================================
    output$unmask_selection <- shiny::renderUI({
      sel <- unstaged()
      if (!length(sel)) return(NULL)
      pretty <- vapply(sel, function(k) {
        parts <- strsplit(k, "|", fixed = TRUE)[[1]]
        typ <- if (identical(parts[1], "blk")) "blank" else "standard"
        w   <- if (length(parts) > 1) parts[2] else "?"
        d   <- if (length(parts) > 2 && nzchar(parts[3])) sprintf(" | dil %s", parts[3]) else ""
        sprintf("%s: well %s%s", typ, w, d)
      }, character(1))
      uhs <- unhighlight_set()
      hint <- if (!length(uhs)) {
        "Not highlighted on plot yet \u2014 press \u201cHighlight selected\u201d to ring them."
      } else if (!setequal(uhs, sel)) {
        sprintf("Plot shows an OLDER highlight (%d point(s)); selection changed \u2014 press \u201cHighlight selected\u201d to refresh.",
                length(uhs))
      } else {
        "Plot highlight is current."
      }
      shiny::tagList(
        shiny::tags$strong(sprintf("%d point(s) staged to unmask:", length(sel))),
        shiny::tags$ul(lapply(pretty, shiny::tags$li)),
        shiny::tags$div(style = "color:#787878;font-size:11px;margin-bottom:6px;", hint),
        shiny::div(
          shiny::actionButton(session$ns("unmask_highlight"), "Highlight selected",
                              class = "btn-default btn-sm"),
          shiny::actionButton(session$ns("unmask_clear"), "Clear selection",
                              class = "btn-default btn-sm"),
          shiny::span(style = "float:right;",
            shiny::actionButton(session$ns("unmask_save"), "Save / Restore points",
                                class = "btn-success btn-sm")))
      )
    })

    # DRY-RUN plan for unmasking. Uses the SAME scope-aware builder as masking
    # (build_change_plan); only the staged set and the write direction differ.
    unmask_plan <- shiny::reactive({
      build_change_plan(unstaged(), curve_id(), input$unmask_scope %||% "antigen")
    })

    output$unmask_dryrun <- shiny::renderUI({
      pl <- unmask_plan(); if (is.null(pl)) return(NULL)
      total_del <- sum(pl$counts)
      keep <- isTRUE(input$unmask_keep_fits)
      scope_banner <- if (identical(pl$scope, "plate"))
        shiny::tags$div(style = "color:#8a6d3b;background:#fcf8e3;border:1px solid #faebcc;padding:4px 6px;font-size:12px;",
          "Whole-plate scope: this unmasks the staged well(s) for EVERY feature/antigen on this plate ",
          "(same project/study/experiment, plateid, nominal dilution, source, wavelength), not just the viewed one.")
      else NULL
      fit_action_li <- if (keep)
        shiny::tags$li(sprintf(
          "KEEP the existing calib_* fits for %d affected curve%s (all groups touched, incl. every group an unmasked blank feeds: %d row(s)) and mark %s stale, pending recalculation",
          length(pl$grp), if (length(pl$grp) == 1) "" else "s", total_del,
          if (length(pl$grp) == 1) "it" else "them"))
      else
        shiny::tags$li(sprintf(
          "DELETE all calib_* fits for %d affected curve%s (all groups touched, incl. every group an unmasked blank feeds): %d row(s) total",
          length(pl$grp), if (length(pl$grp) == 1) "" else "s", total_del))
      shiny::tagList(
        shiny::tags$hr(),
        scope_banner,
        shiny::tags$strong("This will:"),
        shiny::tags$ul(
          shiny::tags$li(sprintf("set masked = false and clear the mask reason on %d standard row(s) [xmap_standard_id: %s]",
            length(pl$std_ids), paste(pl$std_ids, collapse = ", "))),
          shiny::tags$li(sprintf("set masked = false and clear the mask reason on %d blank row(s) [xmap_buffer_id: %s]",
            length(pl$blk_ids), paste(pl$blk_ids, collapse = ", "))),
          fit_action_li),
        if (length(pl$counts))
          shiny::tags$div(style = "font-size:11px;color:#787878;",
            paste(sprintf("%s: %d", names(pl$counts), as.integer(pl$counts)), collapse = "  \u00b7  ")),
        if ((length(pl$std_ids) + length(pl$blk_ids)) != (pl$n_std + pl$n_blk))
          shiny::tags$div(style = "color:#B2182B;",
            "\u26a0 Some staged points did not resolve to a unique row \u2014 review before applying."),
        shiny::tags$div(style = "margin-top:6px;color:#555;",
          if (keep)
            shiny::tags$em("The plot will keep showing the ", shiny::tags$b("existing"), " fit, ",
                           "ringed in red and labelled ", shiny::tags$b("out of date"),
                           ", until you submit a fit job (any scope covering this curve) on the Compute-fits tab.")
          else
            shiny::tags$em("After applying, this curve's fit is removed and its group shows ",
                           shiny::tags$b("needs calculation"),
                           ". Recompute on the Compute-fits tab to get a fit with the points restored.")))
    })

    shiny::observeEvent(input$unmask_save, {
      if (!length(unstaged())) return()
      shiny::showModal(shiny::modalDialog(
        title = "Restore (unmask) points",
        shiny::p(paste("Unmasking returns these points to the fit. By default the existing fit",
                       "for the affected group(s) is deleted so it can be recomputed with the",
                       "points restored.")),
        scope_input("unmask_scope"),
        keep_fits_input("unmask_keep_fits"),
        shiny::uiOutput(session$ns("unmask_dryrun")),
        footer = shiny::tagList(
          shiny::modalButton("Cancel"),
          shiny::actionButton(session$ns("unmask_apply"), "Unmask",
                              class = "btn-danger")),
        easyClose = FALSE, size = "l"))
    })

    shiny::observeEvent(input$unmask_apply, {
      pl <- unmask_plan()
      if (is.null(pl) || (!length(pl$std_ids) && !length(pl$blk_ids))) {
        shiny::showNotification("Nothing resolved to unmask.", type = "error", duration = NULL); return()
      }
      keep <- isTRUE(input$unmask_keep_fits)
      res <- tryCatch(
        apply_unmask(pool, std_ids = pl$std_ids, blk_ids = pl$blk_ids,
                     group_curve_ids = pl$grp, delete_fits = !keep),
        error = function(e) { shiny::showNotification(conditionMessage(e),
                                type = "error", duration = NULL); NULL })
      if (is.null(res)) return()
      shiny::removeModal()
      clear_unmask()                   # clear unmask staging + green rings
      calib_dirty(calib_dirty() + 1)   # plot/status re-reads (needs-calc, or stale banner)
      msg <- if (keep)
        sprintf("Unmasked %d point(s)%s; kept existing fits and flagged %d curve(s) out of date. Submit a fit job on the Compute-fits tab when you're done batching masking edits.",
                res$unmasked_std + res$unmasked_blk,
                if (identical(pl$scope, "plate")) " across all features/antigens in the well" else "",
                res$group_n)
      else
        sprintf("Unmasked %d point(s)%s; deleted fits for %d curve(s). Recompute on the Compute-fits tab to get a revised fit.",
                res$unmasked_std + res$unmasked_blk,
                if (identical(pl$scope, "plate")) " across all features/antigens in the well" else "",
                res$group_n)
      shiny::showNotification(msg, type = "message", duration = 10)
    })

    # =====================================================================
    # PRECISION PROFILE tab. Shares the Curve tab's x-axis (data-driven range,
    # natural-unit decade ticks) and the LLOQ/ULOQ + RDL vertical reference
    # lines. y = pcov (%CV of back-calculated concentration), capped at 100 in
    # view. Profile line = calib_grid.pcov; sample points = calib_samples.pcov;
    # horizontal = pcov_threshold (the sample gate). The LOQ verticals should
    # cross the profile at the threshold by construction (LOQ = precision-limit
    # concentration). Counts of points leaving the top are labelled per side.
    # =====================================================================
    output$precision_plot <- plotly::renderPlotly({
      b <- bundle(); shiny::req(nrow(b$grid) > 0)
      g   <- b$grid[order(b$grid$log10_concentration), ]
      d   <- b$diagnostics
      num <- function(x) suppressWarnings(as.numeric(x))
      cid <- curve_id(); meth <- method()
      dv  <- function(col) { if (!is.null(d) && nrow(d) && col %in% names(d)) {
                v <- num(d[[col]][1]); if (is.finite(v)) v else NA_real_ } else NA_real_ }

      gx <- num(g$log10_concentration); gp <- num(g$pcov)
      thr <- dv("pcov_threshold")
      YCAP <- 100

      # Standards + samples define the x-range (same rule as the curve plot).
      sp <- tryCatch(fetch_calib_standards(pool, cid, meth), error = function(e) NULL)
      std_x <- if (!is.null(sp) && nrow(sp)) num(sp$log10_concentration) else numeric(0)
      std_x <- std_x[is.finite(std_x)]
      smp <- tryCatch(fetch_calib_samples(pool, cid, meth), error = function(e) NULL)
      # smp_x <- numeric(0); smp_p <- numeric(0)
      # if (!is.null(smp) && nrow(smp)) {
      #   cc <- num(smp$predicted_concentration); cc[!is.finite(cc) | cc <= 0] <- NA
      #   cc2 <- num(smp$predicted_concentration); cc2[!is.finite(cc2) | cc2 <= 0] <- NA
      #   smp_x_all <- log10(ifelse(is.na(cc), cc2, cc))   # may contain NA (failed inversion)
      #   smp_p_all <- num(smp$pcov)                        # finite pcov even if x is NA
      #   plc <- is.finite(smp_x_all) & is.finite(smp_p_all)
      #   smp_x <- smp_x_all[plc]; smp_p <- smp_p_all[plc]  # plottable subset
      # } else { smp_x_all <- numeric(0); smp_p_all <- numeric(0) }
      smp_x <- numeric(0); smp_p <- numeric(0)
      if (!is.null(smp) && nrow(smp)) {
        # predicted_concentration is ALREADY log10(on-curve conc) = x-hat, the same
        # axis as calib_grid.log10_concentration. Do NOT log10() it again, and do NOT
        # drop <= 0 (x-hat is legitimately negative for concentrations below 1).
        smp_x_all <- num(smp$predicted_concentration)
        smp_x_all[!is.finite(smp_x_all)] <- NA
        smp_p_all <- num(smp$pcov)
        plc <- is.finite(smp_x_all) & is.finite(smp_p_all)
        smp_x <- smp_x_all[plc]; smp_p <- smp_p_all[plc]
        smp_cls <- if ("censor_class" %in% names(smp)) as.character(smp$censor_class)[plc]
                   else rep(NA_character_, sum(plc))
        smp_hov <- .sc_sample_hover(smp)[plc]
      } else { smp_x_all <- numeric(0); smp_p_all <- numeric(0) }
      xs <- c(std_x, smp_x); xs <- xs[is.finite(xs)]
      if (!length(xs)) xs <- c(0, 1)
      xmin <- min(xs); xmax <- max(xs); span <- max(xmax - xmin, 0.5)
      pad <- 0.04 * span; xlo <- xmin - pad; xhi <- xmax + pad
      decs <- seq(ceiling(xlo), floor(xhi)); if (!length(decs)) decs <- round(c(xlo, xhi))
      dec_label <- function(k) { v <- 10^k
        if (v >= 1e5 || v < 1e-2) formatC(v, format = "g", digits = 2)
        else formatC(v, format = "fg", big.mark = ",", drop0trailing = TRUE) }
      ticktext <- vapply(decs, dec_label, character(1))

      # Profile within the visible x-window, for count-splitting and the trace.
      inwin <- is.finite(gx) & gx >= xlo & gx <= xhi
      # Over-100 samples split at the profile minimum (the boat's bottom). Counts
      # RECONCILE with the panel total: placeable ones go low/high; over-100
      # samples with NO valid concentration (failed inversion) can't be sided.
      xmin_pcov <- if (any(inwin & is.finite(gp))) gx[inwin][which.min(gp[inwin])] else mean(c(xlo, xhi))
      over_all  <- is.finite(smp_p_all) & smp_p_all > YCAP
      n_over    <- sum(over_all)                    # == panel's "above 100%"
      placeable <- is.finite(smp_x_all)
      n_lo  <- sum(over_all & placeable & smp_x_all <  xmin_pcov)
      n_hi  <- sum(over_all & placeable & smp_x_all >= xmin_pcov)
      n_unp <- n_over - n_lo - n_hi   # by subtraction -> labels always sum to n_over


      p <- plotly::plot_ly()
      # Precision profile (clip drawn line to the cap+a hair so it visibly exits).
      gp_draw <- pmin(gp, YCAP * 1.001)
      if (isTRUE(input$precision_smooth)) {
        # Cosmetic LOESS over the profile (in-range points only). Raw stays faint.
        p <- plotly::add_lines(p, x = gx, y = gp_draw, name = "Profile (raw)",
               line = list(color = "rgba(31,120,180,0.30)"), hoverinfo = "skip")
        ok_s <- is.finite(gx) & is.finite(gp) & gp <= YCAP
        if (sum(ok_s) >= 6) {
          sx <- gx[ok_s]; sy <- gp[ok_s]
          df_s <- data.frame(sx = sx, sy = sy)
          sm <- tryCatch(stats::loess(sy ~ sx, data = df_s, span = 0.3), error = function(e) NULL)
          if (!is.null(sm)) {
            xs_s <- sort(sx)
            ys_s <- pmin(as.numeric(predict(sm, newdata = data.frame(sx = xs_s))), YCAP)
            p <- plotly::add_lines(p, x = xs_s, y = ys_s, name = "Precision profile (LOESS)",
                   line = list(color = "#1F78B4", width = 2.5), hoverinfo = "skip")
          }
        }
      } else {
        p <- plotly::add_lines(p, x = gx, y = gp_draw, name = "Precision profile (%CV)",
               line = list(color = "#1F78B4"), hoverinfo = "skip")
      }
      # Sample points (their pcov), clamped into view at the cap, coloured by
      # censoring class like the Curve tab. pcov alone is direction-blind: two
      # samples at the same %CV can be a tightly bounded low sample and an
      # unbounded high one -- the hover shows each one's interval.
      if (length(smp_x)) {
        grp <- ifelse(is.na(smp_cls), "", smp_cls)
        for (k in unique(grp)) {
          sel <- grp == k
          st  <- .SC_CENSOR_STYLE[.SC_CENSOR_STYLE$class == k, , drop = FALSE]
          p <- plotly::add_markers(p, x = smp_x[sel], y = pmin(smp_p[sel], YCAP),
                 name = if (nrow(st)) paste("Sample:", st$label) else "Test sample %CV",
                 marker = list(color = if (nrow(st)) st$color else "rgba(80,80,80,0.5)",
                               opacity = if (nrow(st)) 0.7 else 1, size = 5),
                 hovertext = smp_hov[sel], hoverinfo = "text")
        }
      }
      # pcov threshold (horizontal) -- the sample gate.
      if (!is.na(thr))
        p <- plotly::add_lines(p, x = c(xlo, xhi), y = c(thr, thr), name = "pcov threshold",
               line = list(color = "#333333", dash = "dash", width = 1.2), hoverinfo = "name")
      # LLOQ / ULOQ + RDL verticals (should meet the profile at the threshold).
      yext <- c(0, YCAP)
      addv <- function(p, x, nm, col, dash) if (is.na(x)) p else
        plotly::add_lines(p, x = c(x, x), y = yext, name = nm,
          line = list(color = col, dash = dash, width = 1.2), hoverinfo = "name")
      p <- addv(p, dv("lloq_log10"), "LLOQ", "#B2182B", "dot")
      p <- addv(p, dv("uloq_log10"), "ULOQ", "#B2182B", "dot")
      # Shape-based LOQ overlaid alongside the precision LOQ, so the two
      # definitions can be compared on the same axis.
      p <- addv(p, dv("shape_lloq_log10"), "Shape LLOQ", "#E7298A", "longdash")
      p <- addv(p, dv("shape_uloq_log10"), "Shape ULOQ", "#E7298A", "longdash")
      p <- addv(p, dv("rdl_lower_log10"), "RDL lower", "#D95F02", "dashdot")
      p <- addv(p, dv("rdl_upper_log10"), "RDL upper", "#D95F02", "dashdot")

      # Off-plot count labels, just below the cap, on each side. low+high+unplaceable
      # equals the panel's "above 100%" total.
      anns <- list()
      lbl <- function(x, txt) list(x = x, y = YCAP, xref = "x", yref = "y",
        text = txt, showarrow = FALSE, yanchor = "top",
        font = list(size = 10, color = "#B2182B"))
      if (n_lo > 0) anns <- c(anns, list(lbl(max(xlo, xmin_pcov - 0.5 * span),
                                             sprintf("%d low pts > 100%%", n_lo))))
      if (n_hi > 0) anns <- c(anns, list(lbl(min(xhi, xmin_pcov + 0.5 * span),
                                             sprintf("%d high pts > 100%%", n_hi))))
      if (n_unp > 0) anns <- c(anns, list(lbl(mean(c(xlo, xhi)),
                                             sprintf("%d pts > 100%% (no valid conc)", n_unp))))

      plotly::layout(p, annotations = anns,
        xaxis = list(title = "Concentration", zeroline = FALSE,
                     range = c(xlo, xhi), tickmode = "array",
                     tickvals = as.list(decs), ticktext = as.list(ticktext)),
        yaxis = list(title = "Precision (%CV of concentration)", zeroline = FALSE,
                     range = c(0, YCAP)),
        legend = list(orientation = "v", x = 1.02, y = 1, xanchor = "left"),
        margin = list(r = 10))
    })

    # -- precision point-estimate panel -----------------------------------
    output$precision_panel <- shiny::renderUI({
      b <- bundle(); d <- b$diagnostics
      if (!nrow(d)) return(shiny::helpText("No diagnostics for this curve/method."))
      num <- function(x) suppressWarnings(as.numeric(x))
      gv <- function(col) { if (col %in% names(d)) { v <- num(d[[col]][1])
              if (is.finite(v)) v else NA_real_ } else NA_real_ }
      g3 <- function(v) if (is.na(v)) "\u2014" else formatC(v, format = "g", digits = 3)
      g   <- b$grid; gp <- num(g$pcov); gx <- num(g$log10_concentration)
      okp <- is.finite(gp) & is.finite(gx)
      minp <- if (any(okp)) min(gp[okp]) else NA_real_
      minx <- if (any(okp)) gx[okp][which.min(gp[okp])] else NA_real_
      thr <- gv("pcov_threshold")
      smp <- tryCatch(fetch_calib_samples(pool, curve_id(), method()), error = function(e) NULL)
      sp_pcov <- if (!is.null(smp) && nrow(smp)) num(smp$pcov) else numeric(0)
      n_samp   <- length(sp_pcov[is.finite(sp_pcov)])
      n_over_t <- if (!is.na(thr)) sum(sp_pcov > thr, na.rm = TRUE) else NA
      n_over_c <- sum(sp_pcov > 100, na.rm = TRUE)
      lloqc <- gv("lloq_conc"); uloqc <- gv("uloq_conc")
      dr_dec <- if (!is.na(gv("lloq_log10")) && !is.na(gv("uloq_log10")))
                  gv("uloq_log10") - gv("lloq_log10") else NA_real_
      dr_fold <- if (!is.na(dr_dec)) 10^dr_dec else NA_real_
      # Censoring breakdown (curveR >= 0.5.0 rows only).
      cls <- if (!is.null(smp) && nrow(smp) && "censor_class" %in% names(smp))
               as.character(smp$censor_class) else character(0)
      cls <- cls[!is.na(cls)]
      cens_line <- if (length(cls)) {
        tab <- table(factor(cls, levels = .SC_CENSOR_STYLE$class))
        tab <- tab[tab > 0]
        shiny::tags$div(
          "Out-of-range samples: ",
          paste(sprintf("%s %d", .SC_CENSOR_STYLE$label[match(names(tab), .SC_CENSOR_STYLE$class)],
                        as.integer(tab)), collapse = " \u00b7 "),
          help_icon("compute.standard_curve.out_of_range", ns))
      } else NULL
      cut <- gv("decision_cutoff")
      shiny::tags$div(
        style = "margin-top:6px;padding:6px 8px;background:#fafafa;border:1px solid #eee;font-size:12px;line-height:1.7;",
        shiny::tags$div(sprintf("LLOQ = %s | ULOQ = %s  (conc)", g3(lloqc), g3(uloqc))),
        shiny::tags$div(sprintf("Dynamic range = %s decades (%s-fold)", g3(dr_dec), g3(dr_fold))),
        shiny::tags$div(sprintf("pcov threshold = %s%%", g3(thr))),
        if (!is.na(cut)) shiny::tags$div(
          sprintf("Decision cutoff = %s (dilution-corrected) \u2014 hover a sample for P(< cutoff)", g3(cut)),
          help_icon("settings.decision_cutoff", ns)),
        shiny::tags$div(sprintf("Best precision = %s%% at conc %s (log10 %s)",
                                g3(minp), g3(if (is.na(minx)) NA else 10^minx), g3(minx))),
        shiny::tags$div(sprintf("Samples: %d total \u00b7 %s above threshold \u00b7 %d above 100%%",
                                n_samp, if (is.na(n_over_t)) "\u2014" else as.character(n_over_t), n_over_c)),
        cens_line)
    })

    # Learn-more icons on this tab (the precision-sampling explainer that used to
    # be a hardcoded modal here now lives in the help registry as
    # compute.standard_curve.bayes_draws, shared with the Compute-fits tab).
    shiny::observeEvent(input$help_show, {
      hid  <- input$help_show
      body <- help_modal_body(hid, ns)
      if (is.null(body)) return()
      shiny::showModal(shiny::modalDialog(
        title = help_modal_title(hid), body,
        easyClose = TRUE, size = "l", footer = shiny::modalButton("Close")))
    })

    # -- diagnostics / LOQ summary ----------------------------------------
    output$diagnostics_panel <- shiny::renderUI({
      b <- bundle(); d <- b$diagnostics
      if (!nrow(d)) return(shiny::helpText("No diagnostics for this curve/method."))
      loq_c <- calib_loq(d, "conc")
      loq_s <- calib_loq(d, "conc", "shape")
      best  <- if (nrow(b$fit_best)) family_label(b$fit_best$model_name[1]) else "\u2014"
      gv <- function(col) { if (col %in% names(d)) {
              v <- suppressWarnings(as.numeric(d[[col]][1])); if (is.finite(v)) v else NA_real_
            } else NA_real_ }
      g3 <- function(v) if (is.na(v)) "\u2014" else formatC(v, format = "g", digits = 3)
      shiny::tags$div(
        style = "margin-top:6px;padding:6px 8px;background:#fafafa;border:1px solid #eee;font-size:12px;line-height:1.7;",
        shiny::tags$div(shiny::tags$b("Best model: "), best),
        shiny::tags$div(sprintf("LLOQ = %s | ULOQ = %s  (conc)", g3(loq_c$lloq), g3(loq_c$uloq))),
        shiny::tags$div(sprintf("Shape LOQ (conc) = %s / %s", g3(loq_s$lloq), g3(loq_s$uloq))),
        shiny::tags$div(sprintf("LOD (response) = %s / %s",
                                g3(gv("lower_lod_response")), g3(gv("upper_lod_response")))),
        shiny::tags$div(sprintf("RDL (conc) = %s / %s",
                                g3(gv("rdl_lower_conc")), g3(gv("rdl_upper_conc")))),
        shiny::tags$div(sprintf("Inflection: x(log10) = %s, response = %s",
                                g3(gv("inflect_x")), g3(gv("inflect_y")))),
        shiny::tags$div(style = "color:#787878;margin-top:3px;",
          "Toggle any curve element on/off using the plot legend.")
      )
    })

    # =====================================================================
    # FDA 2018 standard-curve classification (frequentist-pinned; identical on
    # both method tabs). One tile per concentration level UNDER the Curve plot,
    # coloured by the 4-level verdict. Hidden when the selected curve has no
    # frequentist fit (no grid to back-calculate accuracy against).
    # =====================================================================
    has_freq <- shiny::reactive({
      cid <- tryCatch(curve_id(), error = function(e) NULL)
      if (!shiny::isTruthy(cid)) return(FALSE)
      "frequentist" %in% tryCatch(fetch_calib_methods(pool, cid), error = function(e) character(0))
    })

    fda_class <- shiny::reactive({
      calib_dirty()
      shiny::req(curve_id(), has_freq())
      tryCatch(fda2018_classify_group(pool, curve_id()), error = function(e) NULL)
    })

    # FDA 2018 verdict palette (Okabe-Ito, colourblind-safe) + legend labels.
    # Applied as POINT colour on the Curve plot; shape encodes mask state.
    FDA_COLORS <- c(PASS = "#009E73", FAIL_ACC = "#E69F00",
                    FAIL_CV = "#0072B2", FAIL_BOTH = "#D55E00", "NA" = "#999999")
    FDA_LABEL  <- c(PASS = "FDA pass", FAIL_ACC = "Fail: accuracy",
                    FAIL_CV = "Fail: CV", FAIL_BOTH = "Fail: both", "NA" = "Not evaluated")

    # Summary caption under the Curve plot (the classification itself is shown on
    # the POINTS now, not a ribbon). Muted note when the curve has no freq fit.
    output$fda_ribbon_area <- shiny::renderUI({
      if (!isTRUE(has_freq()))
        return(shiny::div(style = "margin:2px 0 6px;font-size:11px;color:#9a9a9a;",
          "FDA 2018 classification needs a frequentist fit \u2014 compute one on the Compute-fits tab."))
      fc <- fda_class(); if (is.null(fc)) return(NULL)
      s <- fc$summary
      g3 <- function(v) if (is.null(v) || is.na(v)) "\u2014" else formatC(v, format = "g", digits = 3)
      status_txt <- switch(s$status,
        OK = sprintf("LLOQ %s \u2013 ULOQ %s", g3(s$lloq_conc), g3(s$uloq_conc)),
        NO_PASSING_LEVELS = "no level passed",
        NO_FREQ_FIT = "no frequentist fit",
        NO_STORED_ESTIMATES = "no stored standard estimates yet (fitted before i-spi-compute 1.1; a refit or the backfill adds them)",
        "no data")
      shiny::div(style = "font-size:11px;color:#666;margin:2px 0 6px;",
        sprintf("FDA 2018 (frequentist curve, cross-plate): %d/%d levels pass \u00b7 %s \u00b7 meets 75%%/\u22656: %s \u00b7 hollow = masked",
                s$n_pass, s$n_total, status_txt, if (isTRUE(s$meets_fda_run)) "yes" else "no"))
    })

    # -- tables ------------------------------------------------------------
    output$fits_table <- DT::renderDT({
      f <- bundle()$fits; shiny::req(nrow(f) > 0)
      f$family <- family_label(f$model_name)
      cols <- intersect(c("family", "is_best", "converged", "eligible",
                          "score_type", "selection_score", "selection_weight",
                          "n_params"), names(f))
      DT::datatable(f[, cols, drop = FALSE], rownames = FALSE,
                    options = list(dom = "t", pageLength = 10))
    })
    output$params_table <- DT::renderDT({
      b <- bundle(); p <- b$params; shiny::req(nrow(p) > 0)
      DT::datatable(.sc_params_view(p), rownames = FALSE, options = list(dom = "t"),
                    caption = .sc_response_caption(b$response, b$low_end))
    })
    # The selected curve's identity: experiment, plate (the short name, not the
    # long plateid), antigen, feature, source, method.
    curve_ident <- shiny::reactive({
      lk <- lookup(); cid <- curve_id()
      cr <- lk[as.character(lk$curve_id) == as.character(cid), , drop = FALSE]
      shiny::req(nrow(cr) > 0)
      cr <- cr[1, , drop = FALSE]
      pl <- as.character(cr$plate); if (is.na(pl) || !nzchar(pl)) pl <- as.character(cr$plateid)
      none <- function(v) { v <- as.character(v); if (is.na(v) || v %in% c("", "__none__")) NA_character_ else v }
      data.frame(experiment = as.character(cr$experiment_accession), plate = pl,
                 antigen = as.character(cr$antigen), feature = none(cr$feature),
                 source = none(cr$source), method = as.character(method()),
                 stringsAsFactors = FALSE)
    })
    samples_view <- shiny::reactive({
      smp <- bundle()$samples
      shiny::req(!is.null(smp), nrow(smp) > 0)
      .sc_samples_view(smp, curve_ident())
    })
    output$samples_table <- DT::renderDT(
      DT::datatable(samples_view(), rownames = FALSE, filter = "top",
                    options = list(pageLength = 15, scrollX = TRUE)))

    .sc_file <- function(ext) {
      id <- curve_ident()
      clean <- function(x) gsub("[^A-Za-z0-9]+", "_", as.character(x))
      sprintf("curve_%s_%s_%s_%s.%s", clean(id$experiment), clean(id$plate), clean(id$antigen), clean(id$method), ext)
    }
    output$dl_samples_csv <- shiny::downloadHandler(
      filename = function() sub("^curve_", "samples_", .sc_file("csv")),
      content = function(file) utils::write.csv(samples_view(), file, row.names = FALSE, na = ""))

    # Everything stored about the selected curve (one plate, one antigen, one
    # method), one sheet per kind, for people who want the numbers in Excel.
    output$dl_curve_xlsx <- shiny::downloadHandler(
      filename = function() .sc_file("xlsx"),
      content = function(file) {
        b <- bundle(); id <- curve_ident(); cid <- curve_id(); meth <- method()
        safe <- function(df, prefix = TRUE) {
          if (is.null(df) || !is.data.frame(df) || !nrow(df)) return(data.frame(Message = "Nothing stored."))
          df[] <- lapply(df, function(col) {
            if (inherits(col, "integer64")) bit64::as.character.integer64(col)
            else if (inherits(col, c("POSIXct", "POSIXt", "Date")) || is.factor(col)) as.character(col)
            else if (is.list(col)) vapply(col, function(x) paste(as.character(x), collapse = ","), "")
            else col
          })
          if (!prefix) return(df)
          cbind(id[rep(1L, nrow(df)), c("experiment", "plate", "antigen", "feature", "method"), drop = FALSE], df, row.names = NULL)
        }
        std <- tryCatch(fetch_calib_standards(pool, cid, meth), error = function(e) NULL)
        blk <- tryCatch(fetch_calib_blanks(pool, cid, meth), error = function(e) NULL)
        info <- data.frame(item = c("project_id", "study", "experiment", "plate", "antigen", "feature", "source", "method", "curve_id", "exported"),
                           value = c(as.character(cur()$project_id), as.character(cur()$study), id$experiment, id$plate, id$antigen,
                                     as.character(id$feature), as.character(id$source), id$method, as.character(cid),
                                     format(Sys.time(), "%Y-%m-%d %H:%M:%S")), stringsAsFactors = FALSE)
        sheets <- list(curve = info, samples = safe(samples_view(), prefix = FALSE), standards = safe(std), blanks = safe(blk),
                       model_selection = safe(b$fits), parameters = safe(b$params), gates = safe(b$gates),
                       limits_loq_lod = safe(b$diagnostics), fitted_grid = safe(b$grid))
        ok <- tryCatch({ openxlsx::write.xlsx(sheets, file); TRUE }, error = function(e) FALSE)
        if (!ok) openxlsx::write.xlsx(list(error = data.frame(message = "The workbook could not be written.")), file)
      })

    list(curve_id = curve_id, method = method, bundle = bundle)
  })
}
