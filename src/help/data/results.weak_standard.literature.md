---
id: data.results.weak_standard.literature
title: "Weak standard: what the literature says"
audience: both
category: conceptual
see_also: [data.results.weak_standard, data.results.weak_standard.mechanisms, data.results.weak_standard.evidence, data.results.weak_standard.lit.plikaytis_1994, data.results.weak_standard.lit.ifcc_part1_2018, data.results.weak_standard.lit.ifcc_part2_2018, data.results.weak_standard.lit.tu_bennett_2017, data.results.weak_standard.lit.findlay_dillard_2007, data.results.weak_standard.lit.clsi_ep34, data.results.weak_standard.lit.brown_2012, data.results.weak_standard.lit.vangageldonk_2008, data.results.weak_standard.lit.howie_2017, data.results.weak_standard.lit.egner_2016, data.results.weak_standard.lit.mcalister_2021, data.results.weak_standard.lit.mcalister_thesis_2023]
---
Twelve sources were read in full for the weak-standard check: guidance on
calibration, parallelism, commutability and the measuring interval, papers on
bead-assay serology, IgG subclass detection and the hook effect, and the
Perth laboratory's own assay development work (a methods paper and a PhD
thesis).
Each has its own note (links below) with the citation, what it found, what it
supports here and what it does not.

**What the sources agree on.**

| Question | What the literature says | Sources |
|---|---|---|
| Can a sample be read from a standard that does not behave like it? | No. Sample and standard curves must be parallel; otherwise concentrations are not reliable. A calibrator that relates signal to concentration differently from the samples is a systematic error, not noise. | Plikaytis 1994; Tu & Bennett 2017; IFCC Part 1 |
| What does it look like when the standard is the problem? | All samples behave alike but differ from the standard: "the quality of the reference material is in doubt". A standard with a lower upper asymptote is a shape mismatch that slope-only parallelism tests do not detect. | Tu & Bennett 2017; Plikaytis 1994 |
| What about samples above the top of the standard? | Do not extrapolate. Discard or re-assay; report them only by diluting into the measuring range. The upper limit of quantitation is an accuracy limit. | Plikaytis 1994; CLSI EP34; IFCC Part 2; Findlay & Dillard 2007 |
| How far should a standard reach? | Over the maximum usable range, with its upper plateau near the maximum response. The RIVM pertussis bead assay diluted its standards "up to the maximum MFI signal of the Bio-Plex" (about 1,000x the blank); the Perth laboratory's accepted standards reach about 600-8,000x the blank, and analytes whose standard gave "insufficient signal" were dropped. | Findlay & Dillard 2007; van Gageldonk 2008; McAlister 2021, 2023 |
| What is the remedy? | A better-matched or stronger reference material, or high-responding study samples as the reference stock (the Perth laboratory pools its highest-titre donors and picked a reference for its "high signal"); dilute high samples; widen (never narrow) the calibration range. A level-off cannot be corrected by recalibrating. | Tu & Bennett 2017; Findlay & Dillard 2007; IFCC Part 1; McAlister 2021, 2023 |
| Do laboratories guard against samples falling out of range? | Yes: assay conditions were chosen because the alternative would put "a higher number of test samples falling out of range"; standard points below 2x the blank and plateaued top points are masked; values at the extremes of the curve are less accurate. | McAlister 2021, 2023 |
| Why would a subclass standard be weak? | Pooled reference sera can be weak in a minor subclass while individual samples are strong (subclass profile belongs to the person); bead antigen sites become limiting at high input; subclass detection reagents vary with natural IgG variants. | Brown 2012; Howie 2017 |
| Are concentrated samples at risk of reading low? | Yes, in any antibody-antigen assay; a dilution series or a linearity check reveals it. | Egner 2016; Tu & Bennett 2017 |
| What should happen to values outside the range? | Not be replaced by a fixed value: substituting half the limit changed a study's conclusions. Report them as out of range (censored). | McAlister 2023; Plikaytis 1994 |
| How should criteria be set? | In advance, the same for everyone, not derived from each dataset's scatter; allow a third outcome, *indeterminate*, when the data cannot decide. | IFCC Parts 1 and 2 |

**What no source provides.** None gives a number for the top standard over
the blank, for the share of samples above the standard, or for how much higher
the plate should read. The closest is the Perth laboratory's per-point rule
(mask standard points below 2x the blank), which concerns single points, not
the whole curve. Plikaytis' 15% and 20% CVs are precision gates for
dilution series; Findlay & Dillard's 15% (20% at the LLOQ) is for
back-calculated calibrators; the IFCC "fewer than 10% outliers" rule concerns
method-comparison differences. None of these is a weak-standard threshold, so
I-SPI does not cite them as such: the cut-offs are I-SPI conventions set from
the database (see [[data.results.weak_standard.evidence|the I-SPI analysis]]).

**What to be careful with.**
- *Commutability* in the IFCC sense is the verdict of a formal study comparing
  two measurement procedures. A per-plate check can say the standard *may not
  behave like the samples*; it cannot declare it non-commutable.
- Egner's prozone is in a fluid-phase total-IgG4 assay; Howie's reagent
  findings are on red cells read by flow cytometry with recombinant
  antibodies. Both support the reasoning, not a bead-assay mechanism or a
  frequency.
- CLSI EP34 has been read from its public preview only; its appendix on the
  hook effect versus the extended measuring interval is still to be read.

How the sources fit the possible mechanisms, cause by cause, is in
[[data.results.weak_standard.mechanisms|Why standard curves level off, hook, or stop below the samples]].

**The sources.**
- [[data.results.weak_standard.lit.plikaytis_1994|Plikaytis et al. 1994: parallelism in dilution curves]]
- [[data.results.weak_standard.lit.ifcc_part1_2018|IFCC 2018, Part 1: commutability, experimental design]]
- [[data.results.weak_standard.lit.ifcc_part2_2018|IFCC 2018, Part 2: commutability, difference in bias]]
- [[data.results.weak_standard.lit.tu_bennett_2017|Tu & Bennett 2017: parallelism in ligand-binding assays]]
- [[data.results.weak_standard.lit.findlay_dillard_2007|Findlay & Dillard 2007: calibration curve fitting]]
- [[data.results.weak_standard.lit.clsi_ep34|CLSI EP34: the extended measuring interval]]
- [[data.results.weak_standard.lit.brown_2012|Brown et al. 2012: IgG subclassing on beads]]
- [[data.results.weak_standard.lit.vangageldonk_2008|van Gageldonk et al. 2008: pertussis, diphtheria and tetanus bead assay]]
- [[data.results.weak_standard.lit.howie_2017|Howie et al. 2017: IgG variants and subclass reagents]]
- [[data.results.weak_standard.lit.egner_2016|Egner et al. 2016: falsely low IgG4 (prozone)]]
- [[data.results.weak_standard.lit.mcalister_2021|McAlister et al. 2021: optimising a Tdap bead assay]]
- [[data.results.weak_standard.lit.mcalister_thesis_2023|McAlister 2023 (PhD thesis): developing and validating multiplex bead assays]]
