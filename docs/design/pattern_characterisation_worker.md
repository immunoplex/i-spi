# Pattern characterisation in the compute worker — design note

Status: proposal. The owner has decided the points in the table below. The questions that
remain open (section 12) are the ones that the latest decisions raised. Nothing in this note
is built. It assumes the engine speed-up of v1.12.2 (merged) and says why the worker still
needs it.
Related: `docs/design/fit_diagnostics.md` (sections 8 to 12).

Evidence labels used for claims that need one: **Shown** (measured, or read in the code or
the repositories in this work), **Supported** (follows from documented behaviour, not tested
here), **Hypothesis** (not checked), **Convention** (a choice, not a finding). Section 13
lists what could not be verified.

**Architecture statement (owner).** `curveRpatterns` defines structure and methods and
**sends jobs** to the API and the worker tiers; the jobs fill the `calib_*` data contract
that curveRcore defines. The matching cards and diagnostics reach the I-SPI app like all
other data. This statement is the basis of decision 19 and bears on question 20 (sections 4 and 5).

## Decisions made

| # | Decision | Choice | Consequence |
|---|---|---|---|
| 1 | Findings and patterns | Both are stored from the same worker pass, under one run, in **separate tables** | The strip, the Fit diagnostics tab and the overview need no fetch of the 15 tables for layers 1 and 2; the two halves cannot disagree |
| 2 | Where the shared engine lives | A **new package repository in the curveR suite** named **`curveRpatterns`** (decision 16), built, versioned, pinned and released like curveRcore, curveRbayes and curveRweights | The worker installs the tagged package; the app does not (decision 19) |
| 3 | Recompute | Automatic after each fit job **plus** a recompute button in the app that sends a request to the compute API (same API and key path as fit jobs), which enqueues the patterns job on the worker | A `patterns` script type in the client, the API and the worker; the hosting modules receive the API client (section 6) |
| 4 | Queue | A **second queue key on the same workers**, lower priority than fits | Fits are served first. The multi-key behaviour is unverified and is checked before build (section 3) |
| 5 | Stale or missing rows | A **label warning** that points to the queue status, where the patterns job shows. **No live computing in the app** (the slowness). **Stale old rows are hidden** under the warning | Until stored rows exist for an experiment, the strip, tab and overview show only the warning, so the backfill must run before the app release is relied on (section 5) |
| 6 | Who owns the cards and the logic | **`curveRpatterns` owns** the cards, the detectors and their logic, the finding map, the thresholds, the **cards documentation generator**, the generated help topics and reference page, the evidence record (labels and sources), and also the **QC guide and its website** (decisions G and 27). The cards, the logic, the literature review and the database of fitted curves will grow and be revised without a release of the I-SPI app | The app keeps only the rendering; a card or threshold revision is a package release followed by a backfill; the guide includes the card fields instead of retyping them (section 9) |
| 7 | Bundles | The RData, JSON and Excel bundles carry the stored tables as **additive frames**. The **bundle format number stays 3**. The new tables are recorded in the **bundle manifest** | The check that existing readers ignore unknown frames is in the test plan (section 8) |
| 8 | Retention | The **latest two runs** per experiment are kept; the run row survives after its detail rows are pruned | Pruning is part of the worker's write transaction (section 5) |
| 9 | Settings and staleness | A **settings change alone makes stored findings stale**; the settings fingerprint is part of `input_hash` | A change of a setting shows the warning until the next run (section 5) |
| 11 | Where the new tables are defined | The tables are added to the **curveRcore data contract and the calib schema** (component `calib_schema`, now 0.8.0), **not** as an independent schema component. curveRcore **releases first** | A curveRcore release (proposed 0.15.0, schema 0.9.0) precedes `curveRpatterns` v0.1.0; compute pins the new tag (sections 5 and 10). **How the SQL for the schema is produced and where it lives is question 20, open** |
| 14 | Who presses the recompute button | **Users who can compute fits** | The button reuses the rule that shows the Compute fits panel (section 6) |
| 15 | Queue summary | **A small queue summary beside the warning** | The summary and the gaps it closes are specified in section 6 |
| 16 | Package name | **`curveRpatterns`**, in the style of the curveR suite (capital R, lowercase plural: `curveRcore`, `curveRfreq`, `curveRbayes`, `curveRweights`, `curveRmetrics`; the repository names were listed and agree). The owner wrote the name in three ways in discussion; this spelling is the one that matches the suite | Used throughout; no spelling question remains |
| 17 | Version mismatch between worker and app during a rule revision | **Roll the workers first and backfill, then the app.** A run newer than the app's rules is shown with an information line; a run older than the app's rules is hidden (not current) | Rule revisions follow the order in section 4. Under decision 19 the card text always matches the run, so the comparison is between the run's report-format version and the formats the app's text builders understand |
| 18 | Literature notes | **Only the literature notes that the cards cite** move into the package; ids unchanged | A package test fails when a card cites a note the package does not ship (section 4) |
| 19 | App and the card library | **Option B.** The static card library (id, title, end, the card fields the app displays, evidence labels, thresholds, finding map, help topic text, rule version) is stored in small **reference tables of the curveRcore contract**, written by the worker when a rule version is published. The app reads them like any other `calib_*` table and **does not install `curveRpatterns`** | The app image gets no `curveRpatterns` and, as the app calls no curveRcore function and installs no curveR package (checked), **no curveRcore pin either**. Three consequences accepted: the report file is split (text builders stay in the app, the findings engine moves), layer 3 is served from detail stored per unit, and the help topics reach the registry from a cache folder (section 4) |
| 21 | Quarto | **Install and fully use Quarto** (guide, website, Word and PDF output) | CI installs Quarto; a first-time setup guide for the owner and a one-chapter prototype as the first build step are in section 9 |
| 22 | Reference database format | **BibTeX** | `guides/references.bib` (section 9) |
| 23 | Downloads | **Word and PDF**, after the fidelity sign-off, generated from the same source, on a Downloads page and attached to the release | Section 9 |
| 24 | Guide numbering | The guide **takes the package versioning**; upper v6 and lower v7 are recorded as the **first edition** in the change log | Section 9 |
| 25 | Release split | **Two releases:** `v0.1.0` (engine, cards, structure) and `v0.2.0` (guide and site) | Section 10 |
| 26 | Public repository and licence | The **repository is public and its website is public**. Licence: **GNU AGPL, version 3 or later** (AGPL-3.0-or-later), recorded in `DESCRIPTION`, `LICENSE` and the website footer | A pre-publication review checklist, a licence check across the suite and a documentation-licence question are in section 9 |
| 27 | One guide format | **One Quarto book, "Curve quality control guide"**, Part A upper end (P1 to P9) and Part B lower end (L1 to L10) in a common chapter template, with shared Key terms, references and card includes, designed to take further parts later; the scope now stays the curve ends | Stable anchors replace section numbers in cross-references, and the fidelity check follows anchors (section 9) |
| G | The guide and the website | The QC guide lives in `curveRpatterns`. The package's **GitHub Pages website is the home of its content**: a clear structure with a table of contents, and a reference section in which every reference is a working link, cited in the text and listed, and listed only if cited. The package holds cards, detectors, thresholds, finding map, generator, guide, reference list and website | A separate workstream from the worker (section 9). The Word files stay frozen deliverables until the conversion is verified |

Questions 10, 12 and 13 of the first list are not decisions; they are checks and are in the
test plan (section 8) and the build checklist (section 11).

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
| `NEWS.md`, `README.md`, `AI_USE.md`, `LICENSE` | as the sibling packages |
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
| `calib_diag_card` | one per rule version and card | `rule_version`, `card_id`, `end` (upper or lower), `title`, `in_brief`, `summary`, `first_check`, `evidence_labels`, `assess`, `card_json` (the whole card: mechanisms with their labels, signature, rows, detector thresholds, references) |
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
- **Size.** About 19 pattern rows per unit plus fired curve rows; an experiment of a few
  hundred plates stays in the low tens of thousands of rows (Hypothesis, not counted). The
  card library is 19 cards and about as many topics per rule version.

### The curveRcore data contract and the schema file (decision 11; question 20 is open)

The eight tables above are part of the calib schema, defined in curveRcore like the others
(decision 11). **How the SQL for the schema is produced and where it lives is not decided:**
the owner first ruled that `R/calib_schema.sql` is removed with no static file, and is now
reconsidering a static generated snapshot. Question 20 (section 12) lists the three options,
X, Y and Z, and this section gives the facts and the consequences of each so the owner can
choose. Whichever is chosen, the rule stays that dependents keep **no copy** of the SQL and
use curveRcore at their pinned version for their CI checks, and that if curveRcore is not
available, nothing works, which is accepted.

**What exists today (Shown, read in `curveRcore`, `i-spi-compute`, `i-spi-deployment`, the
app and the other repositories).**

| Observation | Source |
|---|---|
| The schema component is `calib_schema`, now **0.8.0** (the owner's "calib 8") | `R/release_manifest.R` |
| The canonical SQL is the hand-kept file `R/calib_schema.sql`: **22 tables** (`calib_run`, `calib_fit`, `calib_param`, `calib_loo`, `calib_gate`, `calib_hyperparam`, `calib_draws`, `calib_fit_diag`, `calib_diagnostics`, `calib_grid`, `calib_samples`, `calib_weights`, `calib_weights_fit`, `calib_standards`, `calib_controls`, `control_reference`, `calib_blanks`, `calib_settings`, `calib_settings_meta`, `calib_settings_migration_log`, `calib_settings_studycfg_log`, `schema_version`), 47 constraint lines, 2 index statements and 1 view. It records its own version in `madi_results.schema_version`. The file is in `R/`, which an installed package does not carry | `R/calib_schema.sql` |
| Contract objects exist only for some tables: `weights_contract()` (**62 rows**, two tables), `point_estimates_contract()` (**87 rows**: `calib_controls` 35, `control_reference` 18, and the estimate columns of `calib_standards` 34) and `posterior_columns()` (the 12 posterior columns of `calib_samples`: name, type, description). Each is a data frame with table, column, type, key, nullable, added_in, (models,) description, built by a private function with an exported accessor and a validator. They hold **no** defaults, foreign keys, checks or indexes | `R/weights_contract.R`, `R/point_estimates_contract.R`, `R/posterior_grid.R` |
| So **6 of the 22 tables have any contract coverage** (4 in full; `calib_standards` and `calib_samples` in part) and **16 have none**: `calib_run`, `calib_fit`, `calib_param`, `calib_loo`, `calib_gate`, `calib_hyperparam`, `calib_draws`, `calib_fit_diag`, `calib_diagnostics`, `calib_grid`, `calib_blanks`, `calib_settings`, `calib_settings_meta`, `calib_settings_migration_log`, `calib_settings_studycfg_log`, `schema_version` | counted from the two rows above |
| The SQL and the contracts are held together by tests that read the SQL text with regular expressions (the `CREATE TABLE` and `ADD COLUMN IF NOT EXISTS` blocks) and compare column names and order | `test-weights_contract.R`, `test-point_estimates_contract.R` |
| The migrations 001 to 017 are hand-written SQL in `i-spi-compute/worker/migrations`, applied by hand with `psql`. The only comparison with the contract found is a runtime version check (`bf_check_schema()` in `worker/backfill_point_estimates.R`) | `i-spi-compute` |
| **The migrations are not a complete history of the schema.** The migrations README says five tables written by the worker (`calib_draws`, `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`) "are defined in curveRcore's `R/calib_schema.sql`", and that `curve_lookup`, the `xmap_*` tables, the `*_unmasked` and `*_for_fit` views, `calib_settings` and the `resolve_settings*` functions are prerequisites the migrations do **not** create | `worker/migrations/README.md` |
| The worker's end-to-end scripts build a throwaway Postgres from the core DDL (a path passed as `CORE_DDL`) and the migrations; the backfill test uses the 0.6.0 file through `git show v0.6.0:R/calib_schema.sql`; they are run by hand | `worker/tests/e2e_*_pg.sh` |

**Inference** (**Hypothesis**; consistent with the above, not provable): the sync tests exist
because the SQL was written first and the contracts later; nothing compared migration SQL
with the contract because each migration was small and applied once by hand; and the five
tables above were added to the core file only, so they exist on the live database but would
be missing from a database built from the migrations alone.

#### 1. Every consumer of `R/calib_schema.sql` today, and what each uses instead

Searched across `curveRcore`, `i-spi-compute`, the app, `i-spi-deployment`, `deploy_ispi`,
`k8s-madi`, `curveRbayes`, `curveRfreq`, `curveRweights`, `curveR`, `curveRmetrics` and
`data-portal`, in code, SQL, Markdown, shell, YAML, Rd and Dockerfile files (Shown).
Options Y and Z both ship a snapshot under `inst/sql`; they differ in what the snapshot is
built from, not in what the consumers read, so they share one column.

| Consumer | How it uses the file or its copy | Option X (no static file) | Options Y and Z (snapshot in `inst/sql`) |
|---|---|---|---|
| curveRcore `R/` comments (`weights_contract.R`, `point_estimates_contract.R`, `release_manifest.R`) and the three generated Rd pages | Say "`R/calib_schema.sql` holds the DDL" | Reworded to the contract object and `calib_schema_sql()`; Rd regenerated | Reworded to the snapshot and the contract; Rd regenerated |
| curveRcore `calib_weights_SPEC.md`, `calib_points_SPEC.md` | Name the file as the schema's home | Reworded | Reworded |
| curveRcore `NEWS.md` (6 mentions) | History | Unchanged | Unchanged |
| curveRcore tests: `test-weights_contract.R`, `test-point_estimates_contract.R`, `test-posterior_grid.R`, `test-release_manifest.R` | Read the file from `R/` and compare column names, the 12 posterior columns and the recorded version | Compare registry with registry and with the text `calib_schema_sql()` returns | Read the snapshot through `system.file` (or the generator under Z) |
| curveRcore pkgdown, `DESCRIPTION`, `.Rbuildignore`, release scripts | None found | No change (new functions need `_pkgdown.yml` entries) | The same |
| `i-spi-compute` `db/calib_schema_v1.sql` | Migration 001, the first tables | Unchanged history | Unchanged history |
| `i-spi-compute` `worker/scratch/calib_schema_v1.sql`, `smoke_test.R` | A scratch copy and a note "apply calib_schema_v1.sql first" | Scratch material: the note points to the new baseline command, or the folder is removed (the owner's choice) | The same |
| `i-spi-compute` `worker/migrations/README.md` | Says the five tables "are defined in curveRcore's `R/calib_schema.sql`" | Reworded: created by migration 018 and defined by `calib_contract()` | Reworded: created by migration 018 and present in the snapshot |
| `i-spi-compute` migrations 010, 011, 012 (comments) | "The canonical definition is curveRcore `R/calib_schema.sql`" | Unchanged: immutable history; the README says where the definition lives now | Unchanged |
| `i-spi-compute` `DEPLOYMENT.md` (three places), `README.md`, `dev/*.k8s.yaml` comments | "Apply `calib_schema_v1.sql`, then the numbered migrations" for a new install | New installs: the baseline command of item 3; existing databases: the migrations | The same |
| `i-spi-compute` `worker/tests/e2e_*_pg.sh` and `.R` | `CORE_DDL` points at the core file; one test reads the 0.6.0 file with `git show v0.6.0:...` | `CORE_DDL` is the output of `calib_schema_sql()`; the 0.6.0 test keeps reading the old tag (the file exists in history) | `CORE_DDL` is the installed snapshot; the 0.6.0 test is unchanged |
| `i-spi-deployment` `db/20_calib_schema.sql`, `README.md`, `MANIFEST.md`, `NEWS.md` | **A verbatim copy of the file at tag v0.7.1**, loaded with the numbered files; the README's "Updating" step says to copy the file from each new curveRcore tag. It is already behind: curveRcore is at 0.8.0, and the copy's own header says 0.7.1 (so it cannot hold the 12 posterior columns: inferred from the versions) | The copy is deleted; the install sequence runs the baseline command at the curveRcore tag the deployment repository pins | The copy is deleted; the install sequence loads the installed snapshot at the pinned tag (no copy kept) |
| `deploy_ispi` `db-dumps/calib_schema_v1.sql`, `TEST-DEPLOYMENT-*.md` | A vendored older baseline loaded with `psql` | Same command as above | Same command as above |
| The app: `src/help/schema/*.yaml` header comments and `dev/` notes | Cite the SQL as a source of table descriptions; the app's tests do not read the file | Comments reworded; the yaml files are a hand-copied view of the contract (question 31) | The same |
| `curveRweights` `data-raw/INTEGRATION_PLAN_0.3.0.md` | Plan notes | Unchanged | Unchanged |
| `k8s-madi`, `curveRbayes`, `curveRfreq`, `curveR`, `curveRmetrics`, `data-portal` | None found | None | None |

#### 2. The migrations stay as history; what the contract object must cover

**The hand-written migrations 001 to 017 in `i-spi-compute` stay as immutable history** under
every option: not edited, not regenerated, not renumbered.

**The CI check compares the end state.** It builds a throwaway Postgres from the
prerequisites and the migrations, then compares the result, by `information_schema`
introspection, with the contract. Two things follow under every option:
- The contract must describe **every table and column the dependents use**; it need not
  describe the whole schema at once.
- Because the migrations do not create five of the tables (Shown above), a database built
  from them alone lacks those tables. **Migration 018 therefore also creates, with
  `IF NOT EXISTS`, the five tables that no migration creates** (`calib_draws`,
  `calib_hyperparam`, `calib_fit_diag`, `calib_standards`, `calib_blanks`). On the live
  database it does nothing; on a scratch database it makes the chain complete. How it is
  written depends on the option (generated from the object under X and Z; written by hand
  and checked, or derived from the snapshot, under Y).

**Incremental plan** (not a big-bang rewrite). A registry entry has a **coverage** field:
`full` (every column, constraint and index described), `subset` (some columns described) or
`verbatim` (no column described; the table's SQL is kept as a text block).

| Stage | Tables | Coverage | Why |
|---|---|---|---|
| First | The 8 new diagnostics tables | full | New; nothing to be compatible with |
| Second | The five tables no migration creates | full (`calib_standards` extends its existing 34 described columns) | Migration 018 creates them on a scratch database; the patterns read three of them |
| Third | Tables the patterns read: `calib_run`, `calib_fit`, `calib_param`, `calib_gate`, `calib_loo`, `calib_diagnostics`, `calib_samples`, and the settings tables the cascade reads | subset: the columns the engine reads, declared by `curveRpatterns` | A dependent can declare only what the contract describes |
| Already covered | `calib_weights`, `calib_weights_fit`, `calib_controls`, `control_reference` | full, moved into the registry unchanged (accessors stay) | They have contracts today |
| Rest | `calib_grid`, the unread `calib_settings*`, `schema_version`, the view | verbatim (X and Z) or not described at all (Y) | Present in the schema; no column described |
| Later releases | Each verbatim or subset table, as a dependent declares columns of it | full, one group per release | The contract grows by use |
| External prerequisites | `curve_lookup`, `xmap_header` and the other tables and views the patterns read and no calib schema creates | declared in the dependents' `use`, **not generated** (`kind = external`: checked for existence and the columns used) | They belong to the core schema (`10_ispi_core.sql` in the deployment repository) |

What the patterns read (Shown, from `fit_diag_fetch`): `curve_lookup`, `xmap_header`,
`calib_run`, `calib_fit`, `calib_param`, `calib_gate`, `calib_loo`, `calib_hyperparam`,
`calib_diagnostics`, `calib_standards`, `calib_samples`, `calib_blanks`, the settings tables
and three standards summaries whose SQL (views or functions) was not traced. The fetch uses
`t.*`, so the columns actually read are found from the engine's code, by a one-off audit
(Hypothesis: small to medium work).

#### 3. A fresh deployment: how a new database is built

| Question | Answer |
|---|---|
| Which command builds the calib schema? | An exported function that returns the full ordered SQL: `Rscript -e 'cat(curveRcore::calib_schema_sql())' \| psql -v ON_ERROR_STOP=1 <database>`. Under X it **generates** the text from the object; under Y and Z it **returns the text of the installed snapshot** (which `psql -f` can also read directly, with `system.file("sql", "calib_schema.sql", package = "curveRcore")`). It contains the schema, sequences, tables in foreign-key order, constraints, indexes, the view and the `schema_version` rows |
| What does it not create? | The external prerequisites (`curve_lookup`, `xmap_*`, the `*_unmasked` and `*_for_fit` views, `resolve_settings*`): the core schema, which `i-spi-deployment/db/10_ispi_core.sql` creates first |
| Who owns it? | curveRcore owns the baseline; `i-spi-deployment` owns the install sequence (core schema, then this command, then the settings seed) and records the curveRcore tag it uses; `i-spi-compute` owns the migrations for existing databases |
| New against existing databases | A new database runs the core schema and the baseline **only**: it already has the end state of migrations 001 to 018, which are not run. An existing database runs the migrations after the version recorded in `schema_version`. Both paths must reach the same state |
| Proof that the paths agree | The CI builds database A from the prerequisites and migrations 001 to 018 and database B from the prerequisites and the baseline, and compares each with the contract and with each other by introspection |
| Does a new install stay possible? | Yes, with R and curveRcore at the pinned tag on the machine that runs it (the accepted dependency). The deployment loader pipes SQL files into the PostgreSQL pod, whose image has no R, so the command runs on a machine or helper container that does (Hypothesis; question 33). Under Y and Z a database administrator can also load the installed file with `psql -f` without running R, once the package is installed |

#### 4. The contract as functions (names proposed; the same under every option)

| Function | What it returns or does |
|---|---|
| `calib_contract()` | The registry: for each table its name, kind (calib, external), coverage, writer, columns (name, type, nullable, default, key position, `added_in`, `removed_in`, description, model tag), table-level objects (primary key, foreign keys, unique constraints, checks, indexes), and for a `verbatim` or `subset` entry the text block |
| `calib_contract_tables(scope = NULL)` | The tables, or the columns of the tables of one scope, in the shape of today's `weights_contract(table = ...)` |
| `calib_schema_sql(tables = NULL, version = calib_schema_version())` | The full ordered SQL for the baseline, or for chosen tables (generated under X; read from the snapshot under Y and Z) |
| `calib_migration_sql(from, to)` | The incremental SQL for everything added after `from` up to `to`, and the `schema_version` row; used to write migration 018 under X and Z |
| `calib_check_use(use)` | A dependent passes the subset it uses (a named list: table to columns, optionally types). It checks, **without a database**, that each declared table and column exists in the installed contract with the same type and nullability |
| `calib_check_database(con, use = NULL)` | Introspects a DBI connection (`information_schema` columns, types, nullability, primary and foreign keys) and compares it with the contract, for the declared subset or all described columns |

`weights_contract()`, `point_estimates_contract()`, `posterior_columns()` and their
validators stay exported and become views over the registry when their tables move into it.
A dependent installs curveRcore at its pinned version, declares in code the subset `use`,
and calls the two checks in its CI, so it fails **only when something it uses changes**.

**Versioning policy** (proposed; question 32). The pins today (Shown): the worker image pins
curveRcore by **exact tag** (`ARG CURVERCORE_REF=v0.14.2`, `CURVERCORE_REF: v0.14.2`,
resolved to a commit), and the packages declare a **minimum version** (`curveRcore (>= 0.9.0)`
in curveRfreq, `(>= 0.14.1)` in curveRbayes, `(>= 0.2.0)` in curveRweights).

| Change | Version step | Effect on dependents |
|---|---|---|
| Additive: a new table, a nullable column, an index | Minor step of `calib_schema` and curveRcore | Dependents with a minimum-version pin are unaffected until they need the new part; their declared subset is unchanged |
| Breaking: a column dropped, renamed or retyped, a key changed, a nullable column made `NOT NULL` | Recorded with `removed_in` or a change note, marked BREAKING in `NEWS.md`; a major step once the schema is 1.0.0 (a minor step carries it while it is 0.x) | A dependent that declared the changed column fails its check until it is updated, which is intended; others are unaffected |
| Images | Pin the exact tag | A new tag is a deliberate bump, with the migration applied first |
| Packages | `DESCRIPTION` states the minimum version that introduced the part of the contract used | |

**I-SPI.** The app needs no curveRcore at run time (Shown: no curveRcore function is called
and the image installs no curveR package), so decision 19 adds none and the app does **not**
pin curveRcore. Its tests do not read the schema file. Its schema help notes
(`src/help/schema/*.yaml`) are a hand-copied view of the contract: question 31.

#### 5. The three options for the schema file (question 20, open)

| | **X. Object only, SQL generated on demand, no static file** | **Y. Static generated snapshot built from the migrations; the object covers a growing subset checked against it** | **Z. Object is the source; the snapshot is generated from it and drift-tested** |
|---|---|---|---|
| Source of truth | The contract object | The migrations (history) for the whole schema; the object for what it covers | The contract object |
| What ships in curveRcore | Registry and functions only; **`R/calib_schema.sql` removed** | `inst/sql/calib_schema.sql`, a versioned snapshot produced by building a scratch Postgres from the prerequisites and migrations 001 to 018 and dumping its structure; plus the registry subset | Registry and functions, and `inst/sql/calib_schema.sql` generated from them and checked in |
| What dependents read | The functions | The snapshot with `system.file`, and the functions for the subset | The same as Y |
| Needs the whole schema encoded in the object first | **Yes** (verbatim blocks allowed, the old file split by table) | **No**: the object starts with the diagnostics tables and grows | **Yes** (as X) |
| Fixes the missing-migration problem | Migration 018 generated from the object | Needs a migration 018 written by hand for the five tables, because the snapshot is built from the migrations | Migration 018 generated from the object |
| Reviewable SQL diff and `psql -f` without R | No | Yes | Yes |
| Where the new tables are defined | Only the object | The migration (by hand) **and** the object (checked against the snapshot): two hand-kept descriptions again, held by a check | Only the object; the snapshot follows |
| Drift protection | None needed for derived SQL (one source); the CI end-state check covers the migrations | The object is tested against the snapshot; the snapshot depends on migrations that live in another repository | A test that regenerating gives the same snapshot; the CI end-state check covers the migrations |
| Release order | curveRcore first | Circular: the snapshot needs migration 018 from `i-spi-compute`, while `i-spi-compute` pins the curveRcore that ships the snapshot; broken only by building the snapshot in curveRcore from a pinned copy or checkout of the migrations (Hypothesis) | curveRcore first |
| Effort | Highest: encode 22 tables before the file can go | Lowest now; highest later (two descriptions to keep in step) | Same as X, plus the generated file |
| Risk | A new install and any reader of the schema needs R; the cut-over needs the old file's text proven equal to the generated text | The contract is not the single source; snapshot builds depend on a scratch Postgres and on the migrations being complete | A checked-in file that must never be edited by hand |

**Proposal (proposed, not yet decided): Z.** It keeps one source, the object, and gives
dependents and administrators a reviewable file through `system.file`, with drift caught by a
test. X is the purest and acceptable if the owner wants no file at all. Y is quickest to start
but makes the migrations the source of truth, leaves the contract a second description, and
creates a release-order loop. Under any option the five-table gap is closed by migration 018.

#### 6. The release step in curveRcore 0.15.0 (the parts common to every option)

| Step | Action |
|---|---|
| 1 | Add `R/calib_contract.R` (registry, generator or reader, checks) and `R/diag_contract.R` (the eight new tables) and the five full definitions; move the covered tables in |
| 2 | Replace the file-reading tests with registry tests (the new tables' SQL parses and matches the registry; `calib_check_use()` accepts a valid subset and rejects a missing or retyped column; the validator rejects a missing column, a wrong type and an unknown `level`) |
| 3 | Reword the comments, the three Rd pages (regenerate with roxygen) and the two SPEC files; add `calib_diag_SPEC.md` |
| 4 | Do what option 20 requires with the file: X, delete `R/calib_schema.sql` after a one-off equivalence check by hand against the old file at the previous tag (`git show v0.14.2:R/calib_schema.sql`, not committed as a fixture); Z, move the file to `inst/sql/` as generated output with a regeneration test; Y, build the snapshot by the scratch-database procedure |
| 5 | **Document every exported function and add each to `_pkgdown.yml`** (`calib_contract`, `calib_contract_tables`, `calib_schema_sql`, `calib_migration_sql`, `calib_check_use`, `calib_check_database`, and the validator of the diagnostics tables) in a "Calibration data contract" section. This is the lesson of `POSTERIOR_NOISE_MAX`, which was missing from `_pkgdown.yml` and failed the pkgdown check: run `pkgdown::check_pkgdown()` before the pull request and wait for the CI pkgdown result before tagging |
| 6 | `calib_schema_version()` becomes **0.9.0**; package version **0.15.0**; `NEWS.md` names the eight tables and the new functions and, for X and Z, says that `R/calib_schema.sql` moved or went, marked **BREAKING for anything that read the file from the repository** (the deployment repository's copy and the compute end-to-end scripts), which are updated before their next releases |
| 7 | Tag with the release script, run by the owner |

**How curveRcore stays free of the pattern logic.** It holds table definitions and the
functions above: no detector, threshold, card text or rule, and no import of `curveRpatterns`
(the dependency runs one way, as `curveRweights` depends on curveRcore). The result tables
and the card library tables are structure; the rows of the card library (the cards,
thresholds and topics) are written by the worker from `curveRpatterns`, so a card revision is
a package release and a publish, with no curveRcore release. The contract checks the stable
vocabulary of two columns (`level`: detected, indicated, not_detected, not_assessed;
`severity`: info, warn, error) and does **not** list pattern ids or finding ids, which
`curveRpatterns` validates against its own cards (Convention). `evidence_json`,
`available_json`, `detail_json` and `card_json` are opaque to curveRcore.

| Item | Proposal |
|---|---|
| Schema version | **0.9.0** (new tables, so a minor step, as 0.6.0 and 0.7.0 were) |
| Package version | curveRcore **0.15.0** |
| Spec | `calib_diag_SPEC.md`, as `calib_weights_SPEC.md` (ownership, keys, decisions) |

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
| Contract and schema | curveRcore tests: the registry and the SQL of the new tables agree (per the option chosen in question 20); the validator rejects bad frames; `calib_check_use()` accepts a valid subset and rejects a missing or retyped column. Compute CI: build database A from the prerequisites and migrations 001 to 018 and database B from the prerequisites and the baseline, and compare each with the contract and with each other by introspection | Pass; no pattern id or rule text appears in curveRcore |
| Roles (build checklist) | With the app role: read the diagnostics and card library tables, fail to write; with the worker role: write them | As stated; checked against the role plan |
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
| Appendices A to D | status of features; settings; how the evidence was produced; known issues and limits | the same four, with different content | A and B as one table each with an "applies to" column (question 29); C and D per part |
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
| Only "project 17" and "project 50" are named | A search for `project` followed by a number other than 17 or 50, and for the study, antigen and project names in a list kept by the owner (not printed in the repository) | Owner review |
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
build). Whether the **guide text** is to be under AGPL (a software licence applied to
prose) or under a separate content licence is **not decided**: question 28.

**Pre-publication review checklist** (before the repository is made public, and again before
each release):

| Check | How |
|---|---|
| No private project data: no sample, patient or study identifiers, no row-level values | Review of every table and example; a search for identifiers in the source |
| Only "project 17" and "project 50" | The mechanical test of section 9.8 and a review |
| No codenames of studies, antigens or other projects | The owner's term list, run in CI |
| No unpublished data or manuscripts; references only as published sources | Review of the reference database: every entry is a published source (journal, report, guideline, thesis, preprint) |
| Aggregate figures taken from the I-SPI database (for example the counts of studies and curves behind the data sections) may be published | Owner decision: question 30 |
| No internal host names, addresses, file paths, credentials or personal e-mail addresses in the repository, the book, the site or the workflow files | A secret and path scan in CI (Hypothesis: a standard scanner); a review |
| The git history is public too: nothing private is ever committed, including the reading notes, the one-off patch scripts and the working folders of the owner's `dev` area | Only the converted parts and the frozen Word files are added; the `dev` folder is not copied wholesale |
| GitHub Pages is available for a public repository of the organisation | Shown: a public sibling (`curveRweights`) has Pages enabled with a public site; for the new repository the setting is switched on once at creation |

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

## 10. Rollout in small releases

curveRcore releases first (decision 11). The backfill finishes before the app release is
relied on (decision 5). The guide and the website are a separate workstream (section 9).

| Step | Repository | Content | Tag and release |
|---|---|---|---|
| 0 | I-SPI | Engine speed-up | v1.12.2 (merged) |
| 0b | I-SPI | **Split `fit_diagnostics_report.R`** into the findings engine and the text builders, with no change of behaviour (decision 19, consequence 1); the text builders go to their own file, so the engine files can move unchanged | next patch, tagged by the owner |
| 1 | **curveRcore** | The registry and functions of section 5 (`calib_contract()`, `calib_contract_tables()`, `calib_schema_sql()`, `calib_migration_sql()`, `calib_check_use()`, `calib_check_database()`); the eight new tables, the five tables no migration creates, and the covered tables moved in; the schema file as decided in question 20; `calib_schema_version()` 0.9.0; `calib_diag_SPEC.md`; man pages and **a `_pkgdown.yml` entry for every new exported function**; tests; `NEWS.md`. The pkgdown check is run, or its CI result awaited, before the tag | 0.15.0, by its release script, run by the owner |
| 2 | **curveRpatterns** (new, **public**, AGPL-3.0-or-later) | Repository created with the suite's layout and `LICENSE`; engine, findings engine, fetch SQL, cards (with the P4 sentence), thresholds, generator, help topics and tests moved; fingerprint function; the publish step for the card library; a pkgdown site for the functions; release scripts. Imports curveRcore 0.15.0. The pre-publication checklist of section 9.9 is run before the repository is made public | `v0.1.0` by `tag_curveRpatterns_v0.1.0.sh`, run by the owner after the merge |
| 3 | `i-spi-compute` | Migration 018 (the eight tables and the five tables no migration creates; applied by the owner with `psql` before the image rolls); the `patterns` script type with the `publish_rules` mode; second queue key and routing; automatic enqueue; API model and validation; the CI end-state check against the contract (section 8); pins of the new curveRcore and curveRpatterns tags in `worker.Dockerfile` and `build-worker.yml`; the `DEPLOYMENT.md` and end-to-end script changes of section 5 | next minor, tagged by the owner |
| 4 | k8s-madi | Worker image bumps on the four tiers (committed locally, pushed by the owner); worker pods checked | |
| 5 | backfill | Publish the rule version, then patterns jobs with `trigger = backfill` for existing experiments on the low key, project 17 and 50 first, and the experiments in active use | none |
| 6 | I-SPI | Rehydration of stored rows; the **card library reader**, the text builders and the topic cache (**no `curveRpatterns`, no curveRcore, no new Dockerfile pin**); the warning states, the recompute button and the API client passed to the hosting modules; the queue box and the beside-the-warning summary (section 6); the post-job notification read from the stored run; the bundle frames, data dictionary and schema help notes | next minor, tagged by the owner |
| 7 | k8s-madi | I-SPI image bump | pushed by the owner |
| 7b | `i-spi-deployment` | The install sequence runs the baseline command at the pinned curveRcore tag in place of the copied schema file (section 5, item 3) | its next release |
| 8a | **curveRpatterns** | **The one-chapter Quarto prototype** (section 9.3), then the setup guide for the owner | none |
| 8b | **curveRpatterns** | `v0.2.0`: the single book, references, website, Word and PDF generation, the fidelity, citation, link and style checks (section 9); the site goes public | `v0.2.0` |

Repositories touched: curveRcore, curveRpatterns (new), i-spi-compute, I-SPI, k8s-madi,
i-spi-deployment. The converted guide parts enter curveRpatterns at step 8; the owner's `dev`
folder is not copied; curveRbayes and curveRfreq are not touched (their missing licence files
are a separate item, section 9.9). Each step is its own pull request and tag, merged and
tagged by the owner, with the changelog or NEWS header written for the release before the
merge. A rule revision follows decision 17: workers, publish, backfill, then the app if it
needs a change.

## 11. Build checklist

Items that are checks, not decisions:

| Item | Check |
|---|---|
| App-side fingerprint | The app's query returns the same value as the worker's function and costs a small fraction of the fetch. If not, compare the run's `created_at` with the latest fit change stamp |
| Roles | The worker role writes the diagnostics and card library tables; the app roles read only. Granted in migration 018 and checked against the role plan |
| Deploy order | Covered by the warning states (section 5), decision 17 and section 10; verified by deploying to a non-production tier in that order |
| Queue priority | The five checks of section 3 before any build |
| curveRcore release | Every exported function is documented and listed in `_pkgdown.yml`; `pkgdown::check_pkgdown()` passes; the registry tests pass; the manifest test follows `calib_schema_version()`; the schema file handled as question 20 decides; `NEWS.md` names the tables and the functions |
| Migration against the contract (CI in `i-spi-compute`) | The CI installs the pinned curveRcore, builds a scratch Postgres from the prerequisites and migrations 001 to 018 (A) and another from the baseline (B), and compares each with `calib_contract()` and with each other by `information_schema` introspection (`calib_check_database()`); the repository's declared subset is checked with `calib_check_use()`; any difference fails the build and names the table and column |
| Worker image | `yaml`, `jsonlite`, `DBI` and the packages the engine needs are present; the image labels carry the pins |
| App | The text builders are split from the engine (step 0b); the card library reader and the topic cache work; the help registry loads the cache folder (if not, change `help_utils.R`) |
| Data dictionary | The new tables are in `CALIB_TABLE_ORDER` (results group), the data dictionary and the schema help notes, so the bundle manifest describes them |
| Existing readers | A bundle with the new frames opens in the current readers (section 8) |
| Quarto | `quarto render guides` passes in CI with Quarto installed by the action; the prototype renders HTML, Word and Typst PDF; the owner's local setup is tried on the prototype |
| Licence | `LICENSE`, `DESCRIPTION` and the website footer agree; the dependency licences are listed and found compatible (section 9.9) |

## 12. Risks and open questions

| Risk | Handling |
|---|---|
| A rule revision leaves rows not current until the backfill finishes, and the warning shows meanwhile | Decision 17: workers, publish, backfill, then the app |
| The app is released before the backfill | Section 10 order; the warning states are the safety net, not the plan |
| Several repositories must release in order (curveRcore, curveRpatterns, then compute and the app, and the deployment repository) | Section 10; each pin is checked by the drift test and the CI end-state check |
| A change to a contract column needs a curveRcore release | Only structure is in curveRcore; pattern ids and rule text are not, so a new card needs none. The card library is data, so a card revision needs no curveRcore release either |
| A migration drifts from the contract, or the migration chain is incomplete (five tables are created by no migration today) | The CI end-state check of section 11 and migration 018 |
| The schema file is left undecided | Question 20; the release step of section 5 is written for every option |
| Missing `_pkgdown.yml` entries fail a site build | The lesson of `POSTERIOR_NOISE_MAX`: entries are added with the code and the check is run before the tag |
| The two-key queue behaves differently from the documentation | The five checks of section 3; the dedicated tier as the fallback |
| The report file split changes behaviour | Step 0b has no behaviour change and runs the existing tests |
| Layer 3 is stored at the settings the worker saw | A settings change makes the run stale (decision 9) |
| The conversion and the merge into one book change the text, a label or a cross-reference | Sections 9.5 and 9.11 |
| Public release exposes private material | Section 9.9 |
| Link rot in the reference list | Section 9.6 |
| Quarto and its use in CI are untested here | The one-chapter prototype is the first build step |

**Open questions.** Decisions 14 to 19 and 21 to 27 are in the table at the top. The open
questions are the schema file (20, reopened by the owner) and the questions that the
decisions raised (28 to 33). Every proposal is **proposed, not yet decided**.

| # | Question | Proposal (not yet decided) |
|---|---|---|
| 20 | **How the SQL for the calib schema is produced and where it lives.** **Open: options X, Y, Z** (section 5, item 5). **X:** the contract object is the only source and the SQL is generated on demand; no static file; `R/calib_schema.sql` is removed. **Y:** a static generated, versioned snapshot of the full current schema (`calib_schema.sql`) inside curveRcore, installed under `inst/sql` and read with `system.file` by dependents (no copies), produced by processing all migrations; the object covers a growing subset and is checked against it. **Z:** the object is the source; the snapshot is generated from it and drift-tested | **Z**: one source (the object) and a reviewable, `psql`-ready file for dependents and administrators, with drift caught by a test. X is the purest and acceptable if no file is wanted. Y is quickest to start but makes the migrations the source, leaves the contract a second description and creates a release-order loop. Common to all three: migrations 001 to 017 stay as history; migration 018 creates the five tables no migration creates; dependents keep no copy |
| 28 | Licence of the guide **text** and the website content: AGPL-3.0-or-later (a software licence) for the whole repository, or a separate content licence for the prose (for example a Creative Commons licence) | Not decided here. State the choice in `LICENSE`, `DESCRIPTION`, the footer and the Downloads page, so a reader knows how the text may be reused |
| 29 | In the single book, are Appendices A (status of features) and B (settings) one table each with an "applies to" column, or one appendix per part? And the book's title and edition label on the cover | One table each with the column; Appendices C and D per part. Title "Curve quality control guide", edition label = package version |
| 30 | May aggregate figures from the I-SPI database (for example the counts of studies and curves behind the data sections) appear on a public site? | The owner decides before publication; if not, the counts are removed or replaced by ranges |
| 31 | The app's schema help notes (`src/help/schema/*.yaml`, 20 tables) are a hand-copied view of the contract. How should they follow it? | Read them from a reference table that the worker writes when a schema version is published, the same mechanism as the card library (no copy in the app); later than v0.1.0 |
| 32 | The versioning rule for contract changes (additive: minor; breaking: marked and, from 1.0.0, major; images pin an exact tag, packages a minimum version) and whether the schema moves to 1.0.0 at 0.9.0 | The rule of section 5; move to 1.0.0 once the first dependents have declared their subsets |
| 33 | Where the baseline command (`calib_schema_sql()`) runs for a new install, since the PostgreSQL image has no R | A documented prerequisite machine or a helper container with R and curveRcore at the pinned tag, owned by `i-spi-deployment` |

## 13. What was verified, and what could not be

**Verified in the repositories** (read or counted; basis of question 20 and section 5):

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
| Question 20: which option the owner chooses; for Y, whether a snapshot can be built from the migrations in curveRcore's CI without the circular release order; for X and Z, that the old file's text can be split into registry blocks and proven equal to the generated text | Not tried |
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
| Where the baseline command runs for a new install | Question 33 |
| Row counts and storage size of a run; behaviour on ELISA and other platforms | Not counted; not run |
