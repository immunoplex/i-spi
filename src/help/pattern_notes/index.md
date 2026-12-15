---
# Copied from the stored pattern card library (rule version cards-1.1, made by curveRpatterns); a static copy, edited by hand
id: patterns.index
title: "Pattern cards of the fit diagnostics"
audience: user
category: conceptual
see_also: [patterns.P1, patterns.P2, patterns.P3, patterns.P4, patterns.P5, patterns.P6, patterns.P7, patterns.P8, patterns.P9, patterns.L1, patterns.L2, patterns.L3, patterns.L4, patterns.L5, patterns.L6, patterns.L7, patterns.L8, patterns.L9, patterns.L10]
---

Each pattern card describes one way in which a standard curve can look, why it happens, what to check first and what I-SPI shows. The 19 patterns are grouped by the end of the curve they concern. Each entry gives the one-line summary of the card and the evidence labels that the card uses.

**Evidence labels.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

The cut-offs of the detectors are Conventions. A cause marked Hypothesis or Supported is a candidate explanation, not a diagnosis; I-SPI cannot tell the causes apart from stored data unless the card says so.

**Upper end of the curve**

- **[[patterns.P1|P1. Shared high ceiling (saturation)]]** The standards and the strongest samples flatten at the same high signal. The assay is at its limit and not the standard; dilute the samples and re-assay them. *Evidence labels: Supported, Hypothesis, Convention.*
- **[[patterns.P2|P2. Samples above a good standard]]** Many samples lie above a standard that is itself strong. The standard behaves correctly; dilute and re-assay the samples. *Evidence labels: Shown, Hypothesis, Convention.*
- **[[patterns.P3|P3. ELISA absorbance ceiling]]** On an ELISA the plate maximum lies close to the top of the standard, because the absorbance scale tops out. This is an assay ceiling and not a weak standard. *Evidence labels: Shown, Hypothesis, Convention.*
- **[[patterns.P4|P4. Weak standard]]** The standard levels off low, where many samples exceed it, while the plate reads far higher. The standard is at fault, and no change of curve model can repair it. Use a better standard, dilute the samples, and treat values above the standard as censored. *Evidence labels: Shown, Supported, Hypothesis, Convention.*
- **[[patterns.P5|P5. Shallow hook (one or two levels)]]** The one or two most concentrated standards read below a more dilute level. Let the I-SPI rule mask them; do not use the prozone correction. *Evidence labels: Supported, Hypothesis, Convention.*
- **[[patterns.P6|P6. Deep hook, or no plateau after masking]]** Three or more top levels are affected, or masking leaves a curve that is still rising. The upper range is unresolved; change the standard series and report the samples above the highest included standard as censored. *Evidence labels: Shown, Convention.*
- **[[patterns.P7|P7. Sample past the peak (hook on the sample side)]]** A sample whose true concentration lies past the peak of the curve can read too low without any flag. Re-run it at a second, higher dilution. *Evidence labels: Shown, Supported, Hypothesis.*
- **[[patterns.P8|P8. Samples that do not behave like the standard]]** The dilution curves of the samples differ in shape from the curve of the standard. Check parallelism, consider a standard closer to the samples, and report the values as relative. *Evidence labels: Supported, Convention.*
- **[[patterns.P9|P9. A single aberrant top well]]** One replicate of a top standard lies far from its partner on one plate. Review the plate and, if the well is masked, record the reason. *Evidence labels: Hypothesis, Convention.*

**Lower end of the curve**

- **[[patterns.L1|L1. Clean floor]]** A normal floor. The limit is a property of the assay; report it and correct nothing. *Evidence labels: Shown, Convention.*
- **[[patterns.L2|L2. Isolated spike]]** One well is far too high at the dilute end, most probably through carry-over of beads (bead arrays only) or a pipetting slip. Flag it; mask it by rule only if the study uses masking; put duplicates at the dilute levels next time. *Evidence labels: Shown, Supported, Hypothesis, Convention.*
- **[[patterns.L3|L3. Isolated dip]]** One well is far too low at the dilute end, most probably through a missed pipetting step or too few beads. Handle it as for L2. *Evidence labels: Supported, Hypothesis, Convention.*
- **[[patterns.L4|L4. Noisy low plateau]]** Several dilute wells scatter and the floor moves between plates. Check the number of beads and the blank wells, and treat the floor as unresolved. *Evidence labels: Shown, Supported, Convention, Stated, not shown.*
- **[[patterns.L5|L5. The standard series stops above the blank]]** The standard series stops above background. Extend the series, and read the share of samples below the limit of detection as "not reached". *Evidence labels: Shown, Convention, Not shown.*
- **[[patterns.L6|L6. Standards or samples read below the blank]]** The lowest standards or samples give less signal than the blank. Do not subtract the blank, and check that the diluents match. *Evidence labels: Shown, Supported, Convention.*
- **[[patterns.L7|L7. No blank wells]]** There are no blank wells. Record the fact and add at least two blank wells to each plate next time. *Evidence labels: Convention.*
- **[[patterns.L8|L8. The whole low end of one plate reads high or low]]** The whole low end of one plate reads high or low. This is a plate effect and not a spike; correct it when the plates are placed on a common scale. *Evidence labels: Shown, Convention.*
- **[[patterns.L9|L9. Samples at high dilution do not behave like the standard]]** Samples at high dilution do not agree with the standard. Run them at two dilutions and report them as censored. *Evidence labels: Shown, Supported, Hypothesis, Convention.*
- **[[patterns.L10|L10. No dose response at the low end, or a weak series]]** The series is flat or weak, so the standard is at fault. See the upper-end guide. *Evidence labels: Shown, Hypothesis, Convention.*

**How these pages are made.** The text of every pattern page and of this index is generated from the pattern cards in the folder src/help/patterns, without retyping. To change a page, edit its card and run the generator again (see tools/README.md); the generated files are not edited by hand.
