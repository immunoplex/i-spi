---
id: data.results.diagnostics_overview
title: Diagnostics overview (Compare fits)
audience: user
category: procedural
see_also: [data.results.fit_diagnostics, glossary.fit_diagnostics_report, glossary.hook_effect, glossary.weak_standard, glossary.blank_wells]
---
The **Diagnostics overview** mode of Compare fits shows, on one page, how every
plate fit of the selected experiment stands at the upper end of the curve, at the
lower end of the curve and in the quality of the fit itself. It uses the same
pattern checks as the Fit diagnostics report, so the names, the colours and the
numbers are the same in both places. Press **Build overview** to read the stored
results; the page is cleared when you change experiment or reload the data.

**How to read the grid**
- Each **row** is one plate fit: antigen, feature, plate and approach
  (frequentist or Bayesian).
- Each **column** is a named pattern. P1 to P9 describe the upper end of the curve
  (for example a shared ceiling, a weak standard or a hook, where the most
  concentrated standards read lower than more dilute ones). L2 to L10 describe the
  lower end (for example a spike or a dip among the dilute standards, a noisy
  floor, or no blank wells). L1, the clean floor, is not a column: it simply means
  that none of L2 to L10 was found, and it is stated in the line at the top.
- The columns under **Curve quality** are checks of the fit itself, such as the
  sampler statistics of a Bayesian fit, that belong to no pattern. A warning shows
  as partly present and an error as detected. They describe the whole fit unit
  (the plates fitted together), so every plate of that unit carries the same cell.
- **Hover** over a cell for the pattern name, the result, the key number that
  triggered it, the reason and the one-line advice (*In brief*) of the pattern card.
- **Click** a cell to open that plate in the *All plates* view of Compare fits.
  The approach selector there keeps its default; change it if the cell belongs to
  the other approach.

**The colours**

| Colour | Meaning |
|---|---|
| Dark red, letter D | Detected: the whole signature of the pattern is present. |
| Orange, letter I | Indicated: part of the signature is present. |
| Pale green | Not detected: the check ran and found nothing. |
| Light purple, question mark | Not assessed: the check could not be run because the data it needs are missing (for example the standard wells, the samples, or the LLOQ and ULOQ, the lower and upper limits of quantification). This is **not** a clean result. |

Columns that could not be assessed for any plate are left out of the grid and
listed under it with the reason; tick **Keep columns that could not be assessed**
to show them in light purple.

**More than one standard source.** A summary appears above the grid with one block
per source and a table that counts, for each pattern, the plate fits of each
source on which it was detected or indicated, so that differences between sources
are visible at a glance. Use the **Source** selector to show the grid for one
source only.

The overview is a screening tool: it says where to look, not why. The pattern
cards, and the Fit diagnostics report, give the likely mechanisms and the checks
to try first.
