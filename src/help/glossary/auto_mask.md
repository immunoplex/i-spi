---
id: glossary.auto_mask
title: Automatic masking (hook)
audience: user
category: glossary
topic: Curve models and fitting
see_also: [settings.hook_handling, glossary.hook_effect, glossary.hook_unresolved, glossary.standard_wells]
---

**Automatic masking** leaves out of the fit the standard levels that the hook
rule finds past the peak of the curve ([[glossary.hook_effect|hook effect]]).
It runs when Hook handling is *mask*. The wells are recorded with exclusion
reason *prozone*, kept on the curve plot as orange downward triangles
("Standard (masked: hook)"), and listed on the Parameters tab. They are separate
from the masks you set by hand: the rule never unmasks your points, and you
can undo its masks by setting Hook handling to *none* and recomputing. See
[[settings.hook_handling|Hook (prozone) handling]].
