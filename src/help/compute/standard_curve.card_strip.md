---
id: compute.standard_curve.card_strip
title: Reading the pattern cards under the curve
audience: user
category: conceptual
see_also: [data.results.fit_diagnostics, data.results.diagnostics_overview, compute.standard_curve.posterior_view, glossary.hook_effect, glossary.censoring]
---
**Show pattern cards for this curve** (a tick box on the left of Explore fits) adds a strip under
the plot. It lists the named patterns that I-SPI found in the plate fit on screen. There are 19
pattern cards: P1 to P9 describe the upper end of the curve and L1 to L10 the lower end. L1 (a clean
floor) is not a finding: it simply means that none of L2 to L10 was found.

The strip is off by default. The first time it is switched on for an experiment, I-SPI reads the
stored results of the whole experiment, the same results as the Fit diagnostics report, and checks
every plate fit at once. Choosing another plate or method afterwards is immediate. The check is
repeated only when the stored fits change. Nothing here changes the plot, the fits or the stored
results.

**What the strip shows**

- **A chip for each pattern that was found.** A chip gives the card number, its title, a marker and,
  where the check produces one, a key number. The marker has three parts that carry the same meaning:
  the colour, the letter and the word. *[D] Detected* (dark red) means the whole signature of the
  card is present. *[I] Indicated* (orange) means part of the signature is present.
- **Select a chip** to open the card for this curve: the *In brief* line (what to do), what the data
  show for this curve (the result, the reason and every number the check found), what to check first,
  the evidence labels of the card and what cannot be told from the stored data. *Full card text*
  opens the whole card in a window.
- **One line for the patterns that could not be assessed**, for example "3 patterns could not be
  assessed: the data they need are missing". A check cannot run when the data it needs are not
  stored, or when it needs the bench. This is **not** a clean result: select the line to see which
  patterns, why, and what they need.
- **A collapsed count for the patterns that were checked and not found.** Not detected means that
  the check ran and found no sign of the pattern. It says nothing about problems that the 19 cards
  do not describe.

**Evidence labels.** Every card marks each likely cause with how well it is supported. *Shown*: measured in
I-SPI data or in a published source. *Supported*: a source describes the mechanism in a related setting.
*Hypothesis*: the I-SPI team's reasoning, not yet tested. *Convention*: a rule or cut-off agreed by
the team, not derived from data; the cut-offs of the checks are conventions. The strip lists every
label that occurs in the card, not only the weakest, and a likely cause is a candidate explanation,
not a diagnosis.

**Both estimate views.** The strip works for frequentist and Bayesian fits and for the Classic,
Posterior and Both views of the sample estimates. It does not change with the view: the cards
describe the standards, the blanks and the samples as stored.

**If the strip says it could not check.** When a result table is not available for the experiment
(for example the standard wells or the sample results), the patterns that need it are shown as not
assessed, with the reason, and the plot is not affected. The same checks, for all plates of an
experiment at once, are in Compare fits under *Diagnostics overview*.

::: more
The strip uses the same rules as the Fit diagnostics report (rule version shown in the strip). The
card text is read from the card files shipped with I-SPI, so the titles, the *In brief* lines and the
evidence labels here are the ones in the report and in the guides. A card for a pattern that applies
to a whole fit unit and not to one plate is shown on every plate of that unit.
:::
