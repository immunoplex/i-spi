# Pattern characterisation in the compute worker — design note

Status: proposal and build plan. Every question of the earlier lists is decided (table below).
The open questions (section 12: 37 to 40, 42 and 43) were raised by the last decisions, each with a
recommendation. Nothing in this note is built. It assumes the engine speed-up of v1.12.2
(merged). The build order and the checklist by repository are in sections 10 and 11.
Related: `docs/design/fit_diagnostics.md` (sections 8 to 12).

Evidence labels used for claims that need one: **Shown** (measured, or read in the code or
the repositories in this work), **Supported** (follows from documented behaviour, not tested
here), **Hypothesis** (not checked), **Convention** (a choice, not a finding). Section 13
lists what could not be verified.

**Architecture statement (owner).** `curveRpatterns` defines structure and methods and
**sends jobs** to the API and the worker tiers; the jobs fill the `calib_*` data contract
that curveRcore defines. The matching cards and diagnostics reach the I-SPI app like all
other data. curveRcore owns the schema, the migrations, the contract and the snapshot.

## Decisions made

| # | Decision | Choice | Consequence |
|---|---|---|---|
| 1 | Findings and patterns | Stored from one worker pass, under one run, in **separate tables** | The strip, tab and overview need no fetch of the 15 tables for layers 1 and 2 (section 5) |
| 2 | Shared engine | A new **curveR-suite package repository, `curveRpatterns`**, released and pinned like curveRcore, curveRbayes and curveRweights | The worker installs the tagged package; the app does not (19) (section 4) |
| 3 | Recompute | Automatic after each fit job **plus** a recompute button that calls the compute API (same API and key path as fit jobs) | A `patterns` script type in the client, API and worker (section 6) |
| 4 | Queue | A **second queue key** on the same workers, lower priority than fits | Fits first; the multi-key behaviour is checked before build (section 3) |
| 5 | Stale or missing rows | A **label warning** pointing to the queue; **no live computing in the app**; stale rows are **hidden** | The backfill must run before the app release is relied on (section 5) |
| 6 | Ownership of cards and logic | `curveRpatterns` owns the cards, detectors, finding map, thresholds, generator, help topics, evidence record, the guide and the website | A card revision is a package release plus a backfill; the app keeps only rendering (section 4) |
| 7 | Bundles | The stored tables are **additive frames**; **format number stays 3**; the manifest lists them | Existing readers must ignore unknown frames (section 8) |
| 8 | Retention | The **latest two runs** per experiment; the run row survives when its detail rows are pruned | Pruning is in the worker's write transaction (section 5) |
| 9 | Settings and staleness | A **settings change alone makes stored findings stale**; the settings fingerprint is part of `input_hash` | Section 5 |
| 11 | Where the new tables are defined | In the **curveRcore data contract and calib schema**, not a separate component; curveRcore releases first | curveRcore 0.15.0, schema 0.9.0 (section 5) |
| 14 | Who presses the button | **Users who can compute fits** | Reuses the Compute fits gating (section 6) |
| 15 | Queue summary | **A small summary beside the warning** | Specified, with the gaps it closes, in section 6 |
| 16 | Name | **`curveRpatterns`**, the suite's style | Used throughout |
| 17 | Version skew | Workers first and backfill, then the app; a newer run is shown with an information line, an older one hidden | Applies to the report format version under 19 (section 4) |
| 18 | Literature notes | Only the notes the cards cite move; ids unchanged | Published with the card library |
| 19 | App and card library | **Option B:** a card library in **reference tables of the contract**, written by the worker; the app **installs no `curveRpatterns`** and needs no curveRcore pin | The report file is split; layer 3 is stored per unit; topics come from a cache folder (section 4) |
| 20 | Where the schema lives | **The tested curveRcore `calib_schema.sql` is the single source of the schema.** A **drift test** compares a live or scratch database with it by introspection. A **migration generator** in curveRcore introspects an existing database, diffs it against the snapshot and **writes a migration script** that is read and run in `psql`: additive changes executable in one transaction, anything unsafe a marked REVIEW block or a refusal. A **round-trip test** builds a database from the previous release's snapshot, generates and applies the migration, and requires the drift test to pass. The hand-written migrations 001 to 017 stay as **history and templates for data backfills** under `inst/sql/history`; new schema changes are made by **editing the snapshot and releasing**; backfills are separate reviewed scripts versioned with the release. `i-spi-compute` keeps no migrations and runs curveRcore's checks in its CI | curveRcore 0.15.0 releases first; the generator is its largest item (first version: new tables and columns only); `R/calib_schema.sql` moves to `inst/sql` (section 5) |
| 21 | Quarto | Installed and fully used (book, site, Word, PDF) | CI installs it; a first-time setup guide and a one-chapter prototype come first (section 9.3) |
| 22 | Reference format | **BibTeX** | `guides/references.bib` (section 9.6) |
| 23 | Downloads | **Word and PDF**, after the fidelity sign-off, on a Downloads page and attached to the release | Section 9 |
| 24 | Guide numbering | The **package version**; v6 and v7 are the **first edition** | Change log (section 9) |
| 25 | Release split | **v0.1.0** (engine, cards, structure) and **v0.2.0** (guide and site) | Section 10 |
| 26 | Public repository | **Public repository and site**; **AGPL-3.0-or-later** | A pre-publication checklist (section 9.9) |
| 27 | One guide | **One Quarto book**, Part A upper end and Part B lower end, common chapter template, shared terms, references and card includes; stable anchors | The fidelity check follows anchors (section 9) |
| 28 | Licence, authorship, AI | **AGPL for everything, code and guide text. No AI as co-author or in trailers**; the repository has an `AI_USE.md` (the I-SPI structure) and the guide an AI use statement; **the owner holds all responsibility** | `CONTRIBUTING.md`, release checklist, a CI trailer check, the front matter and the Downloads page (section 9.12) |
| 29 | Appendices | **A and B one table each with an "applies to" column; C and D per part**; title "Curve quality control guide"; edition label = package version | Section 9.2 |
| 30 | Aggregated figures | Counts and ranges **may appear if study, antigen and analyte names are masked** | A masking list and rule tests with a private term list (section 9.9) |
| 31 | App schema help | A **reference table in the contract, `calib_schema_help`**, written by the worker; no hand-copied view in the app | Authored in curveRcore; in the 0.15.0 snapshot; the old notes move later (section 5, subsection 8; decision 38) |
| 32 | Contract versioning | Additive: minor. Breaking: marked, and major from 1.0.0. Images pin an exact tag, packages a minimum; 1.0.0 once the first dependents have declared their subsets | Section 5, subsection 10 |
| 33 | Baseline of a new schema | The **`calib_schema.sql` snapshot**; the `psql` how-to lives in **`i-spi-deployment`**; the snapshot, a history archive and `SHA256SUMS` are **attached to each curveRcore release** | A new install needs `curl` and `psql`, not R (section 5, subsection 7) |
| 34 | Source for scratch builds and installs | The **snapshot is the source** of the PostgreSQL schema; it **stands alone** (the five tables and a block of the prerequisite objects it references); existing databases reach it through the generated migration | Tests 1 to 4 (section 5, subsections 2 and 5) |
| 35 | Moving the migrations | An **ordinary commit** (files copied into `inst/sql/history`); **no `git filter-repo`**; the original history stays in `i-spi-compute`; the **source commit of each file is recorded** in the manifest | Section 5, subsection 6 |
| 36 | How SQL is applied | **Everything that changes a database goes through `psql`** (the snapshot load, the generated migration, the scratch build); R **reads** (introspection by DBI) and the generator **writes a script file** | The functions are `schema_status`, `schema_drift`, `schema_migration_sql`, `check_schema`; `migrate_schema()`, `adopt_schema()` and `build_scratch_schema()` are dropped (section 5, subsection 3) |
| 37 | Masking in the public guide | A general mention of an antibody class stays as a term; a class name that identifies one analyte is masked; counts below ten are written "fewer than 10"; the name of a published international reference standard stays, being neither a study, an antigen nor an analyte | The masking list and its rule tests (section 9.9) |
| 38 | The older schema help notes | They move **later**, in curveRcore 0.16.0 with an I-SPI minor; `calib_schema_help` is created in migration 018 and the notes of the new tables are authored from 0.15.0 | Section 5, subsection 8; keeps 0.15.0 smaller |
| 39 | Wording of the AI use statement | **The owner writes it later** (guide front matter, Downloads page, `AI_USE.md`); one fragment feeds all three places; the facts of section 9.12 are the starting point | Needed before v0.2.0 (the only open item of this list) |
| 40 | The snapshot's prerequisite block | **Superseded by decision 45.** The snapshot now holds the project tables of the core schema as well, so there is no separate block of stand-in definitions; what remains of the idea is the **order of loading** (schemas, then tables, sequences, functions, views, triggers) and the first scratch build, which confirms the order | Section 5; the `external` declarations of the contract remain only for the packages that read a subset |
| 41 | Migration 000 | **Dropped.** It existed only to create the five tables that no migration creates, so the chain of migrations could rebuild a database from empty. New databases load the snapshot and existing ones use the generated migration | Removes the "migrations alone cannot rebuild from empty" problem and the from-empty test (section 5) |
| 42 | Scope of the generator's first version | **Everything a functioning database needs, not only tables and columns:** tables, columns, **sequences** (including those behind serial and identity columns), column defaults, **constraints** (primary key, unique, foreign key, check, not null), indexes, views, **functions and triggers**, and the ledger bootstrap. Type changes, renames, drops, data backfills and changes that existing rows would violate stay REVIEW blocks or refusals, each added with its round-trip test when a release needs it | Section 4 (table and scope), the round-trip tests with seeded sequences, constraints and a trigger (section 5), the effort estimate |
| 43 | Who generates the script for each existing database | **The owner's workstation, or a CI job, with read-only access to the database's structure**; the operator runs only `psql`; the reviewed script is kept with the change record, outside git | Section 5, subsection 9; `i-spi-deployment` how-to |
| 45 | What the generator maintains | **All project tables, not only `calib_*`.** The generator maintains every table, sequence, constraint, index, view, function and trigger of the I-SPI project schemas (`madi_results`, `madi_lumi_users`, and `public.add_project_access_key()` that a project trigger calls), minus the retired objects of decision 46. The snapshot therefore holds the **whole project schema**: the core part starts from `i-spi-deployment/db/10_ispi_core.sql` and the calib part from the existing snapshot; the deployment files `10` and `20` are replaced by it | Sections 4 and 5; the effort of 0.15.0; decisions 34 and 40; decision 47 |
| 46 | Which sequences the snapshot carries | **Carried (accepted):** sequences of the calib tables (`calib_settings`, and `control_reference`, **confirmed** as a calib table), of `curve_lookup`, of the `xmap_*` tables **with a recorded last value** (`xmap_antigen_family`, `xmap_buffer`, `xmap_control`, `xmap_dilution_analysis`, `xmap_header`, `xmap_planned_visit`, `xmap_sample`, `xmap_standard`, `xmap_study_config`, `xmap_users` twice), and **`madi_lumi_users.projects_project_id_seq`**. **Retired (accepted):** all sequences of the `bayes_*` (6), `freq_*` (8) and `best_*` (6) tables, which means **their tables are not in the snapshot** and a new database does not get them; existing databases keep them until the owner drops them with a reviewed `psql` script. **Decided by the rule of decision 49:** everything else is retired | Section 5; the generator never drops |
| 47 | The files of the snapshot | **Two files, one release, one version line, one checksum manifest**: `calib_schema.sql` and `core_schema.sql`, loaded in that order. **Both are required and both are maintained, checked and drift-tested the same way**; the names only record where each part came from, not a difference in importance | Sections 4 and 5; `i-spi-deployment` documents two `psql` steps |
| 48 | Objects that go with the retired tables | List the **dependent views and functions from the catalogue**, remove the dead code references first (for example the `best_*` map in `db_functions.R`), and **carry nothing that only a retired table needs** | Build checklist (section 11) |
| 49 | The remaining sequences | **Rule: retire every sequence attached to a table that is not a place where the current app needs to store data or to refer to it.** Applied (section 5): `xmap_dilution_parameters` (only cloned and deleted, as an optional table), `xmap_standard_fits` (its one reader has no caller), `users_user_id_seq` (no use in the app), the seven unreferenced `xmap_*` sequences, `antigen_feature_settings_static_backup` are **retired**. The sequences of other applications' schemas (`madi_lumi_reader_outliers`, `madi_vendor_export`) are **outside this schema** | Section 5 |
| 50 | The snapshot's rule for `curve_lookup_real_project_chk` | **The system default for a new database: `project_id > 0`** (as in `15_fresh_install.sql`). Production's `project_id >= 16` is an **allowed difference**, listed in the generator's configuration and named in the script header; it is never silently ignored | Section 5a; the generator (section 4) |
| 51 | Live-only objects found by the first comparison (section 5a) | **Retired (all):** `xmap_study_config` (section 5b) and `xmap_dilution_analysis` (section 5c), `antigen_feature_settings` and its static backup, `sample_unmasked`, `madi_lumi_users.users`, and the 20 unreferenced objects (`tmp_*`, `dev_curves`, `db_*`, `mbaa_samples`, `curve_lookup_canon`, the other `*_unmasked` views and the unreferenced `xmap_*` tables). **Retired means not carried in the snapshot; nothing is dropped.** The two tables with data stay in existing databases, and a **dump of each, kept outside git, is taken before any drop**; whether the 251 differing `xmap_study_config` values are copied into the cascade is a separate decision. Judged by code that runs and by dependents in the catalogue, not by names or usage counts alone | Sections 5a to 5c; a later clean-up removes the dead worker functions, the app constant and stale comments |
| 52 | The `ispi_export` schema | **Stays outside the generator, the snapshot and the drift test**: an add-on for applications combined with the data-portal, defined by `i-spi-deployment/db/40_ispi_export.sql` | The generator's scope stays `madi_results`, `madi_lumi_users` and the one `public` function (decision 45); section 14, update |
| G | The guide and the website | The guide lives in `curveRpatterns`; the package's GitHub Pages site is its home, with a table of contents and a reference section of live links, cited and listed both ways | A separate workstream (section 9) |

Questions 10, 12 and 13 of the first list were checks, not decisions; they are in the test plan
(section 8) and the build checklist (section 11).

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
logic becomes one more: **`curveRpatterns`** (the name is decision 16). It owns the cards, the
detectors, the thresholds, the finding map, the evidence record, the documentation and the
tools that generate it, and (decisions G and 27, section 9) the QC guide, the reference list
and the website. The I-SPI app renders; it does not hold the logic. The worker installs
the tagged package and the app does not (decision 19): the app reads the contract tables,
so the rules cannot drift between them.

**Repository layout** (the same as curveRbayes and curveRweights, Shown):

| Path | Content |
|---|---|
| `DESCRIPTION`, `LICENSE` | "Part of the curveR ecosystem"; `License: AGPL (>= 3) + file LICENSE` (decision 26); Imports `curveRcore (>= 0.15.0)` (the table contract and the schema version, section 5), `jsonlite`, `yaml`, `DBI`; Suggests `testthat`, `knitr`, `rmarkdown`; `Remotes: immunoplex/curveRcore` |
| `NAMESPACE`, `R/`, `man/` | exported functions |
| `inst/cards/` | the 19 card YAML files and `finding_map.yaml` |
| `inst/help/patterns/` | the generated help topics (`patterns.<id>`, `patterns.index`); the worker publishes them to the card library table `calib_diag_topic` |
| `inst/help/literature/` | the literature notes that the cards cite, and only those (decision 18) |
| `R/fetch.R` (or `inst/sql/`) | the fetch queries of the 15 tables |
| `R/report.R`, `R/engine.R`, `R/thresholds.R`, `R/fingerprint.R` | report helpers and findings; detectors and evaluation; thresholds and versions; the input fingerprint |
| `R/cards_docs.R` | the documentation generator (the equivalent of `tools/cards_docs.R`), exported so the package tests call it |
| `tests/testthat/` | the engine, report and card tests moved unchanged, plus the documentation drift test |
| `vignettes/` | the pattern reference (generated from the cards), how a run is evaluated, the evidence labels, how to add or revise a detector |
| `guides/` (excluded from the installed package by `.Rbuildignore`) | the Quarto book project (one book, Part A upper end and Part B lower end, section 9), `_quarto.yml`, `references.bib`, the citation style file, shared fragments, the generated card fragments, the Word and Typst templates, `frozen/` (the two first-edition Word files), and the check tools |
| `.github/workflows/site.yaml` | builds the pkgdown site and the guides and deploys to GitHub Pages (section 9) |
| `NEWS.md`, `README.md`, `LICENSE` | as the sibling packages; **`LICENSE` is the AGPL-3.0-or-later text for the code and the guide text** (decision 28) |
| `AI_USE.md` | The statement of how AI was used, in the **structure of the I-SPI repository's `AI_USE.md`**: a summary table (tool, where used, where not used, accountability), what the assistant did, what people did, how output is verified, data and privacy, reproducibility and provenance, contact. All responsibility rests with the owner as author (decision 28, section 9.12) |
| `CONTRIBUTING.md` | The contribution and **commit rules**: no AI as co-author, no `Co-Authored-By` or `Generated with` trailer in any commit or pull request; the release checklist (section 9.12) |
| `.github/workflows/commit-trailers.yaml` | Fails a pull request whose new commits or description carry a `Co-Authored-By` or `Generated with` line (section 9.12) |
| `_pkgdown.yml`, `pkgdown/`, `docs/`, `.github/workflows/pkgdown.yaml` | the pkgdown site, built as curveRweights does; every exported or documented object is listed in the reference index (the curveRcore pkgdown check failed once on a missing entry, `POSTERIOR_NOISE_MAX`) |
| `release_curveRpatterns.sh`, `tag_curveRpatterns_vX.Y.Z.sh` | the release scripts: the first bumps the version and `NEWS.md`; the second checks the merged commit on `main`, tags, pushes the tag and creates the GitHub release from `NEWS.md`, never moving a tag (the pattern of `release_curveRbayes.sh` and `tag_curveRbayes_v0.9.2.sh`) |

**What moves** (the code is moved unchanged after v1.12.2, with its tests):

| Item | From | To |
|---|---|---|
| The findings engine (`.fd_unit`), strategy, the key-evidence names and the finding map | `src/fit_diagnostics_report.R` (split) | `R/report.R` (findings engine). The **text builders** (layers, notice, summary, LLM export, `.fd_card_md`) stay in the app (decision 19) |
| Detectors, contexts, evaluation, `pattern_cards()` | `src/pattern_engine.R` | `R/engine.R` |
| `PATTERN_THRESH`, `FD_THRESH`, `FD_WEAK_THRESH`, `PATTERN_RULE_VERSION` (now `cards-1.0`), `FD_REPORT_VERSION` (now `fit-diagnostics-report/3.0`) | the two files | `R/thresholds.R` |
| Cards and finding map | `src/help/patterns/` | `inst/cards/` |
| Documentation generator and its drift test | `tools/cards_docs.R`, `src/test-cards-docs.R` | `R/cards_docs.R`, `tests/testthat/test-cards_docs.R` |
| Generated help topics | `src/help/pattern_notes/` | `inst/help/patterns/` |
| Reference page | `docs/patterns.md` | generated by the package and published on its website (section 9) |
| The two QC guides (text parts, builders, checks) | the owner's `dev/curve_ends_guides/upper_guide_src` and `lower_guide_src` (not in the I-SPI repository) | the single book in `guides/` (section 9); only the converted parts, not the working folders |
| The guides' reference lists | `parts/08_sources.txt` of each guide | `guides/references.bib` (section 9) |
| Card tools of the round trip | the owner's `dev/curve_ends_guides/cards_tools` | retired once the guide pages include the card fields (section 9) |
| Fetch SQL for the 15 tables and the settings read | `calib_data_access.R`, `settings_cascade_access.R` (the parts used) | `R/fetch.R`, taking a DBI connection (the app passes its pool) |
| Input fingerprint | new | `R/fingerprint.R`, used by both sides |

**What the app keeps (decision 19).** The rendering, the glue and the text builders; it
installs no `curveRpatterns`:

| Stays in the app | Why |
|---|---|
| `card_strip.R`, `diagnostics_overview.R`, `fit_diagnostics_module.R` (the Shiny modules) | Interface code |
| The rehydration of stored rows into a report-shaped list | Reads the app's database pool |
| The **text builders** (layers, notice, summary, LLM export, card text rendering `.fd_card_md`, split out of `fit_diagnostics_report.R` into their own file) | They format stored rows and card library rows; the findings engine, detectors, fetch, strategy and fingerprint move to the package |
| A **card library reader** that reads `calib_diag_rules`, `calib_diag_card` and `calib_diag_topic` for the run's rule version | The card content reaches the app as data, like all other results (section 4, last subsection) |
| A **topic cache** that writes the rows of `calib_diag_topic` into a folder that the help registry reads at load (the registry's `HELP_CONTENT_DIRS` gains the folder) | The app shows the topics; the worker publishes them. Topic ids (`patterns.<id>`) are unchanged, so the links in the strip and the tab are unchanged. Whether the registry can reload from a folder that changes at run time is a Hypothesis |
| A test that the topic cache is built from the rows and the registry loads the 20 topics, that every title is non-empty, that every `see_also` and reference id resolves, and that the strip's "Help topic" link appears only for a topic that exists | Replaces the drift test, which moves to the package |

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
help topics are the other output; the worker publishes them to `calib_diag_topic` and the app loads them from there.

**How a card or threshold revision is released.**

| Step | Action |
|---|---|
| 1 | Edit the card, threshold or detector in the package; add tests for the new behaviour and the boundary cases |
| 2 | Regenerate the documentation and the guide fragments (`cards_docs()`); the drift test passes only when the generated files are committed |
| 3 | Bump `PATTERN_RULE_VERSION` (for example `cards-1.1`) and the package version; add the `NEWS.md` entry that names the sources and the guide pages that change |
| 4 | Release with the tag script; the website and the Word files of the guides rebuild |
| 5 | Pin the new tag in `worker.Dockerfile` and `build-worker.yml`, roll the workers, publish the new rule version (the card library rows), then run the backfill with `trigger = rule_change`; stored rows with the old rule version are "not current" until their experiment is re-run |
| 6 | Roll the app only if the rendering or the text builders changed; the card text reaches it from the published card library rows, with no app pin |

Each revision therefore costs a backfill, and the warning shows for experiments that have
not been re-run. Decision 17 covers the window between steps 5 and 6: workers first and backfill, then the app.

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

Each stored run records the rule version, the report version, the package version and a
hash of the thresholds. A threshold edited without a version bump is still detected by the hash.


### The card library in the contract, and no package in the app (decision 19)

The owner's question was why the app needs `curveRpatterns` installed at all if the contract
carries what matches each curve. The answer today is that the contract carries the
**results** but not the **card content** or the **code that formats results**. Decision 19
(option B): the static card library is stored in reference tables of the curveRcore
contract (`calib_diag_rules`, `calib_diag_card`, `calib_diag_topic`, section 5), written by
the worker when a rule version is published. The app reads them like any other `calib_*`
table and does **not** install `curveRpatterns`.

Facts that shaped it (Shown, from the code): the strip reads each card's title, In brief
line, first check, evidence labels and two notes at display time and renders the full card
with `.fd_card_md`; the report text, the notice, the LLM export and the overview read the
card list, the finding map, the key-evidence names (`FD_PATTERN_KEYS`) and the thresholds;
layer 3 and the report text are built in `fit_diagnostics_report.R`, one 1,605-line file
that holds the fetch, the findings engine (`.fd_unit`), the strategy and the text builders
together; the help registry reads topic files from directories at load.

| Consumer or item | How it works under decision 19 |
|---|---|
| Strip | Card rows of the run's rule version (`calib_diag_card`): title, In brief, first check, labels |
| Fit diagnostics tab, overview, notice | Text builders in the app read the stored rows and the reference rows (`calib_diag_rules`: finding map, key evidence names, thresholds) |
| "Full card text" | Rendered by the app from `card_json` |
| "Help topic" links and the help registry | The app writes `calib_diag_topic` rows (`body_md`) into a cache folder that the registry reads at load, and refreshes the folder when a newer rule version appears |
| LLM export | Layers 1 and 2, the cards and the thresholds from the rows; layer 3 from the stored `detail_json` |
| Offline or on-premises | Works while the database is reachable; no internet and no website needed |
| Version skew | The card text always matches the run, because the rows are chosen by the run's rule version. The remaining skew is the **report format**: the app's text builders must understand the run's `report_version`. Decision 17 applies to that comparison: a run in a newer format is shown with an information line, a run in an older one is hidden |
| Image and build | No package, no GitHub download at build, no curveR pin. The app image installs no curveR package today and calls none (Shown), so it needs no curveRcore either |
| Contract | Three reference tables (and `calib_diag_unit` for layer 3) in curveRcore 0.15.0, eight tables in all |

**Three consequences the owner accepted with option B:**
1. **The report file is split.** The text builders (layers, notice, summary, card text,
   LLM export) stay in the app, in their own file; the findings engine, detectors, fetch,
   strategy and fingerprint stay in `curveRpatterns`. This is a refactor of the file before
   the move (section 10, step 2).
2. **Layer 3 is served from stored detail.** The worker stores each unit's layer 3 content
   (`detail_json`) at the settings it saw. The *Build diagnostics report* button becomes a
   download of the stored run (Markdown, JSON, LLM export), not a live rebuild. A settings
   change makes the run stale (decision 9), so the detail never silently differs from the
   current settings.
3. **The topics reach the registry from a cache folder** built from `calib_diag_topic`, not
   from shipped files.

**Rejected options.**

| Option | Why not |
|---|---|
| A. Install the package in the app image only to read static card content | Needs a package install and a pin in the app image and a GitHub download at build; the app then depends on a second interface besides the contract |
| C. Show ids and short messages only, and link to the website for card text | Loses the full card text, the help topics and the LLM export in the app, and breaks offline use |

**What could not be verified:** the size of the stored layer 3 detail; whether the text
builders can be separated from the engine without shared helpers (`.fd_fmt`, `.fd_or` and
others sit in the same file; I did not count them); whether the help registry can load from
a cache folder that changes at run time; whether the worker can publish the rules inside
the normal run without an extra step; the role grants for the reference tables.

## 5. Stored results and the data contract

Both are stored from one worker pass, under one run id: the 19 pattern results and the fit
diagnostic findings that feed the report. Reasons (Supported): the patterns are derived
from the findings (`pattern_ctx` takes the unit's findings; the card map links each finding
to cards), so one pass shares the work and cannot produce two inconsistent halves; the app
needs no fetch for the strip, the tab or the overview; the exports can carry both.

The app does not install `curveRpatterns` (decision 19). Everything it needs about a run,
including the card text that matches the run's rule version, reaches it as rows of tables in
the curveRcore data contract, read like any other `calib_*` table. The tables are therefore
of two kinds: **result tables**, written for each run, and **reference tables**, written once
per published rule version.

### Tables (names and columns are proposals)

Result tables:

| Table | Grain | Columns |
|---|---|---|
| `calib_diag_run` | one per evaluation of an experiment | `run_id`, `project_id`, `study_accession`, `experiment_accession`, `is_current`, `created_at`, `status` (ok, failed), `error`, `seconds`, `input_hash`, `fit_fingerprint`, `settings_fingerprint`, `rule_version`, `report_version`, `engine_version`, `thresholds_hash`, `available_json`, `strategy_json`, `n_units`, `n_curves`, `source_job_id`, `trigger`, `details_pruned` |
| `calib_diag_unit` | one per fit unit | `run_id`, `unit`, `method`, `group_id`, `job_id`, `n_plates`, `detail_json` (the unit's layer 3 content as the engine built it: settings with provenance, sampler table, standard strength, per-plate tables) |
| `calib_diag_unit_curve` | one per curve in a fit unit | `run_id`, `unit`, `curve_id`, `plate`, `method`, `antigen`, `feature`, `source` |
| `calib_diag_pattern` | one per unit and pattern, plus one per fired curve | `run_id`, `unit`, `curve_id` (null for the unit row), `pattern`, `level`, `evidence_label`, `evidence_json`, `reason`, `needs_missing`, `assess` |
| `calib_diag_finding` | one per unit and finding (and `(experiment)`) | `run_id`, `unit`, `finding`, `severity`, `message`, `evidence`, `action`, `card`, `short_message` |

Reference tables (the **card library**, decision 19), written by the worker when a rule
version is published:

| Table | Grain | Columns |
|---|---|---|
| `calib_diag_rules` | one per published rule version | `rule_version`, `report_version`, `engine_version`, `published_at`, `thresholds_json` (every threshold with its value, source, label and status), `finding_map_json` (finding id, card ids, short message), `pattern_keys_json` (the key evidence name per pattern) |
| `calib_diag_card` | one per rule version and card | `rule_version`, `card_id`, `card_end` (upper or lower; built as `card_end` because `end` is a reserved word, section 14), `title`, `in_brief`, `summary`, `first_check`, `evidence_labels`, `assess`, `card_json` (the whole card: mechanisms with their labels, signature, rows, detector thresholds, references) |
| `calib_diag_topic` | one per rule version and help topic | `rule_version`, `topic_id` (`patterns.<id>`, `patterns.index`, and the literature notes the cards cite, decision 18), `title`, `category`, `body_md` |

Notes:
- **Separate tables for patterns and findings (decision 1).** Pattern rows are unit by
  pattern with a curve level and JSON evidence. Finding rows are unit by finding with text
  and no curve level (Shown: `add()` in `.fd_unit` records `unit`, `finding`, `severity`,
  `message`, `evidence`, `action`). A `kind` column would leave about half the columns empty
  in every row. The shared `run_id` keeps them consistent.
- **No curve id on a finding.** Any plate ids are inside the `evidence` text. A curve-level
  finding would need a code change in `.fd_unit`, which this design does not require.
- **`card` and `short_message`** are stored from `finding_map.yaml` at run time, so the text
  shown is the text the worker's rule version produced.
- **Layer 3 detail** is stored per unit as `detail_json` at the settings and provenance the
  worker saw (a consequence of decision 19, below). Size is not known (Hypothesis).
- **Strategy** (`.fd_strategy`, a small experiment-level table) is kept as `strategy_json`
  on the run row (Convention), enough for layer 1.
- **Reference tables and runs.** The app picks the card rows with the run's `rule_version`,
  so the card text always matches the run. A rule version stays in the tables as long as a
  retained run uses it (decision 8).
- **Keys and indexes.** `run_id` primary key; a partial unique index on (project, study,
  experiment) where `is_current`; result tables keyed by `run_id` plus the grain, with an
  index on `run_id`; reference tables keyed by `rule_version` plus the grain;
  `calib_diag_unit_curve.curve_id` as a foreign key to `curve_lookup` like the other
  `calib_*` tables (Hypothesis: delete behaviour to be chosen at build).
- **Replacement and retention (decision 8).** The worker writes a new run and its rows in
  one transaction, marks it current and clears `is_current` on the earlier run of that
  experiment. A failed run leaves the previous current run in place and records its error.
  The latest two runs keep their detail rows; the detail rows of older runs are deleted in
  the same transaction and their run row stays with `details_pruned = true`.
- **Publishing a rule version.** The worker script has a `trigger = publish_rules` mode (a
  `patterns` job with no curve work) that writes the three reference tables for the
  package's rule version if they are not there yet. A normal run publishes the rules it
  uses first, so no run can exist without its card rows (Hypothesis: one job type is enough;
  a separate publish step at the release is the alternative).
- **Two further tables in the 0.15.0 snapshot.** `schema_migrations` (id, kind, schema version, curveRcore version, snapshot SHA-256, source fingerprint, applied_at, applied_by) is the **ledger**: one row per snapshot load or applied generated script (section 5, subsection 4). `calib_schema_help` holds the **schema help notes** (section 5, subsection 8, decision 31). Neither is a diagnostics table, so the snapshot adds ten new tables in all.
- **Size.** About 19 pattern rows per unit plus fired curve rows; an experiment of a few
  hundred plates stays in the low tens of thousands of rows (Hypothesis, not counted). The
  card library is 19 cards and about as many topics per rule version.

### curveRcore owns the schema: the tested snapshot, the generator, the contract and the history (decisions 11, 20 and 31 to 36, 41)

The diagnostics tables above (eight, with the ledger and the schema help notes table, ten new
tables in the 0.15.0 snapshot) are part of the calib schema, defined in curveRcore
(decision 11). **Decision 20 (owner), as revised:** the **tested curveRcore `calib_schema.sql`
is the single source of the schema.**
1. A **drift test** compares a live or scratch database with the snapshot by introspection:
   tables, columns, types, defaults, nullability, keys, indexes, views and constraints.
2. A **migration generator** in curveRcore introspects an **existing** database, diffs it
   against the snapshot and **writes a migration script** that an operator reads and runs in
   `psql`, so that many databases are kept up to date from one source. It is conservative:
   additive changes are executable; anything it cannot do safely is a marked REVIEW block or a
   refusal, never applied silently.
3. A **round-trip test** builds a database from the previous release's snapshot, generates the
   migration to the new snapshot, applies it with `psql`, and requires that the drift test then
   passes.
4. The hand-written migrations 001 to 017 stay as **history**, and as **templates for data
   backfills** that no generator can derive, under `inst/sql/history` in curveRcore. New
   schema changes are made by **editing the snapshot source and releasing**, not by writing a
   new numbered file; data backfills and reference-data changes are separate reviewed
   scripts, named and versioned with the release.
5. **Migration 000 is dropped** (decision 41, below).

The snapshot is the source of the PostgreSQL schema for a new database and for scratch builds
(decisions 33 and 34); an operator without R gets it as a **release download**. **All SQL
changes go through `psql`** (decision 36): the snapshot load and the generated migration are
run with `psql`. R functions of curveRcore **read** the database through DBI for
introspection, and the generator **writes a script file**; none of them changes a database.
Dependents keep **no copy** of any schema file, and if curveRcore is not available, nothing
works, which is accepted.

**Migration 000, in two sentences.** It existed only to create the five tables that no
migration creates, so that the chain of migrations could rebuild a database from empty. New
databases now load the snapshot and existing ones use the generated migration, so the chain
never has to rebuild from empty, and 000 is not needed: **dropped (decision 41)**. This
removes the "migrations alone cannot rebuild from empty" problem, and the from-empty test that
needed it.

**What exists today (Shown, read in `curveRcore`, `i-spi-compute`, `i-spi-deployment`, the
app and the other repositories).**

| Observation | Source |
|---|---|
| The schema component is `calib_schema`, now **0.8.0** (the owner's "calib 8") | `R/release_manifest.R` |
| The canonical SQL is the hand-kept file `R/calib_schema.sql`: **22 tables**, 47 constraint lines, 2 index statements and 1 view; it records its own version in `madi_results.schema_version`. The file is in `R/`, which an installed package does not carry | `R/calib_schema.sql` |
| Contracts exist for some tables only: `weights_contract()` (62 rows, two tables), `point_estimates_contract()` (87 rows: `calib_controls` 35, `control_reference` 18, the estimate columns of `calib_standards` 34), `posterior_columns()` (12 columns of `calib_samples`). Each is a data frame (table, column, type, key, nullable, added_in, description) with an accessor and a validator, and no defaults, foreign keys, checks or indexes. **6 of the 22 tables have any coverage and 16 have none** | `R/weights_contract.R`, `R/point_estimates_contract.R`, `R/posterior_grid.R` |
| The migrations are the files `worker/migrations/002_*.sql` to `017_*.sql` plus the baseline `db/calib_schema_v1.sql`, which the migrations README lists as number 001, and an unnumbered `bayes_keying_migration.sql` (legacy, for the `bayes_*` tables). They are applied by hand with `psql`, as the table owner; each file is idempotent, and 011, 012 and 017 record a row in `schema_version` | `i-spi-compute` |
| **The migrations are not a complete history.** Five tables the worker writes (`calib_draws`, `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`) are created by none of them; the README says they are "defined in curveRcore's `R/calib_schema.sql`". **Migration 009 modifies `calib_draws` and migration 011 alters `calib_standards`**, so both need those tables to exist already | `worker/migrations/README.md`, `009_*.sql`, `011_*.sql` |
| The README also lists as prerequisites that no migration creates: `curve_lookup` (with `multiplate_group_id`), the `xmap_*` tables, the `*_unmasked` and `*_for_fit` views, `calib_settings`, `calib_settings_meta` and the `resolve_settings*` functions | `worker/migrations/README.md` |
| The only comparison with the contract found is the runtime version check `bf_check_schema()`; the worker's end-to-end scripts build a throwaway Postgres from the core DDL (`CORE_DDL`) and the migrations, by hand | `worker/backfill_point_estimates.R`, `worker/tests/e2e_*_pg.sh` |

**Inference** (**Hypothesis**; consistent with the above, not provable): the five tables were
added to the core file only, so they exist on the live database but a database built from
the migrations alone fails at 009; and no check compared migration SQL with the contract
because each migration was small and applied once by hand.

#### 1. What curveRcore will hold

| Path in curveRcore | Content |
|---|---|
| `inst/sql/calib_schema.sql` | **The snapshot, the single source of the schema**: the full current schema as hand-edited, tested SQL (section 2). Read with `system.file` by dependents; never copied |
| `inst/sql/history/NNN_name.sql` | The hand-written migrations moved from `i-spi-compute`: `001` (the baseline, moved from `db/calib_schema_v1.sql`) and `002` to `017`, unchanged. History, and templates for data backfills (section 6). The unnumbered legacy file is in `history/legacy/` |
| `inst/sql/history/MANIFEST.csv` | One row per moved file: id, file name, SHA-256, source repository, source path, **source commit** (decision 35). A test fails when a moved file differs from its recorded hash |
| `inst/sql/data/<release>_<name>.sql` | Reviewed **data scripts** versioned with a release: backfills and reference-data changes (settings catalogue rows) that no generator can derive. None is required by 0.15.0 (Hypothesis) |
| `inst/scripts/build_scratch_schema.sh` | Builds a throwaway database from the snapshot with `psql` (CI, tests, and `i-spi-compute`'s CI) |
| `inst/scripts/generate_migration.sh` | Wrapper for the generator: builds a scratch database from the snapshot with `psql`, calls `schema_migration_sql()` against the source database and the scratch one, and removes the scratch database |
| `R/` | The contract object (registry), the introspection code, the drift test, the generator and the read-only functions (section 3) |
| `calib_diag_SPEC.md` and the existing SPEC files | Updated to name the snapshot, not `R/calib_schema.sql` |

`R/calib_schema.sql` moves to `inst/sql/calib_schema.sql` and becomes the tested snapshot
(`R/` is not installed as files; `inst/` is).

#### 2. The snapshot: the single source, edited by hand and tested (decisions 33 and 34)

A new database, and every scratch build, uses `calib_schema.sql` as the **source** of the
PostgreSQL schema, and every existing database is brought to it by a generated migration. The
file is **edited by hand** when the schema changes, in the same pull request as the contract
object and the tests, and then released. It must **stand alone**.

**What the snapshot contains** (Shown: what the schema and the migrations reference):

| Part | Content |
|---|---|
| Calib objects | All tables of the current schema, in foreign-key order: the 22 existing tables **including the five that no migration creates** (`calib_draws`, `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`), the new diagnostics tables, the ledger and the schema help table; their constraints, indexes, sequences and the view `calib_controls_qc` |
| **Prerequisite objects it references**, as a clearly marked block | The schema file references `curve_lookup` (6 foreign keys, and a view joins it) and `xmap_header` (the view); the old migrations reference `curve_lookup`, `xmap_header`, `xmap_control`, `xmap_sample`, the views `sample_for_fit` (which migration 003 changes) and `control_for_fit`, and `resolve_settings` (counted by search; which are needed for the snapshot to load, and which appear only in comments, was not traced: Hypothesis). The block holds minimal, guarded definitions (`CREATE TABLE IF NOT EXISTS` with the columns the calib objects use) so the file loads on an **empty** database. A real install loads the core schema first, whose full definitions then win and the block creates nothing |
| Record rows | The last statements insert the `schema_version` row and a **ledger** row for the load (kind `snapshot`, schema version, curveRcore version, the SHA-256 of the file) |
| Header | `-- calib_schema 0.9.0`, the curveRcore version, "edit with the tests", and the rules below |

**Rules for editing it** (so that the generator can match objects by name): every constraint
and index has an **explicit name**; objects are `IF NOT EXISTS`; a column is added at the end
of its table's definition or in a clearly marked block; no data statements except the record
rows (data goes in `inst/sql/data/`).

**What tests it** (section 5): it loads on an empty database with `psql` and a second load
changes nothing; the contract object agrees with it; the drift test finds no difference
between it and a database built from it; and the round-trip test proves that a database at
the previous release reaches it through the generated migration.

#### 3. The contract object and the R functions (decision 36)

All changes to a database go through **`psql`**. The R functions of curveRcore **read** the
database through **DBI** for introspection (explicitly allowed; they change nothing), and the
generator **writes a script file**. The contract object covers a **growing subset** of the
schema and is checked against the snapshot. Function names are proposals:

| Function | What it does |
|---|---|
| `calib_contract()` | The registry: for each described table its columns (name, type, nullable, key position, `added_in`, `removed_in`, description, model tag) and keys; for `external` entries the columns used |
| `calib_contract_tables(scope = NULL)` | The tables, or the columns of one scope, in the shape of today's `weights_contract(table = ...)` |
| `calib_schema_sql()` | The text of the installed snapshot (a convenience; installs use the release download) |
| `schema_status(con)` | **Read-only.** Prints the recorded `calib_schema` version, the ledger rows, and the comparison of the database's structure fingerprint with the snapshot's |
| `schema_drift(con, target_con)` | **Drift test.** Introspects the database and a scratch database loaded from the snapshot, and reports every difference in tables, columns, types, defaults, nullability, keys, indexes, views and constraints; non-zero status when there is any |
| `schema_migration_sql(con, target_con, file = NULL)` | **The generator** (section 4). Diffs the database against the snapshot and returns, and optionally writes, a migration script; it executes nothing |
| `check_schema(con, uses)` | For a dependent: checks that every table and column in `uses` (a named list: table to columns, optionally types) exists with the type and nullability the contract gives; a report and an error status |

`target_con` is a connection to a **scratch database** that the operator or CI has loaded from
the snapshot with `psql` (the wrapper script does this), so that no R function writes to a
database.

**Dropped:** `migrate_schema()`, `adopt_schema()`, `build_scratch_schema()` and
`schema_migration_files()` as R functions. The existing `weights_contract()`,
`point_estimates_contract()`, `posterior_columns()` and their validators stay exported and
become views over the registry as their tables move in.

**Compute's CI holds no schema logic.** It installs curveRcore at the pinned tag, starts a
Postgres service, runs `build_scratch_schema.sh` (`psql`) from the installed snapshot, and
calls `check_schema(con, uses = source("schema_uses.R"))`. The file `schema_uses.R` is the only
schema-related file compute keeps: the tables and columns it uses. It fails **only when
something it uses changes**. The same pattern serves `curveRpatterns`.

#### 4. The migration generator

**Purpose.** An existing database must reach the snapshot. The generator introspects it,
diffs it against the snapshot and writes **one migration script**, read by a person and run in
`psql`. One source, many databases: it is run against each database.

**Conservative by construction.**

| Difference found | What the script contains |
|---|---|
| A table missing | `CREATE TABLE IF NOT EXISTS ...` (executable) |
| A column missing | `ALTER TABLE ... ADD COLUMN IF NOT EXISTS ...`, nullable or with a default (executable) |
| A sequence missing (including one behind a serial column) | `CREATE SEQUENCE IF NOT EXISTS ...` with its owner column (`OWNED BY`); **a sequence's current value is never lowered or reset**; setting a value to follow existing rows is a REVIEW block |
| An identity column or a default that calls a sequence, missing | Added with the column (executable on a new column); on a column that holds rows, a REVIEW block |
| An index missing | `CREATE INDEX IF NOT EXISTS ...` (executable; a `CONCURRENTLY` build cannot run in the transaction and is marked) |
| A function missing, or its definition different | `CREATE OR REPLACE FUNCTION ...` from the snapshot (executable); a changed signature is a new function and a REVIEW block lists the old one |
| A trigger missing, or its definition different | The trigger function first, then `CREATE TRIGGER ...` after a drop of the same name inside the transaction (executable); a trigger in the database that is not in the snapshot is reported, never dropped |
| A view missing, or different with the same columns | `CREATE OR REPLACE VIEW ...` (executable); if the columns differ, a REVIEW block |
| A constraint missing (check, foreign key, unique) where safe | Preceded by a **pre-check** that raises an error, and so aborts the transaction, if rows would violate it; then `ADD CONSTRAINT` (executable) |
| A constraint that existing rows would violate, a `NOT NULL` on a column that holds rows, a default that needs a backfill | A **REVIEW block** |
| A type change, especially one that needs data conversion | A REVIEW block with the `ALTER ... TYPE ... USING` template commented out |
| A rename (it appears as a drop and an add) | A REVIEW block that names both objects and says it may be a rename |
| An object in the database that is not in the snapshot | **Never dropped.** Reported as an "extra" in a REVIEW block |
| A data backfill or a reference-data change | Not derived. The REVIEW block points to the matching reviewed script in `inst/sql/data` or to a template in `inst/sql/history` |
| A condition the generator cannot judge (an object of the same name but another kind, a database at an unknown state) | **A refusal**: no script is written, and the message explains why |

A **REVIEW block** is commented-out SQL with an explanation. It is never applied silently: the
operator reads it, edits or removes the comment marks, or leaves it out.

**Anatomy of a script** (meant to be read before running):
1. A header comment: the snapshot's schema version and SHA-256, the curveRcore version, the
   source database's structure fingerprint, and the list of what the script does and what needs
   review.
2. `BEGIN;` and a **precondition**: the database's fingerprint equals the one the script was
   generated against, otherwise an error (so a script made for one database is not run blindly
   on another, unless the operator removes the check).
3. The executable blocks, then the REVIEW blocks, commented out.
4. The **ledger insert**: the schema version, the curveRcore version, the SHA-256 of the
   snapshot, the source fingerprint, and the time as a **timestamp field only** (`applied_at`),
   with the user (`applied_by`); and `COMMIT;`.

**Idempotent where feasible:** every object statement uses `IF NOT EXISTS` or
`CREATE OR REPLACE`, so a second run does nothing, and generating again against the migrated
database gives an empty script ("no changes"). A script with REVIEW blocks still unapplied
says so in its ledger row.

**The ledger.** `schema_migrations` (name proposed) holds one row per load or applied script:
id, kind (`snapshot`, `generated` or `data`), schema version, curveRcore version, snapshot
SHA-256, source fingerprint, `applied_at` (timestamp), `applied_by`. It replaces the earlier
per-file ledger: there are no numbered files to track.

**Scope of a first version, and an honest estimate of the effort.** This is **the largest
item of 0.15.0**. The heavy part is not writing SQL text but the **comparison**: introspecting
types, defaults, constraint and index definitions, and views from the catalogue in a form that
is stable and comparable, in one pass, across Postgres versions (Hypothesis: the catalogue
functions `pg_get_constraintdef`, `pg_get_indexdef` and `pg_get_viewdef` give canonical text).
Decided for the first version (decision 42): **everything that makes a database function**, that is tables, columns, sequences, defaults, identity columns, constraints (primary key, unique, foreign key, check, not null), indexes, views, functions and triggers, and the ledger bootstrap. A database without its sequences, constraints or triggers accepts bad rows or fails on insert, so a script that omitted them would not bring a database to the snapshot. What stays a REVIEW block or a refusal is what cannot be derived safely: type changes, renames, drops, data backfills, a constraint that existing rows would violate, a sequence value to be set from existing rows, and grants and owners (Hypothesis: these are handled by the operator as today). Each of those is added only when a release needs it, with its own round-trip test.

**The live database has far more sequences than the files** (Shown, read-only catalogue query on the preprod database): 52 sequences in four schemas, **44 in `madi_results`**. Of these, **2 belong to calib tables** (`calib_settings_calib_settings_id_seq`, serial; `control_reference_reference_id_seq`, identity); the other 42 belong to core, app, `bayes_*`, `freq_*` and `best_*` tables, or to no table (two are unowned: `xmap_antigen_family_id_seq` and `xmap_dilution_parameters_id_seq`). The deployment core file defines only 10 of them. **13 have a last value** (used since they were created or last reset); the rest show none, which means either never used or **not readable by the query's role** (Hypothesis: the catalogue shows no value without privilege on the sequence). The owner reports that at least 15 are not legacy and some are; the list of which is **not yet known** (decision 45). A generator must never reset or lower a sequence, and a new database loaded from the snapshot starts every sequence at 1.

**What exists today** (Shown, by search of `R/calib_schema.sql` and migrations 001 to 017): one explicit sequence (`calib_settings_calib_settings_id_seq`), identity columns (`reference_id`, migration 011) and a serial column (migration 002); **no `CREATE TRIGGER` and no `CREATE FUNCTION`** in either. The **core schema does have them** (Shown, read in `i-spi-deployment/db/10_ispi_core.sql`): six functions (`madi_multiplate_group_id`, `trg_set_multiplate_group_id`, `resolve_settings`, `resolve_settings_batch`, `calib_settings_candidates` and `public.add_project_access_key`) and two triggers. The one that matters here is `trg_curve_lookup_set_multiplate_group_id` on `madi_results.curve_lookup`: a `BEFORE INSERT OR UPDATE OF` (project, study, experiment, nominal dilution, source, wavelength, antigen, feature) trigger whose function sets `multiplate_group_id` (`uuid NOT NULL`) from an MD5 of those eight fields in `madi_multiplate_group_id`. The owner's pasted live function body agrees with the deployment copy (the live copy only adds the editor's `COST` and `VOLATILE` lines, which are the defaults). Several calib views (migrations 003 and 004) and the weights grouping read this column, and a row cannot be inserted into `curve_lookup` without the trigger unless the insert supplies the value itself. So the trigger is **part of what a functioning database needs**, and under decision 45 the generator maintains it with the rest of the project schema. Release 0.15.0 itself needs sequences, identity columns and constraints from the generator; the trigger and function kinds for the calib objects are built and tested on synthetic fixtures, because no calib trigger or function exists yet. The effort of the generator therefore grows beyond the first estimate: the comparison covers more catalogue kinds (Hypothesis: `pg_get_triggerdef` and `pg_get_functiondef` give canonical text, like the three functions named above).

#### 5. Tests in curveRcore (a Postgres service container; every write uses `psql`)

| Test | What it does | Passes when |
|---|---|---|
| **1. Load** | Empty database, `psql -f` the snapshot; again | No error, and the second load changes nothing |
| **2. Contract against the snapshot** | A database built from the snapshot, then the contract object | Every table and column the object describes exists with the same type, nullability and keys |
| **3. Drift** | `schema_drift()` between a database built from the snapshot and another scratch database loaded from it | No difference; and it **does** report a difference when a column is altered in one of them (the test checks that the test can fail) |
| **4. Round trip** | For each **previous release's snapshot kept in git tags** (`git show <tag>:inst/sql/calib_schema.sql`, with the tags fetched): build database P from it with `psql`; seed a few rows; `schema_migration_sql(P)` against the new snapshot; apply the script with `psql -v ON_ERROR_STOP=1`; then run test 3 against P; generate again | The drift test passes after the script; the second generation is empty; the seeded rows are still there; the REVIEW blocks equal the list expected for that release (kept in the test's fixtures), which is empty for an additive release |
| **5. A copy of the real state** | Where available: the owner takes a **schema-only** copy of the real database (a `pg_dump --schema-only`, or introspection output produced with read-only access; kept out of git) and loads it into a scratch database; the same steps as test 4 run on it | The owner reads the generated script; after it is applied, the drift test passes. This runs locally, not in public CI |
| **4b. Object kinds** (decision 42) | A scratch database P lacking one object of each kind the generator covers: a sequence (with rows already in its table), an identity column, a primary key, a unique, a foreign key and a check constraint, a function and a trigger; the generated script is applied | The objects exist afterwards; **a sequence's next value is not lower than before**; an insert that breaks each constraint is refused; **the trigger fires** on an insert; the drift test passes and a second generation is empty. Each kind is also removed in turn from the snapshot copy to show that the drift test fails |
| Local runs | Each test that needs a database starts with `skip_if_no_pg()`, which skips when no Postgres, `psql` or `pg_dump` is found; registry-only tests need none | `devtools::test()` passes without a Postgres |
| For 0.15.0 | The previous snapshot is the **old `R/calib_schema.sql` at v0.14.2**, from the tag | The generated script adds the ten new tables and the ledger |

**Sequences decided by the rule of decision 49** (Shown by search of the app, the worker and the three packages):

| Sequence (table) | Evidence | Outcome |
|---|---|---|
| `xmap_dilution_parameters_id_seq` (unowned) | `clone_study_components.R` and `delete_study_components.R` list the table as **optional** and skip it when it is absent; `test-legacy-optional-tables.R` covers both cases | **Retired**. Nothing in the app breaks on a database without it |
| `xmap_standard_fits` | `count_n_std_curve_plates()` in `plate_ops.R` reads it, and **no function calls it** | **Retired**; the dead function is removed first |
| `madi_lumi_users.projects_project_id_seq` (last value 121) | The app adds projects | **Carried** (decision 46) |
| `madi_lumi_users.users_user_id_seq` | No reference in the app; `10_ispi_core.sql` has no such table | **Retired** |
| `xmap_arm_reference`, `xmap_profile`, `xmap_sample_timing`, `xmap_standard_fit_tab`, `xmap_standard_preds`, `xmap_standard_stor`, `xmap_subjects` | No reference found | **Retired** |
| `best_*`, `bayes_*`, `freq_*` | Decision 46; `db_functions.R` and `plot_functions.R` still name some `best_*` tables | **Retired**; the code references are removed or shown dead before any drop (decision 48) |
| `antigen_feature_settings_static_backup` | A backup table with no reference | **Retired** |
| `madi_lumi_reader_outliers` (3), `madi_vendor_export` (3) | Other applications | **Outside this schema** |

The retired sequences' tables stay in existing databases until the owner drops them with a reviewed `psql` script; the generator never drops.

#### 5a. First scratch build and comparison with the live database (Shown)

**Method.** A scratch PostgreSQL 16 database was loaded with `00_schemas.sql`, `10_ispi_core.sql`, `15_fresh_install.sql` and the current curveRcore `R/calib_schema.sql` (v0.14.2), stopping at the first error. Its catalogue (tables, views, columns, constraints, indexes) was then compared with the live preprod database, read-only, through `pg_catalog` (not `information_schema`, which hides objects the role cannot select: **47 of the 94 objects are not selectable by the worker's role**).

| Result | Finding |
|---|---|
| Load | **All four files load without error**: 39 tables, 6 views, 13 sequences, 6 functions, 2 triggers. The two-file layout, core first, works (decisions 40 and 47) |
| Size | Live: 94 objects (81 tables, 13 views). Scratch: 45 (39 tables, 6 views). **All 45 scratch objects exist live with identical columns** (no column on either side only) |
| Live only: legacy | 21 tables of `bayes_*` (7), `freq_*` (8) and `best_*` (6): retired (decision 46) |
| Live only: not legacy-prefixed (28) | Tables and views with **no reference** in the app, worker or packages: `db_control_results`, `db_control_samples`, `db_standard_curves`, `dev_curves`, `mbaa_samples`, `tmp_glance`, `tmp_pred`, `tmp_samp`, `curve_lookup_canon`, `blank_unmasked`, `control_unmasked`, `header_unmasked`, `standard_unmasked`, `antigen_feature_settings_static_backup`, and the unreferenced `xmap_*` tables (decision 49); **retired by the rule of decision 49** |
| Live only: **in use, missing from the files** | **`xmap_dilution_analysis`** (about 1.0 million rows, 126,589 inserts since the statistics were last reset, 1,268 index scans) and **`xmap_study_config`** (9,407 rows, 340 updates, about 2.3 million index scans) show **heavy use in the database's own counts**, and a new database built from the current files **lacks** them. Both are on the app's legacy-optional list, which only means the clone and delete code skips them when absent. **The counts do not say who reads them**; for `xmap_study_config` see section 5b (to be confirmed) |
| Live only: looked in use, **is not** | **`antigen_feature_settings`**: a view over `xmap_antigen_family` that nothing reads (the worker's three readers have no caller; the concentration comes from the settings cascade; the app's one use is a commented block, and the function with the old name reads the cascade). **`sample_unmasked`**: no view depends on it, `sample_for_fit` does not mention it, the worker comment naming it is stale, and the manifest calls it unused. **`madi_lumi_users.users`**: 0 rows, never inserted, no foreign key, no dependent, no code uses its `auth0_id` or `email` columns. All three are **retired** |
| Drift in a shared table | `calib_samples.agroup` is `varchar(128)` live and `varchar(40)` in the snapshot; the constraint **`calib_samples_pcov_gate_class_chk` exists live and not in the snapshot**; **11 indexes exist live and not in the snapshot or the core file** (`idx_calib_samples_patient`, `idx_calib_samples_agroup`, `idx_calib_fit_best`, `idx_calib_settings_scope`, `ix_calib_standards_cm`, three on `curve_lookup`, `annotation_level_one_referent`, and one each on `xmap_header` and `xmap_sample`). **The hand-kept snapshot has fallen behind production**, which is the case the drift test exists for |
| One known difference | `curve_lookup_real_project_chk` is `project_id >= 16` live and `project_id > 0` in a new database (`15_fresh_install.sql`) |
| **Text is not comparable across server versions** | The live server is **PostgreSQL 14.12**, the scratch 16. The same constraint is deparsed differently (`ARRAY['integer'::character varying, ...]` against `ARRAY[('integer'::character varying)::text, ...]`), and every foreign key differs by schema qualification and `search_path`. A comparison of `pg_get_constraintdef` text between two servers **gives false differences** |

**Consequences for the design** (proposed unless marked):

1. **The generator builds its scratch database on the target's own server** (the earlier "needs the right to create a database" item becomes a requirement), so both sides are deparsed by the same version, and it fixes `search_path` before comparing. A CI run on PostgreSQL 16 is a test of the generator, not of a live database.
2. **Snapshot catch-up comes first in 0.15.0**: the live-only objects in use above, the missing constraint, indexes and the column width are brought into the snapshot (each checked against the migration that created it); the live-only tables with data are retired and not carried (decision 51), because otherwise the first generated script would try to add them to a database that has them.
3. **An allowed-difference list** for the known case (`curve_lookup_real_project_chk`), shown in the script header and never silently ignored (decision 50).
4. The earlier hypothesis that missing last values mean "never used" is **weakened**: for objects the role cannot select the value is hidden. Decision 49 stands because it rests on code references, not on the values.

#### 5b. `xmap_study_config`: who uses it and whether the cascade holds its values (Shown, read-only; aggregates only)

| Question | Finding |
|---|---|
| What it holds | 14 columns of per-user study settings in five groups (21 parameter names), **9,407 rows, 298 studies, 38 projects** (including 44 rows of the system placeholder project) |
| Current readers in the I-SPI source | Two functions (`fetch_study_parameters`, `fetch_current_sc_options_wide`) with **no caller**; the comments of `settings_cascade_access.R` and `study_overview_xmap_access.R` call the table **stale**. The only live uses are the study clone and delete code (which explain 3,360 inserts and 3,446 deletes) |
| Readers in the worker, curveRcore, functions, views and triggers | **None** |
| Who produces the 2.3 million index scans | **Not identified.** The covering index `(param_user, param_name, study_accession)` fits the old bead-count join; candidates are older application versions or the other programs in the namespace (`madi-api`, `madi-worker`, `data-portal`, `i-spi-test`), none of which could be read. Statement logging would show it |
| Parameter names the cascade defines | 16 of the 21 (after the renames `is_log_mfi_axis` to `is_log_response` and `applyProzone` to `apply_prozone`). **Five are not in the cascade**: `antigen_order`, `antigen_family_order`, `timeperiod_order`, `reference_arm`, `primary_timeperiod_comparison` (427 rows each; the app's comments say `timeperiod_order` and `reference_arm` were replaced by other sources, and no current reader was found for the other three). `mean_mfi` and `default_source` are refused by the cascade |
| Were the values copied into the cascade | **No, not per study.** Of 4,458 (project, study, parameter) combinations whose parameter the cascade defines, **4,457 resolve from the system defaults** and one from a study row (experiment, feature and antigen rows were not examined) |
| Do the stored values equal what the cascade now gives | Of 6,374 per-user rows: **6,123 equal (96%) and 251 differ, in 151 of the 298 studies**: `node_order` 206, `blank_option` 14, `lower_bc_threshold` 12, `apply_prozone` 7 (a retired parameter), and 12 others. In 55 of 5,943 combinations the users of one study disagree with each other |

**Reading.** The table is a record of per-user choices made before the cascade; the cascade holds the defaults, and the 251 differing rows are **choices the cascade does not carry**. Whether that matters depends on whether anything still reads them, which is not known. **Proposed (to be confirmed by the owner):** do not carry the table in `core_schema.sql`; keep it in existing databases; take a dump of the table kept outside git before any drop; decide separately whether the 251 differing values are copied into the cascade. `xmap_dilution_analysis` needs the same check, because its writes are also unexplained by current code.

#### 5c. `xmap_dilution_analysis`: who uses it (Shown, read-only; aggregates only)

| Question | Finding |
|---|---|
| What it holds | Results of the dilution analysis per sample (16 columns: study, experiment, plate, time period, patient, dilution, antigen, number of passing dilutions, concentration status, treatment of the readout, decision node, background method, processed readout, project). **1,012,367 rows**, a primary key and no other index or constraint |
| Whose rows | Project 17: 711,661 (2 studies, 6 experiments); **no project: 179,747 (9 studies, 11 experiments)**; project 90: 99,594; project 37: 11,721; project 63: 6,490; project 39: 3,154 |
| Current readers and writers in the I-SPI source | **Only the study clone and delete code.** The dilution analysis screens were moved out of `app.R` (the comments say "moved to dev/"); the older checkouts of the app still contain `dilution_linearity_functions.R` |
| Worker, curveRcore, the data portal repository, functions, views, triggers | **None** |
| The database's own counts | 126,589 inserts and 1,955 deletes since the statistics were last reset; **no updates**; 1,268 index scans (the primary key) and 644 sequential scans, which fits clone and delete by study. The identity counter is at 1,229,538, so about 217,000 rows have been deleted over time |
| Who wrote the 126,589 inserts | **Not identified.** Current code does not write the table; the most likely writer is an older application version before the screens were moved (Hypothesis) |
| Is there a replacement in the current stack | **None found.** Nothing in the worker or the calib tables stores these results; the eight `dilution_analysis` settings in the cascade are settings, not results |

**Reading.** It is a result store with no current reader or writer and no replacement, so the question is not whether the data is duplicated (it is not) but whether anyone still needs it. **Proposed (to be confirmed by the owner):** do not carry the table in `core_schema.sql`; keep it in existing databases; take a dump kept outside git before any drop; ask the analysts of projects 17, 90, 37, 63 and 39 whether the results are used.

#### 6. The history: 001 to 017, which of them change data, and the data scripts

*As built (section 14): the folder holds 16 numbered files, 002 to 017; there is no file 001.*

**Moved by an ordinary commit (decision 35).** The files are copied into `inst/sql/history/`
and committed, so the move is tracked in GitHub. There is **no `git filter-repo`**. The
original history stays in `i-spi-compute`; `MANIFEST.csv` records each file's source
repository, source path and the last commit that touched it. Checked on `origin/main` of
`i-spi-compute` (Shown): 12 commits touch these paths, for example `002` to `010` and the legacy
file in `9776865`, `011` in `c0e9d72`, `012` in `4527f6e`, `013` in `c41c84b`, `014` in
`7b96bad`, `015` in `f66ba92`, `016` in `2d2899e`, `017` in `1dd97bf`, and the baseline
`db/calib_schema_v1.sql` in `3ab21eb`. The hashes are filled in by `git log -1 --format=%H --
<path>` at the move. The names stay, so "migration 017" stays true; the baseline is
`001_calib_schema_v1.sql`. `i-spi-compute` keeps a README in `worker/migrations/` that points to
curveRcore and names the tag of the move.

**Which of 001 to 017 contain data changes** (Shown, by a search for `INSERT`, `UPDATE` and
`DELETE` statements at the start of a line; an indented statement could be missed):

| Files | Data change | Use as a template for |
|---|---|---|
| 005, 006, 008, 013, 014, 015, 016, 017 | Insert rows into the settings catalogue (`calib_settings_meta`) and, in 008 and 013 to 017, the system defaults (`calib_settings`) | **Reference-data scripts**: a new setting is data, so it is a reviewed script in `inst/sql/data` |
| 007 | Updates a description in `calib_settings_meta` | A reference-data correction |
| 009 | **A backfill**: `UPDATE calib_draws SET param_scope = 'curve' WHERE param_scope IS NULL`, before the key and the `CHECK` constraints that need it | **A data backfill** before a constraint: the case that no generator can derive and that appears as a REVIEW block |
| 011, 012, 017 | Insert a row in `schema_version` | Replaced by the ledger row |
| 001 to 004, 010 | No data statement found: structure only | The generator's job now |

**Going forward.** A schema change is made by editing the snapshot and releasing. A data
backfill or a reference-data change is a separate reviewed script `inst/sql/data/<release>_<name>.sql`,
named and versioned with the release, attached to the release, and referenced from the
generator's REVIEW block when it applies.

#### 7. How a schema reaches a database: release downloads, `psql` and the generated script (decisions 33 and 36)

**Release assets (decision 33).** Each curveRcore GitHub release (the repository is public,
Shown) carries `calib_schema.sql` (the snapshot of that tag), `history.tar.gz` (for reference),
the data scripts of the release if any, and `SHA256SUMS`. The release script uploads them (the
suite's tag scripts already create the GitHub release from `NEWS.md`, Shown for curveRbayes;
the curveRcore script is extended), and a CI step checks each asset against the file in the tag.
The one-line command to fetch the pinned version and verify it (from documentation, not run
here; Hypothesis):

```sh
TAG=v0.15.0; for f in calib_schema.sql SHA256SUMS; do curl -fsSLO https://github.com/immunoplex/curveRcore/releases/download/$TAG/$f; done && sha256sum -c SHA256SUMS --ignore-missing
```

Applying is done by a person with a privileged role, the **table owner**, with **`psql`**.

| Case | Steps |
|---|---|
| **New install** (the baseline is the snapshot; no R needed) | (1) Load the core schema from the deployment repository. (2) Fetch and verify the snapshot with the command above. (3) `psql -v ON_ERROR_STOP=1 -f calib_schema.sql <database>` as the table owner. (4) Verify: the first line of the file names the schema version it applies (`-- calib_schema 0.9.0 ...`); `SELECT component, version FROM madi_results.schema_version ORDER BY applied_at DESC LIMIT 1;` returns it; `SELECT kind, schema_version, snapshot_sha256 FROM madi_results.schema_migrations ORDER BY applied_at DESC LIMIT 1;` returns `snapshot`, the version and the hash in `SHA256SUMS`. (5) Load the settings seed |
| **Existing install** (brought up to date from the one source) | (1) Someone with R and **read-only** access to the database runs `generate_migration.sh`, which writes the script (nothing is changed in the database). (2) The script is **read**: its header, the executable blocks and any REVIEW blocks. (3) The owner decides each REVIEW block. (4) `psql -v ON_ERROR_STOP=1 -f <script>` as the table owner, **before** the worker image that needs the change rolls (on a **copy** first). (5) Verify with the ledger query and `schema_drift()`, which returns no difference. R is needed once per existing database, to write the script; the operator who runs it needs only `psql` |
| **No internet access from the database host** | The snapshot or the script is fetched or generated elsewhere and transferred; the checksum check is the same (Hypothesis: the usual case for an on-premises install) |

**Documents that change.**

| Document | Change |
|---|---|
| `i-spi-deployment/db/README.md` and its install sequence (decision 33) | A how-to of `psql` commands, not a copy of the file: the curveRcore tag and the schema version it applies (at the top, changed at each deployment release), the fetch command, the new-install steps, the existing-install steps (generated script) and the verification queries. The verbatim copy `20_calib_schema.sql` (v0.7.1, already behind) and the README's "Updating" step (copy the file from each new tag) are deleted |
| `i-spi-deployment/local/README.md` (lines 81 to 82: apply the release's migration from `i-spi-compute/worker/migrations`) | The existing-install steps above |
| `i-spi-compute/DEPLOYMENT.md` (7 mentions, steps in sections 8 and 12.2) | "Apply `calib_schema_v1.sql`, then the numbered migrations" becomes the two paths above, with the curveRcore tag from the pin |
| `i-spi-compute/worker/migrations/README.md` | A pointer to curveRcore and the moved-from tag; no files |
| `deploy_ispi` vendored baseline and test-deployment notes | Same commands |

#### 8. Schema help notes in the contract (decision 31)

**Today (Shown).** The app holds the schema help as 40 files in `src/help/schema`: 20 `.yaml`
files with the column list of a table (name, type, description, foreign key) and 20 `.md`
wrappers (category `schema`, with a `schema_table:` key) that `load_schema_registry()` joins
to the yaml. The yaml headers say where the text came from ("Source: curveRcore 0.7.0
`point_estimates_contract('controls')` ... Regenerate from the contract if it changes", or
"i-spi-compute/db/calib_schema_v1.sql (authoritative DDL)"). They are a hand-copied view of the
contract and of the old SQL, held in the app.

**Decision 31.** The schema help notes become a **reference table in the contract**,
`calib_schema_help` (name proposed), written by the worker when a schema version is
published, the same mechanism as the card library. The app keeps no hand-copied view.

| Column | Content |
|---|---|
| `contract_version` | The curveRcore package version that authored the note |
| `schema_version` | The `calib_schema` version in force |
| `table_name` | The table |
| `column_name` | The column; **null for the table-level note** |
| `ordinal` | Column position in the snapshot |
| `data_type`, `nullable`, `key_position`, `fk_target` | Read from the catalogue when the notes are published, so a type is never typed twice |
| `added_in`, `scope` | The version that added the column and the model or group tag the contract already carries |
| `summary` | A short description (the line the help page shows first) |
| `body_md` | The full note: the table-level text, or the column description in Markdown |
| `published_at` | When the worker wrote the row |

Key: (`contract_version`, `table_name`, `column_name`); the latest two `contract_version`
values are kept, as for runs (decision 8).

**Who authors the notes.** curveRcore, next to the contract. The yaml and Markdown files move
from the app to `inst/help/schema/` in curveRcore with a check of all 20 tables. Where a column
is in the registry, its description is the registry's single description; the yaml keeps only
the table-level text and the columns not yet in the registry, and an entry leaves the yaml when
its column enters the registry. A test fails when a table of the snapshot has no table note,
when a column has neither a description nor an entry in a list of undocumented columns, or when
a note describes a column that does not exist.

**How a change is released.** A note edit is a curveRcore change and a **patch release** (a
note change adds no schema change and does not move `calib_schema`); the `NEWS.md` entry says
"schema help". The worker's publish step writes the rows for the new `contract_version`; the
app reads the latest rows. The app's help registry builds the `schema.<table>` topics and the
data dictionary from the rows, in the cache folder it already uses for the card library topics;
`src/help/schema/*.yaml` and the wrappers leave the app at the release that adds the reader.

**When (recommendation: a later release, not 0.15.0).** 0.15.0 already carries the tested snapshot, the generator,
the drift and round-trip tests, the contract, the diagnostics tables and the ledger. Moving
the notes is independent of the stored-results path and needs 40 files moved, a reader in the
app and a publish step, so it would add a second large review to a release that is already
large. The table `calib_schema_help` is in the **0.15.0 snapshot**, so no later schema change is
needed; the notes of the new tables are authored in curveRcore from 0.15.0 and published with
the card library; the 20 older notes move in **0.16.0**, with an I-SPI minor that adds the
reader. During that period the app reads the rows for the new tables and the yaml for the old
ones. The alternative, moving them with 0.15.0, avoids the hybrid period at the price of a
larger release (decision 38).

#### 9. Effect on every repository that references the migrations or the schema file

Searched for `worker/migrations`, migration numbers and the schema file names (Shown).

| Repository and file | What references it | After the change |
|---|---|---|
| `i-spi-compute` `worker/migrations/*.sql` (16 files), `db/calib_schema_v1.sql`, `bayes_keying_migration.sql` | The files themselves | Moved to curveRcore `inst/sql/history`; compute keeps a README pointer. Its own git history is not rewritten |
| `i-spi-compute` `tag_i-spi-compute_v1.7.1.sh`, `v1.8.0`, `v1.8.1`, `v1.8.2` | Check with `git cat-file -e "$REF:worker/migrations/017_..."` and print "run worker/migrations/017..." | Past scripts stay as history. Later tag scripts check the curveRcore tag and tell the owner to run `schema_status` and the `psql` commands it prints |
| `i-spi-compute` `.github/workflows/build-worker.yml` | 8 comment lines "REQUIRES migration NNN" | Comments only: later versions say "the curveRcore snapshot"; the CI gains the check job of section 3 |
| `i-spi-compute` `worker/worker.Dockerfile`, `worker/flatten_and_save.R`, `worker/worker_curveR.R`, `worker/backfill_point_estimates.R` | Comments and one error message ("apply migration 011 first") | Message and comments name curveRcore |
| `i-spi-compute` `worker/tests/e2e_*_pg.R` and `.sh` | Build a database from the core file and `worker/migrations` | Call the scratch-build script of the pinned curveRcore (`psql`) from the snapshot |
| `i-spi-compute` `DEPLOYMENT.md`, `README.md`, `dev/repo_layout.txt`, `dev/*.k8s.yaml` | Instructions and layout notes | Section 5, subsection 7 |
| `k8s-madi` `preprod-rcikube6/i-spi-compute.k8s.yaml` | One comment "(worker/migrations/ up to 017)" | Comment updated at the next bump |
| I-SPI (app) `CHANGELOG.md`, `src/*.R` comments, `tag_i-spi_v1.7.0.sh`, `v1.8.0` | Migration numbers in text and comments; no executable use found | No change needed; the numbers stay true because the file names keep them |
| I-SPI (app) `src/help/schema/*.yaml` and the 20 wrappers | The hand-copied schema help | Leave the app at the release that adds the reader of `calib_schema_help` (section 5, subsection 8) |
| `i-spi-deployment` `local/README.md`, `NEWS.md`, `db/MANIFEST.md`, `db/20_calib_schema.sql`, `db/README.md` | Instructions to apply `worker/migrations`; a copy of the schema at v0.7.1 | The how-to and the deletion of the copy (section 5, subsection 5) |
| `curveRcore` `calib_*_SPEC.md`, `NEWS.md` | Migration numbers; the old file name | SPEC reworded; NEWS is history |
| `deploy_ispi` | None found for the migrations; a vendored baseline file | Section 5, subsection 7 |

#### 10. Coverage of the contract and the versioning rule

The contract object does not have to describe the whole schema, because the snapshot is the
complete description. A dependent can declare only what the object covers, so the object
grows as dependents declare columns.

| Stage | Tables | Coverage |
|---|---|---|
| First | The 8 new diagnostics tables, the ledger `schema_migrations` and `calib_schema_help` | full |
| Second | The five tables that no migration creates (`calib_draws`, `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`) | full (`calib_standards` extends its existing 34 described columns) |
| Third | The tables the patterns read: `calib_run`, `calib_fit`, `calib_param`, `calib_gate`, `calib_loo`, `calib_diagnostics`, `calib_samples`, and the settings tables the cascade reads | the columns the engine reads, declared by `curveRpatterns` |
| Already covered | `calib_weights`, `calib_weights_fit`, `calib_controls`, `control_reference` | full, moved into the registry unchanged |
| Later releases | Each other table, as a dependent declares columns of it | one group per release |
| External prerequisites | `curve_lookup`, `xmap_header` and other tables and views the patterns read that no calib migration creates | declared in `uses` as external: checked for existence and the columns used, never created |

What the patterns read (Shown, from `fit_diag_fetch`): `curve_lookup`, `xmap_header`,
`calib_run`, `calib_fit`, `calib_param`, `calib_gate`, `calib_loo`, `calib_hyperparam`,
`calib_diagnostics`, `calib_standards`, `calib_samples`, `calib_blanks`, the settings tables
and three standards summaries whose SQL was not traced. The fetch uses `t.*`, so the
columns actually read are found by a one-off audit of the engine's code (Hypothesis: small
to medium work).

**Versioning policy (decision 32, accepted).** The pins today (Shown): the worker image pins
curveRcore by **exact tag** (`ARG CURVERCORE_REF=v0.14.2`, `CURVERCORE_REF: v0.14.2`, resolved
to a commit), and the packages declare a **minimum version** (`curveRcore (>= 0.9.0)` in
curveRfreq, `(>= 0.14.1)` in curveRbayes, `(>= 0.2.0)` in curveRweights).

| Change | Version step | Effect on dependents |
|---|---|---|
| Additive: a new table, a nullable column, an index | An edit of the snapshot; minor step of `calib_schema` and curveRcore | Dependents with a minimum-version pin are unaffected until they need the new part; their declared subset is unchanged |
| Breaking: a column dropped, renamed or retyped, a key changed, a nullable column made `NOT NULL` | An edit of the snapshot, marked BREAKING in `NEWS.md` and recorded with `removed_in`; a major step once the schema is 1.0.0 (a minor step carries it while it is 0.x) | A dependent that declared the changed column fails `check_schema` until it is updated, which is intended; others are unaffected |
| Images | Pin the exact tag | A new tag is a deliberate bump, with the generated migration applied first |
| Packages | `DESCRIPTION` states the minimum version that introduced the part of the contract used | |

**I-SPI.** The app needs no curveRcore at run time (Shown: no curveRcore function is called
and the image installs no curveR package), so decision 19 adds none and the app does **not**
pin curveRcore. Its tests do not read the schema file. Its schema help notes
(`src/help/schema/*.yaml`) are a hand-copied view of the contract: question 31.

#### 11. The release step in curveRcore 0.15.0 (first in the rollout)

curveRcore **0.15.0** carries: the tested snapshot (with the ten new tables), the history of
001 to 017 under `inst/sql/history`, the contract object, the drift test, **the migration
generator**, the round-trip tests and the release assets.

| Step | Action |
|---|---|
| 1 | Move the history by an ordinary commit: `inst/sql/history/001_*` to `017_*` byte for byte, with `MANIFEST.csv` (hashes and source commits; no history rewrite) |
| 2 | Move `R/calib_schema.sql` to `inst/sql/calib_schema.sql`; edit it: the prerequisite block, the five tables (already in it), the ten new tables, explicit names for constraints and indexes, the ledger insert and the header; keep a copy of the old text only in the v0.14.2 tag |
| 3 | Write `build_scratch_schema.sh` and `generate_migration.sh` (`psql`) |
| 4 | **The migration generator, the drift test and the round-trip test** (the largest item; first version covers tables, columns, sequences, constraints, indexes, views, functions and triggers, section 4), with their tests |
| 5 | The registry and `calib_contract()`, `calib_contract_tables()`, `calib_schema_sql()`, `schema_status()`, `schema_drift()`, `schema_migration_sql()`, `check_schema()`, and the validator of the diagnostics tables; move the covered contracts in |
| 6 | Reword the comments, the three Rd pages and the SPEC files; add `calib_diag_SPEC.md`; replace the file-reading tests with the Postgres tests of section 5 |
| 7 | **Document every new exported function and add each to `_pkgdown.yml`** in a "Calibration schema and contract" section (`calib_contract`, `calib_contract_tables`, `calib_schema_sql`, `schema_status`, `schema_drift`, `schema_migration_sql`, `check_schema`, and the validator); the scratch-build and generator scripts are documented in the SPEC and a vignette. This is the lesson of `POSTERIOR_NOISE_MAX`, which was missing from `_pkgdown.yml` and failed the pkgdown check: run `pkgdown::check_pkgdown()` before the pull request and wait for the CI pkgdown result before tagging |
| 8 | `calib_schema_version()` becomes **0.9.0**; package version **0.15.0**; `NEWS.md` names the snapshot, the generator, the functions and the move of `R/calib_schema.sql`, marked **BREAKING for anything that read the file from the repository** (the deployment repository's copy and the compute end-to-end scripts), updated before their next releases |
| 9 | Tag with the release script, run by the owner. The script **attaches the release assets** (decision 33): `calib_schema.sql`, `history.tar.gz`, the data scripts if any, and `SHA256SUMS`; a CI step checks each against the tag |

**How curveRcore stays free of the pattern logic.** It holds the snapshot, the history, the
contract and the functions: no detector, threshold, card text or rule, and no import of
`curveRpatterns` (the dependency runs one way, as `curveRweights` depends on curveRcore). The
result tables and the card library tables are structure; the rows of the card library are
written by the worker from `curveRpatterns`, so a card revision is a package release and a
publish, with no curveRcore release. The contract checks the stable vocabulary of two columns
(`level`: detected, indicated, not_detected, not_assessed; `severity`: info, warn, error) and
does **not** list pattern ids or finding ids, which `curveRpatterns` validates against its own
cards (Convention). `evidence_json`, `available_json`, `detail_json` and `card_json` are opaque
to curveRcore.

| Item | Proposal |
|---|---|
| Schema version | **0.9.0** (new tables, so a minor step, as 0.6.0 and 0.7.0 were) |
| Package version | curveRcore **0.15.0** |
| Spec | `calib_diag_SPEC.md`, as `calib_weights_SPEC.md` (ownership, keys, decisions) |

#### 12. Options considered for decision 20

| Option | Outcome | Reason |
|---|---|---|
| **X.** The contract object is the only source; the SQL is generated on demand; no static file | Not chosen | Needs all 22 tables encoded in the object before any file can go, and gives no reviewable or `psql`-ready file |
| **Y, first form.** A snapshot built from migrations left in `i-spi-compute` | Superseded | A release-order loop |
| **Y, extended form.** The snapshot generated from migrations moved to curveRcore | Superseded | It kept hand-written numbered migrations as the source, so a schema change meant two descriptions (a migration and the contract), and needed the five-table baseline 000 |
| **Z.** The object is the source and the snapshot is generated from it | Not chosen | Needs the full schema encoded in the object first |
| **The tested snapshot as the single source, with a generator and a round-trip test (chosen)** | **Chosen** | One hand-edited source, tested; many databases kept current by generated, reviewed scripts; no numbered chain to rebuild; the history kept as templates |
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
| Who sees the button (decision 14) | **Users who can compute fits.** How the Compute fits panel is gated for those users was not read (Hypothesis); the button reuses that rule. The modules that host it need the API client, which today only the calculation and weights modules receive (Shown: `app.R`), so it is passed to them |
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

Decision 15 adds a **small queue summary beside the warning**. The gaps below must be closed
for it and for the existing box:

| Gap | Change |
|---|---|
| The box names jobs by `approach_label`, which knows four types and prints the raw string otherwise | Add the label **"Patterns"** (in both the box and the summary) |
| The queued list is sorted by creation time, "the true wait order" | With two queue keys the true order is fit jobs first, then patterns jobs; **sort by queue key, then by creation time**, in the box and in the summary, so the displayed position matches the order the worker takes |
| Completed and failed jobs are not listed in the box (only running and queued) | The summary reads finished and failed patterns jobs from the API (`list_jobs` filtered by `status` and `script_type = "patterns"`, newest first, limit 50) and, as the durable record, the stored run's `created_at`, `status` and `error` |
| The box is in the Compute fits panel, not in the tabs that show the warning | **Placement:** the summary sits beside the warning in the strip, the Fit diagnostics tab and the overview, with a pointer to the Compute fits panel ("Compute fits > This compute queue") for the full queue |
| The API has no job owner and no scope filter (Shown: the job record has no user field; `list_jobs` filters by status and script type only) | "The user's own jobs" are identified by the job ids the session submitted (the recompute button) and, for automatic jobs, by the curve ids of the job touching the experiment on screen (the calculation module already does this for fit jobs: "first job whose batch touches this scope") |

**What the summary shows** (one short block, refreshed on the queue box's 15-second timer
only while visible):

| Line | Content |
|---|---|
| Status of the user's pattern jobs for this experiment | **Queued** (with the position among queued jobs, fit jobs counted first), **running** (progress and ETA when the API returns them), **finished** (time of the stored run) or **failed** (the recorded error) |
| Other pattern jobs for this experiment | A count of queued and running jobs, when the user did not start them (for example the automatic job after a fit) |
| Pointer | "Open Compute fits > This compute queue for the whole queue" |
| Nothing to show | "No pattern job for this experiment" next to the "not computed" or "not current" warning, with the recompute button |

## 7. Effects on the consumers and exports

| Consumer | Today | Proposed |
|---|---|---|
| Card strip | Fetch and build, one experiment cached per session | Reads one experiment's rows with one small query per table; the warning when no current run |
| Fit diagnostics tab | The Build button runs the full pass | Notice and layers 1 and 2 from stored rows at once; the Build button fetches live detail for layer 3 only |
| Compare overview | Full pass per experiment | Reads the rows; no fetch |
| Notification after a fit job | Built in the app process from a full pass | Built from the stored run once the patterns job finishes; the app polls the run (section 6) |
| RData, JSON and Excel bundles (decision 7) | no pattern tables | The five stored result tables are added as additive frames (`calib_diag_run`, `calib_diag_unit`, `calib_diag_unit_curve`, `calib_diag_pattern`, `calib_diag_finding`), and the rule version record (`calib_diag_rules`), in the results group of `CALIB_TABLE_ORDER`, with an entry in the data dictionary and the schema help notes. The bundle format number stays 3. Each table is a row of the bundle manifest (table, label, number of rows, description), as the other tables are. The existing readers must ignore unknown frames: tested (section 8) |
| LLM export | live | Layers 1 and 2, cards, evidence from stored rows; layer 3 live on click |

No detector, threshold or card text changes in this design.

## 8. Tests and verification

| Check | How | Pass condition |
|---|---|---|
| Identity of stored and live results | For one experiment of project 17, one of project 50 and one ELISA experiment (if the owner names one), run the live pass and the worker pass on the same state. Compare pattern rows (unit, curve, pattern, level, evidence JSON, reason, missing data), finding rows, the notice text and `ov_long` | Identical (tolerance 0); only timestamps differ |
| Rehydration | Unit test: the report-shaped list rebuilt from stored rows gives the same notice, layers 1 and 2 and strip view as the live list | Identical |
| States of the warning | Unit tests for current, stale, none, failed and queued runs: text, the pointer and the button state | As in the table of section 5 |
| Drift | Every run's `rule_version` has its card library rows (`calib_diag_rules`, `calib_diag_card`, `calib_diag_topic`); a run's rule version, report version and thresholds hash equal those recorded for the worker image's package; the app's text builders understand the run's report version | Fails on any mismatch |
| Staleness | Change a mask, a setting and a threshold in turn on a copy | Each changes `input_hash`; an untouched experiment does not |
| Queue priority | The five steps of section 3 | As stated there |
| Worker isolation and load | On a non-production tier, submit patterns jobs for the experiments of project 17 while a fit batch runs | Fit times and start order unchanged within noise; pattern jobs start after the queued fits |
| Request path | Button to API to worker to stored run to refreshed strip, on a non-production tier | The strip leaves the warning state without a page reload |
| App effect | Time the strip, tab and overview with a current run | Under 2 s (a target, Hypothesis) |
| Existing readers of the bundles (decided) | Read a bundle with the new frames with the current JSON, RData and Excel readers and the documented import paths (the settings export/import, the R and Python readers the owner names) | No error; the unknown frames are ignored; the manifest lists them |
| Fingerprint (build checklist) | The app-side fingerprint query returns the same value as the worker function on the same experiment, and its time is a small fraction of the fetch | Equal; time recorded. If the cost is not small, compare the run's `created_at` with the latest fit change stamp instead |
| Contract and schema (curveRcore CI, Postgres service container, all writes with `psql`) | Test 1 (the snapshot loads on an empty database, twice); test 2 (the contract object against it); test 3 (the drift test between a database built from it and another scratch database, which also fails when a column is altered); test 4 (round trip: a database built from each previous release's snapshot in git tags, the generated migration applied with `psql`, then the drift test passes, a second generation is empty, seeded rows survive, REVIEW blocks equal the expected list); the manifest hashes of the moved history; `check_schema()` accepting and rejecting declared subsets. Registry-only tests run without a database and the others skip when no Postgres is found | Pass; no pattern id or rule text appears in curveRcore |
| Compute CI (build checklist) | Install the pinned curveRcore, start a Postgres service, run the scratch-build script (`psql`) from the installed snapshot or migrations, then `check_schema(con, uses)` with the repository's declared subset | Passes; fails only when a declared table or column changes |
| Roles (build checklist) | With the app role: read the diagnostics, card library and schema help tables, fail to write; with the worker role: write them; with the table owner: apply migrations with `psql` | As stated; checked against the role plan |
| Package documentation | The drift test of the generator (in the package); in the app, a test that the topic cache built from `calib_diag_topic` loads in the registry, titles are non-empty, ids resolve and the strip's link appears only when the topic exists | Pass |
| Guides and references (section 9) | The fidelity check, the citation and reference two-way test, the link check, the style rules, and that every "Section N.M" in a card exists in the guides | As stated in section 9 |


## 9. The guide and the website in the package

**Decisions (owner).** The two QC guides become **one guide**, "Curve quality control
guide", in `curveRpatterns` (decision 27), with the package's public GitHub Pages website as
the home of its content (decision G). Part A covers the upper end of the curve (P1 to P9)
and Part B the lower end (L1 to L10), in a common chapter template, with shared Key terms,
shared references and shared card includes. It is designed to take further parts later
(the inflection point and its meaning, the slope at the inflection point and its meaning,
other quality control); the scope now stays the curve ends. Quarto is installed and fully
used for the book, the website pages, Word and PDF (decision 21). References are in BibTeX
(22). Word and PDF downloads are offered after the fidelity sign-off (23). The guide takes
the package version; upper v6 and lower v7 are the first edition (24). The repository and
the site are public under AGPL-3.0-or-later (26).
the site are public under AGPL-3.0-or-later, for the code and the guide text (26, 28). Appendices A and B are one table each with an "applies to" column; C and D are per part (29). Aggregated figures may appear with names masked (30). No AI is an author or a commit trailer; the repository has an `AI_USE.md` and the guide an AI use statement (28, section 9.12).
### 9.1 What exists today (Shown, read in the owner's `dev/curve_ends_guides` folder)

The folder is `C:\Users\d78039e\Documents\R-git\i-spi-refactor\dev\curve_ends_guides`. It is
not in the I-SPI repository (Shown: the repository's top level has no `dev` folder), so the
sources are not under version control today.

| Item | Upper guide | Lower guide |
|---|---|---|
| Source parts | `upper_guide_src/parts/*.txt` (8 files) | `lower_guide_src/parts/*.txt` (11 files, with the workflow and the estimates split in two parts each) |
| Builder | `build_upper_guide.R`, a copy of `build_lower_guide.R`; both write Word XML directly on the styles of the first upper guide | `build_lower_guide.R` |
| Checks | `validate.R` (the file parses, no stray markup, table grids and widths, section references resolve), `cite_audit.py` (matches author-year strings with the list by pattern), `dump_text.R`, `make_matrix.py` | the same, plus `make_audit.py`; `make_sources.R` regenerates the sources part from the reading notes in `lower_end_lit/`; about ten `patch_*.py` one-off edit scripts |
| Change records | `CHANGELOG_revision.md`, `PROGRESS_LOG.md` | `CHANGELOG_v4.md`, `README.md` |
| Deliverable | `I-SPI_upper_curve_QC_guide_revised_v6.docx` (73 KB) | `I-SPI_lower_curve_QC_guide_updated_v7.docx` (94 KB) |

Markup of the parts (Shown, from the builder's header): one construct per line. `#`, `##`,
`###` headings; a plain line is a paragraph; `- ` a bullet; `!pagebreak`; `!table <widths>
<kind>` with kind `plain` (header row), `map` (header row, first column shaded) or `card`
(no header, first column shaded and bold), rows as `| cell | cell |`, ` ;; ` between
paragraphs inside a cell, `- ` for a bullet inside a cell, `!end`; `!meta` lines in the
front part; inline bold and italic. That every first-level section starts on a new page is
done by the builder (Hypothesis: a page-break-before flag on first-level headings; seen,
not traced).

**The two structures, side by side** (Shown, from the headings; this is what the single
format has to absorb):

| Section | Upper guide | Lower guide | Cost in a single format |
|---|---|---|---|
| 1 About | how to use, how much each statement is backed, scope | the same | Merge; the two texts differ in scope and wording (a merge report lists each difference) |
| 2 Key terms | upper-end terms | lower-end terms | One shared list with a scope tag; terms both define are written once |
| 3 What can happen | at the top | at the bottom | Part-specific chapter, same template |
| 4 QC workflow | eight steps in one chapter | Steps 1 to 4 in Section 4; Steps 5 to 8 follow Section 5 | The template keeps all eight steps in one chapter for both parts; the lower guide's steps 5 to 8 move (text unchanged) |
| 5 Pattern to mechanism to response | summary map, one card table per pattern (P1 to P9), and a note on a whole-plate shift | summary map and one card table per pattern (L1 to L10), with steps 5 to 8 inside | Same template; the card tables become includes |
| 6 Extra experiments | one chapter | one chapter | Part-specific |
| 7 Reading and reporting | 5 subsections (values at and above the ULOQ, weak standard, re-assays, criteria) | 9 subsections (what I-SPI reports below the LLOQ, why a constant substitute fails, a better estimate, zero and the prior, what to report, small fit groups, later analysis, repeat assays, criteria) | Part-specific sections are allowed inside the template; the lower part is longer |
| 8 What the I-SPI data show | 9 subsections | 8 subsections | Part-specific |
| 9 Worked example(s) | one | three (A to C) | Part-specific |
| 10 Checklist | one page | one page | Two checklist pages, one per part |
| 11 Sources | two lists and the I-SPI evidence list | two lists and the I-SPI evidence list | One shared list, generated from the citations |
| Appendices A to D | status of features; settings; how the evidence was produced; known issues and limits | the same four, with different content | A and B as one table each with an "applies to" column (decision 29); C and D per part |
| Tables | 37 | 44 | |

### 9.2 One book: structure and how v6 and v7 map into it (proposed, not yet decided)

| Book part | Content | From |
|---|---|---|
| Front | About this guide (how to use it, the evidence labels Shown, Supported, Hypothesis, Convention, the scope); Key terms (shared) | Sections 1 and 2 of both |
| Part A, the upper end | Chapters in the common template: what can happen; the workflow (eight steps); from pattern to mechanism to response (P1 to P9); separating mechanisms with extra experiments; reading and reporting values at and above the top; what the I-SPI data show; the worked example; the checklist | Upper v6 Sections 3 to 10 |
| Part B, the lower end | The same chapters (L1 to L10) | Lower v7 Sections 3 to 10 |
| Sources | One reference list, generated from the citations in the whole book, in the three groups | Both Sections 11 |
| Appendices | A status of the features, B settings, C how the evidence was produced, D known issues and limits | Both appendix sets |
| Later parts (not now) | Inflection point and its meaning; slope at the inflection point and its meaning; other quality control. A new part is a copy of the chapter template, with its own cards or none | |

The common chapter template (what can happen, workflow, pattern to response, extra
experiments, reading and reporting, what the I-SPI data show, worked examples, checklist)
is written once in `guides/_template.qmd`, with part-specific sections allowed inside a
chapter.

**Stable anchors replace section numbers.** In v6 and v7 the references are numbers
("Sections 8.2 and 8.4", the Appendix cross-references), and the numbers change in the
single book. Every heading carries an anchor (for example `{#sec-up-strength}`), the text
refers to the anchor (`@sec-up-strength`), and Quarto prints the current number. The cards
are also shown in the app, where there is no book, so a card's text stores an anchor token
(for example `{{sec:up-strength}}`) that `cards_docs()` resolves per output: "Section 8.2"
in the book, the section title with a link on the website, the title alone in the app's help
(Hypothesis: the numbering can be derived from the chapter order in `_quarto.yml` and the
heading levels, without rendering the book).

**First edition.** The two Word files v6 and v7 stay as frozen deliverables in
`guides/frozen/` and on the Downloads page as the first edition. The single book is a new
deliverable under the package version; nothing in the frozen files is edited.

### 9.3 Quarto: setup, build and its place next to pkgdown

*CI.* The workflow installs Quarto with the Quarto setup action
(`quarto-dev/quarto-actions/setup`, Hypothesis on the exact version tag, to be pinned at
build), renders the book, builds the pkgdown site and deploys one site to GitHub Pages.
Quarto is not installed on this machine (Shown), so none of the commands below was run
here; they come from Quarto's documentation and are the first thing the prototype tests.

*First-time setup for the owner on Windows with R and RStudio* (to be tried in the prototype):

| Step | Action |
|---|---|
| 1 | Check whether RStudio already bundles Quarto (recent RStudio versions do; Hypothesis on the version). In a terminal, `quarto --version` shows it. If it is missing, install it from quarto.org, or with `winget install Posit.Quarto` |
| 2 | In the package folder, the book lives in `guides/`. `guides/_quarto.yml` is the project file: `project: type: book`, the list of chapters (the front matter, Part A and Part B chapters, appendices), `bibliography: references.bib`, `csl:` the style file, and the formats `html`, `docx` and `typst` (PDF) |
| 3 | Each chapter is a plain text `.qmd` file in Markdown. No R code is needed in the guide |
| 4 | `quarto preview guides` starts a live preview in the browser that updates when a file is saved. In RStudio, the Render button does the same for the open file |
| 5 | `quarto render guides` builds every format into `guides/_book/`; `quarto render guides --to docx` builds one |
| 6 | A heading gets an anchor with `## The strength of the top standard {#sec-up-strength}`; the text refers to it with `@sec-up-strength`, and Quarto writes "Section 8.2" (or whatever number it has) |
| 7 | A citation is `[@brown2012]` or `[shown; @brown2012; @mcalister2021]`, using keys of `references.bib`; the reference list is generated from the keys that are cited |
| 8 | A card field is included with `{{< include _generated/P4.qmd >}}`; the file is written by `cards_docs()`, never edited by hand |
| 9 | Before rendering after a card change: run `cards_docs()` (one function call), then render |

*PDF engine.* Two choices: **Typst**, which Quarto bundles from version 1.4 (Hypothesis on
the version), needs nothing else to install and handles long tables with several paragraphs
per cell; or **TinyTeX** (`quarto install tinytex`), a LaTeX distribution, which is larger and
slower and needed only for LaTeX-specific features. **Recommendation: Typst**, with TinyTeX
only if a PDF feature requires it. Which gives the closer PDF to the Word layout is decided in
the prototype.

*Next to pkgdown.* pkgdown builds the R reference, the articles and the news into `docs/`.
The Quarto book renders to `guides/_book/` and the workflow copies it to `docs/guides/`
after `pkgdown::build_site`, so one site holds both. One navigation: the pkgdown navbar has
a "Guide" entry that opens the book, and the book's navbar has a "Package reference" link
back to the site root; both use the same theme (the siblings use Bootswatch flatly, Shown)
so they look alike. Each tool keeps its own search (Hypothesis). pkgdown stays the home for
the function reference; the guide is not made of pkgdown articles.

**First build step: a one-chapter prototype.** One Part A chapter (the patterns chapter,
with the P4 card includes, a table with multi-paragraph cells, and a few citations) rendered
to HTML, Word and Typst PDF in CI and locally, then run through the fidelity script of
section 9.5. It settles Quarto in CI, next to pkgdown, the table rendering, the citation text
and the Word template before any other chapter is converted.

### 9.4 Website structure

One site: the package's pkgdown site with the book under it.

| Page | Content |
|---|---|
| Home | What the package is; how to read the guide; the package, rule and report versions |
| Curve quality control guide | A multi-page book with a sidebar table of contents, search, previous and next links: front matter, Part A, Part B, sources, appendices |
| Key terms | Part of the book (shared list with a scope tag per term); also reachable from the navbar |
| Pattern pages | 19 pages generated from the cards (P1 to P9 in Part A, L1 to L10 in Part B), identical to the card includes of Section 5 of each part |
| References | One page: every reference with its link, the chapters that cite it, and the reading level; entries without a link are listed with the citation only and marked |
| Evidence from I-SPI | The I-SPI evidence list of each part (surveys of the I-SPI data), kept apart from the literature |
| Change log | The package `NEWS.md` with the guide changes, without dates; v6 and v7 as the first edition |
| Downloads | The Word and PDF files of the book (after sign-off), and the frozen first-edition Word files |
| Package reference and articles | The usual pkgdown pages |

### 9.5 Conversion and the fidelity check

Conversion: a one-off script converts each part file to Quarto markdown, assigns anchors to
every heading, and writes `renumber_map.yml` (the old section number of v6 or v7 to the new
anchor). The markup has about a dozen constructs, so the script is small. Open technical
points, settled in the prototype (Hypothesis): tables whose cells hold several paragraphs
and bullets (the ` ;; ` cells) need Quarto list-tables or grid tables; column widths and the
first-column shading of the `map` and `card` kinds need a style or filter in HTML, Word and
Typst; and a citation such as "shown; Brown 2012" must print exactly as written, which an
author-year style does not do by default ("Brown et al. 2012"). A per-entry short form (a
field in the bibliography, printed by a filter) is the likely answer.

**Fidelity check** (proposed; `guides/tools/fidelity.R`, run in CI against `guides/frozen/`).
The numbering changes, so it compares **by anchor**, not by number:

| Compared | How | Pass condition |
|---|---|---|
| Headings | Per part, the sequence of heading texts of the rendered book against the old guide's, through `renumber_map.yml`; declared moves (the lower guide's steps 5 to 8, the merged shared sections) are listed in the map | Identical text; the order differs only where declared |
| Tables | Per anchor: count, rows and columns, every cell's text after normalising white space and quotation marks, the shading flag of the first column | Every cell identical |
| Paragraphs | Per anchor, the sequence of body paragraphs and bullets after normalising | Identical, except entries in `fidelity_exceptions.yml`, each with a reason (an intended edit such as the P4 sentence) |
| Evidence labels and the wording of conventions | Per anchor, the count and position of each of Shown, Supported, Hypothesis and Convention, including the parenthesised forms, and every sentence that contains the word "Convention" or states a cut-off as a convention | Identical |
| Citations | Every "Surname Year" string in the text | Identical |
| Numbers | The multiset of numeric tokens per anchor | Identical |
| Cross-references | Every "Section N.M" in the old text, mapped through `renumber_map.yml` to an anchor; in the rendered book, every reference resolves to an existing anchor and prints the number that anchor now has | All resolve; the printed number equals the anchor's current number; no literal old number remains |
| Shared sections | A merge report for Sections 1, 2 and 11 of the two guides: each difference between the two texts with the decision (kept for one part, or unified) | Every difference decided by the owner |
| First-level sections on new pages | `pageBreakBefore` on each first-level heading in the Word output | All present |

What this **cannot** compare (stated in the check's report): visual layout (fonts, spacing,
header and footer, colours), page numbers and where pages end, column widths as drawn,
automatic fields such as a table of contents, the numbering shown by list styles, and any
figure (the guides appear to hold none: Hypothesis). The owner reads the rendered Word, PDF
and HTML once, side by side with the frozen files, before sign-off. The first edition files
stay the deliverable until then.

### 9.6 References

One reference database, `guides/references.bib` (decision 22), with a key per entry
(surname and year, with a letter when two coincide), the usual fields, `doi`, `url` and `pmid`
where the source line has them, a field for the reading level (full, part, not obtained: the
groups of Section 11) and a field for the note that follows some entries ("what accompanied
the paper and was not read").

References today (Shown, counted by search, so approximate): the upper list has about 26
entry lines, of which 18 contain "doi:" and 2 a web address; the lower list about 70, of
which 39 contain "doi:", 5 a web address and 4 a PubMed identifier. The entries are plain
text lines; in the text they are cited as author and year, often inside the label
parentheses ("shown; Brown 2012"). Many entries have no link (guidelines, theses, books).

| Rule | Mechanism |
|---|---|
| **No reference is invented.** The migration copies the two lists | A script parses each source line into fields; every parsed entry is compared with its original line by hand; a missing DOI, page or year stays missing |
| Every citation resolves; every listed reference is cited | Citations are keys. The book's Section 11 is generated from the keys cited anywhere in the book, so it holds exactly those. A test fails when a key in the text has no entry, and when an entry is cited by neither the book nor any card |
| Cards cite the same database | The `references` lists of the cards (text and an optional help note id) become keys; the same two-way test covers them (Hypothesis: the card references correspond to entries of the guides' lists; to be checked in the migration) |
| Live links | DOI becomes `https://doi.org/<doi>`; a PubMed identifier becomes its PubMed address; a stored web address is used as is |
| Links verified | A link-check job requests each link. A 404 or 410 or a name that does not resolve fails; 403 and 429 (publishers that refuse automated requests) are reported as "not verified". It runs on a schedule and on each release tag, not on every pull request, because external sites are unreliable (Convention) |
| No resolvable link | Listed with the citation only, marked "no online source", and counted in the check's report. Nothing is guessed; whether a link found later is added is the owner's decision per entry |

### 9.7 Cards and the guide: one source

A card field that the guide quotes is **included**, not retyped. Each part's pattern chapter
(one `card` table per pattern) and the rows of its summary map that correspond to card
fields are generated into `guides/_generated/` by `cards_docs()` from `inst/cards/` and
included by the book. A card revision changes the guide at the next build, and the Word and
PDF files at the next release, with no edit of the guide text.

Where the guide has text that is not a card field, it stays guide text and a drift test
checks it where it quotes a card:
- **P4.** The earlier round trip found 18 of 19 card tables identical to the guides. P4's
  "What I-SPI shows" row has one sentence in the upper guide that the card lacks ("The
  cut-offs (5 and 10, and a headroom of 10) are a Convention; ... give the figures found at
  them"). It is added to the P4 card in the first package release (owner instruction), and
  the guide's row becomes the include.
- Every section reference in a card is an anchor token (section 9.2); a test checks that each
  token resolves to a heading of the book.
- The round-trip tools in the owner's folder (`cards_from_guides.py`,
  `cards_to_guide_rows.py`, `roundtrip_check.py`) are retired once the includes are in place.

### 9.8 Audience and style rules for the website

| Rule | Mechanical test in CI | Otherwise |
|---|---|---|
| Audience: bench analysts, downstream analysts, immunologists; statistics at one semester of graduate level | none | Owner review |
| Formal Lancet-style English, no jargon | A list of banned words and phrases in `tests/style_banned.txt` | Owner review for the rest |
| Abbreviations written out at first use in each section | A script lists every abbreviation (two to six capitals) whose first use in a section is not preceded by its expansion in that section; a human reads the list | Review of the list |
| LOD and LOQ explained once in the text and in the Key terms | A marker on the one defining sentence; exactly one marker per term in the body and one Key terms entry | None |
| Sections start on a new page in the Word and print output | The fidelity check's page-break test | None |
| Only "project 17" and "project 50" are named | A search for `project` followed by a number other than 17 or 50 (a public pattern in the repository) | Owner review |
| **Study names, antigens and features or analytes are masked** (decision 30) | Two lists. A **public** list of generic patterns in the repository (for example isotype and functional-readout name patterns, and the assay-context words the owner names in a general form). A **private** list of study, antigen and analyte names, which is **not** in the repository (a public file of names would publish them): it is read in CI from a repository secret and locally from an untracked file, so the check runs on pushes and pull requests from the same repository, not on forks | Owner review. A name found by the search fails the build and is replaced by a label (section 9.9) |
| **AI use statement present; no AI author or trailer** (decision 28) | The front matter contains the AI use statement; `AI_USE.md` exists; a CI step fails when a new commit message carries a `Co-Authored-By` or a `Generated with` line (section 9.12) | Owner review of the statement |
| No dates of analyses | A search for month names with years, ISO dates, and a `date:` key in the Quarto files; the change log uses versions | Owner review. Publication years in references are allowed |
| No statements about assays other than bead arrays and ELISA | A search for a list of other platform names | Owner review |
| No statements about how results are stored in the database | A search for table names, schema names and "stored in" near "database" | Owner review |
| Appendix A statuses start with "Available" or "Unavailable, under evaluation" | A check of that table's status column | None |
| Every reference is cited and listed | Section 9.6 | None |

### 9.9 Licence and public release (decision 26)

The repository and the website are **public**, under the **GNU AGPL version 3 or later**
(AGPL-3.0-or-later). It is recorded in `DESCRIPTION`, in `LICENSE` (the full text) and in
the website footer.

**Licence check across the suite** (Shown, from the local checkouts and the GitHub
interface):

| Repository | DESCRIPTION `License` | LICENSE file | GitHub licence |
|---|---|---|---|
| curveRcore | AGPL (>= 3) | `LICENSE.md` | AGPL-3.0 |
| curveRfreq | AGPL (>= 3) | **none** | **not detected** |
| curveRbayes | AGPL (>= 3) | **none** | **not detected** |
| curveRweights | AGPL (>= 3) + file LICENSE | `LICENSE` | (not queried) |
| curveRmetrics, curveR | AGPL (>= 3) + file LICENSE | `LICENSE` | (not queried) |
| i-spi, i-spi-compute | (application) | AGPL v3 text | AGPL-3.0 |

Findings: every package declares the same terms ("AGPL (>= 3)" is R's name for
AGPL-3.0-or-later: Supported); there is **no inconsistency of terms**, but `curveRfreq` and
`curveRbayes` have no licence file, so GitHub shows no licence for them, and the packages
differ in whether `DESCRIPTION` says "+ file LICENSE". The proposal for `curveRpatterns`:
`License: AGPL (>= 3) + file LICENSE`, a `LICENSE` file with the full text, the footer text
"GNU AGPL, version 3 or later". Dependencies (`yaml`, `jsonlite`, `DBI`, and curveRcore) are
expected to be compatible with AGPL-3.0-or-later (Hypothesis: from general knowledge of those
licences, not checked here; the licences of all dependencies are listed and checked at
build). **Decision 28:** the AGPL-3.0-or-later covers **everything in the repository, the code and the guide text**, because the content comes from analysis and is less about writing. Quoted material from the cited works keeps its own terms: quotations are short and cited (Hypothesis: no longer extract is used; to be checked in the conversion). The statement of the licence is in `LICENSE`, `DESCRIPTION`, the website footer, the book's front matter and the Downloads page.

**Pre-publication review checklist** (before the repository is made public, and again before
each release):

| Check | How |
|---|---|
| No private project data: no sample, patient or study identifiers, no row-level values | Review of every table and example; a search for identifiers in the source |
| Only "project 17" and "project 50" | The mechanical test of section 9.8 and a review |
| No codenames of studies, antigens or other projects | The owner's term list, run in CI |
| No unpublished data or manuscripts; references only as published sources | Review of the reference database: every entry is a published source (journal, report, guideline, thesis, preprint) |
| Aggregated counts and ranges from the I-SPI database may be published (decision 30), **provided study names, antigens and features or analytes are masked** | The rule tests of section 9.8 and the masking list below |
| No internal host names, addresses, file paths, credentials or personal e-mail addresses in the repository, the book, the site or the workflow files | A secret and path scan in CI (Hypothesis: a standard scanner); a review |
| The git history is public too: nothing private is ever committed, including the reading notes, the one-off patch scripts and the working folders of the owner's `dev` area | Only the converted parts and the frozen Word files are added; the `dev` folder is not copied wholesale |
| GitHub Pages is available for a public repository of the organisation | Shown: a public sibling (`curveRweights`) has Pages enabled with a public site; for the new repository the setting is switched on once at creation |

**Masking in the current guides (decision 30).** Found by searching the guides' source parts
(counts approximate: they include the reference lists and some repeated mentions). Aggregated
counts may stay; the names must go.

| Item | Where (the guides' source parts) | Action |
|---|---|---|
| **Antibody isotype and subclass names** (four subclasses and the class names, about 130 mentions in all) | Mostly the data sections (`06_data_examples`: 76 mentions in the upper guide, 33 in the lower) and the pattern sections (`03_patterns`: 35 upper, 13 lower; the lower estimates part 8; a few in the workflow parts and appendices) | Replace by neutral labels (feature A, feature B and so on, with a key kept inside one example). Whether a general mention of the class itself may stay is decision 37 |
| **Functional-readout and receptor names** (about 36 mentions) | The data sections and the examples (the lower guide's Section 8.5 gives small per-readout curve counts for three functional readouts of project 17) | Replace by feature labels; give the small counts as a range ("fewer than 25 curves each") |
| **The name of the pathogen the assay context refers to** (19 mentions, 14 of them outside the reference lists; the reference titles are published and may stay), and four antigen abbreviations (one mention each) | Question and appendix text, the standard-serum wording | Replace by "the standard serum" or "the antigen"; the published reference titles stay |
| **Worked-example titles that name an antibody subclass and a project** (two titles) | Lower guide Section 9 | "feature A in project 50" |
| **A count that identifies one other project**: "152 ELISA curves of one other project" | Upper guide front part (the standards threshold basis) | Give a range ("fewer than 200") |
| **Counts tied to one project and one analyte** (80 curves of one subclass in project 50; per-antigen shares for seven antigens of project 50 and three of project 17) | Lower guide Section 8.5 | Keep the aggregated shares; drop the names; ranges for the small counts |
| **Aggregate database counts**: "53,607 keys in 299 studies" (8 mentions), "55,765 curves" (8), "28,159 stored fits in 33 studies", "47,510 best fits", "9,220 curves merge into ..." | Sections 8 and the appendices of both guides | **May stay** (decision 30). Counts below ten ("4 studies", "7 studies") describe very few studies: given as "fewer than 10" (decision 37) |
| **The name of a published international reference standard** (two mentions) | The worked example and a standards section | A published preparation, not a study, antigen or analyte; kept unless the owner rules otherwise (decision 37) |
| **A named laboratory in a cited source** | A source-based statement | Comes from a published source; kept |
| Other project numbers | None found: the numbers that follow "project 17" in a few sentences are percentages | Nothing to change |

### 9.10 Release, hosting and versions

- **Build and hosting.** One GitHub Actions workflow builds the pkgdown site and the book and
  deploys to GitHub Pages (the siblings' pkgdown workflow runs on pushes to `main`, Shown).
  Proposed: build on every push to `main` (a development copy under `dev/`) and on each
  version tag (the release copy at the site root). Whether archives of older tags are kept
  under their own paths is not decided (Hypothesis: possible with a per-tag folder).
- **Link from the app.** The help topics gain a "Read this in the guide" link to the matching
  page. The topics themselves come from the card library rows (decision 19), so the existing "Help topic" links work offline;
  only the guide link needs the internet, and its base address is a setting of the app so that
  an installation without internet access can hide it (Hypothesis: a small setting to add).
- **Versions.** A guide edit is a package release (a patch for corrections of wording, a minor
  for new content). The page footer, the Word and PDF title page and the Home page show the
  package version, the rule version (`cards-1.0`) and the report version
  (`fit-diagnostics-report/3.0`). The change log records v6 and v7 as the first edition.

### 9.11 Release split, effort and risks

The release is split (decision 25): `v0.1.0` has the engine, cards (with the P4 sentence),
thresholds, fetch, fingerprint, generator and help topics, and a pkgdown site for the
functions; `v0.2.0` has the book, references, website, Word and PDF generation and the
checks. The stored-results path needs only `v0.1.0`.

Relative effort (not estimated in days; Hypothesis): converter, small; reference migration
with the by-hand comparison of about 100 lines, medium; the single-book restructure with the
merge report of the shared sections, medium to large; the Word and Typst templates (styles,
shading, numbering, page breaks), medium to large; website structure and shared fragments,
medium; fidelity tool with the renumbering map, medium; CI for Quarto, pkgdown, deployment
and link checks, medium; the pre-publication review, small to medium; the owner's read of
the converted book, the largest single item.

| Risk | Handling |
|---|---|
| Conversion changes wording, a table cell, a label or a citation | The fidelity check; frozen Word files stay the deliverable until it passes; exceptions listed with reasons |
| Renumbering breaks a cross-reference ("Sections 8.2 and 8.4", the appendix references) | Anchors and tokens (section 9.2); the cross-reference check of section 9.5 |
| The differing section structures of v6 and v7 (steps split across chapters, 5 against 9 subsections of Section 7, one against three worked examples) cost text moves or part-specific sections | The template allows part-specific sections; every move is declared in the map and the merge report; no text is rewritten |
| The convention wording or an evidence label is lost in the merge of shared sections | The label and convention checks per anchor; the merge report decided by the owner |
| Tables with multi-paragraph cells render badly in Word, PDF or HTML | Prototype on the largest tables first |
| Citation text differs from the short form | Per-entry short form and a filter; the check compares every citation string |
| Link rot and sites that block automated checks | Scheduled check; 403 and 429 reported separately; entries without a link flagged, never guessed |
| Private material published by accident | Section 9.9: the checklist, the term lists and the scan; only converted parts enter the repository |
| Quarto in CI and next to pkgdown is untested | The one-chapter prototype is the first build step |
| Two review burdens at once (worker and guide) | The split release |


### 9.12 Authorship, AI use and the rules for the package (decision 28)

**Licence.** AGPL-3.0-or-later for everything in the repository, the code and the guide text
(section 9.9), because the content comes from analysis and is less about writing.

**Authorship.** The owner is the author and is responsible for everything in the repository,
the guide and the website. **No Claude, and no other AI, is a co-author or appears in a commit
trailer.** This is the policy of the I-SPI repository, whose `AI_USE.md` says that commits "do
not carry an AI co-author trailer; this document is the project's disclosure instead" (Shown).

**`AI_USE.md` in the package.** It follows the structure of the one in the I-SPI repository
(Shown; read for this note): a short statement of purpose; a **summary table** (tool, where it
was used, where it was not used, accountability); **what the assistant did**; **what people
did**; **how output is verified**; **data and privacy**; **reproducibility and provenance**;
**contact**. The package's version describes the package and the guide: the assistant helped to
write code, tests and documentation, to read and summarise sources into reading notes, to run
analyses and checks, and to draft and edit text from the owner's analyses; the owner set the
questions, decided what the guide claims and how strongly (the evidence labels), reviewed
every statement and approved every commit and release. The exact wording is the owner's
(decision 39, open); the structure and the facts above are the proposal.

**The AI use statement in the guide.** A short section in the book's front matter ("About this
guide", under a heading such as "How this guide was made: the use of AI"), repeated on the
Downloads page and on the title page of the Word and PDF files. It describes the AI's role in
creating the guide, says that the owner is the author and holds all responsibility, and points
to `AI_USE.md`. The same text is the source for all three places (one fragment, included), so
they cannot differ.

**Rules for the package.**

| Where | Rule |
|---|---|
| `CONTRIBUTING.md` (commit rules) | Commits carry the owner's authorship only: no `Co-Authored-By` line, no `Generated with` line, no AI name as author, in commits or in pull request descriptions. Disclosure is `AI_USE.md` |
| Release checklist | Before each tag: `AI_USE.md` reviewed; the guide's statement present in the book, the Downloads page and the Word and PDF files; no trailer in the commits of the release range |
| CI check | A workflow step on each pull request, with the full history fetched, fails when a commit in the range (and the pull request description) contains a `Co-Authored-By` or a `Generated with` line, case-insensitively. It checks new commits; it does not rewrite history. It is practical for pull requests; a direct push to `main` is prevented by requiring pull requests on `main`, as in the I-SPI repository (Hypothesis: the same protection can be set for the new repository) |
| Rule tests (section 9.8) | The statement is present in the front matter; `AI_USE.md` exists |

## 10. Rollout order

**curveRcore 0.15.0 first, then curveRpatterns, then compute pins them** (decisions 11 and 20:
migrations and snapshot release with curveRcore, so there is no loop). The backfill finishes
before the app release is relied on (decision 5). The guide is a separate workstream.

| Step | Repository | Release | Depends on |
|---|---|---|---|
| 0 | I-SPI | patch: split the report file (no change of behaviour) | v1.12.2 (merged) |
| 1 | curveRcore | **0.15.0** | nothing |
| 2 | curveRpatterns | **v0.1.0** (new, public) | curveRcore 0.15.0; step 0 |
| 3 | i-spi-compute | next minor | steps 1 and 2; the generated migration applied to the database first |
| 4 | i-spi-deployment | next release | step 1 (the release assets) |
| 5 | k8s-madi | worker image bump on the four tiers | step 3 image |
| 6 | backfill | patterns jobs, project 17 and 50 first | step 5 |
| 7 | I-SPI | next minor, then the k8s-madi bump | step 6 |
| 8 | curveRpatterns | **v0.2.0** (guide and website); the Quarto prototype is its first step | step 2; independent of steps 3 to 7 |
| 9 | curveRcore **0.16.0**, I-SPI | the 20 older schema help notes move (decision 31, recommended timing) | steps 1 and 7 |

Each step is its own pull request and tag, merged and tagged by the owner, with the changelog
or NEWS header written for the release before the merge. A rule revision follows decision 17:
workers, publish, backfill, then the app if it needs a change.

## 11. Build checklist by repository and release

Work items and how each is verified, in the order of section 10.

**Step 0. I-SPI, patch**

| Work item | Verification |
|---|---|
| Split `fit_diagnostics_report.R` into the findings engine and the text builders (decision 19, consequence 1) | The existing tests pass unmodified; the notice, layers 1 and 2 and the strip text for one experiment of project 17 are identical before and after |

**Step 1. curveRcore 0.15.0**

| Work item | Verification |
|---|---|
| Move migrations 001 to 017 by an ordinary commit into `inst/sql/history`, with `MANIFEST.csv` (SHA-256 and source commit per file); the legacy file to `history/legacy/` | The hash test passes; the manifest's source commits match `git log -1` in `i-spi-compute` |
| Move `R/calib_schema.sql` to `inst/sql/calib_schema.sql` and edit it: prerequisite block, the ten new tables (diagnostics tables, `schema_migrations`, `calib_schema_help`), explicit constraint and index names, the ledger insert, the header | Test 1 (the snapshot loads on an empty database with `psql`; a second load changes nothing) and test 2 (the contract object agrees) pass |
| **Migration generator, drift test and round-trip test** (`schema_migration_sql()`, `schema_drift()`, `generate_migration.sh`, `build_scratch_schema.sh`). **The largest item of 0.15.0**; the first version covers **tables, columns, sequences, defaults, constraints, indexes, views, functions, triggers and the ledger bootstrap** (decision 42); type changes, renames, drops and backfills are REVIEW blocks or refusals | Test 3 passes and also **fails** when a column is altered; test 4: a database built from the **old `R/calib_schema.sql` at v0.14.2** gets a generated script that adds the ten tables and the ledger, applies with `psql`, then the drift test passes and a second generation is empty; the seeded rows survive; the REVIEW blocks match the expected list (none for 0.15.0) |
| The same round trip on a **copy of the real schema state** (a schema-only copy, or read-only introspection output, kept out of git) | The owner reads the generated script; after it is applied the drift test passes (run locally, test 5) |
| The registry and `calib_contract()`, `calib_contract_tables()`, `calib_schema_sql()`, `schema_status()`, `check_schema()`, and the validator of the diagnostics tables; the covered contracts moved in | Registry tests; `check_schema()` accepts a valid subset and rejects a missing or retyped column |
| Reword comments, the three Rd pages and the SPEC files; add `calib_diag_SPEC.md`; replace the file-reading tests with the Postgres tests | `R CMD check` clean; no reference to `R/calib_schema.sql` remains |
| Release assets: `calib_schema.sql`, `history.tar.gz`, the data scripts if any, `SHA256SUMS` attached by the release script | A CI step checks each asset against the tag; the fetch command of section 5 passes on a clean machine |
| A Postgres service container in CI; `skip_if_no_pg()` locally | The job is green; `devtools::test()` passes on a machine without Postgres |
| `_pkgdown.yml` entry for **every** new exported function; `calib_schema_version()` 0.9.0; `NEWS.md` (BREAKING for readers of the file) | `pkgdown::check_pkgdown()` before the pull request and the CI pkgdown result before the tag (the `POSTERIOR_NOISE_MAX` lesson) |

**Step 2. curveRpatterns v0.1.0**

| Work item | Verification |
|---|---|
| Create the public repository: `LICENSE` (AGPL-3.0-or-later), `DESCRIPTION` (Imports curveRcore 0.15.0), `AI_USE.md`, `CONTRIBUTING.md` with the commit rules, the trailer-check workflow | The trailer check passes; the pre-publication checklist (section 9.9) is signed before the repository is made public |
| Move the engine, the findings engine, the fetch SQL, the cards (with the P4 sentence), thresholds, generator, help topics and tests | The moved tests pass unchanged; the generator's drift test passes |
| `schema_uses.R` (declared tables and columns) and the CI call of the scratch build and `check_schema()` | The check passes against curveRcore 0.15.0 |
| The fingerprint function and the publish step (rules, cards, topics, schema help notes of the new tables) | The app-side and worker-side fingerprints are equal on one experiment; a publish writes the three reference tables and the new notes |
| pkgdown site for the functions; release scripts | `pkgdown::check_pkgdown()`; the tag script runs in dry mode |

**Step 3. i-spi-compute**

| Work item | Verification |
|---|---|
| Pin curveRcore 0.15.0 and curveRpatterns v0.1.0 (Dockerfile, workflow `env:`, image labels, the SHA-resolution loop) | The image builds; the labels carry the pins |
| Remove the migration files (a README points to curveRcore); `schema_uses.R`; CI runs the scratch build and `check_schema()` | CI passes; it fails when a declared column is changed in a trial branch |
| `patterns` script type with `publish_rules`; second queue key and routing; automatic enqueue; API model and validation | The five queue checks of section 3 on a non-production tier; a fit submitted after a patterns job starts first |
| End-to-end scripts use the scratch-build script; `DEPLOYMENT.md`, `README.md`, tag scripts, workflow comments updated | The end-to-end run passes on a throwaway Postgres |
| **Before the image rolls:** someone with R and read-only access runs `generate_migration.sh` for the database; the owner reads the script and applies it with `psql` on a **copy** first, then on the database | The ledger shows the generated row; `schema_drift()` reports no difference; `check_schema()` with compute's declared subset passes |

**Step 4. i-spi-deployment**

| Work item | Verification |
|---|---|
| The how-to of `psql` commands (tag and schema version at the top, fetch, new install, the generated script for an existing install, verification queries); delete `20_calib_schema.sql` and the "Updating" step; update `local/README.md`, `NEWS.md` | A new install on an empty database using only the how-to ends with `calib_schema 0.9.0` and a `snapshot` ledger row with the release's hash; `tools/compare_schema.py` finds no difference from a production dump other than the documented ones; the existing-install path (generated script) is rehearsed on a copy |

**Step 5. k8s-madi**

| Work item | Verification |
|---|---|
| Bump the worker images on the four tiers (commit locally; the owner pushes); check the pods | Pods run the new image; one patterns job runs end to end on a tier |

**Step 6. Backfill**

| Work item | Verification |
|---|---|
| Publish the rule version; patterns jobs with `trigger = backfill` on the low key | Every experiment in use has a current run; the identity test (stored against live) passes on the project 17 and project 50 experiments |

**Step 7. I-SPI, next minor, then k8s-madi**

| Work item | Verification |
|---|---|
| Rehydration of stored rows; card library reader; topic cache; warning states; recompute button with the API client in the hosting modules; queue box changes and the summary; post-job notification from the stored run; bundle frames, data dictionary and manifest entries (no package, no curveRcore, no new pin) | Unit tests for the states and the rehydration; the strip, tab and overview show stored rows in under 2 s (target); the button reaches a finished job and clears the warning; a bundle opens in the current readers; browser check of the strip, tab and overview |

**Step 8. curveRpatterns v0.2.0 (the guide)**

| Work item | Verification |
|---|---|
| **The one-chapter Quarto prototype first** (HTML, Word, Typst PDF; the owner's local setup); then the conversion, `references.bib`, the single book, masking, the AI use statement, the Downloads page | The fidelity check, the two-way citation test, the link check, the style and masking rules, and the AI statement test pass; the owner reads the rendered files side by side with the first edition |
| Pages enabled; the pre-publication checklist run again; the site made public | Checklist signed |

**Step 9. curveRcore 0.16.0 and I-SPI (later)**

| Work item | Verification |
|---|---|
| The 20 older schema help notes move to `inst/help/schema`; the app reads `calib_schema_help` and drops `src/help/schema/*.yaml` | The help pages and the data dictionary are unchanged for the old tables; the registry loads from the rows |

## 12. Risks and open questions

| Risk | Handling |
|---|---|
| A rule revision leaves rows not current until the backfill finishes, and the warning shows meanwhile | Decision 17: workers, publish, backfill, then the app |
| The app is released before the backfill | Section 10 order; the warning states are the safety net, not the plan |
| Several repositories must release in order (curveRcore, curveRpatterns, compute, deployment, the app) | Section 10; each pin is checked by the drift test and by compute's CI check |
| Moving the history changes a file by accident | The hash manifest and its test; the source commits are recorded |
| The generator's scope grows from the calib tables to the whole project schema (decision 45) | 0.15.0 becomes much larger: the snapshot gains the core tables, six functions, two triggers and about 20 sequences, and the comparison covers every object kind. Mitigation: a first scratch build from `10_ispi_core.sql` before anything else; one round-trip test per kind (test 4b); the owner reads every generated script; if the schedule needs it, the release may be split (0.15.0 calib, 0.16.0 core), at the price of a mixed period |
| The generator misreads a database and writes a wrong script | It is conservative: additive changes only are executable, the rest is a REVIEW block or a refusal; a precondition on the database fingerprint; the script is read before it runs and applied on a copy first; the round-trip tests (section 5) |
| The snapshot is edited wrongly (it is the hand-edited source) | Tests 1 to 4 run for every change; the contract object is checked against it; a changed column, a missing sequence, a missing constraint or a missing trigger must each make the drift test fail (it is tested that the test can fail) |
| The prerequisite block of the snapshot differs from the real core objects | A real install loads the core schema first and the block then creates nothing; the block is generated from the contract's `external` declarations (decision 40) |
| A privileged role is needed to apply a script | The table owner applies it with `psql`, as today; the R functions never write to a database |
| An operator cannot reach GitHub from the database host | Files are fetched elsewhere and transferred; the checksum check is the same |
| A change to a contract column needs a curveRcore release | Pattern ids and rule text are not in curveRcore, so a new card needs none; the card library is data, so a card revision needs none; a schema change always needs one, by design |
| Missing `_pkgdown.yml` entries fail a site build | The lesson of `POSTERIOR_NOISE_MAX`: entries are added with the code and the check is run before the tag |
| curveRcore's CI now needs a Postgres | A service container; local runs skip when none is found |
| The two-key queue behaves differently from the documentation | The five checks of section 3; the dedicated tier as the fallback |
| The report file split changes behaviour | Step 0 has no behaviour change and runs the existing tests |
| Layer 3 is stored at the settings the worker saw | A settings change makes the run stale (decision 9) |
| The conversion and the merge into one book change the text, a label or a cross-reference | Sections 9.5 and 9.11 |
| Public release exposes private material, or an AI trailer enters the history | Sections 9.9 and 9.12: the checklist, the term lists, the scan and the trailer check |
| Link rot in the reference list | Section 9.6 |
| Quarto and its use in CI are untested here | The one-chapter prototype is the first build step |

**Open questions.** Decisions 14 to 38, 40 to 51 and G are in the table at the top. One item is open:

| # | Question | Status |
|---|---|---|
| 39 | The wording of the AI use statement and `AI_USE.md` | **The owner will write it later**, before v0.2.0 |

## 13. What was verified, and what could not be

**Verified in the repositories** (read or counted; basis of decision 20 and section 5):

| Statement | Status |
|---|---|
| The schema component is `calib_schema` 0.8.0; the canonical SQL is the hand-kept `R/calib_schema.sql` with 22 tables, 47 constraint lines, 2 index statements and 1 view; the file is in `R/`, which an installed package does not carry | **Verified** |
| The contracts cover `calib_weights` and `calib_weights_fit` (62 rows), `calib_controls`, `control_reference` and the estimate columns of `calib_standards` (87 rows), and the 12 posterior columns of `calib_samples` (`posterior_columns()`); they hold no defaults, foreign keys, checks or indexes; **6 of the 22 tables have any coverage and 16 have none** | **Verified** (counted) |
| Four curveRcore test files read the SQL file; the other mentions are comments, Rd pages, two SPEC files and `NEWS.md`; nothing in pkgdown, `DESCRIPTION`, `.Rbuildignore` or the release scripts names it | **Verified** (search) |
| The migrations 001 to 017 are hand-written SQL files in `i-spi-compute`; five tables the worker writes (`calib_draws`, `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`) are created by none of them and are defined only in the curveRcore file | **Verified** (migrations README) |
| The only comparison found between the database and the contract is the runtime version check `bf_check_schema()` | **Verified** (only use of `calib_schema_version()` in the worker scripts) |
| `i-spi-deployment/db/20_calib_schema.sql` is a verbatim copy of the file at tag v0.7.1 and its README tells maintainers to copy the file at each new curveRcore tag; `deploy_ispi` vendors an older baseline | **Verified** (headers and README) |
| The app image installs no curveR package, the app code calls no curveRcore function (the mentions are comments), and its tests do not read the schema file | **Verified** (Dockerfile and search) |
| Existing pins: the worker image pins curveRcore by exact tag; packages declare minimum versions | **Verified** |
| GitHub Pages is enabled with a public site for a public sibling (`curveRweights`); `curveRfreq` and `curveRbayes` have no licence file and GitHub detects none for them | **Verified** (GitHub interface) |
| No test or CI step compares migration SQL with the contract or the schema file | **Supported**: none was found in the worker tests or the workflow files by search; absence cannot be proved. It agrees with the owner's reading, which is an inference the search did not contradict |

**Not verified:**

| Item | Why |
|---|---|
| Timings on any experiment other than the one measured; the cost of the post-job pass in the app | One experiment was profiled (read-only, in the app pod); the post-job code path was read, not timed |
| Multi-key `BLPOP` in the supervisor's client, worker count per tier, cancel and status counts with two keys | Documented Redis behaviour only; the five checks in section 3 settle it before build |
| That the supervisor can enqueue a follow-up job after a fit job | Not read in full |
| That the worker image has `yaml` and what else the package needs | Transitive packages were not checked |
| That the stored-fit tables carry change stamps usable as a fingerprint; the delete behaviour of the unit-curve foreign key | Not inspected |
| Whether the API returns a job's `params` in its listing; how the Compute fits panel is gated by role | `list_jobs`, the status model and the gating were not read in full. The job record read has no owner field, so the queue summary identifies jobs by the session's own job ids and by their curve ids touching the experiment |
| Decision 19: the size of the stored layer 3 detail; whether the text builders can be separated from the engine without shared helpers; whether the help registry can reload from a changing cache folder; whether the worker can publish the rules inside the normal run | Section 4 |
| Decisions 33 to 36: that the release-asset fetch command, `sha256sum -c` and the `psql` steps work as written; that the database host or an on-premises operator can reach GitHub | Written from documentation; not run. Offline hosts use files fetched elsewhere |
| Decision 20: that the catalogue (types, defaults, constraints, indexes, views, through `pg_get_constraintdef`, `pg_get_indexdef`, `pg_get_viewdef`) can be compared stably across Postgres versions, and the effort of the comparison | Not tried; it is the heavy part of the generator, which is why decision 42 adds a round-trip test for each kind of object (sequence, constraint, function, trigger) |
| Decision 20: that a script generated for a database made from the old file at v0.14.2 (and for a copy of the real schema state) adds exactly the ten new tables and the ledger, with no REVIEW block | Not tried; the real-state test needs a schema-only copy from the owner |
| Decision 20: that `generate_migration.sh` can create a scratch database on a server the operator controls (it needs the right to create a database) | Not tried |
| Decision 20: which of 001 to 017 change data | Found by a search for statements at the start of a line; an indented `INSERT`, `UPDATE` or `DELETE` could be missed |
| Decision 34: which core objects (`xmap_*`, `sample_for_fit`, `control_for_fit`, `resolve_settings`, `curve_lookup`) a migration needs in order to run, and whether guarded minimal definitions suffice | The references were counted by search, not traced (decision 40) |
| Decision 28: that the trailer check is practical in CI (the full history fetched; a direct push to `main` prevented by requiring pull requests) | Not set up for the new repository |
| Decision 30: that the masking list is complete | Found by searching the guides' source parts; counts are approximate and include the reference lists |
| Which columns the engine actually reads (the fetch uses `t.*`) and what the three standards summaries read | A one-off audit of the engine's code is needed |
| That a database built from the migrations alone lacks the five tables, and that the deployment repository's copy lacks the 12 posterior columns | Inferred from the README and the version label; no scratch database was built |
| That the curveRcore contract pattern extends cleanly to these tables | Read the weights and control contracts and the 0.6.0, 0.7.0 and 0.13.0 changes; not built |
| Quarto in CI and next to pkgdown; its version bundled with RStudio; Typst bundled with the Quarto version; list-tables and grid tables in Word; a per-entry citation short form; Word styles for shaded columns and page breaks | Quarto is not installed on this machine; none of it was tried. The setup steps come from Quarto's documentation |
| Whether the numbering can be derived from `_quarto.yml` without rendering | Not tried |
| The page-break mechanism of the builders | Seen in the code, not traced |
| Reference counts (about 26 and 70 entry lines; 18 and 39 with "doi:") | Counted by search, including a few lines of introduction; not checked entry by entry |
| That the card `references` correspond to entries of the guides' lists; that the guides hold no figures | Not compared; the builder emits text and tables only |
| Licences of the dependencies (`yaml`, `jsonlite`, `DBI`) and of `curveRweights`, `curveRmetrics`, `curveR` on GitHub | From general knowledge and the local files; not checked at build |
| That Pages can be enabled for the new public repository | Shown for a public sibling repository only |
| Row counts and storage size of a run; behaviour on ELISA and other platforms | Not counted; not run |

## 14. As built: curveRcore 0.15.0 (branch `schema-0150`)

The first release of the build order is written, tested and pushed; it is not yet tagged. This
section records what was built, where it differs from the proposals above, and what is left.
Everything here is **Shown** (run on a local PostgreSQL 16 server) unless marked.

### What was built

| Item (section 11, step 1) | Built | Verification |
|---|---|---|
| Migrations moved as an ordinary commit | `inst/sql/history/`: **16 numbered files, 002 to 017** (there is no file 001), the legacy keying script in `history/legacy/`, the old README, and `MANIFEST.csv` with SHA-256, size and source commit per file | A test keeps every copy byte-identical to its recorded hash (59 checks); it fails when a file is altered |
| Snapshot moved to `inst/sql/calib_schema.sql` and caught up with the live database | `calib_samples.agroup` is `varchar(128)`; the check `calib_samples_pcov_gate_class_chk` and five indexes were added | The four contract and manifest tests pass on the moved file |
| `inst/sql/core_schema.sql` (decisions 45 and 47) | Made from the production-derived core dump: `CREATE ... IF NOT EXISTS`, `CREATE OR REPLACE` for functions and views, 21 catalogue-guarded blocks for constraints and the identity column, triggers dropped and recreated; `project_id > 0` (decision 50); six indexes added; both `curve_lookup` group indexes kept (owner decision) | Loaded with the calib file twice into an empty database: no error, identical dump; columns and indexes identical to the live database, constraints equal apart from text differences between server versions |
| The ten new tables | Eight diagnostics tables, `schema_migrations`, `calib_schema_help`; schema version 0.9.0; the load writes its own ledger row once | 24 checks of keys, checks, cascades and the ledger row |
| The generator and the drift test | `schema_introspect()`, `schema_fingerprint()`, `schema_allowed_differences()`, `schema_drift()`, `schema_migration_sql()`, `schema_scope()`; `build_scratch_schema.sh` and `generate_migration.sh` | 12 test groups: each object kind reported when removed, a generated script applied and a second generation empty, a sequence value never lowered, a restored trigger fires, a restored constraint rejects, violating rows stop the whole script, REVIEW blocks stay commented, a script refuses to run on another database, and a database built from the previous release reaches the snapshot |
| The contract registry | `calib_contract()`, `calib_contract_tables()`, `calib_schema_sql()`, `check_schema()`, `schema_status()`, `validate_diag_table()`; 15 tables | Every column, type and nullability of the 15 tables agrees with a database built from the snapshot, and no column of those tables is undescribed |
| Release assets and CI | `make_release_assets.sh` (two snapshot files, `history.tar.gz`, `SHA256SUMS`; two builds gave the same checksums); `test.yaml` with a PostgreSQL service container; a pkgdown index check | The assets verify with `sha256sum -c`; **the workflows have not run on GitHub yet** (Hypothesis that they pass) |
| Documentation and version | `calib_diag_SPEC.md`, the older SPEC files point to the snapshot, `NEWS.md`, version 0.15.0; two existing documentation warnings fixed; the settings seed script moved to `inst/sql/data/` | `R CMD check`: 0 errors, 0 warnings, 2 notes (a worktree artefact and an existing code note); whole suite 1,227 expectations passed, none failed; without PostgreSQL the 17 database tests skip |

### Where the build differs from the proposals

| Proposal | As built | Why |
|---|---|---|
| Card column `end` | `card_end` | `end` is a reserved word in SQL |
| Pattern key (`run_id`, `unit`, `curve_id`, `pattern`) | `pattern_row_id` is the key; the grain is a unique index with an empty `curve_id` counted as one value | A key cannot hold an empty value |
| Ledger: id, kind, versions, hash, fingerprint, time, user | Also `review_pending` (REVIEW blocks left unapplied) and `note`; the snapshot's own ledger row has no hash, since a file cannot contain its own hash | The release carries `SHA256SUMS` for the files |
| Generator compares the catalogue text | **Views are compared on a canonical text**: each definition is read back through a temporary view in the scratch session until it stops changing | PostgreSQL does not write a view's text back the same way after recreating it, and versions differ (this was found when a recreated view looked different from its original) |
| The 14.12 against 16 text difference as a risk | Confirmed for constraint text; the generator requires the scratch database on the target's own server (`generate_migration.sh` builds and removes it there) | The hypothesis of section 13, "the catalogue can be compared stably across Postgres versions", is **Shown false for constraint text**; the scratch on the same server removes it |
| The allowed difference as configuration | `schema_allowed_differences()`, a function returning a table; it is named in the script header and in the drift report | Easy to test and to extend |
| A single `schema_migrations` insert | A generated script that changes something also writes the schema version in force and one ledger row; a clean database gets no script and no row | One row per applied change |
| Contract check by reading the SQL file | `check_schema()` reads the database; the older text-reading tests stay as an additional check | The database is the thing that must agree |

### What the build answered from the list of unverified items

| Item | Answer |
|---|---|
| That the migrations moved without change | Shown by the hash manifest and its test |
| That the generator can create and drop a scratch database | Shown on a workstation server; **not yet on the server that holds the real database** (test 5) |
| That a database from the previous release reaches the snapshot | Shown from the released calib file plus the current core file; the only change left is the `agroup` width, a REVIEW block |
| The effort of the generator | It was the largest item, as estimated; the object kinds beyond the first estimate (sequences, triggers, functions, identity columns, row pre-checks) were all built and tested |

### Still to do

1. **Test 5:** done on the production structure (update below); the script for the real database is generated and kept outside git, and **not applied**: the owner reads it first and applies it with `psql` once 0.15.1 is released.
2. **The first CI run** passed (package check, tests against a PostgreSQL 16 container, release assets, pkgdown).
3. **The release:** v0.15.0 is tagged and published with its four assets; v0.15.1 follows.
4. **The next steps of section 10:** `curveRpatterns` v0.1.0, then i-spi-compute, `i-spi-deployment` (the `psql` how-to and the retirement of its `10_` and `20_` files), k8s-madi, the backfill and the app.
5. **Question 39,** the AI use statement, still the owner's to write.

### Update: test 5 on the production structure, and curveRcore 0.15.1

Test 5 was run (Shown). The owner made a schema-only copy of the database behind the apps with
pgAdmin's Backup (plain format, schema only, no owners or privileges; kept outside git; it holds
no table data) and it was loaded into a scratch database on a local PostgreSQL 16 server with no
error. The released generator (0.15.0) was run on it, then the corrected one (0.15.1).

| What was found | What was done |
|---|---|
| Four check constraints in production have the right definition under another name (`calib_draws_param_scope_chk`, `calib_draws_sample_kind_chk`, `calib_samples_censor_class_chk`, `calib_samples_censor_type_chk`); the 0.15.0 snapshot left them unnamed, so new databases got `..._check`, and the generator would have **added a second copy of each** and listed the production one as extra | The snapshot names them as production does (schema 0.9.1) |
| A missing and an extra object with the same definition could not be told from a new and a stray object | The generator and the drift test **pair them as a probable rename** (`status = "renamed"`); the script gets a REVIEW block with the commented `RENAME`, and nothing is added or renamed |
| The production structure against the corrected snapshot | **37 executable statements**: the ten new tables, their 21 constraints and 6 indexes; **0 REVIEW blocks**; the one listed difference named in the header; **94 objects not in the snapshot reported, none dropped** (42 tables, 31 sequences, 14 functions, 7 views: the retired objects of decisions 46, 49 and 51; none of the 14 functions has a caller in the app, the worker or the packages) |
| The script applied to a copy of the copy | The drift test then shows only the 94 extras; a second generation is empty; one `generated` ledger row (schema 0.9.1, curveRcore 0.15.1) |
| `check_schema()` on the copy | Before: exactly the ten new tables missing, and the five existing contract tables match production column by column; after: 0 problems |

The hypothesis of section 13 that the generator could create its scratch database on the server
that holds the database is **still not shown for the real server**: the scratch database was on
the workstation server, with the copy loaded there, so both sides were read by the same version
(PostgreSQL 16). The production server runs PostgreSQL 14.12.

| # | Decision (added) | Choice |
|---|---|---|
| 52 | The `ispi_export` schema | **Stays outside the generator, the snapshot and the drift test.** It is an add-on, defined by `i-spi-deployment/db/40_ispi_export.sql`, for applications that are combined with the data-portal; the generator's scope is `madi_results`, `madi_lumi_users` and the one `public` function a project trigger calls (decision 45), so nothing in `ispi_export` is ever reported as extra or changed |

The corrected build is in curveRcore 0.15.1.
