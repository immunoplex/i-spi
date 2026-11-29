---
id: glossary.hook_unresolved
title: Hook unresolved
audience: user
category: glossary
topic: Curve models and fitting
see_also: [settings.hook_handling, glossary.auto_mask, glossary.hook_effect]
---

A curve is **hook unresolved** when it has a hook but automatic masking could
not remove all of it: masking every hooked level would have left too few
standards to fit the curve (at least one more level than the model has
parameters is always kept), or the masking cap stopped it. Some hooked points
then stay in the fit, so the top of the curve, the ULOQ and high samples may be
too low. The fit diagnostics list these curves. Review the plate's top
standards by hand, or run the standards over a wider concentration range. See
[[settings.hook_handling|Hook (prozone) handling]].
