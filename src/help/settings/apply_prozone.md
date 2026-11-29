---
id: settings.apply_prozone
title: Prozone (high-dose hook) correction (legacy)
audience: user
category: compute-decision
params: [apply_prozone]
see_also: [settings.hook_handling, glossary.hook_effect]
references:
  - text: "curveRcore getting-started vignette, §\"Preprocessing with preprocess_standards()\" -- correct_prozone()"
    url: "https://immunoplex.github.io/curveRcore/articles/getting-started.html"
---

This switch has been replaced by [[settings.hook_handling|Hook (prozone)
handling]]. It is still read for studies that set it: **on** means the prozone
*correction*, **off** means no hook handling. When both are set, a value you
set here for a more specific scope (experiment, feature or antigen) wins over
Hook handling.

At very high analyte concentrations some assays produce a *lower* signal
rather than a higher one: the curve bends back down, or "hooks"
([[glossary.hook_effect|hook effect]]).

What the correction actually does: it takes the highest included response as
the peak and replaces every standard response past it with a made-up value that
keeps rising slowly. The curve then never levels off, its upper asymptote tends
to run to its bound, and samples that are really above the top of the curve can
receive a concentration. Masking the hooked levels instead (Hook handling =
*mask*) gave better curves at every hook depth in our assessment.
