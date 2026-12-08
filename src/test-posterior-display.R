# =============================================================================
# test-posterior-display.R
# -----------------------------------------------------------------------------
# The prior-based (posterior) layers of Explore fits: pure functions in
# posterior_display.R (no Shiny, no database). Run from src/:
#   Rscript -e "setwd('src'); testthat::test_file('test-posterior-display.R')"
# =============================================================================
library(testthat)
suppressMessages(library(plotly))
.pd_find <- function(f) for (p in c(f, file.path("src", f))) if (file.exists(p)) return(p)
if (!exists("pd_prepare")) source(.pd_find("posterior_display.R"))
if (!exists("load_help_merged")) source(.pd_find("help_utils.R"))

# n samples, all at dilution factor 10 (final = 10^predicted * 10), status ok.
mk_smp <- function(n = 6, ...) {
  pred <- seq(-2, 2, length.out = n)
  fin <- 10^pred * 10
  d <- data.frame(sampleid = paste0("S", seq_len(n)), well = paste0("A", seq_len(n)), dilution = "10",
    predicted_concentration = pred, final_concentration = fin,
    post_mean = fin, post_mean_below_lloq = NA_real_, post_q_lo = fin * 0.5, post_q_med = fin,
    post_q_hi = fin * 2, post_p_below_lloq = 0.1, post_status = "ok", prior_source = "fitted",
    prior_location = 0, prior_sd = 1, prior_zero_prob = 0.05, noise_factor = 1.5,
    stringsAsFactors = FALSE)
  extra <- list(...)
  for (nm in names(extra)) d[[nm]] <- extra[[nm]]
  d
}
mk_grid <- function() {
  g <- data.frame(log10_concentration = seq(-3, 3.5, length.out = 100))
  g$predicted_response <- 0.2 + 3 / (1 + 10^((0.5 - g$log10_concentration) * 1.1)); g
}
built <- function(p) plotly_build(p)$x$data

test_that("posterior columns absent or all NA: nothing to show, nothing breaks", {
  expect_false(pd_has_posterior(NULL))
  expect_false(pd_has_posterior(data.frame()))
  classic <- mk_smp()[, c("sampleid", "well", "dilution", "predicted_concentration", "final_concentration")]
  expect_false(pd_has_posterior(classic))
  expect_length(pd_notes(classic), 0)
  na <- mk_smp(post_status = NA_character_)
  expect_false(pd_has_posterior(na))
  pr <- pd_prepare(classic)
  expect_false(any(pr$drawn))
  expect_equal(nrow(pr), nrow(classic))
  expect_true(pd_has_posterior(mk_smp()))
})

test_that("classic data: the layer function leaves the plot object untouched", {
  classic <- mk_smp()[, c("sampleid", "dilution", "predicted_concentration", "final_concentration")]
  pr <- pd_prepare(classic)
  p0 <- plot_ly() |> add_lines(x = 1:3, y = 1:3)
  expect_identical(pd_add_layers(p0, pr, pd_hover(classic, pr), mk_grid(), -3, 3.5), p0)
  # and the module guards its classic sample traces so Classic / Both draw them as before
  src <- paste(readLines(.pd_find("std_curve_view_module.R"), warn = FALSE), collapse = "\n")
  expect_match(src, 'nrow(smp_df) && view != "posterior"', fixed = TRUE)
  expect_match(src, 'estimate_view <- shiny::reactive', fixed = TRUE)
})

test_that("dilution factor comes from final / 10^predicted, with a fallback for censored samples", {
  s <- mk_smp(4)
  expect_equal(pd_dilution_factor(s), rep(10, 4))
  s$predicted_concentration[2] <- NA; s$final_concentration[2] <- NA
  expect_equal(pd_dilution_factor(s)[2], 10)      # same dilution label
  s2 <- mk_smp(3); s2$predicted_concentration <- NA_real_
  expect_true(all(is.na(pd_dilution_factor(s2))))
})

test_that("values are placed on the curve scale: log10(posterior / dilution factor)", {
  s <- mk_smp(5)
  pr <- pd_prepare(s)
  expect_true(all(pr$drawn))
  expect_equal(pr$x_med, s$predicted_concentration)            # median == final here
  expect_equal(pr$x_lo, s$predicted_concentration + log10(0.5))
  expect_equal(pr$x_hi, s$predicted_concentration + log10(2))
})

test_that("status handling: only 'ok' samples with a prior are drawn", {
  s <- mk_smp(6)
  s$post_status <- c("ok", "above_standards", "no_lloq", "no_data", "ok", "ok")
  s$prior_source[5] <- "none"
  s$post_q_med[6] <- NA
  pr <- pd_prepare(s)
  expect_equal(pr$drawn, c(TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))
  expect_equal(pr$reason[2:3], c("above_standards", "no_lloq"))
  expect_match(pr$reason[5], "none")
  nt <- pd_notes(s)
  ids <- vapply(nt, function(x) x$id, "")
  expect_true(all(c("above_standards", "no_lloq", "no_prior") %in% ids))
  expect_match(nt[[which(ids == "above_standards")]]$text, "1 sample read above")
})

test_that("interval ends: zero lower end and open upper end are flagged", {
  s <- mk_smp(3)
  s$post_q_lo[1] <- 0; s$post_q_hi[2] <- NA
  pr <- pd_prepare(s)
  expect_equal(pr$lo_zero, c(TRUE, FALSE, FALSE)); expect_equal(pr$hi_open, c(FALSE, TRUE, FALSE))
  expect_true(is.na(pr$x_lo[1])); expect_true(is.na(pr$x_hi[2]))
  s$post_q_med[3] <- 0; s$post_q_lo[3] <- 0
  expect_true(pd_prepare(s)$zero_med[3])
  expect_match(pd_hover(s, pd_prepare(s))[1], "\\[0, ")
  expect_match(pd_hover(s, pd_prepare(s))[2], "open above")
})

test_that("flat-prior groups are detected at the fit bound and noted in plain language", {
  expect_equal(PD_FLAT_SD, 2.99)
  ids <- function(s) vapply(pd_notes(s), function(x) x$id, "")
  expect_true("flat_prior" %in% ids(mk_smp(prior_sd = 3)))
  expect_true("flat_prior" %in% ids(mk_smp(prior_sd = 2.99)))
  expect_false("flat_prior" %in% ids(mk_smp(prior_sd = 2.9)))
  expect_false("flat_prior" %in% ids(mk_smp(prior_sd = 0.8)))
  nt <- pd_notes(mk_smp(prior_sd = 3))
  tx <- nt[[1]]$text
  expect_equal(nt[[1]]$help, "compute.standard_curve.posterior_flat_prior")
  expect_match(tx, "whole range"); expect_match(tx, "above the top of the curve")
  expect_match(tx, "little extra help"); expect_match(tx, "not wrong")
  expect_match(tx, "no more informative|not be read as more informative")
  expect_false(grepl("prior_sd|log10|lognormal|posterior", tx))   # no jargon
  expect_match(PD_FLAT_PRIOR_SUBTITLE, "Flat prior")
})

test_that("a noise factor at the cap gets its own short note", {
  ids <- function(s) vapply(pd_notes(s), function(x) x$id, "")
  expect_true("high_noise" %in% ids(mk_smp(noise_factor = 7)))
  expect_true("high_noise" %in% ids(mk_smp(noise_factor = 6.9)))
  expect_false("high_noise" %in% ids(mk_smp(noise_factor = 4)))
  expect_false("high_noise" %in% ids(mk_smp(noise_factor = 6.8)))
  expect_equal(PD_NOISE_CAP, 7)
  expect_match(pd_notes(mk_smp(noise_factor = 7))[[1]]$text, "scatter much more than the standards")
})

test_that("prior-dominated rule: default prior, or high P(< LLOQ) with an interval spanning the LLOQ", {
  expect_equal(PD_DOM_P_BELOW, 0.8)
  # default prior: all drawn samples
  expect_true(all(pd_prepare(mk_smp(4, prior_source = "default"), lloq_log10 = 0)$dominated))
  s <- mk_smp(4)                     # curve x = -2 .. 2 (step 4/3), LLOQ at x = 0
  s$post_p_below_lloq <- c(0.95, 0.95, 0.95, 0.2)
  s$post_q_lo <- 0; s$post_q_hi <- s$final_concentration * 100       # spans x = 0 for the low ones only if q_hi/10 > 1
  pr <- pd_prepare(s, lloq_log10 = 0)
  # sample 1: x_hi = -2 + 2 = 0 (not above 0) -> does not span; sample 2: x_hi = -0.67+2 > 0 -> spans
  expect_equal(pr$dominated, c(FALSE, TRUE, TRUE, FALSE))
  # an interval entirely below the LLOQ is not dominated even with p = 1
  s2 <- mk_smp(2); s2$post_p_below_lloq <- 1; s2$post_q_lo <- 0; s2$post_q_hi <- s2$final_concentration * 1.1
  expect_false(any(pd_prepare(s2, lloq_log10 = 5)$dominated))
  # open upper end spans; no LLOQ -> only the default-prior route applies
  s3 <- mk_smp(1); s3$post_p_below_lloq <- 0.9; s3$post_q_lo <- 0; s3$post_q_hi <- NA
  expect_true(pd_prepare(s3, lloq_log10 = 0)$dominated)
  expect_false(pd_prepare(s3, lloq_log10 = NA)$dominated)
  # not drawn -> never dominated
  s4 <- mk_smp(1, post_status = "above_standards", prior_source = "default")
  expect_false(pd_prepare(s4)$dominated)
  expect_match(PD_DOMINATED_RULE, "80%")
})

test_that("layers: diamonds with interval bars; the 'mostly prior' marker is filled with a cross, never open", {
  s <- mk_smp(6); s$prior_source[1:2] <- "default"
  pr <- pd_prepare(s, 0)
  p <- pd_add_layers(plot_ly(), pr, pd_hover(s, pr), mk_grid(), -3, 3.5)
  d <- built(p)
  expect_length(d, 2)
  nm <- vapply(d, function(t) t$name, "")
  expect_equal(nm, c("Prior-based (median, 95% interval)", "Prior-based, mostly prior (cross)"))
  sym <- vapply(d, function(t) as.character(t$marker$symbol)[1], "")
  expect_false(any(grepl("open", sym)))
  expect_match(sym[2], "cross")
  expect_equal(sum(vapply(d, function(t) length(t$x), 1L)), 6)
  # interval bar: positive arrays in x units, lower arm = x - lower end
  e <- d[[1]]$error_x
  expect_false(e$symmetric)
  expect_true(all(unlist(e$array) >= 0)); expect_true(all(unlist(e$arrayminus) >= 0))
  expect_equal(unlist(e$arrayminus)[1], log10(2), tolerance = 1e-6)   # x - (x + log10 .5) = log10 2
  # y lies on the fitted curve
  g <- mk_grid()
  expect_equal(as.numeric(d[[1]]$y), approx(g$log10_concentration, g$predicted_response, xout = d[[1]]$x)$y)
})

test_that("layers: zero lower end goes to the left gutter, open upper end to the right edge", {
  s <- mk_smp(2); s$post_q_lo[1] <- 0; s$post_q_hi[2] <- NA
  pr <- pd_prepare(s)
  d <- built(pd_add_layers(plot_ly(), pr, pd_hover(s, pr), mk_grid(), -3, 3.5))[[1]]
  xz <- pd_x_zero(-3, 3.5)
  expect_equal(d$x[1] - unlist(d$error_x$arrayminus)[1], xz)
  expect_equal(d$x[2] + unlist(d$error_x$array)[2], 3.5)
})

test_that("rail: one bar per drawn sample, height and colour carry P(< LLOQ)", {
  s <- mk_smp(4); s$post_p_below_lloq <- c(1, 0.5, 0.1, NA); s$post_status[3] <- "above_standards"
  pr <- pd_prepare(s, -1)
  r <- built(pd_rail(pr, pd_hover(s, pr), -3, 3.5, lloq_log10 = -1))
  bar <- r[[which(vapply(r, function(t) t$type, "") == "bar")]]
  expect_equal(as.numeric(unlist(bar$y)), c(1, 0.5))            # sample 3 not drawn, sample 4 has no probability
  expect_length(unique(unlist(bar$marker$color)), 2)
  expect_true(any(vapply(r, function(t) identical(t$name, "LLOQ"), TRUE)))
  # no drawn sample: an empty rail, no error
  expect_silent(pd_rail(pd_prepare(mk_smp(2, post_status = "no_lloq")), character(0), -3, 3.5))
})

test_that("compose: curve above the rail on one x axis; click source kept", {
  s <- mk_smp(5); pr <- pd_prepare(s, 0)
  p <- plot_ly(source = "my_curve_plot") |> add_lines(x = c(-3, 3), y = c(0, 1))
  p <- pd_add_layers(p, pr, pd_hover(s, pr), mk_grid(), -3, 3.5)
  expect_silent(q <- pd_compose(p, pd_rail(pr, pd_hover(s, pr), -3, 3.5, 0), -3, 3.5, -3:3, as.character(10^(-3:3))))
  b <- plotly_build(q)
  expect_equal(b$x$source, "my_curve_plot")
  expect_equal(b$x$layout$xaxis$range, c(-3, 3.5)); expect_equal(b$x$layout$xaxis2$range, c(-3, 3.5))
  expect_true(!is.null(b$x$layout$yaxis2))
  expect_lt(b$x$layout$yaxis2$domain[2], b$x$layout$yaxis$domain[1] + 1e-9)   # rail is below the curve
})

test_that("the two new help notes are registered and carry the required content", {
  reg <- load_help_merged(file.path(dirname(.pd_find("help_utils.R")), HELP_CONTENT_DIRS))
  for (id in c("compute.standard_curve.posterior_view", "compute.standard_curve.posterior_flat_prior")) {
    expect_false(is.null(reg[[id]]), info = id)
    expect_true(nzchar(reg[[id]]$body), info = id)
  }
  flat <- gsub("\\s+", " ", paste(reg[["compute.standard_curve.posterior_flat_prior"]]$body,
                reg[["compute.standard_curve.posterior_flat_prior"]]$more))
  expect_match(flat, "lower limit of quantification")
  expect_match(flat, "eight orders of magnitude")
  expect_match(flat, "5%")
  view <- gsub("\\s+", " ", paste(reg[["compute.standard_curve.posterior_view"]]$body, reg[["compute.standard_curve.posterior_view"]]$more))
  expect_match(view, "cross"); expect_match(view, "mostly on the prior")
})
