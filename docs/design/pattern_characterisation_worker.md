# Pattern characterisation in the compute worker — design note

Status: proposal. The owner has decided five points (the table below); the rest is
marked "proposed, not yet decided". Nothing in this note is built. It assumes the engine
speed-up of v1.12.2 (a separate change) and says why the worker still needs it.
Related: `docs/design/fit_diagnostics.md` (sections 8 to 12).

Evidence labels used for claims that need one: **Shown** (measured, or read in the code in
this work), **Supported** (follows from documented behaviour, not tested here),
**Hypothesis** (not checked), **Convention** (a choice, not a finding). Section 11 lists
what could not be verified.

## Decisions made

| # | Decision | Choice | Consequence |
|---|---|---|---|
| 1 | Findings and patterns | Both are stored from the same worker pass, under one run, in **separate tables** | The strip, the Fit diagnostics tab and the overview need no fetch of the 15 tables for layers 1 and 2; the two halves cannot disagree |
| 2 | Where the shared engine lives | A **new package repository in the curveR suite**, proposed name `curveRpatterns`, built, versioned, pinned and released like curveRcore, curveRbayes and curveRweights | The app and the worker install the same tagged package; the app stops sourcing the engine files (section 4) |
| 3 | Recompute | Automatic after each fit job **plus** a recompute button in the app that sends a request to the compute API (same API and key path as fit jobs), which enqueues the patterns job on the worker | Needs a `patterns` script type in the client, the API and the worker; the button needs the API client in the modules that host it (section 6) |
| 4 | Queue | A **second queue key on the same workers**, lower priority than fits | Fits are served first; a pattern job waits while fits are queued. The multi-key behaviour is unverified and is checked before build (section 3) |
| 5 | Stale or missing rows | A **label warning** that points to the status of the running queue, where the patterns job shows (reading below, **for owner confirmation**) | No live computing in the shared app process any more. Until stored rows exist for an experiment, the strip, tab and overview show only the warning, so the backfill must run before the app release is relied on (section 5) |

Reading of decision 5, written as understood and **to be confirmed by the owner**: the app
does not compute patterns itself when stored rows are missing or out of date. It shows a
labelled warning ("pattern results are not current" or "not yet computed") with a pointer to
the queue view where the patterns job appears, and offers the recompute button.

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

## 4. The shared engine: a new curveR-suite package

The suite's packages are separate repositories under the `immunoplex` organisation,
installed from GitHub by tag (Shown: `worker.Dockerfile`, `build-worker.yml`). The engine
becomes one more: **`curveRpatterns`** (proposed name). The app and the worker install the
same tag, so the rules cannot drift.

**Repository layout** (the same as curveRbayes and curveRweights, Shown):

| Path | Content |
|---|---|
| `DESCRIPTION` | "Part of the curveR ecosystem"; Imports `jsonlite`, `yaml`, `bit64`, `DBI`; Suggests `testthat`; whether it imports `curveRcore` (for the schema version check) is a Hypothesis to settle at build |
| `NAMESPACE`, `R/`, `man/` | exported functions |
| `inst/cards/` | the 19 card YAML files and `finding_map.yaml` (now `src/help/patterns`) |
| `inst/sql/` or `R/fetch.R` | the fetch queries of the 15 tables (now in `calib_data_access.R`) |
| `tests/testthat/` | the engine, report and card tests, moved unchanged |
| `NEWS.md`, `README.md`, `AI_USE.md`, `LICENSE` | as the sibling packages |
| `_pkgdown.yml`, `pkgdown/`, `docs/`, `.github/workflows/pkgdown.yaml` | the pkgdown site, built as curveRweights does; every exported name is listed in the reference index (the curveRcore pkgdown check failed once on a missing entry) |
| `vignettes/` | how a run is evaluated, the evidence labels, how to add a detector |
| `release_curveRpatterns.sh`, `tag_curveRpatterns_vX.Y.Z.sh` | the release scripts: the first bumps the version and `NEWS.md`; the second checks the merged commit on `main`, tags, pushes the tag and creates the GitHub release from `NEWS.md`, never moving a tag (the pattern of `release_curveRbayes.sh` and `tag_curveRbayes_v0.9.2.sh`) |

**What moves** (the code is moved unchanged after v1.12.2, with its tests):

| Item | From | To |
|---|---|---|
| Report helpers, findings, notice, layers, LLM export | `src/fit_diagnostics_report.R` | `R/report.R` |
| Detectors, thresholds, contexts, evaluation | `src/pattern_engine.R` | `R/engine.R` |
| Cards and finding map | `src/help/patterns/*.yaml` | `inst/cards/` |
| Fetch SQL for the 15 tables and the settings read | `calib_data_access.R`, `settings_cascade_access.R` (the parts used) | `R/fetch.R`, taking a DBI connection (the app passes its pool) |
| `PATTERN_THRESH`, `FD_THRESH`, `FD_WEAK_THRESH`, `PATTERN_RULE_VERSION` (now `cards-1.0`), `FD_REPORT_VERSION` (now `fit-diagnostics-report/3.0`) | the two files | `R/thresholds.R`; a change to any is a package release |
| Input fingerprint function (section 5) | new | `R/fingerprint.R`, used by both sides |

Stays in the app: the Shiny modules (`fit_diagnostics_module.R`, `card_strip.R`,
`diagnostics_overview.R`, which are interface code), the rehydration of stored rows into a
report-shaped list, the help topics and their registry.

**The cards documentation generator (open, question 6).** `tools/cards_docs.R` reads the
cards and writes the help topics and `docs/patterns.md`; a test compares the committed
files with a fresh run. Proposed, not yet decided: the generator stays in the app
repository and reads the cards from the installed package, so the committed documents are
checked against the package version the app pins. The alternative is moving the generator
and its output into the package.

**Versioning.** Semantic versions; a package release for any change to a detector, a
threshold, a card or the fetch. `PATTERN_RULE_VERSION` and `FD_REPORT_VERSION` stay as
labels inside it. A first release `v0.1.0` carries the moved code.

**Pins** (the same mechanism as the other packages):

| File | Change |
|---|---|
| `i-spi-compute/worker/worker.Dockerfile` | `ARG CURVERPATTERNS_REF=v0.1.0`, a line in the image label block, and the package added to the `remotes::install_github(...)` list with `upgrade='never', force=TRUE` |
| `i-spi-compute/.github/workflows/build-worker.yml` | `CURVERPATTERNS_REF: v0.1.0` in `env:` (with the comment style used there); `curveRpatterns` added to the loop that resolves refs to commit SHAs; the package-version image tag extended with `-patterns0.1.0` |
| `i-spi/Dockerfile` | the app image installs no curveR package today (Shown: it only reads results). It gains `ARG CURVERPATTERNS_REF=v0.1.0` and `RUN R -e "options(timeout = 300); remotes::install_github('immunoplex/curveRpatterns@${CURVERPATTERNS_REF}', upgrade='never')"`, with the long timeout the worker uses because GitHub downloads have failed intermittently before (Shown: the worker has a diagnostic Dockerfile for that) |
| `i-spi/src/app.R` | `library(curveRpatterns)` replaces `source("fit_diagnostics_report.R")` and `source("pattern_engine.R")` |

Each stored run records the rule version, the report version, the package version and a
hash of the thresholds. A threshold edited without a version bump is still detected by the hash.
The app compares its installed package with the run's; a different version counts as "not
current" (section 5), so a half-deployed state is safe (Convention).

## 5. Stored results

Both are stored from one worker pass, under one run id: the 19 pattern results and the fit
diagnostic findings that feed the report. Reasons (Supported): the patterns are derived
from the findings (`pattern_ctx` takes the unit's findings; the card map links each finding
to cards), so one pass shares the work and cannot produce two inconsistent halves; the app
needs no fetch for the strip, the tab or the overview; the exports can carry both.

| Table | Grain | Columns (proposed) |
|---|---|---|
| `calib_diag_run` | one per evaluation of an experiment | `run_id`, `project_id`, `study_accession`, `experiment_accession`, `is_current`, `created_at`, `status` (ok, failed), `error`, `seconds`, `input_hash`, `fit_fingerprint`, `settings_fingerprint`, `rule_version`, `report_version`, `engine_version`, `thresholds_hash`, `available_json`, `strategy_json`, `n_units`, `n_curves`, `source_job_id`, `trigger` |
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
- **Ids.** `curve_id` takes the type of the other `calib_*` tables (Hypothesis: a 64-bit integer).
- **Keys and indexes.** `run_id` primary key; a partial unique index on (project, study,
  experiment) where `is_current`; detail tables keyed by `run_id` plus the grain, with an
  index on `run_id`.
- **Replacement.** The worker writes a new run and its rows in one transaction, marks it
  current and clears `is_current` on the earlier run of that experiment. A failed run leaves
  the previous current run in place and records its error. Older runs are pruned after the
  latest two (proposed, not yet decided, question 8).
- **Size.** About 19 pattern rows per unit plus fired curve rows; an experiment of a few
  hundred plates stays in the low tens of thousands of rows (Hypothesis, not counted).
- **Migration and schema version.** The next migration is **018** (the last is 017, Shown).
  It creates the four tables, grants read to the app roles and write to the worker role,
  and records a new schema component (for example `diag_schema` 1.0.0) in
  `madi_results.schema_version` last, as 011 and 017 do. A new component leaves
  `calib_schema` and curveRcore untouched (Hypothesis: the table accepts another component;
  its primary key is (component, version), Shown). It is applied by hand with `psql`, in
  order, like the others.

**Staleness.** `input_hash` combines three fingerprints, all computed by one function in
the package (`R/fingerprint.R`), so the app and the worker get the same value:

| Input | Fingerprint | What changes it |
|---|---|---|
| Stored fits and standards of the experiment | counts and the latest change stamp of the experiment's `calib_fit`, `calib_standards` and `calib_samples` rows (Hypothesis: these tables carry usable change stamps; otherwise a hash of the fit job ids per curve) | A refit. A mask save already starts a refit job, so it changes the fits |
| Current settings of the experiment | hash of the resolved settings rows | A settings change with no refit. Needed because the findings `settings-stale` and `setting-overridden` compare **current** settings with the fitted ones |
| Rules | rule version, report version, package version, thresholds hash | A card, threshold or detector change |

**What the app shows (decision 5, reading for owner confirmation).**

| State | What the user sees |
|---|---|
| Current run (hash and rules equal) | The stored rows, with the provenance line "Computed <time> · rules cards-1.0 · report 3.0 · engine <version>" |
| Stale run (hash or rules differ) | A labelled warning, "Pattern results are not current: the fits or settings changed after <time>", with the pointer to the queue and the recompute button. The old rows are not shown as current (Convention; showing them under the warning is an alternative for the owner to choose) |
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
| RData, JSON and Excel bundles | no pattern tables | Option to add `diag_pattern` and `diag_finding` frames; whether that changes the bundle format number (now 3) is open question 7 |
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

## 9. Rollout in small releases

The order matters: the backfill must finish before the app release is relied on (section 5).

| Step | Repository | Content | Tag and release |
|---|---|---|---|
| 0 | I-SPI | Engine speed-up | v1.12.2 |
| 1 | `curveRpatterns` (new) | Repository created with the suite's layout; engine, report helpers, fetch SQL, cards, thresholds and tests moved unchanged; fingerprint function; pkgdown site; release scripts | `v0.1.0` by `tag_curveRpatterns_v0.1.0.sh`, run by the owner after the merge |
| 2 | `i-spi-compute` | Migration 018 (applied by the owner with `psql` before the image rolls); `patterns` script type in the supervisor registry and a worker script; second queue key and the routing; automatic enqueue after a fit job; API model and validation; the pins in `worker.Dockerfile` and `build-worker.yml` | next minor, tagged by the owner |
| 3 | k8s-madi | Worker image bumps on the four tiers (committed locally, pushed by the owner); worker pods checked | |
| 4 | backfill | Patterns jobs with `trigger = backfill` for existing experiments on the low key, project 17 and 50 first | none |
| 5 | I-SPI | `library(curveRpatterns)` in place of the sourced files; the `Dockerfile` pin; rehydration of stored rows; the warning states, the recompute button and the API client passed to the hosting modules; the queue box changes (section 6); the post-job notification read from the stored run; the generator reads the cards from the package | next minor, tagged by the owner |
| 6 | k8s-madi | I-SPI image bump | pushed by the owner |

curveRcore, curveRbayes and curveRfreq are not involved (Hypothesis: no change to
`calib_schema`). Each step is its own pull request and tag, merged and tagged by the owner,
with the changelog or NEWS header written for the release before the merge.

## 10. Risks and open questions

Questions 1 to 5 are decided (table at the top). Questions 6 to 14 stay open: the
recommendations are **proposed, not yet decided**.

| # | Question or risk | Proposal (not yet decided) |
|---|---|---|
| 5a | Is the reading of decision 5 right: no live compute, a warning that points to the queue, the recompute button? | Confirm. Related: show the old rows under the warning, or hide them? Proposed: hide |
| 6 | Cards and generated documentation: does the package own the generator, or does the app keep it and read the installed cards? | The app keeps the generator and reads the installed cards (section 4) |
| 7 | Bundles: include the stored tables, and does that change the format number? | Include them as additive frames; no new number if consumers ignore unknown frames (check the JSON readers) |
| 8 | Retention: how many runs per experiment? | Latest two; a run row survives after its detail rows are pruned |
| 9 | Does a settings change alone (no refit) make the stored findings stale? | Yes; the settings fingerprint is part of `input_hash` |
| 10 | Does the app-side fingerprint query stay cheap and equal to the worker's? | Verify at build; if not, compare the run's `created_at` with the latest fit change stamp |
| 11 | New component in `schema_version`, or a bump of `calib_schema`? | A new component, so curveRcore is untouched |
| 12 | Write access to the new tables for the worker role, read-only for the app roles | Grant in migration 018; confirm against the role plan |
| 13 | Deploying the app before the worker, or before the backfill | The warning states cover it; the order in section 9 avoids it |
| 14 | Who may press the recompute button | Users who can run fits (as proposed in the owner's decision); check the existing gating |
| 15 | The queue box shows the patterns job in the Compute fits panel only | Add a small queue summary beside the warning, or only point to the panel |
| 16 | Package name | `curveRpatterns` is a proposal; any curveR-style name works |

## 11. What could not be verified

| Item | Why |
|---|---|
| Timings on any experiment other than the one measured | One experiment was profiled (read-only, in the app pod) |
| The cost of the post-job pass in the app | The code path was read; its time was not measured in the app |
| Speed after the v1.12.2 engine change | Separate work, not available |
| Multi-key `BLPOP` in the supervisor's client, worker count per tier, and how cancel and the status counts behave with two keys | Documented Redis behaviour only; the five checks in section 3 settle it before build |
| That the supervisor can enqueue a follow-up job after a fit job | Not read in full |
| That the worker image has `yaml` and `bit64`, and what the package would need installed | The Dockerfile installs `remotes`, `DBI`, `RPostgres`, `jsonlite`, `loo`, `R6` and the pinned packages; transitive packages were not checked |
| That `schema_version` accepts a new component, and the column types of the `calib_*` tables | Only the migrations' `INSERT` and primary key were read |
| That the stored-fit tables carry change stamps usable as a fingerprint | Not inspected |
| Whether the API returns a job's `params` in its listing | `list_jobs` and the status model were not read in full |
| How the Compute fits panel is gated by role | Not read |
| Row counts and storage size of a run | Not counted |
| Behaviour on ELISA and other platforms | Not run |
