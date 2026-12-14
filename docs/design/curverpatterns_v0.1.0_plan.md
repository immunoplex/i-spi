# curveRpatterns v0.1.0: plan to create the repository and move the engine

Status: **carried out**: `curveRpatterns` 0.1.0 was tagged and released on 2026-12-13 (section 9 records where
what was built differs from this plan; the sections before it are the plan as it was written). It follows the
design note [`pattern_characterisation_worker.md`](pattern_characterisation_worker.md) (sections 4, 9, 10
and 11, step 2), which settled what the package is and owns; this plan says what is done, in what order,
how each step is checked, and what the code and content look like today. Evidence labels:
**Shown** (read or run for this plan), **Supported**, **Hypothesis**, **Convention**.

## 1. What v0.1.0 is, and what it is not

| In v0.1.0 | Not in v0.1.0 |
|---|---|
| The public repository `immunoplex/curveRpatterns` with the licence, the AI use statement, the contribution and commit rules, CI, and the pkgdown site of the reference index (published from the `gh-pages` branch, decision 56) | The guides and the Quarto book (v0.2.0, decision 25) |
| The findings engine, the 19 detectors, the thresholds and versions, the 19 cards and the finding map, the documentation generator, the generated help topics, the fetch queries, the input fingerprint | The `patterns` job type in i-spi-compute and the second queue key (a later build step of the design) |
| The tests moved unchanged, the documentation drift test, a scratch-database check of the declared tables against curveRcore 0.15.x | The app reading stored findings and the card library (app work, after the worker stores them) |
| A tag `v0.1.0` and a GitHub release | The pins in i-spi-compute (a pull request after the tag, as for every package) |

The pattern cards stay hidden in the app (I-SPI 1.12.3) until the worker stores the results and the app
reads them. v0.1.0 changes nothing that a user sees.

## 2. What was read for this plan (Shown)

| Item | Finding |
|---|---|
| Files that move | `src/pattern_engine.R` 1,160 lines; `src/fit_diagnostics_report.R` 1,629 lines with 52 functions; `tools/cards_docs.R` 214 lines; 20 YAML files in `src/help/patterns/` (19 cards, P1 to P9 and L1 to L10, and `finding_map.yaml`); 20 generated notes in `src/help/pattern_notes/` |
| Tests | `test-pattern-engine.R`, `test-pattern-engine-speed.R`, `test-pattern-cards.R`, `test-fit-diagnostics.R`, `test-fit-diagnostics-report3.R`, `test-cards-docs.R` (and `test-diagnostics-overview.R`, which tests an app module and stays) |
| **How much the engine depends on the app** | Found with `codetools::findGlobals` on the two files sourced together: **the findings engine and the detectors call no package function outside base R and depend on the app only through `fit_diag_fetch()`**, which calls 20 functions (18 in `calib_data_access.R`: 14 `fetch_calib_*_scoped`, `fetch_curve_lookup_scoped`, `fetch_raw_header` and the helpers `.calib_q` and `.tbl`; 2 in `settings_cascade_access.R`: `resolve_settings_scoped` and `export_settings_scoped`), plus **one** call to the app's help registry (`.help_registry`, in `.fd_weak_refs`, a text builder). So the split of the report file is clean: only the fetch layer and one text builder touch the app |
| Fetch layer today | `calib_data_access.R` (2,077 lines) and `settings_cascade_access.R` (574 lines) take the app's database pool; the package needs its own copy of these 20 functions taking a DBI connection (the app passes its pool, which is one) |

## 3. Prerequisite: the split in I-SPI ("step 0")

The design note's step 0: split `fit_diagnostics_report.R` into the **findings engine** (moves) and the
**text builders** (stay in the app, decision 19), with no change in behaviour. It is an I-SPI patch release
that must come before the move, so that the move is a copy of whole files. It is **done**: I-SPI 1.12.4, pull request #177.

**Done in I-SPI 1.12.4 (pull request #177, Shown).** The groups were taken from the call graph, not from the
function names: the findings file is everything reachable from `fit_diag_fetch`, `fit_diag_build`,
`fit_diag_severity` and `fit_diag_weak_standard_summary`, plus the constants and caches they use; the text
builders are the rest. The first proposal (in this plan's earlier text) put some helpers on the wrong side; the
call graph decided as follows.

| Findings file `fit_diagnostics_findings.R` (goes to the package as `R/report.R` and `R/thresholds.R`): 28 functions and 10 objects | Text builders `fit_diagnostics_report.R` (stay in the app): 25 functions and 3 objects |
|---|---|
| `.fd_add_card`, `.fd_card_map`, `.fd_cards_of`, `.fd_fmt`, `.fd_group_overlay`, `.fd_has`, `.fd_hook_meta`, `.fd_id`, `.fd_json_parse`, `.fd_low_end_meta`, `.fd_n`, `.fd_or`, `.fd_patterns`, `.fd_platform`, `.fd_prov`, `.fd_response_var`, `.fd_run_meta`, `.fd_rz`, `.fd_scale`, `.fd_sev_rank`, `.fd_standard_strength`, `.fd_strategy`, `.fd_unit`, `.fd_units`, `fit_diag_build`, `fit_diag_fetch`, `fit_diag_severity`, `fit_diag_weak_standard_summary`; the objects `.FD_GROUP_KEYS`, `FD_LEVEL_RANK`, `FD_PATTERN_KEYS`, `FD_REPORT_VERSION`, `FD_SETTINGS`, `FD_THRESH`, `FD_WEAK_THRESH`, `FD_WEAK_VERDICTS`, `.fd_cache`, `.fd_json_cache` | `.fd_card_md`, `.fd_ev_text`, `.fd_fired`, `.fd_first_sentence`, `.fd_first_sentence_n`, `.fd_header`, `.fd_key_evidence`, `.fd_layer1`, `.fd_layer2`, `.fd_layer3`, `.fd_md_table`, `.fd_other_findings`, `.fd_pat_action`, `.fd_pat_levels`, `.fd_pat_ok`, `.fd_pattern_rows`, `.fd_ref_md`, `.fd_short_msg`, `.fd_top_actions`, `.fd_weak_refs`, `fit_diag_notice`, `fit_diag_report_json`, `fit_diag_report_llm`, `fit_diag_report_text`, `pattern_cards_enabled`; the objects `FD_HOW_TO_READ`, `FD_LLM_PREAMBLE`, `FD_WEAK_STANDARD_TEXT` |

Two consequences for later steps:
* `.fd_short_msg`, `.fd_first_sentence` and `.fd_first_sentence_n` (the one-line form of a finding, built from the
  finding map) are on the builders' side because only builders call them today. The design stores
  `short_message` in `calib_diag_finding` (section 5), so when the worker starts storing findings these three
  helpers move into the package with the finding map; that is decided at that step, not here.
* `.fd_key_evidence` (the key evidence name of a fired pattern) is also a builders' helper today; the key names
  themselves, `FD_PATTERN_KEYS`, are in the findings file and become the stored `pattern_keys_json`.

**Check, as run:** every one of the 66 objects the old file defined is defined after with identical text and
value, none in both files, no function of the findings file calls a text builder; the app's whole test suite
gives the same result file by file on the unchanged code and on the split code (4,592 expectations pass, and the
same 16 fail and 6 error in the same six files in both).

## 4. What moves, and what each file becomes

| From the app repository | To `curveRpatterns` | Notes |
|---|---|---|
| `src/pattern_engine.R` | `R/engine.R` | unchanged except `source()`-style test loading |
| findings engine (section 3) | `R/report.R` | |
| thresholds and versions inside the two files | `R/thresholds.R` | `PATTERN_RULE_VERSION` `cards-1.0`, `FD_REPORT_VERSION` `fit-diagnostics-report/3.0` stay at their values |
| `src/help/patterns/*.yaml` | `inst/cards/` | the 19 cards and `finding_map.yaml`; **masked first** (section 6) |
| `src/help/pattern_notes/*.md` | `inst/topics/patterns/` | generated again from the masked cards (`inst/help` is a folder name R reserves, so the package uses `inst/topics`) |
| literature notes the cards cite | `inst/topics/literature/` | only those cited (decision 18); a test fails on a card citing a note the package does not ship |
| `tools/cards_docs.R` | `R/cards_docs.R` | exported so the package tests call it |
| the 20 fetch-layer functions | `R/fetch.R` | take `con`; the SQL is copied unchanged; checked against curveRcore's schema (section 5) |
| new | `R/fingerprint.R` | the input fingerprint, used by the worker and the app |
| `src/test-pattern-*.R`, `test-fit-diagnostics*.R`, `test-cards-docs.R` | `tests/testthat/` | moved unchanged apart from loading |

## 5. The repository, in the order it is built

Each row is one pull request on `curveRpatterns` (the first is a commit to an empty repository).

| # | Content | How it is checked |
|---|---|---|
| 1 | Skeleton: `DESCRIPTION` (Imports `curveRcore (>= 0.15.2)`, `DBI`, `digest`, `jsonlite`, `yaml`; Suggests `testthat`, `RPostgres`, `withr`, `knitr`), `LICENSE` (AGPL-3.0-or-later text), `NAMESPACE`, `README.md`, `NEWS.md`, `AI_USE.md` (in the structure of the I-SPI one; the owner's wording is open question 39), `CONTRIBUTING.md` (commit rules: no AI as co-author, no trailer lines), `.github/workflows/commit-trailers.yaml`, `.Rbuildignore`, `.gitattributes` | the trailer check passes on a test pull request; `R CMD check` on the empty package |
| 2 | Thresholds, the findings engine, the report code and the fingerprint (`R/thresholds.R`, `R/report.R`, `R/engine.R`, `R/fingerprint.R`) and the 19 cards with the finding map (`inst/cards/`), with `test-pattern-engine*.R`, `test-pattern-cards.R` | the moved tests pass unchanged; the speed test's `identical()` checks pass |
| 3 | The literature notes (`inst/topics/literature/`), `R/cards_docs.R` and the generated topics (`inst/topics/patterns/`), with the **masked** cards from step 2 | the drift test; every card has a topic; titles equal the card titles; every `see_also` and reference id resolves; the masking rule test (section 6) |
| 4 | The fetch layer (`R/fetch.R`, `R/schema_uses.R`) and the moved tests of the report code (`test-report*.R`, `test-low-end.R`, `test-thresholds.R`) | the moved tests pass; **a package run on the saved project 17 frames gives the same findings and pattern rows as the app's current code** (identical data frames) |
| 5 | CI: `R CMD check` with a PostgreSQL 16 service container, on curveRcore `v0.15.2` and on its `main`; `.github/scripts/schema_check.R` builds curveRcore's schema in a scratch database and runs `curveRcore::check_schema(con, uses)` for the tables and columns `R/schema_uses.R` declares; `_pkgdown.yml` and the pkgdown check (every exported function in the index) | the job fails when a declared table or column is not in the snapshot (shown by removing one on a scratch database) |
| 6 | Pre-publication review (section 6), then the repository is made **public** (from a single squashed commit, section 9) | the checklist signed by the owner |
| 7 | Release: `NEWS.md`, version 0.1.0, `release_curveRpatterns.sh` (local pre-release checks) and `tag_curveRpatterns_v0.1.0.sh` (checks `origin/main`, makes a signed tag and the GitHub release) in the owner's checkout (gitignored, as for the sibling packages), the tag run of CI | assets and tag run read as for curveRcore |

After the tag: the i-spi-compute pin pull request (package added to `worker.Dockerfile` and `build-worker.yml`,
with the `-patterns0.1.0` image tag), then the worker job type, then the app reads stored results. Those are
separate steps of the design, not part of this plan.

## 6. Pre-publication scan of the content that moves (Shown)

The repository is public (decision 26), so the content is checked before it is committed, and the rule tests
of the design note (section 9.8) run in CI. A first scan of the 20 card files, the 20 notes, the two R files, the
tests and the tool, for the owner's rules:

| Finding | Where | Needed before it is public |
|---|---|---|
| **A project number** other than 17 and 50 (the rules do not allow others) | comments in `fit_diagnostics_report.R` (line 673) and `test-fit-diagnostics.R` (line 306); `test-noise-model.R` (not moving) | reword to "an ELISA project" or drop |
| **A study codename and a date of analysis** (a study name followed by a date in a test comment) | a comment in `test-fit-diagnostics.R` (line 494) | drop |
| **Pathogen and antigen names** ("the pertussis reference serum", "diphtheria, polio and the pentamer") | `L10` and `P4` (card and note) | replace by "the reference serum" and "other antigens" (decision 30 and question 37) |
| **Antibody subclass names**: `IgG1` to `IgG4` 45 times in the cards and 39 in the notes (and `IgA`, `IgM`: 3 each) | the mechanisms' evidence sentences ("shown for IgG1, hypothesis for IgG3") | case by case: a subclass named as a **general term** stays; one that **identifies one analyte** in a count or an example is replaced by "feature A" (question 37's rule). This is the largest editing job and the one that changes card wording |
| **Functional-readout names** | 3 mentions in `L4` | replace by "a functional readout" |
| Project numbers 17 and 50 | 12 and 6 mentions | allowed |
| Hosts, paths, e-mail addresses, credentials | none found in the moving content | a scanner stays in CI |

The scan used pattern matching; every hit is read by a person at the move (the cards' evidence sentences are
the owner's text, and the label of each mechanism, Shown, Supported, Hypothesis or Convention, must not change
when a name is masked). The edits go in the card files, so the app, the help topics and the website show one
masked text; nothing private is committed and then removed, because the git history is public.

## 7. Risks

| Risk | Handling |
|---|---|
| The split of the report file changes behaviour | Step 0 has the identical-output check; the engine is moved only after it |
| Masking changes the meaning of a card sentence | The owner reviews the changed sentences; evidence labels are not touched; the card ids stay frozen |
| The fetch copy drifts from the app's queries while both exist | The app keeps its own until it reads stored results; the package's queries are checked by curveRcore's `check_schema()`, and a test compares the two on the saved frames |
| A dependency's licence is not compatible with AGPL-3.0-or-later | The licences of `DBI`, `jsonlite`, `yaml` and curveRcore are listed and read at step 1 (Hypothesis: compatible) |
| The history is public | Only reviewed content is committed; the owner's `dev` folder is never copied wholesale |

## 8. Decisions for the owner

| # | Decision | Recommendation |
|---|---|---|
| 53 | Repository: `immunoplex/curveRpatterns`, created **private**, made public at step 6 after the review | Yes: nothing is public until the content is read |
| 54 | Authors in `DESCRIPTION` | The owner as author and maintainer (decision 28: the owner holds all responsibility); co-authors only where the owner names them |
| 55 | Minimum R and the dependencies | R >= 4.1 as for curveRcore; Imports as in step 1 |
| 56 | Site in v0.1.0 | **Changed by the owner (2026-12-13):** the pkgdown site of the reference index is published with v0.1.0 (the workflow deploys it to `gh-pages` on a push to `main` and on a release); the Quarto book comes with v0.2.0 |
| 57 | Order | I-SPI 1.12.4 (the split), then masking, then the package steps 1 to 7 |
| 58 | Masking of subclass names in the cards | Mask only where a name identifies one analyte in a count or an example; leave general terms; the owner reads every changed sentence |
| 39 | The AI use statement and `AI_USE.md` | The owner writes it; needed before step 6. **Done:** the owner wrote it and it is in the repository |

If decisions 53 to 58 are accepted, the first action is the split in I-SPI (step 0), since everything else
depends on it, and nothing is created on GitHub before that is merged.

## 9. As built (2026-12-13)

| Topic | Plan | As built |
|---|---|---|
| Step split | Engine in step 2, cards in step 3, report code in step 4 | Step 2 carried the thresholds, the report code, the engine, the fingerprint and the masked cards; step 3 the generated topics, the literature notes and the generator; step 4 the fetch layer and the tests of the report code |
| Help folder | `inst/help/` | `inst/topics/` (R reserves `inst/help`) |
| Dependencies | `DBI`, `jsonlite`, `yaml` | plus `digest` (SHA-256 for the input fingerprint) |
| Masking test | Public rules | Public rules for project numbers, dates, e-mail addresses, hosts and paths, and in the cards antigen and readout names; names of studies, people and hosts are in a private term list that is read from an environment variable or an untracked file, not in the repository |
| Equivalence check (step 4) | One run on the saved project 17 frames | Six experiments of projects 17 and 50: the app's queries have no fixed row order, so frames are compared after sorting; no differences beyond floating-point noise of 1e-12 or less |
| Schema check (step 5) | One run | Two curveRcore versions (`v0.15.2` and `main`), and a negative test that drops a column and a table to show the check reports them |
| Publication | The repository created private and made public after the review | The early working history contained text that is masked in the final files, so the public repository starts from **one squashed commit**; the working history stays in a private archive repository |
| Branch rules | Not specified | A ruleset on `main`: a pull request and the four checks are required, and the bypass list is empty |
| Site | v0.2.0 | v0.1.0, see decision 56 |
| Release | A tag and a GitHub release | A signed tag `v0.1.0` and a GitHub release, with the check workflow also run on the tag |

Still to do after the tag, as in section 5: the i-spi-compute pin pull request, the worker job type, then the app
reads stored results.
