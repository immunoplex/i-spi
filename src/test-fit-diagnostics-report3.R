# =============================================================================
# test-fit-diagnostics-report3.R  --  the three-layer fit-diagnostics report, the
# short notice, the LLM export and the three fetches added in Phase 2c (pure R).
# Run from src/:  Rscript -e "setwd('src'); testthat::test_file('test-fit-diagnostics-report3.R')"
#
# Synthetic data: mk_r3() takes the experiment generator of the pattern-engine
# tests (mk_pe: plates, standard wells, blanks, strength rows) and adds the three
# frames the report now fetches (std_wells, samples, diagnostics) plus a noisy
# sampler, so that several patterns and several ordinary findings fire at once.
# =============================================================================
library(testthat)
# These tests exercise the pattern engine path, which the app switches off by default (v1.12.3).
options(ispi.enable_pattern_cards = TRUE)
if (!exists("pattern_evaluate")) {
  root <- c(".", "src", "..", "../src")
  hit  <- root[file.exists(file.path(root, "pattern_engine.R"))][1]
  if (is.na(hit)) stop("cannot find src/ -- run from the repo root")
  source(file.path(hit, "pattern_engine.R"))
}
# the text builders (fit_diagnostics_report.R) need the findings engine; pattern_engine.R loads only the engine
if (!exists("fit_diag_notice")) {
  root <- c(".", "src", "..", "../src")
  hit  <- root[file.exists(file.path(root, "fit_diagnostics_report.R"))][1]
  source(file.path(hit, "fit_diagnostics_findings.R")); source(file.path(hit, "fit_diagnostics_report.R"))
}
if (!exists("fitDiagnosticsServer")) {
  root <- c(".", "src", "..", "../src")
  source(file.path(root[file.exists(file.path(root, "fit_diagnostics_module.R"))][1], "fit_diagnostics_module.R"))
}
# generators of the engine tests (their definitions only; the tests of that file do not run)
local({
  f <- c("test-pattern-engine.R", "src/test-pattern-engine.R")
  f <- f[file.exists(f)][1]
  for (e in parse(f))
    if (is.call(e) && identical(e[[1]], as.name("<-")) && as.character(e[[2]]) %in% c("mk_pe", "hook_rec", "lowend_flags", "mk_pairs"))
      eval(e, envir = globalenv())
})

# One fit unit of 8 plates: weak standard (P4), a shallow hook on plate 1 (P5), a dilute-end
# spike on plate 1 (L2), 12 sample pairs of which half disagree (P8), a noisy sampler.
mk_r3 <- function(frames = TRUE, hook = TRUE, noisy = TRUE) {
  x <- mk_pe(n = 8L, n_above = 12L, headroom = 20,
             hook = if (hook) hook_rec(n = 8L, curve = 1L, depth = 1L) else NULL,
             low_end = if (hook) list(flags = lowend_flags(curve = 1L, side = "high")) else NULL)
  x <- mk_pairs(x, n_pairs = 12L, n_flag = if (hook) 6L else 0L)
  if (noisy) { x$d$diag$rhat_max <- 1.03; x$d$diag$ess_bulk_min <- 250 }
  d <- c(x$d, x$extra)
  if (!frames) for (k in c("std_wells", "samples", "diagnostics")) d[k] <- list(NULL)
  d
}
build3 <- function(...) fit_diag_build(mk_r3(...), list(project_id = 17, study = "S", experiment = "E"))

# the pieces of the Markdown
sec <- function(txt, from, to = NULL) {
  L <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  a <- grep(from, L, fixed = TRUE)[1]
  b <- if (is.null(to)) length(L) + 1L else grep(to, L, fixed = TRUE)[1]
  L[a:(b - 1L)]
}
fired_of <- function(rep) {
  ev <- rep$patterns$eval
  u <- ev[is.na(ev$curve_id) & ev$level %in% c("detected", "indicated") & ev$pattern != "L1", ]
  unique(u$pattern)
}
count_of <- function(txt, s) { m <- gregexpr(s, txt, fixed = TRUE)[[1]]; sum(m > 0) }

test_that("the three missing frames are fetched, each wrapped so one failure never blocks the rest", {
  calls <- character(0)
  fake <- function(nm) { force(nm); function(...) { calls <<- c(calls, nm); if (nm == "fetch_calib_samples_scoped") stop("table missing"); data.frame(x = 1) } }
  env <- new.env(parent = globalenv())
  for (f in c("fetch_calib_standards_scoped", "fetch_calib_samples_scoped", "fetch_calib_diagnostics_scoped"))
    assign(f, fake(f), envir = env)
  boom <- function(...) stop("not here")
  for (f in c(".calib_q", "fetch_curve_lookup_scoped", "resolve_settings_scoped", "export_settings_scoped", "fetch_raw_header",
              "fetch_calib_standards_summary_scoped", "fetch_calib_standards_hook_scoped", "fetch_calib_standard_strength_scoped",
              "fetch_calib_blanks_summary_scoped", "fetch_calib_fit_scoped", "fetch_calib_fit_diag_scoped", "fetch_calib_hyperparam_scoped",
              "fetch_calib_param_scoped", "fetch_calib_gate_scoped", "fetch_calib_loo_scoped", "fetch_calib_run_scoped"))
    assign(f, boom, envir = env)
  fn <- fit_diag_fetch; environment(fn) <- env
  d <- suppressWarnings(suppressMessages(fn(NULL, 17, "S", "E")))
  expect_true(all(c("std_wells", "samples", "diagnostics") %in% names(d)))
  expect_s3_class(d$std_wells, "data.frame"); expect_s3_class(d$diagnostics, "data.frame")
  expect_null(d$samples)                                   # the failed one is NULL, the others survive
  expect_setequal(calls, c("fetch_calib_standards_scoped", "fetch_calib_samples_scoped", "fetch_calib_diagnostics_scoped"))
})

test_that("with the frames the engine runs on them; the report has three layers in order", {
  rep <- build3()
  expect_true(isTRUE(rep$patterns$ok))
  expect_true(all(c("P4", "P5", "P8", "L2") %in% fired_of(rep)))
  txt <- fit_diag_report_text(rep)
  pos <- vapply(c("## Layer 1. Verdict and counts", "## Layer 2. Patterns", "## Layer 3. Detail"),
                function(h) regexpr(h, txt, fixed = TRUE)[1], numeric(1))
  expect_true(all(pos > 0)); expect_true(!is.unsorted(pos, strictly = TRUE))
  # the old preamble and the weak-standard text live in the appendix, under 'How to read this report'
  hr <- regexpr("### How to read this report", txt, fixed = TRUE)[1]
  expect_true(hr > pos[3])
  for (frag in c("A *fit unit* is one (multiplate group, job)", "Thresholds used by the automated assessment",
                 "is MEASURED from calib_standards", "Settings cascade study < experiment", "Not available here: the data-adaptive priors"))
    expect_true(grepl(frag, txt, fixed = TRUE), info = frag)
  expect_true(regexpr(FD_WEAK_STANDARD_TEXT, txt, fixed = TRUE)[1] > hr)
  expect_true(grepl("FD_SETTINGS", txt, fixed = TRUE))
})

test_that("layer 1 is at most 12 lines and states units, severities, pattern counts, actions and versions", {
  rep <- build3()
  txt <- fit_diag_report_text(rep)
  l1 <- sec(txt, "## Layer 1.", "## Layer 2.")
  expect_lte(length(l1), 12L)
  j <- paste(l1, collapse = "\n")
  expect_match(j, "Units assessed: 1 \\(8 plate fits\\)")
  expect_match(j, "Findings: \\d+ error, \\d+ warn, \\d+ info")
  expect_match(j, "\\d+ detected, \\d+ indicated, \\d+ not detected, \\d+ not assessed")
  expect_match(j, "4 patterns need attention: P4 x 8, P5 x 1, P8 x 1, L2 x 1")
  expect_match(j, "Most important actions")
  expect_lte(sum(grepl("^  [123]\\. ", l1)), 3L)
  expect_match(j, "report format fit-diagnostics-report/3.0; pattern rules cards-1.0")
  # actions are short sentences, not the long strategy paragraphs
  expect_true(all(nchar(l1) < 260))
})

test_that("layer 2 lists exactly the patterns that fired, and the not-assessed ones apart", {
  rep <- build3()
  txt <- fit_diag_report_text(rep)
  l2 <- sec(txt, "## Layer 2.", "## Layer 3.")
  na_at <- grep("^### Not assessed", l2)
  expect_length(na_at, 1L)
  tab <- l2[seq_len(na_at - 1L)]
  tab <- tab[grepl("^\\| (P|L)[0-9]+ ", tab)]
  listed <- sub("^\\| ((P|L)[0-9]+) .*$", "\\1", tab)
  expect_setequal(listed, fired_of(rep))
  expect_false(any(duplicated(listed)))
  expect_true(all(grepl("\\| (detected|indicated) \\|", tab)))
  # each row ends with its card id and carries a key evidence number
  expect_true(all(mapply(function(r, p) grepl(sprintf("\\| %s \\|$", p), r), tab, listed)))
  expect_true(all(grepl(" = [0-9.]+ \\|", tab)))
  # not assessed: one line each, after the table, with the reason
  tail2 <- l2[na_at:length(l2)]
  na_lines <- tail2[grepl("^- \\*\\*(P|L)[0-9]+\\*\\* ", tail2)]
  na_ids <- sub("^- \\*\\*((P|L)[0-9]+)\\*\\*.*$", "\\1", na_lines)
  ev <- rep$patterns$eval; u <- ev[is.na(ev$curve_id) & ev$pattern != "L1", ]
  expect_setequal(na_ids, u$pattern[u$level == "not_assessed"])
  expect_false(any(na_ids %in% listed))
  expect_true(all(c("P3", "P7") %in% na_ids))
  expect_true(all(grepl("^- \\*\\*P7\\*\\*.*Needs: ", na_lines[na_ids == "P7"])))
  # warnings that belong to no fired pattern are named with their short message
  expect_match(paste(tail2, collapse = "\n"), "`sampler-rhat` x 1 - Chains disagree (R-hat above the limit).", fixed = TRUE)
})

test_that("every finding row has a card field, in the Markdown and the JSON", {
  rep <- build3()
  expect_true("card" %in% names(rep$findings))
  expect_identical(rep$findings$card[rep$findings$finding == "weak-standard"], "P4, L10")
  expect_identical(rep$findings$card[rep$findings$finding == "sampler-rhat"], "")
  expect_true(all(vapply(rep$units, function(i) "card" %in% names(i$findings), logical(1))))
  txt <- fit_diag_report_text(rep)
  hdr <- grep("^\\| severity \\| unit \\| finding \\| card \\|", strsplit(txt, "\n")[[1]], value = TRUE)
  expect_length(hdr, 1L)
  j <- jsonlite::fromJSON(as.character(fit_diag_report_json(rep)))
  expect_true("card" %in% names(j$findings))
  expect_equal(nrow(j$findings), nrow(rep$findings))
  # experiment-level findings carry the field too
  d <- mk_r3(); d$fit$job_id[1:2] <- "J2"
  d$fit$curve_id <- d$fit$curve_id
  rep2 <- fit_diag_build(d)
  expect_true("card" %in% names(rep2$findings))
})

test_that("the JSON keeps every earlier key and adds patterns, rule versions and card ids", {
  rep <- build3()
  j <- jsonlite::fromJSON(as.character(fit_diag_report_json(rep)))
  for (k in c("scope", "generated", "severity", "thresholds", "findings", "strategy", "weak_standard", "units"))
    expect_true(k %in% names(j), info = k)
  for (k in c("patterns", "pattern_summary", "rule_versions", "card_ids", "verdict"))
    expect_true(k %in% names(j), info = k)
  expect_identical(j$rule_versions$pattern_rules, "cards-1.0")
  expect_identical(j$rule_versions$report, FD_REPORT_VERSION)
  expect_setequal(unlist(j$card_ids), fired_of(rep))
  expect_true(all(c("unit", "curve_id", "pattern", "level", "evidence_json", "rule_version") %in% names(j$patterns)))
  expect_match(j$pattern_summary$attention, "4 patterns need attention")
  # without the engine results the JSON says why instead of dropping the keys
  rep$patterns <- list(ok = FALSE, error = "engine off")
  j2 <- jsonlite::fromJSON(as.character(fit_diag_report_json(rep)))
  expect_identical(j2$pattern_error, "engine off"); expect_length(j2$card_ids, 0L)
})

test_that("notice: two-line format from the pattern counts; fallback of at most three short messages", {
  rep <- build3()
  n <- fit_diag_notice(rep)
  expect_equal(n$severity, "warn")
  expect_lte(length(n$text), 2L)
  expect_identical(n$text[1], "4 patterns need attention: P4 x 8, P5 x 1, P8 x 1, L2 x 1. Open Fit diagnostics.")
  expect_match(n$text[2], "^Also: ")
  # long messages never appear
  long <- rep$findings$message[nchar(rep$findings$message) > 150]
  expect_true(length(long) > 0)
  for (m in long) expect_false(any(grepl(substr(m, 1, 60), n$text, fixed = TRUE)))
  # a finished job is only blamed for its own fit units
  expect_null(fit_diag_notice(rep, "no-such-job"))
  expect_equal(fit_diag_notice(rep, "J1")$text[1], n$text[1])
  # fallback when the engine did not run
  rep0 <- rep; rep0$patterns <- list(ok = FALSE, error = "engine off")
  f <- fit_diag_notice(rep0)
  expect_equal(f$severity, "warn")
  expect_lte(length(f$text), 3L); expect_gte(length(f$text), 1L)
  expect_true(all(nchar(f$text) < 200))
  for (m in long) expect_false(any(grepl(substr(m, 1, 60), f$text, fixed = TRUE)))
  expect_match(f$text[1], "8 plate\\(s\\)")
  # clean fit, nothing detected: no notice
  d <- mk_r3(hook = FALSE, noisy = FALSE); d$std_strength$n_above <- 0L; d$std_strength$std_top <- 1e5
  expect_null(fit_diag_notice(fit_diag_build(d)))
})

test_that("LLM export: the card text of every fired pattern once, none of the others, labels, versions", {
  rep <- build3()
  cards <- pattern_cards()
  llm <- fit_diag_report_llm(rep, cards = cards)
  expect_type(llm, "character"); expect_length(llm, 1L)
  fired <- fired_of(rep)
  for (p in names(cards)) {
    sg <- cards[[p]]$signature
    n <- count_of(llm, sg)
    if (p %in% fired) expect_equal(n, 1L, info = p) else expect_equal(n, 0L, info = paste("not fired:", p))
    sm <- cards[[p]]$summary
    if (!(p %in% fired)) expect_equal(count_of(llm, paste0("**Summary.** ", sm)), 0L, info = paste("summary of", p))
  }
  # all the labels of every mechanism of a fired card, and the other card parts
  for (p in fired) {
    cd <- cards[[p]]
    blk <- sec(llm, sprintf("### %s. %s", p, cd$title), "")
    start <- grep(sprintf("### %s. %s", p, cd$title), strsplit(llm, "\n", fixed = TRUE)[[1]], fixed = TRUE)
    L <- strsplit(llm, "\n", fixed = TRUE)[[1]]
    end <- min(c(grep("^### |^## ", L)[grep("^### |^## ", L) > start], length(L) + 1L))
    blk <- paste(L[start:(end - 1L)], collapse = "\n")
    for (m in cd$rows$mechanisms) {
      line <- grep(substr(m$text, 1, 40), strsplit(blk, "\n", fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
      expect_length(line, 1L)
      for (lab in unlist(m$labels)) expect_true(grepl(lab, line, fixed = TRUE), info = paste(p, lab))
    }
    for (part in c("**Summary.**", "**Signature.**", "**Likely mechanisms**", "**How to distinguish them:**",
                   "**What I-SPI shows.**", "**Response:**", "**References:**"))
      expect_true(grepl(part, blk, fixed = TRUE), info = paste(p, part))
    expect_true(grepl(cd$rows$ispi_shows, blk, fixed = TRUE), info = p)
    for (r in unlist(cd$rows$response)) expect_true(grepl(r, blk, fixed = TRUE), info = p)
    for (r in cd$references) expect_true(grepl(if (is.list(r)) r$text else r, blk, fixed = TRUE), info = p)
  }
  # order: preamble, layer 1, layer 2, cards, evidence tables, layer 3
  pos <- vapply(c("## About this document", "## Layer 1.", "## Layer 2.", "## Pattern cards for the patterns that fired",
                  "## Pattern evidence tables", "## Layer 3."), function(h) regexpr(h, llm, fixed = TRUE)[1], numeric(1))
  expect_true(all(pos > 0)); expect_true(!is.unsorted(pos, strictly = TRUE))
  # rules for reading the labels and levels, versions, settings
  for (s in c("*Shown*", "*Supported*", "*Hypothesis*", "*Convention*", "`detected`", "`indicated`", "`not_detected`", "`not_assessed`",
              "cards-1.0", FD_REPORT_VERSION, "FD_SETTINGS", "PATTERN_THRESH"))
    expect_true(grepl(s, llm, fixed = TRUE), info = s)
  # evidence tables: evidence expanded, reasons and the data a pattern lacked
  ev <- sec(llm, "## Pattern evidence tables", "## Layer 3.")
  expect_true(any(grepl("levels_affected=1", ev, fixed = TRUE)))
  expect_true(any(grepl("\\| P7 \\|.*samples_two_dilutions", ev)))
  expect_true(any(grepl("^\\| unit \\| curve_id \\| pattern \\| level \\| reason \\| needs_missing \\| evidence \\|", ev)))
  # the layer-3 detail is the same as in the plain report
  expect_true(grepl("### Unit `bayesian/G/J1`", llm, fixed = TRUE))
  # without the cards: no card text, and it says so
  noc <- fit_diag_report_llm(rep, cards = NULL)
  for (p in fired) expect_equal(count_of(noc, cards[[p]]$signature), 0L)
  expect_match(noc, "full cards were not included")
  # the plain report never carries the full cards
  for (p in fired) expect_equal(count_of(fit_diag_report_text(rep), cards[[p]]$signature), 0L)
})

test_that("with the three frames absent the report builds and says which patterns could not be assessed", {
  rep <- build3(frames = FALSE)
  expect_true(isTRUE(rep$patterns$ok))
  txt <- fit_diag_report_text(rep)
  l2 <- sec(txt, "## Layer 2.", "## Layer 3.")
  expect_match(paste(l2, collapse = "\n"), "Frames not available in this build: std_wells, samples, diagnostics")
  na_lines <- l2[grepl("^- \\*\\*(P|L)[0-9]+\\*\\* ", l2)]
  na_ids <- sub("^- \\*\\*((P|L)[0-9]+)\\*\\*.*$", "\\1", na_lines)
  with <- build3(); ev1 <- with$patterns$eval; ev1 <- ev1[is.na(ev1$curve_id), ]
  ev0 <- rep$patterns$eval; ev0 <- ev0[is.na(ev0$curve_id), ]
  # P8 needs the samples: assessed with them, not assessed without
  expect_false("P8" %in% ev1$pattern[ev1$level == "not_assessed"])
  expect_true("P8" %in% na_ids)
  expect_match(na_lines[na_ids == "P8"], "samples")
  expect_true("P9" %in% na_ids && "L8" %in% na_ids)          # these need the per-well standards
  expect_true(length(na_ids) > length(ev1$pattern[ev1$level == "not_assessed"]))
  expect_lte(length(sec(txt, "## Layer 1.", "## Layer 2.")), 12L)
  llm <- fit_diag_report_llm(rep)
  expect_match(llm, "Frames not available in this build", fixed = TRUE)
  expect_true(is.character(as.character(fit_diag_report_json(rep))))
})

test_that("when the engine cannot run the report still builds and says so", {
  rep <- build3(); rep$patterns <- list(ok = FALSE, error = "The pattern engine (pattern_engine.R) is not loaded.")
  txt <- fit_diag_report_text(rep)
  expect_match(txt, "Patterns: not evaluated (The pattern engine (pattern_engine.R) is not loaded.).", fixed = TRUE)
  expect_match(txt, "Patterns were not evaluated: The pattern engine", fixed = TRUE)
  expect_true(grepl("## Layer 3. Detail", txt, fixed = TRUE))
  expect_type(fit_diag_report_llm(rep), "character")
})

test_that("the tab: LLM download, checkbox default on, existing downloads unchanged", {
  library(shiny)
  if (!exists("help_icon", envir = globalenv())) {
    assign("help_icon", function(...) NULL, envir = globalenv())
    on.exit(rm("help_icon", envir = globalenv()), add = TRUE)
  }
  sc <- reactiveVal(list(project_id = 17, study = "S", experiment = "E"))
  testServer(fitDiagnosticsServer, args = list(scope = reactive(sc()), pool = NULL, fetch = function(...) mk_r3()), {
    session$setInputs(build = 1)
    expect_match(as.character(output$verdict$html), "4 patterns need attention")
    expect_false(grepl("These fits may not be reliable", as.character(output$verdict$html), fixed = TRUE))
    act <- as.character(output$actions$html)
    expect_match(act, "LLM export \\(\\.md\\)"); expect_match(act, "Include full pattern cards")
    expect_match(act, "Report \\(\\.md\\)"); expect_match(act, "Report \\(\\.json\\)")
    f <- output$dl_llm
    expect_match(basename(f), "^fit_diagnostics_S_E_\\d{8}\\.llm\\.md$")
    full <- paste(readLines(f), collapse = "\n")
    expect_true(grepl("## Pattern cards for the patterns that fired", full, fixed = TRUE))
    expect_true(grepl("### P5. Shallow hook", full, fixed = TRUE))
    session$setInputs(include_cards = FALSE)
    slim <- paste(readLines(output$dl_llm), collapse = "\n")
    expect_false(grepl("### P5. Shallow hook", slim, fixed = TRUE))
    expect_true(grepl("## Layer 2. Patterns", slim, fixed = TRUE))
    md <- paste(readLines(output$dl_md), collapse = "\n")
    expect_true(grepl("## Layer 1. Verdict and counts", md, fixed = TRUE))
    expect_false(grepl("**Likely mechanisms**", md, fixed = TRUE))
  })
})

test_that("frames that are not even keys (an older caller) are handled like absent frames", {
  d <- mk_r3(); d[c("std_wells", "samples", "diagnostics")] <- NULL
  rep <- fit_diag_build(d)
  txt <- fit_diag_report_text(rep)
  expect_match(txt, "Frames not available in this build: std_wells, samples, diagnostics", fixed = TRUE)
  expect_true(grepl("## Layer 3. Detail", txt, fixed = TRUE))
})

# ---- the engine is found when it is sourced into a local environment ----------------
# app.R sources the report and the engine with local = TRUE inside the server, so their
# functions are not in the global environment. A check that looked only there reported
# "The pattern engine (pattern_engine.R) is not loaded." in the running app. The check
# runs in a fresh R process, because this file itself sources the engine globally.
test_that("fd_patterns finds the engine when both files are sourced into a local environment", {
  root <- c(".", "src", "..", "../src")
  hit <- root[file.exists(file.path(root, "pattern_engine.R"))][1]
  skip_if(is.na(hit), "pattern_engine.R not found")
  hit <- normalizePath(hit, winslash = "/")
  rs <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  code <- sprintf(paste0(
    "setwd('%s'); srv <- function() { source('fit_diagnostics_findings.R', local = TRUE); source('fit_diagnostics_report.R', local = TRUE); ",
    "source('pattern_engine.R', local = TRUE); r <- .fd_patterns(list()); ",
    "cat('NOTLOADED=', isTRUE(grepl('not loaded', r$error)), sep = '') }; srv()"), hit)
  out <- suppressWarnings(system2(rs, c("--vanilla", "-e", shQuote(code)), stdout = TRUE, stderr = TRUE))
  expect_true(any(grepl("NOTLOADED=FALSE", out, fixed = TRUE)), info = paste(out, collapse = "\n"))
})

# ---- the pattern cards are switched off by default (v1.12.3) ---------------------------
test_that("pattern_cards_enabled reads the option, then the environment variable, default off", {
  old_opt <- options(ispi.enable_pattern_cards = NULL); old_env <- Sys.getenv("ISPI_ENABLE_PATTERN_CARDS", NA)
  on.exit({ options(old_opt); if (is.na(old_env)) Sys.unsetenv("ISPI_ENABLE_PATTERN_CARDS") else Sys.setenv(ISPI_ENABLE_PATTERN_CARDS = old_env) })
  Sys.unsetenv("ISPI_ENABLE_PATTERN_CARDS")
  expect_false(pattern_cards_enabled())
  Sys.setenv(ISPI_ENABLE_PATTERN_CARDS = "true");  expect_true(pattern_cards_enabled())
  Sys.setenv(ISPI_ENABLE_PATTERN_CARDS = "1");     expect_true(pattern_cards_enabled())
  Sys.setenv(ISPI_ENABLE_PATTERN_CARDS = "no");    expect_false(pattern_cards_enabled())
  options(ispi.enable_pattern_cards = TRUE);       expect_true(pattern_cards_enabled())
  options(ispi.enable_pattern_cards = FALSE); Sys.setenv(ISPI_ENABLE_PATTERN_CARDS = "true"); expect_false(pattern_cards_enabled())
})

test_that("fit_diag_build(patterns = FALSE) skips the pattern engine and says so", {
  d <- mk_r3()
  r_on  <- fit_diag_build(d, list(project_id = 17, study = "S", experiment = "E"))
  r_off <- fit_diag_build(d, list(project_id = 17, study = "S", experiment = "E"), patterns = FALSE)
  expect_false(isTRUE(r_off$patterns$ok))
  expect_match(r_off$patterns$error, "switched off", fixed = TRUE)
  expect_identical(r_off$findings, r_on$findings)          # the findings are unchanged
  expect_match(fit_diag_report_text(r_off), "switched off", fixed = TRUE)   # the report still builds and states it
})
