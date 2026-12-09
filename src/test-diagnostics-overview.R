# =============================================================================
# test-diagnostics-overview.R  --  Compare fits > Diagnostics overview
# (diagnostics_overview.R). No database. The engine result comes from the
# synthetic experiment of test-fit-diagnostics-report3.R (mk_r3 / build3).
# Run from src/:  Rscript -e "setwd('src'); testthat::test_file('test-diagnostics-overview.R')"
# =============================================================================
library(testthat)
# These tests exercise the pattern engine path, which the app switches off by default (v1.12.3).
options(ispi.enable_pattern_cards = TRUE)
.do_find <- function(f) for (p in c(f, file.path("src", f))) if (file.exists(p)) return(p)
if (!exists("pattern_evaluate")) source(.do_find("pattern_engine.R"))
# the text builders (fit_diagnostics_report.R) need the findings engine; pattern_engine.R loads only the engine
if (!exists("fit_diag_notice")) { source(.do_find("fit_diagnostics_findings.R")); source(.do_find("fit_diagnostics_report.R")) }
if (!exists("fitDiagnosticsServer")) source(.do_find("fit_diagnostics_module.R"))
if (!exists("ov_long")) source(.do_find("diagnostics_overview.R"))
if (!exists("help_icon")) source(.do_find("help_utils.R"))
suppressMessages({library(shiny); library(plotly)})
if (!exists("stdCurveCompareUI")) { source(.do_find("plate_gating_module.R")); source(.do_find("std_curve_compare_module.R")) }
# generators: the definitions of the report tests (their own tests do not run)
local({
  f <- .do_find("test-pattern-engine.R"); g <- .do_find("test-fit-diagnostics-report3.R")
  for (file in c(f, g)) for (e in parse(file))
    if (is.call(e) && identical(e[[1]], as.name("<-")) && as.character(e[[2]]) %in%
        c("mk_pe", "hook_rec", "lowend_flags", "mk_pairs", "mk_r3", "build3"))
      eval(e, envir = globalenv())
})

html <- function(x) paste(as.character(x), collapse = "\n")
cells <- function(h) regmatches(h, gregexpr('<td class="ov-cell[^>]*>', h))[[1]]

rep1 <- build3()
brief1 <- rep1$patterns$brief

# a second source: the same experiment without hook / spike / pair findings, renamed
mk_two_sources <- function() {
  a <- build3(); b <- build3(hook = FALSE, noisy = FALSE)
  ren <- function(x) { if (is.data.frame(x) && "unit" %in% names(x)) x$unit <- sub("J1$", "J2", x$unit); x }
  names(b$units) <- sub("J1$", "J2", names(b$units))
  b$units <- lapply(b$units, function(u) { u$unit <- sub("J1$", "J2", u$unit); u$source <- "Plasma"; u })
  b$patterns$eval <- ren(b$patterns$eval); b$findings <- ren(b$findings)
  a$units <- lapply(a$units, function(u) { u$source <- "Serum"; u })
  a$units <- c(a$units, b$units)
  a$patterns$eval <- rbind(a$patterns$eval, b$patterns$eval)
  a$findings <- rbind(a$findings, b$findings)
  a
}

test_that("the grid is built from an engine result: plates as rows, cards as columns, by end of the curve", {
  long <- ov_long(rep1)
  expect_setequal(unique(long$curve_id), as.character(1:8))
  expect_true(all(c("P4", "P5", "L2", "P8") %in% long$col_id))
  expect_false("L1" %in% long$col_id)                       # derived card: not a column
  expect_equal(unique(long$group[long$col_id == "P4"]), "upper")
  expect_equal(unique(long$group[long$col_id == "L2"]), "lower")
  # the level of a plate is the engine's: P4 detected on all 8 plates, P5 on plate 1 only
  lv <- function(p, cid) long$level[long$col_id == p & long$curve_id == cid]
  expect_equal(lv("P4", "3"), "detected")
  expect_equal(lv("P5", "1"), "detected"); expect_equal(lv("P5", "2"), "not_detected")
  expect_equal(lv("L2", "1"), "detected"); expect_equal(lv("L2", "5"), "not_detected")
  # the key number is the one the report prints
  ev <- rep1$patterns$eval
  expect_equal(long$key[long$col_id == "P4" & long$curve_id == "3"],
               .fd_key_evidence(ev[ev$unit == ev$unit[1] & (is.na(ev$curve_id) | ev$curve_id == "3"), ], "P4"))
  # curve quality: findings that no card claims (sampler) become columns, severity mapped
  expect_true("sampler-rhat" %in% long$col_id)
  expect_equal(unique(long$group[long$col_id == "sampler-rhat"]), "quality")
  expect_equal(unique(long$level[long$col_id == "sampler-rhat"]), "indicated")   # a warning
  # a finding that a card claims is not repeated as a quality column
  expect_false("weak-standard" %in% long$col_id)
})

test_that("titles and the In brief line come from the cards, not from this file", {
  cols <- ov_columns(ov_long(rep1), brief1)
  cards <- pattern_cards()
  for (p in intersect(cols$col_id, PATTERN_IDS)) {
    expect_identical(cols$title[cols$col_id == p], cards[[p]]$title)
    expect_identical(cols$in_brief[cols$col_id == p], as.character(cards[[p]]$rows$in_brief))
  }
  h <- html(ov_grid(ov_long(rep1), cols))
  expect_match(h, "P4: Weak standard", fixed = TRUE)
  expect_match(h, "In brief: ", fixed = TRUE)
  expect_match(h, "Key number: ", fixed = TRUE)
  expect_false(grepl("Fine|fine", h))
})

test_that("not_assessed is shown distinctly (hatched, a question mark) and never as fine", {
  long <- ov_long(rep1)
  expect_true(any(long$level == "not_assessed"))            # P3 (ELISA ceiling on a bead array), P7
  cols_all <- ov_columns(long, brief1, keep_unassessed = TRUE)
  cols_default <- ov_columns(long, brief1)
  expect_true(all(c("P3", "P7") %in% cols_all$col_id))
  expect_false(any(c("P3", "P7") %in% cols_default$col_id)) # dropped by default ...
  note <- html(ov_unassessed_note(long, brief1))
  expect_match(note, "P3"); expect_match(note, "not a clean result")   # ... and named with the reason
  h <- html(ov_grid(long, cols_all))
  na_cells <- cells(h)[grepl("ov-not-assessed", cells(h))]
  expect_gt(length(na_cells), 0)
  expect_match(h, 'class="ov-cell ov-not-assessed[^"]*"[^>]*>\\?<', perl = TRUE)
  expect_false(any(grepl("ov-not-detected", na_cells)))
  expect_match(h, "Result: Not assessed (data missing)", fixed = TRUE)
  # a plate that is not_assessed in only some columns keeps the hatched cell inside an assessed column
  syn <- rep1; ev <- syn$patterns$eval
  ev$level[ev$pattern == "L3"] <- "not_assessed"
  syn$patterns$eval <- ev
  lg <- ov_long(syn)
  expect_true(all(lg$level[lg$col_id == "L3"] == "not_assessed"))
  expect_true("L3" %in% ov_columns(lg, brief1, TRUE)$col_id)
  expect_false("L3" %in% ov_columns(lg, brief1)$col_id)
})

test_that("a hand-made engine result: unit-level rows apply to every plate, curve rows only to theirs", {
  mk <- function(unit, curve, p, level, end = "upper")
    data.frame(unit = unit, curve_id = curve, pattern = p, title = paste("t", p), end = end, level = level,
               evidence_json = '{"levels_affected":2}', reason = "r", needs_missing = if (level == "not_assessed") "samples" else "",
               stringsAsFactors = FALSE)
  ev <- rbind(mk("u", NA, "P5", "detected"), mk("u", "a", "P5", "detected"),
              mk("u", NA, "P9", "indicated"),                       # unit-level only
              mk("u", NA, "L2", "not_assessed", "lower"), mk("u", NA, "L3", "not_detected", "lower"))
  rep <- list(units = list(u = list(unit = "u", method = "frequentist", curve_ids = c("a", "b"), plates = c("A", "B"),
                                     antigen = "g", feature = "f", source = "S", n_plates = 2L)),
              patterns = list(ok = TRUE, eval = ev, brief = list()), findings = NULL)
  long <- ov_long(rep)
  g <- function(p, c) long$level[long$col_id == p & long$curve_id == c]
  expect_equal(c(g("P5", "a"), g("P5", "b")), c("detected", "not_detected"))
  expect_equal(c(g("P9", "a"), g("P9", "b")), c("indicated", "indicated"))
  expect_equal(c(g("L2", "a"), g("L2", "b")), c("not_assessed", "not_assessed"))
  expect_equal(c(g("L3", "a"), g("L3", "b")), c("not_detected", "not_detected"))
  expect_equal(long$needs[long$col_id == "L2"][1], "samples")
})

test_that("several sources: a summary per source, counts per pattern per source, and a source filter", {
  rep2 <- mk_two_sources()
  long <- ov_long(rep2, source_map = function(x) toupper(x))
  expect_setequal(unique(long$source), c("SERUM", "PLASMA"))
  cn <- ov_source_counts(long)
  d <- function(s, p) cn$detected[cn$source == s & cn$col_id == p]
  expect_equal(d("SERUM", "P5"), 1L); expect_equal(d("PLASMA", "P5"), 0L)      # the difference is visible
  expect_equal(d("SERUM", "P4"), 8L); expect_equal(d("PLASMA", "P4"), 8L)
  cols <- ov_columns(long, brief1)
  s <- html(ov_source_summary(long, cols))
  expect_match(s, "SERUM"); expect_match(s, "PLASMA"); expect_match(s, "Across sources")
  expect_match(s, "P5: 1 of 8 plate fits", fixed = TRUE)
  expect_match(s, "8 plate fits", fixed = TRUE)
  expect_null(ov_source_summary(ov_long(rep1), ov_columns(ov_long(rep1), brief1)))   # one source: none
  # the grid carries a Source column only when there are several
  expect_match(html(ov_grid(long, cols)), ">Source<", fixed = TRUE)
  expect_false(grepl(">Source<", html(ov_grid(ov_long(rep1), ov_columns(ov_long(rep1), brief1))), fixed = TRUE))
  f <- ov_filter(long, "SERUM")
  expect_equal(unique(f$source), "SERUM")
  expect_true(nrow(ov_filter(long, "__all__")) == nrow(long))
  only <- ov_filter(long, "PLASMA", only_findings = TRUE)
  expect_true(all(only$row_key %in% long$row_key[long$level %in% c("detected", "indicated")]))
  v <- html(ov_view(rep2, source_map = function(x) x))
  expect_match(v, "Across sources")
})

test_that("the header is layer 1 of the report, with the same counts", {
  h <- html(ov_header(rep1))
  L1 <- .fd_layer1(rep1)
  expect_match(h, "Units assessed: 1 (8 plate fits)", fixed = TRUE)
  cnt <- sub("^- ", "", grep("^- Patterns", L1, value = TRUE))
  expect_match(h, cnt, fixed = TRUE)
  expect_match(h, fit_diag_notice(rep1)$text[1], fixed = TRUE)
  expect_match(h, "Fit diagnostics", fixed = TRUE)           # where the full report is
  expect_false(grepl("\\*\\*|##", h))
})

test_that("absent tables degrade gracefully: reasons are shown, nothing fails", {
  d <- mk_r3(frames = FALSE)
  rep <- fit_diag_build(d, list(project_id = 1, study = "S", experiment = "E"))
  v <- html(ov_view(rep))
  expect_match(v, "Not available for this experiment", fixed = TRUE)
  expect_match(v, "standard wells", fixed = TRUE)
  expect_match(v, "ov-not-assessed")                         # patterns that needed them are hatched
  long <- ov_long(rep)
  expect_true(any(long$level == "not_assessed" & nzchar(long$reason)))
  # no fits at all
  empty <- fit_diag_build(lapply(d, function(x) NULL), list())
  expect_match(html(ov_view(empty)), "No fitted curves")
  # no report yet, and a report without the engine
  expect_match(html(ov_view(NULL)), "Build overview")
  noeng <- rep1; noeng$patterns <- list(ok = FALSE, error = "boom")
  v2 <- html(ov_view(noeng))
  expect_match(v2, "sampler-rhat")                           # the fit checks still show
  nopat_noquality <- noeng; nopat_noquality$findings <- NULL
  expect_match(html(ov_view(nopat_noquality)), "could not be built", fixed = TRUE)
})

test_that("a click is wired only when asked, and carries the curve and the approach", {
  long <- ov_long(rep1); cols <- ov_columns(long, brief1)
  expect_false(grepl("setInputValue", html(ov_grid(long, cols))))
  h <- html(ov_grid(long, cols, click_id = "x-overview-cell"))
  expect_match(h, "Shiny.setInputValue(&#39;x-overview-cell&#39;, {curve_id: &#39;3&#39;, method: &#39;bayesian&#39;", fixed = TRUE)
})

test_that("the module builds the overview from injected frames and reports a clicked cell", {
  skip_if_not_installed("shiny")
  got <- NULL
  fetch <- function(pool, project, study, experiment) mk_r3()
  shiny::testServer(diagOverviewServer, args = list(pool = NULL, scope = shiny::reactive(list(project_id = 1, study = "S", experiment = "E")),
                      fetch = fetch, on_select = function(curve_id, method) got <<- c(curve_id, method)), {
    session$setInputs(build = 1)
    expect_true(is.list(session$returned$report()))
    v <- html(output$view$html)
    expect_match(v, "ov-grid"); expect_match(v, "P4: Weak standard", fixed = TRUE)
    session$setInputs(cell = list(curve_id = "4", method = "bayesian", nonce = 0.5))
    expect_equal(got, c("4", "bayesian"))
  })
  # a fetch that fails shows a message, not an error
  shiny::testServer(diagOverviewServer, args = list(pool = NULL, scope = shiny::reactive(list(project_id = 1, study = "S", experiment = "E")),
                      fetch = function(...) stop("no database")), {
    session$setInputs(build = 1)
    expect_match(html(output$view$html), "could not be built")
  })
})

test_that("Compare fits: the existing modes and their default are unchanged", {
  ui <- stdCurveCompareUI("c")
  h <- html(ui)
  # the five old choices, in order, with the same values; the default is still "plates"
  old <- c("plates", "plates_gating", "forms", "methods", "sources")
  vals <- regmatches(h, gregexpr('name="c-mode" value="[a-z_]+"', h))[[1]]
  vals <- sub('.*value="([a-z_]+)"', "\\1", vals)
  expect_equal(vals, c(old, "overview"))
  expect_match(h, 'name="c-mode" value="plates" checked', fixed = TRUE)
  # against the v1.9.0 release (before the overview existed): every old line is still there, in order, except the one
  # visibility condition that now also excludes the overview; the rest is additions
  Sys.setenv(MSYS_NO_PATHCONV = "1")
  src <- tryCatch(suppressWarnings(system2("git", c("show", "v1.9.0:src/std_curve_compare_module.R"),
                                           stdout = TRUE, stderr = FALSE)), error = function(e) NULL)
  skip_if(is.null(src) || !any(grepl("stdCurveCompareUI", src)), "tag v1.9.0 not available")
  e <- new.env(parent = globalenv()); eval(parse(text = src), envir = e)
  lines_of <- function(x) strsplit(as.character(x), "
")[[1]]
  old_l <- lines_of(e$stdCurveCompareUI("c")); new_l <- lines_of(ui)
  gone <- old_l[!old_l %in% new_l]
  expect_length(gone, 1L); expect_match(gone, "input.mode != &#39;plates_gating&#39;", fixed = TRUE)
  # the old page is a subsequence of the new one (greedy match), apart from that line
  keep <- old_l[old_l %in% new_l]; k <- 1L
  for (ln in new_l) if (k <= length(keep) && identical(ln, keep[k])) k <- k + 1L
  expect_equal(k - 1L, length(keep))
})

test_that("Compare fits server: the picker is off in the overview mode and a click opens the plate", {
  skip_if_not_installed("shiny")
  sel <- shiny::reactiveVal(NULL)
  shiny::testServer(stdCurveCompareServer,
    args = list(pool = NULL, scope = shiny::reactive(list(study = NULL, experiment = NULL, project_id = NA)),
                selected_curve = sel), {
    session$setInputs(mode = "overview")
    pk <- output$picker
    expect_false(grepl("No curves in scope", html(pk$html)))      # no picker text of the other modes
    session$setInputs(`overview-cell` = list(curve_id = "7", method = "bayesian", nonce = 1))
    expect_equal(sel()$curve_id, "7"); expect_equal(sel()$method, "bayesian")
  })
})

test_that("the help note exists, is registered and names the colours", {
  reg <- load_help_merged(file.path(dirname(.do_find("help_utils.R")), HELP_CONTENT_DIRS))
  expect_false(is.null(reg[["data.results.diagnostics_overview"]]))
  txt <- paste(readLines(.do_find("help/data/results.diagnostics_overview.md")), collapse = "\n")
  for (w in c("Not assessed", "LLOQ", "ULOQ", "Hatched grey", "Click")) expect_match(txt, w, fixed = TRUE)
})
