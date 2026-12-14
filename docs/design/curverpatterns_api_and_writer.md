# curveRpatterns: the public functions and the writer of stored results — design note

Status: **proposed, for the owner's decisions** (section 2). Nothing is built. It follows
[`pattern_characterisation_worker.md`](pattern_characterisation_worker.md) (sections 2, 5 and 6, which settled
*what* is stored and *when*) and [`curverpatterns_v0.1.0_plan.md`](curverpatterns_v0.1.0_plan.md) (which built
the package up to 0.1.0). This note says *what the package exports* and *how one run is written*, so that the
compute worker can store the results and the app can read them. Evidence labels: **Shown** (read in the code or
the schema for this note), **Supported**, **Hypothesis**, **Convention**.

## 1. Where things stand (Shown)

| Item | State |
|---|---|
| Exported by `curveRpatterns` 0.1.0 | `fit_diag_fetch`, `schema_uses`, `check_fetch_schema`, `cards_docs_build` (four functions) |
| Not exported | the findings builder (`fit_diag_build`, `fit_diag_severity`, `fit_diag_weak_standard_summary`), the pattern engine (55 functions in `R/engine.R`, among them `pattern_cards`, `pattern_ctx_all`, `pattern_evaluate`, `pattern_summary`, `finding_card_map`, `pattern_rule_version`) and the fingerprint functions (`R/fingerprint.R`). A worker cannot call them without `:::` |
| What a run computes today | `fit_diag_fetch()` returns 19 frames; `fit_diag_build(d)` returns `scope`, `generated`, `thresholds`, `units`, `findings`, `strategy`, `available`, `run`, `patterns` (`ok`, `eval`, `summary`, `rule_version`, `brief`) and `weak_standard`. `eval` is one data frame with the columns `unit, curve_id, pattern, title, end, level, evidence_json, reason, needs_missing, rule_version, assess` |
| Where results would go | ten tables in the curveRcore 0.15.x snapshot (schema 0.9.x): `calib_diag_run`, `_unit`, `_unit_curve`, `_pattern`, `_finding` (result tables) and `calib_diag_rules`, `_card`, `_topic` (the card library). **Nothing writes to them** |
| What `schema_uses()` declares | the tables and columns the fetch queries **read**; no write is declared yet |
| Fingerprints | `fits_fingerprint(stamps)`, `settings_fingerprint(settings)`, `pattern_rules_fingerprint()` and `pattern_input_hash()` exist and are tested, but they take **plain data**. **No code produces the `stamps` frame** (counts and latest change stamps per table) |
| Change stamps in the schema | `calib_fit`, `calib_standards`, `calib_samples` and `curve_lookup` have `created_at`; the three fits tables also carry `job_id` |
| Worker and app | the worker pins `curveRpatterns` 0.1.0 and does not call it; the app keeps its own copy of the engine and shows the cards only when switched on |

## 2. Decisions for the owner

| # | Decision | Recommendation |
|---|---|---|
| A1 | How much to export | **A small, deliberate surface** (section 3), not every function. The 55 detector and context functions stay internal: they are reached through one entry point and their names and arguments can still change |
| A2 | One entry point | `fit_diag_run(con, project, study, experiment, ...)` does everything the worker needs for one experiment: read, build, fingerprint, skip when unchanged, write, prune (section 4). The worker's `patterns` job type is then a thin caller |
| A3 | Release number | **Conflict to settle.** The plan (decision 25) reserved **0.2.0 for the guide and the site**; the site is already out with 0.1.0 and the guide book is not. This work adds exported functions and a database writer. **Recommend 0.2.0 for this work** and moving the guide book to a later minor version (the guide edition label is the package version, decision 24). Alternative: 0.1.1, which understates a new public interface |
| A4 | Definition of the fits stamp | Per table (`calib_fit`, `calib_standards`, `calib_samples`): row count, `max(created_at)` and the number of distinct `job_id`, for the experiment's curves. A refit inserts rows with a new `created_at` and `job_id`; removing rows changes the count. (Hypothesis: a refit never rewrites rows in place; the writer's tests include a refit and a mask save) |
| A5 | What the settings fingerprint covers | The **resolved settings** frame of `fit_diag_fetch()` (`settings`: feature, antigen, parameter, value) only. The provenance (`set_by`, `set_at`) is shown in layer 3 but is not part of staleness: who set a value does not change a finding |
| A6 | Concurrent runs for one experiment | A **transaction-level advisory lock** on the experiment (`pg_advisory_xact_lock` on a hash of project, study and experiment) taken before the skip test, on top of the partial unique index on `is_current`. Two workers (the after-fit job and the button) then queue behind each other instead of failing on the index |
| A7 | A failed evaluation | Record a `calib_diag_run` row with `status = 'failed'` and the error, `is_current = false`; **the previous current run stays current** (design note, section 5). A failed fetch of the experiment counts as failed, not as "no findings" |
| A8 | `evidence_label` of a pattern row | The column exists but the engine's evaluation frame has no such column. Recommend: **the label of the card's key mechanism** for a detected or indicated row, and null otherwise, taken from the card when the row is built. Needs the owner's reading of what the strip should show |
| A9 | Publishing the card library | `fit_diag_publish_rules(con)` writes `calib_diag_rules`, `_card` and `_topic` for the package's `rule_version` if they are absent, with `ON CONFLICT DO NOTHING`. When rows for that `rule_version` exist but **their content hash differs** from the installed package's, it **stops with an error**: a card or threshold edit must come with a new rule version |
| A10 | How the app decides a run is stale | **Open, and it needs the owner.** Decision 19 says the app installs no `curveRpatterns`, but the design note's staleness section says the app computes the same `input_hash` with the package. Both cannot hold. Options in section 6 |
| A11 | Writes go through DBI | The writer uses the worker's DBI connection and one transaction per experiment. Decision 36 (everything that changes the **schema** goes through `psql`) is about schema changes and does not apply to result rows. Convention |

## 3. The public surface

Twelve exported functions in all: the four of 0.1.0 and eight new ones, all documented, with the tests of section 8. Everything else stays internal.

| Function | Does | Writes | Notes |
|---|---|---|---|
| `fit_diag_run(con, project, study, experiment, trigger, force, source_job_id)` | The whole run for one experiment (section 4). Returns the run id, the status and what it did (`written`, `skipped_unchanged`, `failed`) | yes | The worker's one call |
| `fit_diag_publish_rules(con)` | Writes the card library for the installed `rule_version` (A9) | yes | Idempotent; also called by `fit_diag_run()` |
| `fit_diag_report(d, scope, patterns)` | The current `fit_diag_build()`, renamed for the public surface: frames in, report list out. No database | no | What the equivalence check of section 8 compares |
| `fit_diag_tables(report, run_meta)` | Turns a report into the **row frames** of the five result tables (section 5). No database | no | The pure half of the writer, testable without Postgres |
| `fit_diag_stamps(con, project, study, experiment)` | The fits stamp frame of A4 | no (reads) | New query, declared in `schema_uses()` |
| `fit_diag_input_hash(con, project, study, experiment)` | Reads the stamps and the settings and returns the three fingerprints and `input_hash` | no (reads) | Used by `fit_diag_run()` for the skip test |
| `fit_diag_fetch(con, project, study, experiment)` | Unchanged | no (reads) | Already public |
| `fit_diag_severity(report)` | Overall severity of a report | no | For callers that print a verdict |
| `fit_diag_rule_info()` | The rule version, report version, package version and thresholds hash | no | For labels and logs |
| `schema_uses()`, `check_fetch_schema()`, `cards_docs_build()` | Unchanged; `schema_uses()` gains the tables the writer writes | no | The CI schema check then covers the writes |

## 4. One run of `fit_diag_run()`

| Step | What happens | Transaction |
|---|---|---|
| 1 | Open a transaction and take the advisory lock of A6 | begin |
| 2 | Read the stamps and the resolved settings; compute `input_hash` | in |
| 3 | If a **current ok** run has the same `input_hash` and `force` is false: return `skipped_unchanged` (nothing written) | commit |
| 4 | Publish the rules if absent (A9) | in |
| 5 | `fit_diag_fetch()`, then `fit_diag_report()`. These read only; if the fetch gives no fits, record a failed run (A7) | in (a long computation inside a transaction holds the advisory lock but no row locks) |
| 6 | Insert the `calib_diag_run` row (`is_current = false`), then the unit, unit-curve, pattern and finding rows | in |
| 7 | Clear `is_current` on the earlier run of the experiment and set it on the new one | in |
| 8 | Prune the detail rows of runs older than the latest two, and set `details_pruned = true` on their run rows (design note, decision 8) | in |
| 9 | Commit | commit |

Any error in steps 4 to 8 rolls the whole transaction back and then writes the failed run row in a short second
transaction, so a failure never leaves half a run. (Convention.)

## 5. From a report to the tables (Shown for the columns; the mapping is the proposal)

| Table | Built from | Notes |
|---|---|---|
| `calib_diag_run` | the run metadata and `input_hash`, the three fingerprints, `rule_version`, `report_version`, `engine_version` (the package version), `thresholds_hash`, `available` (as `available_json`), the experiment-level `strategy` (as `strategy_json`), `n_units`, `n_curves`, `seconds`, `trigger`, `source_job_id` | `status` ok or failed; `error` for failed |
| `calib_diag_unit` | `report$units[[k]]`: the unit key (`method/group/job`), `method`, the group id (null when the unit is `ungrouped`, because the column is a uuid), `job_id`, the plate count, and the unit's layer 3 content as `detail_json` | One row per unit |
| `calib_diag_unit_curve` | the unit-to-curve map (`curve_id`, plate, method, antigen, feature, source) from the fit units | `curve_id` references `curve_lookup` |
| `calib_diag_pattern` | `report$patterns$eval` (`unit, curve_id, pattern, level, evidence_json, reason, needs_missing, assess`) plus `evidence_label` (A8) | One row per unit and pattern, plus one per fired curve; the table's unique index is on (run, unit, pattern, curve or none) |
| `calib_diag_finding` | `report$findings` (`unit, finding, severity, message, evidence, action, card`) plus `short_message` from `finding_map.yaml` | The experiment-level findings use the unit `(experiment)` |
| `calib_diag_rules`, `_card`, `_topic` | the thresholds, the finding map and pattern keys, the 19 cards and the generated topics of the installed package | Written once per rule version (A9) |

`not_assessed` rows are written like the others: the design note's rule is that "not assessed" is never silence.

## 6. Staleness and the app (A10)

The package's skip test is exact: `input_hash` of the stored run equals the hash computed now. The app has to decide
the same thing to show "not current" and hide old rows, and it installs no `curveRpatterns` (decision 19).

| Option | How the app decides | Cost |
|---|---|---|
| a | The app installs `curveRpatterns` for the hash only | Reverses decision 19 in part; the app then needs the package pinned again |
| b | The worker also stores, with the run, what the app can compare **without** the package: the latest `created_at` among the experiment's fits and the latest settings change. The app compares them with its own query: stale when either is newer than the run, or the `rule_version` of the run is not the latest published | No new package in the app; the app's rule is slightly looser than the exact hash (it can call a run stale after a change that left the findings the same). Needs two columns on `calib_diag_run`, which is a curveRcore schema release |
| c | A SQL function or view in curveRcore computes the same stamps | One definition, no package in the app, but the schema and the R code must agree on the definition (a test can check it) |

Recommendation: **b**, because the app's job is a warning, and "possibly stale" is safe where "wrongly current" is not.
The exact hash stays the worker's skip test. This needs a decision before the writer is built, because it adds columns
to a table that no one writes yet.

## 7. What changes in the other repositories

| Repository | Change |
|---|---|
| `curveRcore` | Only if A10 chooses b or c: two columns or a function in the snapshot, a minor release, the generated migration |
| `i-spi-compute` | `patterns` job type: the API and client accept it, a worker script calls `fit_diag_run()` (design note, section 6); the second queue key; the pin moves to the new release. A fit job enqueues one patterns job per experiment it touched |
| I-SPI | The app reads the stored run (the report-shaped list of design note section 2), shows the staleness warning, and keeps its own copy of the engine until the stored rows are relied on; the recompute button |
| The deployment repository | After the worker image is rolled; not part of this work |

## 8. Tests and how the build is checked

| Test | What it shows |
|---|---|
| Pure tests of `fit_diag_tables()` | The row frames for the saved frames: columns, types, the `ungrouped` case, `not_assessed` rows kept, the `(experiment)` findings, null group ids |
| Scratch PostgreSQL (the CI service and the curveRcore snapshot, as now) | A run writes the five tables; a second identical run is `skipped_unchanged`; `force` writes again; a refit and a settings change each make the next run write; the earlier run loses `is_current`; the detail rows of the third-latest run are pruned and its run row stays with `details_pruned`; a failed run leaves the previous current run in place |
| Two connections | A second run started while the first holds the lock waits and then skips, and never leaves two current runs |
| Rules | `fit_diag_publish_rules()` twice writes once; a changed card with the same `rule_version` stops with an error |
| Schema | `schema_uses()` declares the written tables and columns; `check_schema()` passes on both curveRcore versions; the negative test still fails when a written column is removed |
| **Equivalence** | On the six saved experiments of projects 17 and 50 used for 0.1.0: the rows read back from a run equal the frames of `fit_diag_report()` (sorted, with floating-point noise of 1e-12 or less allowed) |
| Masking test | Unchanged; the new text and tests pass it |

## 9. Risks

| Risk | Handling |
|---|---|
| A long run inside one transaction | It holds an advisory lock only; the fetch reads and the engine is the cost (seconds, design note section 1). The write step is short. If this proves wrong, the lock can be held across two transactions |
| The fits stamp misses a change | A4's tests include a refit and a mask save; `force` and the recompute button are the fallback |
| A card edit without a version change | A9's content hash stops the run with an error instead of mixing card texts in one rule version |
| Exporting too early | A1's small surface; the rest stays internal until a caller needs it |
| Rows too large (`detail_json`) | Size is a Hypothesis in the design note; retention keeps two runs; measure on the six experiments before the worker is switched on |

## 10. Build order

Each row is one pull request on `curveRpatterns` unless noted.

| # | Content | How it is checked |
|---|---|---|
| 0 | Decide A1 to A11 (this note); curveRcore release first if A10 needs columns | The owner's decisions |
| 1 | `fit_diag_stamps()`, `fit_diag_input_hash()` and the public names `fit_diag_report()`, `fit_diag_rule_info()`, `fit_diag_severity()` (exports and `NAMESPACE`, help pages, `_pkgdown.yml`) | The equivalence check on the report; the exports test |
| 2 | `fit_diag_tables()` and its pure tests | Section 8, first row |
| 3 | `fit_diag_publish_rules()` and the writer (`fit_diag_run()`) with the scratch-database tests and the `schema_uses()` additions | Section 8, rows 2 to 5 |
| 4 | Release 0.2.0 (A3): `NEWS.md`, the tag, the release; then the `i-spi-compute` pin and the `patterns` job type | As for 0.1.0 |

## 11. Not in this release

The `patterns` job type and the second queue key (compute), the app reading stored results, the recompute button and
the queue summary, the guide and the Quarto book (see A3), and anything that changes a card's text.
