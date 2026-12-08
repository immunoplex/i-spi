---
id: compute.standard_curve.posterior_view
title: Reading the prior-based view and the strip below the curve
audience: user
category: conceptual
see_also: [settings.posterior_estimates, compute.standard_curve.posterior_flat_prior, compute.standard_curve.out_of_range, glossary.censoring, glossary.concentration_interval]
---
When the fits were computed with prior-based estimates (setting *Prior-based
estimates*), Explore fits offers a choice under **Sample estimates**:

- **Classic** (the default): the usual estimates, coloured by censoring class.
- **Posterior**: the prior-based estimates only.
- **Both**: the two together. The usual estimates are small circles; the
  prior-based ones are diamonds, so they cannot be mistaken for each other.

**The diamonds.** Each diamond sits at the median of the prior-based estimate, on the
fitted curve, with a horizontal bar for its 95% interval on the concentration axis. A
lower end of exactly zero is drawn in the left margin of the plot, where the
samples below the lowest standard are also parked. An upper end that is open
(the interval reaches the top of the range considered) runs to the right edge.
Hover a diamond for the median, the interval, the probability of being below the
LLOQ, the source of the assumption and the noise factor.

**A cross inside a diamond** marks a value that rests mostly on the prior, that is,
on the assumption rather than on the signal. The marker is filled with a dark
outline on purpose: hollow symbols already mean a masked standard. A value is marked
when either

- the assumption is the wide default (the fit group has too few samples to fit its own), or
- the probability of being below the LLOQ is at least 80% and the 95% interval spans the LLOQ,
  so the signal cannot tell where inside the region below the LLOQ the value lies.

**The strip below the curve** has one bar per sample, on the same concentration axis.
The height and the colour (light to dark blue) show the probability that the
concentration is below the LLOQ, so a reader sees at a glance which readings are
likely to lie below it. The dotted red line is the LLOQ.

**Samples that are not drawn.** Samples whose signal lies above the standards have no
prior-based value and are not drawn in the Posterior view. A fit group without an LLOQ
has no prior-based values at all. Both are counted in the notes under the plot.

**Notes under the plot.** A *Flat prior* note appears for groups whose samples do not
support a narrow assumption ([[compute.standard_curve.posterior_flat_prior|what that means]]).
A *High noise* note appears when the samples of the group scatter much more than the standards.

::: more
Prior-based values are in the same concentration units as the final concentration
(corrected for dilution). On the plot they are divided by the dilution factor of the
sample, so that they sit on the same axis as the usual estimates and the fitted curve.
:::
