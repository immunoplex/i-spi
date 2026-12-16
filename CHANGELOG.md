# Changelog

From v1.0.0, releases follow [semantic versioning](https://semver.org): `vMAJOR.MINOR.PATCH`.
A release tag builds the image `ghcr.io/immunoplex/i-spi:MAJOR.MINOR.PATCH` (and `:MAJOR.MINOR`);
pushes to `main` keep building `:main`. Earlier releases were tagged by date (`vYYYY.MM.DD`, with
a `.N` suffix for a second release on the same day); those tags remain as history.

## v1.13.3 — Literature references on the pattern cards are links

Needs compute 1.12.0 and the stored library `cards-1.2` (both live). No database change.

- **Literature links on the pattern cards**: the references of a card that point to a literature note (`data.results.lit.*`, 21 notes in the stored library `cards-1.2`) are now links. They were plain text because the Help reader only asked the database for `patterns.*` ids. Sanz, Breen, Jacobson and the other cited papers open their note from the full card.

## v1.13.2 — Readable "not assessed" cells

The pattern strip and the Diagnostics overview draw "not assessed" in light purple instead of diagonal grey stripes.
No other change; needs no new compute or database release.

- **Diagnostics overview**: a not-assessed cell is light purple instead of diagonal grey stripes; the legend says "Light purple".
- **Pattern strip**: a "not assessed" row now has a light purple background instead of diagonal grey stripes, so its text is readable.

## v1.13.1 — The pattern cards are always available

The pattern-cards gate (`ISPI_ENABLE_PATTERN_CARDS`, `options(ispi.enable_pattern_cards)`) is removed. It dated from the
live engine, which was slow and blocked the shared R process; since 1.13.0 the cards are read from the stored rows, so
nothing needs hiding. Explore Fits shows the pattern strip under the plot (the "Show pattern cards for this curve" box is
now ticked by default), and the "Diagnostics overview (all plates)" comparison mode is always listed. The variable and the
option are ignored.

## v1.13.0 — The app reads the stored fit diagnostics only; it calculates none

The fit diagnostics and pattern results are calculated by the compute service (`curveRpatterns`, worker image 1.11.0,
rule version `cards-1.1`) and stored in the `calib_diag_*` tables. From this release the app only reads and shows
them. It needs compute 1.11.0 and the stored results; an experiment with no stored check says so in words and offers
Recompute. Each curve carries only its own verdict; the result for a whole fit group is shown once, in a banner.

- **Status line and Recompute** (Standard Curve): the stored check is current, stale (fits, settings or rules changed), behind, or
  not yet made; Recompute sends a forced `patterns` job through the compute API (trigger `recompute`) and the queue box shows it.
  Settings and mask saves mark the check stale and ask to confirm before a job is sent; nothing is queued automatically.
- **Strip, overview, Fit diagnostics report, downloads and the post-fit notice** are all built from the stored rows
  (`src/stored_*.R`); the report is rebuilt from them and matched against the old live report on a real experiment.
- **No live engine**: `pattern_engine.R`, `fit_diagnostics_findings.R`, the live servers and their tests are deleted; the pure
  display helpers are in `src/fit_diag_display.R`.
- **Card text, finding map and the pattern Help notes** come from the stored card library (details below). (The pattern cards
  were still hidden by a gate in 1.13.0; 1.13.1 removed it.)

### The pattern Help notes are read from the stored library when opened

The Help notes of the pattern cards (`patterns.<id>`, `patterns.index`) are no longer files. When a note is opened,
`help_entry_for_id()` asks the reader set in `app.R` (`options(ispi.help_topic_reader)`), which reads the note from
`calib_diag_topic` for the latest published rule version (new `src/stored_topics.R`). A note is cached per rule
version; the latest rule version is re-read every ten minutes; a failed read shows no note and is not kept. There is
no file fallback: the app needs the database for everything else. The note's "see also" links and references come
from the stored card. The link to a note is drawn without reading anything. Deleted: `src/help/pattern_notes`
(20 files) and its entry in `HELP_CONTENT_DIRS`. The weak-standard literature notes stay as files. `docs/patterns.md`
is unchanged. Tested in `src/test-stored-topics.R`.

### The app keeps no copy of the pattern card text

The pattern cards and the finding map are read from the stored card library of the run's rule version
(`calib_diag_card.card_json` and `calib_diag_rules.finding_map_json`), not from files. A published library never
changes under one rule version, so a read is kept for the session; a failed read is not kept, and the strip, overview
and report say so instead of drawing without text. New `src/stored_cards.R` (`sc_library`, `sc_cards`, parsers).
Deleted: `src/help/patterns/*.yaml` and `finding_map.yaml`, `tools/cards_docs.R` and `tools/README.md`, and the tests
of the YAML files and the generator. The help notes in `src/help/pattern_notes` and `docs/patterns.md` stay as
static copies (header changed; edited by hand from now on). `src/testdata/pattern_cards.json` and `finding_map.json`
are a copy of the `cards-1.1` library for the tests; the stored card JSON equalled the old YAML for all 19 cards.
Tested in `src/test-stored-cards.R`.

### Compute queue box: two queues, patterns jobs last

The compute service now keeps a second, low-priority queue for `patterns` jobs, and a worker takes one only when
no other job is waiting. The "This compute queue" box (Standard Curve and Precision Weights tabs) lists the queued
jobs in the order a worker takes them: fit and weights jobs by creation time, then a separate "Patterns, low
priority" list numbered on from them. "Your queue position" counts only the jobs that run before yours, so a
patterns job never raises a fit job's position. A returning session no longer resumes a patterns job as its own job
(it carries the curve ids of the fit that queued it). The queue lists up to 200 jobs instead of 50 and says when
more are waiting. Nothing changes while no patterns job exists; an older service that sends no `queue` field is read
by job type. New pure helpers in `src/compute_queue_view.R`, tested in `src/test-compute-queue-view.R`.

### Pattern cards: names masked in five cards

The cards will be published in the `curveRpatterns` package, so the sentences that named a subclass with an
antigen, a functional readout, or an antigen are reworded (no change to any threshold, rule, evidence label or
card id). Edits: L10 and L4 (the example antigen of project 50 and the functional-readout experiment of project 17
no longer named), P4 (antigen names removed; the pertussis reference serum stays), P5 (the per-feature hook shares
grouped), P6 (the subclass of the project 17 example not named). `docs/patterns.md` and the pattern help notes are
generated again. The card tests pass as before. Cited published sources are unchanged.

## v1.12.4 — The fit diagnostics report file split in two (no change in behaviour)

Nothing a user sees changes: no new setting, no change to the database, no change to any
number or text. The file `src/fit_diagnostics_report.R` held two kinds of code, and they are now
two files, so that the part that works out the findings can move into its own package
(`curveRpatterns`, see `docs/design/curverpatterns_v0.1.0_plan.md`) while the text builders stay in
the app.

### Changed
- **`src/fit_diagnostics_findings.R` (new)** holds the findings engine: fetching one experiment's
  stored fit tables (`fit_diag_fetch`), building the findings of each fit unit (`fit_diag_build`,
  `.fd_unit`, `.fd_strategy` and the helpers they use), the severity and weak-standard summaries, the
  thresholds and versions (`FD_THRESH`, `FD_WEAK_THRESH`, `FD_REPORT_VERSION`, ...), the pattern key
  names and the finding map reader. 28 functions and 10 objects.
- **`src/fit_diagnostics_report.R`** keeps the text builders: the notice, the three layers, the
  Markdown, JSON and LLM reports, the card text and the reference lines (28 objects). It needs the
  findings file, which `app.R` now sources first.
- **`src/pattern_engine.R`** loads the findings file (it needs the engine's helpers, not the text
  builders). Tests that source the files, and the tests that read the findings file for the finding
  ids, load the new file; no test expectation was changed.

### Checked
- **A pure move.** Sourcing the old file and the two new files, every one of the 66 objects the old
  file defined is defined after with the same text and the same value, none is defined in both files,
  and no function of the findings file calls a function of the text-builder file.
- **The app's own tests give the same result before and after, file by file:** 4,592 expectations pass
  and the same 16 fail and 6 error in the same six files on the unchanged code and on the split code (they
  fail on the unchanged code of this machine too: `test-card-strip`, `test-fit-diagnostics`,
  `test-help-registry`, `test-linearity`, `test-linearity-stored` and `test-posterior-plumbing`, with
  the same counts in both). The tests of the engine, the cards and the card documentation
  pass as before.

## v1.12.3 — Pattern cards switched off by default

The pattern cards still slowed the app after v1.12.2: one report for a large experiment of project 17
takes about 8 s to compute plus 5 to 8 s to fetch, all in the shared R process, and the same pass ran
after every completed fit job in every open session. The controls are hidden until the pattern
engine moves out of the app (see `docs/design/pattern_characterisation_worker.md`).

### Changed
- **New switch.** `ISPI_ENABLE_PATTERN_CARDS` (`true`, `1` or `yes`) or the R option
  `ispi.enable_pattern_cards`. Off when unset, as for `ISPI_ENABLE_ADDITIVE_WEIGHTS`.
- **With the switch off:** the Explore fits tick box "Show pattern cards for this curve" and the
  Compare fits mode "Diagnostics overview (all plates)" are not shown. The pattern engine is not run
  by the Fit diagnostics report, the Diagnostics overview or the check that follows a completed fit
  job. The report still builds from its findings and says "The pattern cards are switched off in this
  installation." in place of the patterns.
- `fit_diag_build()` has a new argument `patterns` (default `TRUE`, so existing callers and tests are
  unchanged). The app passes `pattern_cards_enabled()`.
- The check after a completed fit job still fetches the report frames and builds the findings (about
  6 s of fetching for a large experiment). Only the pattern step is removed.

## v1.12.2 — Faster pattern engine

Building the pattern report (the pattern cards strip, the Fit diagnostics report and the Diagnostics
overview all use it) took 37 s for one experiment of project 17 (330 curves, 42,504 sample
rows), and the app waited for it. Most of the time went to repeated work, not to the statistics:
the sample-pair check (P8 and L9) cut the samples into thousands of small data frames and bound
them again, once for each of the two patterns, and several helpers rebuilt a data frame for every
curve in every detector. The results are unchanged.

### Changed
- **Sample pairs (P8, L9).** The pair table is computed for all samples at once instead of one data
  frame per sample.
- **Per-curve helpers.** The standard wells, the blank row and the hook table of a curve are picked
  by index and built directly, with the same columns and types as before.
- **Row table of `pattern_evaluate()`.** One data frame is built at the end instead of one per row.
- **The run record of a job** (its parameters, with the hook rows of every curve) is parsed once and
  kept for the next few reads, because every fit unit of the job reads it again.
- **One run of the findings per unit.** `fit_diag_build()` hands the findings it has already computed
  to the pattern contexts; they were computed a second time before. `.fd_patterns()` and
  `pattern_ctx_all()` take them as an optional argument and compute them as before when it is absent.
- No detector, threshold, card or report text is changed.

### Measured
Same stored data, run in the app pod, one run each before and after. The result of the engine, the
report and the report text were compared with `identical()` against the output of v1.12.1 and
were the same on all three experiments.

| Experiment (curves) | Pattern engine before | after | Whole report before | after |
|---|---|---|---|---|
| Project 17, IgG1 (330) | 36.7 s | 6.4 s | 37.3 s | 8.3 s |
| Project 17, ADCP (60) | 4.9 s | 2.1 s | 5.7 s | 2.0 s |
| Project 50, IgG3 (280) | 26.0 s | 5.4 s | 26.3 s | 5.5 s |

Fetching the stored tables is unchanged (5 to 8 s for the largest experiment). On a development machine the medians of three runs were 26.4 s before and 5.6 s after for the whole report of project 17, IgG1.

### Tests
- New `src/test-pattern-engine-speed.R`: the previous implementations of the pair table, the wells,
  the blank row and the hook table are kept in the test and compared with `identical()` on hand-made
  cases (no pairs, one pair, ties in the dilution factor, a missing LLOQ, dilution formats, several
  curves) and on a random data set; it also checks the cached run record.

## v1.12.1 — Fix: the pattern engine was reported as not loaded in the running app

In the running app the pattern cards strip said "The pattern engine did not run (The pattern engine
(pattern_engine.R) is not loaded.)", and the Fit diagnostics report listed the patterns as not
evaluated. The engine was loaded. The check that looks for its four functions passed `exists` straight
to `vapply`, which searches only the global environment, while `app.R` sources the engine into the
server's local environment. The unit tests source the files globally, so they did not show it.

### Fixed
- `.fd_patterns()` (`src/fit_diagnostics_report.R`) looks for the engine functions from inside the
  function, so it finds them wherever the files were sourced. No detector, threshold, card or report
  text is changed.
- New test in `src/test-fit-diagnostics-report3.R`: a fresh R process sources the report and the
  engine into a local environment, as `app.R` does, and checks that the engine is found. It fails on
  v1.12.0 and passes with the fix.

## v1.12.0 — Pattern documentation generated from the cards

The 19 pattern cards in `src/help/patterns` are now the single source of the pattern documentation
in this repository. Nothing is retyped: the pages are generated from the cards. Design:
`docs/design/fit_diagnostics.md`, section 12.

### Added
- **One help topic per pattern card** (`patterns.P1` to `patterns.P9`, `patterns.L1` to `patterns.L10`;
  folder `src/help/pattern_notes`). Each topic gives the card's In brief line, what it looks like, why
  it happens with the evidence label of each cause, how to tell the causes apart, what to check first,
  what I-SPI shows, what to do, the evidence labels of the card, the detector thresholds as
  Conventions, and what cannot be told from the stored data. The titles are the titles of the cards.
- **An index topic** (`patterns.index`) that lists the 19 patterns, upper end then lower end, with the
  In brief line and the evidence labels of each.
- **`docs/patterns.md`**, the same content as one reference document with the pattern tables, for the
  public documentation.
- **The generator** `tools/cards_docs.R` (with `tools/README.md`). Run `Rscript tools/cards_docs.R`
  after any card edit and commit the generated files.
- **Links to the topics.** The pattern cards strip in Explore fits shows a *Help topic* link beside
  *Full card text*, and Data > Results > Fit diagnostics lists the topics of the patterns that fired.
  Both links are absent when the topic is not in the help registry, so the output is unchanged then.
- **Test `src/test-cards-docs.R`.** It fails when a committed generated file differs from a fresh run,
  when a card has no topic, when a title or a `see_also` id does not resolve, or when
  `finding_map.yaml` names a card that does not exist.

### Changed
- `help/pattern_notes` is added to `HELP_CONTENT_DIRS`. No card, detector, threshold or report text
  is changed.

## v1.11.0 — Pattern card strip in Explore fits

Uses the pattern cards and the fit-diagnostics report of v1.8.0 and needs no new computation.
Design: `dev/DESIGN_frontend_posterior_and_pattern_cards_2026-12-07.md`, sections 4, 5 and 11.

### Added
- **Show pattern cards for this curve** (a tick box on the left of Explore fits, off by default). It
  adds a strip under the plot, after the notes of the prior-based view, that lists the pattern cards
  found in the plate fit on screen. Each card that was detected or indicated is a chip with the card
  number, its title, a marker (letter and word as well as colour) and the key number of the check.
  Selecting a chip shows the card's *In brief* line, what the data show for this curve (the reason
  and every number the check found), what to check first, every evidence label of the card (Shown,
  Supported, Hypothesis, Convention, with the label of each likely cause), and what cannot be told
  from the stored data. *Full card text* opens the whole card in a window.
- **Patterns that could not be assessed** are one line, "N patterns could not be assessed: the data
  they need are missing (...)", that expands to the list with the reason and what each needs. It is
  never drawn as a clean result. Patterns that were checked and not found are only a collapsed
  count. A note names the result tables that were not available.
- **Cost.** The strip reads the stored results of the whole experiment once (the same fetches and
  engine as the Fit diagnostics report and the Diagnostics overview) when it is first switched on,
  keeps them for every plate and method of the experiment, and reads them again only when the stored
  fits change. A table that is unavailable never blocks the plot; the patterns that need it are
  shown as not assessed. It works for frequentist and Bayesian fits and for the Classic, Posterior
  and Both views.
- Help note `compute.standard_curve.card_strip` (how to read the strip). The pattern cards are not
  help topics, so the full card is built from the card files, as in the report.
- `src/card_strip.R` (pure functions and a small module, loaded by `app.R` after
  `diagnostics_overview.R`) and `src/test-card-strip.R`.

### Unchanged
- The plot, the rail below it, the notes and the other tabs. With the strip off, the curve plot and
  the notes are identical to those of v1.10.0 (compared on mocked data for the Classic, Posterior
  and Both views); the only addition to the page is an empty placeholder under the notes.

## v1.10.0 — Diagnostics overview in Compare curves

Uses the pattern cards and the fit-diagnostics report of v1.8.0 and needs no new computation.
Design: `dev/DESIGN_frontend_posterior_and_pattern_cards_2026-12-07.md`, sections 4, 5 and 11.

### Added
- **Diagnostics overview** (a new choice under *Comparison mode* in Compare fits). *Build overview*
  reads the stored results of the selected experiment (the same fetches and the same pattern engine as
  the Fit diagnostics report) and draws one grid: a row per plate fit, a column per pattern card at the
  upper end (P1 to P9) and the lower end (L2 to L10), then the checks of the fit itself that belong to
  no card (sampler, settings, plates). Colour is the evidence level: detected, indicated (part of the
  signature), not detected, and not assessed, which is hatched grey with a question mark and is never
  drawn as fine. Hover gives the card title, the result, the key number, the reason and the card's
  *In brief* line; a click opens that plate in the *All plates* view. Columns that could not be assessed
  for any plate are listed under the grid with the reason (a tick box shows them hatched).
- **Across sources.** With more than one standard source, a block per source (the patterns it fired)
  and a table counting, per pattern and source, the plate fits that fired; a *Source* selector filters
  the grid.
- The header repeats layer 1 of the report (same function, same words) and points to Data, Results,
  Fit diagnostics for the full report. Help note `data.results.diagnostics_overview`.
- `src/diagnostics_overview.R` (pure functions plus a small module, loaded by `app.R`) and
  `src/test-diagnostics-overview.R`.

### Unchanged
- The five existing comparison modes and their default (*All plates*). Their page is the same except
  that the fit-comparison panel is also hidden in the new mode (a test compares it with `main`).

## v1.9.0 — Prior-based estimates in Explore fits

Needs data computed with prior-based estimates (i-spi-compute 1.8 or later, setting *Prior-based
estimates* on); without them nothing changes. Design:
`dev/DESIGN_frontend_posterior_and_pattern_cards_2026-12-07.md`, sections 3 and 11.

### Added
- **Sample estimates choice in Explore fits** (Classic, Posterior, Both), shown only when the loaded
  samples carry prior-based values. Classic stays the default and is drawn exactly as before.
- **Prior-based layer.** A diamond at the median on the fitted curve with a bar for the 95% interval
  on the concentration axis (values are divided by the dilution factor so they sit on the same axis
  as the usual estimates). A lower end of zero is drawn in the left margin, an open upper end runs to
  the right edge. Samples above the standards and groups without an LLOQ are not drawn and are noted.
- **Strip below the curve** showing, per sample, the probability of being below the LLOQ (height and
  colour).
- **Marker for values that rest mostly on the prior**: a filled diamond with a dark outline and a
  cross (never an open symbol, which already means a masked standard). Rule: default prior, or
  probability below the LLOQ of at least 80% with the 95% interval spanning the LLOQ
  (`PD_DOMINATED_RULE`).
- **Flat-prior note** (a badge, an expandable text under the plot, a line in the plot subtitle) for fit
  groups whose prior spread is at the fit bound (2.99 or more); a short note for groups whose noise
  factor is at the cap (7 or more, `PD_NOISE_CAP`). Help notes
  `compute.standard_curve.posterior_view` and `compute.standard_curve.posterior_flat_prior`.
- `src/posterior_display.R` (pure functions, loaded by `app.R`) and `src/test-posterior-display.R`.

### Changed
- The column dictionary text for `noise_factor` no longer states a cap of 4.

## v1.8.0 — Pattern cards and a clearer fit-diagnostics report

The fit-diagnostics report is shorter where people read it and as detailed as before where an
analyst or an LLM needs it. It now uses the 19 pattern cards (P1 to P9 at the upper end of the
curve, L1 to L10 at the lower end; rule version `cards-1.0`). Design:
`dev/DESIGN_frontend_posterior_and_pattern_cards_2026-12-07.md`, sections 4 to 6.

### Added
- **Pattern engine and cards.** `src/pattern_engine.R` decides which cards apply to each fit unit
  and curve (detected, indicated, not detected, or not assessed with the reason and the data
  missing). The cards are YAML files in `src/help/patterns/`, one per pattern; the file
  `finding_map.yaml` maps every finding to its cards with a short message (120 characters at most).
  `app.R` loads the engine after the report code.
- **Three-layer report.** Layer 1, verdict and counts (12 lines at most): units, findings by
  severity, patterns by level, the three most important actions and the versions. Layer 2, one
  line per pattern that fired (level, units, curves, key number, what to check first, card id),
  the patterns that could not be assessed with the reason, and the warnings that belong to no
  pattern. Layer 3, the detail: the whole earlier report, with the fixed preamble and the
  weak-standard text moved under *How to read this report*. No text was removed.
- **`card` field** on every finding, in the Markdown table and the JSON. The JSON keeps every
  earlier key and adds `patterns`, `pattern_summary`, `rule_versions`, `card_ids` and `verdict`.
- **LLM export** (`fit_diag_report_llm`, button *LLM export (.md)*, with the checkbox *Include full
  pattern cards*, on by default): a preamble that explains the levels and the evidence labels
  (Shown, Supported, Hypothesis, Convention), layers 1 and 2, the full text of each card that
  fired once, the evidence tables, settings, versions and the detail layer.
- **Three more fetches** in the report (`std_wells`, `samples`, and the LLOQ/ULOQ `diagnostics`
  frames, from the existing scoped fetch functions). Each is wrapped, so an unavailable table never
  blocks the report; the patterns that need it are listed as not assessed.

### Changed
- **Job-completion notice and the verdict list** of the Fit diagnostics tab are two short lines
  ("N patterns need attention: P5 x 12, L3 x 4. Open Fit diagnostics.", plus at most three short
  messages for warnings outside the patterns). Without the engine, or when no pattern was found but
  warnings exist, the notice lists at most three short messages. The long messages stay in the report.
- The report reads three more tables per build (the samples table is the largest).

## v1.7.0 — Prior-based estimates: settings, fetch and bundles (first step)

Needs i-spi-compute 1.8.1 (curveRcore 0.14.1, curveRbayes 0.9.2) with migration 017 for
the new columns; without it the app behaves as before. Nothing is drawn yet: the display
of the estimates and of the pattern cards follows in later releases (design:
`dev/DESIGN_frontend_posterior_and_pattern_cards_2026-12-07.md`).

### Added
- **Settings.** `posterior_estimates` (none / on; default none), `posterior_zero_prob`,
  `posterior_min_samples`, `group_scale_rule` and `group_scale_max_plates` appear in the
  settings editor (they are database rows) and now have help notes (info icon), and are
  listed with the fit settings in the Fit diagnostics report.
- **Compute fits** has a *Prior-based estimates* choice for the Bayesian engine
  (*Use settings*, *None*, *On*); *Use settings* sends nothing and lets the cascade decide.
- **Data layer.** The twelve prior-based columns of `calib_samples` (`post_mean`,
  `post_mean_below_lloq`, `post_q_lo`, `post_q_med`, `post_q_hi`, `post_p_below_lloq`,
  `post_status`, `prior_source`, `prior_location`, `prior_sd`, `prior_zero_prob`,
  `noise_factor`) are fetched with the other sample columns when the table has them and
  appear in the Back-calculated samples table and its downloads. They are documented in the
  column dictionary.

### Changed
- **Data bundles** (RData, JSON, Excel) are format `ispi-data-bundle/3`. The new columns and
  settings are included; the format number changed so readers can tell.

## v1.6.0 — Low-end calibrator outliers

### Added
- **Low-end calibrator outliers are flagged on the curve plot.** A single calibrator
  well at one of the most dilute levels that sits far from the same dilution on the
  other plates of the fit group (a spike or a dip) gets a purple open diamond; hover
  shows its size and the setting that controls it. The Parameters caption reports
  "Low-end handling: flag, N dilute-end wells flagged, kept in the fit" (or "left out of
  the fit", "no outlier", "not assessed"). Runs from before i-spi-compute 1.6.0 show
  nothing new.
- **Setting `low_end_handling`** (none / flag / mask; default flag) with six companion
  settings (threshold, minimum SD, levels examined, sides, cap, minimum plates) in the
  settings editor, at every scope. Flag changes no fit; mask leaves the flagged wells
  out of the fit (`exclusion_reason = 'low_spike'`, own symbol on the plot). Help note
  "Low-end calibrator outliers" and glossary entry "Low-end outlier".
- **Two fit-diagnostics findings:** `low-end-spike` (info; warning when 25% or more of a
  unit's curves carry one; per-well table in the report) and `low-end-not-assessed`.

### Requires
- i-spi-compute 1.6.1 (worker keeps the per-group record; 1.6.0 stored it at the top
  level only) with migration 015 applied. Flags appear after a recompute.

## v1.5.2 — Layout templates inherit the fit settings

### Changed
- **Layout templates inherit the fit settings from the settings cascade.** The
  `antigen_list` sheet's Top Standard Concentration (`standard_curve_max_concentration`)
  and lower-asymptote columns are pre-filled with the value the settings give for the
  experiment, analyte and antigen, so a value set once at study or project level shows
  in every template (bead, ELISA and flow). Where the settings have no value, the cell
  shows the default (10000 for the top concentration; was 100000, then blank in 1.5.1).
  If the settings cannot be read, the template says so and uses the defaults. A cell is
  never blank. (Copying the value from another experiment of the study is available
  behind `options(ispi.import_sibling_default = TRUE)` but off, because earlier imports
  wrote the old 100000 default into every study.)
- **The import writes only overrides.** A cell that matches what the settings give the
  experiment writes nothing and removes an older copy, so the experiment keeps following
  the study value; a cell that differs (including because the study value changed after
  the template was downloaded) overrides the setting for that experiment, analyte and
  antigen. Previously every import wrote a per-antigen copy that masked any study-level
  value. Experiments imported earlier are not changed.
- **A blank in these four columns is now a validation error**, as is a non-numeric value,
  a top concentration of 0 or less, or an unknown constraint method; an unusually large or
  small top concentration is a warning. Templates downloaded from 1.5.1 have blank cells
  and need the values filled in (or re-downloading).

### Fixed
- Antigen-list rows that name a feature now apply to that feature only. In the flow
  combined experiment (one row per isotype) the last isotype's value used to be applied
  to every isotype.

### Added
- Help note *Top standard concentration*; the layout-template and upload notes describe
  the four settings.

## v1.5.1 — Per-antigen settings in the bundles

### Fixed
- **Settings in the download bundles now show the values the fits used.**
  The `settings` sheet was resolved for the experiment only, so a setting set
  per antigen and feature (Top Standard Concentration from the layout upload)
  showed the system default instead. The sheet now has an
  `antigen_feature_values` column, and the bundles (RData, JSON, Excel) carry a
  new `settings_by_antigen` table: one row per experiment, antigen, feature and
  setting wherever a value differs from the sheet, resolved with the same
  function the compute worker uses before a fit.

### Changed
- **Layout templates leave `standard_curve_max_concentration` blank** (bead,
  ELISA and flow templates; was pre-filled with 100000). A value in the layout
  becomes a per-antigen, per-feature setting at upload and overrides the
  cascade; blank leaves Top Standard Concentration to the settings cascade
  (system default 10000). Enter the standard's undiluted concentration there
  only when it is known. The template examples now show 10000. Existing
  studies keep their stored values.
- **Help: Bayesian model selection resolves virtual ties to the simpler
  model** (curveRcore 0.10.0 / curveRbayes 0.7.0 in i-spi-compute). The
  *Model selection (Bayesian)* and *Fit / model selection* notes explain the
  rule and the `+parsimony` criterion label.

## v1.5.0 — Weak standard check

### Added
- **Weak standard check** in Data > Results > Fit diagnostics. Per plate, on
  the raw response, with thresholds per platform (from the plate header):
  - bead arrays: *very weak* when the top standard reads below 5x the blank,
    *weak* below 10x, or when 10% or more of the samples read above it while
    the plate reads at least 10x higher elsewhere (the standard serum levels
    off below the samples, not the assay);
  - ELISA: very weak below 3x, weak below 5x; samples above the standard are
    the assay's own ceiling;
  - flow cytometry and ECL: measured, not judged.
  Findings `weak-standard` (error when half or more of a fit unit's plates are
  very weak, warning when half or more are weak) and `samples-above-standard`
  (samples above a good standard or the ELISA ceiling: dilute further; a
  warning on bead arrays when half or more of the plates have 30% or more of
  their samples above). The thresholds were set from all 52,894 standard
  curves in the database. The tab shows a *Weak standard* panel per feature,
  antigen and standard source with a plain-language explanation and a link to
  the help. New help notes: *Weak standard*, *the I-SPI analysis* (the
  evidence), *why standard curves level off, hook, or stop below the samples*
  (physical, chemical, biological and immunological mechanisms), *what the
  literature says*, and one note for each of 12 sources. The report
  (Markdown/JSON) carries the summary, per-plate tables, the explanation and
  the references.

## v1.4.2 — Per-curve run settings; prozone switch retired

Reads the per-group run records of i-spi-compute 1.4.1 (recommended); works
with earlier runs as before.

### Changed
- **Data tab tables**: a column with long values (Results > Run `params` and
  `manifest`, and any other cell over 120 characters) shows a one-line summary,
  e.g. `View {14 keys} 3.2 kB`; *View* opens the full value, pretty-printed, in
  a modal. The other columns stay readable. CSV downloads and the RData/JSON
  bundles keep the full values.

### Removed
- **Apply prozone correction** switch (`apply_prozone`) and its help note are
  gone from Change Study Settings; *Hook (prozone) handling* replaces it (its
  help note now says so). Stored values are kept and the worker still reads
  them; the app no longer writes the setting (`set_setting` refuses it and
  names `hook_handling`; `unset_setting` can still clear a stored override).

### Fixed
- **Run settings per curve**: a compute job fits several groups (antigen ×
  feature) into one run record, and before i-spi-compute 1.4.1 each group's save
  replaced the previous one's settings. So every curve of a job showed the
  *last* group's noise model, response offset, blank value and hook summary.
  The curve view, its Parameters caption and the fit diagnostics now read the
  curve's own group record (`params.groups`) when the run has one.
- **Parameters caption**: when a *mask* run recorded no hook row for the curve
  (runs of i-spi-compute 1.4.0, which kept only the last group's rows), the
  caption says "Hook handling: mask" instead of wrongly "no hook detected". The
  plot's hook symbols show what was masked. Recompute to get the full caption.

## v1.4.1 — Hook (prozone) handling

Needs i-spi-compute 1.4.0 (curveRcore 0.9.0, curveRfreq 0.6.2, curveRbayes 0.6.1)
and its migration 014.

### Added
- **Hook (prozone) handling** (`hook_handling`): *mask* (default for new
  studies) leaves the standard levels past a curve's peak out of the fit when
  they fall clearly below it; *correct* is the legacy prozone correction; *none*
  fits every standard. Detection threshold `hook_mask_sd` (noise SDs, default 1)
  and masking cap `hook_mask_max_levels` (default 0 = no cap). Studies that
  already had fits keep their earlier behaviour (migration 014). Set it in
  Change Study Settings or choose it in Compute fits for one job. Help note
  `settings.hook_handling` (the info symbol beside all three settings); glossary
  entries *Hook effect*, *Automatic masking (hook)* and *Hook unresolved*.
- **Curve plot**: standards masked by the hook rule are drawn as orange open
  downward triangles with their own legend entry, *Standard (masked: hook)*,
  apart from manual masks.
- **Explore fits, Parameters tab**: the caption names the hook handling and,
  under *mask*, whether a hook was detected, how many levels were masked, the
  peak drop in noise SDs, and "hook unresolved" with its reason.
- **Fit diagnostics**: `hook-masked` (with a per-plate table), `hook-unresolved`
  and `hook-corrector-used`; the hook settings are listed with the fit settings.

### Changed
- **Prozone correction help** now says what the correction does and points to
  Hook handling; the setting is labelled legacy.
- **Numeric settings** in Change Study Settings take their allowed range from
  the setting's catalog row (e.g. 0.5-5 for the hook threshold) and accept
  decimals unless the setting is an integer.

## v1.4.0 — Noise model setting; response offset; fit diagnostics for absorbance

Needs i-spi-compute 1.3.0 (curveRcore 0.8.0, curveRfreq and curveRbayes 0.6.0) and its migration 013.

### Added
- **Noise model** (`noise_model`): *constant* (default, as before) or *additive
  + proportional* (SD = sqrt(sigma_add^2 + (cv x response)^2), estimated once per
  fit group), recommended for absorbance. Set it in Change Study Settings (per
  antigen) or choose it in Compute fits for one job; *Use settings* keeps the
  cascade. Help note `settings.noise_model`, linked from both places; glossary
  entries *Noise model* and *Response offset (c)*.
- **Explore fits, Parameters tab**: a caption with the fit's noise model, the
  response offset c and any blank value subtracted, and a plain-language meaning
  for the noise terms (`sigma_add`, `cv`, `sigma_resid`, `sigma_obs`, `nu`).
- **Fit diagnostics**: `noise-model-absorbance`, `response-offset`,
  `nonpositive-floored`, `blank-spread`, `noise-floor-applied`,
  `bayes-blank-likelihood` and the
  experiment-level `bayes-fails-freq-passes`; `noise_model` is listed with the
  fit settings. Case: ELISA project 118.

### Changed
- **Curve plot y-axis labels** are in the assay's own units when the fit added
  an offset c or subtracted a blank value (c removed, blank value added back).
- **Blank wells glossary entry** now says what I-SPI does with blanks: quality
  checks and plotting; in the fit only with blank handling *included*;
  subtracted only when chosen; never deciding the offset.
- `scale-vs-assay` no longer flags raw-scale absorbance fitted with
  `noise_model = add_prop`, and its advice names that option.

## v1.3.5 — No plotly click warnings at sign-in

### Fixed
- **plotly "plotly_click ... is not registered" warnings at sign-in** were still
  logged after 1.3.2: plotly checks the registration after the page update,
  outside the handler added then. The mask click observers on Explore fits and
  Plate Dilution Series now read clicks only once their plot has been drawn.

## v1.3.4 — About page without a chosen study

### Fixed
- **About page before a study is chosen** showed "Compute releases behind study
  Click here" (the sidebar placeholder) with "none recorded". The study section
  now appears only once a study is selected.

## v1.3.3 — Database settings from DB_* names; auth0 package removed

### Changed
- **Database settings from `DB_NAME`, `DB_HOST`, `DB_PORT`, `DB_USER`,
  `DB_PASSWORD`**, the names i-spi-compute uses (in madi-preprod the login comes
  from ConfigMap `app-config` and secret `madi`). The old `db`, `db_host`,
  `db_port`, `db_userid_x`, `db_pwd_x` are still read when the new names are
  unset, and the log then says so; they will be dropped in a later release.

### Removed
- The unused `auth0` package (`library(auth0)`, `options(auth0_disable)`, and its
  install in the Dockerfile). Sign-in uses Dex, and the app reads no
  `AUTH0_*` setting, so the `AUTH0_*` values in the deployment manifests can be
  dropped. The docker-compose service, image and container are named `i-spi`
  instead of `madi-toolset` / `madi-lumi-reader`.

## v1.3.2 — Panel errors after sign-in fixed; quieter server log

### Fixed
- **"View, Process, and Export" panel error after sign-in** ("argument is of
  length zero", the most frequent error in the preprod log). The panel read
  tab and study inputs before the browser had sent them.
- **Beads info box error** ("missing value where TRUE/FALSE needed") when the
  experiment's assay type is unknown, e.g. right after signing out.
- **Low-bead-count table error** ("undefined columns selected") for
  experiments without some optional columns; the table now shows the columns
  the experiment has.

### Changed
- **Quieter server log.** The plotly "plotly_click ... is not registered"
  warnings (two per session start, the most frequent lines in the log) are
  silenced; the Compare fits forest plot uses `geom_errorbar(orientation = "y")`
  instead of the deprecated `geom_errorbarh()`. A warning raised while the Data
  tab loads a table is now logged with the table name and calling frames.

## v1.3.1 — Masking works under the restricted database login

### Fixed
- **Masking and unmasking failed under a restricted database login** with
  "permission denied for schema madi_results". Each save ran
  `CREATE TABLE IF NOT EXISTS madi_results.calib_recalc_flag`, and PostgreSQL
  checks the right to create in the schema even when the table exists. The
  table is now looked up first and created only when missing. The same error
  had silently hidden the "fit needs recalculating" flags.

## v1.3.0 — Control sources in QC; plates without test samples; sample identifiers from descriptions

### Added
- **Controls by control source in QC > Plate dilution series > Sources.** Every
  control of the antigen is drawn per plate as a dotted trace labelled
  *name | control source* (e.g. `QC1Orange | jackson_high`), joined across its
  dilutions. *Show with the standards* picks test samples and/or controls, and
  a *Control source* list narrows the controls.
- **Controls on the standard curve (QC > Standard Curve > Explore fits).** A
  *Controls* legend entry, hidden until clicked, plots the control wells at
  their back-calculated concentration and measured response. The hover gives
  sampleid, control source, dilution and well and, for replicate wells on the
  plate, their number and the CV% of response and concentration.
- **Control source in QC > Replicate Linearity**: a *Control source* filter on
  each axis and in the same/different rules, a *Control source vs control
  source* comparison and a "More than one control source" set count.
- **Replicate CV%** in Replicate Linearity: `pair_cv_pct`, and the replicate
  count and CV% of each side (`x_rep_n`, `x_rep_cv_pct`, `y_rep_n`,
  `y_rep_cv_pct`) in the pairs table; `cv_pct` and `rep_cv_pct_median` in the
  consensus table. CV% is 100 × SD / mean of the observed estimates, not pcov.
- Glossary: *Control source and curve source*.
- **Description pattern in the plate editor.** "Apply to matching wells" with a
  pattern such as `QC1*, QC2*` retypes every well whose description matches,
  on every plate and at every dilution, without selecting wells; the number of
  matching wells is shown first.
- **Source in the plate editor**, typed in or taken from the plate (file)
  names: the parts that differ between plates are proposed (e.g.
  `jackson_ON_JHM_high`, `southern_low`), editable, with a per-plate preview. It
  overrides the Source from the description rule (25 characters at most).
- **Experiments without test samples** (reagent or standards bridging, assay
  optimisation): *This experiment has no test samples* turns the per-plate
  "no test samples" error into a warning, and such plates get
  `nominal_sample_dilution` "1" instead of an empty value. No placeholder
  samples are added.

### Changed
- **Replicate Linearity keeps control sources apart.** Every comparison other
  than *Control source vs control source* requires the same control source, so
  a control from one supplier is no longer paired with another's as a plate or
  dilution replicate. "Source" there is now labelled **Curve source**; the
  download keeps the `x_source` / `y_source` column names.
- **`sampleid` comes from the well's description**, for every specimen type:
  the dilution ratio removed, letters and digits only, at most 15 characters
  ("QC1 (Orange) 1:50" -> `QC1Orange`, "Inhouse Ref 1:2952450" -> `InhouseRef`).
  It used to hold the number from the type code or a copy of the well. A well
  with no description keeps the type-code number. Different descriptions that
  end up with the same identifier are listed as a validation warning. Applies
  to new uploads; stored data is unchanged. Grouping by `sampleid` (replicates,
  linearity control sets) now follows the description.
- **"Same wells on every plate"** leaves wells that have no type and no reading
  alone, on every plate, instead of turning them into samples with no
  description (batches whose plates use different columns).

### Fixed
- **Description groups after a re-type.** A specimen-type tab drawn before its
  rule existed showed the separator "_" and, when the browser reported it,
  replaced the separator proposed from the data (a space for "QC1 (Orange)
  1:50"): every description became one element and the groups could not be
  configured. The box now takes the rule's separator instead.

## v1.2.0 — Choosing the precision-weights model; the same diagnostics for both models

Needs i-spi-compute 1.2.0 (curveRcore 0.7.1, curveRweights 0.3.1) and migration
012, both in place since 2026-11-22. With the additive model switched off (the
default) the model choice stays hidden, but two things are visible to everyone:
the run-time estimate above Submit, and the weights-fit table's diagnostics and
*check* column. Fits computed before 1.2.0 show "no diagnostics stored" there
until they are rerun.

### Added
- **Switch per deployment.** The additive weights model can be enabled with the
  environment variable `ISPI_ENABLE_ADDITIVE_WEIGHTS=true` (e.g. in the k8s
  manifest). The R option `ispi.enable_additive_weights` still works and wins
  when set.
- **Compute weights, in three steps** (additive model enabled):
  1. *Check the data*: for the selected method and scope, the number of samples
     and curve groups, people and time points, out-of-range samples (or that
     censoring was not recorded), readings per sample, the spread of the
     samples' SE, and the weights a run would replace, with a one-line
     recommendation. Nothing is switched automatically.
  2. *Choose the model*: Multiplicative stays preselected. The additive model's
     options (censor out-of-range samples, person term, kappa estimated or
     fixed at 1, and under Advanced beta1) take their
     defaults from the data check; options the data cannot support are greyed
     out with the reason.
  3. *Review and submit*: the job described in words and what it replaces.
- **Help**: new pages *Which precision-weights model?*, *Check the data* and
  *Additive model options*; glossary entries *tau*, *kappa* and
  *identifiability*. Each links to the section of the curveRweights guide that
  goes deeper.
- **Run-time estimate above Submit, for both models** (also with the additive
  model switched off): curve groups x seconds per group, scaled by the
  iterations x chains of the Advanced MCMC settings and by censoring. Calibrated
  on the 2026-11 sim runs at 4000 x 4 (about 40 s per group multiplicative,
  48 s additive, 145 s additive with censoring). The iteration inputs now accept
  what the compute API accepts (1000 to 20000; warm-up at least 100).
- **Results: the same diagnostics for both models.** With calib schema 0.7.1
  the weights-fit table shows `rhat_max`, `n_divergent`, `ess_min`,
  `ident_sd_ratio`, `resid_sd` and `resid_sd_ratio` for every fit, and the
  *check* column covers multiplicative rows too: sampling did not converge,
  kappa or beta1 weakly identified or wider than its prior, kappa fixed or
  outside 0.5 to 2, a variance model that gives low-SE (or high-SE) samples too
  much weight, and fits made before the diagnostics were stored. A
  multiplicative-only table without these columns (older schema) is unchanged.
  New glossary entry *Precision-weights fit diagnostics*. The download bundles'
  `weights_meta` carries the fit options.

### Changed
- What **tau** and **reliability** mean is stated correctly: with the person term
  (the default when people have several samples) tau is the variation *within*
  a person and reliability is a within-person reliability. Both, and kappa, are
  specific to the calibration method; the caption and help say not to compare
  Bayesian with frequentist values.

## v1.1.1 — Safe project queries; local sign-in bypass by environment

### Fixed
- **Manage Project: user input no longer becomes SQL.** Creating, joining and
  loading a project built its queries by pasting the project name, project
  number and user email into the SQL text. A name or email with an apostrophe
  failed, and the same gap allowed SQL injection. Every value is now passed as a
  bound parameter, project numbers must be whole numbers, and creating a project
  reads the new id with `RETURNING` instead of `currval()`. The same applies to
  loading a project from the project tables (`ui_handler.R`).
- **Local development without sign-in** (`LOCAL_DEV=1`) works from the
  environment alone: the app acts as `LOCAL_DEV_EMAIL` (default
  `local-dev@example.org`). Previously it needed an edit to `app.R`, and the
  sign-in and sign-out buttons switched to a different hard-coded account.
  `Renviron.example` documents both variables. The commented personal email
  address in `app.R` is removed.

## v1.1.0 — Stored estimates for controls and standards; About page

Needs i-spi-compute 1.1 (migration 011, curveRcore 0.7.0). On a database without
migration 011 the app still runs; the new tables are skipped and the views below
say why they are empty.

### Changed
- **QC > Replicate Linearity: controls and standards are read, not computed.** The
  compute job now stores, for every curve and method, the same estimates for control
  wells (`calib_controls`) and standard points (`calib_standards`) that it stores for
  test samples, from one calculation in curveRcore; earlier curves were filled once
  by a backfill using the same code. The app's own back-calculation
  (`linearity_backcalc.R`: posterior-median inverses, pcov read from the grid, scale
  guessed from the standards, and its self-check) is removed. The load message and
  the report state how many curves carry stored estimates.
- **Standard Curve > FDA 2018 classification** takes each standard's accuracy from
  the stored `recovery_pct` (median over a level's wells per plate) instead of
  inverting the curve in the app; the in-app copies of the curveRcore inverses are
  removed. A curve without stored estimates says so.

### Added
- **Data tab: Back-calculated controls and Control reference values** tabs, also in
  the RData, JSON and Excel bundles and the per-table CSVs. Control reference values
  show the study's rows and the project-wide rows.
- **Data tab: Back-calculated standards and Blanks** tabs (`calib_standards`,
  `calib_blanks`): the standard points and blank wells each fit used, the standards
  with their stored estimates and `recovery_pct`. Also in the bundles and CSVs.
- **About** (sidebar): the I-SPI version and commit, the database's calib schema
  version, and the compute releases (worker version, curveR packages, CmdStan) behind
  the stored results, overall and for the selected study, read from
  `calib_run.manifest`.
- Study **clone** copies the study's `control_reference` rows; study **delete**
  removes them and the curves' `calib_controls` rows; masking deletes clear
  `calib_controls` with the other curve results.
- Help: notes and schema entries for `calib_controls` and `control_reference`.

## v1.0.0 — Additive precision-weights model (feature-flagged); semantic versioning

### Changed
- Versioning: releases are now tagged with semantic versions (see above), and a release tag
  builds a versioned image. The image records its version and commit in `BUILD_STAMP`.

### Added
- **Precision Weights: additive measurement-error model (feature-flagged, off by default).**
  With `options(ispi.enable_additive_weights = TRUE)` the *Compute weights* panel offers a
  *Variance model* choice. *Additive* writes each sample's variance as real between-sample
  variation plus the measurement error the curve reports, so weights are bounded by
  1/tau^2, each sample gets a reliability, and out-of-range samples are treated as censored
  instead of weighted. The Summary figure, fit table and per-sample table are model aware
  (tau, kappa, reliability, censoring). Guides and the curveRfreq / curveRbayes pages are
  linked from the panel and the help pages. Needs i-spi-compute with migration 010 and
  curveRweights >= 0.3.0 / curveRcore >= 0.6.0. With the flag off nothing changes.
- Help: new glossary entry *Reliability*; schema and data-dictionary entries for the new
  `calib_weights` / `calib_weights_fit` columns.
- `AI_USE.md`: how generative AI is used in this project.

## v2026.11.11.3 — Replicate Linearity: controls and standards

### Added
- **Quality Control > Replicate Linearity: controls and standards.** Tick **Include**
  (test samples, controls, standards) before *Find replicate sets*, then choose which
  type to compare. A control's set is its name on one antigen and feature; a standard's
  is its dilution level. The worker stores no concentration for either, so the app
  computes it from each curve's stored best model (Bayesian: posterior-median
  parameters), reads pcov from the stored precision profile and takes the gate class
  from LLOQ/ULOQ. A control well is estimated through every source and method of its
  plate and antigen. Masked controls and excluded standards are left out.
  A control is named by its `source` (for example `QC1 (Low)`, `Inhouse Ref`) when its
  `sampleid` is only the well, so one control is one set across plates and dilutions.
  Loading controls reports how many wells survive each stage (stored, matched to a curve,
  not masked, fitted, with a concentration).
  On load the app checks itself against the worker (the model inverse against the
  stored grid; the pcov it reads against the pcov stored for test samples) and the
  result goes in the report. Help note `qc.linearity.kinds`; design in
  `docs/design/replicate_linearity.md`. No schema or worker changes.

### Changed
- **Importer, "Configure the description field" > 4. Result**: the table now shows
  where each description is found: the number of wells and a "Where (plate: wells)"
  column such as `1. p1: A1, A2, B4 (+3 more); 2. p2: C5`, with wells in plate order.
  It lists every distinct string in the group (up to 200, paged, with column filters)
  instead of the 12 longest, and the "incomplete" message names the plate and wells of
  each example. In a big batch the sparse, oddly formatted label can be found without
  scanning plate after plate.
- **Importer, plate layout**: **Label characters** now defaults to 10 and offers 2 to 25
  (plus Auto). Wells widen to fit the label, so a long label is not clipped; a plate
  wider than the panel extends past it.

### Fixed
- **A long red error (for example after a failed batch fit) could not be closed.** The
  notification grew taller than the screen, so its close button was off-screen. Every
  notification is now capped to 60% of the window height and scrolls, with the close
  button always visible.
- **Bio-Plex .rbx / .srbx import: % aggregate beads and mask flags were never read.**
  - The mask flag is the "outlier" flag Bio-Plex Manager stores for every well and
    analyte (byte 12 of the 24-byte quantification record). It matches the vendor
    export's Outlier sheet cell for cell on every plate exported from the same file.
  - % aggregate beads is derived per well from the stored event counts:
    100 x (total - gated) / total. The binary stores no percentage. The first-read
    well (A1, occasionally B1) has no event counts, so it has no value.
  - The reader puts `pctaggbeads`, `masked` and `mask_reason` on the long response
    table, the layout template keeps them on its `assay_response_long` sheet, and the
    assembler writes them to `xmap_standard`, `xmap_sample`, `xmap_control` and
    `xmap_buffer`. Flagged points are therefore **masked from the start**, per analyte,
    with the reason "Bio-Plex Manager outlier flag (.rbx)" (or "masked at import" when a
    row has none). Edit the `masked` column of the template sheet before uploading to
    change this; other readers are unchanged.
- **Description pre-processor: two real defects found by the long-failing
  `test-assay-shape-rules.R`.**
  - A sample description like `PT01_T0_100` (PatientID_TimePeriod_Dilution) no longer
    loses its dilution: one bare integer left over after both the subject and the
    timepoint is proposed as the dilution.
  - A dilution ladder among ordinary samples was never proposed as standards: the
    "a curve is not a plate" size check divided by the wells that carry a numeric
    token instead of by the plate's candidate wells, so it was always 100%.

## v2026.11.11.2 — Quality Control: beads, sample identity, curve downloads

### Changed
- The **Quality Control - Basic** tab is now **Quality Control**.
- The **Bead Count** choice is now **Beads**, and appears only for bead-array
  experiments (it is hidden for absorbance/ELISA). A switch at the top selects
  **Bead Count** (the existing view) or **Aggregate Beads**.

### Added
- **Beads > Aggregate Beads**: percent aggregate beads (`pctaggbeads`, stored from
  the instrument file for samples, standards, controls and blanks) on the y axis
  against well position on the x axis, coloured by well type, with the study's
  `% aggregate beads` threshold, a list of wells above it, hover detail, and a
  CSV download. Help note `qc.bead_aggregate`.
- **Plate Dilution Series > Sources**: the details of a test-sample point now also
  show its well, patientid and timeperiod.
- **Standard Curve > Curve and Precision**: the test-sample popup shows patientid and
  timeperiod.
- **Standard Curve > Back-calculated samples**: a real **well** column (from the
  raw sample table) and **specimen_id** replace `sampleid`; where the importer stored
  the well as the sample id, specimen_id reads "(same as well)". The sample popup
  leads with the well, and the Replicate Linearity hover uses the same rule.
- **Standard Curve > Back-calculated samples**: experiment, plate (short name),
  antigen, feature and method are added to the table, with downloads of the table
  (.csv) and of everything stored for the selected plate, antigen and method (.xlsx:
  samples, standards, blanks, model selection, parameters, gates, LOQ/LOD limits,
  fitted grid).

## v2026.11.11.1 — Replicate Linearity

### Added
- **Quality Control > Replicate Linearity** (between Standard Curve and Precision
  Weights): finds samples measured more than once (duplicates, several dilutions,
  several plates, frequentist vs Bayesian, several curve sources), lets you choose
  what goes on each axis, and shows how well the estimates agree. Test samples
  only; standards, controls and blanks are planned.
- Scatter with a 1:1 line, regression line with confidence band, fill colour by
  the y point's gate class and outline by the x point's (9 combinations), point
  size by combined precision, and hover with plate, well, patientid, timeperiod,
  specimen_id, sample_dilution, wavelength, method and source for both axes.
- **Error model:** both estimates carry error (Deming; York when weighted) or only
  y (ordinary / weighted least squares), on the log10 or natural scale, with the
  error-variance ratio taken from pcov, set to 1, or entered.
- **Regression uses** all pairs, pairs within a pcov gate for each axis, or all
  pairs weighted by precision; the two not chosen are reported as sensitivity
  analyses.
- **Agreement:** Lin's concordance coefficient and Bland-Altman bias, limits of
  agreement and trend lead; Pearson r, R-squared and Spearman are kept. Duplicates
  also report within-pair CV and ICC.
- **Transforms:** map y onto x (1:1), or harmonize both sets to the latent
  concentration; plus a consensus concentration with an interval per sample.
- Report (Markdown and JSON) with project, study, experiment, set definition,
  model, regression and agreement, sensitivity analyses, transformation parameters
  and consensus; downloads for the pairs and the consensus table.
- Help: an information icon beside every control opens a plain-language note
  (`qc.linearity.*`), and three Glossary entries under a new topic, "Agreement and
  linearity". Design note: `docs/design/replicate_linearity.md`.

### Notes
- Gate class is missing for about 40% of stored samples; it is then inferred from
  the pcov pass flag and the report says how many were.
- No schema changes and no worker changes.

## v2026.11.11 — Fit diagnostics

### Added
- **Data > Results > Fit diagnostics**: builds a report for the selected
  experiment from the stored fit, sampler, parameter, gate and LOO results. It
  gives a verdict, ranked findings with evidence, and ordered next steps, and
  downloads as Markdown or JSON written for an LLM to read.
- Report content: response scale as actually fitted, settings in force with
  tier and who/when for overrides, pooled-fit size, sampler statistics
  (R-hat, ESS, divergences, tree depth, E-BFMI, Student-t `nu`), per-plate
  parameter heterogeneity and outliers, gate failures, LOO reliability.
- Assay-aware warning when the response scale does not match the assay
  (for example raw absorbance fitted without a log transform).
- Warning when a stored fit no longer matches the current settings.
- A notice after each completed compute job listing its warnings and errors.
- Help: glossary entry "Fit diagnostics report", how-to note for the tab, and
  a design/growth document, `docs/design/fit_diagnostics.md`.

### Also in this release
- Data > Raw inputs: Replicates and Subtract Wavelengths tabs.
- Import: optional-step roll-ups, approve-loop fix, rbx run dates and plate progress.

### Notes
- Motivating case: ELISA plates 1–10 (project 92) fitted poorly because an
  experiment-level override set `is_log_response = false` for absorbance data.
- No schema changes and no worker changes.
