# =============================================================================
# test-card-strip.R  --  Explore fits > pattern card strip (card_strip.R). No database.
# The engine result comes from the synthetic experiment of test-fit-diagnostics-report3.R
# (mk_r3 / build3). Run from src/:
#   Rscript -e "setwd('src'); testthat::test_file('test-card-strip.R')"
# =============================================================================
library(testthat)
.cs_find <- function(f) for (p in c(f, file.path("src", f))) if (file.exists(p)) return(p)
if (!exists("pattern_evaluate")) source(.cs_find("pattern_engine.R"))
# the text builders (fit_diagnostics_report.R) need the findings engine; pattern_engine.R loads only the engine
if (!exists("fit_diag_notice")) { source(.cs_find("fit_diagnostics_findings.R")); source(.cs_find("fit_diagnostics_report.R")) }
if (!exists("fitDiagnosticsServer")) source(.cs_find("fit_diagnostics_module.R"))
if (!exists("help_icon")) source(.cs_find("help_utils.R"))
if (!exists("ov_long")) source(.cs_find("diagnostics_overview.R"))
if (!exists("cs_view")) source(.cs_find("card_strip.R"))
suppressMessages({library(shiny); library(plotly)})
local({
  f <- .cs_find("test-pattern-engine.R"); g <- .cs_find("test-fit-diagnostics-report3.R")
  for (file in c(f, g)) for (e in parse(file))
    if (is.call(e) && identical(e[[1]], as.name("<-")) && as.character(e[[2]]) %in%
        c("mk_pe", "hook_rec", "lowend_flags", "mk_pairs", "mk_r3", "build3"))
      eval(e, envir = globalenv())
})

html <- function(x) paste(as.character(x), collapse = "\n")
txt  <- function(x) gsub("\\s+", " ", gsub("<[^>]+>", " ", html(x)))
CARDS <- pattern_cards()
rep1 <- build3()
METH <- "bayesian"                       # the method of the synthetic unit
fired1 <- function(v) v$cards$id[v$cards$level %in% c("detected", "indicated")]

test_that("chips: one per card that fired for the curve on screen, from the engine result, with the card's own title and level", {
  v <- cs_view(rep1, 1, METH)
  expect_equal(v$status, "ok")
  expect_true(all(c("P4", "P5", "L2", "P8") %in% fired1(v)) || all(c("P4", "P5", "L2") %in% fired1(v)))
  h <- html(cs_strip(v, CARDS))
  chips <- regmatches(h, gregexpr('<summary class="cs-chip[^>]*>', h))[[1]]
  expect_equal(length(chips), length(fired1(v)))
  for (id in fired1(v)) {
    expect_match(h, sprintf('<span class="cs-id">%s</span>', id), fixed = TRUE)
    expect_true(grepl(htmltools::htmlEscape(CARDS[[id]]$title), h, fixed = TRUE), info = id)   # title from the YAML
  }
  # the level is the engine's: P5 (hook) is on plate 1 only
  expect_true("P5" %in% fired1(cs_view(rep1, 1, METH)))
  expect_false("P5" %in% fired1(cs_view(rep1, 2, METH)))
  expect_match(html(cs_strip(cs_view(rep1, 2, METH), CARDS)), "P4")        # the weak standard is on every plate
  expect_match(h, "[D] Detected", fixed = TRUE)                              # marker: letter and word, not colour alone
})

test_that("the chip shows the engine's key number, the same text as the overview and the report", {
  v <- cs_view(rep1, 1, METH)
  long <- ov_long(rep1)
  for (id in fired1(v)) {
    k <- long$key[long$col_id == id & long$curve_id == "1"]
    expect_equal(v$cards$key[v$cards$id == id], k)
    if (nzchar(k)) expect_true(grepl(cs_pretty_key(k), txt(cs_strip(v, CARDS)), fixed = TRUE), info = id)
  }
  expect_match(txt(cs_strip(v, CARDS)), "levels affected = 1")
  # every evidence number of the card is in the opened card
  ev <- v$cards$evidence[[match("P4", v$cards$id)]]
  expect_true(length(ev) >= 2L)
  h <- txt(cs_strip(v, CARDS))
  for (k in names(ev)) expect_true(grepl(cs_pretty_key(k), h, fixed = TRUE), info = k)
})

test_that("In brief, first checks and notes come from the card YAML, and every evidence label of the card is shown", {
  v <- cs_view(rep1, 1, METH)
  for (id in fired1(v)) {
    cd <- CARDS[[id]]
    h <- html(cs_chip(v$cards[v$cards$id == id, ], cd))
    expect_true(grepl(htmltools::htmlEscape(trimws(cd$rows$in_brief)), gsub("<strong>|</strong>", "", h), fixed = TRUE) ||
                  grepl(substr(htmltools::htmlEscape(trimws(cd$rows$in_brief)), 1, 40), h, fixed = TRUE), info = id)
    for (c1 in cd$first_checks) expect_true(grepl(substr(htmltools::htmlEscape(trimws(c1)), 1, 40), h, fixed = TRUE), info = id)
    labs <- unique(unlist(lapply(cd$rows$mechanisms, function(m) unlist(m$labels))))
    for (l in labs) expect_true(grepl(paste0(">", toupper(substr(l, 1, 1)), substring(l, 2), "<"), h, fixed = TRUE),
                                info = paste(id, l))
    expect_match(h, ">Convention<", fixed = TRUE)                    # the cut-offs of the checks are Conventions
    if (identical(cd$detector$distinguishable_from_data, FALSE))
      expect_match(h, "cannot be told apart from the stored data", fixed = TRUE)
    if (nzchar(trimws(paste(unlist(cd$detector$not_assessed_note), collapse = ""))))
      expect_true(grepl(substr(htmltools::htmlEscape(trimws(cd$detector$not_assessed_note)), 1, 40), h, fixed = TRUE), info = id)
    expect_match(h, "Full card text", fixed = TRUE)
  }
  # P4 carries all four labels
  expect_setequal(cs_card_labels(CARDS$P4), c("Shown", "Supported", "Hypothesis", "Convention"))
  h4 <- txt(cs_chip(v$cards[v$cards$id == "P4", ], CARDS$P4))
  for (l in c("Shown", "Supported", "Hypothesis", "Convention")) expect_true(grepl(l, h4, fixed = TRUE))
  # labels the card words in its own way are kept (L5: "not shown")
  expect_true("Not shown" %in% cs_card_labels(CARDS$L5))
})

test_that("the full card opens with every section, each mechanism with its labels, and links a reference only when a help topic exists", {
  h <- html(cs_full_card(CARDS$P5))
  for (s in c("Summary", "Signature", "In brief", "Likely mechanisms and their evidence labels", "How to tell them apart",
              "What I-SPI shows", "Response", "References")) expect_match(h, s, fixed = TRUE)
  expect_equal(length(gregexpr("cs-lab ", h)[[1]]) >= length(CARDS$P5$rows$mechanisms), TRUE)
  expect_match(h, "<strong>supported</strong>", fixed = TRUE)           # the YAML's **bold** is kept
  expect_false(grepl("\\*\\*", h))
  expect_false(grepl("help-xlink", h, fixed = TRUE))                    # no registry loaded here: plain text
  reg <- structure(list(glossary.hook_effect = list(id = "glossary.hook_effect", title = "Hook", body = "x", audience = "user")), by_param = list())
  assign("HELP_REGISTRY", reg, envir = globalenv()); on.exit(rm("HELP_REGISTRY", envir = globalenv()), add = TRUE)
  expect_match(html(cs_full_card(CARDS$P5)), "help-xlink", fixed = TRUE)
})

test_that("patterns that could not be assessed are one line with the reason, expandable, and never drawn as fine", {
  rep0 <- build3(frames = FALSE)                 # standard wells, samples and diagnostics missing
  v <- cs_view(rep0, 1, METH)
  na <- v$cards[v$cards$level == "not_assessed", ]
  expect_gt(nrow(na), 3L)
  h <- html(cs_strip(v, CARDS))
  expect_match(h, sprintf("%d patterns could not be assessed: the data they need are missing", nrow(na)))
  expect_match(h, "This is not a clean result", fixed = TRUE)
  expect_equal(length(gregexpr('class="cs-na"', h, fixed = TRUE)[[1]]), 1L)            # one line
  expect_match(h, "<ul>", fixed = TRUE)                                                # expandable list
  for (id in na$id) expect_match(h, sprintf("<strong>%s</strong>", id), fixed = TRUE)
  # not assessed cards are never chips and never in the not-detected count
  expect_false(any(na$id %in% regmatches(h, gregexpr('(?<=<span class="cs-id">)[A-Z0-9]+', h, perl = TRUE))[[1]]))
  nd <- v$cards$id[v$cards$level == "not_detected"]
  m <- regmatches(h, regexpr('(?s)<details class="cs-nd">.*?</details>', h, perl = TRUE))
  expect_false(any(vapply(na$id, function(i) grepl(sprintf("<strong>%s</strong>", i), m, fixed = TRUE), logical(1))))
  expect_match(m, sprintf("%d pattern%s checked and not detected", length(nd), if (length(nd) == 1L) "" else "s"))
  # the note about missing tables
  expect_match(h, "Not available for this experiment", fixed = TRUE)
  # nothing fired and some not assessed: the strip does not say fine
  v2 <- v; v2$cards$level[v2$cards$level %in% c("detected", "indicated")] <- "not_detected"
  expect_match(txt(cs_strip(v2, CARDS)), "No pattern was detected or indicated")
  expect_match(txt(cs_strip(v2, CARDS)), "not a statement that the curve is free of problems")
})

test_that("not detected cards appear only as a collapsed count, with the ids inside", {
  v <- cs_view(rep1, 1, METH)
  nd <- v$cards$id[v$cards$level == "not_detected"]
  h <- html(cs_strip(v, CARDS))
  m <- regmatches(h, regexpr('(?s)<details class="cs-nd">.*?</details>', h, perl = TRUE))
  expect_match(m, sprintf("%d patterns checked and not detected", length(nd)))
  expect_false(grepl(" open", substr(m, 1, 30), fixed = TRUE))
  chips <- regmatches(h, gregexpr('(?<=<span class="cs-id">)[A-Z0-9]+', h, perl = TRUE))[[1]]
  expect_false(any(nd %in% chips))
})

test_that("a curve the engine did not cover, a failed engine and an empty report each give a plain message, not a blank strip", {
  expect_equal(cs_view(NULL, 1, METH)$status, "no_report")
  expect_equal(cs_view(list(units = list()), 1, METH)$status, "no_report")
  expect_equal(cs_view(rep1, "999", METH)$status, "no_curve")
  expect_equal(cs_view(rep1, 1, "frequentist")$status, "no_curve")
  bad <- rep1; bad$patterns <- list(ok = FALSE, error = "boom")
  v <- cs_view(bad, 1, METH)
  expect_equal(v$status, "engine_failed"); expect_match(v$message, "boom")
  for (vv in list(v, cs_view(NULL, 1, METH), cs_view(rep1, "999", METH))) {
    h <- txt(cs_strip(vv, CARDS))
    expect_match(h, "Pattern cards for this curve"); expect_match(h, "not a statement that the curve is free of problems")
  }
  # cards that could not be read: ids stay, no error
  h <- html(cs_strip(cs_view(rep1, 1, METH), NULL))
  expect_match(h, '<span class="cs-id">P4</span>', fixed = TRUE)
})

test_that("cs_report never throws: a failing fetch or build comes back as ok = FALSE with the reason", {
  r <- cs_report(NULL, list(project_id = 1, study = "S", experiment = "E"), fetch = function(...) stop("db down"))
  expect_false(r$ok); expect_match(r$error, "db down")
  r2 <- cs_report(NULL, list(project_id = 1, study = "S", experiment = "E"), fetch = function(...) mk_r3(), build = function(...) stop("bad frame"))
  expect_false(r2$ok); expect_match(r2$error, "bad frame")
  r3 <- cs_report(NULL, list(project_id = 17, study = "S", experiment = "E"), fetch = function(pool, p, s, e) mk_r3())
  expect_true(r3$ok); expect_true(.fd_pat_ok(r3$rep))
  # a table that is unavailable (NULL) only makes the patterns that need it not assessed
  r4 <- cs_report(NULL, list(project_id = 17, study = "S", experiment = "E"), fetch = function(...) { d <- mk_r3(); d["samples"] <- list(NULL); d })
  v <- cs_view(r4$rep, 1, METH)
  expect_equal(v$status, "ok")
  expect_true(all(c("P8", "L9") %in% v$cards$id[v$cards$level == "not_assessed"]))
  expect_true("P4" %in% fired1(v))
})

test_that("cache: one evaluation per experiment and fit state, not per plate; a failure is not kept", {
  n <- 0L; cache <- cs_cache()
  b <- function() { n <<- n + 1L; list(ok = TRUE, rep = 1) }
  s <- list(project_id = 1, study = "S", experiment = "E")
  cs_cache_get(cache, cs_key(s, 0), b); cs_cache_get(cache, cs_key(s, 0), b)
  expect_equal(n, 1L)
  cs_cache_get(cache, cs_key(s, 1), b); expect_equal(n, 2L)                     # fits changed
  cs_cache_get(cache, cs_key(list(project_id = 1, study = "S", experiment = "E2"), 1), b); expect_equal(n, 3L)
  expect_false(identical(cs_key(s, 0), cs_key(s, 1)))
  expect_identical(cs_key(s, 3), cs_key(s, 3))
  nf <- 0L; fail <- function() { nf <<- nf + 1L; list(ok = FALSE, error = "x") }
  c2 <- cs_cache(); cs_cache_get(c2, "k", fail); cs_cache_get(c2, "k", fail); expect_equal(nf, 2L)
})

test_that("module: off means no fetch and no output; on evaluates once for all plates and methods; the fit state renews it", {
  calls <- 0L
  fetch <- function(pool, p, s, e) { calls <<- calls + 1L; mk_r3() }
  cid <- reactiveVal("1"); meth <- reactiveVal(METH); on <- reactiveVal(FALSE); dirty <- reactiveVal(0)
  scope <- reactive(list(project_id = 17, study = "S", experiment = "E"))
  testServer(cardStripServer, args = list(pool = NULL, scope = scope, curve_id = cid, method = meth,
      enabled = on, calib_dirty = dirty, fetch = fetch, cards = CARDS, help_id = NULL), {
    expect_null(output$strip); expect_equal(calls, 0L)
    on(TRUE); session$flushReact()
    h <- html(output$strip$html)
    expect_equal(calls, 1L); expect_match(h, "Weak standard"); expect_match(h, "Shallow hook")
    cid("2"); session$flushReact()
    h2 <- html(output$strip$html)
    expect_equal(calls, 1L); chips2 <- regmatches(h2, gregexpr('(?<=<span class="cs-id">)[A-Z0-9]+', h2, perl = TRUE))[[1]]
    expect_true("P4" %in% chips2); expect_false("P5" %in% chips2)   # plate 2 has no hook
    meth("frequentist"); session$flushReact()
    expect_match(txt(output$strip$html), "returned no result for this plate fit")                         # not blank
    expect_equal(calls, 1L)
    meth(METH); dirty(1); session$flushReact(); invisible(output$strip$html)
    expect_equal(calls, 2L)
    on(FALSE); session$flushReact(); expect_null(output$strip)
  })
})

test_that("module: a fetch that fails shows a message under the plot and nothing else is touched", {
  cid <- reactiveVal("1"); meth <- reactiveVal(METH)
  scope <- reactive(list(project_id = 17, study = "S", experiment = "E"))
  testServer(cardStripServer, args = list(pool = NULL, scope = scope, curve_id = cid, method = meth, enabled = function() TRUE,
      fetch = function(...) stop("calib_fit unavailable"), cards = CARDS, help_id = NULL), {
    h <- txt(output$strip$html)
    expect_match(h, "could not be checked"); expect_match(h, "calib_fit unavailable")
  })
})

test_that("Explore fits module: the strip is off by default and the plot, the notes and the estimate view are unchanged by it", {
  skip_if_not(file.exists(.cs_find("std_curve_view_module.R")))
  src <- paste(readLines(.cs_find("std_curve_view_module.R"), warn = FALSE), collapse = "\n")
  expect_match(src, 'checkboxInput(ns("show_cards")', fixed = TRUE)
  expect_match(src, 'value = FALSE', fixed = TRUE)
  # the strip sits after the notes and before the ribbon, and is the only addition to the plot area
  i <- regexpr('uiOutput(ns("posterior_notes"))', src, fixed = TRUE); j <- regexpr('cardStripUI(ns("cards"))', src, fixed = TRUE)
  k <- regexpr('uiOutput(ns("fda_ribbon_area"))', src, fixed = TRUE)
  expect_true(i > 0 && j > i && k > j)
  # curve_plot and posterior_notes do not mention the strip at all
  body <- sub("(?s).*?output\\$posterior_notes <- ", "", src, perl = TRUE)
  body <- sub("(?s)    # -- diagnostics / LOQ summary.*", "", body, perl = TRUE)
  expect_false(grepl("cards|card_strip|show_cards", body))
})

test_that("the help note is registered and the module's help id resolves", {
  if (!exists("load_help")) source(.cs_find("help_utils.R"))
  d <- c("help", "src/help")[dir.exists(c("help", "src/help"))][1]
  reg <- load_help_merged(list.dirs(d, recursive = FALSE))
  expect_true("compute.standard_curve.card_strip" %in% names(reg))
  e <- reg[["compute.standard_curve.card_strip"]]
  expect_true(all(c("data.results.fit_diagnostics", "data.results.diagnostics_overview") %in% e$see_also))
  for (s in e$see_also) expect_true(s %in% names(reg), info = s)
})

test_that("Explore fits module, wired end to end with mocked data: the strip appears only when ticked, for both engines, and never changes the plot", {
  for (f in c("assay_response.R", "mask_ui_helpers.R", "posterior_display.R", "std_curve_view_module.R"))
    if (!file.exists(.cs_find(f))) skip(paste("cannot find", f))
  for (f in c("assay_response.R", "mask_ui_helpers.R", "posterior_display.R")) source(.cs_find(f))
  mod <- new.env(parent = globalenv()); sys.source(.cs_find("std_curve_view_module.R"), envir = mod, keep.source = FALSE)
  mk_smp <- function(n = 8, post = TRUE) {
    pred <- seq(-2, 2, length.out = n); fin <- 10^pred * 10
    d <- data.frame(sampleid = paste0("S", seq_len(n)), well = paste0("A", seq_len(n)), dilution = "10",
      predicted_concentration = pred, final_concentration = fin, censor_class = "quantified", stringsAsFactors = FALSE)
    if (post) { d$post_mean <- fin; d$post_mean_below_lloq <- NA_real_; d$post_q_lo <- fin * .5; d$post_q_med <- fin; d$post_q_hi <- fin * 2
      d$post_p_below_lloq <- 0.1; d$post_status <- "ok"; d$prior_source <- "default"; d$prior_location <- 0; d$prior_sd <- 1
      d$prior_zero_prob <- .05; d$noise_factor <- 1.5 }
    d
  }
  g <- data.frame(log10_concentration = seq(-3, 3.5, length.out = 100))
  g$predicted_response <- 0.2 + 3 / (1 + 10^((0.5 - g$log10_concentration) * 1.1)); g$ci_lower <- g$predicted_response - .1; g$ci_upper <- g$predicted_response + .1
  xs <- seq(3, -1, length.out = 8)
  std <- data.frame(well = paste0("S", 1:8), dilution = 3^(0:7), concentration = 10^xs, log10_concentration = xs,
    response_model = 0.2 + 3 / (1 + 10^((0.5 - xs) * 1.1)), assay_response_raw = 100 * (1:8), included = TRUE,
    exclusion_reason = NA_character_, mask_reason = NA_character_, stringsAsFactors = FALSE)
  lk <- data.frame(curve_id = "1", project_id = 17, study_accession = "S", experiment_accession = "E", plateid = "P1", plate = "p1",
    nominal_sample_dilution = "10", source = "V2", wavelength = "__none__", antigen = "AG1", feature = "IgG", stringsAsFactors = FALSE)
  fetches <- 0L
  mocks <- list(
    fetch_live_mask_state = function(...) list(std_masked_wells = character(0), blk_masked_wells = character(0), std_reason = character(0), blk_reason = character(0)),
    fetch_curve_lookup = function(...) lk, fetch_raw_header = function(...) data.frame(assay_response_variable = "mfi"),
    fetch_calib_methods = function(pool, cid) c("frequentist", "bayesian"),
    fetch_calib_bundle = function(pool, cid, meth) list(fit_best = data.frame(model_name = "logistic5"), fits = data.frame(model_name = "logistic5", is_best = TRUE),
      params = data.frame(param = "a", est = 1), gates = data.frame(), grid = g, samples = mk_smp(8, TRUE), diagnostics = data.frame(lloq_log10 = -1),
      loo = data.frame(), response = NULL, low_end = NULL),
    fetch_calib_standards = function(...) std, fetch_calib_samples = function(...) mk_smp(8, TRUE),
    fetch_calib_blanks = function(...) data.frame(well = "H1", response_model = 0.1, assay_response_raw = 10, included = TRUE, mask_reason = NA_character_),
    fit_diag_fetch = function(pool, p, s, e) { fetches <<- fetches + 1L; mk_r3() })
  old <- lapply(names(mocks), function(n) get0(n, envir = globalenv(), inherits = FALSE)); names(old) <- names(mocks)
  for (n in names(mocks)) assign(n, mocks[[n]], envir = globalenv())
  on.exit(for (n in names(mocks)) if (is.null(old[[n]])) rm(list = n, envir = globalenv()) else assign(n, old[[n]], envir = globalenv()), add = TRUE)
  norm <- function(j) gsub("[0-9a-f]{6,}", "ID", j)
  scope <- reactive(list(project_id = 17, study = "S", experiment = "E"))
  for (view in c("classic", "posterior", "both")) for (meth in c("frequentist", "bayesian")) {
    suppressMessages(testServer(mod$stdCurveViewServer, args = list(pool = NULL, scope = scope), {
      session$setInputs(antigen = "AG1", curve = "1", method = meth, estimate_view = view)
      fetches <<- 0L
      plot_off <- norm(output$curve_plot); notes_off <- html(output$posterior_notes$html)
      expect_equal(fetches, 0L)                                              # off by default: nothing is fetched
      expect_equal(html(output[["cards-strip"]]), "")
      session$setInputs(show_cards = TRUE)
      strip <- html(output[["cards-strip"]]$html)
      expect_equal(fetches, 1L)
      if (meth == "bayesian") { expect_match(strip, "Weak standard"); expect_match(strip, "cs-chip") }
      else expect_match(txt(strip), "returned no result for this plate fit")   # the synthetic fits are Bayesian only: a message, not a blank
      expect_identical(norm(output$curve_plot), plot_off)                     # the plot does not depend on the strip
      expect_identical(html(output$posterior_notes$html), notes_off)
      session$setInputs(show_cards = FALSE)
      expect_equal(html(output[["cards-strip"]]), "")
    }))
  }
})
