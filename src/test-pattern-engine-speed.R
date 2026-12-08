# =============================================================================
# test-pattern-engine-speed.R  --  the faster helpers of the pattern engine give the
# same result as the implementations they replaced (v1.12.2).
# Run from src/:  Rscript -e "setwd('src'); testthat::test_file('test-pattern-engine-speed.R')"
#
# The previous implementations are kept below as ref_*(), copied unchanged from v1.12.1,
# and compared with identical() on hand-made cases and on a random data set. The hand
# cases cover: no pairs, one pair, ties in the dilution factor, a missing LLOQ, the
# dilution formats, several curves.
# =============================================================================
library(testthat)
if (!exists("pattern_evaluate")) {
  root <- c(".", "src", "..", "../src")
  hit  <- root[file.exists(file.path(root, "pattern_engine.R"))][1]
  if (is.na(hit)) stop("cannot find src/ -- run from the repo root")
  source(file.path(hit, "pattern_engine.R"))
}

# ---- references: the v1.12.1 code, unchanged ------------------------------------------------
ref_pairs <- function(ctx, thresh) {
  s <- ctx$samples
  if (!.fd_has(s, c("curve_id", "sampleid", "dilution", "final_concentration"))) return(NULL)
  s <- s[as.character(s$curve_id) %in% ctx$curve_ids, , drop = FALSE]
  if (!nrow(s)) return(NULL)
  s$conc <- .fd_n(s$final_concentration)
  s$fac <- .pe_dil_factor(s$dilution)
  ok <- is.finite(s$conc) & s$conc > 0 & is.finite(s$fac)
  if ("censor_class" %in% names(s)) ok <- ok & s$censor_class %in% "quantified"
  s <- s[ok, , drop = FALSE]
  chr <- function(col) if (col %in% names(s)) as.character(s[[col]]) else rep("", nrow(s))
  s$key <- paste(s$curve_id, s$sampleid, chr("patientid"), chr("timeperiod"), sep = "|")
  pre <- if ("predicted_log10_concentration" %in% names(s)) .fd_n(s$predicted_log10_concentration) else rep(NA_real_, nrow(s))
  s$pre <- ifelse(is.finite(pre), pre, log10(s$conc) - log10(s$fac))
  dg <- ctx$diag
  lloq <- if (.fd_has(dg, c("curve_id", "lloq_log10"))) stats::setNames(.fd_n(dg$lloq_log10), as.character(dg$curve_id)) else NULL
  empty <- data.frame(curve_id = character(0), key = character(0), gap = numeric(0), position = numeric(0),
                      flagged = logical(0), class = character(0), stringsAsFactors = FALSE)
  if (!nrow(s)) return(empty)
  rows <- lapply(split(seq_len(nrow(s)), s$key), function(ix) {
    g <- s[ix, , drop = FALSE]
    if (length(unique(g$fac)) < 2L) return(NULL)
    hi <- g[which.max(g$fac), , drop = FALSE]; lo <- g[which.min(g$fac), , drop = FALSE]
    gap <- log10(hi$conc) - log10(lo$conc)
    ll <- if (!is.null(lloq)) unname(lloq[as.character(hi$curve_id)]) else NA_real_
    pos <- if (length(ll) == 1L && is.finite(ll)) hi$pre - ll else NA_real_
    data.frame(curve_id = as.character(hi$curve_id), key = hi$key, gap = gap, position = pos,
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  if (is.null(out)) return(empty)
  out$flagged <- out$gap > .th(thresh, "pair_gap_log10") + .pe_eps
  band <- .th(thresh, "pair_lloq_band_log10")
  out$class <- ifelse(is.finite(out$position), ifelse(out$position <= band + .pe_eps, "L9", "P8"), NA_character_)
  rownames(out) <- NULL
  out
}
ref_hook_table <- function(ctx, thresh) {
  hk <- ctx$run$hook
  rec <- if (!is.null(hk) && identical(hk$handling, "mask") && .fd_has(hk$curves, "curve_id")) hk$curves else NULL
  sh <- ctx$std_hook
  thr <- .th(thresh, "hook_drop_log10")
  gt <- ctx$gate
  atb <- if (.fd_has(gt, c("curve_id", "gate", "passed")))
    unique(as.character(gt$curve_id[gt$gate == "at_bound" & !(gt$passed %in% TRUE)])) else character(0)
  rows <- lapply(ctx$curve_ids, function(cid) {
    r <- if (!is.null(rec)) rec[rec$curve_id == cid, , drop = FALSE] else NULL
    if (!is.null(r) && nrow(r)) {
      depth <- .fd_or(.fd_n(r$n_affected[1]), .fd_n(r$peak_rank[1]) - 1)
      if (is.na(depth) && is.finite(.fd_n(r$peak_rank[1]))) depth <- .fd_n(r$peak_rank[1]) - 1
      hooked <- r$hook_detected[1] %in% TRUE
      return(data.frame(curve_id = cid, source = "worker record", hooked = hooked, depth = if (hooked) depth else 0,
                        unresolved = r$unresolved[1] %in% TRUE, at_bound = hooked && cid %in% atb,
                        max_drop_sd = .fd_n(r$max_drop_sd[1]), drop_log10 = NA_real_,
                        guard = as.character(.fd_or(r$guard[1], NA)), stringsAsFactors = FALSE))
    }
    s <- if (.fd_has(sh, c("curve_id", "peak_rank", "drop_log10"))) sh[sh$curve_id == cid, , drop = FALSE] else NULL
    if (!is.null(s) && nrow(s)) {
      pr <- .fd_n(s$peak_rank[1]); dr <- .fd_n(s$drop_log10[1])
      hooked <- is.finite(pr) && pr > 1 && is.finite(dr) && dr > thr
      return(data.frame(curve_id = cid, source = "standards drop", hooked = hooked, depth = if (hooked) pr - 1 else 0,
                        unresolved = FALSE, at_bound = hooked && cid %in% atb, max_drop_sd = NA_real_, drop_log10 = dr,
                        guard = NA_character_, stringsAsFactors = FALSE))
    }
    data.frame(curve_id = cid, source = NA_character_, hooked = NA, depth = NA_real_, unresolved = NA, at_bound = NA,
               max_drop_sd = NA_real_, drop_log10 = NA_real_, guard = NA_character_, stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}
ref_wells <- function(ctx, cid = NULL, from = "std_wells") {
  w <- ctx[[from]]
  if (!is.data.frame(w) || !nrow(w) || !all(c("curve_id", "dilution", "assay_response_raw") %in% names(w))) return(NULL)
  if (!is.null(cid)) w <- w[as.character(w$curve_id) == cid, , drop = FALSE]
  else if (identical(from, "std_wells")) w <- w[as.character(w$curve_id) %in% ctx$curve_ids, , drop = FALSE]
  if (!nrow(w)) return(NULL)
  data.frame(curve_id = as.character(w$curve_id),
             well = if ("well" %in% names(w)) as.character(w$well) else NA_character_,
             dilution = .fd_n(w$dilution), raw = .fd_n(w$assay_response_raw),
             included = if ("included" %in% names(w)) w$included %in% TRUE else TRUE,
             excl = if ("exclusion_reason" %in% names(w)) ifelse(is.na(w$exclusion_reason), "none", as.character(w$exclusion_reason)) else "none",
             stringsAsFactors = FALSE)
}
ref_blank_row <- function(ctx, cid) {
  b <- ctx$blanks
  if (!is.data.frame(b)) return(NULL)
  r <- if (nrow(b)) b[as.character(b$curve_id) == cid, , drop = FALSE] else b
  if (!nrow(r)) return(data.frame(n_blank = 0, blank_mean = NA_real_, blank_sd = NA_real_))
  data.frame(n_blank = sum(.fd_n(r$n_blank), na.rm = TRUE), blank_mean = .fd_n(r$blank_mean[1]),
             blank_sd = .fd_n(.fd_or(r$blank_sd[1], NA)))
}

# ---- fixtures -----------------------------------------------------------------------------------
smp <- function(curve, sample, dil, conc, pre = NA_real_, cls = "quantified", pat = "p1", tp = "d0")
  data.frame(curve_id = curve, sampleid = sample, patientid = pat, timeperiod = tp, dilution = dil,
             final_concentration = conc, predicted_log10_concentration = pre, censor_class = cls, stringsAsFactors = FALSE)
pctx <- function(samples, lloq = c(`1` = 1, `2` = 2)) {
  cids <- unique(as.character(samples$curve_id))
  dg <- if (is.null(lloq)) NULL else data.frame(curve_id = names(lloq), lloq_log10 = unname(lloq), stringsAsFactors = FALSE)
  list(samples = samples, curve_ids = cids, diag = dg)
}
same_pairs <- function(ctx) expect_identical(.pe_pairs(ctx, PATTERN_THRESH), ref_pairs(ctx, PATTERN_THRESH))

# ---- sample pairs ---------------------------------------------------------------------------------
test_that("pairs: no usable samples, missing columns, no pairs", {
  nq <- pctx(smp("1", "a", "1:100", 5, cls = "below_lloq"))
  same_pairs(nq)                                                                       # nothing quantified
  expect_identical(nrow(.pe_pairs(nq, PATTERN_THRESH)), 0L)
  ctx <- pctx(smp("1", "a", "1:100", 5)); ctx$samples$dilution <- NULL
  expect_null(.pe_pairs(ctx, PATTERN_THRESH)); expect_null(ref_pairs(ctx, PATTERN_THRESH))
  same_pairs(pctx(rbind(smp("1", "a", "1:100", 5), smp("1", "b", "1:100", 6))))        # one dilution only
  one <- pctx(rbind(smp("1", "a", "1:100", 5), smp("1", "a", "1:100", 6)))
  expect_identical(nrow(.pe_pairs(one, PATTERN_THRESH)), 0L)
  same_pairs(one)
  same_pairs(pctx(smp("9", "a", "1:100", 5)))                                          # curve outside the unit
})

test_that("pairs: one pair, gap, position, class and the LLOQ lookup", {
  s <- rbind(smp("1", "a", "1:100", 1000, pre = 2.9), smp("1", "a", "1:400", 1500, pre = 2.5))
  p <- .pe_pairs(pctx(s), PATTERN_THRESH); same_pairs(pctx(s))
  expect_identical(nrow(p), 1L)
  expect_equal(p$gap, log10(1500) - log10(1000)); expect_true(p$flagged)
  expect_equal(p$position, 2.5 - 1); expect_identical(p$class, "P8")
  s2 <- rbind(smp("1", "a", "1:100", 1000, pre = 1.2), smp("1", "a", "1:400", 1010, pre = 1.3))
  p2 <- .pe_pairs(pctx(s2), PATTERN_THRESH); same_pairs(pctx(s2))
  expect_identical(p2$class, "L9"); expect_false(p2$flagged)
})

test_that("pairs: ties in the dilution factor take the first row, as before", {
  s <- rbind(smp("1", "a", "1:100", 1000, pre = 3), smp("1", "a", "1:100", 2000, pre = 3.3),
             smp("1", "a", "1:400", 900, pre = 2.6), smp("1", "a", "1:400", 5000, pre = 3.7))
  same_pairs(pctx(s))
  p <- .pe_pairs(pctx(s), PATTERN_THRESH)
  expect_equal(p$gap, log10(900) - log10(1000))          # first row of each extreme
  same_pairs(pctx(s[rev(seq_len(nrow(s))), ]))
})

test_that("pairs: missing LLOQ gives class NA; a curve missing from the LLOQ table gives NA too", {
  s <- rbind(smp("1", "a", "1:100", 1000, pre = 2.9), smp("1", "a", "1:400", 1500, pre = 2.5))
  p <- .pe_pairs(pctx(s, lloq = NULL), PATTERN_THRESH); same_pairs(pctx(s, lloq = NULL))
  expect_true(is.na(p$position)); expect_true(is.na(p$class))
  same_pairs(pctx(s, lloq = c(`7` = 1)))
  expect_true(is.na(.pe_pairs(pctx(s, lloq = c(`7` = 1)), PATTERN_THRESH)$class))
  same_pairs(pctx(s, lloq = c(`1` = NA_real_)))
})

test_that("pairs: dilution formats, several curves and keys, row order of the keys", {
  s <- rbind(smp("2", "b", "1/200", 800, pre = 2.1), smp("2", "b", "800", 1000, pre = 1.6), smp("2", "b", "0.01", 700, pre = 2.4),
             smp("1", "a", "1:100", 100, pre = 2), smp("1", "a", "1:1000", 300, pre = 1.4),
             smp("1", "c", "1:100", 100, pre = 2, pat = "p2"), smp("1", "c", "1:1000", 90, pre = 1.4, pat = "p2"),
             smp("1", "c", "1:50", 100, pre = 2, tp = "d28"))
  same_pairs(pctx(s))
  expect_identical(.pe_pairs(pctx(s), PATTERN_THRESH)$key, ref_pairs(pctx(s), PATTERN_THRESH)$key)
})

test_that("pairs: a random data set gives the identical frame", {
  set.seed(11)
  n <- 900
  s <- smp(sample(c("1", "2", "3"), n, TRUE), sample(sprintf("s%02d", 1:60), n, TRUE),
           sample(c("1:50", "1:100", "1:400", "1:1600", "garbage"), n, TRUE), 10^runif(n, 0, 4),
           pre = runif(n, 0, 4), cls = sample(c("quantified", "quantified", "below_lloq"), n, TRUE),
           pat = sample(c("p1", "p2"), n, TRUE), tp = sample(c("d0", "d28"), n, TRUE))
  ctx <- pctx(s, lloq = c(`1` = 1.1, `2` = 0.6, `3` = 1.4)); ctx$curve_ids <- c("1", "2", "3")
  p <- .pe_pairs(ctx, PATTERN_THRESH)
  expect_gt(nrow(p), 50L)
  expect_identical(p, ref_pairs(ctx, PATTERN_THRESH))
})

# ---- standard wells, blank rows, hook table --------------------------------------------------
wells <- function() data.frame(curve_id = rep(c("1", "2"), each = 6), well = paste0("w", 1:12),
  dilution = rep(c(50, 150, 450), 4), assay_response_raw = c(900, 700, 300, 880, 690, 310, NA, 5, 100, 40, 20, 10),
  included = rep(c(TRUE, TRUE, FALSE, TRUE), 3), exclusion_reason = rep(c(NA, NA, "prozone"), 4), stringsAsFactors = FALSE)

test_that("wells: per curve, whole unit, other plates, optional columns and no match", {
  w <- wells(); ctx <- list(std_wells = w, curve_ids = c("1", "2"), other_plates = w[w$curve_id == "2", ])
  expect_identical(.pe_wells(ctx, "1"), ref_wells(ctx, "1")); expect_identical(.pe_wells(ctx, "2"), ref_wells(ctx, "2"))
  expect_identical(.pe_wells(ctx), ref_wells(ctx))
  expect_identical(.pe_wells(ctx, NULL, "other_plates"), ref_wells(ctx, NULL, "other_plates"))
  expect_null(.pe_wells(ctx, "9")); expect_null(ref_wells(ctx, "9"))
  ctx2 <- ctx; ctx2$std_wells$well <- NULL; ctx2$std_wells$included <- NULL; ctx2$std_wells$exclusion_reason <- NULL
  expect_identical(.pe_wells(ctx2, "1"), ref_wells(ctx2, "1")); expect_identical(.pe_wells(ctx2), ref_wells(ctx2))
  ctx3 <- list(std_wells = w[0, ], curve_ids = "1"); expect_null(.pe_wells(ctx3)); expect_null(ref_wells(ctx3))
})

test_that("blank rows: with rows, without rows, without the SD column, not a data frame", {
  b <- data.frame(curve_id = c("1", "1", "2"), n_blank = c(2, 3, NA), blank_mean = c(100, 120, 90), blank_sd = c(5, 6, NA), stringsAsFactors = FALSE)
  ctx <- list(blanks = b)
  for (cid in c("1", "2", "3")) expect_identical(.pe_blank_row(ctx, cid), ref_blank_row(ctx, cid))
  ctx$blanks$blank_sd <- NULL
  for (cid in c("1", "2", "3")) expect_identical(.pe_blank_row(ctx, cid), ref_blank_row(ctx, cid))
  ctx0 <- list(blanks = b[0, ]); expect_identical(.pe_blank_row(ctx0, "1"), ref_blank_row(ctx0, "1"))
  expect_null(.pe_blank_row(list(blanks = NULL), "1")); expect_null(ref_blank_row(list(blanks = NULL), "1"))
})

test_that("hook table: worker record, standards peak table, neither, and a mix", {
  rec <- data.frame(curve_id = c("1", "2"), n_affected = c(2, NA), peak_rank = c(3, 2), hook_detected = c(TRUE, FALSE),
                    unresolved = c(FALSE, TRUE), max_drop_sd = c(1.4, 0.2), guard = c("none", "edge"), stringsAsFactors = FALSE)
  sh <- data.frame(curve_id = c("3", "4"), peak_rank = c(1, 4), drop_log10 = c(0, 0.5), stringsAsFactors = FALSE)
  gt <- data.frame(curve_id = c("1", "4"), gate = "at_bound", passed = FALSE, stringsAsFactors = FALSE)
  for (ctx in list(
    list(curve_ids = c("1", "2", "3", "4", "5"), run = list(hook = list(handling = "mask", curves = rec)), std_hook = sh, gate = gt),
    list(curve_ids = c("1", "2", "3", "4", "5"), run = list(hook = list(handling = "correct")), std_hook = sh, gate = NULL),
    list(curve_ids = c("1", "2"), run = list(), std_hook = NULL, gate = NULL),
    list(curve_ids = character(0), run = list(), std_hook = sh, gate = NULL)))
    expect_identical(.pe_hook_table(ctx, PATTERN_THRESH), ref_hook_table(ctx, PATTERN_THRESH))
})

# ---- the run record parse and the row builder -----------------------------------------------
test_that("the parsed run record is cached without changing the result, and an error is not cached", {
  j <- '{"noise_model":"x","hook":{"handling":"mask"},"groups":[{"curve_ids":[1,2],"noise_model":"y"}]}'
  expect_identical(.fd_json_parse(j, TRUE), jsonlite::fromJSON(j, simplifyVector = TRUE))
  expect_identical(.fd_json_parse(j, FALSE), jsonlite::fromJSON(j, simplifyVector = FALSE))
  expect_identical(.fd_json_parse(j, TRUE), jsonlite::fromJSON(j, simplifyVector = TRUE))   # second read, from the cache
  expect_error(.fd_json_parse("{not json", TRUE)); expect_error(.fd_json_parse("{not json", TRUE))
  big <- paste0('{"k":"', strrep("x", 30000), '"}')                                          # longer than an environment name may be
  expect_identical(.fd_json_parse(big, TRUE), jsonlite::fromJSON(big, simplifyVector = TRUE))
  for (i in 1:12) .fd_json_parse(sprintf('{"i":%d}', i), TRUE)                                # the cache stays small
  expect_lte(length(.fd_json_cache$items), 8L)
  expect_identical(.fd_run_meta(j, c("1", "2"))$noise_model, "y")
})

test_that("pattern_evaluate returns NULL when there is no unit", {
  expect_null(pattern_evaluate(list(), cards = pattern_cards()))
})
