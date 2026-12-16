# =============================================================================
# test-stored-display.R  --  the drawing of the stored screens (card_strip.R, diagnostics_overview.R)
# on fixtures shaped like the stored rows. No database, no live engine.
# Run: testthat::test_file("src/test-stored-display.R")
# =============================================================================
library(testthat)
.sdp_find <- function(f) { cand <- c(f, file.path("src", f)); h <- cand[file.exists(cand)][1]; if (is.na(h)) stop("cannot find ", f); h }
library(shiny); suppressMessages(library(plotly))
for (f in c("compute_queue_view.R", "stored_diagnostics.R", "fit_diag_display.R", "stored_cards.R", "fit_diagnostics_report.R", "help_utils.R",
            "diagnostics_overview.R", "card_strip.R", "stored_strip.R", "stored_overview.R", "plate_gating_module.R", "std_curve_compare_module.R")) {
  chk <- c(compute_queue_view.R = "queue_position", stored_diagnostics.R = "sd_status", fit_diag_display.R = "FD_PATTERN_KEYS", stored_cards.R = "sc_cards_parse",
           fit_diagnostics_report.R = ".fd_key_evidence", help_utils.R = "load_help_merged", diagnostics_overview.R = "ov_columns",
           card_strip.R = "cs_strip", stored_strip.R = "ss_view", stored_overview.R = "ov_long_stored",
           plate_gating_module.R = "plateGatingServer", std_curve_compare_module.R = "stdCurveCompareServer")[[f]]
  if (!exists(chk)) source(.sdp_find(f))
}

# the stored card library as a fixture: the 19 cards as card_json rows (src/testdata/pattern_cards.json)
.test_card_frame <- function() {
  x <- jsonlite::fromJSON(.sdp_find("testdata/pattern_cards.json"), simplifyVector = FALSE)
  data.frame(card_id = vapply(x, function(c) c$id, character(1)),
             card_json = vapply(x, function(c) as.character(jsonlite::toJSON(c, auto_unbox = TRUE, null = "null")), character(1)),
             stringsAsFactors = FALSE)
}
html <- function(x) paste(as.character(x), collapse = "\n")
txt  <- function(x) gsub("\\s+", " ", gsub("<[^>]+>", " ", html(x)))
cells <- function(h) regmatches(h, gregexpr('<td class="ov-cell[^>]*>', h))[[1]]
CARDS <- sc_cards_parse(.test_card_frame())
KEYS <- c(P4 = "n_above", P5 = "levels_affected", L2 = "levels_affected")
METH <- "bayesian"

# ---- strip: one stored curve ---------------------------------------------------
mk_pat <- function(curve, over = list(), method = METH) {
  d <- data.frame(curve_id = curve, method = method, pattern = PATTERN_IDS, basis = "curve", level = "not_detected",
                  evidence_label = "shown", evidence_json = NA_character_, reason = "ok", needs_missing = NA_character_,
                  assess = "x", stringsAsFactors = FALSE)
  for (p in names(over)) for (k in names(over[[p]])) d[d$pattern == p, k] <- over[[p]][[k]]
  d
}
mk_rows <- function(pat) list(pattern = pat,
  curve = data.frame(curve_id = unique(pat$curve_id), method = unique(pat$method), fit_job_id = "job1", multiplate_group_id = "g1", stringsAsFactors = FALSE),
  group = data.frame(multiplate_group_id = "g1", method = METH, fit_job_id = "job1", n_curves = 2, group_json = NA_character_, stringsAsFactors = FALSE))
sd_ok <- list(runs = list(current = list(run_id = 1, rule_version = "cards-1.1")),
              curve_status = data.frame(curve_id = c(1, 2), method = METH, status = "available", stringsAsFactors = FALSE),
              text = list(headline = "Checked", detail = "", severity = "ok"))
fired <- list(P4 = list(level = "detected", evidence_json = '{"n_above":3,"levels_affected":1}'),
              P5 = list(level = "indicated", evidence_json = '{"levels_affected":1}'),
              L2 = list(level = "detected", evidence_json = '{"levels_affected":2}'))
v1 <- ss_view(sd_ok, mk_rows(mk_pat(1, fired)), 1, METH, KEYS)
fired1 <- function(v) v$cards$id[v$cards$level %in% c("detected", "indicated")]

test_that("chips: one per card that fired for the curve, with the card's own title and level", {
  expect_equal(v1$status, "ok")
  expect_setequal(fired1(v1), c("P4", "P5", "L2"))
  h <- html(cs_strip(v1, CARDS))
  chips <- regmatches(h, gregexpr('<summary class="cs-chip[^>]*>', h))[[1]]
  expect_equal(length(chips), length(fired1(v1)))
  for (id in fired1(v1)) {
    expect_match(h, sprintf('<span class="cs-id">%s</span>', id), fixed = TRUE)
    expect_true(grepl(htmltools::htmlEscape(CARDS[[id]]$title), h, fixed = TRUE), info = id)
  }
  expect_match(h, "[D] Detected", fixed = TRUE)
  v2 <- ss_view(sd_ok, mk_rows(mk_pat(2, list(P4 = fired$P4))), 2, METH, KEYS)
  expect_false("P5" %in% fired1(v2)); expect_match(html(cs_strip(v2, CARDS)), "P4")
})

test_that("the chip shows the stored key number and every evidence number of the card", {
  t1 <- txt(cs_strip(v1, CARDS))
  expect_match(t1, "levels affected = 2")
  for (id in fired1(v1)) {
    k <- v1$cards$key[v1$cards$id == id]
    if (nzchar(k)) expect_true(grepl(cs_pretty_key(k), t1, fixed = TRUE), info = id)
  }
  ev <- v1$cards$evidence[[match("P4", v1$cards$id)]]
  expect_true(length(ev) >= 2L)
  for (k in names(ev)) expect_true(grepl(cs_pretty_key(k), t1, fixed = TRUE), info = k)
})

test_that("In brief, first checks and notes come from the card YAML, and every evidence label of the card is shown", {
  for (id in fired1(v1)) {
    cd <- CARDS[[id]]
    h <- html(cs_chip(v1$cards[v1$cards$id == id, ], cd))
    expect_true(grepl(htmltools::htmlEscape(trimws(cd$rows$in_brief)), gsub("<strong>|</strong>", "", h), fixed = TRUE) ||
                  grepl(substr(htmltools::htmlEscape(trimws(cd$rows$in_brief)), 1, 40), h, fixed = TRUE), info = id)
    for (c1 in cd$first_checks) expect_true(grepl(substr(htmltools::htmlEscape(trimws(c1)), 1, 40), h, fixed = TRUE), info = id)
    labs <- unique(unlist(lapply(cd$rows$mechanisms, function(m) unlist(m$labels))))
    for (l in labs) expect_true(grepl(paste0(">", toupper(substr(l, 1, 1)), substring(l, 2), "<"), h, fixed = TRUE), info = paste(id, l))
    expect_match(h, "Full card text", fixed = TRUE)
  }
  expect_setequal(cs_card_labels(CARDS$P4), c("Shown", "Supported", "Hypothesis", "Convention"))
  expect_true("Not shown" %in% cs_card_labels(CARDS$L5))
})

test_that("the full card opens with every section, each mechanism with its labels, and links a reference only when a help topic exists", {
  h <- html(cs_full_card(CARDS$P5))
  for (s in c("Summary", "Signature", "In brief", "Likely mechanisms and their evidence labels", "How to tell them apart",
              "What I-SPI shows", "Response", "References")) expect_match(h, s, fixed = TRUE)
  expect_true(length(gregexpr("cs-lab ", h)[[1]]) >= length(CARDS$P5$rows$mechanisms))
  expect_match(h, "<strong>supported</strong>", fixed = TRUE)
  expect_false(grepl("\\*\\*", h)); expect_false(grepl("help-xlink", h, fixed = TRUE))
  reg <- structure(list(glossary.hook_effect = list(id = "glossary.hook_effect", title = "Hook", body = "x", audience = "user")), by_param = list())
  assign("HELP_REGISTRY", reg, envir = globalenv()); on.exit(rm("HELP_REGISTRY", envir = globalenv()), add = TRUE)
  expect_match(html(cs_full_card(CARDS$P5)), "help-xlink", fixed = TRUE)
})

test_that("patterns that could not be assessed are one line with the reason, expandable, and never drawn as fine", {
  na <- list(P3 = list(level = "not_assessed", needs_missing = "samples"), P7 = list(level = "not_assessed", needs_missing = "std_wells"),
             P8 = list(level = "not_assessed", needs_missing = "samples"), L8 = list(level = "not_assessed", needs_missing = "std_wells"))
  v <- ss_view(sd_ok, mk_rows(mk_pat(1, c(fired, na))), 1, METH, KEYS)
  n <- v$cards[v$cards$level == "not_assessed", ]
  expect_equal(nrow(n), 4L)
  h <- html(cs_strip(v, CARDS))
  expect_match(h, "4 patterns could not be assessed: the data they need are missing")
  expect_match(h, "This is not a clean result", fixed = TRUE)
  expect_equal(length(gregexpr('class="cs-na"', h, fixed = TRUE)[[1]]), 1L)
  for (id in n$id) expect_match(h, sprintf("<strong>%s</strong>", id), fixed = TRUE)
  chips <- regmatches(h, gregexpr('(?<=<span class="cs-id">)[A-Z0-9]+', h, perl = TRUE))[[1]]
  expect_false(any(n$id %in% chips))
  nd <- v$cards$id[v$cards$level == "not_detected"]
  m <- regmatches(h, regexpr('(?s)<details class="cs-nd">.*?</details>', h, perl = TRUE))
  expect_false(any(vapply(n$id, function(i) grepl(sprintf("<strong>%s</strong>", i), m, fixed = TRUE), logical(1))))
  expect_match(m, sprintf("%d patterns checked and not detected", length(nd)))
  v2 <- v; v2$cards$level[v2$cards$level %in% c("detected", "indicated")] <- "not_detected"
  expect_match(txt(cs_strip(v2, CARDS)), "No pattern was detected or indicated")
  expect_match(txt(cs_strip(v2, CARDS)), "not a statement that the curve is free of problems")
})

test_that("not detected cards appear only as a collapsed count, with the ids inside", {
  nd <- v1$cards$id[v1$cards$level == "not_detected"]
  h <- html(cs_strip(v1, CARDS))
  m <- regmatches(h, regexpr('(?s)<details class="cs-nd">.*?</details>', h, perl = TRUE))
  expect_match(m, sprintf("%d patterns checked and not detected", length(nd)))
  expect_false(grepl(" open", substr(m, 1, 30), fixed = TRUE))
  chips <- regmatches(h, gregexpr('(?<=<span class="cs-id">)[A-Z0-9]+', h, perl = TRUE))[[1]]
  expect_false(any(nd %in% chips))
})

# ---- overview: a few stored plate fits -----------------------------------------
mk_ov <- function(sources = c("s1", "s2")) {
  cur <- data.frame(curve_id = 1:4, method = METH, fit_job_id = "J", multiplate_group_id = c("gA", "gA", "gB", "gB"),
                    plate = paste0("p", 1:4), stringsAsFactors = FALSE)
  grp <- data.frame(multiplate_group_id = c("gA", "gB"), method = METH, fit_job_id = "J", antigen = "ag", feature = "f",
                    source = sources, stringsAsFactors = FALSE)
  pat <- do.call(rbind, lapply(1:4, function(i) {
    d <- mk_pat(i, list(P4 = list(level = "detected", evidence_json = '{"n_above":3}'),
                        P5 = list(level = if (i == 1) "detected" else "not_detected", evidence_json = '{"levels_affected":1}'),
                        P3 = list(level = "not_assessed", needs_missing = "samples")))
    d[, c("curve_id", "method", "pattern", "level", "reason", "needs_missing", "evidence_json")]
  }))
  list(curve = cur, group = grp, pattern = pat, finding = data.frame())
}
okv <- list(runs = list(current = list(run_id = 1)), text = list(headline = "Checked", detail = "", severity = "ok"))
brief1 <- lapply(CARDS, function(cd) list(title = cd$title, in_brief = cd$rows$in_brief))

test_that("not_assessed is shown distinctly (light purple, a question mark) and never as fine", {
  long <- ov_long_stored(mk_ov(), KEYS)
  expect_true(any(long$level == "not_assessed"))
  cols_all <- ov_columns(long, brief1, keep_unassessed = TRUE); cols_default <- ov_columns(long, brief1)
  expect_true("P3" %in% cols_all$col_id); expect_false("P3" %in% cols_default$col_id)
  note <- html(ov_unassessed_note(long, brief1))
  expect_match(note, "P3"); expect_match(note, "not a clean result")
  h <- html(ov_grid(long, cols_all))
  na_cells <- cells(h)[grepl("ov-not-assessed", cells(h))]
  expect_gt(length(na_cells), 0)
  expect_match(h, 'class="ov-cell ov-not-assessed[^"]*"[^>]*>\\?<', perl = TRUE)
  expect_false(any(grepl("ov-not-detected", na_cells)))
  expect_match(h, "Result: Not assessed (data missing)", fixed = TRUE)
})

test_that("several sources: a summary per source, counts per pattern per source, and a source filter", {
  long <- ov_long_stored(mk_ov(), KEYS, function(x) toupper(x))
  expect_setequal(unique(long$source), c("S1", "S2"))
  cn <- ov_source_counts(long)
  d <- function(s, p) cn$detected[cn$source == s & cn$col_id == p]
  expect_equal(d("S1", "P5"), 1L); expect_equal(d("S2", "P5"), 0L)
  expect_equal(d("S1", "P4"), 2L); expect_equal(d("S2", "P4"), 2L)
  cols <- ov_columns(long, brief1)
  s <- html(ov_source_summary(long, cols))
  expect_match(s, "S1"); expect_match(s, "S2"); expect_match(s, "Across sources")
  expect_match(s, "P5: 1 of 2 plate fits", fixed = TRUE)
  one <- ov_long_stored(mk_ov(c("s1", "s1")), KEYS)
  expect_null(ov_source_summary(one, ov_columns(one, brief1)))
  expect_match(html(ov_grid(long, cols)), ">Source<", fixed = TRUE)
  expect_false(grepl(">Source<", html(ov_grid(one, ov_columns(one, brief1))), fixed = TRUE))
  f <- ov_filter(long, "S1"); expect_equal(unique(f$source), "S1")
  expect_true(nrow(ov_filter(long, "__all__")) == nrow(long))
  only <- ov_filter(long, "S2", only_findings = TRUE)
  expect_true(all(only$row_key %in% long$row_key[long$level %in% c("detected", "indicated")]))
  expect_match(html(ov_view_stored(okv, long, brief = brief1)), "Across sources")
})

test_that("a click is wired only when asked, and carries the curve and the approach", {
  long <- ov_long_stored(mk_ov(), KEYS); cols <- ov_columns(long, brief1)
  expect_false(grepl("setInputValue", html(ov_grid(long, cols))))
  h <- html(ov_grid(long, cols, click_id = "x-overview-cell"))
  expect_match(h, "Shiny.setInputValue(&#39;x-overview-cell&#39;, {curve_id: &#39;", fixed = TRUE)
  expect_match(h, "method: &#39;bayesian&#39;", fixed = TRUE)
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
  reg <- load_help_merged(file.path(dirname(.sdp_find("help_utils.R")), HELP_CONTENT_DIRS))
  expect_false(is.null(reg[["data.results.diagnostics_overview"]]))
  txt <- paste(readLines(.sdp_find("help/data/results.diagnostics_overview.md")), collapse = "\n")
  for (w in c("Not assessed", "LLOQ", "ULOQ", "Light purple", "Click")) expect_match(txt, w, fixed = TRUE)
})

test_that("the help note is registered and the module's help id resolves", {
  if (!exists("load_help")) source(.sdp_find("help_utils.R"))
  d <- c("help", "src/help")[dir.exists(c("help", "src/help"))][1]
  reg <- load_help_merged(list.dirs(d, recursive = FALSE))
  expect_true("compute.standard_curve.card_strip" %in% names(reg))
  e <- reg[["compute.standard_curve.card_strip"]]
  expect_true(all(c("data.results.fit_diagnostics", "data.results.diagnostics_overview") %in% e$see_also))
  for (s in e$see_also) expect_true(s %in% names(reg), info = s)
})

