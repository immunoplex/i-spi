# curveRpatterns: the public functions and the writer of stored results — design note

Status: **decided and built** (section 2: every decision was made; section 13 records what was built, what changed on the way, and the state on 2026-12-15). Sections 1 to 12 are the design as decided; where the build differs, section 13 says so. It follows
[`pattern_characterisation_worker.md`](pattern_characterisation_worker.md) (sections 2, 5 and 6, which settled
*what* is stored and *when*) and [`curverpatterns_v0.1.0_plan.md`](curverpatterns_v0.1.0_plan.md) (which built
the package up to 0.1.0). This note says *what the package exports*, *how a run is written* and, above all,
**what the stored diagnostics are keyed by**, so that the compute worker can store the results and the app can read
them. Evidence labels: **Shown** (read in the code or the schema for this note), **Supported**, **Hypothesis**,
**Convention**.

**The rule this note is built on (the basis rule).** *Every fit diagnostic is about one `curve_id` of the
`curve_lookup` table, and about one method of that curve. Nothing is stored at a broader grain than that, and
nothing recreates the lookup.* This replaces the fit-unit grain of the earlier design note (section 2, decision B1).
Moving away from `curve_id` as the basis is a major act: it must be declared in the `curveRcore` contract, shows in a
failing test, in the NEWS and in the version number (section 7).

The division of labour follows `curveRcore`: the package provides **resources and functions**; **the worker
orchestrates** (it opens and ends the transaction, decides when to skip, and calls the parts in order). No function
of the package begins, commits or rolls back a transaction.

## 1. Where things stand (Shown)

| Item | State |
|---|---|
| `curve_lookup` | 15 columns: `curve_id`, `project_id`, `study_accession`, `experiment_accession`, `plateid`, `plate`, `nominal_sample_dilution`, `feature`, `antigen`, `source`, `wavelength`, `created_at`, `masked`, `mask_reason`, `multiplate_group_id` |
| Fits per curve | `calib_fit` is keyed by (`curve_id`, `method`, `model_name`); `method` is `frequentist` or `bayesian`. One `curve_id` can have both |
| Exported by `curveRpatterns` 0.1.0 | `fit_diag_fetch`, `schema_uses`, `check_fetch_schema`, `cards_docs_build` (four functions) |
| Not exported | the findings builder (`fit_diag_build`, `fit_diag_severity`, `fit_diag_weak_standard_summary`), the pattern engine (55 functions in `R/engine.R`) and the fingerprint functions. A worker cannot call them without `:::` |
| What the engine computes today | **Per fit unit** (method, multiplate group, job), which spans many curves. `fit_diag_build(d)` returns `units`, `findings` (per unit, plus the unit `(experiment)`; **no `curve_id`**; plate ids appear only inside the text), `strategy`, `available`, `run`, `patterns` and `weak_standard`. `patterns$eval` has a unit row for each of the 19 patterns plus rows for **fired curves only** |
| Detectors | 19. **Eight** compute a result for every curve through `.pe_agg()` (P4, P9, L4 to L8, L10); `pattern_evaluate()` then keeps only the fired curves. **Eleven** (P1 to P3, P5 to P8, L1 to L3, L9) give a unit-level result only |
| The stored tables today | ten tables in the curveRcore 0.15.x snapshot (schema 0.9.x): `calib_diag_run`, `_unit`, `_unit_curve`, `_pattern`, `_finding` and the card library `calib_diag_rules`, `_card`, `_topic`. They are in production **empty**; nothing writes to them. `calib_diag_unit` and `calib_diag_finding` have no `curve_id`; `calib_diag_unit_curve` copies five columns of `curve_lookup` |
| The contract today | `calib_contract.R` does not state the basis: it mentions `curve_id` once, in an example. 18 of the 46 tables carry `curve_id`; 8 declare a foreign key to `curve_lookup`; 9 carry `curve_id` with **no foreign key found** in the snapshot (`calib_param`, `calib_loo`, `calib_gate`, `calib_hyperparam`, `calib_draws`, `calib_fit_diag`, `calib_standards`, `calib_blanks`, `calib_recalc_flag`; not checked whether that is deliberate). **No test guards the basis** |
| Fingerprints | `fits_fingerprint(stamps)`, `settings_fingerprint(settings)`, `pattern_rules_fingerprint()` and `pattern_input_hash()` exist and take plain data. **No code produces the `stamps` frame** |
| Change stamps in the schema | `calib_fit`, `calib_standards` and `calib_samples` carry `created_at` and `job_id`; `calib_settings` carries `updated_at`; settings are a cascade of rows (project, study, experiment, feature, antigen) |
| Worker and app | the worker pins `curveRpatterns` 0.1.0 and does not call it; the app keeps its own copy of the engine and shows the cards only when switched on. **(Design-time state; superseded, see section 13.)** |

## 2. Decisions (all made)

### 2a. The basis (decided on the owner's instruction)

| # | Decision | Choice | Consequence |
|---|---|---|---|
| B1 | The grain of a stored diagnostic | **One row per (`curve_id`, `method`) per run**, referencing `curve_lookup`. The lookup's attributes (plate, antigen, feature, source, wavelength, group) are **never copied**; readers join on `curve_id` | `calib_diag_unit` and `calib_diag_unit_curve` are dropped. Nothing is keyed by fit unit, group or experiment |
| B2 | Facts that belong to a whole fit group or the experiment (a sampler problem, plates in a pooled fit that are not exchangeable, mixed response scales) | **Copied onto every member curve, with a `basis` column**: `curve` (computed for that curve), `fit group` (the curves fit together: same method, multiplate group and fit job) or `experiment` | Readers need only a join on `curve_id`. Group facts are repeated on each member row |
| B3 | How `curveRcore` states and enforces the basis | **A grain declared for every table in the contract, a failing test, and documentation** | Section 7 |
| B4 | The 19 detectors in 0.2.0 | **The 8 per-curve detectors give a `curve` row for every curve** (not only fired ones). **The 11 unit-level detectors are copied onto each member curve with basis `fit group`**; each becomes a true per-curve rule in its own later release, with the owner reviewing its card | No detector logic and no card text changes in 0.2.0. The rule version does not change |
| B5 | The run header | **Stays, as metadata only**: one row per evaluation (hash, versions, status, error, timing, the stamps). It holds no finding or pattern result | The contract declares it an explicit exemption with that reason. `is_current`, retention and failed runs hang on it |
| B6 | The layer 3 detail | **A `detail_json` on each (curve, method) row**: the curve's own slice plus a copy of the group-level part | Rows are self-contained and larger; the size check of section 8 decides before the worker is switched on |
| B7 | The `curveRcore` release | **0.16.0, marked as a contract change in `NEWS.md`** (the basis rule, the reshaped tables, the migration, the four stamp columns). It comes **first** | Supersedes A13's "small" and A14's 0.15.3. The move of the older schema help notes (decision 38) shifts from 0.16.0 to **0.17.0**. `curveRpatterns` 0.2.0 requires `curveRcore (>= 0.16.0)` |

### 2b. The package and the writer

| # | Decision | Choice | Consequence |
|---|---|---|---|
| A1 | How much to export | **A small, deliberate surface.** The 55 detector and context functions stay internal | 18 exported functions (section 3): the four of 0.1.0 and 14 new ones |
| A2 | Who runs an experiment's evaluation | **The worker orchestrates; the package gives the parts**, as `curveRcore` does. **No transaction management in the package** | There is no `fit_diag_run()`. The worker owns the transaction, the order of calls and the skip rule (section 4) |
| A2b | Which write parts the package provides | **Row builders, insert helpers, promote and prune helpers** | `fit_diag_tables` (pure), `fit_diag_insert_run`, `fit_diag_publish_rules`, `fit_diag_promote_run`, `fit_diag_prune`, `fit_diag_record_failure`. Each runs on the connection it is given |
| A3 | Release number | **0.2.0 for this work**; the guide book moves to a later minor | The guide edition label follows the package version (decision 24). Decision 25 is amended |
| A4 | The fits stamp | Per table (`calib_fit`, `calib_standards`, `calib_samples`): **row count, `max(created_at)` and the number of distinct `job_id`**, for the experiment's curves | A refit inserts rows with a new `created_at` and `job_id`; removing rows changes the count (Hypothesis: a refit never rewrites rows in place) |
| A5 | The settings fingerprint | The **resolved settings only** (feature, antigen, parameter, value) | Who set a value and when stay in the detail but do not change staleness |
| A6 | Concurrent runs for one experiment | **`fit_diag_lock()`**, a transaction-level advisory lock on a hash of project, study and experiment, **plus** the partial unique index on `is_current` | The package defines the key once; the worker calls it after it begins its transaction |
| A7 | A failed evaluation | **A `calib_diag_run` row** with `status = 'failed'`, the error, `is_current = false`; **the previous current run stays current** | `fit_diag_record_failure()` writes it in a second short transaction. A fetch that returns no fits is a failure, not "no findings" **(Changed in the build: an experiment with no fits is skipped, no run header is written and the job still completes; see section 13.)** |
| A8 | `evidence_label` of a pattern row | **The card's evidence labels on every pattern row**, in the standard order | Equals `calib_diag_card.evidence_labels` for that rule version |
| A9 | Publishing the card library | **Idempotent: `fit_diag_publish_rules()` inserts the rows of the installed `rule_version` if absent; if rows exist but their content hash differs, it stops with an error** | A card or threshold edit must come with a new rule version |
| A10 | How the app judges a run stale | **The run stores plain stamps and the app compares them**, with no package in the app (decision 19 stands) | The app calls a run stale when a stamp differs (A12) or its `rule_version` is not the latest published. Looser than the hash |
| A11 | How rows are written | **DBI on the connection the worker passes in**, parameterised statements | Decision 36 is about the schema and does not apply to result rows |
| A12 | What the run stores for the app | **Latest time and row count, for the fits and for the settings**: `fits_latest_at`, `fits_row_count`, `settings_latest_at`, `settings_row_count` on `calib_diag_run`, nullable | The app calls a run stale when **any of the four differs** from what it reads now |
| A13 | Order | **The `curveRcore` release comes first** | Its number and scope are B7 (A14, 0.15.3, is superseded) |

## 3. The public surface (18 functions)

Four exist in 0.1.0. Fourteen are new. All are documented and tested (section 8). Everything else stays internal.

| Function | Kind | Does |
|---|---|---|
| `fit_diag_fetch(con, project, study, experiment)` | reads | Unchanged: the 19 frames for the engine |
| `fit_diag_settings(con, project, study, experiment)` | reads | **New.** The resolved settings frame, so the skip test does not need the full fetch |
| `fit_diag_stamps(con, project, study, experiment)` | reads | **New.** The fits stamp of A4 and the four figures of A12 |
| `fit_diag_input_hash(stamps, settings)` | pure | **New.** The three fingerprints and `input_hash` |
| `fit_diag_rule_info()` | pure | **New.** The rule version, report version, package version and thresholds hash |
| `fit_diag_report(d, scope, patterns)` | pure | **New.** The current `fit_diag_build()` under its public name |
| `fit_diag_severity(report)` | pure | **New.** The overall severity of a report |
| `fit_diag_tables(report, run_meta)` | pure | **New.** The row frames of the run header and the four per-curve tables (section 5): it **expands** the unit-level results onto the member curves by B2 and B4 |
| `fit_diag_lock(con, project, study, experiment)` | writes (lock) | **New.** The advisory lock of A6, inside the caller's transaction |
| `fit_diag_current_run(con, project, study, experiment)` | reads | **New.** The current run row, for the skip test |
| `fit_diag_publish_rules(con)` | writes | **New.** The card library of A9 |
| `fit_diag_insert_run(con, tables)` | writes | **New.** Writes the header and the four per-curve tables of one run, `is_current = false`; returns the `run_id` |
| `fit_diag_promote_run(con, run_id)` | writes | **New.** Makes the run current and clears `is_current` on the earlier run of that experiment |
| `fit_diag_prune(con, project, study, experiment, keep = 2)` | writes | **New.** Deletes the per-curve rows of runs older than the latest `keep` and sets `details_pruned = true` on their run rows (decision 8) |
| `fit_diag_record_failure(con, project, study, experiment, error, run_meta)` | writes | **New.** The failed run row of A7 |
| `schema_uses()`, `check_fetch_schema()`, `cards_docs_build()` | | Unchanged, except that `schema_uses()` also declares everything the writers write |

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
usually stops at step 4. Any error in steps 5 to 9 rolls back the whole transaction, so a failure never leaves half a
run. (Convention.)

## 5. The stored tables (the reshape of the ten tables; Shown for the columns that exist, the rest is the decision)

Every diagnostic table is keyed by **(`run_id`, `curve_id`, `method`)** and has a foreign key from `curve_id` to
`curve_lookup(curve_id)` (`ON DELETE CASCADE`) and from `run_id` to `calib_diag_run` (`ON DELETE CASCADE`). `method` is
checked to be `frequentist` or `bayesian`. No table stores a column of `curve_lookup`.

| Table | Grain | Columns |
|---|---|---|
| `calib_diag_run` (header, **metadata only**, B5) | one per evaluation of an experiment | as today (`run_id`, project, study, experiment, `is_current`, `created_at`, `status`, `error`, `seconds`, `input_hash`, the fingerprints, `rule_version`, `report_version`, `engine_version`, `thresholds_hash`, `available_json`, `n_curves`, `source_job_id`, `trigger`, `details_pruned`) **plus** the four stamps of A12. Dropped: `n_units`, `strategy_json` (the strategy is stored per curve, below) |
| `calib_diag_curve` | one per (`run_id`, `curve_id`, `method`): **every curve that was evaluated appears, even with no finding** | `fit_job_id` (the fit the diagnostics describe), `is_fallback`, `basis_group_size` (how many curves share its fit group), `detail_json` (B6: the curve's slice plus the group part) |
| `calib_diag_pattern` | one per (`run_id`, `curve_id`, `method`, `pattern`): 19 rows per evaluated curve and method | `basis` (`curve` or `fit group`, B4), `level`, `evidence_label` (A8), `evidence_json`, `reason`, `needs_missing`, `assess` |
| `calib_diag_finding` | one per (`run_id`, `curve_id`, `method`, `finding`) | `basis` (`curve`, `fit group` or `experiment`), `severity`, `message`, `evidence`, `action`, `card`, `short_message` |
| `calib_diag_action` | one per (`run_id`, `curve_id`, `method`, `priority`, `action`) | `why`, `basis`. This is the experiment's **strategy** (a consequence of B1 and B2: a table of actions at fit-group and experiment level is expanded onto the curves like the findings) |
| `calib_diag_rules`, `_card`, `_topic` | one per rule version (and card or topic) | **Reference tables of the card library**, keyed by `rule_version`: an explicit exemption from the basis rule (section 7) |
| Dropped | `calib_diag_unit`, `calib_diag_unit_curve` | Nothing is keyed by fit unit, and the unit-to-curve map was a copy of five columns of `curve_lookup` |

**How a report becomes rows (`fit_diag_tables()`; Convention).**

| Source in the report | Becomes | `basis` |
|---|---|---|
| a pattern result of one of the 8 per-curve detectors for a curve | a `calib_diag_pattern` row for **every** curve, any level (`pattern_evaluate()` gains an option to keep all curves instead of fired ones only; no detector logic changes) | `curve` |
| a pattern result of one of the 11 unit-level detectors | the unit's result copied to each member curve | `fit group` |
| a finding made for a fit unit | the finding copied to each member curve of the unit | `fit group` |
| the experiment-level finding `scale-mixed` | copied to every evaluated curve of the experiment | `experiment` |
| the experiment-level finding `bayes-fails-freq-passes`, which names its curves | only the named Bayesian curves | `curve` |
| a strategy row | to each curve it applies to, like the finding it comes from | the basis of that finding |
| the unit's layer 3 content | `detail_json` of each member curve: the curve's own slice and the group part | |

`not_assessed` rows are written like the others: the design note's rule is that "not assessed" is never silence.
A finding that today names plates only inside its text stays `fit group` in 0.2.0; making such findings curve-level
follows the detector work (B4).

## 6. Staleness (A10 and A12)

| Who | Test | Exact? |
|---|---|---|
| The worker (skip test) | the stored `input_hash` equals the hash computed now (`fit_diag_input_hash`) | Yes |
| The app (warning, hide old rows) | any of the four stored stamps differs from what the app's own query reads now, or the run's `rule_version` is not the latest published | No: it can call a run stale after a change that left the findings the same, and it can miss the cases below |

Cases the app can miss: a change that leaves all four figures equal, for example a fit row replaced by another with
the same creation time (not expected, Hypothesis), or a settings value changed in place with its `updated_at`
unchanged (the settings writers set it). The worker's hash and the recompute button are the fallback; the tests of
section 8 try a refit, a mask save, a settings change and a settings deletion.

## 7. The basis rule in the `curveRcore` contract (B3, B7)

The rule is stated once in the contract and guarded by a test. It is the first thing the `curveRcore` 0.16.0 release
adds.

| Part | What it is |
|---|---|
| The statement | At the top of the contract help, the README and `CONTRIBUTING.md` of `curveRcore`: *`curve_id` of `curve_lookup` is the basis of every per-fit result; a per-fit table is keyed by it (and by `method` where a curve has more than one fit); nothing is stored at a broader grain and nothing copies the lookup* |
| The declaration | `calib_contract.R` declares the **grain of every one of the 46 tables**: `curve` (it carries `curve_id`), `curve_method`, or an **exemption with a stated reason** (run header, reference table, ledger, settings, raw assay tables, and so on). For each table of grain `curve` it also records whether a foreign key to `curve_lookup` is declared |
| The test | `test-calib_contract.R` fails when: a table of the snapshot has **no declared grain**; a table declared `curve` or `curve_method` lacks `curve_id` (or `method`); a table's `curve_id` loses a foreign key the declaration records; a table copies a column of `curve_lookup`; or a declared grain changes without the declaration changing in the same commit |
| The 9 tables with `curve_id` and no foreign key found | Recorded as **`fk: none today`** with a note, so the gap is visible and any change to it shows in the diff. Adding the foreign keys is a separate change (it needs a check of production data first) and is not part of this release |
| The change process | Changing a declared grain, or adding an exemption, means editing the declaration in a reviewed commit, a **"Contract change" section in `NEWS.md`** and a version number that marks it (decision 32: a breaking change is marked) |

The reference tables (`calib_diag_rules`, `_card`, `_topic`), the run header, the ledger (`schema_migrations`), the
schema help and the settings tables are the exemptions this release declares, each with its reason.

## 8. What changes in the other repositories

| Repository | Change |
|---|---|
| `curveRcore` | **First:** release **0.16.0**, marked as a contract change (B7): the basis statement, the grain declaration and its test, the reshaped diagnostics tables and the four stamp columns in the snapshot, the generated migration for production (the old tables are empty, so dropping and recreating them loses no data; the script says so), schema 0.10.0. The move of the older schema help notes shifts to 0.17.0 |
| `curveRpatterns` | 0.2.0 (section 10); `DESCRIPTION` requires `curveRcore (>= 0.16.0)` |
| `i-spi-compute` | the pin moves to curveRcore 0.16.0 and curveRpatterns 0.2.0 (the pull request that pinned 0.1.0 is the model); then the `patterns` job type: the API and client accept it, a worker script runs the sequence of section 4 (design note, section 6), the second queue key. A fit job enqueues one patterns job per experiment it touched |
| I-SPI | the app reads the stored rows **per curve** (strip and overview are per plate and curve already), runs its own stamp query for A10, shows the warning, the recompute button. **Changed by the owner on 2026-12-15 (ONE PATH): the app does not keep its own copy of the engine; it computes nothing and reads stored rows only (section 13).** |
| The deployment repository | After the worker image is rolled; not part of this work |

## 9. Tests and how the build is checked

| Test | What it shows |
|---|---|
| Contract tests (`curveRcore`) | Section 7: every table has a declared grain; the curve tables carry `curve_id` and the recorded foreign keys; the diagnostics tables are keyed by (`run_id`, `curve_id`, `method`); no table copies a `curve_lookup` column; a changed grain without a changed declaration fails |
| Pure tests of `fit_diag_tables()` | The expansion: a unit of three curves gives three rows per finding and 19 pattern rows per curve; the `basis` of each source; `scale-mixed` on every curve; `bayes-fails-freq-passes` only on the named curves; `not_assessed` rows kept; A8's labels. `fit_diag_input_hash()`: equal inputs give equal hashes; each of the three parts changes it |
| Scratch PostgreSQL (the CI service and the curveRcore snapshot, as now) | Each helper inside a test-owned transaction: insert writes the header and the four tables; a `curve_id` not in `curve_lookup` is refused by the foreign key; promote clears the earlier current run; prune keeps the latest two; the failure row leaves the previous current run in place; a second current run for one experiment is refused by the unique index |
| The sequence of section 4 as a test | A small function in the test file plays the worker: an identical second run is skipped; `force` writes again; a refit, a mask save, a settings change and a settings deletion each make the next run write and change at least one stamp |
| Two connections | The second run for an experiment waits for the lock and then skips, and never leaves two current runs |
| Rules | `fit_diag_publish_rules()` twice writes once; a changed card with the same `rule_version` stops with an error |
| Schema | `schema_uses()` declares the written tables and columns; `check_schema()` passes on both curveRcore versions in CI; the negative test still fails when a written column is removed |
| **Equivalence** | On the six saved experiments of projects 17 and 50 used for 0.1.0: every pattern, finding and strategy row of `fit_diag_report()` appears on each of its member curves as section 5 says, and nothing else is written; read back from the database the rows equal the expansion (sorted, floating-point noise of 1e-12 or less allowed) |
| Size | The row count and bytes of one written run for each of the six experiments (the per-curve tables and `detail_json`), recorded in the pull request, before the worker is switched on |
| Masking test | Unchanged; the new text and tests pass it |

The worker's own tests cover the transaction, the order of calls and the failure path in its repository.

## 10. Risks

| Risk | Handling |
|---|---|
| Rows multiply (19 pattern rows per curve and method, group facts repeated) | The size check of section 9 on the six experiments, before the worker is switched on; retention keeps two runs; B6 can be revisited from the measured size |
| The expansion hides that a result is a group fact | The `basis` column on every pattern, finding and action row; the app labels group-level results |
| The reshape of tables that production already has | They are empty and unwritten; the generated migration drops and recreates them, and the script says so; the contract-change release number and NEWS section make it visible |
| The contract test is too strict for existing tables | The 9 tables without a foreign key are recorded as `fk: none today`, not forced; the exemptions are listed with reasons |
| A long evaluation inside one transaction | It holds an advisory lock only; the engine is the cost (seconds, design note section 1). If this proves wrong, the worker can hold the lock across two transactions; the package functions do not change |
| The stamps miss a change | Section 6's tests; the exact hash and the recompute button are the fallback |
| A card edit without a version change | A9's content hash stops the run with an error |
| The surface is larger than first proposed (18, not 12) | The engine and the detectors stay internal; the extra functions are the write and read parts the worker needs because it orchestrates |

## 11. Build order

Each row is one pull request in the repository named.

| # | Repository | Content | How it is checked |
|---|---|---|---|
| 1 | `curveRcore` | Release 0.16.0 (B7): the basis statement and the grain declaration for all 46 tables, the contract test, the reshaped diagnostics tables and the four stamp columns, the generated migration, the drift test, `NEWS.md` with the "Contract change" section | curveRcore's tests; the migration on a scratch database |
| 2 | `curveRpatterns` | `fit_diag_settings`, `fit_diag_stamps`, `fit_diag_input_hash`, `fit_diag_rule_info`, `fit_diag_report`, `fit_diag_severity` (exports, `NAMESPACE`, help pages, `_pkgdown.yml`); `pattern_evaluate()` option to keep every curve | The equivalence check on the report; the exports test |
| 3 | `curveRpatterns` | `fit_diag_tables` (the expansion) with its pure tests | Section 9, second row |
| 4 | `curveRpatterns` | `fit_diag_lock`, `fit_diag_current_run`, `fit_diag_publish_rules`, `fit_diag_insert_run`, `fit_diag_promote_run`, `fit_diag_prune`, `fit_diag_record_failure`, the sequence test, the `schema_uses()` additions | Section 9, rows 3 to 7 |
| 5 | `curveRpatterns` | Release 0.2.0: `NEWS.md`, the tag, the release | As for 0.1.0 |
| 6 | `i-spi-compute` | The pin to curveRcore 0.16.0 and curveRpatterns 0.2.0; then the `patterns` job type and its tests | The schema check; the image build |
| 7 | I-SPI | The app reads the stored rows and judges staleness (A10). **Done: pull requests 184 to 190 (section 13)** | Its own tests; a live read-only build on 17 stored experiments |
| Later | `curveRpatterns` | The 11 unit-level detectors become per-curve rules, one release each, with the owner's review of the card (B4) | The card's tests and the equivalence check |

## 12. Not in this release

The `patterns` job type and the second queue key (compute), the app reading stored results, the recompute button and
the queue summary, the guide and the Quarto book (they take a later minor version, A3), the move of the older
schema help notes (`curveRcore` 0.17.0, decision 38), per-curve rules for the 11 unit-level detectors, foreign keys on
the nine tables that have none, and anything that changes a card's text.

## 13. What was built, and what changed on the way (state 2026-12-15)

**Released.** `curveRpatterns` 0.2.0 to 0.5.0; `curveRcore` 0.17.1 (schema 0.11.1); `i-spi-compute` 1.9.0 to 1.11.0 (1.11.0 pins `curveRpatterns` 0.5.0); the current card library is rule version `cards-1.1`. The six `calib_diag_*` tables, the card library and the topics are live in production. The compute worker writes the stored results (the `patterns` job on the low-priority queue; `AUTO_PATTERNS_AFTER_FIT` is on in all four tiers). Projects 17, 50, 75, 100 and 105 are all current on `cards-1.1`.

| Item | Design said | Built (Shown) |
|---|---|---|
| Experiments with no fits (A7, step 6) | A fetch with no fits is a failure | **Option B (owner):** no placeholder row; the experiment is skipped, the job still completes; the reader says `no_fit` from `curve_lookup` and `calib_fit`. A failed fit leaves no `calib_fit` row, so it also reads `no_fit` |
| Unit-level results | Eleven detectors give a unit result only | Stored **once per fit group** in `calib_diag_group.group_json$patterns` (level, reason, needs_missing, assess, evidence). The only reviewed exception to the basis rule, keyed by `multiplate_group_id`, `method`, `fit_job_id`. Each curve carries only its own verdict (owner: **group banner**) |
| Settings in the stored run | Resolved settings only (A5) | Two lists in `calib_diag_rules.thresholds_json`: `settings$evaluation` (5 names) and `settings$fit` (23 names). Rule version `cards-1.1` |
| App and the engine (section 8) | The app keeps a copy of the engine until the stored rows are relied on | **Removed.** The app computes nothing; `pattern_engine.R` and `fit_diagnostics_findings.R` are deleted. The strip, overview, fit-diagnostics report and downloads, post-fit notice and the status line are rebuilt from stored rows |
| Recompute | A button | A forced `patterns` job (trigger `recompute`) sent through the compute API; the queue and its status are shown. Settings and mask saves show **STALE** and ask the user to confirm before a job is sent; there is no auto-queue after those saves. A fit's own patterns job is automatic |
| Card text and finding map | Not settled in sections 1 to 12 (the app read YAML copies) | **Read from the stored library** (I-SPI pull request 191): the cards from `calib_diag_card.card_json` and the finding map from `calib_diag_rules.finding_map_json` of the run's rule version, cached per rule version; a failed read is not cached. The YAML copies, the generator and their tests are deleted. The stored JSON equalled the YAML for all 19 cards and the 38 findings (order-insensitive compare). The Help notes of the cards are **not files either** (owner, 2026-12-15; see the next row) |
| Help notes of the cards (`patterns.<id>`, `patterns.index`) | Not settled | **Read when opened, no file copy and no file fallback** (the app needs the database for everything else): `help_entry_for_id()` asks a reader set in `app.R`, which reads `calib_diag_topic` for the latest published rule version, caches per rule version (the latest version is re-read every ten minutes), and shows no note when the read fails. The note's see-also links and references come from the stored card. The link to a note is drawn without a read. `help/pattern_notes` is deleted; the weak-standard literature notes stay as files; `docs/patterns.md` is a repository document and is unchanged |
| Backfill | A job for old experiments | None needed: an experiment reads "Not checked yet" until its fit is rerun or the user confirms a recompute |

**Reader facts the next person should know (Shown).**

- `jsonb` does not keep key order: table columns, the sampler list and evidence keys come back sorted by length and name. The reader restores the order from fixed column lists.
- Named vectors serialise as arrays, so `settings` and `gate_counts` lose their names in `group_json`; the names are recovered from `setting_prov`. A small package fix could store them with names.
- Per-plate table slices are cut by plate **name**, so two curves that share a plate name each carry all rows of that name; the reader takes each plate name's slice from its first curve.
- A fit job holds many fit groups. A curve's group is found through its `multiplate_group_id` from `curve_lookup`, not the first group of the job. (A bug of this kind was in the first reader and fixed before release.)
- Rows with basis `fit group` or `experiment` are copies of the unit-level result onto each curve; the reader folds them back to one per unit.
- The writer does not keep the engine's order of findings; the reader sorts by severity then name.
- A published library under one `rule_version` never changes; `engine_version` is left out of the comparison.

**Checks.** A live read-only parity check of the stored rows against the old live engine on 15 experiments (161,280 cells): 99.2 % the same level; the rest were the unit result spread over curves with no curve-level row, which is the group-banner decision. A live read-only report rebuild on all 17 stored experiments built the text, JSON and notice without error. **Not yet run:** in-browser rendering of the stored screens and the card text read from the library, a real fit finishing for the post-fit notice, and whether a mask save moves the stale stamp.

**Still open.** The rule version of a Help note is the latest published one, not the version of the run on screen (they differ only while a new version is being rolled out); `patterns.index` is stored but no screen links to it. The cards gate (`pattern_cards_enabled()`) was removed in 1.13.1. The 11 unit-level detectors becoming per-curve rules, foreign keys on the nine tables that have none, and the `param_data_type` constraint differences are as in section 12 and unchanged.
