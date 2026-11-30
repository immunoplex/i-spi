# Long cells in the Data-tab tables (calib_run.params, manifest): the
# interactive table shows a one-line summary and a "View" link; the full value
# opens in a modal. Downloads keep the full value. No database.
library(testthat)
for (p in c("src/data_dictionary.R", "data_dictionary.R")) if (file.exists(p)) { source(p); break }
for (p in c("src/data_tab_module.R", "data_tab_module.R")) if (file.exists(p)) { source(p); break }

params <- as.character(jsonlite::toJSON(list(
  chains = 4, noise_model = "add_prop", response_adjustment = list(offset = 0.25),
  hook = list(handling = "mask", curves = data.frame(curve_id = 1:40, hook_detected = TRUE)),
  groups = list(list(curve_ids = 1:40))), auto_unbox = TRUE))
run <- data.frame(job_id = c("J1", "J2"), method = "bayesian", status = "completed",
                  params = c(params, NA), manifest = c('{"version":"v1.4.1"}', ""),
                  stringsAsFactors = FALSE)

test_that("only columns with a cell over the limit are compacted", {
  expect_identical(.dt_long_cols(run), "params")
  expect_identical(.dt_long_cols(run, n = 10), c("params", "manifest"))
  expect_identical(.dt_long_cols(data.frame(x = 1:3)), character(0))
  expect_identical(.dt_long_cols(NULL), character(0))
})

test_that("a long cell becomes a View link with a summary; other columns stay escaped", {
  cmp <- .dt_compact_long_cols(run, "calib_run")
  expect_match(cmp$df$params[1], "Shiny.setInputValue('data_tab_cell_view', {table: 'calib_run', col: 'params', row: 1}",
               fixed = TRUE)
  expect_match(cmp$df$params[1], ">View</a>")
  expect_match(cmp$df$params[1], "{5 keys} ", fixed = TRUE)
  expect_identical(cmp$df$params[2], "")                       # NA -> empty, no link
  expect_identical(cmp$df$manifest, run$manifest)              # short: unchanged
  expect_identical(cmp$escape, c(1L, 2L, 3L, 5L))              # every column but params
  expect_identical(.dt_compact_long_cols(run[, 1:3], "calib_run")$escape, TRUE)
})

test_that("summaries: object keys, array items, plain text; summary text is escaped", {
  expect_match(.dt_cell_summary('{"a":1}'), "^\\{1 key\\} 7 B$")
  expect_match(.dt_cell_summary("[1,2,3]"), "^\\[3 items\\] ")
  expect_match(.dt_cell_summary(strrep("x", 2000)), "^x{60}… 2\\.0 kB$")
  expect_identical(.dt_cell_summary(NA_character_), "")
  long_html <- data.frame(note = paste0("<b>", strrep("y", 200), "</b>"))
  expect_false(grepl("<b>", .dt_compact_long_cols(long_html, "calib_run")$df$note, fixed = TRUE))
})

test_that("list cells (jsonb as a list) are serialised", {
  df <- data.frame(job_id = "J1"); df$params <- list(list(a = strrep("z", 200), b = 1:3))
  expect_identical(.dt_long_cols(df), "params")
  expect_match(.dt_cell_text(df$params), '"b":[1,2,3]', fixed = TRUE)
})

test_that("the modal shows the value pretty-printed, titled with the job", {
  html <- as.character(.dt_cell_modal("calib_run", "params", params, "job J1"))
  expect_match(html, "Run · params · job J1", fixed = TRUE)
  expect_match(html, '\n  "noise_model": "add_prop"', fixed = TRUE)
  expect_match(as.character(.dt_cell_modal("calib_run", "notes", "not json", NULL)), "not json")
})
