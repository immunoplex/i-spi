# Layout templates inherit the four import-written fit settings from the settings
# cascade (v1.5.2). Origin: Radboud saw 10000 under the experiment settings and
# 100000 in the downloaded template. No database: the cascade is an in-memory fake
# behind .settings_q, and set_setting/unset_setting are recorded.
library(testthat)
suppressWarnings(suppressMessages({ library(tibble); library(dplyr); library(purrr) }))
src <- function(f) for (p in c(file.path("src", f), f)) if (file.exists(p)) { source(p); return(invisible()) }
src("settings_cascade_access.R")
if (!exists("%||%")) `%||%` <- function(a, b) if (is.null(a)) b else a
if (!exists("clean_antigen_label")) assign("clean_antigen_label", function(x) x, envir = globalenv())   # batch_layout_functions.R
src("generate_layout_template_ref.R")
src("reader_elisa_parsers.R")
src("generate_flowjo_layout_template.R")
src("plate_validator_functions.R")
src("assay_import_contract.R")

# ---- a fake settings cascade -------------------------------------------------
# rows: project, study, experiment, feature, antigen, param, value, updated_at
NONE <- "__none__"
row <- function(param, value, project = -1, study = NONE, experiment = NONE, feature = NONE,
                antigen = NONE, at = "2026-01-01")
  data.frame(project = project, study = study, experiment = experiment, feature = feature,
             antigen = antigen, param = param, value = as.character(value), updated_at = at,
             stringsAsFactors = FALSE)
SYSTEM <- rbind(row("standard_curve_concentration", 10000), row("l_asy_min_constraint", 0),
                row("l_asy_max_constraint", 0), row("l_asy_constraint_method", "default"))
tier_of <- function(d) ifelse(d$project != -1 & d$study != NONE & d$experiment != NONE & d$feature != NONE & d$antigen != NONE, 5L,
                       ifelse(d$project != -1 & d$study != NONE & d$experiment != NONE & d$feature != NONE, 4L,
                       ifelse(d$project != -1 & d$study != NONE & d$experiment != NONE, 3L,
                       ifelse(d$project != -1 & d$study != NONE, 2L, ifelse(d$project != -1, 1L, 0L)))))
fake_q <- function(store) function(pool, sql, params = list()) {
  if (isTRUE(attr(store, "broken"))) return(data.frame())
  if (grepl("resolve_settings", sql, fixed = TRUE)) {            # (project, study, exp, feat, antigen, param)
    p <- params
    d <- store[store$param == p[[6]] & (store$project == p[[1]] | store$project == -1) &
               (store$study == p[[2]] | store$study == NONE) & (store$experiment == p[[3]] | store$experiment == NONE) &
               (store$feature == p[[4]] | store$feature == NONE) & (store$antigen == p[[5]] | store$antigen == NONE), ]
    if (!nrow(d)) return(data.frame())
    d$tier <- tier_of(d); d <- d[order(-d$tier), ][1, ]
    return(data.frame(value_text = d$value, tier_rank = d$tier, stringsAsFactors = FALSE))
  }
  if (grepl("ORDER BY updated_at", sql, fixed = TRUE)) {         # (project, study, param, feat, antigen, own exp)
    p <- params
    d <- store[store$project == p[[1]] & store$study == p[[2]] & store$param == p[[3]] &
               store$feature == p[[4]] & store$antigen == p[[5]] & store$experiment != NONE & store$experiment != p[[6]], ]
    if (!nrow(d)) return(data.frame())
    d <- d[order(d$updated_at, decreasing = TRUE), ][1, ]
    return(data.frame(experiment_accession = d$experiment, v = d$value, stringsAsFactors = FALSE))
  }
  data.frame()
}
with_store <- function(store, code) {
  old <- .settings_q; assign(".settings_q", fake_q(store), envir = globalenv())
  on.exit(assign(".settings_q", old, envir = globalenv()), add = TRUE)
  force(code)
}
K <- function(exp, feat, ant) data.frame(experiment = exp, feature = feat, antigen = ant, stringsAsFactors = FALSE)
TOP <- "standard_curve_max_concentration"
tdef <- function(store, col = TOP, keys = K("E2", "IgG", "PT"))
  with_store(store, template_default_for_keys(NULL, 105L, "S", col, keys))

test_that("template cell: cascade value, else system default, else backup; sibling step off by default", {
  # nothing set anywhere: the system default
  r <- tdef(SYSTEM); expect_equal(r$value, 10000); expect_identical(r$source, "system default")
  # a study-level value (what a user sets once)
  st <- rbind(SYSTEM, row("standard_curve_concentration", 20000, project = 105, study = "S"))
  r <- tdef(st); expect_equal(r$value, 20000); expect_identical(r$source, "cascade")
  # project level
  pr <- rbind(SYSTEM, row("standard_curve_concentration", 30000, project = 105))
  expect_equal(tdef(pr)$value, 30000)
  # the experiment's own earlier value (re-import) outranks the study
  own <- rbind(st, row("standard_curve_concentration", 5000, project = 105, study = "S", experiment = "E2",
                       feature = "IgG", antigen = "PT"))
  expect_equal(tdef(own)$value, 5000)
  # another experiment of the study, same feature and antigen: IGNORED by default ...
  sib <- rbind(SYSTEM, row("standard_curve_concentration", 7000, project = 105, study = "S", experiment = "E1",
                           feature = "IgG", antigen = "PT", at = "2026-02-01"))
  r <- tdef(sib); expect_equal(r$value, 10000); expect_identical(r$source, "system default")
  # ... and used only when switched on: it outranks the system default
  op <- options(ispi.import_sibling_default = TRUE); on.exit(options(op), add = TRUE)
  r <- tdef(sib); expect_equal(r$value, 7000); expect_identical(r$source, "study sibling")
  # the most recently changed sibling wins
  sib2 <- rbind(sib, row("standard_curve_concentration", 9000, project = 105, study = "S", experiment = "E0",
                         feature = "IgG", antigen = "PT", at = "2026-03-01"))
  expect_equal(tdef(sib2)$value, 9000)
  # an explicit study value outranks a sibling
  expect_equal(tdef(rbind(sib, row("standard_curve_concentration", 20000, project = 105, study = "S")))$value, 20000)
  # a sibling for another feature or antigen is not used
  other <- rbind(SYSTEM, row("standard_curve_concentration", 7000, project = 105, study = "S", experiment = "E1",
                             feature = "IgA", antigen = "PT"))
  expect_equal(tdef(other)$value, 10000)
  options(op)
  # the lookup itself fails: the backup, 10000 (not 100000)
  broken <- SYSTEM; attr(broken, "broken") <- TRUE
  r <- tdef(broken); expect_equal(r$value, 10000); expect_identical(r$source, "backup")
})

test_that("all four parameters resolve, typed; several keys at once", {
  st <- rbind(SYSTEM, row("l_asy_constraint_method", "user_defined", project = 105, study = "S"),
              row("standard_curve_concentration", 20000, project = 105, study = "S", experiment = "E2",
                  feature = "IgA", antigen = "PT"))
  keys <- rbind(K("E2", "IgG", "PT"), K("E2", "IgA", "PT"))
  r <- tdef(st, TOP, keys); expect_equal(r$value, c(10000, 20000))
  m <- tdef(st, "l_asy_constraint_method", keys); expect_identical(m$value, c("user_defined", "user_defined"))
  expect_equal(tdef(st, "l_asy_min_constraint", keys)$value, c(0, 0))
})

test_that("import_default_values never returns blank", {
  keys <- rbind(K("E", "IgG", "PT"), K("E", "IgG", "FHA"))
  expect_equal(import_default_values(NULL, TOP, keys), c(10000, 10000))
  expect_identical(import_default_values(NULL, "l_asy_constraint_method", keys), c("default", "default"))
  expect_equal(import_default_values(function(col, k) c(20000, NA), TOP, keys), c(20000, 10000))
  expect_equal(import_default_values(function(col, k) 1, TOP, keys), c(10000, 10000))      # wrong length
  expect_equal(import_default_values(function(col, k) stop("db down"), TOP, keys), c(10000, 10000))
  expect_identical(import_default_values(function(col, k) c("", "range_of_blanks"), "l_asy_constraint_method", keys),
                   c("default", "range_of_blanks"))
})

# ---- builders ----------------------------------------------------------------
study_value <- function(v) function(col, keys) {
  if (col == TOP) rep(v, nrow(keys)) else import_default_values(NULL, col, keys)
}

test_that("bead antigen_list is pre-filled from the cascade; without a lookup the backup, never blank", {
  plates <- data.frame(source_file = "f", Well = "A1", Type = "S", Description = "x", plateid = "p",
                       PT = 1, FHA = 2, check.names = FALSE)
  ag <- build_antigen_df(plates, "S", "E", 1L, feature = "IgG", cascade_default = study_value(20000))
  expect_equal(ag$standard_curve_max_concentration, c(20000, 20000))
  ag0 <- build_antigen_df(plates, "S", "E", 1L)
  expect_equal(ag0$standard_curve_max_concentration, c(10000, 10000))
  expect_identical(ag0$l_asy_constraint_method, c("default", "default"))
  expect_equal(c(ag0$l_asy_min_constraint, ag0$l_asy_max_constraint), c(0, 0, 0, 0))
  seen <- NULL
  build_antigen_df(plates, "S", "E", 1L, feature = "IgG",
                   cascade_default = function(col, keys) { seen <<- keys; NULL })
  expect_identical(unique(seen$experiment), "E"); expect_identical(unique(seen$feature), "IgG")
  expect_identical(seen$antigen, c("PT", "FHA"))
})

test_that("flow antigen_list: one row per isotype, looked up at that isotype's experiment", {
  dil <- data.frame(antibody = c("IgG", "IgA", "IgM"), antigen = "PT", stype = "X", source = "src")
  seen <- NULL
  x <- NULL
  capture.output(x <- build_flowjo_antigen_list(dil, 1L, "S", "Plate3",
        cascade_default = function(col, keys) { if (col == TOP) seen <<- keys; study_value(20000)(col, keys) }))
  expect_equal(x$standard_curve_max_concentration, c(20000, 20000, 20000))
  expect_identical(seen$experiment, c("Plate3_IgG", "Plate3_IgA", "Plate3_IgM"))   # the commit's names
  expect_identical(seen$feature, c("IgG", "IgA", "IgM"))
  expect_identical(.flow_unit_experiment("Plate3", "IgG"), "Plate3_IgG")
  capture.output(x0 <- build_flowjo_antigen_list(dil, 1L, "S", "Plate3"))
  expect_equal(x0$standard_curve_max_concentration, c(10000, 10000, 10000))
  expect_false(anyNA(x0[c("standard_curve_max_concentration", "l_asy_min_constraint",
                          "l_asy_max_constraint", "l_asy_constraint_method")]))
})

test_that("ELISA antigen_list: per antigen, or per (antigen, feature) when an antigen has several", {
  one <- data.frame(antigen = c("PT", "PT", "FHA"), feature = "A450")
  e1 <- build_elisa_antigen_list(one, "S", "E", 1L, cascade_default = study_value(20000))
  expect_identical(e1$antigen_abbreviation, c("PT", "FHA")); expect_false("feature" %in% names(e1))
  expect_equal(e1$standard_curve_max_concentration, c(20000, 20000))
  two <- data.frame(antigen = c("PT", "PT", "FHA"), feature = c("A450", "A620", "A450"))
  per <- function(col, keys) if (col == TOP) ifelse(keys$feature == "A620", 5000, 20000) else
    import_default_values(NULL, col, keys)
  e2 <- build_elisa_antigen_list(two, "S", "E", 1L, cascade_default = per)
  expect_identical(e2$feature, c("A450", "A620", "A450")[c(1, 2, 3)][seq_len(nrow(e2))])
  expect_identical(paste(e2$antigen_abbreviation, e2$feature), c("PT A450", "PT A620", "FHA A450"))
  expect_equal(e2$standard_curve_max_concentration, c(20000, 5000, 20000))
  expect_equal(build_elisa_antigen_list(one, "S", "E", 1L)$standard_curve_max_concentration, c(10000, 10000))
})

# ---- the import writer -------------------------------------------------------
default_baseline <- function(col, ft) IMPORT_PARAM_BACKUP[[col]]
run_writer <- function(df, baseline = default_baseline,
                       pairs = data.frame(feature = c("IgA", "IgG", "IgM"), antigen = "PT")) {
  calls <- list(); saved <- list()
  for (nm in c(".curve_lookup_pairs", "set_setting", "unset_setting", "import_baseline_for_keys"))
    saved[[nm]] <- get(nm, envir = globalenv())
  on.exit(for (nm in names(saved)) assign(nm, saved[[nm]], envir = globalenv()), add = TRUE)
  assign(".curve_lookup_pairs", function(...) pairs, envir = globalenv())
  assign("set_setting", function(pool, project, study, param_name, value, user, experiment, feature, antigen)
    calls[[length(calls) + 1L]] <<- list(op = "set", param = param_name, value = value, feature = feature,
                                         antigen = antigen, experiment = experiment), envir = globalenv())
  assign("unset_setting", function(pool, project, study, param_name, experiment, feature, antigen)
    calls[[length(calls) + 1L]] <<- list(op = "unset", param = param_name, feature = feature,
                                         antigen = antigen, experiment = experiment), envir = globalenv())
  assign("import_baseline_for_keys", function(pool, project, study, template_col, keys) {
    b <- baseline(template_col, keys$feature)
    data.frame(keys, value = if (template_col == "l_asy_constraint_method") as.character(b) else
      suppressWarnings(as.numeric(b)), tier_rank = 0L, stringsAsFactors = FALSE)
  }, envir = globalenv())
  res <- suppressMessages(capture.output(r <- write_antigen_settings_to_cascade(NULL, df, 105L, "S", "Plate3_IgG")))
  list(calls = calls, result = r)
}
fam <- function(top, ...) data.frame(antigen = "PT", standard_curve_concentration = top,
                                     l_asy_min_constraint = 0, l_asy_max_constraint = 0,
                                     l_asy_constraint_method = "default", ..., stringsAsFactors = FALSE)
ops <- function(w, op, param = NULL) Filter(function(c) c$op == op && (is.null(param) || c$param == param), w$calls)

test_that("a cell equal to the cascade writes nothing and removes an older copy", {
  w <- run_writer(fam(10000))
  expect_length(ops(w, "set"), 0L)
  expect_length(ops(w, "unset", "standard_curve_concentration"), 3L)     # IgA, IgG, IgM: no feature column
  expect_identical(w$result$written, 0L)
  expect_identical(w$result$inherited, 12L)                              # 4 parameters x 3 features
})

test_that("a different cell is an override for THIS experiment, feature and antigen", {
  w <- run_writer(fam(5000))
  s <- ops(w, "set", "standard_curve_concentration")
  expect_length(s, 3L)
  expect_identical(unique(vapply(s, function(c) c$experiment, "")), "Plate3_IgG")
  expect_equal(unique(vapply(s, function(c) c$value, 1)), 5000)
  expect_length(ops(w, "set", "l_asy_min_constraint"), 0L)               # the other three equal the cascade
  expect_identical(w$result$written, 3L)
})

test_that("stale template by design: the study value changed after download, the cell overrides", {
  # downloaded at 10000, the study is now 15000: the cell differs from the cascade, so it is written
  w <- run_writer(fam(10000), baseline = function(col, ft) if (col == TOP) 15000 else default_baseline(col, ft))
  s <- ops(w, "set", "standard_curve_concentration")
  expect_length(s, 3L); expect_equal(s[[1]]$value, 10000)
})

test_that("rows that name a feature apply to that feature only (flow combined experiment)", {
  df <- rbind(fam(20000, feature = "IgA"), fam(10000, feature = "IgG"), fam(10000, feature = "IgM"))
  w <- run_writer(df)
  s <- ops(w, "set", "standard_curve_concentration")
  expect_length(s, 1L); expect_identical(s[[1]]$feature, "IgA"); expect_equal(s[[1]]$value, 20000)
  u <- ops(w, "unset", "standard_curve_concentration")
  expect_setequal(vapply(u, function(c) c$feature, ""), c("IgG", "IgM"))
})

test_that("a blank cell follows the cascade; features absent from curve_lookup are skipped", {
  w <- run_writer(fam(NA_real_))
  expect_length(ops(w, "set"), 0L)
  w2 <- run_writer(fam(5000), pairs = data.frame(feature = "IgG", antigen = "PT"))
  expect_length(ops(w2, "set", "standard_curve_concentration"), 1L)
  w3 <- run_writer(fam(5000), pairs = NULL)
  expect_length(w3$calls, 0L)
})

# ---- validation: blank is an error --------------------------------------------
al_sheet <- function(top = 10000, method = "default", mn = 0, mx = 0) {
  d <- data.frame(project_id = 105L, study_name = "S", experiment_name = "E",
                  antigen_label_on_plate = "PT", antigen_abbreviation = "PT", feature = "IgG",
                  standard_curve_max_concentration = top, l_asy_constraint_method = method,
                  l_asy_min_constraint = mn, l_asy_max_constraint = mx, antigen_family = "PT",
                  antigen_name = "PT", virus_bacterial_strain = NA, antigen_source = "x",
                  catalog_number = NA, stringsAsFactors = FALSE)
  d
}
issues_for <- function(al) {
  one <- data.frame(x = 1)
  sheets <- stats::setNames(rep(list(one), length(AI_SHEET_NAMES)), AI_SHEET_NAMES)
  sheets$antigen_list <- al
  sheets$assay_response_long <- data.frame(antigen = "PT", feature = "IgG", stringsAsFactors = FALSE)
  iss <- suppressWarnings(validate_layout_sheets(sheets, list()))
  iss[iss$sheet == "antigen_list" & iss$column %in% names(IMPORT_PARAM_MAP), , drop = FALSE]
}

test_that("antigen_list settings: a complete row passes; blanks, text and bad values are errors", {
  expect_identical(nrow(issues_for(al_sheet())), 0L)
  b <- issues_for(al_sheet(top = NA_real_)); expect_identical(b$severity, "error")
  expect_match(b$message, "required"); expect_match(b$message, "10000")
  expect_identical(issues_for(al_sheet(top = ""))$severity, "error")
  expect_match(issues_for(al_sheet(top = "ten thousand"))$message, "non-numeric")
  expect_match(issues_for(al_sheet(top = 0))$message, "0 or less")
  expect_match(issues_for(al_sheet(top = -5))$message, "0 or less")
  w <- issues_for(al_sheet(top = 1e10)); expect_identical(w$severity, "warning")
  expect_identical(issues_for(al_sheet(top = 0.0001))$severity, "warning")
  expect_identical(issues_for(al_sheet(top = 100000))$severity %||% character(), character())   # a high value is the user's choice
  expect_match(issues_for(al_sheet(method = "magic"))$message, "unknown value")
  expect_identical(issues_for(al_sheet(method = NA_character_))$severity, "error")
  expect_identical(issues_for(al_sheet(mn = NA_real_))$severity, "error")
  expect_match(issues_for(al_sheet(mx = "x"))$message, "non-numeric")
})

test_that("the backup constants equal the system seeds", {
  expect_equal(IMPORT_PARAM_BACKUP$standard_curve_max_concentration, 10000)
  expect_equal(IMPORT_PARAM_BACKUP[c("l_asy_min_constraint", "l_asy_max_constraint")], list(l_asy_min_constraint = 0, l_asy_max_constraint = 0))
  expect_identical(IMPORT_PARAM_BACKUP$l_asy_constraint_method, "default")
  expect_true(IMPORT_PARAM_BACKUP$l_asy_constraint_method %in% IMPORT_CONSTRAINT_METHODS)
  expect_setequal(names(IMPORT_PARAM_MAP), names(IMPORT_PARAM_BACKUP))
})
