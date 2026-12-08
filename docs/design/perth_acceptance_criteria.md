# Plate and sample acceptance — Perth (VTG/BRIDG) harvest, decision register and I-SPI design

Status: DRAFT, opened 2026-11-24. Source documents are in `dev/PerthProcedures/`.

## 0. How to use this document

This document has four parts, and they are linked by IDs:

1. **Harvest (§2).** What the Perth documents say. Each criterion has an ID, e.g. `CAL-3`.
2. **Decision register (§3).** Every conflict or gap needing a lab decision. Each entry `D-nn` has room for the Perth team's own words, and a resolution.
3. **Decision model (§4).** The I-SPI logic. Thresholds are written as parameter names (`acc_*`), never as bare numbers.
4. **Configuration (§5).** Each `acc_*` parameter as a settings-cascade entry, with its system default, the proposed Perth value and the register entry that fixes it.

**Rule:** a number appears in §4 only through a parameter. A parameter's Perth value only becomes `Confirmed` once its register entry is `Resolved`. When the Perth team answers, fill in the entry, then update the matching row in §5. §4 changes only if the logic changes.

**Status values:** `Open` (not yet asked) · `Asked` (sent, waiting) · `Answered` (words recorded, not yet turned into a decision) · `Resolved` (decision made; parameters updated) · `Deferred`.

**Recording Perth's words:** paste their reply verbatim into the block quote. Do not paraphrase there; any interpretation goes under *Resolution*. Record who said it, when, and through which channel (email, meeting, comment on the doc). If the answer arrives in a meeting, write it down as spoken and mark it `(notes, not verbatim)`.

## 1. Sources

| Code | Document | Contribution |
|---|---|---|
| MX | `McAlister_MethodsX_2021.pdf` | Original criteria, which follow the xMAP cookbook; dilutional linearity; inter-assay CV benchmarks |
| TH | `McAlister Sonia 22460621 Final Thesis.pdf`, Ch. 3 | Splits the CV limit 25 % protein / 30 % polysaccharide; LoB/LoD formulas; std-curve masking rules; linearity limits for each assay |
| SOP | `LAB 0017 V1 … DRAFT APR 2026 … Tracked Changes.docx` | The most complete and current source: §19 acceptance table, plate failures, LLOQ/ULOQ, repeats, dilution planning |
| PR | `Protocol_202511121_PRIME Tdap Plate 6_V2.pdf` (scanned) | The bench QC-check box; default masking for each antigen; dilution ladder used in practice |
| TS-T | `2023-10-03_Tdap tracking sheet.xlsx` | Mean ± 3 SD bands; CV(new, historical mean) ≤ 25; LoB/LoD |
| TS-H | `2025-11-14_HiBHepB tracking sheet V3.xlsm` | 25 % protein / 30 % PS; "QC1 must pass" |
| TS-P | `2025-11-10_PnPs Tracking Sheet V2.xlsm` | 30 % for all serotypes; "at least 1 QC must be acceptable" |
| TS-M | `MSD_tracking_sheets/*.xlsm` | 20 % CV vs history; control %Recovery 70–130 % |
| OPS | IgG subclass ops docx/xlsx, Systems Serology pptx | Hook/prozone and plateau failure modes |
| ADCP | `main (3).pdf` | Choosing a dilution to hit a target concentration |

The VBA macros contain no rules. `AddNewPlate` copies values into the history and `DelActiveColumn` deletes a column. All pass/fail logic is formulas plus conditional-format colours.

## 2. Harvest

### 2a. Well level — all well types

| ID | Criterion | Value(s) found | Source | Action in source | Param | Register |
|---|---|---|---|---|---|---|
| W-1 | Bead count | > 80 (SOP); ≥ 80 (PR); > 50 (MX, TH) | SOP, PR, MX, TH | One replicate low: accept if replicate CV < 25 %, otherwise mask it. Both low: reject and repeat (sample), or mask (std/QC) | `acc_bead_count_min` | D-01 |
| W-2 | Aggregation | ≤ 50 % | SOP, PR, MX, TH | Same as W-1 | `acc_agg_max_pct` | — |
| W-3 | Replicate CV (MFI) | ≤ 25 %; 30 % "may be acceptable" for FIM 2/3 and PS, with senior consult | SOP, PR, TH | Mask one replicate. If still over the limit, reject the antigen | `acc_cv_rep_max_*`, `acc_antigen_class` | D-04 |

### 2b. Calibrators — one plate

| ID | Criterion | Value(s) | Source | Param | Register |
|---|---|---|---|---|---|
| CAL-1 | Blank MFI | < 100. One replicate high: mask it. Both high: reject the plate | SOP, PR, MX, TH, TS-T | `acc_blank_mfi_max`, `acc_blank_fail_unit` | D-08 |
| CAL-2 | Std recovery (obs/exp × 100) | 80–120 % for each included point, after masking. Otherwise reject the antigen | SOP | `acc_std_recovery_lo/hi` | D-05 |
| CAL-2b | (older wording) | Standards and QCs "within 25 % / 30 % CV of expected" | MX, TH | — | D-05 |
| CAL-3 | Lowest included std | ≥ 2 × blank signal | SOP, TH | `acc_std_min_blank_multiple` | — |
| CAL-4 | Plateau / hook | Exclude top points with no MFI change across dilution | SOP, TH, OPS | `acc_std_trim_plateau`, `acc_plateau_tol_pct` | D-16 |
| CAL-5 | Masking budget | "One point/QC may be masked". Larger deviations need a senior | SOP | `acc_mask_budget_extra` | D-12 |
| CAL-6 | Default Tdap masking | PT S1–S3; PRN S10–S9; FHA S10–S9, S1; FIM S10, S2–S1; TT S10–S9, S1; DT S10, S2–S1 | PR step 28 | `acc_default_mask_set` (antigen) | D-11 |
| CAL-7 | Bottom of the curve | The lowest included std must lie above the LoD on every plate | TH | `acc_lod_sd_k` | D-15 |

### 2c. Calibrators — across plates

| ID | Criterion | Value(s) | Source | Param | Register |
|---|---|---|---|---|---|
| XCAL-1 | Unmasked MFI−Bkgd vs historical mean | %CV(new, mean) < 25 protein / ≤ 30 PS / < 20 MSD | SOP, TS-* | `acc_hist_cv_max_*`, `acc_hist_metric` | D-06, D-07 |
| XCAL-2 | Tdap Levey-Jennings band | S10 ≥ mean − 3 SD; S6 and S3 within ± 3 SD | TS-T | `acc_hist_sd_k`, `acc_hist_metric` | D-07 |
| XCAL-3 | Systematic shift | Needs senior approval. Remedies used: RPE titration, bead re-validation, BSA/diluent lot check | SOP, TS logs | `acc_lj_rules` | D-14 |

### 2d. Controls

| ID | Criterion | Value(s) | Source | Param | Register |
|---|---|---|---|---|---|
| QC-1 | QC conc vs historical mean | < 25 / ≤ 30 / < 20 % CV; Tdap also ± 3 SD | SOP, TS-* | `acc_hist_*` | D-06, D-07 |
| QC-2 | How QC results combine for a plate | Both must fail to fail the plate (SOP); ≥ 1 per serotype (PnPs); QC1 required (HHB) | SOP, TS-P, TS-H | `acc_qc_rule`, `acc_qc_required` | D-03 |
| QC-3 | Recovery vs assigned value | 70–130 % (MSD) | TS-M | `acc_qc_recovery_lo/hi` | D-13 |
| QC-4 | Long-run precision benchmark | Inter-assay < 10 % (FIM < 12 %) | MX | `acc_qc_longrun_cv_max` | D-14 |
| QC-5 | Drift warning | "accepting this could cause drift in the assay" | SOP | `acc_hist_window` | D-10 |

### 2e. Test samples

| ID | Criterion | Value(s) | Source | Param | Register |
|---|---|---|---|---|---|
| S-1 | In range | Between LLOQ and ULOQ of the masked curve | SOP | — | — |
| S-2 | OOR > | Repeat at a higher dilution. The SOP heuristic scales by MFI | SOP | `acc_dil_step_*`, `acc_dilution_ladder` | D-17 |
| S-3 | OOR < | Repeat at a lower dilution, floor 1:10. Below LLOQ at 1:10 → impute | SOP | `acc_min_dilution`, `acc_below_floor_impute` | D-02 |
| S-4 | Replicate or bead failure | Repeat the sample | SOP | (W-1..3) | — |
| S-5 | Repeat merge | Replace only the flagged antigens; no duplicate values | SOP | — | — |
| S-6 | Dilutional linearity | CV < 25 (Tdap) / < 20 (HHB) / < 30 (PnPs); WHO ELISA 40 | MX, TH | `acc_dil_linearity_cv_max` | — |
| S-7 | Volume limits | ≥ 4 µL neat; ≥ 50 µL/well (Tdap, HHB), ≥ 100 µL (PnPs); ≤ 250 µL | SOP | `acc_min_neat_ul`, `acc_min_well_ul`, `acc_max_well_ul` | — |
| S-8 | Dilutions used | 1:25 … 1:5000. Default dilution is set per visit (Tdap V1–V6 1:2500, V7 1:5000) | PR, SOP | `acc_dilution_ladder` | D-17 |
| S-9 | Freeze–thaw | ≤ 5 cycles; ≤ 4 weeks at 4 °C | SOP | `acc_ft_max_cycles` | — |
| S-10 | Cohort-level dilution change | "selected dilution may vary for individual visits" | SOP | `acc_cohort_oor_frac` | D-18 |

## 3. Decision register

Template for each entry (copy it for new questions):

```
### D-nn — <short title>
Status: Open | Asked | Answered | Resolved | Deferred
Affects: <harvest IDs> · <acc_* params>
Question to Perth: <the question as sent>
What the sources say: <verbatim quotes with source codes>
Proposed default (I-SPI): <value + one-line rationale>

Perth response (verbatim):
> 
— <name/role>, <date>, <channel>

Resolution: <the decision in our words>
Parameter changes: <param = value @ scope>
Decided by / date:
```

---

### D-01 — Bead-count floor
Status: Open
Affects: W-1 · `acc_bead_count_min`
Question to Perth: Is the minimum bead count per region per well 80 or 50? Does it differ by assay or reader (e.g. 50 beads/min vs 100 beads/min reads)?
What the sources say:
- SOP: "Bead count of >80 for each reading"
- PR: "Bead count ≥ 80"
- MX/TH: "bead counts >50"
Proposed default: system tier 50 (xMAP cookbook); Perth project tier 80.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-02 — Imputed value for samples still below LLOQ at the 1:10 floor
Status: Open
Affects: S-3 · `acc_below_floor_impute`, `acc_min_dilution`
Question to Perth: When a sample at 1:10 is still below range, is the value ½ LLOQ or ½ LLOD? Is 1:10 the floor for every assay?
What the sources say:
- SOP (LLOQ paragraph): "Samples that are run at 1in10 and remain below the LLOQ must be assigned half the LLOQ"
- SOP (OOR< bullet): "If a 1:10 result remains below the LLOQ, the sample is assigned a value of ½ the LLOD for that antigen."
Proposed default: `half_lloq`, because the more detailed paragraph says so.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-03 — How QC1 and QC2 combine into a plate verdict
Status: Open
Affects: QC-2 · `acc_qc_rule`, `acc_qc_required`
Question to Perth: For each assay, which holds: the plate fails only if both QCs fail; at least one QC must pass; or a named QC must pass? Is the rule per antigen?
What the sources say:
- SOP: "If replicates for both QCs fall outside predefined acceptance ranges, the plate run will fail"
- TS-P: "NB: At least 1 QC must be acceptable for all data for that serotype to be accepted."
- TS-H: "NB: QC1 must pass for the plate data to be acceptable, QC2 is known to have more variability than usual but this is only expected for HiB-PRP."
Proposed default: `any_one` at system tier; HHB experiment tier `required_named` with `acc_qc_required = QC1`.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-04 — Which antigens get the relaxed 30 % limit
Status: Open
Affects: W-3, XCAL-1, QC-1 · `acc_antigen_class`, `acc_cv_*_max_relaxed`
Question to Perth: Which antigens are "relaxed" (30 %): all PnPs serotypes, HiB-PRP, FIM 2/3? Does a relaxed antigen still need senior sign-off for every plate, or is 30 % simply its limit?
What the sources say:
- SOP: "*30% CV may be acceptable for FIM 2/3 and polysaccharide antigens but consult your Senior Supervisor before accepting the plate data."
- TS-H: "within 25% CV … for proteins, within 30% for polysaccharides"
- TS-P: "within 30% CV of the calculated average of previous runs"
Proposed default: class `relaxed` for PnPs serotypes, HiB-PRP and FIM 2/3, without a sign-off flag. Ask about the flag.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-05 — Standard-curve acceptance: recovery 80–120 % or "25 % of expected"
Status: Open
Affects: CAL-2, CAL-2b · `acc_std_recovery_lo/hi`
Question to Perth: Does the SOP's 80–120 % recovery replace the paper's "within 25 % (30 %) CV of expected"? Is the band the same for every antigen class?
What the sources say:
- SOP: "STD CURVE (observed/expected x 100) should be between 80-120% for each standard point"
- MX: "observed concentrations (standards and QCs) within 25% CV of expected values"
Proposed default: 80–120 % (SOP is current).

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-06 — How the "%CV vs history" is computed
Status: Open
Affects: XCAL-1, QC-1 · `acc_hist_metric`, `acc_hist_cv_max_*`
Question to Perth: The sheets compute STDEV/AVERAGE of exactly two numbers: the new value and the historical mean. Is that the intended test? It is a fixed fold band: 20 % ⇔ 0.75–1.33×, 25 % ⇔ 0.70–1.43×, 30 % ⇔ 0.65–1.54×. May I-SPI show it as a fold band?
What the sources say:
- TS-H `K29`: `=(J29/I29)*100`, where `I29 = AVERAGE(H29,L29)` (new value, historical mean)
- SOP: "<25%CV between new and average of all historical data"
Proposed default: `acc_hist_metric = fold_band`, with the equivalent CV shown next to it.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-07 — Mean ± 3 SD band as well as, or instead of, the CV band
Status: Open
Affects: XCAL-2, QC-1 · `acc_hist_metric`, `acc_hist_sd_k`
Question to Perth: The Tdap sheet shows both an "~Acceptable range" (mean ± 3 SD) and the CV colour. Which one decides? Should the SD band apply to HHB, PnPs and MSD too?
What the sources say:
- TS-T: `ER4 =EO4-3*EP4` (top standard, lower bound only); `ER15/ES15 = mean ∓ 3·SD`; label "~Acceptable range"
Proposed default: `both`; a plate fails if it fails either.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-08 — What a high blank rejects
Status: Open
Affects: CAL-1 · `acc_blank_fail_unit`
Question to Perth: When both blank replicates are ≥ 100 for one antigen, is the whole plate rejected, or only that antigen?
What the sources say:
- SOP: "If both replicates give a reading of >100, for any of the antigens, then data for that plate must be rejected."
- SOP elsewhere: "data for that antigen must be rejected" (for CV and recovery failures)
- TS-T run log: PRIME Plate 2 "previously failed due to high background for FHA" (whole plate re-run)
Proposed default: `plate`.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-09 — SOP typo (ULOQ labelled LLOQ)
Status: Open
Affects: — · —
Question to Perth: FYI: the SOP has "The Upper Limit of Quantification (LLOQ) corresponds to…". Should it read (ULOQ)?
Proposed default: n/a.

Perth response (verbatim):
> 
— 

Resolution:

---

### D-10 — Which plates form the historical reference
Status: Open
Affects: QC-5, XCAL-1 · `acc_hist_window`, `acc_hist_last_n`
Question to Perth: Should the reference be all accepted plates ever, the last N, or the plates since a change point (new bead batch, RPE lot, standard-curve regime)? The Tdap history mixes a 1:450 start with a 1:150 start (cell comments).
What the sources say:
- SOP: "advise senior staff should the data appear to be running higher than usual as accepting this could cause drift in the assay"
- TS-T cell comments: "1:450 starting dilution" → "1:150 starting dilution … 30 min incubation from this date"
Proposed default: `since_change_point`, with change points recorded as data (see §5.4). Fallback: `last_n = 20`.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-11 — Default masking sets
Status: Open
Affects: CAL-6 · `acc_default_mask_set`
Question to Perth: Should I-SPI pre-apply the protocol's default masking for each antigen as a starting point? Are there equivalent sets for HHB and PnPs?
What the sources say:
- PR step 28: "Initial masking approach as follows but should be optimised at each run … Mask points: PT S1-S3, PRN S10- S9, FHA S10- S9, S1, FIM 2/3 S10, S2-S1, TT S10- S9, S1 and DT S10, S2-S1."
Proposed default: store the sets; use them only as the baseline for the masking budget (D-12), not to auto-mask.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-12 — Masking budget and escalation
Status: Open
Affects: CAL-5 · `acc_mask_budget_extra`
Question to Perth: How many points beyond the default set may be masked before senior sign-off? Does masking an interior point always escalate? In I-SPI, sign-off would be an override with a recorded reason. Is that acceptable as the "senior approval"?
What the sources say:
- SOP: "one point/QC may be masked. Should the masking strategy deviate largely from usual practise, consult your Senior Supervisor"
Proposed default: 1 extra point; any interior point escalates.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-13 — QC recovery against assigned values (Bioplex)
Status: Open
Affects: QC-3 · `acc_qc_recovery_lo/hi`
Question to Perth: The in-house QCs have NIBSC-assigned concentrations (MX Table 1). Should Bioplex QCs also be checked against those values, as MSD controls are at 70–130 %, or only against their own history?
Proposed default: off for Bioplex; 70–130 % for MSD.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-14 — Across-plate trend rules
Status: Open
Affects: XCAL-3, QC-4 · `acc_lj_rules`, `acc_qc_longrun_cv_max`
Question to Perth: Beyond the single-plate comparison, would the lab want I-SPI to flag trends, e.g. 2 of 3 plates beyond 2 SD on the same side, or 7 in a row on one side? Should a trend be a warning or a failure?
Proposed default: warnings only: `1_3s` fails; `2of3_2s` and `7x` warn.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-15 — LoD / LoB formulas and their role
Status: Open
Affects: CAL-7 · `acc_lob_sd_k`, `acc_lod_sd_k`
Question to Perth: Are LoB = mean + 1.645 SD and LoD = mean + 5 SD (2 SD for PnPs) still current? Are they computed from historical blanks (as in the tracking sheet) or per plate? I-SPI already computes per-curve LODs from the fit. Should those be used instead?
What the sources say:
- TH: "For Tdap/ HHB: LoD = mean blank + 5 (SD blank) … For PnPs: LoD = mean blank + 2 (SD blank)"
- TS-T: "LoB formula= mean blank + 1.645 (SD blank)"; "LoD formula= mean blank + 5 (SD blank)"
Proposed default: historical blanks, with the k values as above.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-16 — When a plateau or hook counts as "no change"
Status: Open
Affects: CAL-4 · `acc_plateau_tol_pct`
Question to Perth: How flat does the top of the curve have to be before points are trimmed? Proposal: trim a top point if MFI rises < 10 % over one 3-fold step, or falls (hook).
Proposed default: 10 %.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-17 — Dilution ladder and repeat step sizes
Status: Open
Affects: S-2, S-8 · `acc_dilution_ladder`, `acc_dil_step_min`, `acc_dil_step_saturated`, `acc_saturation_frac`
Question to Perth: Which dilutions may the app suggest? For OOR> with no usable estimate, is a 2-fold step the norm, as in the SOP example? Would a larger step be preferred near saturation?
What the sources say:
- SOP: "STD 10 MFI = 15,000, test sample run at 1in500 was OOR> with the MFI reported at 18,100 … diluting by half again 1in1000, should get this MFI to fall in range"
- PR layouts: 1:25, 1:100, 1:250, 1:500, 1:1000, 1:2500, 1:5000
Proposed default: ladder 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000; minimum step 2×; 4× when MFI ≥ 90 % of top-std MFI.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-18 — When to change a visit's default dilution instead of repeating samples
Status: Open
Affects: S-10 · `acc_cohort_oor_frac`
Question to Perth: What share of a visit's samples falling out of range in one direction should prompt a change to that visit's default dilution (re-optimisation)?
Proposed default: 20 %.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

---

### D-19 — Where Perth's settings should sit in the cascade
Status: Open
Affects: all · scope of every `acc_*` override
Question to Perth (and us): The rules differ by assay (Tdap, HHB, PnPs, MSD panel), not by study. In I-SPI, is each assay an experiment within a study, so assay-level overrides would sit at the experiment tier and be repeated for each study? Or should we seed them once per project? See §5.3.
Proposed default: lab-wide values at project tier; assay-specific values written to the experiment tier by an "apply assay profile" action.

Perth response (verbatim):
> 
— 

Resolution:
Parameter changes:
Decided by / date:

## 4. Decision model

Decisions are made per **plate × feature × antigen (curve)** unless noted otherwise. Each check returns `PASS`, `PASS_MASKED`, `WARN`, `ESCALATE` or `FAIL`, with a reason code (§5.5). The relaxed/strict thresholds are selected by the antigen's `acc_antigen_class`:

```
cv_rep_max  = class == "relaxed" ? acc_cv_rep_max_relaxed  : acc_cv_rep_max_strict
hist_cv_max = class == "relaxed" ? acc_hist_cv_max_relaxed : acc_hist_cv_max_strict
fold band   = [1/r, r], with r = (1 + c/√2) / (1 − c/√2), c = hist_cv_max/100     (D-06)
```

### L0 — Well screen (all well types)
```
flag well if bead_count < acc_bead_count_min or agg_pct > acc_agg_max_pct
replicate pair:
  one flagged & CV <= cv_rep_max  -> keep both                         (W-1)
  one flagged & CV  > cv_rep_max  -> mask flagged replicate
  both flagged                    -> std/QC: mask point (counts toward budget)
                                     sample: REPEAT_SAME_DILUTION
```

### L1 — Plate calibrator
1. Blanks: both replicates ≥ `acc_blank_mfi_max` → `FAIL(BLANK_HIGH)` at `acc_blank_fail_unit`. One replicate → `PASS_MASKED`.
2. Trim: drop standards below `acc_std_min_blank_multiple` × blank. If `acc_std_trim_plateau`, also drop top points rising by less than `acc_plateau_tol_pct`, or falling.
3. Recovery: every included point within `acc_std_recovery_lo`–`acc_std_recovery_hi`. Interior failure → `ESCALATE`. Failure still present after masking → `FAIL(STD_RECOVERY)`.
4. Replicate CV ≤ `cv_rep_max` for every included point.
5. Masking beyond `acc_default_mask_set` > `acc_mask_budget_extra` → `ESCALATE(MASK_BUDGET)`.
6. The lowest included standard must be above the LoD (`acc_lod_sd_k`).

### L2 — Plate QC
For each QC: replicate CV ≤ `cv_rep_max`. Then the history test per `acc_hist_metric` (fold band and/or mean ± `acc_hist_sd_k`·SD). If `acc_qc_recovery_lo/hi` are set, also recovery against the assigned value. Combine the QCs per `acc_qc_rule` / `acc_qc_required`. A QC outside LLOQ–ULOQ → `FAIL(QC_OOR)`.

### L3 — Across-plate calibrators
For each standard point (unmasked MFI−Bkgd): the history test as in L2, against the reference set from `acc_hist_window`. Trend rules come from `acc_lj_rules`. If the failure is systematic (many points or plates shifted the same way, aligned with a reagent change point) → outcome **Develop / repair standard curve**, with suggested remedies: RPE titration, bead re-validation, diluent lot check.

### L4 — Across-plate QC
The same rules applied to QC concentration, plus the cumulative CV against `acc_qc_longrun_cv_max`. Outcome **Improve control quality** if:
- one QC fails while the standards are stable, or
- the QCs drift, or
- a QC sits persistently near a quantification limit.

### L5 — Test samples (only on curves that passed L1 and L2)

| State | Decision |
|---|---|
| In range, replicate CV ok | ACCEPT |
| Replicate CV or bead failure | REPEAT_SAME_DILUTION |
| OOR > / extrapolated above | REPEAT_HIGHER (recommender) |
| OOR < and dilution > `acc_min_dilution` | REPEAT_LOWER (recommender) |
| OOR < at `acc_min_dilution` | IMPUTE per `acc_below_floor_impute` (final) |
| Several dilutions in range | Accept if CV ≤ `acc_dil_linearity_cv_max`; otherwise `WARN(MATRIX_OR_HOOK)` |

**Next-dilution recommender**
1. Estimate the neat concentration `C_hat`, best first: an in-range result at another dilution, then the extrapolated value, then a bound.
2. Target `T`: the geometric middle of LLOQ–ULOQ.
3. Snap `C_hat / T` to `acc_dilution_ladder`, floor `acc_min_dilution`.
4. When `C_hat` is only a bound, step by at least `acc_dil_step_min`. Use `acc_dil_step_saturated` when MFI ≥ `acc_saturation_frac` × top-std MFI.
5. Multiplex: choose the dilution that rescues the most flagged antigens; recommend two dilutions if needed.
6. Check feasibility against `acc_min_neat_ul`, `acc_min_well_ul`, `acc_max_well_ul` and `acc_ft_max_cycles`.
7. Cohort level: if the OOR fraction for a visit is ≥ `acc_cohort_oor_frac` → recommend changing that visit's default dilution.

### Top-level outcomes

| Outcome | Fired by |
|---|---|
| Develop / repair standard curve | L1 FAILs on many plates, or a systematic L3 shift |
| Improve control quality | L2 failures with stable L1/L3, or L4 drift |
| Re-run plate / antigen | Isolated L1 or L2 FAIL |
| Re-run samples at a new dilution | L5 REPEAT list with recommendations |
| Change cohort/visit default dilution | L5 cohort rule |

## 5. Stored, user-configurable configuration

### 5.1 Fit with the settings cascade

Acceptance becomes a new `param_group = 'acceptance'` in `calib_settings_meta`. It follows `dev/REFACTOR_settings_cascade.md`:

- **Adding a parameter is data, not code:** one meta row plus a `__system__` default in `calib_settings`. The generic editor (`settings_cascade_ui.R`) renders it.
- **Sparse overrides** on the ladder project → study → experiment → feature → antigen. Reset deletes the override.
- **Writes go through `set_setting()`.** `param_user` is audit-only. Settings are shared by the study, not per user.
- **The worker and the app both resolve the settings** for the curve's scope before evaluating the model. No acceptance rule reads a hard-coded number.

**Antigen-class trick.** The ladder cannot express "one antigen across all features". Each antigen-dependent threshold therefore comes in two values, strict and relaxed, stored at coarse tiers. Only `acc_antigen_class` is set per antigen. That avoids fanning out every threshold to every (feature, antigen) pair. `acc_default_mask_set` is the only other parameter that truly needs antigen scope.

### 5.2 Parameter catalogue

Perth status is `Proposed` until its register entry is `Resolved`, then `Confirmed`.

| param_name | type / control | choices | System default | Perth value | Lowest sensible tier | Register | Perth status |
|---|---|---|---|---|---|---|---|
| `acc_enabled` | boolean / checkbox | | false | true | study | — | Proposed |
| `acc_antigen_class` | character / select | strict, relaxed | strict | relaxed: PnPs, HiB-PRP, FIM 2/3 | antigen | D-04 | Proposed |
| `acc_bead_count_min` | numeric | | 50 | 80 | experiment | D-01 | Proposed |
| `acc_agg_max_pct` | numeric | | 50 | 50 | project | — | Confirmed (all sources agree) |
| `acc_cv_rep_max_strict` | numeric | | 25 | 25 | experiment | — | Confirmed |
| `acc_cv_rep_max_relaxed` | numeric | | 30 | 30 | experiment | D-04 | Proposed |
| `acc_blank_mfi_max` | numeric | | 100 | 100 | experiment | — | Confirmed |
| `acc_blank_fail_unit` | character / select | plate, antigen | plate | plate | experiment | D-08 | Proposed |
| `acc_std_recovery_lo` | numeric | | 80 | 80 | experiment | D-05 | Proposed |
| `acc_std_recovery_hi` | numeric | | 120 | 120 | experiment | D-05 | Proposed |
| `acc_std_min_blank_multiple` | numeric | | 2 | 2 | experiment | — | Confirmed |
| `acc_std_trim_plateau` | boolean | | true | true | experiment | D-16 | Proposed |
| `acc_plateau_tol_pct` | numeric | | 10 | 10 | experiment | D-16 | Proposed |
| `acc_mask_budget_extra` | numeric | | 1 | 1 | experiment | D-12 | Proposed |
| `acc_default_mask_set` | character / text | e.g. `S1,S2,S3` | (empty) | per PR step 28 | antigen | D-11 | Proposed |
| `acc_hist_metric` | character / select | fold_band, mean_ksd, both | fold_band | both | experiment | D-06, D-07 | Proposed |
| `acc_hist_cv_max_strict` | numeric | | 25 | 25 (MSD 20) | experiment | D-06 | Proposed |
| `acc_hist_cv_max_relaxed` | numeric | | 30 | 30 | experiment | D-04 | Proposed |
| `acc_hist_sd_k` | numeric | | 3 | 3 | experiment | D-07 | Proposed |
| `acc_hist_window` | character / select | all_accepted, last_n, since_change_point | all_accepted | since_change_point | experiment | D-10 | Proposed |
| `acc_hist_last_n` | numeric | | 20 | 20 | experiment | D-10 | Proposed |
| `acc_qc_rule` | character / select | any_one, all, required_named | any_one | any_one; HHB required_named | experiment | D-03 | Proposed |
| `acc_qc_required` | character / text | | (empty) | HHB: QC1 | experiment | D-03 | Proposed |
| `acc_qc_recovery_lo` / `_hi` | numeric | | (null = off) | Bioplex off; MSD 70/130 | experiment | D-13 | Proposed |
| `acc_qc_longrun_cv_max` | numeric | | 10 | 10 (FIM 12) | antigen | D-14 | Proposed |
| `acc_lj_rules` | character / multiselect | 1_3s, 2of3_2s, 7x | 1_3s | 1_3s fail; others warn | experiment | D-14 | Proposed |
| `acc_lob_sd_k` | numeric | | 1.645 | 1.645 | experiment | D-15 | Proposed |
| `acc_lod_sd_k` | numeric | | 3 | 5 (PnPs 2) | experiment | D-15 | Proposed |
| `acc_min_dilution` | numeric | | 10 | 10 | study | D-02 | Proposed |
| `acc_below_floor_impute` | character / select | half_lloq, half_lod, none | half_lloq | half_lloq | study | D-02 | Proposed |
| `acc_dilution_ladder` | character / text | comma list | 10,25,50,100,250,500,1000,2500,5000,10000,25000 | same | study | D-17 | Proposed |
| `acc_dil_step_min` | numeric | | 2 | 2 | study | D-17 | Proposed |
| `acc_dil_step_saturated` | numeric | | 4 | 4 | study | D-17 | Proposed |
| `acc_saturation_frac` | numeric | | 0.9 | 0.9 | study | D-17 | Proposed |
| `acc_dil_linearity_cv_max` | numeric | | 25 | Tdap 25, HHB 20, PnPs 30 | experiment | — | Confirmed (TH) |
| `acc_min_neat_ul` | numeric | | 4 | 4 | project | — | Confirmed |
| `acc_min_well_ul` | numeric | | 50 | Tdap/HHB 50, PnPs 100 | experiment | — | Confirmed |
| `acc_max_well_ul` | numeric | | 250 | 250 | project | — | Confirmed |
| `acc_ft_max_cycles` | numeric | | 5 | 5 | project | — | Confirmed |
| `acc_cohort_oor_frac` | numeric | | 0.2 | 0.2 | study | D-18 | Proposed |

The system defaults deliberately follow the generic xMAP-cookbook values. Perth's values are written as overrides, so other labs inherit neutral defaults.

### 5.3 Assay profiles (named bundles of overrides)

"Assay" (Tdap, HHB, PnPs plex 1/2, MSD panel n) is not a cascade tier. A **profile** is a named set of `(param, value, relative scope)` rows that an "Apply profile" action writes with `set_setting()` into a chosen study or experiment. After that the values are ordinary overrides, and users can edit or reset each one. Proposed storage:

- `calib_acceptance_profile (profile_id, name, lab, version, source_register_ids, created_by, created_at)`
- `calib_acceptance_profile_item (profile_id, param_name, scope_level ['experiment'|'antigen'], antigen_pattern, value)`

Initial profiles: `perth_tdap_v1`, `perth_hhb_v1`, `perth_pnps_v1`, `perth_msd_v1`. A profile's version is bumped when a register entry changes its values. Profiles cite the D-nn entries they implement. That gives the chain *Perth's words → resolution → profile version → settings → verdict*.

Open question (D-19): apply profiles at the experiment tier per study, or the lab-wide parts at project tier?

### 5.4 Data that is not a setting

| Data | Why not a setting | Proposed home |
|---|---|---|
| Historical reference set (which plates are "accepted history") | Per-plate membership, not a scalar | `calib_acceptance_history (scope…, plate, included, reason)` |
| Change points (new bead batch, RPE lot, curve regime) | Dated events | `calib_acceptance_change_point (scope…, date, kind, note)`; drives `since_change_point` |
| Plate verdicts and reason codes | Results | `calib_acceptance_verdict (curve keys, level, check, status, reason_code, value, threshold, settings_hash, evaluated_at)` |
| Overrides / senior sign-off | Audit of human decisions | `calib_acceptance_override (verdict_id, new_status, reason, user, at)` |
| Sample repeat recommendations | Worklist | `calib_acceptance_repeat (sample keys, antigen, from_dilution, to_dilution, rule, status)` |

Each verdict stores a `settings_hash`: a hash of the resolved `acc_*` values used. When settings change later, earlier decisions stay reproducible, and the app can flag verdicts evaluated under older settings.

### 5.5 Reason codes (draft)

`BEAD_LOW`, `AGG_HIGH`, `REP_CV_HIGH`, `BLANK_HIGH`, `STD_RECOVERY`, `STD_BELOW_LOD`, `STD_PLATEAU`, `MASK_BUDGET`, `HIST_FOLD`, `HIST_SD`, `LJ_TREND`, `QC_FAIL`, `QC_OOR`, `QC_RECOVERY`, `OOR_HIGH`, `OOR_LOW`, `FLOOR_IMPUTED`, `DIL_NONLINEAR`, `COHORT_DIL`.

## 6. Next steps

1. Send D-01 … D-19 to the Perth team (as a doc with comment threads, or as a question list) and record their replies verbatim in §3.
2. Turn the answers into resolutions; update §5.2 statuses; draft the `perth_*_v1` profiles.
3. Write the `calib_settings_meta` seed SQL for the `acceptance` group (data only, per cascade §4.6).
4. Confirm that I-SPI imports keep per-well bead count and % aggregation (needed for L0).
5. Back-test against the tracking-sheet run logs. Their recorded Pass/Fail and reasons serve as labelled cases.
