---
id: compute.standard_curve.posterior_flat_prior
title: Flat prior in a fit group
audience: user
category: conceptual
see_also: [compute.standard_curve.posterior_view, settings.posterior_estimates, glossary.censoring, glossary.concentration_interval]
---
The prior-based estimates combine what the signal of a sample says with an
assumption about how much analyte a typical sample of the fit group holds. That
assumption helps most for readings near or below the lowest quantifiable
concentration, the lower limit of quantification (LLOQ), where the curve is flat
and the signal alone cannot tell small concentrations apart.

**What is different in a group with a flat prior.** For most fit groups the samples
themselves support a fairly narrow assumption: most of them lie in a limited part
of the range. In a group marked *Flat prior* the samples are spread over the whole
range, including above the top of the curve, so the data do not support any
narrower assumption. The assumption then stays flat over the roughly eight orders
of magnitude that are considered, apart from the fixed 5% chance that a sample
holds exactly none.

**What it means for the values.** In these groups the prior-based values lean
almost entirely on the curve and the measurement noise. They therefore give little
extra help for readings near or below the LLOQ:

- the intervals at the low end stay wide;
- the probability of being below the LLOQ is not pulled towards small values;
- the prior-based median is close to the usual estimate.

The values are not wrong. They should not be read as more informative than the
usual estimate.

::: more
The group is marked when the spread of the assumption, which is fitted from the
group's samples within a limited range, reaches the upper end of that range (3, in
log10 units; the check uses 2.99 or more). Prior-based estimates are recorded with
the assumption behind each value, so the same information is in the columns
`prior_source`, `prior_location`, `prior_sd` and `prior_zero_prob` of the samples
table.
:::
