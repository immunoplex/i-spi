# =============================================================================
# test-stored-report.R
# Tests for stored_report.R: the report object rebuilt from stored rows, and that the existing report
# builders (text, JSON, notice, weak-standard panel) run on it.
# Run: testthat::test_file("src/test-stored-report.R")
# =============================================================================

.sr_find <- function(f) { cand <- c(f, file.path("src", f), file.path("../../", f), file.path("../../../src", f))
  h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
library(testthat); library(shiny)
for (f in c("compute_queue_view.R", "stored_diagnostics.R", "diagnostics_overview.R", "fit_diag_display.R", "stored_cards.R",
            "fit_diagnostics_report.R", "fit_diagnostics_module.R", "stored_report.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status", diagnostics_overview.R = "ov_long",
           fit_diag_display.R = "FD_PATTERN_KEYS", stored_cards.R = "sc_cards_parse", fit_diagnostics_report.R = ".fd_key_evidence",
           fit_diagnostics_module.R = "fitDiagnosticsServer", stored_report.R = "sr_rep")[[f]]
  if (!exists(chk)) { if (f == "fit_diagnostics_module.R" && !exists("help_icon")) help_icon <- function(...) NULL; source(.sr_find(f)) }
}
.test_card_frame <- function() {
  x <- jsonlite::fromJSON(.sr_find("testdata/pattern_cards.json"), simplifyVector = FALSE)
  data.frame(card_id = vapply(x, function(c) c$id, character(1)),
             card_json = vapply(x, function(c) as.character(jsonlite::toJSON(c, auto_unbox = TRUE, null = "null")), character(1)),
             stringsAsFactors = FALSE)
}
J <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null", digits = NA, dataframe = "rows"))

# one fit unit (job J1, group gA, frequentist) of three curves: 1 and 2 on plates P1 and P2, 3 on a second plate that is
# also called P2 (two plates with one name); curve 4 is a second unit (group gB).
gj <- function(unit, plates, extra = list()) J(c(list(unit = unit, method = "frequentist", job_id = "J1", model = "logistic4",
  n_plates = length(plates), plates = plates, antigen = "ag", feature = "f", source = "s1", scale = "log10", n_std = 8L, n_std_included = 8L,
  raw_range = c(10, 9000), assay = "bead", fallback = FALSE, fit_mode = "pooled", platform = "bead_array", sampler = list(n_fits = 1L, rhat_max = 1.001, converged = TRUE, hessian_condition_number = NULL),
  setting_prov = data.frame(param = c("model_form_list", "noise_model"), value = c("logistic4", "constant"), source = "default",
                            set_by = NA, set_at = NA, study_value = NA, differs = FALSE),
  tables = list(population = data.frame(term = c("mu_a", "sigma_a"), estimate = c(1, 0.1), sd = c(0.1, 0.01), q_lo = 0, q_hi = 2),
                standard_strength = data.frame(plate = plates[1], top_standard = 100, blank = 10, signal_to_blank = 10, samples = 5,
                  pct_samples_above_top = 0, plate_reads_x_higher = 5, class = "ok")),
  patterns = list(L4 = list(level = "detected", reason = "unit level", needs_missing = NULL, assess = "x", evidence = list(n_curves = 3, n_detected = 2)),
                  P1 = list(level = "not_detected", reason = "fine", assess = "x", evidence = list(n_curves = 3)))), extra))
det <- function(plate, flag = FALSE, rows = 1) J(list(plate = plate, is_fallback = FALSE, flags = character(0),
  tables = list(plate_params = data.frame(plate = rep(plate, rows), a = 1, b = 2, c = 3, d = 4, g = 1, max_rel_se = 0.1, z_a = 0, z_c = 0, z_d = 0))))
rows <- list(
  curve = data.frame(curve_id = c(1, 2, 3, 4), method = "frequentist", fit_job_id = "J1", multiplate_group_id = c("gA", "gA", "gA", "gB"),
                     detail_json = c(det("P1"), det("P2", rows = 2), det("P2", rows = 2), det("P9")), stringsAsFactors = FALSE),
  group = data.frame(multiplate_group_id = c("gA", "gB"), method = "frequentist", fit_job_id = "J1", n_curves = c(3, 1),
                     group_json = c(gj("u-A", c("P1", "P2", "P2")), gj("u-B", "P9", list(patterns = NULL))), stringsAsFactors = FALSE),
  pattern = rbind(
    data.frame(curve_id = c(1, 2), method = "frequentist", pattern = "L2", basis = "curve", level = "detected", evidence_label = "shown",
               evidence_json = c('{"robust_sd":0.4}', '{"robust_sd":0.9}'), reason = "low end noisy", needs_missing = NA, assess = "x", stringsAsFactors = FALSE),
    data.frame(curve_id = 1, method = "frequentist", pattern = "P2", basis = "curve", level = "not_detected", evidence_label = "shown",
               evidence_json = NA, reason = "fine", needs_missing = NA, assess = "x", stringsAsFactors = FALSE),
    data.frame(curve_id = 1, method = "frequentist", pattern = "L4", basis = "fit group", level = "not_assessed", evidence_label = "shown",
               evidence_json = NA, reason = "unit", needs_missing = "blank", assess = "x", stringsAsFactors = FALSE)),
  finding = rbind(
    data.frame(curve_id = c(1, 2, 3), method = "frequentist", finding = "eligibility", basis = "fit group", severity = "warn", message = "plates fail",
               evidence = "by gate", action = "check", card = NA, short_message = "Gates.", stringsAsFactors = FALSE),
    data.frame(curve_id = c(1, 2, 3), method = "frequentist", finding = "pooled-size", basis = "fit group", severity = "error", message = "big",
               evidence = "n=3", action = "split", card = "P1", short_message = "Big.", stringsAsFactors = FALSE),
    data.frame(curve_id = c(1, 2, 3, 4), method = "frequentist", finding = "scale-mixed", basis = "experiment", severity = "warn", message = "scales",
               evidence = "x", action = "unify", card = NA, short_message = "Scales.", stringsAsFactors = FALSE)),
  action = rbind(
    data.frame(curve_id = c(1, 2, 3), method = "frequentist", priority = 2, action = "split the fit", basis = "fit group", why = "size", stringsAsFactors = FALSE),
    data.frame(curve_id = c(1, 4), method = "frequentist", priority = 0, action = "one scale", basis = "experiment", why = "mixed", stringsAsFactors = FALSE)))
sd <- list(runs = list(current = data.frame(run_id = 1, rule_version = "cards-1.1", created_at = as.POSIXct("2026-12-15 10:00:00", tz = "UTC"),
                                            available_json = '{"fit":true,"samples":false}', stringsAsFactors = FALSE)),
           text = list(headline = "Checked", detail = "", severity = "ok"))
cards <- data.frame(card_id = c("L2", "L4", "P1"), card_end = c("lower", "lower", "upper"), title = c("Noisy low end", "Blank spread", "Plateau"),
                    in_brief = "b", summary = "s", first_check = "c", stringsAsFactors = FALSE)
rep <- sr_rep(sd, rows, cards, list(project_id = 1, study = "S", experiment = "E"))

test_that("units are rebuilt: one per group, curves, plates, tables and settings", {
  expect_setequal(names(rep$units), c("u-A", "u-B"))
  u <- rep$units[["u-A"]]
  expect_identical(u$curve_ids, c("1", "2", "3")); expect_identical(u$method, "frequentist"); expect_identical(u$n_plates, 3L)
  expect_true(all(c("population", "plate_params", "standard_strength") %in% names(u$tables)))
  expect_identical(names(u$tables$population), c("term", "estimate", "sd", "q_lo", "q_hi"))      # the writer's column order
  expect_identical(names(u$settings), c("model_form_list", "noise_model"))                      # names come back from the provenance
  expect_identical(u$settings[["noise_model"]], "constant")
  expect_true(is.na(u$sampler$hessian_condition_number))                                          # JSON null -> NA
  expect_identical(names(u$sampler), intersect(SR_SAMPLER, names(u$sampler)))                    # the writer's order
})

test_that("two plates with one name: the table keeps each row once, not once per curve", {
  pp <- rep$units[["u-A"]]$tables$plate_params
  expect_equal(nrow(pp), 3L)            # P1 once, P2's two rows (the slice of its first curve), not 1 + 2 + 2
  expect_equal(sum(pp$plate == "P2"), 2L)
})

test_that("findings and strategy are folded back to one per unit and one per experiment", {
  f <- rep$findings
  expect_equal(sum(f$unit == "(experiment)"), 1L)
  expect_equal(sum(f$unit == "u-A"), 2L); expect_equal(sum(f$unit == "u-B"), 0L)
  fa <- rep$units[["u-A"]]$findings
  expect_identical(fa$finding, c("pooled-size", "eligibility"))      # most severe first
  expect_identical(fa$card, c("P1", ""))                              # no card is "", as the report expects
  s <- rep$strategy
  expect_equal(sum(s$unit == "(experiment)"), 1L); expect_equal(sum(s$unit == "u-A"), 1L)
})

test_that("pattern results: fired curve rows, the unit's own rows from the group, titles from the cards", {
  e <- rep$patterns$eval
  expect_true(rep$patterns$ok)
  expect_setequal(e$pattern[!is.na(e$curve_id)], "L2")                # not_detected and copied rows are not curve rows
  un <- e[is.na(e$curve_id) & e$unit == "u-A", ]
  expect_identical(un$level[un$pattern == "L4"], "detected")
  expect_match(un$evidence_json[un$pattern == "L4"], "n_detected")
  expect_identical(un$needs_missing[un$pattern == "L4"], "")
  expect_identical(e$title[e$pattern == "L2"][1], "Noisy low end")
  expect_identical(rep$patterns$rule_version, "cards-1.1")
  expect_identical(rep$patterns$brief$L2$title, "Noisy low end")
  expect_identical(rep$available, c(fit = TRUE, samples = FALSE))
})

test_that("the existing report builders run on it", {
  txt <- fit_diag_report_text(rep)
  expect_true(is.character(txt) && nzchar(txt))
  expect_match(txt, "u-A"); expect_match(txt, "pooled-size")
  expect_true(nzchar(as.character(fit_diag_report_json(rep))))
  n <- fit_diag_notice(rep); expect_false(is.null(n)); expect_identical(n$severity, "error")
  expect_s3_class(rep$weak_standard, "data.frame")
})

test_that("a run with no units gives an empty report, not an error", {
  r <- sr_rep(sd, list(curve = data.frame(), group = data.frame()), cards)
  expect_length(r$units, 0)
})

test_that("sr_build stops with the stored status in words when there is no current check", {
  orig <- stored_diagnostics
  assign("stored_diagnostics", function(...) list(runs = list(current = NULL),
    text = list(headline = "Not checked yet", detail = "Run the check.")), envir = globalenv())
  on.exit(assign("stored_diagnostics", orig, envir = globalenv()))
  expect_error(sr_build(NULL, list(project_id = 1, study = "S", experiment = "E")), "Not checked yet")
})

test_that("the module builds the report from the injected stored builder when Build is pressed", {
  got <- 0L
  testServer(fitDiagnosticsServer, args = list(scope = reactive(list(project_id = 1, study = "S", experiment = "E")), pool = NULL,
      build_report = function(pool, s) { got <<- got + 1L; rep }), {
    session$setInputs(build = 1)
    expect_equal(got, 1L); expect_false(is.null(session$returned$report()))
  })
})

# ---- the report text, JSON and LLM export on the rebuilt report ----------------------------
sec <- function(txt, from, to = NULL) {
  L <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  a <- grep(from, L, fixed = TRUE)[1]
  b <- if (is.null(to)) length(L) + 1L else grep(to, L, fixed = TRUE)[1]
  L[a:(b - 1L)]
}

test_that("layer 1 is at most 12 lines and states units, severities, pattern counts and versions", {
  txt <- fit_diag_report_text(rep)
  l1 <- sec(txt, "## Layer 1.", "## Layer 2.")
  expect_lte(length(l1), 12L)
  j <- paste(l1, collapse = "\n")
  expect_match(j, "Units assessed: 2")
  expect_match(j, "Findings: \\d+ error, \\d+ warn, \\d+ info")
  expect_match(j, "pattern rules cards-1.1")
  expect_true(all(nchar(l1) < 260))
})

test_that("layer 2 lists the patterns that fired, each with its level and card id", {
  l2 <- sec(fit_diag_report_text(rep), "## Layer 2.", "## Layer 3.")
  tab <- l2[grepl("^\\| (P|L)[0-9]+ ", l2)]
  expect_true(any(grepl("^\\| L4 ", tab)))
  expect_false(any(grepl("^\\| P2 ", tab)))                       # not detected: not listed
  expect_true(all(grepl("\\| (detected|indicated) \\|", tab)))
})

test_that("the JSON keeps the report keys and adds patterns, rule versions and card ids", {
  j <- jsonlite::fromJSON(as.character(fit_diag_report_json(rep)))
  for (k in c("scope", "generated", "severity", "findings", "strategy", "weak_standard", "units", "patterns", "pattern_summary",
              "rule_versions", "card_ids"))
    expect_true(k %in% names(j), info = k)
  expect_identical(j$rule_versions$pattern_rules, "cards-1.1")
  expect_identical(j$rule_versions$report, FD_REPORT_VERSION)
  expect_true("card" %in% names(j$findings))
})

test_that("the LLM export has the card text of each fired pattern and not of the others", {
  cards <- sc_cards_parse(.test_card_frame())
  llm <- fit_diag_report_llm(rep, cards = cards)
  expect_length(llm, 1L)
  cnt <- function(s) sum(gregexpr(s, llm, fixed = TRUE)[[1]] > 0)
  expect_equal(cnt(cards$L4$signature), 1L)
  expect_equal(cnt(cards$P1$signature), 0L)
  noc <- fit_diag_report_llm(rep, cards = NULL)
  expect_equal(sum(gregexpr(cards$L4$signature, noc, fixed = TRUE)[[1]] > 0), 0L)
  expect_match(noc, "full cards were not included")
})
