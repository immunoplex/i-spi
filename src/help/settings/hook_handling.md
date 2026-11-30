---
id: settings.hook_handling
title: Hook (prozone) handling
audience: both
category: compute-decision
params: [hook_handling, hook_mask_sd, hook_mask_max_levels]
see_also: [glossary.hook_effect, glossary.auto_mask, glossary.hook_unresolved, glossary.noise_model]
references:
  - text: "curveRcore reference: detect_hook(), hook_mask() and preprocess_standards(hook_handling =)"
    url: "https://immunoplex.github.io/curveRcore/reference/index.html"
---

At the highest standard concentrations some assays give a *lower* signal
instead of levelling off: the curve rises, peaks, then falls again. This is the
[[glossary.hook_effect|hook (prozone) effect]]. Fitting those falling points as
if the curve kept rising pulls the top of the curve down, lowers the ULOQ and
can make a high sample read low.

**Hook handling** decides what I-SPI does about it:

- **Mask** (default for new studies): for each standard curve, find the levels
  more concentrated than the peak that fall clearly below it, and leave them
  out of the fit ([[glossary.auto_mask|automatic masking]]). Curves without a
  hook are not changed. Masked points stay on the plot with their own symbol.
- **Correct**: the older prozone correction. It replaces every response past
  the peak with a made-up value that keeps rising, so the curve never levels
  off. It is kept so earlier results reproduce; it is not recommended.
- **None**: every standard is fitted as measured.

This setting replaces the earlier **Apply prozone correction** switch (on =
*correct*, off = *none*). Studies that already had fits when this setting
arrived keep their earlier behaviour until you change it here.

**Detection threshold** (default 1): how far below the peak, in noise standard
deviations, a level must fall to count as hooked. A dip within the noise is not
a hook. Raise it to mask only deeper hooks.

**Masking cap** (default 0 = no cap): the most levels masked on one curve.
Masking exactly the hooked levels gave the best curves in our assessment;
a cap leaves hooked points in on deep hooks.

**Your masks always win.** Points you masked by hand stay masked, and the rule
never unmasks anything. To keep points the rule masked, set Hook handling to
*none* for that study, experiment or antigen and recompute, or mask the points
you want to drop yourself.

In **Compute fits**, *Use settings* applies this setting per antigen; choosing
an option there overrides it for that job only.

::: more
**How the rule works.** Per curve, the standards are averaged per dilution
(manual masks excluded) and the highest mean is the peak. The noise at the peak
comes from the fit group's additive + proportional noise model, estimated from
the standards at or below each curve's peak so that the hook cannot inflate it.
A level more concentrated than the peak is hooked when it falls more than the
threshold below the peak; the rule masks every level from the top down through
the least concentrated hooked level. Masked wells are recorded with exclusion
reason *prozone*.

**When the rule holds back.** It never masks the peak, and it always keeps at
least one more level than the largest model has parameters (at least 5). If
that or the cap stops it, the curve is flagged
[[glossary.hook_unresolved|hook unresolved]]: some hooked points remain in the
fit. The fit diagnostics report these curves.

**What masking does not fix.** A *sample* whose concentration lies past the
peak also reads too low, and masking the standards does not change that. Treat
samples near the top standards' signal with caution and retest samples above
the ULOQ at a higher dilution.

**The assessment behind the defaults** (2,760 bead-assay curves plus an ELISA
study, both engines): masking the hooked levels beat the prozone correction at
every hook depth (+24% quantified samples overall); a 2-SD threshold missed
shallow hooks; masking a fixed one or two levels was worse than masking the
measured amount.
:::
