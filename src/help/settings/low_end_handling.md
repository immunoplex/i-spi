---
id: settings.low_end_handling
title: Low-end calibrator outliers
audience: both
category: compute-decision
params: [low_end_handling, low_end_sd, low_end_min_sd, low_end_levels, low_end_sides, low_end_max_per_curve, low_end_min_plates]
see_also: [glossary.low_end_outlier, glossary.auto_mask, glossary.standard_wells, glossary.lod]
references:
  - text: "curveRcore reference: detect_low_end(), low_end_mask() and preprocess_standards(low_end_handling =)"
    url: "https://immunoplex.github.io/curveRcore/reference/index.html"
---

On some plates a single calibrator well at the most dilute end reads far too high
(a spike) or too low (a dip). The curve bends to the flat tail, so its residual
looks ordinary, but the well can still pull the lower asymptote, the lower
limit of detection and the LLOQ. See [[glossary.low_end_outlier|low-end outlier]].

**Low-end handling** decides what I-SPI does about it:

- **Flag** (default): find these wells and mark them on the curve plot, in the
  Parameters caption and in the fit diagnostics. Nothing changes in the fit.
- **Mask**: also leave the flagged wells out of the fit
  ([[glossary.auto_mask|automatic masking]]). They stay on the plot with their
  own symbol.
- **None**: do not look.

**How a well is found.** The same calibrator dilutions sit on the other plates of
the fit group. For the most dilute levels, a well is flagged when it is far
from what those plates give at that dilution, after allowing for the plate's own
overall level. The reference needs several plates; a fit group with fewer than
the minimum uses a stricter check against the curve's own other dilute levels,
which finds fewer outliers.

**Threshold** (default 4): how many robust standard deviations away counts as an
outlier. 4 gives about one chance flag per 12,000 wells. 3 flags about twice as
many curves, mostly mild deviations. **Minimum SD** (default 0.03 log10) keeps
very tight groups from flagging tiny differences. **Levels examined** (default 3)
is the number of most dilute calibrator levels checked. **Sides**: both
(default), or spikes or dips only. **Cap** (default 2): the most wells flagged on
one curve; 0 = no cap. **Minimum plates** (default 6): plates a fit group needs
for the cross-plate reference.

**What to expect.** In the two GAPS studies we assessed, about 7% of curves carried
one flagged well, concentrated in a few experiments and antigens. Masking made
the fits more stable (more curves with an eligible model, tighter residuals) but
changed the chosen model on about a third of the curves it touched, and the
lower-end estimates did not clearly improve. Bayesian fits already share
information between plates, so masking showed no benefit there. That is why the
default is to flag and let you decide. Two flags in the same direction on one
plate cancel each other and are not found.

Manual masks are always kept. To keep or drop one well by hand, use the manual
mask on the curve plot.
