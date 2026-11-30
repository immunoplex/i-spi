---
id: glossary.hook_effect
title: Hook effect (prozone, high-dose hook)
audience: user
category: glossary
topic: Curve models and fitting
see_also: [settings.hook_handling, glossary.auto_mask, glossary.hook_unresolved, glossary.standard_wells, data.results.weak_standard.mechanisms]
---

The **hook effect** (also called the prozone or high-dose hook) is a fall in
signal at very high analyte concentrations: the standard curve rises, reaches a
peak, then bends back down instead of levelling off. On the curve plot the most
concentrated standards sit *below* a less concentrated one. Fitted as if the
curve kept rising, these points drag the top of the curve down. A sample with a
concentration past the peak reads too low, with nothing in its own signal to
show it. See [[settings.hook_handling|Hook (prozone) handling]].
