# =============================================================================
# fit_diagnostics_report.R  --  one experiment's compute-fit diagnostics, as
# something a person OR an LLM can read, plus a rule-based assessment: the text builders.
#
# Why: a pooled (hierarchical) Bayesian fit can look "odd" for several different
# reasons -- sampler trouble, one plate that fails the quantification gates (a
# model is only eligible when EVERY plate passes), or plates that are not really
# exchangeable (different signal level / day). The numbers that separate those
# causes are all persisted (calib_fit, calib_fit_diag, calib_hyperparam,
# calib_param, calib_gate, calib_loo) but live in six tables nobody reads side by
# side. This puts them in one document, then says what they imply.
#
# NEEDS fit_diagnostics_findings.R (the findings engine: fit_diag_fetch, fit_diag_build,
# the thresholds, the finding map), sourced first. Split out of it in v1.12.4 with no change
# to any expression; the findings engine moves to the curveRpatterns package, these text
# builders stay in the app (design note, decision 19).
#
#   d   <- fit_diag_fetch(pool, project, study, experiment)   # fit_diagnostics_findings.R
#   rep <- fit_diag_build(d, scope)                           # fit_diagnostics_findings.R
#   fit_diag_report_text(rep)   # Markdown, written for an LLM to read
#   fit_diag_report_json(rep)   # the same content, structured
#   fit_diag_notice(rep)        # NULL, or list(severity, text) for the UI
# =============================================================================

.fd_md_table <- function(df, max_rows = 120L) {
  if (!is.data.frame(df) || !nrow(df)) return("_(none)_")
  cut <- nrow(df) > max_rows
  df  <- utils::head(df, max_rows)
  df[] <- lapply(df, function(col) {
    if (is.numeric(col)) .fd_fmt(col)
    else ifelse(is.na(col), "NA", gsub("|", "/", as.character(col), fixed = TRUE))
  })
  c(paste0("| ", paste(names(df), collapse = " | "), " |"),
    paste0("|", paste(rep("---", ncol(df)), collapse = "|"), "|"),
    vapply(seq_len(nrow(df)), function(i) paste0("| ", paste(unlist(df[i, ]), collapse = " | "), " |"),
           character(1)),
    if (cut) "_(truncated)_")
}

# ---- build ------------------------------------------------------------------
# The pattern cards are switched off by default in the app (they are slow and wait in the shared
# R process); `patterns = FALSE` skips the pattern engine and says so in the report.
pattern_cards_enabled <- function() {
  opt <- getOption("ispi.enable_pattern_cards")
  if (!is.null(opt)) return(isTRUE(opt))
  tolower(trimws(Sys.getenv("ISPI_ENABLE_PATTERN_CARDS", ""))) %in% c("true", "1", "yes")
}

# References of the Weak standard help note, as Markdown lines (empty when the
# help registry is not loaded, e.g. in unit tests that source this file alone).
.fd_weak_refs <- function() {
  reg <- tryCatch(.help_registry(), error = function(e) NULL)
  refs <- if (is.list(reg)) reg[["data.results.weak_standard"]]$references else NULL
  if (!length(refs)) return(character(0))
  vapply(refs, function(r) {
    if (is.character(r)) return(paste0("- ", r))
    url <- .fd_or(r$url, if (!is.null(r$doi)) paste0("https://doi.org/", r$doi) else NULL)
    paste0("- ", .fd_or(r$text, ""), if (!is.null(url)) paste0(" <", url, ">") else "")
  }, character(1))
}

FD_WEAK_STANDARD_TEXT <- paste(
  "A standard curve converts a signal into a concentration only within the signal range the standard itself produces.",
  "Per plate, on the raw signal: bead-array standards are *very weak* when the top standard reads below 5x the blank and *weak* below 10x;",
  "ELISA standards below 3x and 5x. A bead-array standard is also weak when 10% or more of the samples read above it while the plate reads at least 10x higher elsewhere.",
  "The standard then levels off because of what the standard serum contains (for example little of one IgG subclass, competition from more abundant antibodies, matrix at its strongest dilutions), not because the assay cannot read higher.",
  "Samples above it are reported with a lower bound only, and values inside its range are relative to this standard (by default its top is 10,000 arbitrary units for every feature).",
  "*Samples above standard* (bead arrays, plate less than 10x higher) means the samples are simply above a good standard; it becomes a warning when 30% or more of the samples are above, where curves break down. On ELISA plates samples above the standard are an *assay ceiling* (absorbance tops out). In both cases dilute the samples further.",
  "Flow cytometry and ECL plates are measured but not judged (no thresholds yet).",
  "Remedies: a standard richer in what is measured (a pool of high-responding samples, or subclass-matched standards), a higher sample dilution, or analysing the feature as signal or relative values with samples above the standard treated as censored.",
  "The thresholds are I-SPI conventions set from every standard curve in the I-SPI database (help: data.results.weak_standard.evidence); no published guideline gives numbers for them.")

# The first n sentences of x (at most max characters).
.fd_first_sentence_n <- function(x, n = 2L, max = 240L) {
  x <- gsub("\\s+", " ", trimws(as.character(x)))
  x <- gsub("e.g. ", "e.g.\001", x, fixed = TRUE); x <- gsub("i.e. ", "i.e.\001", x, fixed = TRUE)   # not a sentence end
  s <- strsplit(x, "(?<=[.!?])\\s+", perl = TRUE)[[1]]
  s <- gsub("\001", " ", paste(utils::head(s, n), collapse = " "), fixed = TRUE)
  ifelse(nchar(s) > max, paste0(substr(s, 1L, max - 3L), "..."), s)
}

# First sentence of a text, cut to `max` characters.
.fd_first_sentence <- function(x, max = 120L) {
  x <- gsub("\\s+", " ", trimws(as.character(x)))
  x <- gsub("e.g. ", "e.g.\001", x, fixed = TRUE); x <- gsub("i.e. ", "i.e.\001", x, fixed = TRUE)   # not a sentence end
  s <- sub("^(.*?[.!?])(\\s.*)?$", "\\1", x, perl = TRUE)
  s <- gsub("\001", " ", s, fixed = TRUE)
  ifelse(nchar(s) > max, paste0(substr(s, 1L, max - 3L), "..."), s)
}

# Short message of a finding: the map's (at most 120 characters), else the first
# sentence of its own message.
.fd_short_msg <- function(ids, msgs = rep("", length(ids))) {
  m <- .fd_card_map()
  vapply(seq_along(ids), function(j) {
    k <- if (is.null(m)) NA_integer_ else match(ids[j], m$finding)
    if (!is.na(k)) m$short_message[k] else .fd_first_sentence(msgs[j], 120L)
  }, character(1))
}

.fd_pat_ok <- function(rep) isTRUE(rep$patterns$ok) && is.data.frame(rep$patterns$eval) && nrow(rep$patterns$eval) > 0L

# One row per pattern: its strongest unit-level result over the units, the number of
# units and curves where it fired (detected or indicated), and the reason / data
# missing of the strongest row. L1 (a derived "no fault found" card) is kept in the
# table; callers drop it when they want the fault patterns only.
.fd_pat_levels <- function(ev) {
  u <- ev[is.na(ev$curve_id), , drop = FALSE]
  cv <- ev[!is.na(ev$curve_id), , drop = FALSE]
  ids <- PATTERN_IDS[PATTERN_IDS %in% u$pattern]
  do.call(rbind, lapply(ids, function(p) {
    x <- u[u$pattern == p, , drop = FALSE]
    k <- which.max(FD_LEVEL_RANK[x$level])
    fired <- x$level %in% c("detected", "indicated")
    data.frame(pattern = p, title = x$title[1], end = x$end[1], level = x$level[k],
               n_units = sum(fired), n_curves = sum(cv$pattern == p),
               reason = x$reason[k], needs_missing = paste(unique(unlist(strsplit(x$needs_missing[x$level == "not_assessed"], ", ", fixed = TRUE))), collapse = ", "),
               stringsAsFactors = FALSE)
  }))
}

.fd_key_evidence <- function(ev, p) {
  rows <- ev[ev$pattern == p & ev$level %in% c("detected", "indicated"), , drop = FALSE]
  if (!nrow(rows)) return("")
  rows <- rows[order(is.na(rows$curve_id), -FD_LEVEL_RANK[rows$level]), , drop = FALSE]
  e <- tryCatch(jsonlite::fromJSON(rows$evidence_json[1], simplifyVector = FALSE), error = function(e) NULL)
  if (!length(e)) return("")
  key <- FD_PATTERN_KEYS[p]
  if (is.na(key) || is.null(e[[key]])) {
    num <- names(e)[vapply(e, function(v) is.numeric(v) && length(v) == 1L, logical(1))]
    key <- if (length(num)) num[1] else NA_character_
  }
  if (is.na(key) || is.null(e[[key]])) return("")
  paste0(key, " = ", paste(unlist(e[[key]]), collapse = ","))
}

# evidence_json as "key=value; key=value".
.fd_ev_text <- function(json) {
  e <- tryCatch(jsonlite::fromJSON(json, simplifyVector = FALSE), error = function(e) NULL)
  if (!length(e) || is.null(names(e))) return("")
  paste(vapply(names(e), function(k) paste0(k, "=", paste(unlist(e[[k]]), collapse = ",")), character(1)),
        collapse = "; ")
}

# Patterns that fired (detected or indicated; L1 is derived and never a fired pattern).
.fd_fired <- function(rep) {
  if (!.fd_pat_ok(rep)) return(character(0))
  pl <- .fd_pat_levels(rep$patterns$eval)
  pl <- pl[pl$pattern != "L1" & pl$level %in% c("detected", "indicated"), , drop = FALSE]
  pl <- pl[order(-FD_LEVEL_RANK[pl$level], match(pl$pattern, PATTERN_IDS)), , drop = FALSE]
  pl$pattern
}

# One-line action of a fired pattern: the card's "In brief" line (an instruction, not
# a mechanism check); else the first check; else the short message of a finding that
# maps to the card; else the card's summary.
.fd_pat_action <- function(rep, p) {
  b <- rep$patterns$brief[[p]]
  if (!is.null(b) && nzchar(.fd_or(b$in_brief, ""))) return(.fd_first_sentence_n(b$in_brief, 2L, 240L))
  if (!is.null(b) && nzchar(b$first)) return(.fd_first_sentence(b$first, 200L))
  m <- .fd_card_map(); f <- rep$findings
  if (!is.null(m) && .fd_has(f, "finding")) {
    hit <- m$finding[vapply(m$cards, function(cc) p %in% cc, logical(1))]
    hit <- intersect(f$finding, hit)
    if (length(hit)) return(.fd_short_msg(hit[1]))
  }
  if (!is.null(b)) .fd_first_sentence(b$summary, 200L) else ""
}

# The most important actions of the strategy (lowest priority number first), each
# cut to a short sentence, with identical actions of several units merged.
.fd_top_actions <- function(rep, n = 3L) {
  s <- rep$strategy
  if (!.fd_has(s, c("action", "priority"))) return(character(0))
  s <- s[order(s$priority), , drop = FALSE]
  key <- .fd_first_sentence(s$action, 170L)
  ord <- unique(key)
  out <- vapply(utils::head(ord, n), function(k) {
    us <- unique(s$unit[key == k])
    sprintf("%s%s", k, if (length(us) > 1L) sprintf(" (%d units)", length(us)) else sprintf(" (%s)", us))
  }, character(1))
  unname(out)
}

# ---- notice -----------------------------------------------------------------

# Short, user-facing (also the job-completion notification and the tab's verdict).
# NULL when there is nothing to say. With the pattern engine: line 1 is
# pattern_summary()$attention ("N patterns need attention: P5 x 12, L3 x 4. Open Fit
# diagnostics."); line 2, only when warnings remain that no fired pattern accounts
# for (sampler, settings, plates), gives at most three of their SHORT messages.
# Without the engine, or when no pattern was detected but warnings exist: at most
# three lines, one short message each (never the long messages).
# With `job_id`, only that job's fit units count (a finished job should not be blamed
# for an older job's problems); experiment-level findings are then left out too.
fit_diag_notice <- function(rep, job_id = NULL) {
  if (!is.null(job_id)) {
    rep$units <- Filter(function(i) identical(as.character(i$job_id), as.character(job_id)), rep$units)
    rep$findings <- do.call(rbind, lapply(rep$units, `[[`, "findings"))
    if (.fd_pat_ok(rep)) {
      ev <- rep$patterns$eval; rep$patterns$eval <- ev[ev$unit %in% names(rep$units), , drop = FALSE]
    }
  }
  sev <- fit_diag_severity(rep)
  att <- if (.fd_pat_ok(rep)) tryCatch(pattern_summary(rep$patterns$eval)$attention, error = function(e) "") else ""
  att <- .fd_or(att, "")
  quiet <- !sev %in% c("warn", "error")
  if (!nzchar(att) && quiet) return(NULL)
  f <- rep$findings
  f <- if (.fd_has(f, c("finding", "severity"))) f[f$severity %in% c("warn", "error"), , drop = FALSE] else NULL
  if (!is.null(f) && nrow(f)) {
    f <- f[order(-.fd_sev_rank(f$severity)), , drop = FALSE]
    f$short <- .fd_short_msg(f$finding, f$message)
  }
  if (nzchar(att)) {
    # warnings that no fired pattern covers
    fired <- .fd_fired(rep)
    other <- if (!is.null(f) && nrow(f)) f[!vapply(strsplit(.fd_or(f$card, ""), ", ", fixed = TRUE), function(cc) any(cc %in% fired), logical(1)), , drop = FALSE] else NULL
    lines <- att
    if (!is.null(other) && nrow(other)) {
      sh <- unique(other$short)
      lines <- c(lines, sprintf("Also: %s%s", paste(utils::head(sh, 3L), collapse = " "),
                                if (length(sh) > 3L) sprintf(" (and %d more)", length(sh) - 3L) else ""))
    }
    return(list(severity = if (identical(sev, "error")) "error" else "warn", text = lines))
  }
  lines <- unlist(lapply(rep$units, function(i) {
    fi <- i$findings
    if (is.null(fi) || !any(fi$severity %in% c("warn", "error"))) return(NULL)
    top <- fi[fi$severity %in% c("warn", "error"), , drop = FALSE]
    top <- top[order(-.fd_sev_rank(top$severity)), , drop = FALSE]
    lab <- sprintf("%s plate(s), %s%s", i$n_plates, i$method,
                   if (!is.na(.fd_or(i$antigen, NA))) sprintf(", %s", i$antigen) else "")
    sprintf("%s: %s", lab, paste(unique(.fd_short_msg(top$finding, top$message))[1], collapse = " "))
  }))
  ex <- if (!is.null(f) && nrow(f)) f[f$unit == "(experiment)", , drop = FALSE] else NULL
  if (!is.null(ex) && nrow(ex)) lines <- c(lines, paste("Experiment:", ex$short[1]))
  n <- length(lines)
  lines <- utils::head(lines, 3L)
  if (n > 3L) lines[3L] <- sprintf("%s (and %d more unit(s))", lines[3L], n - 3L)
  list(severity = sev, text = lines)
}

# ---- text / json ------------------------------------------------------------
# The Markdown report has three layers (verdict and counts; patterns; detail) after a
# short header. The detail layer holds everything the older report held, plus the
# "How to read this report" text. fit_diag_report_llm() adds the preamble, the full
# text of the cards that fired and the evidence tables.

.fd_layer1 <- function(rep) {
  f <- rep$findings
  sv <- table(factor(if (is.null(f)) character(0) else f$severity, levels = c("error", "warn", "info")))
  np <- sum(vapply(rep$units, function(i) i$n_plates, numeric(1)))
  L <- c("## Layer 1. Verdict and counts", "",
         sprintf("- Units assessed: %d (%d plate fits); overall severity: **%s**.", length(rep$units), np, fit_diag_severity(rep)),
         sprintf("- Findings: %d error, %d warn, %d info.", sv[["error"]], sv[["warn"]], sv[["info"]]))
  if (.fd_pat_ok(rep)) {
    pl <- .fd_pat_levels(rep$patterns$eval)
    l1 <- pl$level[pl$pattern == "L1"]; pl <- pl[pl$pattern != "L1", , drop = FALSE]
    n <- function(lv) sum(pl$level == lv)
    L <- c(L, sprintf("- Patterns (%d fault cards): %d detected, %d indicated, %d not detected, %d not assessed; L1 clean floor: %s.",
                      nrow(pl), n("detected"), n("indicated"), n("not_detected"), n("not_assessed"),
                      if (!length(l1)) "not evaluated" else switch(l1, detected = "detected", indicated = "no fault found (not all lower-end cards assessed)",
                        not_detected = "not detected", "not assessed")))
    att <- .fd_or(rep$patterns$summary$attention, "")
    if (nzchar(att)) L <- c(L, paste0("- Attention: ", sub(" Open Fit diagnostics[.]$", "", att)))
  } else
    L <- c(L, sprintf("- Patterns: not evaluated (%s).", .fd_or(rep$patterns$error, "no pattern results")))
  act <- .fd_top_actions(rep)
  L <- c(L, if (!length(act)) "- Most important actions: none." else c("- Most important actions:", sprintf("  %d. %s", seq_along(act), act)))
  c(L, sprintf("- Versions: report format %s; pattern rules %s.", FD_REPORT_VERSION, .fd_or(rep$patterns$rule_version, "not run")), "")
}

.fd_layer2 <- function(rep) {
  L <- c("## Layer 2. Patterns", "")
  if (!.fd_pat_ok(rep))
    return(c(L, sprintf("Patterns were not evaluated: %s", .fd_or(rep$patterns$error, "no pattern results.")), "",
             .fd_other_findings(rep, character(0))))
  ev <- rep$patterns$eval
  pl <- .fd_pat_levels(ev); pl <- pl[pl$pattern != "L1", , drop = FALSE]
  fired <- .fd_fired(rep)
  if (length(fired)) {
    tb <- do.call(rbind, lapply(fired, function(p) {
      r <- pl[pl$pattern == p, ]
      data.frame(pattern = paste(p, r$title), level = r$level, units = r$n_units,
                 curves = if (r$n_curves > 0L) as.character(r$n_curves) else "-",
                 key_evidence = .fd_key_evidence(ev, p), action = .fd_pat_action(rep, p), card = p,
                 stringsAsFactors = FALSE)
    }))
    L <- c(L, .fd_md_table(tb), "")
  } else L <- c(L, "No pattern was detected or indicated.", "")
  na <- pl[pl$level == "not_assessed", , drop = FALSE]
  nf <- pl$pattern[pl$level == "not_detected"]
  L <- c(L, "### Not assessed", "")
  nm <- c("std_wells", "samples", "diagnostics")
  miss <- nm[!vapply(nm, function(k) unname(rep$available[k]) %in% TRUE, logical(1))]
  if (length(miss))
    L <- c(L, sprintf("Frames not available in this build: %s (per-well standards, samples, LLOQ/ULOQ diagnostics). Patterns that need them are listed here or indicated only in part.",
                      paste(miss, collapse = ", ")), "")
  if (nrow(na))
    L <- c(L, sprintf("- **%s** %s: %s%s", na$pattern, na$title, .fd_first_sentence(na$reason, 200L),
                      ifelse(nzchar(na$needs_missing), paste0(" Needs: ", na$needs_missing, "."), "")), "")
  else L <- c(L, "Every pattern was assessed.", "")
  if (length(nf)) L <- c(L, "### Assessed, not found", "", paste(nf, collapse = ", "), "")
  c(L, .fd_other_findings(rep, fired))
}

# Warnings and errors that no fired pattern accounts for, one line per finding id.
.fd_other_findings <- function(rep, fired) {
  f <- rep$findings
  if (!.fd_has(f, c("finding", "severity"))) return(character(0))
  f <- f[f$severity %in% c("warn", "error"), , drop = FALSE]
  cc <- strsplit(.fd_or(f$card, rep("", nrow(f))), ", ", fixed = TRUE)
  f <- f[!vapply(cc, function(x) any(x %in% fired), logical(1)), , drop = FALSE]
  if (!nrow(f)) return(character(0))
  f <- f[order(-.fd_sev_rank(f$severity)), , drop = FALSE]
  g <- f[!duplicated(paste(f$finding, f$severity)), , drop = FALSE]
  cnt <- vapply(seq_len(nrow(g)), function(i) sum(f$finding == g$finding[i] & f$severity == g$severity[i]), numeric(1))
  c("### Other warnings and errors (not part of a fired pattern)", "",
    sprintf("- %s: `%s` x %d - %s%s", g$severity, g$finding, cnt, .fd_short_msg(g$finding, g$message),
            ifelse(nzchar(.fd_or(g$card, "")), paste0(" (card ", g$card, ")"), "")), "")
}

.fd_pattern_rows <- function(rep, only_fired = TRUE) {
  ev <- rep$patterns$eval
  if (only_fired) ev <- ev[ev$level %in% c("detected", "indicated") & ev$pattern != "L1", , drop = FALSE]
  if (!nrow(ev)) return(NULL)
  data.frame(unit = ev$unit, curve_id = ifelse(is.na(ev$curve_id), "(unit)", ev$curve_id), pattern = ev$pattern,
             level = ev$level, reason = ev$reason, needs_missing = ev$needs_missing,
             evidence = vapply(ev$evidence_json, .fd_ev_text, character(1), USE.NAMES = FALSE),
             stringsAsFactors = FALSE)
}

FD_HOW_TO_READ <- c(
  "A *fit unit* is one (multiplate group, job): the plates that were fitted together in one job. A pooled Bayesian fit is ONE joint hierarchical model over all plates in the unit: priors, the noise terms (sigma_obs, nu) and the population means/spreads are shared, and a model is called eligible only if EVERY plate passes the quantification gates (relative SE, dynamic range). Results are stored per curve and each new job overwrites the previous fit of the same curves, so earlier runs of a different plate subset are not recoverable from this data.",
  "Thresholds used by the automated assessment: R-hat > 1.01 warn / > 1.05 error; min ESS < 400 warn / < 100 error; any divergence warns, >= 1% of draws is an error; E-BFMI < 0.3 warns; |robust z| > 3.5 flags an outlier plate (needs >= 5 plates); (max-min)/median of d > 0.5 flags signal-level heterogeneity; SE/|estimate| > 0.5 flags a weak plate.",
  "The response scale each fit used (raw / log10 / ln) is MEASURED from calib_standards, not assumed. Settings shown are those in effect now; the run record does not store them, so a mismatch with the fitted scale means the setting changed after the fit ran.",
  "Settings cascade study < experiment < feature < antigen and the most specific row wins, so a value shown in the study settings screen can be overridden for one experiment; the settings tables name the tier, who set it and when. The assay type is the header's assay_response_variable (absorbance = ELISA, mfi = bead arrays).",
  "Not available here: the data-adaptive priors, per-plate sampler statistics when the fit was pooled (one set for the unit), and the raw standard-curve wells. Do not infer values that are not shown; say what extra data you would need.")

# Layer 3: everything per unit, as the report held it before the three layers.
.fd_layer3 <- function(rep, llm = FALSE) {
  L <- c("## Layer 3. Detail", "",
         "### How to read this report", "",
         "The report has three layers: layer 1 (verdict and counts), layer 2 (one line per pattern that fired, and the patterns that could not be assessed) and this detail layer. Each finding row carries a `card` field naming the pattern card it belongs to (empty when it belongs to none).", "",
         as.vector(rbind(FD_HOW_TO_READ, "")))
  if (.fd_has(rep$weak_standard))
    L <- c(L, "Standard strength (weak-standard check), explained:", "", FD_WEAK_STANDARD_TEXT, "")
  L <- c(L, "### Versions, settings and provenance", "",
         sprintf("- Report format: %s; pattern rules: %s; generated: %s.", FD_REPORT_VERSION, .fd_or(rep$patterns$rule_version, "not run"), rep$generated),
         sprintf("- Settings that change what a fit means (FD_SETTINGS): %s.", paste(FD_SETTINGS, collapse = ", ")),
         "- The settings in effect now, their cascade tier, who set them and when are listed per unit below.", "")
  if (llm && exists("PATTERN_THRESH")) {
    th <- do.call(rbind, lapply(names(PATTERN_THRESH), function(k) { e <- PATTERN_THRESH[[k]]
      data.frame(name = k, value = paste(e$value, collapse = ","), label = .fd_or(e$label, ""), source = .fd_or(e$source, ""),
                 meaning = .fd_or(e$desc, ""), stringsAsFactors = FALSE) }))
    L <- c(L, "Pattern thresholds (PATTERN_THRESH):", "", .fd_md_table(th, 500L), "")
  }
  L <- c(L, "### Automated assessment", "")
  if (is.null(rep$findings) || !nrow(rep$findings)) L <- c(L, "No findings: all checks passed.", "")
  else {
    ord <- order(-.fd_sev_rank(rep$findings$severity))
    cols <- intersect(c("severity", "unit", "finding", "card", "message", "evidence", "action"), names(rep$findings))
    L <- c(L, .fd_md_table(rep$findings[ord, cols, drop = FALSE], if (llm) 2000L else 120L), "")
  }
  if (.fd_pat_ok(rep) && !llm) {
    pr <- .fd_pattern_rows(rep, TRUE)
    L <- c(L, "### Pattern results (rows that fired)", "", if (is.null(pr)) "_(none)_" else .fd_md_table(pr), "")
  }
  L <- c(L, "### Recommended strategy (ordered)", "")
  L <- c(L, if (is.null(rep$strategy)) "No action needed." else .fd_md_table(rep$strategy[order(rep$strategy$unit, rep$strategy$priority), ]), "")

  ws <- rep$weak_standard
  if (.fd_has(ws)) {
    L <- c(L, "### Standard strength (weak-standard check)", "",
           "The cut-offs and the reasons are in *How to read this report* above.", "",
           .fd_md_table(ws), "",
           "Full explanation in the I-SPI help note *Weak standard* (data.results.weak_standard).", "")
    refs <- .fd_weak_refs()
    if (length(refs)) L <- c(L, "References:", "", refs, "")
  }
  L <- c(L, "### Fit units", "")
  su <- do.call(rbind, lapply(rep$units, function(i) data.frame(
    unit = i$unit, method = i$method, plates = i$n_plates, model = i$model,
    fit_mode = .fd_or(i$fit_mode, NA_character_), assay = .fd_or(i$assay, NA_character_),
    response_scale = .fd_or(i$scale, NA_character_),
    ineligible = .fd_or(i$n_ineligible, NA_integer_), fallback = i$fallback,
    antigen = .fd_or(i$antigen, NA_character_), feature = .fd_or(i$feature, NA_character_),
    wavelength = .fd_or(i$wavelength, NA_character_), stringsAsFactors = FALSE)))
  L <- c(L, .fd_md_table(su), "")

  L <- c(L, "### Sampler / optimizer diagnostics (per unit)", "")
  sd_ <- do.call(rbind, lapply(rep$units, function(i) if (is.null(i$sampler)) NULL else
    data.frame(unit = i$unit, i$sampler, stringsAsFactors = FALSE)))
  L <- c(L, .fd_md_table(sd_), "")

  for (i in rep$units) {
    L <- c(L, sprintf("### Unit `%s` (%d plates: %s)", i$unit, i$n_plates, paste(i$plates, collapse = ", ")), "")
    if (!is.null(i$job_params)) L <- c(L, sprintf("Job parameters recorded for this run: `%s`", i$job_params))
    if (!is.null(i$raw_range)) L <- c(L, sprintf("Raw standard responses span %s to %s (%s standard wells, %s included); fitted on the **%s** scale.",
                                                 .fd_fmt(i$raw_range[1]), .fd_fmt(i$raw_range[2]),
                                                 .fd_fmt(i$n_std), .fd_fmt(i$n_std_included), .fd_or(i$scale, "unknown")))
    if (!is.null(i$setting_prov))
      L <- c(L, "", "Settings in effect NOW for this antigen/feature, with the cascade tier each value comes from (the run record does not store settings; differs=TRUE means an override here changes the study-level value):",
             .fd_md_table(i$setting_prov))
    else if (!is.null(i$settings))
      L <- c(L, sprintf("Settings in effect NOW for this antigen/feature (the run record does not store them): %s",
                        paste(sprintf("%s=%s", names(i$settings), i$settings), collapse = ", ")))
    L <- c(L, "")
    if (!is.null(i$tables$population)) L <- c(L, "Population / noise parameters (selected model):", .fd_md_table(i$tables$population), "")
    if (!is.null(i$tables$plate_params)) L <- c(L, "Per-plate curve parameters (z_* = robust z across plates):", .fd_md_table(i$tables$plate_params), "")
    if (!is.null(i$tables$gate_failures)) L <- c(L, "Gate failures:", .fd_md_table(i$tables$gate_failures), "")
    if (!is.null(i$tables$hook)) L <- c(L, "Hook (prozone) masking per plate (hook handling = mask):", .fd_md_table(i$tables$hook), "")
    if (!is.null(i$tables$low_end)) L <- c(L, "Low-end (dilute-end) outlier wells:", .fd_md_table(i$tables$low_end), "")
    if (!is.null(i$tables$standard_strength)) L <- c(L, "Standard strength per plate (raw response; see Standard strength above):", .fd_md_table(i$tables$standard_strength), "")
  }
  L
}

.fd_header <- function(rep) {
  sc <- rep$scope
  c("# I-SPI compute-fit diagnostics report", "",
    sprintf("- Project: %s | Study: %s | Experiment: %s", .fd_or(sc$project_id, "?"), .fd_or(sc$study, "?"), .fd_or(sc$experiment, "?")),
    sprintf("- Generated: %s", rep$generated),
    sprintf("- Overall severity: **%s**", fit_diag_severity(rep)), "")
}

fit_diag_report_text <- function(rep) {
  L <- .fd_header(rep)
  if (!length(rep$units)) return(paste(c(L, "## Result", "", "No fitted curves were found for this experiment.", "",
    "Tables available: ", paste(names(rep$available)[rep$available], collapse = ", ")), collapse = "\n"))
  paste(c(L, .fd_layer1(rep), .fd_layer2(rep), .fd_layer3(rep)), collapse = "\n")
}

# ---- LLM export ---------------------------------------------------------------
FD_LLM_PREAMBLE <- c(
  "## About this document", "",
  "This is a diagnostics report of the stored standard-curve fits of ONE experiment in I-SPI (a platform for multiplex immunoassay analysis), written to be pasted into a language model. It states what was fitted, how healthy the fits are, and which of 19 named curve patterns (P1 to P9 at the upper end of the curve, L1 to L10 at the lower end) apply to which fit units and curves. Read it from the top: layer 1 gives the verdict and counts, layer 2 one line per pattern that fired, then the full text of each card that fired, the evidence tables and the detail layer. Use only what is in this document; do not infer values that are not shown, and say what extra data you would need.", "",
  "**Levels.** `detected`: the card's signature is present (all the conditions of its rule hold). `indicated`: part of the signature is present. `not_detected`: assessed, and the signature is absent. `not_assessed`: the data the rule needs were not available; the reason and the missing data are given, and absence of a finding there is NOT evidence that the pattern is absent. L1 (clean floor) is derived: it is the absence of L2 to L10 and is never raised as a finding.", "",
  "**Evidence labels** in the cards. *Shown*: measured in I-SPI data or reported in a source. *Supported*: a source describes the mechanism in a related setting. *Hypothesis*: the I-SPI team's reasoning, not yet tested. *Convention*: a rule, cut-off or choice made by agreement, not derived from data. The cut-offs of the detectors are Conventions. A mechanism marked Hypothesis or Supported is a candidate explanation, not a diagnosis; the report cannot tell the mechanisms apart from stored data unless the card says so.", "")

.fd_ref_md <- function(r) {
  if (is.character(r)) return(paste0("- ", r))
  paste0("- ", .fd_or(r$text, ""), if (!is.null(r$help_id)) sprintf(" (I-SPI help: %s)", r$help_id) else "")
}

# The full text of one card as Markdown (summary, signature, mechanisms with all their
# evidence labels, how to distinguish, what I-SPI shows, response, references).
.fd_card_md <- function(cd) {
  one <- function(x) paste(as.character(unlist(x)), collapse = " ")
  bul <- function(x) if (length(x)) paste0("- ", vapply(x, one, character(1))) else "- (none stated)"
  mech <- if (length(cd$rows$mechanisms)) vapply(cd$rows$mechanisms, function(m) {
    lab <- paste(as.character(unlist(m$labels)), collapse = ", ")
    paste0("- ", one(m$text), " [Evidence label: ", if (nzchar(lab)) lab else "none",
           if (!is.null(m$label_note)) paste0("; ", one(m$label_note)) else "", "]")
  }, character(1)) else "- (none stated)"
  c(sprintf("### %s. %s (%s end)", cd$id, cd$title, cd$end), "",
    paste0("**Summary.** ", one(cd$summary)), "",
    paste0("**Signature.** ", one(cd$signature)), "",
    paste0("**In brief.** ", one(cd$rows$in_brief)), "",
    "**Likely mechanisms**, each with its evidence label:", "", mech, "",
    "**How to distinguish them:**", "", bul(cd$rows$distinguish), "",
    paste0("**What I-SPI shows.** ", one(cd$rows$ispi_shows)), "",
    "**Response:**", "", bul(cd$rows$response), "",
    "**References:**", "",
    if (length(cd$references)) vapply(cd$references, .fd_ref_md, character(1)) else "- (none)", "")
}

# One self-contained Markdown string: preamble, layer 1, layer 2, the FULL text of every
# card that fired (once each; none when `cards` is NULL), the evidence tables
# (evidence_json expanded, reasons, data missing), settings and versions, and layer 3.
fit_diag_report_llm <- function(rep, cards = pattern_cards()) {
  cards <- tryCatch(cards, error = function(e) NULL)
  L <- .fd_header(rep)
  if (!length(rep$units)) return(paste(c(L, FD_LLM_PREAMBLE, "## Result", "", "No fitted curves were found for this experiment."), collapse = "\n"))
  L <- c(L, FD_LLM_PREAMBLE, .fd_layer1(rep), .fd_layer2(rep))
  fired <- .fd_fired(rep)
  L <- c(L, "## Pattern cards for the patterns that fired", "")
  if (!length(fired)) L <- c(L, "No pattern fired, so no card is reproduced.", "")
  else if (is.null(cards)) L <- c(L, "The full cards were not included in this export (the option was off or the cards could not be read). The card ids are in layer 2.", "")
  else for (p in fired) if (!is.null(cards[[p]])) L <- c(L, .fd_card_md(cards[[p]]))
  L <- c(L, "## Pattern evidence tables", "")
  if (.fd_pat_ok(rep)) {
    pr <- .fd_pattern_rows(rep, FALSE)
    L <- c(L, "Every unit x pattern result and every detected or indicated curve (`evidence` is the detector's evidence expanded; `needs_missing` lists the data a not-assessed pattern lacked):", "",
           .fd_md_table(pr, 5000L), "")
  } else L <- c(L, sprintf("Not available: %s", .fd_or(rep$patterns$error, "no pattern results.")), "")
  paste(c(L, .fd_layer3(rep, llm = TRUE)), collapse = "\n")
}

fit_diag_report_json <- function(rep) {
  fired <- .fd_fired(rep)
  act <- .fd_top_actions(rep)
  sv <- if (is.null(rep$findings)) integer(0) else table(rep$findings$severity)
  slim <- list(scope = rep$scope, generated = rep$generated, severity = fit_diag_severity(rep),
               thresholds = rep$thresholds, findings = rep$findings, strategy = rep$strategy,
               weak_standard = rep$weak_standard,
               units = lapply(rep$units, function(i) i[setdiff(names(i), c("findings", "strategy"))]),
               rule_versions = list(report = FD_REPORT_VERSION, pattern_rules = .fd_or(rep$patterns$rule_version, NA_character_)),
               card_ids = as.list(fired),
               verdict = list(units = length(rep$units), findings_by_severity = as.list(sv),
                              patterns_attention = .fd_or(rep$patterns$summary$attention, ""),
                              top_actions = as.list(act)))
  if (.fd_pat_ok(rep)) {
    slim$patterns <- rep$patterns$eval
    slim$pattern_summary <- rep$patterns$summary
  } else slim$pattern_error <- .fd_or(rep$patterns$error, "no pattern results")
  jsonlite::toJSON(slim, auto_unbox = TRUE, na = "null", digits = 6, pretty = TRUE, dataframe = "rows")
}
