---
id: glossary.low_end_outlier
title: Low-end outlier (dilute-end spike or dip)
audience: user
category: glossary
topic: Curve models and fitting
see_also: [settings.low_end_handling, glossary.auto_mask, glossary.standard_wells, glossary.lod, glossary.hook_effect]
---

A **low-end outlier** is a single calibrator well at one of the most dilute
levels whose signal is far from what the same dilution gives on the other plates
of the fit group: a **spike** (too high) or a **dip** (too low). Typical causes
are carry-over, a pipetting slip, or bead and well artefacts.

It is easy to miss on one plate, because the fitted curve flattens in the tail
and absorbs the well with a small residual. Across plates it stands out. On the
curve plot it carries a purple open diamond; hover to see its size and the
setting that controls it.

It is not the [[glossary.hook_effect|hook effect]] (a fall at the *high* end), and
it is not a noisy plate: the rule looks for one well, not a whole plate that
reads high or low. See [[settings.low_end_handling|Low-end calibrator outliers]]
for the rule, the settings and what masking does.
