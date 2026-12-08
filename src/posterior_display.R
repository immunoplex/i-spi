# =============================================================================
# posterior_display.R  --  drawing the prior-based (posterior) sample estimates
# in Explore fits. Pure functions: no Shiny, no database, so they can be tested
# on synthetic frames (test-posterior-display.R).
#
# The twelve columns come from calib_samples (i-spi-compute >= 1.8, migration 017):
#   post_mean, post_mean_below_lloq, post_q_lo, post_q_med, post_q_hi,
#   post_p_below_lloq, post_status, prior_source, prior_location, prior_sd,
#   prior_zero_prob, noise_factor.
# They are NA / absent unless the job ran with posterior_estimates = on.
#
# Conventions (follow the classic sample markers in std_curve_view_module.R):
#  * The x axis is log10 of the concentration ON THE CURVE (before the dilution
#    factor); the classic marker sits at predicted_concentration. The posterior
#    columns are dilution-corrected (like final_concentration), so each value is
#    divided by the sample's dilution factor before it is placed:
#    factor = final_concentration / 10^predicted_concentration.
#  * The interval is drawn along the concentration axis (x) as a bar through the
#    marker; y is the fitted response at the median, as for the classic markers.
#  * A lower end of exactly zero is drawn in the left gutter (as low censored
#    samples are); an upper end that is NA (the posterior runs into the top of the
#    grid) is drawn to the right edge of the plot.
# =============================================================================

PD_VIEW_CHOICES <- c("Classic" = "classic", "Posterior" = "posterior", "Both" = "both")

# Fit bound of the prior's spread (log10 units): the fitted value is limited to
# 0.1 .. 3, and a value at the bound means the group's samples do not support a
# narrower assumption. 2.99 allows for rounding at the bound.
PD_FLAT_SD <- 2.99
# The noise factor is capped (curveRcore >= 0.14.2: 7); a group at the cap has
# samples that scatter much more than its standards. Rows stored before the
# rerun can have a lower factor (4) and get no note until recomputed.
PD_NOISE_CAP <- 7
PD_NOISE_HIGH <- PD_NOISE_CAP - 0.1

# Rule for "the value is dominated by the prior" (marker with a cross, not hollow:
# open symbols already mean a masked standard). A drawn sample is dominated when
#   (a) its prior is the wide default (prior_source = "default": the group had
#       too few samples to fit its own assumption), or
#   (b) its posterior probability of lying below the LLOQ is at least
#       PD_DOM_P_BELOW and its 95% interval spans the LLOQ (lower end below it,
#       upper end above it or open): the signal cannot tell where inside the
#       censored zone the value lies, so the position comes from the assumption.
PD_DOM_P_BELOW <- 0.8
PD_DOMINATED_RULE <- paste0(
  "A prior-based value is marked as resting mostly on the prior when (a) the prior is ",
  "the wide default (the fit group has too few samples to fit its own), or (b) the ",
  "probability of being below the LLOQ is at least ", PD_DOM_P_BELOW * 100,
  "% and the 95% interval spans the LLOQ.")

PD_COLOR      <- "#C51B7D"   # magenta: not used by any other layer of the curve plot
PD_RAIL_LOW   <- "#DEEBF7"
PD_RAIL_HIGH  <- "#08519C"

.pd_num <- function(smp, nm) {
  if (is.null(smp) || !(nm %in% names(smp))) return(rep(NA_real_, if (is.null(smp)) 0L else nrow(smp)))
  suppressWarnings(as.numeric(smp[[nm]]))
}
.pd_chr <- function(smp, nm) {
  if (is.null(smp) || !(nm %in% names(smp))) return(rep(NA_character_, if (is.null(smp)) 0L else nrow(smp)))
  as.character(smp[[nm]])
}

# TRUE when the loaded samples carry prior-based values (any non-NA post_status).
pd_has_posterior <- function(smp) {
  is.data.frame(smp) && nrow(smp) > 0 && "post_status" %in% names(smp) &&
    any(!is.na(smp$post_status))
}

# Dilution factor per sample: final_concentration / 10^predicted_concentration.
# A sample with no finite estimate (censored) takes the median factor of the
# samples with the same dilution label, then the overall median; NA when none.
pd_dilution_factor <- function(smp) {
  n <- if (is.null(smp)) 0L else nrow(smp)
  if (!n) return(numeric(0))
  f <- .pd_num(smp, "final_concentration") / 10^.pd_num(smp, "predicted_concentration")
  f[!is.finite(f) | f <= 0] <- NA_real_
  dil <- .pd_chr(smp, "dilution")
  if (anyNA(f) && any(!is.na(f))) {
    key <- ifelse(is.na(dil), "\r", dil)
    med <- tapply(f, key, function(v) if (any(!is.na(v))) stats::median(v, na.rm = TRUE) else NA_real_)
    fill <- as.numeric(med[key])
    fill[is.na(fill)] <- stats::median(f, na.rm = TRUE)
    f[is.na(f)] <- fill[is.na(f)]
  }
  f
}

# Everything the layers need, one row per sample (same order as `smp`).
#   drawn      status "ok", prior_source not "none", a finite median and a dilution factor
#   x_med      log10 (curve scale) of the median; NA when the median is 0 (zero_med)
#   x_lo/x_hi  log10 (curve scale) of the interval ends; NA when absent
#   lo_zero    lower end is exactly 0 (drawn in the gutter)
#   hi_open    upper end is NA (runs to the top of the grid; drawn to the right edge)
#   dominated  the marker rule above
#   reason     why a sample is not drawn ("" when drawn)
pd_prepare <- function(smp, lloq_log10 = NA_real_) {
  n <- if (is.null(smp)) 0L else nrow(smp)
  st <- .pd_chr(smp, "post_status"); src <- .pd_chr(smp, "prior_source")
  qm <- .pd_num(smp, "post_q_med"); ql <- .pd_num(smp, "post_q_lo"); qh <- .pd_num(smp, "post_q_hi")
  pb <- .pd_num(smp, "post_p_below_lloq")
  dil <- if (n) pd_dilution_factor(smp) else numeric(0)
  lg <- function(q) ifelse(is.finite(q) & q > 0 & is.finite(dil), log10(q / dil), NA_real_)
  reason <- rep("", n)
  reason[is.na(st)] <- "no prior-based value"
  reason[!is.na(st) & st != "ok"] <- st[!is.na(st) & st != "ok"]
  reason[reason == "" & src %in% "none"] <- "no prior (prior_source none)"
  reason[reason == "" & !is.finite(qm)] <- "no median"
  reason[reason == "" & !is.finite(dil)] <- "no dilution factor"
  drawn <- reason == ""
  zero_med <- drawn & qm <= 0
  lo_zero <- drawn & is.finite(ql) & ql <= 0
  hi_open <- drawn & !is.finite(qh)
  x_med <- ifelse(drawn, lg(qm), NA_real_)
  x_lo  <- ifelse(drawn & !lo_zero, lg(ql), NA_real_)
  x_hi  <- ifelse(drawn & !hi_open, lg(qh), NA_real_)
  spans <- is.finite(lloq_log10) & (lo_zero | (is.finite(x_lo) & x_lo < lloq_log10)) &
           (hi_open | (is.finite(x_hi) & x_hi > lloq_log10))
  dominated <- drawn & ((src %in% "default") | (is.finite(pb) & pb >= PD_DOM_P_BELOW & spans))
  data.frame(status = st, prior_source = src, drawn = drawn, x_med = x_med, x_lo = x_lo,
             x_hi = x_hi, lo_zero = lo_zero, hi_open = hi_open, zero_med = zero_med,
             p_below = pb, dominated = dominated, reason = reason, dilution_factor = dil,
             stringsAsFactors = FALSE)
}

# Group-level notes for the panel under the plot (and the plot subtitle). Each
# note: id, label (badge), text (short form, plain language), help (long form id).
# The long forms are help/compute/standard_curve.posterior_flat_prior.md and
# standard_curve.posterior_view.md.
pd_notes <- function(smp) {
  if (!pd_has_posterior(smp)) return(list())
  st <- .pd_chr(smp, "post_status"); src <- .pd_chr(smp, "prior_source")
  sd <- .pd_num(smp, "prior_sd"); nf <- .pd_num(smp, "noise_factor")
  out <- list()
  add <- function(id, label, text, help) out[[length(out) + 1L]] <<- list(id = id, label = label, text = text, help = help)
  n_ok <- sum(st %in% "ok")
  if (any(sd >= PD_FLAT_SD & st %in% "ok", na.rm = TRUE))
    add("flat_prior", "Flat prior", PD_FLAT_PRIOR_SHORT, "compute.standard_curve.posterior_flat_prior")
  if (any(nf >= PD_NOISE_HIGH & st %in% "ok", na.rm = TRUE))
    add("high_noise", "High noise",
        paste0("The samples of this group scatter much more than the standards (noise factor ",
               formatC(max(nf[st %in% "ok"], na.rm = TRUE), format = "fg", digits = 3),
               "), so the prior-based intervals were widened to allow for it."),
        "compute.standard_curve.posterior_view")
  if (any(src %in% "default" & st %in% "ok"))
    add("default_prior", "Default prior",
        paste0("This fit group has too few samples to fit its own assumption, so a wide default ",
               "assumption was used. These values are marked with a cross."),
        "compute.standard_curve.posterior_view")
  if (any(st %in% "no_lloq"))
    add("no_lloq", "No LLOQ",
        "The selected model has no LLOQ for this fit group, so there are no prior-based values to show.",
        "compute.standard_curve.posterior_view")
  if (any(src %in% "none" & st %in% "ok"))
    add("no_prior", "No prior",
        "No prior was available for some samples, so they are not drawn in the prior-based view.",
        "compute.standard_curve.posterior_view")
  n_above <- sum(st %in% "above_standards")
  if (n_above)
    add("above_standards", "Above the standards",
        sprintf(paste0("%d sample%s read above the standards. Prior-based values are not given for ",
                       "them, so they are not drawn in the prior-based view (the usual estimate ",
                       "in Classic or Both shows them)."), n_above, if (n_above == 1) "" else "s"),
        "compute.standard_curve.posterior_view")
  out
}

PD_FLAT_PRIOR_SHORT <- paste0(
  "In this fit group the samples are spread over the whole range, including above the top of ",
  "the curve, so the data do not support a narrow assumption about how much a typical sample ",
  "holds. The prior-based values therefore rest almost entirely on the curve and the ",
  "measurement noise, and they give little extra help for readings near or below the LLOQ. ",
  "They are not wrong, but they should not be read as more informative than the usual estimate.")
PD_FLAT_PRIOR_SUBTITLE <- paste0(
  "Flat prior in this fit group: the prior-based values add little to the usual estimate near or below the LLOQ.")

# Hover text, one per sample (same order as `smp`).
pd_hover <- function(smp, prep) {
  fmt <- function(x) ifelse(is.finite(x), trimws(formatC(x, format = "g", digits = 3)), "–")
  n <- nrow(prep)
  if (!n) return(character(0))
  wl <- .pd_chr(smp, "well"); sid <- .pd_chr(smp, "sampleid")
  head_txt <- ifelse(!is.na(wl) & nzchar(wl), wl, ifelse(is.na(sid), "", sid))
  qm <- .pd_num(smp, "post_q_med"); ql <- .pd_num(smp, "post_q_lo"); qh <- .pd_num(smp, "post_q_hi")
  pb <- .pd_num(smp, "post_p_below_lloq"); nf <- .pd_num(smp, "noise_factor")
  src <- ifelse(is.na(prep$prior_source), "–", prep$prior_source)
  ci <- paste0("[", ifelse(is.finite(ql) & ql <= 0, "0", fmt(ql)), ", ",
               ifelse(is.finite(qh), fmt(qh), "open above"), "]")
  dom <- ifelse(prep$dominated, "<br><i>Rests mostly on the prior (see the help note)</i>", "")
  paste0("<b>", head_txt, "</b> — prior-based",
         "<br>Median ", fmt(qm), " (95% interval ", ci, ")",
         "<br>P(< LLOQ) ", ifelse(is.finite(pb), sprintf("%.2f", pb), "–"),
         "<br>Prior: ", src, " · noise factor ", fmt(nf), dom)
}

.pd_interp <- function(grid, x) {
  if (!length(x)) return(numeric(0))
  tryCatch(stats::approx(grid$log10_concentration, grid$predicted_response, xout = x, rule = 2)$y,
           error = function(e) rep(NA_real_, length(x)))
}

# x position of the left gutter used for zero values / lower ends of exactly zero.
pd_x_zero <- function(xlo, xhi) xlo + 0.035 * (xhi - xlo)

# Add the posterior layers to the main curve plot. `prep` from pd_prepare(),
# `hover` from pd_hover(), `grid` the fitted grid (log10_concentration,
# predicted_response). Returns `p` unchanged when nothing is drawn.
pd_add_layers <- function(p, prep, hover, grid, xlo, xhi) {
  if (!nrow(prep) || !any(prep$drawn)) return(p)
  xz <- pd_x_zero(xlo, xhi)
  px <- ifelse(prep$zero_med, xz, prep$x_med)
  lo_end <- ifelse(prep$lo_zero, xz, pmax(prep$x_lo, xlo))
  hi_end <- ifelse(prep$hi_open, xhi, pmin(prep$x_hi, xhi))
  lo_end[!is.finite(lo_end)] <- px[!is.finite(lo_end)]
  hi_end[!is.finite(hi_end)] <- px[!is.finite(hi_end)]
  lo_end <- pmin(lo_end, px); hi_end <- pmax(hi_end, px)
  py <- .pd_interp(grid, px)
  ok <- prep$drawn & is.finite(px) & is.finite(py)
  one <- function(p, sel, name, symbol, size, line) {
    if (!any(sel)) return(p)
    plotly::add_markers(p, x = px[sel], y = py[sel], name = name, legendgroup = "posterior",
      marker = list(color = PD_COLOR, symbol = symbol, size = size, opacity = 0.9, line = line),
      error_x = list(type = "data", symmetric = FALSE, array = hi_end[sel] - px[sel],
                     arrayminus = px[sel] - lo_end[sel], color = "rgba(197,27,125,0.45)",
                     thickness = 1, width = 0),
      text = hover[sel], hoverinfo = "text")
  }
  p <- one(p, ok & !prep$dominated, "Prior-based (median, 95% interval)", "diamond", 8,
           list(color = "#ffffff", width = 0.8))
  # Filled marker with a dark cross and outline: never an open symbol (masked
  # standards are open circles).
  one(p, ok & prep$dominated, "Prior-based, mostly prior (cross)", "diamond-cross", 12,
      list(color = "#222222", width = 1.5))
}

# The rail: p(below LLOQ) per drawn sample as a bar (height and colour), on the
# same x axis as the curve. Returns a plotly object.
pd_rail <- function(prep, hover, xlo, xhi, lloq_log10 = NA_real_) {
  r <- plotly::plot_ly()
  d <- prep$drawn & is.finite(prep$p_below)
  if (any(d)) {
    xz <- pd_x_zero(xlo, xhi)
    x <- ifelse(prep$zero_med, xz, prep$x_med)[d]
    pbv <- pmin(pmax(prep$p_below[d], 0), 1)
    ramp <- grDevices::colorRamp(c(PD_RAIL_LOW, PD_RAIL_HIGH))
    cols <- grDevices::rgb(ramp(pbv), maxColorValue = 255)
    r <- plotly::add_bars(r, x = x, y = pbv, name = "P(below LLOQ)", showlegend = FALSE,
           width = 0.012 * (xhi - xlo), marker = list(color = cols, line = list(width = 0)),
           text = hover[d], textposition = "none", hoverinfo = "text")
  }
  if (is.finite(lloq_log10))
    r <- plotly::add_lines(r, x = c(lloq_log10, lloq_log10), y = c(0, 1), name = "LLOQ",
           showlegend = FALSE, line = list(color = "#B2182B", dash = "dot", width = 1.2),
           hoverinfo = "name")
  plotly::layout(r, barmode = "overlay",
    yaxis = list(range = c(0, 1), tickvals = list(0, 0.5, 1), title = list(text = "P(< LLOQ)", font = list(size = 10)),
                 zeroline = FALSE, fixedrange = TRUE))
}

# Stack the curve plot and the rail (shared x axis). The click source of the
# main plot is kept so masking by click still works.
pd_compose <- function(p_main, rail, xlo, xhi, tickvals, ticktext, heights = c(0.86, 0.14)) {
  src <- p_main$x$source
  rail$x$source <- src   # one source for the merged figure (no 'Can only have one' warning)
  p <- plotly::subplot(p_main, rail, nrows = 2, shareX = TRUE, titleY = TRUE,
                       heights = heights, margin = 0.02)
  p$x$source <- src
  ax <- list(range = c(xlo, xhi), zeroline = FALSE, tickmode = "array",
             tickvals = as.list(tickvals), ticktext = as.list(ticktext))
  plotly::layout(p, xaxis = c(ax, list(title = "")), xaxis2 = c(ax, list(title = "Concentration")),
                 margin = list(r = 10, b = 55))
}
