---
id: settings.group_scale_rule
title: Rule for small fit groups (Bayesian)
audience: both
category: compute-decision
params: [group_scale_rule, group_scale_max_plates]
see_also: [glossary.hierarchical_priors, glossary.bayesian_approach, glossary.identifiability]
---

The Bayesian model lets the curve of each plate differ from the average curve of
its fit group by an amount whose typical size must itself be estimated. With one
plate that size cannot be estimated, and the sampler becomes unstable (divergent
transitions, long run times).

- **None** (default): the standard model for every group.
- **Plate count**: a group of one plate is fitted with a model that has no
  plate-to-plate spread; a group of two to the largest size below is fitted with a
  tighter prior on that spread (0.3 times the standard prior); larger groups use
  the standard model.
- **Largest group** (`group_scale_max_plates`, default 5): the largest fit group
  that still receives the tighter prior.

In simulation the rule removed the divergences of small groups without a loss of
interval coverage. The form each group used is recorded in the run record
(`calib_run.params`, `groups[].group_scale`). The setting applies to the Bayesian
engine only.
