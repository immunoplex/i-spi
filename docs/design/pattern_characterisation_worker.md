# Pattern characterisation in the compute worker — design note

Status: proposal. The owner has decided the points in the table below. Three questions
remain open (section 12), with the questions that the decisions raised. Nothing in this
note is built. It assumes the engine speed-up of v1.12.2 (a separate change) and says why
the worker still needs it. Related: `docs/design/fit_diagnostics.md` (sections 8 to 12).

Evidence labels used for claims that need one: **Shown** (measured, or read in the code in
this work), **Supported** (follows from documented behaviour, not tested here),
**Hypothesis** (not checked), **Convention** (a choice, not a finding). Section 13 lists
what could not be verified.

## Decisions made

| # | Decision | Choice | Consequence |
|---|---|---|---|
| 1 | Findings and patterns | Both are stored from the same worker pass, under one run, in **separate tables** | The strip, the Fit diagnostics tab and the overview need no fetch of the 15 tables for layers 1 and 2; the two halves cannot disagree |
| 2 | Where the shared engine lives | A **new package repository in the curveR suite**, proposed name `curveRpatterns`, built, versioned, pinned and released like curveRcore, curveRbayes and curveRweights | The app and the worker install the same tagged package (section 4) |
| 3 | Recompute | Automatic after each fit job **plus** a recompute button in the app that sends a request to the compute API (same API and key path as fit jobs), which enqueues the patterns job on the worker | A `patterns` script type in the client, the API and the worker; the hosting modules receive the API client (section 6) |
| 4 | Queue | A **second queue key on the same workers**, lower priority than fits | Fits are served first. The multi-key behaviour is unverified and is checked before build (section 3) |
| 5 | Stale or missing rows | A **label warning** that points to the queue status, where the patterns job shows. **No live computing in the app** (the slowness). **Stale old rows are hidden** under the warning | Until stored rows exist for an experiment, the strip, tab and overview show only the warning, so the backfill must run before the app release is relied on (section 5) |
| 6 | Who owns the cards and the logic | **`curveRpatterns` owns** the cards, the detectors and their logic, the finding map, the thresholds, the **cards documentation generator**, the generated help topics and reference page, and the evidence record (labels and sources), and also the **two QC guides and their website** (decision G). The reason: the cards, the logic, the literature review behind them and the database of fitted curves will grow and be revised, and that must not need a release of the I-SPI app | The app keeps only the rendering; a card or threshold revision is a package release followed by a backfill; the guides, now in the same package, include the card fields instead of retyping them (section 9) |
| 7 | Bundles | The RData, JSON and Excel bundles carry the stored tables as **additive frames**. The **bundle format number stays 3**. The new tables are recorded in the **bundle manifest** | The check that existing JSON readers ignore unknown frames moves to the test plan (section 8) |
| 8 | Retention | The **latest two runs** per experiment are kept; the run row survives after its detail rows are pruned | Pruning is part of the worker's write transaction (section 5) |
| 9 | Settings and staleness | A **settings change alone makes stored findings stale**; the settings fingerprint is part of `input_hash` | A change of a setting shows the warning until the next run (section 5) |
| 11 | Where the new tables are defined | The tables are added to the **curveRcore data contract and the calib schema** (component `calib_schema`, now 0.8.0), **not** as an independent schema component. curveRcore **releases first** | A curveRcore release (proposed 0.15.0, schema 0.9.0) precedes `curveRpatterns` v0.1.0; compute and the app pin the new tag (sections 5 and 10) |
| G | The guides and the website | **Both QC guides**, the upper curve guide (P1 to P9) and the lower curve guide (L1 to L10), live in `curveRpatterns`. The package's **GitHub Pages website (pkgdown) is the home of their content**: a clear structure with a table of contents, and a reference section in which every reference is a working link, cited in the text and listed, and listed only if cited. The package holds cards, detectors, thresholds, finding map, generator, guides, reference list and website | A separate workstream from the worker: conversion of the Word sources, one reference database, a fidelity check, link and style checks, Word files generated from the same source (section 9). The Word files stay frozen deliverables until the conversion is verified. The release is proposed to split into `v0.1.0` (engine) and `v0.2.0` (guides and site) |

Questions 10, 12 and 13 of the earlier list are not decisions; they are checks and are in
the test plan (section 8) and the build checklist (section 11).

## 1. Problem and measured costs

The pattern cards strip (Explore fits), the Fit diagnostics tab and the Diagnostics
overview (Compare fits) each run the same pass in the shared app R process: fetch the
experiment's tables, build the findings (`fit_diag_build`), run the 19 detectors
(`pattern_evaluate`). R is single-threaded, so while it runs every session on that pod waits.

| Measure (one experiment of project 17: 330 plate fits, 42,504 sample rows) | Value | Label |
|---|---|---|
| Fetch of the 15 tables (`fit_diag_fetch`) | 6.3 s | Shown |
| Report build (`fit_diag_build`), which includes the engine | 37.8 s | Shown |
| of which the pattern engine (`.fd_patterns`) | 34.9 s | Shown |
| of which the sample-pair step (`.pe_pairs`, P8 and L9) | about 23 s | Shown |
| Total for one pass | about 44 s | Shown |
| Cache | One experiment per session, kept until the stored fits change (`calib_dirty`) or another experiment is opened | Shown (`card_strip.R`) |
| Reuse of the Data tab's frames | The Data tab loads raw frames eagerly and the `calib_*` tables lazily, per session. About half of the 15 loaders are shared, so reuse would save part of the 6 s, never the 35 s | Shown |

Further findings from the code:

| Finding | Label |
|---|---|
| **The same pass also runs after every completed fit job.** `poll_once()` in `std_curve_calc_module.R` calls `fit_diag_build(fit_diag_fetch(...))` and `fit_diag_notice` once per completed job, in the app process, to show the "check these fits" notification. This is a third trigger, and it competes with the fitting work (the job's own curves have just been written). Its cost in the app was not timed; it runs the same code as the profiled pass | Shown (code); cost Hypothesis |
| `pattern_ctx` runs `.fd_unit` again for every unit when `with_findings = TRUE`, so the findings are built twice in one report | Supported (read, not timed) |
| The three consumers each repeat the pass for the same data (separate reactives, no shared store) | Shown |

Why the engine fix is not enough on its own. After v1.12.2 the pass is expected to take
seconds (Hypothesis, not measured). Seconds per experiment in the shared app process is
still a pause on every first view and after every fit job, and the 6 s fetch remains. A
worker pass runs the same detectors for every experiment of every study, so the faster
engine is still needed in the worker (Supported).

## 2. Characterise and report: the split

| | Characterise | Report |
|---|---|---|
| What | Fetch the tables, build the findings, run the 19 detectors; levels, evidence, reasons, missing data, per unit and per curve | Turn stored rows into cards, layers, notice, strip, overview, exports |
| Cost | Heavy (section 1) | Light (formatting; card text from the YAML) |
| When | Once per fit state | Every view |
| Where (decided) | Compute worker, separate job | App |

What each output needs, and whether stored rows alone are enough:

| Output | Needs | From stored rows alone? |
|---|---|---|
| Notice (`fit_diag_notice`), including the one after a fit job | pattern rows, findings, per-unit findings, severity | Yes. The post-job notification is read from the stored run instead of computed in the app |
| Layer 1 (verdict, counts, attention line, top three actions, versions) | pattern rows, findings, strategy, versions | Yes, with the strategy stored |
| Layer 2 (fired patterns, not assessed, assessed and not found, warnings no fired pattern explains) | pattern rows, findings with short messages and card ids, card text (first check) from the YAML in the app | Yes |
| Card strip | pattern rows and evidence for one plate; unit-to-curve map with plate, method, antigen, feature, source | Yes, with the unit-curve table |
| Diagnostics overview | the same rows plus findings for the quality columns | Yes |
| Layer 3 (detail) | per-unit tables (standard strength, sampler, plates, gates), settings **with provenance** (who set a value, when), run parameters | **No.** Needs the live fetch |
| Note about absent tables (`std_wells`, `samples`, `diagnostics`) | which tables existed at the time | Yes, with `available_json` stored |
| LLM export | layers 1 and 2, full card text, evidence tables, thresholds, then layer 3 | Layers 1 and 2, cards, evidence and thresholds yes; layer 3 needs the live fetch |
| JSON export | `patterns`, `pattern_summary`, `rule_versions`, `card_ids`, `verdict` | Yes (the summary is recomputed from the rows by `pattern_summary`, a pure function); the earlier keys that carry tables need the live fetch |

So the strip, the overview, the notice and layers 1 and 2 never need the 15-table fetch.
The *Build diagnostics report* button and the layer 3 part of the LLM export keep a live
fetch for the detail, but they no longer run the engine.

To keep the consumers unchanged, the app rebuilds a report-shaped list from stored rows:
`rep$units` (method, antigen, feature, source, curve ids, plates, the unit findings),
`rep$findings`, `rep$patterns` (`ok`, `eval`, `summary`, `brief`, `rule_version`),
`rep$strategy`, `rep$available`. A layer-3 field that is absent produces a plain note
("detail needs a live report"), not a table (Convention).

## 3. Where it runs

| Option | Effect | Cost | Risk | Verdict |
|---|---|---|---|---|
| (a) Inside the fit job, same worker process | Results exist the moment fits finish | Adds to every fit job's time and memory; shared failure path | A pattern error or leak could fail a fit; fits already use all cores (`WORKER_CORES` 16) | Rejected |
| (b) A separate job type on the existing queue (`script_type` `patterns`) | The same separation the weights jobs have: a separate Rscript process, so a crash cannot touch a calibration job. Runs server-side, even with no browser open | An entry in the supervisor's script registry, a worker script, API and client changes | Occupies a worker slot while it runs | **Decided** |
| (c) Nightly or batch sweep | Simple | Results lag the fits; stale after any change | Users see "not computed" or old rows by day | Used only for the backfill |
| (d) Keep in the app, compute live, optionally with `future` | No new storage | The app already uses a `multicore` plan (Shown: `global.R`), but forking a Shiny process that holds a database pool is fragile (Hypothesis) | Repeats the work per session and per consumer, in the process every user shares | **Rejected** (it is the cause of the slowness, section 1) |

**Queue (decided): a second key on the same workers, lower priority than fits.** Fit jobs
keep the existing key; patterns jobs go to a second key. A worker asks for both keys in
order, so a pattern job is taken only when no fit is waiting. Jobs already running are not
interrupted, so a pattern job that has started still occupies its slot until it ends.

**Unverified, and how it will be verified before build.** The proposal relies on Redis
`BLPOP` serving several keys in the order given (Supported: documented Redis behaviour).
The supervisor today uses one key (Shown: `QUEUE_KEY`, one `blpop` call), and what is not
yet known is the client library's behaviour with a key list, the number of workers per
tier, and how the API's `cancel` and the status counts behave with two keys.

| Step | Check | Pass condition |
|---|---|---|
| 1 | Read the supervisor loop and the client library version in the worker image | The `blpop` call can take a list of keys |
| 2 | On a throwaway Redis (the compose file's), push a job on the low key, then one on the fit key, and pop with the two-key call | The fit job comes out first, whatever the push order |
| 3 | With two consumers on the throwaway Redis | Neither consumer takes a low job while a fit job is waiting |
| 4 | On a non-production tier, submit a fit job and a patterns job with the new routing | Order of start as in steps 2 and 3; both finish; cancel of a queued patterns job works |
| 5 | Read `list_jobs` and the queue view | Queued jobs on both keys are listed, with the low key's jobs after the fit key's (section 6) |

If step 1 or 2 fails, the fallback is a dedicated tier for patterns (the owner's earlier
alternative), with no change to the rest of the design.

**Automatic enqueue.** Proposed: when the supervisor finishes a fit job with exit code 0,
it enqueues one patterns job on the low key with the same `curve_ids`, `trigger`
`after_fit` and `source_job_id` (Hypothesis: the supervisor can add jobs, since it holds
the Redis connection). The patterns script finds the experiments from the curve ids
through `curve_lookup` (Shown: the app's own queries join `curve_lookup` to project, study
and experiment). A job spanning several experiments gets one run per experiment.

## 4. The package that owns the patterns: `curveRpatterns`

The suite's packages are separate repositories under the `immunoplex` organisation,
installed from GitHub by tag (Shown: `worker.Dockerfile`, `build-worker.yml`). The pattern
logic becomes one more: **`curveRpatterns`** (proposed name). It owns the cards, the
detectors, the thresholds, the finding map, the evidence record, the documentation and the
tools that generate it, and (decision G, section 9) the two QC guides, the reference list
and the website. The I-SPI app renders; it does not hold the logic. The app and the worker
install the same tag, so the rules cannot drift.

**Repository layout** (the same as curveRbayes and curveRweights, Shown):

| Path | Content |
|---|---|
| `DESCRIPTION` | "Part of the curveR ecosystem"; Imports `curveRcore (>= 0.15.0)` (the table contract and the schema version, section 5), `jsonlite`, `yaml`, `DBI`; Suggests `testthat`, `knitr`, `rmarkdown`; `Remotes: immunoplex/curveRcore` |
| `NAMESPACE`, `R/`, `man/` | exported functions |
| `inst/cards/` | the 19 card YAML files and `finding_map.yaml` |
| `inst/help/patterns/` | the generated help topics (`patterns.<id>`, `patterns.index`), as shipped files |
| `inst/help/literature/` | the literature notes that the cards cite (open question 18) |
| `R/fetch.R` (or `inst/sql/`) | the fetch queries of the 15 tables |
| `R/report.R`, `R/engine.R`, `R/thresholds.R`, `R/fingerprint.R` | report helpers and findings; detectors and evaluation; thresholds and versions; the input fingerprint |
| `R/cards_docs.R` | the documentation generator (the equivalent of `tools/cards_docs.R`), exported so the package and the app tests can call it |
| `tests/testthat/` | the engine, report and card tests moved unchanged, plus the documentation drift test |
| `vignettes/` | the pattern reference (generated from the cards), how a run is evaluated, the evidence labels, how to add or revise a detector |
| `guides/` (excluded from the installed package by `.Rbuildignore`) | the two Quarto projects (upper and lower guide), `references.bib`, the citation style file, shared fragments, the generated card fragments, the Word reference template, `frozen/` (the two current Word files), and the check tools (section 9) |
| `.github/workflows/site.yaml` | builds the pkgdown site and the guides and deploys to GitHub Pages (section 9) |
| `NEWS.md`, `README.md`, `AI_USE.md`, `LICENSE` | as the sibling packages |
| `_pkgdown.yml`, `pkgdown/`, `docs/`, `.github/workflows/pkgdown.yaml` | the pkgdown site, built as curveRweights does; every exported or documented object is listed in the reference index (the curveRcore pkgdown check failed once on a missing entry, `POSTERIOR_NOISE_MAX`) |
| `release_curveRpatterns.sh`, `tag_curveRpatterns_vX.Y.Z.sh` | the release scripts: the first bumps the version and `NEWS.md`; the second checks the merged commit on `main`, tags, pushes the tag and creates the GitHub release from `NEWS.md`, never moving a tag (the pattern of `release_curveRbayes.sh` and `tag_curveRbayes_v0.9.2.sh`) |

**What moves** (the code is moved unchanged after v1.12.2, with its tests):

| Item | From | To |
|---|---|---|
| Report helpers, findings, notice, layers, LLM export, card text rendering (`.fd_card_md`) | `src/fit_diagnostics_report.R` | `R/report.R` |
| Detectors, contexts, evaluation, `pattern_cards()` | `src/pattern_engine.R` | `R/engine.R` |
| `PATTERN_THRESH`, `FD_THRESH`, `FD_WEAK_THRESH`, `PATTERN_RULE_VERSION` (now `cards-1.0`), `FD_REPORT_VERSION` (now `fit-diagnostics-report/3.0`) | the two files | `R/thresholds.R` |
| Cards and finding map | `src/help/patterns/` | `inst/cards/` |
| Documentation generator and its drift test | `tools/cards_docs.R`, `src/test-cards-docs.R` | `R/cards_docs.R`, `tests/testthat/test-cards_docs.R` |
| Generated help topics | `src/help/pattern_notes/` | `inst/help/patterns/` |
| Reference page | `docs/patterns.md` | generated by the package and published on its website (section 9) |
| The two QC guides (text parts, builders, checks) | the owner's `dev/curve_ends_guides/upper_guide_src` and `lower_guide_src` (not in the I-SPI repository) | `guides/` (section 9) |
| The guides' reference lists | `parts/08_sources.txt` of each guide | `guides/references.bib` (section 9) |
| Card tools of the round trip | the owner's `dev/curve_ends_guides/cards_tools` | retired once the guide pages include the card fields (section 9) |
| Fetch SQL for the 15 tables and the settings read | `calib_data_access.R`, `settings_cascade_access.R` (the parts used) | `R/fetch.R`, taking a DBI connection (the app passes its pool) |
| Input fingerprint | new | `R/fingerprint.R`, used by both sides |

**What the app keeps.** Only the rendering and the glue:

| Stays in the app | Why |
|---|---|
| `card_strip.R`, `diagnostics_overview.R`, `fit_diagnostics_module.R` (the Shiny modules) | Interface code |
| The rehydration of stored rows into a report-shaped list | Reads the app's database pool |
| The help registry hook: `HELP_CONTENT_DIRS` gains the directories returned by `curveRpatterns::patterns_help_dirs()` (the shipped topics and literature notes) | The app shows the topics; it does not hold them. Topic ids (`patterns.<id>`) are unchanged, so the links in the strip and the tab are unchanged. Whether the registry accepts directories outside `src/help` is a Hypothesis (it resolves relative names today); a small change to `help_utils.R` if not |
| A test that the installed package's topics load and link | Replaces the drift test: it checks that the 20 topics are found by the registry, that every topic title is non-empty, that every `see_also` and reference id resolves, and that the strip's "Help topic" link appears only for a topic that exists |

The drift test (a committed generated file equals a fresh run, every card has a topic,
titles equal the card titles, the finding map names existing cards) moves to the package.

**The evidence and literature record.** The cards already carry it (Shown): the evidence
label of each mechanism, the thresholds as Conventions, and a `references` list whose
entries name a source and, where one exists, a help note id (for example
`data.results.weak_standard.lit.brown_2012`). With the package as owner:
- the cards and the literature notes they cite are shipped together; a package test fails
  when a card cites a note id that the package does not ship (the I-SPI help would otherwise
  show a dead link);
- a new source is a new note in the package plus a card edit, and appears in the package's
  `NEWS.md` under the rule version it affects;
- the literature review itself (the synthesis files and the reading notes) stays
  where it is kept today; the guides' reference lists move into the package's reference database (section 9); the package holds what the app and the website show.

**Documentation: how it is produced and published (decided with decision G).** One
published copy, built by the package: the pattern reference is generated from the cards at
site build by `cards_docs()` and is a page of the package website, together with the guides
(section 9). It replaces `docs/patterns.md`. The I-SPI repository keeps no copy of it, only
a link in its README and the help index, so that there are no two files that can differ. The
help topics are the other output; they ship in `inst/help/patterns/` and the app loads them.

**How a card or threshold revision is released.**

| Step | Action |
|---|---|
| 1 | Edit the card, threshold or detector in the package; add tests for the new behaviour and the boundary cases |
| 2 | Regenerate the documentation and the guide fragments (`cards_docs()`); the drift test passes only when the generated files are committed |
| 3 | Bump `PATTERN_RULE_VERSION` (for example `cards-1.1`) and the package version; add the `NEWS.md` entry that names the sources and the guide pages that change |
| 4 | Release with the tag script; the website and the Word files of the guides rebuild |
| 5 | Pin the new tag in `worker.Dockerfile` and `build-worker.yml`, roll the workers, then run the backfill with `trigger = rule_change`; stored rows with the old rule version are "not current" until their experiment is re-run |
| 6 | Pin the same tag in the app `Dockerfile` and roll the app (no code change in the app unless the rendering changes) |

Each revision therefore costs a backfill, and the warning shows for experiments that have
not been re-run. Open question 17 covers the window between steps 5 and 6.

**Consequences for the guides.** The guides are now in the same package (section 9), so a
card revision and the guide text it affects are one pull request. Card fields that the
guide quotes are included in the guide pages, not retyped. A change that starts in the
guide text and touches a card field is made in the card (the include then carries it). A
change that starts in the package (a new threshold, a changed detector) appears in the guide
pages at the next build; the `NEWS.md` entry says which guide pages changed. Card ids stay
frozen; a new card still needs the owner's decision.

**Versioning and pins** (the same mechanism as the other packages):

| File | Change |
|---|---|
| `i-spi-compute/worker/worker.Dockerfile` | `ARG CURVERPATTERNS_REF=v0.1.0`, a line in the image label block, and the package added to the `remotes::install_github(...)` list with `upgrade='never', force=TRUE`, after curveRcore; `CURVERCORE_REF` moves to the new curveRcore tag |
| `i-spi-compute/.github/workflows/build-worker.yml` | `CURVERPATTERNS_REF` and the new `CURVERCORE_REF` in `env:` (with the comment style used there); `curveRpatterns` added to the loop that resolves refs to commit SHAs; the package-version image tag extended with `-patterns0.1.0` |
| `i-spi/Dockerfile` | The app image installs no curveR package today (Shown). It gains `ARG CURVERCORE_REF`, `ARG CURVERPATTERNS_REF` and `RUN R -e "options(timeout = 300); remotes::install_github(c('immunoplex/curveRcore@${CURVERCORE_REF}','immunoplex/curveRpatterns@${CURVERPATTERNS_REF}'), upgrade='never')"`, with the long timeout the worker uses because GitHub downloads have failed intermittently before (Shown: the worker has a diagnostic Dockerfile for that). curveRcore imports only `stats`, `tools` and `utils` (Shown), so the added weight is small |
| `i-spi/src/app.R` | `library(curveRpatterns)` replaces `source("fit_diagnostics_report.R")` and `source("pattern_engine.R")` |

Each stored run records the rule version, the report version, the package version and a
hash of the thresholds. A threshold edited without a version bump is still detected by the hash.

## 5. Stored results and the data contract

Both are stored from one worker pass, under one run id: the 19 pattern results and the fit
diagnostic findings that feed the report. Reasons (Supported): the patterns are derived
from the findings (`pattern_ctx` takes the unit's findings; the card map links each finding
to cards), so one pass shares the work and cannot produce two inconsistent halves; the app
needs no fetch for the strip, the tab or the overview; the exports can carry both.

### Tables

| Table | Grain | Columns (proposed) |
|---|---|---|
| `calib_diag_run` | one per evaluation of an experiment | `run_id`, `project_id`, `study_accession`, `experiment_accession`, `is_current`, `created_at`, `status` (ok, failed), `error`, `seconds`, `input_hash`, `fit_fingerprint`, `settings_fingerprint`, `rule_version`, `report_version`, `engine_version`, `thresholds_hash`, `available_json`, `strategy_json`, `n_units`, `n_curves`, `source_job_id`, `trigger`, `details_pruned` |
| `calib_diag_unit_curve` | one per curve in a fit unit | `run_id`, `unit`, `curve_id`, `plate`, `method`, `antigen`, `feature`, `source`, `group_id`, `job_id` |
| `calib_diag_pattern` | one per unit and pattern, plus one per fired curve | `run_id`, `unit`, `curve_id` (null for the unit row), `pattern`, `level`, `evidence_label`, `evidence_json`, `reason`, `needs_missing`, `assess` |
| `calib_diag_finding` | one per unit and finding (and `(experiment)`) | `run_id`, `unit`, `finding`, `severity`, `message`, `evidence`, `action`, `card`, `short_message` |

Notes:
- **Separate tables for patterns and findings (decided).** Pattern rows are unit by pattern
  with a curve level and JSON evidence. Finding rows are unit by finding with text and no
  curve level (Shown: `add()` in `.fd_unit` records `unit`, `finding`, `severity`,
  `message`, `evidence`, `action`). A `kind` column would leave about half the columns
  empty in every row. The shared `run_id` keeps them consistent.
- **No curve id on a finding.** Any plate ids are inside the `evidence` text. A curve-level
  finding would need a code change in `.fd_unit`, which this design does not require.
- **`card` and `short_message`** are stored from `finding_map.yaml` at run time, so the text
  shown is the text the worker's rule version produced.
- **Strategy** (`.fd_strategy`, a small experiment-level table) is kept as `strategy_json`
  on the run row (Convention), enough for layer 1.
- **Keys and indexes.** `run_id` primary key; a partial unique index on (project, study,
  experiment) where `is_current`; detail tables keyed by `run_id` plus the grain, with an
  index on `run_id`; `calib_diag_unit_curve.curve_id` as a foreign key to `curve_lookup`
  like the other `calib_*` tables (Hypothesis: delete behaviour to be chosen at build).
- **Replacement and retention (decided).** The worker writes a new run and its rows in one
  transaction, marks it current and clears `is_current` on the earlier run of that
  experiment. A failed run leaves the previous current run in place and records its error.
  The latest two runs keep their detail rows; the detail rows of older runs are deleted in
  the same transaction and their run row stays with `details_pruned = true`.
- **Size.** About 19 pattern rows per unit plus fired curve rows; an experiment of a few
  hundred plates stays in the low tens of thousands of rows (Hypothesis, not counted).

### The curveRcore data contract and schema version (decided)

The tables are part of the calib schema, defined in curveRcore like the others. Read in
curveRcore (Shown): the schema component is `calib_schema`, now **0.8.0**
(`calib_schema_version()` in `R/release_manifest.R`; the owner's "calib 8"); `R/calib_schema.sql`
is the canonical DDL and records its own version in `madi_results.schema_version`; a test
keeps it equal to `calib_schema_version()`; each table group has an R contract file with one
row per column (the weights tables in `R/weights_contract.R`, the control tables in
`R/point_estimates_contract.R`) with a validator and a test that keeps the DDL and the
contract in sync. The version history shows the rule: new tables gave a minor step (the
weights tables at 0.6.0, the control and calibrator tables at 0.7.0); added columns gave
0.7.1 and 0.8.0 (migration 017, twelve columns on `calib_samples`).

| Item | Proposal |
|---|---|
| Schema version | **0.9.0** (new tables, so a minor step, as 0.6.0 and 0.7.0), recorded in `calib_schema.sql` and `calib_schema_version()` |
| Package version | curveRcore **0.15.0** (new exported contract and validator; the version moves with the schema as 0.13.0 did with 0.8.0) |
| Contract file | `R/diag_contract.R`: one row per column (table, column, type, key, nullable, added_in, description), exported `diag_contract()` and `validate_diag_tables()` (names proposed), in the shape of `weights_contract()` |
| DDL | the four tables appended to `R/calib_schema.sql`, `IF NOT EXISTS`, idempotent; the `schema_version` row for 0.9.0 added last |
| Spec | `calib_diag_SPEC.md`, as `calib_weights_SPEC.md` (ownership, keys, decisions) |
| Docs and pkgdown | man pages for each exported object, and a "Diagnostics data contract" section in `_pkgdown.yml` listing `diag_contract` and `validate_diag_tables`. This is the lesson of `POSTERIOR_NOISE_MAX`: every exported or documented object is in `_pkgdown.yml` before the pull request, and the pkgdown check is run, or its CI result awaited, before the tag |
| Tests | `test-diag_contract.R`: the DDL and the contract agree; the validator accepts a well-formed frame and rejects a missing column, a wrong type and an unknown `level`; the release-manifest test follows `calib_schema_version()` |
| NEWS | the 0.15.0 entry names the four tables and schema 0.9.0 |

**How curveRcore stays free of the pattern logic.** It holds only the table definitions: no
detector, threshold, card or rule text, and no import of `curveRpatterns` (the dependency
runs one way, `curveRpatterns` imports `curveRcore`, as `curveRweights` does). The contract
checks structure and the stable vocabulary of two columns (`level`: detected, indicated,
not_detected, not_assessed; `severity`: info, warn, error). It does **not** list pattern ids
or finding ids: `pattern` and `finding` are free text validated by `curveRpatterns`
against its own cards, so a new card or finding id needs no curveRcore release (Convention).
`evidence_json` and `available_json` are opaque to curveRcore.

**Migration.** The next free number is **018** (the last is 017, Shown). It is the new DDL
block of `calib_schema.sql` plus the `schema_version` row for `calib_schema` 0.9.0, written
as the other migrations are (a header naming the required curveRcore, idempotent, run as
the table owner, listed in the migrations README). It is generated from, and checked
against, the contract: a test compares the migration's `CREATE TABLE` statements with the
ones in the pinned curveRcore's `calib_schema.sql` (how the compute repository reads that
file is open question 20). The grants (read to the app roles, write to the worker role) are
in the migration and checked against the role plan (section 11).

**Pins.** `i-spi-compute` pins the new curveRcore tag in `worker.Dockerfile` and
`build-worker.yml` (with the comment style of those files: what the version adds and that
migration 018 is applied when rolling an image with this pin); the app pins it in its
`Dockerfile` (section 4). curveRcore releases first (section 10).

### Staleness

`input_hash` combines three fingerprints, all computed by one function in the package
(`R/fingerprint.R`), so the app and the worker get the same value:

| Input | Fingerprint | What changes it |
|---|---|---|
| Stored fits and standards of the experiment | counts and the latest change stamp of the experiment's `calib_fit`, `calib_standards` and `calib_samples` rows (Hypothesis: these tables carry usable change stamps; otherwise a hash of the fit job ids per curve) | A refit. A mask save already starts a refit job, so it changes the fits |
| Current settings of the experiment (decided) | hash of the resolved settings rows | A settings change with no refit. Needed because the findings `settings-stale` and `setting-overridden` compare **current** settings with the fitted ones |
| Rules | rule version, report version, package version, thresholds hash | A card, threshold or detector change |

### What the app shows (decided)

| State | What the user sees |
|---|---|
| Current run (hash and rules equal) | The stored rows, with the provenance line "Computed <time> · rules cards-1.0 · report 3.0 · engine <version>" |
| Stale run (hash or rules differ) | A labelled warning, "Pattern results are not current: the fits or settings changed after <time>", with the pointer to the queue and the recompute button. **The old rows are hidden** |
| No run yet | A labelled warning, "Pattern results are not yet computed for this experiment", with the same pointer and button |
| Failed run | The recorded error in the warning, with the button |
| A patterns job queued or running for this experiment | The warning says so ("being computed"), taken from the queue view (section 6) |

**Rejected: live computing as a fallback.** It would keep every view working with no stored
rows, but it is the cost this design removes: a 44 s pass (after the engine fix, seconds
plus the fetch) in the process every user shares, repeated per session and per consumer. It
would also make the warning unnecessary and hide the queue.

**Consequence of the warning.** Until stored rows exist for an experiment (before the
backfill), the strip, the tab and the overview show only the warning. The backfill must
therefore run, for the experiments in active use, **before** the app release is relied on,
and the faster engine of v1.12.2 is still needed in the worker, because the backfill and
every later run use it.

## 6. Triggers, API and queue status

**Automatic:** after each fit job (section 3).

**Recompute button** (decided): a button *Recalculate pattern results* in the Fit
diagnostics tab and next to the card strip. It sends a request to the compute API, the same
way fit jobs are sent, and the worker enqueues and runs the patterns job.

| Item | Specification (proposed) |
|---|---|
| Client | `compute_api_client()` in the app: `POST <base>/jobs` with the header `X-API-Key`, base URL and key from the cluster registry (`ISPI_COMPUTE_URL`, `ISPI_COMPUTE_API_KEY`, suffixed per tier). Shown |
| Call | `api$submit_job(curve_ids = <the experiment's curve ids>, script_type = "patterns", params = list(trigger = "user", force = "true"))` |
| Why curve ids | The request model requires at least one curve id (Shown: `min_length=1`) and a job carries no study scope. The patterns script finds the experiment from the curve ids, as in section 3 |
| Params | `trigger` (`after_fit`, `user`, `rule_change`, `backfill`), `force` (rewrite even when `input_hash` is unchanged), `source_job_id` (optional); passed to the script as `--key value` flags, as the other params are (Shown) |
| Changes needed in the API | the request model accepts `script_type` `patterns`; the submit endpoint pushes it to the low key; validation of the new params (as the weights params are validated) |
| Changes needed in the client | `VALID_SCRIPTS` in `compute_api_client.R` currently lists four types and `submit_job` refuses others (Shown); add `patterns` |
| Response | the new job id, as for fit jobs |
| Who sees the button | Users who can run fits (proposed, as before). How the Compute fits panel is gated for those users was not read (Hypothesis); the button reuses that rule. The modules that host it need the API client, which today only the calculation and weights modules receive (Shown: `app.R`), so it is passed to them |
| Run guard | The worker skips a run when `input_hash` equals the current run's and `force` is false; the app disables the button while a patterns job for the experiment is queued or running |

**How the app learns that the job finished.**

| Case | Mechanism |
|---|---|
| Job started from the button (the app has the job id) | The same polling as a fit job: `get_job(job_id)` on a tiered interval (the calculation module's `poll_once` pattern); on `completed` the app re-reads the stored run and refreshes the strip, tab and overview. Shown for fit jobs; to be reused |
| Job enqueued automatically (no job id in any session) | While a warning is on screen, the app re-reads the small current-run row on a light timer (only when the output is visible, as the queue box does) and clears the warning when the run is current. The job also appears in the queue view |

**Existing status mechanism, and what must be added.** The app already has a **queue
view**: the box "This compute queue" in the Compute fits panel
(`std_curve_calc_module.R`: `fetch_queue_view`, `render_queue_block`, refreshed every 15 s
only while visible). It calls `list_jobs` for `running` and `queued`, so a patterns job
appears there automatically as long as the API lists it (Shown: `list_jobs` takes `status`
and `script_type`, no scope filter, newest first, default limit 50). What must be added:

| Gap | Change |
|---|---|
| The box names jobs by `approach_label`, which knows four types and prints the raw string otherwise | add "Patterns" (and the experiment, from the job's params, when the API returns them: Hypothesis) |
| The queued list is sorted by creation time, "the true wait order" | with two keys the true order is fit jobs first, then patterns jobs; sort by key, then by creation time |
| Completed jobs are not listed in the box (only running and queued) | the stored run's `created_at`, `status` and `error` are the record of completion; the warning and provenance line read them |
| The box is in the Compute fits panel, not in the tabs that show the warning | the warning says where to look ("Compute fits > This compute queue") and, if the owner prefers, a small queue summary is added beside the warning (for owner confirmation) |

## 7. Effects on the consumers and exports

| Consumer | Today | Proposed |
|---|---|---|
| Card strip | Fetch and build, one experiment cached per session | Reads one experiment's rows with one small query per table; the warning when no current run |
| Fit diagnostics tab | The Build button runs the full pass | Notice and layers 1 and 2 from stored rows at once; the Build button fetches live detail for layer 3 only |
| Compare overview | Full pass per experiment | Reads the rows; no fetch |
| Notification after a fit job | Built in the app process from a full pass | Built from the stored run once the patterns job finishes; the app polls the run (section 6) |
| RData, JSON and Excel bundles (decided) | no pattern tables | The four stored tables are added as additive frames (`calib_diag_run`, `calib_diag_unit_curve`, `calib_diag_pattern`, `calib_diag_finding`) in the results group of `CALIB_TABLE_ORDER`, with an entry in the data dictionary and the schema help notes. The bundle format number stays 3. Each table is a row of the bundle manifest (table, label, number of rows, description), as the other tables are. The existing readers must ignore unknown frames: tested (section 8) |
| LLM export | live | Layers 1 and 2, cards, evidence from stored rows; layer 3 live on click |

No detector, threshold or card text changes in this design.

## 8. Tests and verification

| Check | How | Pass condition |
|---|---|---|
| Identity of stored and live results | For one experiment of project 17, one of project 50 and one ELISA experiment (if the owner names one), run the live pass and the worker pass on the same state. Compare pattern rows (unit, curve, pattern, level, evidence JSON, reason, missing data), finding rows, the notice text and `ov_long` | Identical (tolerance 0); only timestamps differ |
| Rehydration | Unit test: the report-shaped list rebuilt from stored rows gives the same notice, layers 1 and 2 and strip view as the live list | Identical |
| States of the warning | Unit tests for current, stale, none, failed and queued runs: text, the pointer and the button state | As in the table of section 5 |
| Drift | The app's pinned `CURVERPATTERNS_REF` equals the worker image's; a run's rule version, report version and thresholds hash equal the installed package's | Fails on any mismatch |
| Staleness | Change a mask, a setting and a threshold in turn on a copy | Each changes `input_hash`; an untouched experiment does not |
| Queue priority | The five steps of section 3 | As stated there |
| Worker isolation and load | On a non-production tier, submit patterns jobs for the experiments of project 17 while a fit batch runs | Fit times and start order unchanged within noise; pattern jobs start after the queued fits |
| Request path | Button to API to worker to stored run to refreshed strip, on a non-production tier | The strip leaves the warning state without a page reload |
| App effect | Time the strip, tab and overview with a current run | Under 2 s (a target, Hypothesis) |
| Existing readers of the bundles (decided) | Read a bundle with the four new frames with the current JSON, RData and Excel readers and the documented import paths (the settings export/import, the R and Python readers the owner names) | No error; the unknown frames are ignored; the manifest lists them |
| Fingerprint (build checklist) | The app-side fingerprint query returns the same value as the worker function on the same experiment, and its time is a small fraction of the fetch | Equal; time recorded. If the cost is not small, compare the run's `created_at` with the latest fit change stamp instead |
| Contract and schema | curveRcore tests: the DDL and `diag_contract()` agree; the validator rejects bad frames; the migration's `CREATE TABLE` statements equal those of the pinned curveRcore | Pass; no pattern id or rule text appears in curveRcore |
| Roles (build checklist) | With the app role: read the four tables, fail to write; with the worker role: write | As stated; checked against the role plan |
| Package documentation | The drift test of the generator (in the package); in the app, a test that the installed package's topics load, titles are non-empty, ids resolve and the strip's link appears only when the topic exists | Pass |
| Guides and references (section 9) | The fidelity check, the citation and reference two-way test, the link check, the style rules, and that every "Section N.M" in a card exists in the guides | As stated in section 9 |

## 9. The guides and the website in the package

**Decision (owner).** Both QC guides, the upper curve guide (P1 to P9) and the lower curve
guide (L1 to L10), live in `curveRpatterns`, and the package's GitHub Pages website
(pkgdown) is the home of their content: a clear structure with a table of contents, and a
reference section in which every reference is a working link, cited in the text and listed,
and listed only if cited. The package therefore holds the cards, the detectors, the
thresholds, the finding map, the generator, the guides' content, the reference list and the
website.

### 9.1 What exists today (Shown, read in the owner's `dev/curve_ends_guides` folder)

The folder is `C:\Users\d78039e\Documents\R-git\i-spi-refactor\dev\curve_ends_guides`. It is
not in the I-SPI repository (Shown: the repository's top level has no `dev` folder), so the
guides' sources are not under version control today.

| Item | Upper guide | Lower guide |
|---|---|---|
| Source parts | `upper_guide_src/parts/*.txt` (8 files: front, workflow, patterns, experiments and downstream, data examples, checklist, sources, appendices) | `lower_guide_src/parts/*.txt` (11 files, with the workflow and the estimates split in two parts each) |
| Builder | `upper_guide_src/build_upper_guide.R`, a copy of `lower_guide_src/build_lower_guide.R`; both write Word XML directly on the styles of the first upper guide (same styles, header, footer, table shading) | `lower_guide_src/build_lower_guide.R` |
| Checks | `validate.R` (the file parses, no stray markup, table grids and widths, section references resolve), `cite_audit.py` (matches author-year strings in the text with the list by pattern), `dump_text.R`, `make_matrix.py` | `validate.R`, `cite_audit.py`, `make_audit.py`, `dump_text.R`; `make_sources.R` regenerates the sources part from the reading notes in `lower_end_lit/` (verbatim citation lines); about ten `patch_*.py` one-off edit scripts |
| Change records | `CHANGELOG_revision.md` (a table of corrections: location, original wording, problem, new wording, source checked), `PROGRESS_LOG.md` | `CHANGELOG_v4.md`, `README.md` |
| Current deliverable | `I-SPI_upper_curve_QC_guide_revised_v6.docx` (73 KB; earlier versions kept alongside) | `I-SPI_lower_curve_QC_guide_updated_v7.docx` (94 KB) |

Markup of the parts (Shown, from the builder's header): one construct per line. `#`, `##`,
`###` headings; a plain line is a paragraph; `- ` a bullet; `!pagebreak`; `!table <widths>
<kind>` with kind `plain` (header row), `map` (header row, first column shaded) or `card`
(no header, first column shaded and bold), rows as `| cell | cell |`, ` ;; ` between
paragraphs inside a cell and `- ` for a bullet inside a cell, `!end`; `!meta` lines
(audience, version, basis) in the front part; inline `**bold**` and `*italic*`. Headings
become Word heading styles; that every first-level section starts on a new page is done by
the builder (Hypothesis: the mechanism, a page-break-before flag on first-level headings,
was seen in the code but not traced).

Structure of both guides (Shown, from the headings):

| Part | Content |
|---|---|
| Sections 1 to 3 | About the guide (how to use it, how much each statement is backed: the evidence labels Shown, Supported, Hypothesis, Convention; what it covers); Key terms (the glossary); what can happen at the top (bottom) of a curve |
| Section 4 | The quality-control workflow in eight numbered steps (in the lower guide, steps 5 to 8 follow Section 5) |
| Section 5 | From pattern to mechanism to response: 5.1 the summary map table; 5.2 one card table per pattern |
| Sections 6 and 7 | Separating mechanisms with extra experiments; reading and reporting values at and above the top (below the LLOQ) |
| Sections 8 to 10 | What the I-SPI data show (numbered subsections); worked examples; a one-page checklist |
| Section 11 | Sources in three lists: read in full; obtained in part (lower guide: sought and not obtained, or in part); evidence from I-SPI (which is not literature) |
| Appendices A to D | A, status of the features (statuses begin "Available" or "Unavailable, under evaluation"); B, settings that affect the end of the curve; C, how the evidence was produced; D, known issues and limits of the evidence |
| Tables | 37 in the upper guide and 44 in the lower (counted as `!table` blocks); label columns carry the evidence labels in the Section 4 and Section 5 tables |

References today (Shown, counted by search in the sources part, so approximate): the upper
list has about 26 entry lines, of which 18 contain "doi:" and 2 a web address; the lower
list has about 70 entry lines, of which 39 contain "doi:", 5 a web address and 4 a PubMed
identifier. The entries are plain text lines of the form "authors. title. journal
year;volume:pages. doi:..."; in the text they are cited as author and year ("Brown 2012",
"McAlister 2021, 2023"), often inside the label parentheses ("shown; Brown 2012"). Many
entries therefore have no link (guidelines, theses, books).

### 9.2 Source format and website structure (proposed, not yet decided)

| Option | Strengths | Weaknesses | Verdict |
|---|---|---|---|
| **Quarto books** (`guides/upper`, `guides/lower`), shared bibliography and shared fragments, rendered to HTML (multi-page, sidebar table of contents, search) and Word | Native numbered sections and cross-references, citations from a bibliography, includes for the card fields, one source for HTML and Word, a reference Word template for styles and the page break before each first-level heading | A new tool for the project; Quarto is not installed on this machine (Shown) and its use in the package CI is untested (Hypothesis); how it sits beside pkgdown needs a prototype | **Recommended** |
| R Markdown or Quarto articles inside pkgdown (`vignettes/articles`) | One tool chain, already used by the suite; pkgdown 2.2.0 is installed (Shown) | Cross-references, numbered sections and a clean Word export are weaker; one article per section makes a long navbar (Hypothesis, not tried) | Fallback |
| Keep the current markup and its builders, add an HTML builder | No conversion of text | Two hand-made builders to maintain, no bibliography handling, markup no one else knows | No |

Proposed layout in the package: a `guides/` folder (excluded from the installed package by
`.Rbuildignore`) holding the two Quarto projects, `references.bib`, a citation style file,
shared fragments (`_shared/`), the generated card fragments (`_generated/`, written by
`cards_docs()`), the Word reference template, and `frozen/` with the two current Word files.

**Website** (one site: the package's pkgdown site, with the Quarto output placed under it
by the same workflow):

| Page | Content |
|---|---|
| Home | What the package is, how to read the guides, current versions of the package, the rules and the report format |
| Upper curve QC guide | A multi-page book: one page per section 1 to 11 and per appendix, sidebar table of contents, search, previous and next links |
| Lower curve QC guide | The same |
| Key terms | One page. The two guides each keep their Section 2; the terms come from one shared source with a scope tag (upper, lower, both) so a term that both guides define is written once (open question 27) |
| Pattern pages | 19 pages, P1 to P9 under the upper guide and L1 to L10 under the lower, generated from the cards; Section 5.2 of each guide includes the same fragments |
| References | One page, the union of the two guides' references, each with its link, the guides that cite it, and the reading level (read in full, obtained in part); entries without a link are listed with the citation only and marked |
| Evidence from I-SPI | The third source list of each guide (surveys of the I-SPI data), which is evidence, not literature |
| Change log | The package `NEWS.md` with the guide changes, without dates (versions replace dates) |
| Downloads | The two Word files, and the PDF if the owner wants it (question 23) |
| Reference (functions) and Articles | The usual pkgdown pages for the package |

### 9.3 Conversion and the fidelity check

The two Word files stay **frozen deliverables** (`guides/frozen/`) until the conversion is
verified and the owner signs it off. The first website is built from the converted source;
the Word downloads switch to the generated files only after the check below passes.

Conversion: a one-off script converts each part file to Quarto markdown (the markup has about
a dozen constructs, so the script is small). Open technical points, to be settled in a
prototype (Hypothesis): tables whose cells hold several paragraphs and bullets (the ` ;; `
cells) need Quarto list-tables or grid tables; column widths and the first-column shading of
the `map` and `card` kinds need a style or filter in the HTML and the Word template; and a
citation such as "shown; Brown 2012" must come out exactly as written, which an
author-year style does not do by default ("Brown et al. 2012"). A filter that prints a
per-entry short form (a field in the bibliography) is the likely answer.

**Fidelity check** (proposed; a script `guides/tools/fidelity.R`, run in CI against `guides/frozen/`):

| Compared | How | Pass condition |
|---|---|---|
| Headings | Extract level and text, in order, from the frozen Word file and from the rendered Word file (`officer::docx_summary`, which is installed, Shown; the existing `dump_text.R` does the same for the frozen files) | Identical, including the numbers |
| Tables | Same count; per table the number of rows and columns; every cell's text after normalising white space and quotation marks; the shading flag of the first column | Every cell identical |
| Paragraphs | The sequence of body paragraphs and bullets after normalising | Identical, except entries in `fidelity_exceptions.yml`, each with a reason (an intended edit such as the P4 sentence) |
| Evidence labels | Per section, the count and position of each of Shown, Supported, Hypothesis and Convention, including the parenthesised forms | Identical |
| Citations | Every "Surname Year" string in the text | Identical |
| Numbers and cross-references | The multiset of numeric tokens per section; every "Section N.M" reference, and that its target heading exists | Identical |
| First-level sections on new pages | `pageBreakBefore` on each first-level heading of the rendered Word file | All present |

What this **cannot** compare (stated in the check's report): visual layout (fonts, spacing,
header and footer, colours), page numbers and where pages end, column widths as drawn,
automatic fields such as a table of contents, the numbering shown by list styles, and any
figure (the guides appear to hold none: Hypothesis, the builder emits text and tables only).
The owner reads the rendered Word and HTML pages once, side by side with the frozen files,
before sign-off.

### 9.4 References

One reference database in the package, `guides/references.bib` (open question 22), with a
key per entry (surname and year, with a letter when two coincide), the usual fields
(authors, title, journal, year, volume, pages), `doi`, `url` and `pmid` where the source
line has them, a field for the reading level (full, part, not obtained: the three lists of
Section 11) and a field for the note that follows some entries in the guides ("what
accompanied the paper and was not read").

| Rule | Mechanism |
|---|---|
| **No reference is invented.** The migration copies the two lists | A script parses each source line into fields; every parsed entry is compared with its original line by hand; a missing DOI, page or year stays missing |
| Every citation in the text resolves; every listed reference is cited | Citations are keys in the text. Each guide's Section 11 list is generated from the keys it cites, so it holds exactly those. A test fails when a key in the text has no entry, and when an entry in the database is cited by neither guide nor any card (the standing rule, both directions) |
| Cards cite the same database | The `references` lists of the cards (text and an optional help note id) become keys; the same two-way test covers them (Hypothesis: the card references correspond to entries of the guides' lists; to be checked in the migration) |
| Live links | DOI becomes `https://doi.org/<doi>`; a PubMed identifier becomes its PubMed address; a stored web address is used as is |
| Links verified | A link-check job requests each link. A 404 or 410 or a name that does not resolve fails; 403 and 429 (publishers that refuse automated requests) are reported as "not verified", not as failures. It runs on a schedule and on each release tag, not on every pull request, because external sites are unreliable (Convention) |
| No resolvable link | The entry is listed with its citation only, marked "no online source", and counted in the check's report. Nothing is guessed. Whether a link found later is added is the owner's decision per entry |

### 9.5 Cards and guides: one source

With the cards and the guides in one repository, a card field that the guide quotes is
**included**, not retyped. Section 5.2 of each guide (one `card` table per pattern) and
the rows of the summary map in Section 5.1 that correspond to card fields are generated
into `guides/_generated/` by `cards_docs()` from `inst/cards/` and included by the guide
source. A card revision therefore changes the guide page at the next build, and the Word
file at the next release, with no edit of the guide text.

Where the guide has text that is not a card field, it stays guide text and a drift test
checks it where it quotes a card:
- **P4.** The earlier round trip found 18 of 19 card tables identical to the guides. P4's
  "What I-SPI shows" row has one sentence in the upper guide that the card lacks ("The
  cut-offs (5 and 10, and a headroom of 10) are a Convention; Sections 8.2 and 8.4 give the
  figures found at them"). It is added to the P4 card in the first package release (owner
  instruction), and the guide's row becomes the include.
- Every "Section N.M" that a card names is checked to exist as a heading of the guide
  (the card text is also shown in the app, so it keeps literal section numbers rather than
  cross-reference codes).
- The round-trip tools in the owner's folder (`cards_from_guides.py`,
  `cards_to_guide_rows.py`, `roundtrip_check.py`) are retired once the include is in place;
  until then they are pointed at the package.

### 9.6 Audience and style rules for the website

| Rule | Mechanical test in CI | Otherwise |
|---|---|---|
| Audience: bench analysts, downstream analysts, immunologists; statistics at one semester of graduate level | none | Owner review |
| Formal Lancet-style English, no jargon | A list of banned words and phrases in `tests/style_banned.txt` | Owner review for the rest |
| Abbreviations written out at first use in each section | A script lists every abbreviation (two to six capitals) whose first use in a section is not preceded by its expansion in that section; a human reads the list | Review of the list |
| LOD and LOQ explained once in the text and in the Key terms | A marker on the one defining sentence; the test requires exactly one marker per term in the body and one entry in Key terms | None |
| Sections start on a new page in the Word and print output | The fidelity check's page-break test | None |
| Only "project 17" and "project 50" are named | A search for `project` followed by a number other than 17 or 50, and for the study, antigen and project names in a list kept by the owner (not printed in the repository's documentation) | Owner review |
| No dates of analyses | A search for month names with years, ISO dates, and a `date:` key in the Quarto files; the change log uses versions | Owner review. Publication years in references are allowed |
| No statements about assays other than bead arrays and ELISA | A search for a list of other platform names | Owner review |
| No statements about how results are stored in the database | A search for table names, schema names and "stored in" near "database" | Owner review; the appendix on output columns names columns of the output, not of storage, and is reviewed once |
| Appendix A statuses start with "Available" or "Unavailable, under evaluation" | A check of that table's second column | None |
| Every reference is cited and listed | Section 9.4 | None |

### 9.7 Release, hosting and versions

- **Build and hosting.** One GitHub Actions workflow in the package builds the pkgdown site
  and the Quarto books and deploys to GitHub Pages, as the sibling packages do for pkgdown
  (Shown: curveRweights' workflow runs on pushes to `main` and deploys the `docs` folder to
  the `gh-pages` branch, with the site at `https://immunoplex.github.io/<package>/`).
  Proposed: build on every push to `main` (a development copy under `dev/`) and on each
  version tag (the release copy at the site root). Whether archives of older tags are kept
  under their own paths is not decided (Hypothesis: possible with a per-tag folder).
- **Who can read the site.** GitHub Pages for a private repository depends on the
  organisation's plan (Hypothesis, not checked); whether the guides are public is the
  owner's decision (question 26).
- **Link from the app.** The help topics (`patterns.<id>`) shipped with the package gain a
  "Read this in the guide" link to the matching guide page. The topics themselves are
  shipped files, so the existing "Help topic" links work offline; only the guide link needs
  the internet. The base address is a setting of the app so that an installation without
  internet access can hide it (Hypothesis: a small setting to add).
- **Versions.** A guide edit is a package release (a patch for corrections of wording, a
  minor for new content). The page footer, the Word title page and the Home page show the
  package version, the rule version (`cards-1.0`) and the report version
  (`fit-diagnostics-report/3.0`). The earlier numbers (upper guide v6, lower guide v7) are
  recorded in the change log as the first edition. Whether the guides keep their own
  numbering is question 24.

### 9.8 Split of the release, effort and what the owner decides

| Option | Content | Verdict |
|---|---|---|
| All in `v0.1.0` | Engine, cards, contract users, fetch, fingerprint, guides, references, website | Not recommended: the worker and the app wait for the conversion and its review |
| **`v0.1.0` and `v0.2.0`** | `v0.1.0`: engine, cards (with the P4 sentence), thresholds, fetch, fingerprint, generator and help topics, pkgdown site for the functions. `v0.2.0`: guides, references, glossary, pattern pages, website, Word generation, fidelity and link checks | **Recommended.** The guides are a separate workstream from the worker; the stored-results path needs only `v0.1.0` |

Relative effort (not estimated in days; Hypothesis): converter, small; reference migration
with the by-hand comparison of about 100 lines, medium; the Word template (styles, shading,
numbering, page breaks), medium to large; website structure and the shared fragments,
medium; fidelity tool, medium; CI for Quarto, pkgdown, deployment and link checks, medium;
the owner's read of the converted guides, the largest single item.

| Risk | Handling |
|---|---|
| Conversion changes wording, a table cell, a label or a citation | The fidelity check; frozen Word files stay the deliverable until it passes; exceptions listed with reasons |
| Tables with multi-paragraph cells render badly in Word or HTML | Prototype on the two largest tables before converting everything |
| Citation text differs from the guides' short form | Per-entry short form field and a filter; the check compares every citation string |
| Link rot and sites that block automated checks | Scheduled check; 403 and 429 reported separately; entries without a link flagged, never guessed |
| Quarto in CI and next to pkgdown is untested | Prototype with one chapter before the full conversion |
| Size | Text is about 286 KB across both guides and the Word files are 73 and 94 KB (Shown); the site is small |
| Two review burdens at once (worker and guides) | The split release |

## 10. Rollout in small releases

curveRcore releases first (decision 11). The backfill finishes before the app release is
relied on (decision 5). The guides and the website are a separate workstream (section 9).

| Step | Repository | Content | Tag and release |
|---|---|---|---|
| 0 | I-SPI | Engine speed-up | v1.12.2 |
| 1 | **curveRcore** | The four tables in the data contract (`R/diag_contract.R`, `diag_contract()`, `validate_diag_tables()`), the DDL in `R/calib_schema.sql`, `calib_schema_version()` 0.9.0, `calib_diag_SPEC.md`, man pages, the `_pkgdown.yml` section, tests, `NEWS.md`. The pkgdown check is run, or its CI result awaited, before the tag | 0.15.0, by its release script, run by the owner |
| 2 | **curveRpatterns** (new) | Repository created with the suite's layout; engine, report helpers, fetch SQL, cards (with the P4 sentence), thresholds, generator, help topics and tests moved; fingerprint function; a pkgdown site for the functions; release scripts. Imports curveRcore 0.15.0 | `v0.1.0` by `tag_curveRpatterns_v0.1.0.sh`, run by the owner after the merge |
| 3 | `i-spi-compute` | Migration 018 (applied by the owner with `psql` before the image rolls); the `patterns` script type and worker script; second queue key and routing; automatic enqueue; API model and validation; pins of the new curveRcore and curveRpatterns tags in `worker.Dockerfile` and `build-worker.yml` | next minor, tagged by the owner |
| 4 | k8s-madi | Worker image bumps on the four tiers (committed locally, pushed by the owner); worker pods checked | |
| 5 | backfill | Patterns jobs with `trigger = backfill` for existing experiments on the low key, project 17 and 50 first, and the experiments in active use | none |
| 6 | I-SPI | `library(curveRpatterns)` in place of the sourced files; the `Dockerfile` pins of both packages; rehydration of stored rows; the warning states, the recompute button and the API client passed to the hosting modules; the queue box changes (section 6); the post-job notification read from the stored run; the help hook for the package topics; the bundle frames, data dictionary and schema help notes | next minor, tagged by the owner |
| 7 | k8s-madi | I-SPI image bump | pushed by the owner |
| 8 | **curveRpatterns** | `v0.2.0`: the guides, the reference database, the website, the Word generation, the fidelity, citation, link and style checks (section 9). Can start after step 2 and does not block steps 3 to 7. A later I-SPI minor adds the "Read this in the guide" link | `v0.2.0` |

Repositories touched: curveRcore, curveRpatterns (new), i-spi-compute, I-SPI, k8s-madi. The
guides move out of the owner's `dev` folder into curveRpatterns at step 8; curveRbayes and
curveRfreq are not touched. Each step is its own pull request and tag, merged and tagged by
the owner, with the changelog or NEWS header written for the release before the merge. The
installed pins must agree: a run records the package version, and the app and the worker
use the same curveRpatterns tag (section 8, drift test).

## 11. Build checklist

Items that are checks, not decisions:

| Item | Check |
|---|---|
| App-side fingerprint | The app's query returns the same value as the worker's function and costs a small fraction of the fetch. If not, compare the run's `created_at` with the latest fit change stamp |
| Roles | The worker role writes the four tables; the app roles read only. Granted in migration 018 and checked against the role plan |
| Deploy order | Covered by the warning states (section 5) and the order of section 10; verified by deploying to a non-production tier in that order |
| Queue priority | The five checks of section 3 before any build |
| curveRcore release | `_pkgdown.yml` lists `diag_contract` and `validate_diag_tables`; the contract test passes; the manifest test follows `calib_schema_version()`; `NEWS.md` names the four tables and schema 0.9.0 |
| Migration against the contract | The `CREATE TABLE` statements of migration 018 equal those of the pinned curveRcore's `calib_schema.sql` (question 20) |
| Worker image | `yaml`, `jsonlite`, `DBI` and the packages the engine needs are present; the image labels carry the three pins |
| App registry hook | The help registry accepts the package's directories; if not, change `help_utils.R` |
| Data dictionary | The four tables are in `CALIB_TABLE_ORDER` (results group), the data dictionary and the schema help notes, so the bundle manifest describes them |
| Existing readers | A bundle with the four new frames opens in the current readers (section 8) |

## 12. Risks and open questions

Decisions 1 to 9, 11 and G are in the table at the top. The open questions are 14 to 27.
Questions 14 to 16 were open before; 17 to 27 are raised by decisions 6, 11 and G. Every
proposal below is **proposed, not yet decided**.

| Risk | Handling |
|---|---|
| A rule revision leaves rows not current until the backfill finishes, and the warning shows meanwhile | The order of section 4 (workers, backfill, app); question 17 for the window |
| The app is released before the backfill | Section 10 order; the warning states are the safety net, not the plan |
| Three repositories must release in order (curveRcore, curveRpatterns, then compute and the app) | Section 10; each pin is checked by the drift test |
| A change to a contract column needs a curveRcore release | Only structure is in curveRcore; pattern ids and rule text are not, so a new card needs none |
| Missing `_pkgdown.yml` entries fail the site build | The lesson of `POSTERIOR_NOISE_MAX`: entries are added with the code and the check is run before the tag |
| The two-key queue behaves differently from the documentation | The five checks of section 3; the dedicated tier as the fallback |
| The guides' conversion changes the text | Section 9: fidelity check, frozen Word files, sign-off |
| Link rot in the reference list | Section 9: scheduled check; entries without a link are flagged, never guessed |
| Quarto and its use in CI are untested here | A one-chapter prototype before the conversion |

| # | Question | Proposal (not yet decided) |
|---|---|---|
| 14 | Who may press the recompute button | Users who can run fits; check the existing gating (section 6) |
| 15 | Queue summary beside the warning, or only a pointer to the Compute fits panel | A small summary beside the warning. **Ask the owner** |
| 16 | Package name | `curveRpatterns`. **Ask the owner** |
| 17 | Rule-version mismatch while the worker and the app are on different versions (during step 5 to 6 of a revision) | Roll the workers first and backfill, then the app. A run newer than the app's package is shown with an information line (card ids are frozen, so the rows are readable); a run older than the app's package is "not current" and hidden |
| 18 | Which literature help notes move into the package | Only the notes that the cards cite, with their ids unchanged; the other literature notes stay in the app and move later if wanted |
| 19 | The app image gains curveRcore and curveRpatterns | Accept: curveRcore imports only `stats`, `tools` and `utils`, both are pinned, and the install uses the long timeout |
| 20 | How the compute repository reads the pinned curveRcore schema file for the migration check (the file is in `R/`, which an installed package does not carry) | CI checks out curveRcore at the pinned tag; the alternative is shipping the SQL in `inst/sql/` in 0.15.0 |
| 21 | Quarto or R Markdown for the guides | Quarto books; prototype one chapter first; R Markdown articles inside pkgdown as the fallback |
| 22 | BibTeX or CSL-JSON for the reference database | BibTeX: hand-editable, native in Quarto; custom fields for the reading level and the note |
| 23 | Offer Word downloads of the guides | Yes, after the fidelity sign-off, generated from the same source and attached to the site's Downloads page and to the release; PDF only if asked |
| 24 | Guides keep their own numbering (v6, v7) or take the package version | The package version, with v6 and v7 recorded in the change log as the first edition |
| 25 | One release or two | Two: `v0.1.0` (engine) and `v0.2.0` (guides and site) |
| 26 | Is the site public, and is GitHub Pages available for the repository | Decide public or private before building; check the organisation's plan |
| 27 | One shared Key terms source with a scope tag per guide, or separate lists | One shared source; each guide keeps its own Section 2, a term both define is written once |

## 13. What could not be verified

| Item | Why |
|---|---|
| Timings on any experiment other than the one measured; the cost of the post-job pass in the app | One experiment was profiled (read-only, in the app pod); the post-job code path was read, not timed |
| Speed after the v1.12.2 engine change | Separate work, not available |
| Multi-key `BLPOP` in the supervisor's client, worker count per tier, cancel and status counts with two keys | Documented Redis behaviour only; the five checks in section 3 settle it before build |
| That the supervisor can enqueue a follow-up job after a fit job | Not read in full |
| That the worker image has `yaml` and what else the package needs | Transitive packages were not checked |
| That the stored-fit tables carry change stamps usable as a fingerprint; the delete behaviour of the unit-curve foreign key | Not inspected |
| Whether the API returns a job's `params` in its listing; how the Compute fits panel is gated by role | `list_jobs`, the status model and the gating were not read in full |
| That the help registry accepts directories outside `src/help` | It resolves relative names today; not tried |
| That the curveRcore contract pattern extends cleanly to these tables | Read the weights and control tables' contract files and the 0.6.0, 0.7.0 and 0.13.0 changes, not built |
| How the compute repository reads the pinned schema file | The file is in `R/` (question 20) |
| Quarto in CI and next to pkgdown; Quarto list-tables and grid tables in Word; a per-entry citation short form; Word styles for shaded columns and page breaks | Quarto is not installed on this machine; none of it was tried |
| The page-break mechanism of the builders | Seen in the code, not traced |
| Reference counts (about 26 and 70 entry lines; 18 and 39 with "doi:") | Counted by search, including a few lines of introduction; not checked entry by entry |
| That the card `references` correspond to entries of the guides' lists; that the guides hold no figures | Not compared; the builder emits text and tables only |
| That GitHub Pages is available for a private repository of the organisation | Plan not checked |
| Row counts and storage size of a run; behaviour on ELISA and other platforms | Not counted; not run |
