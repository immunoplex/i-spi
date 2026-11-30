---
id: glossary.model_selection_bayesian
title: Model selection (Bayesian)
audience: both
category: glossary
topic: Model selection
see_also: [glossary.loo, glossary.stacking_weights, glossary.bayesian_approach, glossary.model_selection_frequentist, data.results.loo_comparison, schema.calib_loo, compute.standard_curve.model_engine, data.results.fit_model_selection, schema.calib_fit]
references:
  - text: "curveRbayes::compare_models_loo(), compute_loo() — PSIS-LOO per candidate model plus Bayesian stacking weights; curveRcore::select_best_eligible() — the shared eligibility-gate step both engines run before ranking, and the tie rule (curveRcore >= 0.10.0, curveRbayes >= 0.7.0)."
  - text: "Sivula T, Magnusson M, Matamoros AA, Vehtari A (2022). Uncertainty in Bayesian leave-one-out cross-validation based model comparison. arXiv:2008.10296."
    url: "https://arxiv.org/abs/2008.10296"
  - text: "Vehtari A, Gelman A, Gabry J (2017). Practical Bayesian model evaluation using leave-one-out cross-validation and WAIC. Statistics and Computing 27:1413-1432."
    doi: "10.1007/s11222-016-9696-4"
---
The [[glossary.bayesian_approach|Bayesian]] engine ranks its candidate
models by **[[glossary.loo|LOO-CV]]** (leave-one-out cross-validated
predictive accuracy) rather than AIC — the same eligibility-gate step the
frequentist engine uses runs first, so an ineligible candidate is excluded
from ranking regardless of how it scores. Alongside the single best model,
the engine also computes **[[glossary.stacking_weights|stacking weights]]**
across all eligible candidates — a way of combining predictions from
several plausible model shapes rather than committing entirely to one.

**Ties go to the simpler model.** Two LOO scores only rank two models when
their difference is larger than its own uncertainty. When an eligible model
is within 4 elpd of the best, or within 2 standard errors of the paired
difference, the two are treated as tied, and the tied model with the fewest
parameters is chosen (a 4-parameter curve over a 5-parameter one). Without
this, Monte Carlo noise in the sampling picks between near-equal models, and
a refit (or a change of units) can switch the curve to a different shape.
The same idea is behind AIC's penalty for extra parameters. The criterion is
then recorded as `LOO+eligibility+parsimony`, and the chosen model is not
always the one with the top LOO score.

::: more
LOO and AIC are not on a comparable numeric scale and don't always agree on
a winner for the same data — this is expected, not a bug, since they
approximate different quantities (AIC approximates out-of-sample
prediction error under asymptotic/normality assumptions; LOO estimates it
directly via cross-validation). I-SPI never compares an AIC score against a
LOO score; see [[data.results.loo_comparison|the LOO comparison table]],
which is populated for Bayesian fits only.
:::
