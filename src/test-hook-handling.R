# Tests for the hook (prozone) handling setting in the app: the Compute-fits
# choice -> job parameter, the curve view's Parameters tab caption, the plot
# style for automatically masked standards, and the numeric range of settings
# controls (hook_mask_sd 0.5-5, hook_mask_max_levels 0-10).
# Origin: upper-asymptote study 2026-11 (i-spi-compute 1.4.0, curveRcore 0.9.0).
library(testthat)
.hk_src <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) return(invisible(source(p)))
suppressMessages(library(plotly))
if (!exists(".sc_hook_caption")) .hk_src("std_curve_view_module.R")
if (!exists("hook_handling_param")) .hk_src("std_curve_calc_module.R")
if (!exists("numeric_control_range")) .hk_src("settings_cascade_ui.R")

test_that("Compute fits sends hook_handling only for an explicit choice", {
  expect_null(hook_handling_param("settings"))          # cascade decides
  expect_null(hook_handling_param(NULL))
  expect_null(hook_handling_param("reflect"))
  expect_identical(hook_handling_param("mask"), "mask")
  expect_identical(hook_handling_param("correct"), "correct")
  expect_identical(hook_handling_param("none"), "none")
  expect_identical(unname(HOOK_HANDLING_CHOICES[1]), "settings")
})

resp <- function(...) {
  base <- data.frame(noise_model = "constant", response_offset = 0, blank_value = 0,
                     blank_option = NA_character_, hook_handling = NA_character_,
                     hook_detected = NA, hook_n_affected = NA_integer_, hook_n_masked = NA_integer_,
                     hook_unresolved = NA, hook_guard = NA_character_, hook_max_drop_sd = NA_real_,
                     stringsAsFactors = FALSE)
  a <- list(...); for (k in names(a)) base[[k]] <- a[[k]]
  base
}

test_that("Parameters caption: runs before the setting are unchanged", {
  old <- data.frame(noise_model = "constant", response_offset = 0, blank_value = 0)
  expect_null(.sc_hook_caption(old))
  expect_null(.sc_hook_caption(resp()))
  expect_null(.sc_hook_caption(NULL))
  expect_false(grepl("Hook", .sc_response_caption(old)))
})

test_that("Parameters caption names the hook handling and what was masked", {
  expect_match(.sc_response_caption(resp(hook_handling = "correct")), "prozone correction \\(legacy\\)")
  expect_match(.sc_hook_caption(resp(hook_handling = "none")), "Hook handling: none")
  expect_match(.sc_hook_caption(resp(hook_handling = "mask", hook_detected = FALSE)), "no hook detected")
  # no per-curve row recorded (runs of i-spi-compute 1.4.0 kept one group's rows)
  expect_identical(.sc_hook_caption(resp(hook_handling = "mask")), "Hook handling: mask")
  cap <- .sc_hook_caption(resp(hook_handling = "mask", hook_detected = TRUE, hook_n_affected = 2L,
                               hook_n_masked = 2L, hook_unresolved = FALSE, hook_guard = "none",
                               hook_max_drop_sd = 7.46))
  expect_match(cap, "hook detected, 2 standard levels masked automatically")
  expect_match(cap, "peak drop 7.5 noise SD")
  expect_false(grepl("UNRESOLVED", cap))
  one <- .sc_hook_caption(resp(hook_handling = "mask", hook_detected = TRUE, hook_n_affected = 1L,
                               hook_n_masked = 1L, hook_unresolved = FALSE))
  expect_match(one, "1 standard level masked")
  un <- .sc_hook_caption(resp(hook_handling = "mask", hook_detected = TRUE, hook_n_affected = 3L,
                              hook_n_masked = 2L, hook_unresolved = TRUE, hook_guard = "cap"))
  expect_match(un, "HOOK UNRESOLVED: 2 of 3 hooked levels masked \\(masking cap\\)")
  un2 <- .sc_hook_caption(resp(hook_handling = "mask", hook_detected = TRUE, hook_n_affected = 3L,
                               hook_n_masked = 1L, hook_unresolved = TRUE, hook_guard = "min_levels"))
  expect_match(un2, "too few levels would remain")
})

test_that("automatically masked standards have their own legend entry and symbol", {
  expect_identical(SC_HOOK_STYLE$label, "Standard (masked: hook)")
  expect_identical(SC_HOOK_STYLE$symbol, "triangle-down-open")
  expect_false(SC_HOOK_STYLE$symbol %in% c("circle", "circle-open"))   # manual masks / fit points
})

test_that("numeric settings controls take their range from param_choices_list", {
  expect_equal(numeric_control_range("0.5,5"), c(0.5, 5))
  expect_equal(numeric_control_range("0,10"), c(0, 10))
  expect_equal(numeric_control_range("NA,Inf"), c(NA_real_, NA_real_))
  expect_equal(numeric_control_range(NA), c(NA_real_, NA_real_))
  expect_equal(numeric_control_range(""), c(NA_real_, NA_real_))
  expect_equal(numeric_control_range("a,b,c"), c(NA_real_, NA_real_))
  html <- as.character(.value_control(shiny::NS("x"), list(
    param_name = "hook_mask_sd", effective_text = "1", param_control_type = "numericInput",
    param_choices_list = "0.5,5", param_data_type = "numeric")))
  expect_match(html, 'step="any"'); expect_match(html, 'min="0.5"'); expect_match(html, 'max="5"')
  html2 <- as.character(.value_control(shiny::NS("x"), list(
    param_name = "hook_mask_max_levels", effective_text = "0", param_control_type = "numericInput",
    param_choices_list = "0,10", param_data_type = "integer")))
  expect_match(html2, 'step="1"')
  html3 <- as.character(.value_control(shiny::NS("x"), list(
    param_name = "upper_bc_threshold", effective_text = "50", param_control_type = "numericInput",
    param_choices_list = "NA,Inf", param_data_type = "numeric")))
  expect_false(grepl("min=|max=", html3))
})
