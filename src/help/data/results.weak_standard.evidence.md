---
id: data.results.weak_standard.evidence
title: "Weak standard: the I-SPI analysis"
audience: both
category: conceptual
see_also: [data.results.weak_standard, data.results.weak_standard.mechanisms, data.results.weak_standard.literature, data.results.eligibility_gates, glossary.assay_dynamic_range]
---
The weak-standard thresholds were set from **every standard curve in the I-SPI
database** (November 2026): 52,894 curves (one per plate, antigen, feature and
standard source) from 297 studies, measured on the raw signal whether they had
been fitted or not. For 30 studies the stored fits also record a class for
every sample (18,811 fits), which shows what happens to the curve and its
samples at each level of each measure. A fit is *eligible* when it passes all
of I-SPI's quantification gates.

**Platforms.** From the plate header: absorbance = ELISA; MFI from a FlowJo
export = flow cytometry; other MFI = bead array; electrochemiluminescence = ECL.

| Platform | Studies | Curves | Top standard (median) | Blank (median) |
|---|---|---|---|---|
| Bead array | 191 | 47,841 | 4,973 MFI | 18 MFI |
| ELISA | 26 | 2,033 | 2.71 OD | 0.08 OD |
| Flow cytometry | 22 (test studies) | 1,124 | 20,971 | 916 |
| ECL | 13 | 108 | 4,636 | (no blanks) |

**1. Top standard / blank.** On bead arrays curve quality rises steeply up to
about 10x and then levels off. Below 3x the curve is unusable, and between 3x
and 5x it is still poor (37% of fits eligible, a median 10% of samples
quantified), so bead arrays call a standard **very weak below 5x** and **weak
below 10x**.

| Top / blank | Bead array: chance the fit is eligible* | Bead array: share of samples quantified (median) | ELISA: eligible |
|---|---|---|---|
| below 3 | 9% | 0% | 30% |
| 3 to 5 | 37% | 10% | 42% |
| 5 to 10 | 53% | 30-38% | 43-54% |
| 10 to 20 | 66% | 44-57% | 56-72% |
| 20 to 50 | 62% | 70% | 62-74% |
| 50 and above | 78% | 70-77% | 53% |

\* allowing for differences between studies (logistic model with a study
effect; the bands differ at p < 0.001).

Absorbance has a short range by nature (blank about 0.08 OD, top about
2.7-4 OD, so at most about 50x); the median ELISA curve reaches 12.6x, and a
10x cut-off would flag 43% of all ELISA curves. ELISA outcomes rise gently and
rest on 3-7 studies, so ELISA uses 5x for *weak signal*.

**2. Samples above the top standard.** On bead arrays, 19% of curves have 10%
or more of their samples above the standard, 9% have 25% or more. Losing those
samples is gradual; the curves themselves break down past 30%.

| Samples above | Eligible | Dynamic range (log10) | Samples quantified | Samples above ULOQ or saturated |
|---|---|---|---|---|
| none | 72% | 1.95 | 53% | 11% |
| up to 5% | 76% | 1.93 | 53% | 25% |
| 5 to 10% | 68% | 1.58 | 48% | 23% |
| 10 to 20% | 64% | 1.46 | 44% | 34% |
| 20 to 30% | 60% | 1.18 | 27% | 48% |
| 30 to 50% | 32% | 0.11 | 15% | 51% |
| above 50% | 30% | 0.20 | 9% | 71% |

(bead arrays; each study counted equally)

**3. How much higher the plate reads.** For curves with 10% or more of their
samples above the standard, the ratio of the plate's highest signal to the top
standard separates two situations:

| Plate reads higher by | Curves | Eligible | Dynamic range | Samples quantified |
|---|---|---|---|---|
| up to 1.5x | 127 | 75% | 2.22 | 45% |
| 1.5 to 3x | 451 | 74% | 2.29 | 48% |
| 3 to 10x | 1,140 | 65% | 1.94 | 46% |
| 10 to 30x | 1,652 | 63% | 1.11 | 33% |
| above 30x | 2,135 | 30% | 0.28 | 14% |

Up to about 10x the curves are healthy: the samples are simply higher than the
top of a good standard. From 10x the standard is the problem: the dynamic range
halves at 10-30x and collapses above 30x. On ELISA plates, 86% of curves with
samples above the standard read less than 3x higher (the samples sit about 1.5x
above the top standard): absorbance itself tops out, which is an *assay
ceiling*, not a weak standard.

**4. Where weak standards occur (bead arrays).**

| Feature | Curves | Top / blank (median) | Curves below 10x | Curves with 10% or more samples above | Plate reads higher by (median) |
|---|---|---|---|---|---|
| IgG4 | 3,905 | 3.8 | 68% | 23% | 29x |
| IgG3 | 3,372 | 8.2 | 55% | 37% | 21x |
| IgG2 | 3,452 | 8.7 | 54% | 23% | 34x |
| ADCP, ADNP | 180 each | 5.5, 9.2 | 52-60% | 2-13% | 2x |
| ADCD | 3,170 | 30 | 22% | 28% | 2x |
| IgG1 | 5,055 | 274 | 19% | 33% | 3.6x |
| IgG (total) | 6,948 | 881 | 1% | 15% | 2.7x |
| FcgR2a, 2b, 3a, 3b | 858-3,339 | 500-770 | 0-13% | 2-9% | 1.0-1.6x |

- By antigen: 25 of 198 bead-array feature x antigen groups have a median curve
  below 10x, mostly IgG4 and IgG2 against the polio antigens, the pentamer and
  ACT; IgG3 against TT, DT, PT, PRN, FHA and IPV1; and IgG1 against two
  influenza neuraminidases.
- By standard source: the same antigen can be weak with one standard and fine
  with another. In one pertussis study the IgG1 standard was weak for DT, IPV
  and the pentamer only with the WHO pertussis serum (which has no units for
  those antigens), and fine with the in-house standard. Some "standards" are
  weak by design, for example time-point study sera used as standards (median
  about 7x).
- The direction of the relationship (weaker standard, poorer curve) is the same
  for every feature class, but each class has outcome data from only 1-4
  studies, so the thresholds are set per platform, not per feature or antigen.
  Feature and antigen decide *where* weak standards occur, not where the line is.

**What this analysis does not show.**
- **Accuracy.** Eligibility and the share of samples quantified describe the
  fit, not whether the concentrations are right. That needs samples run at
  several dilutions, or spiked standards.
- **Flow cytometry and ECL.** Flow plates in the database are test studies and
  no ECL plate has been fitted; their measures are shown without a verdict.
- **Breadth of the evidence.** Outcome data come from 30 studies; the ELISA
  thresholds rest on 3-7 of them. The thresholds will be reviewed as more
  studies are fitted.

The analysis scripts and per-curve tables are kept with the I-SPI
development notes (dev/analysis_weak_standard).
