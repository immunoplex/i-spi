---
id: settings.posterior_estimates
title: Prior-based estimates below the LLOQ
audience: both
category: compute-decision
params: [posterior_estimates, posterior_zero_prob, posterior_min_samples]
see_also: [glossary.censoring, glossary.posterior_predictive, glossary.concentration_interval, settings.group_scale_rule]
---

The usual estimate of a concentration is a single number found by reading the
fitted curve at the sample's signal. Near and below the lowest quantifiable
concentration (the LLOQ) that number is unreliable: the curve is flat there, so
many concentrations, down to zero, give almost the same signal.

**Prior-based estimates** add, beside the usual columns, an interval and a
probability for every sample. They combine what the signal says with a stated
assumption about the concentrations in the fit group: most samples are small,
and a few (5% by default) contain none. The assumption is recorded with every
value (`prior_source`, `prior_location`, `prior_sd`, `prior_zero_prob`), so a value
is never shown without the assumptions behind it.

- **None** (default): the usual columns only.
- **On**: the Bayesian engine also writes `post_q_lo`, `post_q_med`, `post_q_hi`,
  `post_mean`, `post_p_below_lloq` and the prior used. The usual columns do not
  change. The frequentist engine ignores the setting.
- **Probability of exactly zero** (`posterior_zero_prob`, default 0.05): fixed,
  not fitted, because fitting it was unreliable in simulation.
- **Fewest samples to fit a prior** (`posterior_min_samples`, default 20): a fit
  group with at least this many samples fits its own assumption. A smaller group
  uses a stored one if there is one, and otherwise a wide default assumption
  (`prior_source = default`).

A fit group whose selected model has no LLOQ gets `post_status = no_lloq` and no
values. A sample whose signal lies above the standards gets
`post_status = above_standards` and no values.

In **Compute fits**, *Use settings* applies this setting per antigen; choosing a
value there overrides it for that job only.
