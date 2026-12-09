# Tests for the low-end (dilute-end) outlier display and diagnostics in the app:
# the record read from calib_run.params, the Explore fits caption / hover / ring,
# and the two fit-diagnostics findings. Pure R (no database).
# Origin: low-end calibrator study 2026-12 (curveRcore 0.12.0, i-spi-compute 1.6.0).
library(testthat)
.le_src <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) return(invisible(source(p)))
suppressMessages(library(plotly))
if (!exists(".sc_low_end_caption")) .le_src("std_curve_view_module.R")
if (!exists(".low_end_from_rows")) .le_src("calib_data_access.R")
if (!exists("fit_diag_build")) { .le_src("fit_diagnostics_findings.R"); .le_src("fit_diagnostics_report.R") }

rows <- function(handling = "flag", dil = c(1e5, 3e5), side = c("high", "low"), masked = FALSE, na = NA_character_) {
  data.frame(handling = handling, dilution = dil, side = side, z = c(6.5, -5.1)[seq_along(dil)],
             deviation = c(0.5, -0.3)[seq_along(dil)], method = "cross_plate", masked = masked,
             guard = "none", not_assessed = na, stringsAsFactors = FALSE)
}

test_that("the stored record is read into handling / flags / not_assessed", {
  le <- .low_end_from_rows(rows())
  expect_identical(le$handling, "flag"); expect_equal(nrow(le$flags), 2L); expect_true(is.na(le$not_assessed))
  # no flags: one row with NULL flag columns
  le0 <- .low_end_from_rows(rows(dil = NA_real_, side = NA_character_))
  expect_identical(le0$handling, "flag"); expect_equal(nrow(le0$flags), 0L)
  # run before the setting / no fit
  expect_true(is.na(.low_end_from_rows(rows(handling = NA_character_, dil = NA_real_, side = NA_character_))$handling))
  expect_true(is.na(.low_end_from_rows(NULL)$handling)); expect_true(is.na(.low_end_from_rows(rows()[0, ])$handling))
  expect_identical(.low_end_from_rows(rows(dil = NA_real_, side = NA_character_, na = "fewer than 3 levels"))$not_assessed,
                   "fewer than 3 levels")
})

test_that("caption: unchanged for old runs; none / flag / mask / not assessed / fallback", {
  expect_null(.sc_low_end_caption(NULL))
  expect_null(.sc_low_end_caption(.low_end_from_rows(NULL)))
  expect_false(grepl("Low-end", .sc_response_caption(data.frame(noise_model = "constant", response_offset = 0, blank_value = 0))))
  expect_identical(.sc_low_end_caption(list(handling = "none", flags = NULL, not_assessed = NA)), "Low-end handling: none")
  c0 <- .sc_low_end_caption(.low_end_from_rows(rows(dil = NA_real_, side = NA_character_)))
  expect_match(c0, "flag .* no outlier at the dilute end")
  c1 <- .sc_low_end_caption(.low_end_from_rows(rows()))
  expect_match(c1, "2 dilute-end wells flagged, kept in the fit")
  c2 <- .sc_low_end_caption(.low_end_from_rows(rows("mask", masked = c(TRUE, FALSE))))
  expect_match(c2, "mask .* 2 dilute-end wells flagged, 1 left out of the fit")
  expect_match(.sc_low_end_caption(.low_end_from_rows(rows(dil = NA_real_, side = NA_character_, na = "too few plates"))),
               "not assessed \\(too few plates\\)")
  fb <- rows(); fb$method <- "within_curve"
  expect_match(.sc_low_end_caption(.low_end_from_rows(fb)), "within-curve check")
  expect_match(.sc_response_caption(data.frame(noise_model = "constant", response_offset = 0, blank_value = 0),
                                    .low_end_from_rows(rows())), "Low-end handling: flag")
})

test_that("flagged standard rows are matched by dilution and get a hover sentence", {
  sp <- data.frame(well = c("A1", "A2", "A3", "A4"), dilution = c(1e3, 1e5, 3e5, 9e5), stringsAsFactors = FALSE)
  lw <- .sc_low_end_rows(sp, .low_end_from_rows(rows()))
  expect_identical(lw$flagged, c(FALSE, TRUE, TRUE, FALSE))
  expect_match(lw$hover[2], "LOW-END OUTLIER \\(spike\\): 3.2.*the expected value, 6.5 robust SD")
  expect_match(lw$hover[3], "\\(dip\\): 0.5")
  expect_match(lw$hover[2], "Kept in the fit")
  lwm <- .sc_low_end_rows(sp, .low_end_from_rows(rows("mask", masked = TRUE)))
  expect_match(lwm$hover[2], "Left out of the fit")
  expect_false(any(.sc_low_end_rows(sp, NULL)$flagged))
  expect_false(any(.sc_low_end_rows(sp, .low_end_from_rows(rows(dil = NA_real_, side = NA_character_)))$flagged))
  expect_length(.sc_low_end_rows(sp[0, ], .low_end_from_rows(rows()))$flagged, 0L)
  sp2 <- data.frame(well = "A1", dilution = 1e5 * (1 + 1e-12))
  expect_true(.sc_low_end_rows(sp2, .low_end_from_rows(rows()))$flagged)
})

test_that("the run params record is parsed for the report", {
  j <- list(noise_model = "constant",
            low_end = list(handling = "flag", low_end_sd = 4, low_end_min_sd = 0.03, low_end_levels = 3,
                           low_end_min_plates = 6, rule_version = "1", n_curves = 10, n_assessed = 9,
                           flags = data.frame(curve_id = c(2, 5), dilution = 1e5, rank_dilute = 1L,
                                              side = c("high", "low"), z = c(6, -5), deviation = c(0.4, -0.3),
                                              method = "cross_plate", masked = FALSE, guard = "none"),
                           not_assessed = data.frame(curve_id = 9, reason = "no examined level")))
  m <- .fd_run_meta(as.character(jsonlite::toJSON(j, auto_unbox = TRUE)))
  expect_identical(m$low_end$handling, "flag"); expect_equal(nrow(m$low_end$flags), 2L)
  expect_identical(m$low_end$flags$curve_id, c("2", "5")); expect_identical(m$low_end$not_assessed$reason, "no examined level")
  expect_null(.fd_run_meta("{\"noise_model\":\"constant\"}")$low_end)
})
