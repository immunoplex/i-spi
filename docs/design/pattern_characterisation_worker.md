# Pattern characterisation in the compute worker — design note

Status: proposal for the owner's review. Nothing in this note is built. It assumes the
engine speed-up of v1.12.2 (a separate change) and says why the worker is still needed
after it. Related: `docs/design/fit_diagnostics.md` (sections 8 to 12).

Evidence labels used for claims that need one: **Shown** (measured or read in the code in
this work), **Supported** (follows from documented behaviour, not tested here),
**Hypothesis** (not checked), **Convention** (a choice, not a finding). Section 11 lists
what could not be verified.

## 1. Problem and measured costs

The pattern cards strip (Explore fits), the Fit diagnostics tab and the Diagnostics
overview (Compare fits) all run the same pass in the shared app R process: fetch the
experiment's tables, build the findings (`fit_diag_build`), run the 19 detectors
(`pattern_evaluate`). R is single-threaded, so while it runs, every session on that pod waits.

| Measure (one experiment of project 17: 330 plate fits, 42,504 sample rows) | Value | Label |
|---|---|---|
| Fetch of the 15 tables (`fit_diag_fetch`) | 6.3 s | Shown |
| Report build (`fit_diag_build`), which includes the engine | 37.8 s | Shown |
| of which the pattern engine (`.fd_patterns`) | 34.9 s | Shown |
| of which the sample-pair step (`.pe_pairs`, P8 and L9) | about 23 s | Shown |
| Total for the first view of an experiment | about 44 s | Shown |
| Cache | One experiment per session, kept until the stored fits change (`calib_dirty`) or another experiment is opened | Shown (`card_strip.R`) |
| Reuse of the Data tab's frames | Data tab loads raw frames eagerly and the `calib_*` tables lazily, per session. About half of the 15 loaders are shared, so reuse would save part of the 6 s, never the 35 s | Shown |

Two further observations from the code. `pattern_ctx` runs `.fd_unit` again for every unit
when `with_findings = TRUE`, so the findings are built twice in one report (Supported:
read, not timed). The three consumers each repeat the whole pass for the same data
(Shown: separate `reactive`/`eventReactive` per module, no shared store).

Why the engine fix is not enough on its own. After v1.12.2 the pass is expected to take
seconds (Hypothesis, not measured). Seconds per experiment in the app is still a shared-process
pause on every first view, and the fetch (6 s) remains. A worker pass would also run the
same detectors for every experiment of every study, so it needs the faster engine
(Supported).

## 2. Characterise and report: the split

| | Characterise | Report |
|---|---|---|
| What | Fetch the tables, build the findings, run the 19 detectors, decide levels, evidence, reasons, missing data, per unit and per curve | Turn stored rows into cards, layers, notice, strip, overview, exports |
| Cost | Heavy (section 1) | Light (formatting; card text from YAML) |
| When | Once per fit state | Every view |
| Where (proposed) | Compute worker, separate job | App |

What a consumer needs, and whether stored rows alone are enough:

| Output | Needs | From stored rows alone? |
|---|---|---|
| Notice (`fit_diag_notice`) | pattern rows, findings, per-unit findings, severity | Yes |
| Layer 1 (verdict, counts, attention, top three actions, versions) | pattern rows, findings, strategy, versions | Yes, when the strategy is stored (section 5) |
| Layer 2 (fired patterns, not assessed, patterns assessed and not found, warnings no pattern explains) | pattern rows, findings with short messages and card ids, card text for the first check (YAML in the app) | Yes |
| Card strip | pattern rows and evidence for one plate, unit-to-curve map with plate, method, antigen, feature, source | Yes, with the unit-curve table |
| Diagnostics overview | the same rows, plus findings for the quality columns | Yes |
| Layer 3 (detail) | per-unit tables (standard strength, sampler, plates, gates), settings **with provenance** (who set it, when), run parameters, sampler diagnostics | **No.** Needs the live fetch |
| "Not assessed" note about absent tables (`std_wells`, `samples`, `diagnostics`) | which tables existed at the time | Yes, if the worker stores the `available` flags |
| LLM export | layers 1 and 2, full card text, evidence tables, thresholds, then layer 3 | Layers 1 and 2, cards and evidence yes; layer 3 needs the live fetch |
| JSON export | `patterns`, `pattern_summary`, `rule_versions`, `card_ids`, `verdict` | Yes (the summary is recomputed from rows by `pattern_summary`, which is pure and cheap); the earlier keys that carry tables need the live fetch |

Consequence: the strip, the overview, the notice and layers 1 and 2 never need the 15-table
fetch. The *Build diagnostics report* button and the LLM export keep a live fetch for the
detail, as now, but run the engine on stored rows.

To keep the consumers unchanged, the app rebuilds a report-shaped list from stored rows
(`rep$units` with method, antigen, feature, source, curve ids and plates and the unit
findings; `rep$findings`; `rep$patterns` with `ok`, `eval`, `summary`, `brief`,
`rule_version`; `rep$strategy`; `rep$available`). Code that needs a layer-3 field gets a
plain "detail needs a live report" note instead of a table (Convention).

## 3. Where it runs

| Option | Effect | Cost | Risk | Verdict |
|---|---|---|---|---|
| (a) Inside the fit job, after the fit, same worker process | Results exist the moment fits finish | Adds to every fit job's time and memory; fit code and pattern code share a failure path | A pattern error or leak could fail a fit; fits already hold all cores (`WORKER_CORES` 16) | No |
| (b) A separate job type on the existing queue (`script_type` such as `patterns`) | Same separation the weights jobs already have: a separate Rscript process, so a crash cannot touch a calibration job. Server-side, so it happens even when no browser is open | A new entry in the supervisor's script registry, a worker script, an API validation branch | Occupies a worker slot while it runs; the queue is first come first served (Shown: one Redis list, `blpop` on one key) | **Recommended** |
| (c) Nightly or batch sweep | Simple; good for a one-off backfill of existing experiments | Results lag the fits by hours; stale after any change | Users see "not computed" or stale rows by day | Backfill only |
| (d) Keep in the app, run with `future` | No new storage | App already sets a `multicore` plan (Shown: `global.R`); forking a Shiny process that holds a database pool is fragile (Hypothesis) | Still repeats the work per session and per consumer | Fallback only if (b) is delayed |

Recommendation for (b): the supervisor or API enqueues one patterns job per experiment
touched when a fit job completes. A second, lower-priority queue key popped only when the
main one is empty protects the fits: Redis `BLPOP` takes several keys and serves them in
order (Supported, documented Redis behaviour; the supervisor today uses one key). A
dedicated tier for pattern jobs is the alternative if the owner prefers isolation to
priority. A pattern job never runs inside the fit's process.

## 4. Sharing the engine so the app and the worker cannot drift

What the engine needs (Shown): `fit_diagnostics_report.R` and `pattern_engine.R`, about
2,700 lines of base R with `stats`, `utils`, `jsonlite`, `bit64` and `yaml`; the 19 card
YAML files and `finding_map.yaml`; and the fetch layer (plain SQL through DBI in
`calib_data_access.R`, plus `resolve_settings_scoped` for settings).

| Option | Drift risk | Cost | Verdict |
|---|---|---|---|
| (A) A small R package built from the engine, report helpers, fetch SQL and the cards (`inst/`), with its own version, pinned by tag in both images | Lowest: one source, one version in both places, checked at run time | A new repository and tag flow (the same one used for curveRcore and the other packages); the app starts to install it instead of sourcing files | **Recommended** |
| (B) Vendored copies of the files in `i-spi-compute` with a version check | Medium: two copies that a test must compare | Small | Acceptable stopgap |
| (C) The worker calls the app | None, but the app becomes the bottleneck again | Large | No |

Under (A):
- The package owns `PATTERN_THRESH`, `FD_THRESH`, `FD_WEAK_THRESH`, `PATTERN_RULE_VERSION`
  (now `cards-1.0`), `FD_REPORT_VERSION` (now `fit-diagnostics-report/3.0`) and the
  cards. A change to any of them is a package release.
- Every stored run records the rule version, the report version, the package version and a
  hash of the thresholds. A threshold edited without a version bump is still detected by the hash.
- The app compares its installed package with the run's. If they differ, the stored rows are
  treated as stale (section 5). That makes a half-deployed state safe (Convention).
- The cards stay the single source of the documentation (`tools/cards_docs.R`, drift test).
  The package would hold them and the generator would read the installed copy, or the
  repository would keep a copy compared by test. Open question 6.
- The fetch SQL moves with the engine so both sides ask the same questions. The app's
  pool and the worker's connection are both DBI connections (Supported: `.calib_q` calls DBI).

## 5. Stored results

Stored together, from one worker pass, under one run id: the 19 pattern results **and** the
fit diagnostic findings that feed the report. Reasons (Supported): the patterns are derived
from the findings (`pattern_ctx` takes the unit's findings; the card map links each finding
to cards), so one pass shares the work and cannot produce two inconsistent halves; the app
then needs no fetch for the strip, the tab or the overview; the exports can carry both.

Tables, one row per run in the first and detail rows in the others:

| Table | Grain | Columns (proposed) |
|---|---|---|
| `calib_diag_run` | one per evaluation of an experiment | `run_id`, `project_id`, `study_accession`, `experiment_accession`, `is_current`, `created_at`, `status` (ok, failed), `error`, `seconds`, `input_hash`, `fit_fingerprint`, `settings_fingerprint`, `rule_version` (patterns), `report_version`, `engine_version` (package), `thresholds_hash`, `available_json`, `strategy_json`, `n_units`, `n_curves`, `source_job_id` (the fit job that triggered it), `trigger` |
| `calib_diag_unit_curve` | one per curve in a fit unit | `run_id`, `unit`, `curve_id`, `plate`, `method`, `antigen`, `feature`, `source`, `group_id`, `job_id` |
| `calib_diag_pattern` | one per unit and pattern, plus one per fired curve | `run_id`, `unit`, `curve_id` (null for the unit row), `pattern`, `level`, `evidence_label` (of the card), `evidence_json`, `reason`, `needs_missing`, `assess` |
| `calib_diag_finding` | one per unit and finding (and `(experiment)`) | `run_id`, `unit`, `finding`, `severity`, `message`, `evidence`, `action`, `card` (card ids, joined), `short_message` |

Notes:
- **One table with a `kind` column or separate tables?** Separate (Convention). Pattern rows
  are unit by pattern, with a curve level and JSON evidence. Finding rows are unit by finding
  with text and no curve level (Shown: `add()` in `.fd_unit` records `unit`, `finding`,
  `severity`, `message`, `evidence`, `action`). A `kind` column would leave about half the
  columns empty in every row and weaken the types. The shared `run_id` keeps them consistent.
  Open question 1.
- **Finding ids.** There is no curve id on a finding row; any plate ids are inside the
  `evidence` text. A finding that should be curve-level would need a code change in
  `.fd_unit`, which this design does not require.
- **Card map id.** `card` and `short_message` are stored from `finding_map.yaml` at run
  time, so the text the app shows is the text the worker's rule version produced.
- **Strategy.** `.fd_strategy` is a small experiment-level table (unit, priority, action,
  why); it is kept as `strategy_json` on the run row (Convention), enough for layer 1.
- **Ids.** `curve_id` as the same integer type as the other `calib_*` tables (Hypothesis:
  the app normalises ids to character from `bit64`, which suggests a 64-bit integer).
- **Keys and indexes.** `run_id` primary key; a partial unique index on (project, study,
  experiment) where `is_current`; detail tables keyed by `run_id` with the grain above as a
  unique key and an index on `run_id`.
- **Replacement.** The worker writes a new run and its rows in one transaction, then marks
  it current and clears `is_current` on the earlier run of that experiment. Older runs and
  their rows are removed after the latest two (Convention; retention is open question 8).
  A failed run leaves the previous current run in place and records its error.
- **Size.** Pattern rows are about 19 per unit plus fired curve rows; an experiment of a few
  hundred plates stays in the low tens of thousands of rows (Hypothesis, not counted).
- **Migration and schema version.** The next migration is **018** (the last is 017,
  Shown). It creates the four tables, grants read to the app roles and write to the worker
  role, and records a new schema component (for example `diag_schema` 1.0.0) in
  `madi_results.schema_version` after everything else applied, as 011 and 017 do. A new
  component leaves `calib_schema` and curveRcore untouched (Hypothesis: the table accepts a
  component other than `calib_schema`; its primary key is (component, version), Shown). It
  is applied by hand with `psql`, in order, like the others.

Staleness. `input_hash` combines three fingerprints, all computed by one function in the
shared package, so the app and the worker get the same value:

| Input | Fingerprint | What changes it |
|---|---|---|
| Stored fits and standards of the experiment | counts and the latest change stamp of the experiment's `calib_fit`, `calib_standards` and `calib_samples` rows (Hypothesis: these tables carry usable change stamps; otherwise a hash of fit job ids per curve) | A refit. A mask save already starts a refit job, so it changes the fits |
| Current settings of the experiment | hash of the resolved settings rows | A settings change with no refit. Needed because the findings `settings-stale` and `setting-overridden` compare **current** settings with the fitted ones |
| Rules | rule version, report version, package version, thresholds hash | A card, threshold or detector change |

What the app does:
- **Fresh** (hash equal, rules equal): use the stored rows, show the provenance line.
- **Missing or stale**: compute live, exactly as today but with the faster engine, label the
  result "live", and ask for a patterns job so the next view is fast. This keeps behaviour
  unchanged where no stored run exists (all current experiments, until backfilled).
- **Failed run**: show the recorded error and fall back to live.

The app's own fingerprint query is small (a few aggregates and one settings read), so a
check costs far less than a fetch (Hypothesis, not measured).

## 6. Triggers and API

Automatic: when a fit job completes, one patterns job per touched experiment (section 3).
User: a button *Update pattern results* in the Fit diagnostics tab and the card strip
requests a run with `force`. Rule change: a one-off backfill job over experiments.

Job shape (proposed; follows the weights jobs):

| Field | Value |
|---|---|
| `script_type` | `patterns` |
| `params.project_id`, `params.study`, `params.experiment` | the scope |
| `params.trigger` | `after_fit`, `user`, `stale` or `rule_change` |
| `params.force` | rewrite even when `input_hash` is unchanged |
| `params.source_job_id` | the fit job that caused it, when there is one |
| Queue | the low-priority key or tier (section 3) |

The API's request model is built around `curve_ids` (Shown: header of `api/app.py`).
Whether a patterns job can reuse it by passing the experiment's curve ids, or needs its own
validation branch as the weights jobs have, is not settled (Hypothesis; implementation
detail). The worker skips the pass when `input_hash` equals the current run's and `force`
is false.

Display: every consumer shows one line, "Computed <time> · rules cards-1.0 · report 3.0 ·
engine <version> · stored results", or "live (not stored)" for the fallback, and "stale: fits or
settings changed since <time>" when the hash differs.

## 7. Effects on the consumers and exports

| Consumer | Today | Proposed |
|---|---|---|
| Card strip | Fetch and build, first view 44 s, one experiment cached | Reads one experiment's pattern, unit-curve and finding rows with one small query each; falls back to live |
| Fit diagnostics tab | Build button runs the full pass | Notice and layers 1 and 2 from stored rows at once; the Build button fetches live detail for layer 3 only |
| Compare overview | Full pass per experiment | Reads the rows; no fetch |
| RData, JSON and Excel bundles | no pattern tables | Option to add `diag_pattern` and `diag_finding` frames. Whether that changes the bundle format number (now 3) or adds sheets within it is open question 7 |
| LLM export | live | Layers 1 and 2, cards, evidence from stored rows; layer 3 live on click |

No detector, threshold or card text changes in this design.

## 8. Tests and verification

| Check | How | Pass condition |
|---|---|---|
| Identity of stored and live results | For one experiment of project 17, one of project 50 and one ELISA experiment (if the owner names one), run the live pass and the worker pass on the same state. Compare pattern rows (unit, curve, pattern, level, evidence JSON, reason, missing data), finding rows, the notice text and `ov_long` | Identical (tolerance 0); only timestamps differ |
| Rehydration | Unit test: the report-shaped list rebuilt from stored rows gives the same notice, layers 1 and 2 and strip view as the live list | Identical |
| Drift | Test that the app's pinned package tag equals the worker image's; test that the run's rule version, report version and thresholds hash equal the installed package's | Fails on any mismatch |
| Staleness | Change a mask, a setting and a threshold in turn on a copy | Each changes `input_hash`; an untouched experiment does not |
| Worker isolation and load | On a non-production tier, submit patterns jobs for the experiments of project 17 while a fit batch runs | Fit times and queue waits unchanged within noise; pattern jobs finish after the fits when the low queue is used |
| App effect | Time the strip from a cold session with stored rows, with a stale run, and with none | Stored: under 2 s (Hypothesis, a target); fallback: as today |

## 9. Rollout in small releases

| Step | Repository | Content | Tag |
|---|---|---|---|
| 0 | I-SPI | Engine speed-up (separate work) | v1.12.2 |
| 1 | new package repository | Engine, report helpers, fetch SQL and cards moved unchanged; tests move with them; fingerprint function | v0.1.0 |
| 2 | i-spi-compute | Migration 018 (applied by the owner with `psql`), `patterns` script, registry entry, API branch, enqueue after a fit job, low-priority queue, image pin of the package | next minor |
| 3 | I-SPI | Read stored rows through the rehydration function, fallback, provenance line, *Update* button, package installed in the image | next minor |
| 4 | k8s-madi | Image bumps for the worker tiers and the app, in that order (worker first) | pushed by the owner |
| 5 | backfill | Low-priority sweep for existing experiments, project 17 and 50 first | none |

curveRcore, curveRbayes and curveRfreq are not involved (Hypothesis: no change to
`calib_schema`). Each step is its own pull request and tag, merged and tagged by the owner,
with the changelog header written for the release before merge.

## 10. Risks and open questions for the owner

| # | Question or risk | Recommendation |
|---|---|---|
| 1 | **Store the findings with the patterns?** One table with a `kind` column, or separate tables? | Store both from one pass under one run; separate tables for patterns and findings (section 5) |
| 2 | Where does the shared engine live: new package repository, a folder in the app repository, or vendored copies? | New small package repository, pinned by tag in both images (option A); vendored copies only as a stopgap |
| 3 | Who triggers a recompute: any user with edit rights, admins only, or automatic only? | Automatic after a fit job plus a button for users who can run fits; backfill by the owner |
| 4 | Queue priority: second queue key on the same workers, or a dedicated tier? | Second key (fits first); a dedicated tier if pattern jobs ever delay fits in the load test |
| 5 | Stale or missing rows: fall back to live computing, or show "not computed" and wait for the job? | Live fallback, labelled, plus a queued job (keeps today's behaviour; remove the fallback once all experiments are backfilled) |
| 6 | Cards and generated documentation: package owns the cards, or the app keeps them? | Package owns them; the generator and drift test read the installed copy |
| 7 | Bundles: include the stored tables, and does that change the format number? | Include them; additive frames, no new number if consumers ignore unknown frames (check the JSON schema users) |
| 8 | Retention: how many runs per experiment? | Latest two; one run row survives after its detail rows are pruned |
| 9 | Does a settings change alone (no refit) make the stored findings stale? | Yes; the settings fingerprint is part of `input_hash` |
| 10 | Does the app-side fingerprint query stay cheap and equal to the worker's? | Verify in step 3; if not, use the run's `created_at` against the latest fit change stamp |
| 11 | New component in `schema_version`, or bump `calib_schema`? | New component, so curveRcore is untouched |
| 12 | Worker role may write the new tables; app roles read only | Grant in migration 018; confirm with the owner's role plan |
| 13 | Rule drift if the app is deployed before the worker | The run records versions; a mismatch counts as stale (section 4) |

## 11. What could not be verified

| Item | Why |
|---|---|
| Timings on any experiment other than the one measured | One experiment was profiled (read-only, in the app pod) |
| Speed after the v1.12.2 engine change | Separate work, not available |
| That the worker image has `yaml` and `bit64` | The Dockerfile installs `remotes`, `DBI`, `RPostgres`, `jsonlite`, `loo`, `R6` and the pinned packages; transitive packages were not checked |
| That `schema_version` accepts a new component, and the column types of the `calib_*` tables | Read the migrations' `INSERT` and key only |
| That the stored-fit tables carry change stamps usable as a fingerprint | Not inspected |
| Whether a patterns job can use the existing job request model | `api/app.py` not read in full |
| Redis multi-key `BLPOP` behaviour in the supervisor's client and worker count per tier | Documented behaviour only; not tested |
| Row counts and storage size of a run | Not counted |
| Behaviour on ELISA and other platforms | Not run |
