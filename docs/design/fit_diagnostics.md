# Fit diagnostics report — design and growth plan

Status: released 2026-11-11 (tag `v2026.11.11`). Code: `src/fit_diagnostics_report.R`
(pure logic), `src/fit_diagnostics_module.R` (Data > Results > Fit diagnostics tab),
`src/test-fit-diagnostics.R` (94 checks). User-facing text: glossary note
`glossary.fit_diagnostics_report` and how-to note `data.results.fit_diagnostics`
under `src/help/`.

## 1. Why it exists

A colleague reported that Bayesian ELISA fits were fine for up to 5 plates but
"odd" for plates 1–10 (Bionet_new, project 92, study ELISA). The cause was not
plate count. An experiment-level override of `is_log_response = false` had made
the worker fit raw optical density instead of log10, which pins the Student-t
degrees of freedom `nu` at its floor (about 2.1) and drops E-BFMI to about 0.29.
Finding that took reading seven result tables by hand, so the diagnostic
numbers now go into one document, assessed by rules, readable by a person or an
LLM.

Outcome of the case: on log10, `nu` 2.19 → 23.25, E-BFMI 0.29 → 0.69,
ESS 603 → 2585, fit time 179 s → 34 s, no plate flagged as an outlier.

## 2. What it does

1. **Collect** (`fit_diag_fetch`): lookup, groups, resolved settings per
   feature/antigen, overrides with who/when, assay type, standards summary, fit,
   sampler diagnostics, hyperparameters, per-plate parameters, gates, LOO, run,
   and (for the pattern engine) the per-well standards `std_wells`
   (`fetch_calib_standards_scoped`), the `samples` (`fetch_calib_samples_scoped`) and
   the LLOQ/ULOQ `diagnostics` (`fetch_calib_diagnostics_scoped`).
   Every query is wrapped so a missing table degrades the report instead of
   failing it.
2. **Assess** (`fit_diag_build`): per *fit unit*, run rule checks and produce
   findings plus a strategy.
3. **Present**: Markdown in three layers (`fit_diag_report_text`), JSON
   (`fit_diag_report_json`), an LLM export with the full pattern cards
   (`fit_diag_report_llm`), a two-line notice for the UI and the job-completion
   notification (`fit_diag_notice`). See section 9.

Pure functions over data frames; only `fit_diag_fetch` touches the pool. That is
what makes the rules testable without a database and makes the report easy to
extend.

## 3. Key design decisions

- **Fit unit = (multiplate_group_id, job_id).** The worker persists per curve and
  later jobs overwrite curves, so one group can hold curves from several jobs.
  Each unit is assessed separately and keyed `method/<group8>/<job8>`.
- **Response scale is measured, not assumed.** `calib_run.params` does not record
  `is_log_response`, so the scale is inferred by comparing `calib_standards`
  `response_model` against raw / log10 / ln of `assay_response_raw`. The report
  then compares it with the currently resolved setting (`settings-stale`) and
  with the assay type (`scale-vs-assay`, from `xmap_header.assay_response_variable`).
- **Setting provenance.** For each fit-defining setting the report shows the
  resolved value, its tier (system, project, study, experiment, feature,
  antigen), and who/when for overrides. This answers "I changed the study
  setting, why didn't it apply?" (a more specific tier wins).
- **Frequentist is per plate.** Bayesian fits one pooled joint model per group;
  frequentist fits each plate independently. Pooling findings and strategy only
  apply to pooled fits.
- **Diagnose and recommend, never act.** The report changes no settings.
- **Graceful degradation.** Missing tables or columns produce an `info`
  finding or a blank section, never an error.
- **Ids are normalised** (`bit64::integer64` to character) before any joining.

## 4. Finding catalog (version 1)

Severity: `error` > `warn` > `info`. Thresholds live in `FD_THRESH` at the top of
`fit_diagnostics_report.R`; change them there, not in the rules.

| Code | Sev | Fires when | Typical action |
|---|---|---|---|
| `sampler-not-converged`, `freq-not-converged` | error | fit reports no convergence | review data, rerun |
| `sampler-rhat` | warn/err | R-hat > 1.01 / 1.05 | more iterations, check scale |
| `sampler-ess` | warn/err | min ESS < 400 / 100 | more sampling draws |
| `sampler-divergences` | warn/err | any / > 1% of draws | raise `adapt_delta` |
| `sampler-treedepth` | warn | max tree depth hit | reparameterise, check scale |
| `sampler-ebfmi` | warn | E-BFMI < 0.3 | check response scale, heavy tails |
| `freq-hessian` | warn | condition number > 1e8 | SEs unreliable; check standards |
| `no-sampler-diagnostics` | info | diagnostics absent | older run; recompute |
| `eligibility` / `fallback` | warn/err | plates fail gates; fallback model used | review failing plates |
| `mixed-models` | info | plates chose different models | usually fine |
| `heterogeneity-outlier` | warn | a plate's parameter is a robust-z outlier (> 3.5, 5+ plates) | review or exclude the plate |
| `heterogeneity-signal-level` | warn | upper-asymptote spread (max-min)/median > 0.5 | batch by signal level |
| `heterogeneity-inflection` | warn | inflection `c` range > 1 | check dilution/day |
| `weak-plate` | warn | SE/estimate > 0.5 on a plate parameter | review standards |
| `population-wide` | warn | sigma_d / mu_d > 0.5 | plates not exchangeable |
| `noise-heavy-tails` | warn/info | nu < 3 / nu < 6 | check scale first |
| `scale-vs-assay` | warn/info | log scale for absorbance or raw for MFI (or reverse) | align `is_log_response` |
| `scale-mixed` | warn | experiment fitted on mixed scales across methods | recompute |
| `setting-overridden` | warn/info | a more specific tier differs from the study value | confirm intent |
| `settings-stale` | warn | stored fit scale differs from current setting | recompute |
| `loo-pareto-k` | info | high Pareto-k observations | LOO unreliable for them |
| `pooled-size` | info | 8+ plates pooled | one plate affects all |
| `noise-model-absorbance` | info | absorbance fitted with constant noise | set `noise_model = add_prop`, recompute |
| `response-offset` | info | run added offset c because responses were <= 0 | none; check blank/wavelength correction if many |
| `nonpositive-floored` | warn | log-scale fit from before curveR 0.6.0 with standards <= 0 (floored) | recompute |
| `noise-floor-applied` | info | frequentist add_prop: sigma_add from the standards was below the blank floor (0.5 x within-plate blank SD) | none |
| `blank-spread` | info | median blank SD > 25% of the lowest raw standard | expect a higher LLOQ |
| `bayes-blank-likelihood` | warn | Bayesian fit from before curveR 0.6.0, blanks present, sampler problems | recompute (blanks no longer in the likelihood) |
| `bayes-fails-freq-passes` | warn | same curves: Bayesian errors/fallback, frequentist clean | look at the Bayesian model, not the data |
| `hook-masked` | info | run with `hook_handling = mask` (i-spi-compute >= 1.4.0) masked hooked standard levels (`exclusion_reason = 'prozone'`); per-plate table in the report | none; Hook handling = none to keep the points |
| `hook-unresolved` | warn | a hooked curve still carries the hook: the cap or a guard stopped the rule, or `d` is `at_bound` after masking | review the plates' top standards; raise/remove the cap |
| `low-end-spike` | info / warn | run with `low_end_handling` flag or mask (i-spi-compute >= 1.6.0) flagged dilute-end standard wells far from the same dilution on the other plates of the fit group; warn when 25% or more of the unit's curves carry one; per-well table in the report | check the standard dilution at the end of the series; Low-end handling = mask leaves the wells out of the fit, none removes the flags |
| `low-end-not-assessed` | info | curves the low-end check could not assess (fewer than 3 levels with enough plates, too few plates and levels) | none; needs the same dilution series on enough plates (`low_end_min_plates`) |
| `hook-corrector-used` | info | legacy prozone correction (`hook_handling = correct`, or a run before the setting with `apply_prozone` on) and the top included standard level is more than `hook_drop_log10` (0.05, ~11%) below the peak | Hook handling = mask, recompute |
| `weak-standard` | error if >= `weak_unit_share` (half) of the unit's plates are very weak; warn if >= half are weak; else info | per plate, raw response (`fetch_calib_standard_strength_scoped`), cut-offs per platform (`FD_WEAK_THRESH`; platform from the header: absorbance = ELISA, ECL, FlowJo `.xlsx` = flow, other MFI = bead array, no header = bead array assumed). Bead array: very weak < 5x the blank, weak < 10x, or >= 10% of samples above the top standard while the plate reads >= 10x higher (below the samples). ELISA: very weak < 3x, weak < 5x. Flow and ECL: measured, not judged. Per-plate table; experiment summary per feature x antigen x standard source; help notes `data.results.weak_standard` (+ `.evidence`, `.mechanisms`, `.literature`, `.lit.*`) | a standard richer in what is measured, a higher sample dilution, or analyse as signal / relative values with samples above the standard censored |
| `samples-above-standard` | warn on bead arrays if >= half the unit's plates have >= 30% of samples above; else info | >= 10% of samples above the top standard on a plate whose standard is not weak: bead array with the plate < 10x higher (samples above a good standard), or ELISA (assay ceiling: absorbance tops out) | run samples at a higher dilution |

The strategy (`.fd_strategy`) orders actions: scale/override/stale first, then
systematic gate failures, plate review, batching or `bayes_single_plate` for
pooled groups, `adapt_delta`, more iterations.

## 5. How to grow it (the point of this document)

The aim is a report that gets smarter each time a new trouble pattern is
understood. Working rule: **every confirmed failure becomes a rule, a test and a
line in the case log below.**

Adding a rule:
1. Reproduce the pattern in `mk_data()` in `src/test-fit-diagnostics.R` (a
   synthetic unit with the signature numbers).
2. Add a check inside `.fd_unit()` using `add(code, severity, message, evidence,
   action)`. Put any new threshold in `FD_THRESH`.
3. If the finding implies an order of actions, extend `.fd_strategy()`.
4. Add the code to the table above and a case-log entry below.
5. Run `src/test-fit-diagnostics.R`, `test-help-registry.R`.

Where the next rules will come from:
- **Record fit-defining settings in `calib_run.params`** (worker change in
  `i-spi-compute`): `is_log_response`, `is_log_independent`, model list,
  `adapt_delta`, `bayes_*`. This removes the need to infer the scale and makes
  `settings-stale` exact.
- **Masked/excluded standards**: a finding for a high fraction of masked or
  excluded standard wells with their `mask_reason`/`exclusion_reason`
  (case 1 had 22 of 90 wells masked, 19 as "test"). Not built yet.
- **Standards with no upper plateau** (`at_bound` on `d`, `dynamic_range` zero):
  seen on PTgen_FC3A_1-38 (27 of 38 plates). Where the cause is a hook, the
  `hook-*` rules now say so; deep hooks that masking cannot resolve are the case
  for a hook-aware curve model (planned).
- **Expose `bayes_single_plate`** (exists in the worker, not in app settings) and
  tie it to the pooled-group strategy.
- **Cross-experiment patterns**: compare the same antigen/feature across
  experiments to say "this plate's d is unlike every other run".
- **Thresholds from data**: once enough reports exist, calibrate `FD_THRESH`
  values against outcomes rather than convention.
- **Self-report to the LLM**: keep the Markdown stable and sectioned so prompts
  and downstream tools can rely on it.

## 6. Case log

| Date | Experiment | Signature | Cause | Fix | Rule |
|---|---|---|---|---|---|
| 2026-11-11 | ELISA FHA_FcR2A_1-10 (project 92) | `nu` ≈ 2.1–2.2 at floor, E-BFMI ≈ 0.29, spread 0.515 in raw units; all raw-scale Bayesian ELISA fits looked alike | experiment-level `is_log_response=false` on absorbance data | set true, recompute | `noise-heavy-tails`, `scale-vs-assay`, `setting-overridden`, `settings-stale` |
| 2026-11-11 | PTgen_FC3A_1-38 (frequentist) | 27 of 38 plates fail gates (`at_bound` d, `dynamic_range` 0) | standards lack an upper plateau | standards review (open) | systematic gate summary |
| 2026-11-28 | ELISA project 118 (clone of 92), log and linear absorbance | Bayesian fits on log OD fail (chains disagree) while frequentist fits pass; linear fits lose the low responses; blanks and some wells <= 0 | blanks in the Bayesian likelihood; values <= 0 floored at 1e-6 on log; constant noise misweights OD on either scale | curveR 0.6.0: blanks out of the Bayesian likelihood, one offset c per fit group, opt-in `noise_model = add_prop`; refit (pending) | `bayes-blank-likelihood`, `nonpositive-floored`, `noise-model-absorbance`, `response-offset`, `blank-spread`, `bayes-fails-freq-passes` |

| 2026-11-29 | MADI_P3_GAPS (2,760 curves) and ELISA project 118 | top standards fall below the peak on 6-84% of curves per experiment; the prozone correction pushes `d` to its bound | hook (prozone) effect; the legacy correction replaces post-peak points with rising made-up values | i-spi-compute 1.4.0 / curveRcore 0.9.0: `hook_handling = mask` (default for new studies); study in `dev/RESULTS_upper_asymptote_freq_2026-11-28.md` | `hook-masked`, `hook-unresolved`, `hook-corrector-used` |
| 2026-11-30 | MADI_P3_GAPS IgG3 (also IgG1/IgG4) and ELISA project 118 | 18-23% of samples "saturated" in IgG3, piled up at the top of the curve; their signal is above every standard on the plate (median 2-3x, up to 8x) while the plate reads 30x higher elsewhere | the standard, not the assay, levels off: NIBSC 06/140 IgG3 reaches only ~7x the blank (DT, PT, TT 2-5x), and it has no units for polio or the pentamer (IgG1 weak only for that source); absorbance plates hit the assay's own ceiling instead | report it (no fit setting fixes it): `weak-standard` / `samples-above-standard` with per-platform thresholds set from all 52,894 standard curves in the database, help notes on the evidence, mechanisms and 12 literature sources; remedies are a stronger standard, a higher dilution, or relative/signal analysis | `weak-standard`, `samples-above-standard` |

| 2026-12-03 | MADI_P3_GAPS (project 17) and Gaps subclasses (project 50), 4,347 assessable curves | single dilute-end calibrator wells far from the same dilution on the other plates: 345 wells in 308 curves (7.1%) at 4 robust SD; fitted-curve residuals miss them (0.1% beyond 2 SD) | dilute-end spikes and dips (carry-over, pipetting, artefacts) pull the lower asymptote and LLOQ | i-spi-compute 1.6.0 / curveRcore 0.12.0: `low_end_handling` (default flag); study in `dev/PLAN_low_end_mask_2026-12-03.md` | `low-end-spike`, `low-end-not-assessed` |

| Phase 2c | any experiment (project 17 and project 50 are the usual test beds) | the report was one long document: about ten lines of warning per fit unit, the weak-standard paragraph repeated, no way to see which pattern a finding belonged to, and the pattern engine saw only the frames the report fetched (no per-well standards, samples or LLOQ/ULOQ, so P1 flatness, P8, P9, L4 to L6, L8, L9 and L10 were not assessed) | the findings were written before the pattern cards existed | three-layer report (verdict and counts, patterns table, detail appendix), `card` field on every finding, two-line notice from the pattern counts, LLM export with the full text of the cards that fired, three more scoped fetches wired into `fit_diag_fetch` | `fit_diag_report_text`, `fit_diag_report_llm`, `fit_diag_notice`, `src/test-fit-diagnostics-report3.R` |

Open cases: FHA_FcR2A_11-38 and FHA_FcR3A_1-38 (stored fits raw, now inherit
true: recompute); PTgen_Fc2A_1-38 (experiment-level false override remains).

## 7. Known limits

- It can only assess what was persisted; a setting changed after the fit is
  detectable only through the inferred scale.
- Heuristic thresholds, not statistical tests; a clean report is not proof of a
  good fit.
- Reads ten tables per build (seven result tables plus the per-well standards, the
  samples and the LLOQ/ULOQ diagnostics), so it is built on demand, not on tab open.
  The samples table is the largest; the fetch is scoped to one experiment.
- Not exercised in a live browser during development beyond the deployed
  reports users pasted back.

## 8. Pattern engine

`src/pattern_engine.R` decides, for each fit unit and curve, which of the 19 frozen pattern cards apply (P1 to P9 upper end, L1 to L10 lower end). It is pure R (no database, no Shiny) and works on the same frames as `.fd_unit`, reusing its helpers.

- **Cards:** `src/help/patterns/<id>.yaml`, one per pattern, with the detector block (`fn`, `assess`, `needs`, thresholds). The map of every finding id to its cards, with a short message of at most 120 characters for the shorter report, is `src/help/patterns/finding_map.yaml` (not a card).
- **Spec and rules:** `dev/curve_ends_guides/cards_tools/CARD_DETECTOR_MAP.md` (what each detector does, its levels and thresholds, what is not implemented). Accepted cut-offs are in `PATTERN_THRESH`; numbers that already exist in `FD_THRESH` or `FD_WEAK_THRESH` are taken from there by reference.
- **Levels:** detected, indicated (part of the signature), not_detected (assessed, absent), not_assessed (data missing; the reason and the missing data are given). L1 is derived from L2 to L10 and is never reported as a finding.
- **Use:** `ctxs <- pattern_ctx_all(d, extra)`; `df <- pattern_evaluate(ctxs)`; `pattern_summary(df)`.

How to add or change a detector:

1. Edit the card's `detector` block in the YAML (thresholds, `needs`, `not_assessed_when`); the generator keeps it. Run `python dev/curve_ends_guides/cards_tools/roundtrip_check.py` (19 of 19) and `test-pattern-cards.R`.
2. Add a threshold to `PATTERN_THRESH` with its source, label and status; reuse the existing constant when one exists.
3. Write or change `detect_<id>(ctx, thresh)` returning `list(level, evidence, reason, needs_missing)`; define in the function comment what `detected` and `indicated` mean, and say what is not assessed.
4. Add to `test-pattern-engine.R` a case that triggers it, one that does not, one with the data missing, and the boundary cases of every threshold (just below, at, just above).
5. Update `CARD_DETECTOR_MAP.md`. When a new finding id is created in `.fd_unit`, add it to `finding_map.yaml` (the test fails until it is mapped).

Case-log habit, extended to cards: when a new fit-failure pattern turns up, add the rule, the test and a case-log row (section 6) as before, and also say which card it belongs to. If it belongs to none, the ids are frozen, so a new card needs the owner's decision; until then map the finding to the closest existing card with a note.

## 9. Report layers, notice and LLM export (Phase 2c)

The report is three layers after a short header (project, study, experiment, severity). Layers 1 and 2 are the short read; layer 3 keeps everything the report held before.

| Layer | Content |
|---|---|
| 1. Verdict and counts (12 lines at most) | units assessed; findings by severity; patterns by level (detected, indicated, not detected, not assessed, from `pattern_summary`); the attention line; the three most important actions from `.fd_strategy` (first sentence, identical actions of several units merged); report and rule versions |
| 2. Patterns | one line per pattern that fired (detected or indicated): id and title, level, units, curves, the key evidence number, the card's first check (else the short message of a finding that maps to the card), card id. Then `Not assessed` (one line each, with the reason and `needs_missing`, and a note when `std_wells`, `samples` or `diagnostics` were not available), the patterns assessed and not found, and the warnings that no fired pattern accounts for (sampler, settings, plates) with their short messages |
| 3. Detail | `How to read this report` (the fixed preamble and the weak-standard text, unchanged), versions and settings (`FD_SETTINGS`), every finding with message, evidence, action and card, the pattern rows that fired with their evidence, strategy, standard strength, fit units, sampler table, and per unit the settings with provenance and the tables |

- **Short messages.** Any finding text in layers 1 and 2 is the `short_message` of `help/patterns/finding_map.yaml` (120 characters at most); the long `message` and `action` strings stay in layer 3 and in the JSON.
- **`card` field.** Every finding row has `card` (the card ids from the finding map, joined by `, `; empty when the finding belongs to no card), in the Markdown table and the JSON.
- **JSON.** All earlier keys stay. New keys: `patterns` (the evaluation, one row per unit x pattern plus one per fired curve), `pattern_summary`, `rule_versions` (`report`, `pattern_rules`), `card_ids` (patterns that fired), `verdict`, and `pattern_error` when the engine did not run.
- **Notice** (`fit_diag_notice`, also the job-completion notification and the verdict list of the tab). Line 1 is `pattern_summary()$attention`, for example `4 patterns need attention: P4 x 8, P5 x 1, P8 x 1, L2 x 1. Open Fit diagnostics.`; line 2 appears only when warnings remain that no fired pattern covers, and gives at most three short messages. When the engine did not run, or no pattern was detected but warnings exist, the notice is at most three lines of one short message each (never the long messages). `NULL` when nothing needs attention. With `job_id`, only that job's units count.
- **LLM export** (`fit_diag_report_llm(rep, cards = pattern_cards())`). One self-contained Markdown string: a preamble (what the report is, the levels, the evidence labels Shown, Supported, Hypothesis and Convention), layers 1 and 2, the full text of each card that fired once (summary, signature, in brief, mechanisms with all their labels, how to distinguish, what I-SPI shows, response, references), the evidence tables (`evidence_json` expanded, reasons, `needs_missing`), then layer 3 with the settings, versions and `PATTERN_THRESH`. With `cards = NULL` the cards are left out and the export says so. The tab has a checkbox `Include full pattern cards` (on by default) and a button `LLM export (.md)` beside the `.md` and `.json` downloads; the `.md` download is the three-layer report without the full cards.
- **Engine not loaded or failing.** `fit_diag_build` stores `rep$patterns` (`ok`, `eval`, `summary`, `brief`, `rule_version`, or the error). The report then says `Patterns: not evaluated (reason)`, `card` is empty, and the notice falls back as above. `app.R` sources `pattern_engine.R` after `fit_diagnostics_report.R`.
- **Not wired.** `other_plates` (the standards of plates of the same group that are not in the unit, a reference for L8) is not fetched; L8 then uses the unit's own plates only.
- **Test.** `src/test-fit-diagnostics-report3.R`: layers in order, layer 1 length, layer 2 equals the fired patterns, `card` fields, JSON keys, notice, LLM export (each fired card once, none of the others, all labels), the frames absent, the engine absent, the tab.

## 10. Diagnostics overview (Compare fits, v1.10.0)

Compare fits has a mode that shows the pattern engine's result for a whole experiment as one grid (`src/diagnostics_overview.R`, tests `src/test-diagnostics-overview.R`, help note `data.results.diagnostics_overview`). It runs `fit_diag_fetch` and `fit_diag_build` (so every table is optional and an absent one only turns the patterns that need it into `not_assessed`) and draws `rep$patterns$eval` and `rep$findings`; it adds no detector. Rows are plate fits (a curve in a fit unit; a plate fitted by both engines has two rows). A plate takes its own curve row for a pattern when the engine raised one, otherwise the unit's row (a unit-level row without curve rows applies to every plate). L1 is not a column (it is the absence of L2 to L10). The curve-quality columns are the findings that `finding_map.yaml` gives no card (error shown as detected, warning as indicated); they describe the unit, so all its plates carry the same cell. Titles and the In brief line come from the cards, the header is `.fd_layer1`, and `not_assessed` is hatched, never green. Sources are the canonical standard sources of Compare fits (`source_alias`).

## 11. Pattern card strip (Explore fits, v1.11.0)

Explore fits can show the cards that fired for the plate fit on screen (`src/card_strip.R`, tests `src/test-card-strip.R`, help note `compute.standard_curve.card_strip`). It adds no detector and no query of its own: behind a tick box (off by default) it runs `fit_diag_fetch` and `fit_diag_build` once per experiment and fit state (key: project, study, experiment and `calib_dirty`; a failed run is not cached), because the cost of a pass is the fetch of the experiment's tables, not the rules, and then reads the plate's rows from `ov_long` (the same selection as the Diagnostics overview, so the overview and the strip agree) and the evidence from `rep$patterns$eval`. Titles, In brief lines, first checks, evidence labels and the two notes (`distinguishable_from_data`, `not_assessed_note`) are read from the card YAML at display time. Detected and indicated cards are chips; `not_assessed` cards are one expandable line with the reason and what they need and are never drawn as fine; `not_detected` cards are a collapsed count. A table that cannot be fetched only turns the patterns that need it into `not_assessed`; a failed fetch or engine gives a plain message and the plot is untouched. The cards are not help topics (the help loader does not read `help/patterns`), so *Full card text* renders the YAML as the report does (`.fd_card_md`), linking a reference to a help topic only where the card names one that exists.

## 12. Pattern documentation generated from the cards (v1.12.0)

The 19 pattern cards (`src/help/patterns/*.yaml`) are the single source of the pattern documentation. `tools/cards_docs.R` reads them and writes one help topic per card (`src/help/pattern_notes/<id>.md`, help id `patterns.<id>`, title equal to the card's title), an index topic (`patterns.index`, upper end then lower end, with the In brief line and the evidence labels of each card) and one reference document (`docs/patterns.md`). The text is copied from the card, never retyped; each file starts with the header "Generated from src/help/patterns by tools/cards_docs.R; do not edit". After any card edit, run `Rscript tools/cards_docs.R` and commit the result. The test `src/test-cards-docs.R` fails when a committed file differs from a fresh run, when a card has no topic, when a `see_also` id does not resolve, when a title differs from the card, or when `finding_map.yaml` names a card that does not exist. The generated notes live in their own folder, `help/pattern_notes` (added to `HELP_CONTENT_DIRS`), because `help/patterns` holds only the YAML source and `test-pattern-cards.R` requires that. The card strip offers the topic as a second link, *Help topic*, next to *Full card text*, and the Fit diagnostics tab lists the topics of the patterns that fired; both links are absent when the topic is not in the registry, so their output is otherwise unchanged. The strip's *Full card text* still renders the YAML, because the card carries fields (detector thresholds, evidence per mechanism) that the topic presents differently.
