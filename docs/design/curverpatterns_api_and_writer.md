# curveRpatterns: the public functions and the writer of stored results — design note

Status: **decided** (section 2: every decision is made, none is open). Nothing is built. It follows
[`pattern_characterisation_worker.md`](pattern_characterisation_worker.md) (sections 2, 5 and 6, which settled
*what* is stored and *when*) and [`curverpatterns_v0.1.0_plan.md`](curverpatterns_v0.1.0_plan.md) (which built
the package up to 0.1.0). This note says *what the package exports* and *how a run is written*, so that the
compute worker can store the results and the app can read them. Evidence labels: **Shown** (read in the code or
the schema for this note), **Supported**, **Hypothesis**, **Convention**.

The division of labour follows `curveRcore`: the package provides **resources and functions**; **the worker
orchestrates** (it opens and ends the transaction, decides when to skip, and calls the parts in order). No function
of the package begins, commits or rolls back a transaction.

## 1. Where things stand (Shown)

| Item | State |
|---|---|
| Exported by `curveRpatterns` 0.1.0 | `fit_diag_fetch`, `schema_uses`, `check_fetch_schema`, `cards_docs_build` (four functions) |
| Not exported | the findings builder (`fit_diag_build`, `fit_diag_severity`, `fit_diag_weak_standard_summary`), the pattern engine (55 functions in `R/engine.R`, among them `pattern_cards`, `pattern_ctx_all`, `pattern_evaluate`, `pattern_summary`, `finding_card_map`, `pattern_rule_version`) and the fingerprint functions (`R/fingerprint.R`). A worker cannot call them without `:::` |
| What a run computes today | `fit_diag_fetch()` returns 19 frames; `fit_diag_build(d)` returns `scope`, `generated`, `thresholds`, `units`, `findings`, `strategy`, `available`, `run`, `patterns` (`ok`, `eval`, `summary`, `rule_version`, `brief`) and `weak_standard`. `eval` is one data frame with the columns `unit, curve_id, pattern, title, end, level, evidence_json, reason, needs_missing, rule_version, assess` |
| Where results go | ten tables in the curveRcore 0.15.x snapshot (schema 0.9.x): `calib_diag_run`, `_unit`, `_unit_curve`, `_pattern`, `_finding` (result tables) and `calib_diag_rules`, `_card`, `_topic` (the card library). **Nothing writes to them** |
| What `schema_uses()` declares | the tables and columns the fetch queries **read**; no write is declared yet |
| Fingerprints | `fits_fingerprint(stamps)`, `settings_fingerprint(settings)`, `pattern_rules_fingerprint()` and `pattern_input_hash()` exist and are tested, but take **plain data**. **No code produces the `stamps` frame** |
| Change stamps in the schema | `calib_fit`, `calib_standards` and `calib_samples` carry `created_at` and `job_id`; `calib_settings` carries `updated_at` (and `param_user`); settings are a cascade of rows (project, study, experiment, feature, antigen) |
| Worker and app | the worker pins `curveRpatterns` 0.1.0 and does not call it; the app keeps its own copy of the engine and shows the cards only when switched on |

## 2. Decisions (all made)

| # | Decision | Choice | Consequence |
|---|---|---|---|
| A1 | How much to export | **A small, deliberate surface.** The 55 detector and context functions stay internal | 18 exported functions (section 3): the four of 0.1.0 and 14 new ones. The count follows from A2 and A2b |
| A2 | Who runs an experiment's evaluation | **The worker orchestrates; the package gives the parts**, as `curveRcore` does. **No transaction management in the package** | There is no `fit_diag_run()`. The worker owns the transaction, the order of calls and the skip rule (section 4); the worker's tests cover that sequence |
| A2b | Which write parts the package provides | **Row builders, insert helpers, promote and prune helpers** | `fit_diag_tables` (pure), `fit_diag_insert_run`, `fit_diag_publish_rules`, `fit_diag_promote_run`, `fit_diag_prune`, `fit_diag_record_failure`. The SQL for the diagnostics tables stays in one tested place. Each runs on the connection it is given |
| A3 | Release number | **0.2.0 for this work**; the guide book moves to a later minor | The guide edition label follows the package version (decision 24), so it takes the minor in which it ships. Decision 25 is amended |
| A4 | The fits stamp | Per table (`calib_fit`, `calib_standards`, `calib_samples`): **row count, `max(created_at)` and the number of distinct `job_id`**, for the experiment's curves | A refit inserts rows with a new `created_at` and `job_id`; removing rows changes the count. The tests include a refit and a mask save (Hypothesis: a refit never rewrites rows in place) |
| A5 | The settings fingerprint | The **resolved settings only** (feature, antigen, parameter, value) | Who set a value and when stay in layer 3 but do not change staleness |
| A6 | Concurrent runs for one experiment | **A package helper, `fit_diag_lock()`**, takes a transaction-level advisory lock on a hash of project, study and experiment, **plus** the partial unique index on `is_current` as the last safety net | The package defines the key once, so every caller locks the same way; the worker calls it after it begins its transaction |
| A7 | A failed evaluation | **A `calib_diag_run` row** with `status = 'failed'`, the error, `is_current = false`; **the previous current run stays current** | `fit_diag_record_failure()` writes it; the worker calls it in a second short transaction after rolling back the first. A fetch that returns no fits is a failure, not "no findings" |
| A8 | `evidence_label` of a pattern row | **The card's evidence labels on every pattern row**, in the standard order (Shown, Supported, Hypothesis, Convention), copied from the card | A row is self-describing; the text equals `calib_diag_card.evidence_labels` for that rule version; no schema change |
| A9 | Publishing the card library | **Idempotent: `fit_diag_publish_rules()` inserts the rows of the installed `rule_version` if they are absent** (`ON CONFLICT DO NOTHING`); **if rows exist but their content hash differs, it stops with an error** | A card or threshold edit must come with a new rule version; card texts of one version are never mixed |
| A10 | How the app judges a run stale | **Option b: the run stores plain stamps and the app compares them**, with no package in the app (decision 19 stands) | The exact `input_hash` stays the worker's skip test. The app calls a run stale when a stamp differs (A12) or its `rule_version` is not the latest published (`max(published_at)` of `calib_diag_rules`). The rule is slightly looser than the hash: it can call a run stale after a change that left the findings the same |
| A11 | How rows are written | **DBI on the connection the worker passes in**, parameterised statements | Decision 36 (schema changes only through `psql`) is about the schema and does not apply to result rows |
| A12 | What the run stores for the app | **Latest time and row count, for the fits and for the settings**: four columns on `calib_diag_run`: `fits_latest_at`, `fits_row_count`, `settings_latest_at`, `settings_row_count` | The app calls a run stale when **any of the four differs** from what it reads now (not only newer), so a deleted override or deleted fit rows are caught. The columns are nullable (a failed run may not have them) |
| A13 | Which curveRcore release carries the four columns | **A small release of its own, first** | The schema change and its generated migration are reviewed alone; the writer waits for it |
| A14 | The number of that release | **0.15.3, a patch** (schema 0.9.2) | An exception to decision 32 ("additive = minor"), chosen to keep 0.16.0 for the move of the older schema help notes (decision 38 stands unchanged). `curveRpatterns` 0.2.0 then requires `curveRcore (>= 0.15.3)` |

## 3. The public surface (18 functions)

Four exist in 0.1.0. Fourteen are new. All are documented and tested (section 8). Everything else stays internal.

| Function | Kind | Does |
|---|---|---|
| `fit_diag_fetch(con, project, study, experiment)` | reads | Unchanged: the 19 frames for the engine |
| `fit_diag_settings(con, project, study, experiment)` | reads | **New.** The resolved settings frame (the part of the fetch that the fingerprint needs), so the skip test does not need the full fetch |
| `fit_diag_stamps(con, project, study, experiment)` | reads | **New.** The fits stamp of A4 and the four figures of A12 (fits and settings: latest time and row count) |
| `fit_diag_input_hash(stamps, settings)` | pure | **New.** The three fingerprints and `input_hash` (the existing fingerprint functions, made public through this one) |
| `fit_diag_rule_info()` | pure | **New.** The rule version, report version, package version and thresholds hash |
| `fit_diag_report(d, scope, patterns)` | pure | **New.** The current `fit_diag_build()` under its public name: frames in, report out |
| `fit_diag_severity(report)` | pure | **New.** The overall severity of a report |
| `fit_diag_tables(report, run_meta)` | pure | **New.** The row frames of the five result tables (section 5), including A8's labels |
| `fit_diag_lock(con, project, study, experiment)` | writes (lock) | **New.** The advisory lock of A6, inside the caller's transaction |
| `fit_diag_current_run(con, project, study, experiment)` | reads | **New.** The current run row (its `input_hash`, status and stamps), for the skip test |
| `fit_diag_publish_rules(con)` | writes | **New.** The card library of A9 |
| `fit_diag_insert_run(con, tables)` | writes | **New.** Writes the five result tables of one run, `is_current = false`; returns the `run_id` |
| `fit_diag_promote_run(con, run_id)` | writes | **New.** Makes the run current and clears `is_current` on the earlier run of that experiment |
| `fit_diag_prune(con, project, study, experiment, keep = 2)` | writes | **New.** Deletes the detail rows of runs older than the latest `keep` and sets `details_pruned = true` on their run rows (decision 8) |
| `fit_diag_record_failure(con, project, study, experiment, error, run_meta)` | writes | **New.** The failed run row of A7 |
| `schema_uses()`, `check_fetch_schema()`, `cards_docs_build()` | | Unchanged, except that `schema_uses()` also declares everything the writers write, so the CI schema check covers the writes |

None of the functions begins, commits or rolls back a transaction.

## 4. The worker's sequence for one experiment (the package supplies each call)

| Step | The worker does | Package function |
|---|---|---|
| 1 | Begins a transaction | (the worker) |
| 2 | Takes the lock | `fit_diag_lock()` |
| 3 | Reads the stamps and the settings; computes the hash | `fit_diag_stamps()`, `fit_diag_settings()`, `fit_diag_input_hash()` |
| 4 | Reads the current run; if it is ok and has the same `input_hash` and `force` is false: commits and stops (`skipped_unchanged`) | `fit_diag_current_run()` |
| 5 | Publishes the rules if absent | `fit_diag_publish_rules()` |
| 6 | Fetches and builds. An error or no fits: rolls back, then writes the failure in a second short transaction | `fit_diag_fetch()`, `fit_diag_report()`, `fit_diag_record_failure()` |
| 7 | Builds the row frames and writes the run (not yet current) | `fit_diag_tables()`, `fit_diag_insert_run()` |
| 8 | Makes it current | `fit_diag_promote_run()` |
| 9 | Prunes older runs | `fit_diag_prune()` |
| 10 | Commits | (the worker) |

The advisory lock is held for the transaction, so a second run for the same experiment waits at step 2 and then
usually stops at step 4. The long computation (step 6) holds the lock but no row locks. Any error in steps 5 to 9
rolls back the whole transaction, so a failure never leaves half a run. (Convention.)

## 5. From a report to the tables (Shown for the columns; the mapping is the decision)

| Table | Built from | Notes |
|---|---|---|
| `calib_diag_run` | the run metadata and `input_hash`, the three fingerprints, `rule_version`, `report_version`, `engine_version` (the package version), `thresholds_hash`, `available` (as `available_json`), the experiment-level `strategy` (as `strategy_json`), `n_units`, `n_curves`, `seconds`, `trigger`, `source_job_id`, and the four stamp columns of A12 | `status` ok or failed; `error` for failed |
| `calib_diag_unit` | `report$units[[k]]`: the unit key (`method/group/job`), `method`, the group id (null when the unit is `ungrouped`, because the column is a uuid), `job_id`, the plate count, and the unit's layer 3 content as `detail_json` | One row per unit |
| `calib_diag_unit_curve` | the unit-to-curve map (`curve_id`, plate, method, antigen, feature, source) from the fit units | `curve_id` references `curve_lookup` |
| `calib_diag_pattern` | `report$patterns$eval` (`unit, curve_id, pattern, level, evidence_json, reason, needs_missing, assess`) plus `evidence_label` (A8) | One row per unit and pattern, plus one per fired curve; the table's unique index is on (run, unit, pattern, curve or none) |
| `calib_diag_finding` | `report$findings` (`unit, finding, severity, message, evidence, action, card`) plus `short_message` from `finding_map.yaml` | The experiment-level findings use the unit `(experiment)` |
| `calib_diag_rules`, `_card`, `_topic` | the thresholds, the finding map and pattern keys, the 19 cards and the generated topics of the installed package | Written once per rule version (A9) |

`not_assessed` rows are written like the others: the design note's rule is that "not assessed" is never silence.

## 6. Staleness (A10 and A12)

| Who | Test | Exact? |
|---|---|---|
| The worker (skip test) | the stored `input_hash` equals the hash computed now (`fit_diag_input_hash`) | Yes |
| The app (warning, hide old rows) | any of the four stored stamps differs from what the app's own query reads now, or the run's `rule_version` is not the latest published | No: it can call a run stale after a change that left the findings the same, and it can miss the cases below |

Cases the app can miss: a change that leaves all four figures equal, for example a fit row replaced by another with
the same creation time (not expected, Hypothesis), or a settings value changed in place with its `updated_at`
unchanged (the settings writers set it). The worker's hash and the recompute button are the fallback; the tests of
section 8 try a refit, a mask save, a settings change and a settings deletion.

## 7. What changes in the other repositories

| Repository | Change |
|---|---|
| `curveRcore` | **First:** release 0.15.3 (A13, A14): the four columns on `calib_diag_run` in the snapshot, the generated migration for production, schema 0.9.2, `NEWS.md` noting the exception to decision 32 |
| `curveRpatterns` | 0.2.0 (section 10); `DESCRIPTION` requires `curveRcore (>= 0.15.3)` |
| `i-spi-compute` | the pin moves to curveRcore 0.15.3 and curveRpatterns 0.2.0 (the pull request that pinned 0.1.0 is the model); then the `patterns` job type: the API and client accept it, a worker script runs the sequence of section 4 (design note, section 6), the second queue key. A fit job enqueues one patterns job per experiment it touched |
| I-SPI | the app reads the stored run (the report-shaped list of design note section 2), runs its own stamp query for A10, shows the warning, keeps its own copy of the engine until the stored rows are relied on; the recompute button |
| The deployment repository | After the worker image is rolled; not part of this work |

## 8. Tests and how the build is checked

| Test | What it shows |
|---|---|
| Pure tests | `fit_diag_tables()`: the row frames for the saved frames (columns, types, the `ungrouped` case, `not_assessed` rows kept, the `(experiment)` findings, null group ids, A8's labels). `fit_diag_input_hash()`: equal inputs give equal hashes; each of the three parts changes it |
| Scratch PostgreSQL (the CI service and the curveRcore snapshot, as now) | Each helper inside a test-owned transaction: insert writes the five tables; promote clears the earlier current run; prune keeps the latest two and marks the older run rows `details_pruned`; the failure row leaves the previous current run in place; a second current run for one experiment is refused by the unique index |
| The sequence of section 4 as a test | In the package's tests, a small function written in the test file plays the worker: an identical second run is skipped; `force` writes again; a refit, a mask save, a settings change and a settings deletion each make the next run write and change at least one stamp |
| Two connections | The second run for an experiment waits for the lock and then skips, and never leaves two current runs |
| Rules | `fit_diag_publish_rules()` twice writes once; a changed card with the same `rule_version` stops with an error |
| Schema | `schema_uses()` declares the written tables and columns; `check_schema()` passes on both curveRcore versions in CI; the negative test still fails when a written column is removed |
| **Equivalence** | On the six saved experiments of projects 17 and 50 used for 0.1.0: the rows read back from a written run equal the frames of `fit_diag_report()` (sorted, floating-point noise of 1e-12 or less allowed) |
| Size | The row count and bytes of one written run for each of the six experiments, recorded in the pull request, before the worker is switched on |
| Masking test | Unchanged; the new text and tests pass it |

The worker's own tests cover the transaction, the order of calls and the failure path in its repository.

## 9. Risks

| Risk | Handling |
|---|---|
| A long evaluation inside one transaction | It holds an advisory lock only; the fetch reads and the engine is the cost (seconds, design note section 1). If this proves wrong, the worker can hold the lock across two transactions; the package functions do not change |
| The stamps miss a change | Section 6's tests; the exact hash and the recompute button are the fallback |
| A card edit without a version change | A9's content hash stops the run with an error |
| The patch release adds columns | Recorded as an exception to decision 32 in the curveRcore `NEWS.md`; the columns are nullable and unread by older code |
| The surface is larger than first proposed (18, not 12) | The engine and the detectors stay internal; the extra functions are the write and read parts the worker needs because it orchestrates |
| Rows too large (`detail_json`) | Retention keeps two runs; the size check of section 8 comes before the worker is switched on |

## 10. Build order

Each row is one pull request in the repository named.

| # | Repository | Content | How it is checked |
|---|---|---|---|
| 1 | `curveRcore` | Release 0.15.3: the four columns, the snapshot, the generated migration, the drift test, `NEWS.md` | curveRcore's tests; the migration on a scratch database |
| 2 | `curveRpatterns` | `fit_diag_settings`, `fit_diag_stamps`, `fit_diag_input_hash`, `fit_diag_rule_info`, `fit_diag_report`, `fit_diag_severity` (exports, `NAMESPACE`, help pages, `_pkgdown.yml`) | The equivalence check on the report; the exports test |
| 3 | `curveRpatterns` | `fit_diag_tables` with its pure tests | Section 8, first row |
| 4 | `curveRpatterns` | `fit_diag_lock`, `fit_diag_current_run`, `fit_diag_publish_rules`, `fit_diag_insert_run`, `fit_diag_promote_run`, `fit_diag_prune`, `fit_diag_record_failure`, the sequence test, the `schema_uses()` additions | Section 8, rows 2 to 6 |
| 5 | `curveRpatterns` | Release 0.2.0: `NEWS.md`, the tag, the release | As for 0.1.0 |
| 6 | `i-spi-compute` | The pin to curveRcore 0.15.3 and curveRpatterns 0.2.0; then the `patterns` job type and its tests | The schema check; the image build |
| 7 | I-SPI | The app reads the stored run and judges staleness (A10) | Its own tests; not part of this note |

## 11. Not in this release

The `patterns` job type and the second queue key (compute), the app reading stored results, the recompute button and
the queue summary, the guide and the Quarto book (they take a later minor version, A3), the move of the older
schema help notes (curveRcore 0.16.0, decision 38), and anything that changes a card's text.
