---
id: settings.top_standard_concentration
title: Top standard concentration
audience: user
category: procedural
params: [standard_curve_concentration]
see_also: [import.wizard.layout_template, import.wizard.upload_completed, settings.calibration.overview]
---
**What it is.** The concentration of the standard before it is diluted (the top of
the standard curve). I-SPI divides it by each standard well's dilution to get the
concentration of that well, so every concentration I-SPI reports is in the units you
enter here. Change it by a factor of 10 and every estimated concentration changes by
exactly that factor.

**Set it once.** Set the value at **Study** (or **Project**) level in the settings
editor. Every layout template you download for that study is pre-filled with it, and
every experiment you import follows it: if you later change the study value, the
experiments that did not override it follow the change.

**Where a template's value comes from.** For each analyte and antigen, the template
shows the first of these that exists:

1. a value set in the settings for that experiment, study or project;
2. the I-SPI default, **10,000**.

If the settings cannot be read when the template is built, the template uses 10,000
and tells you so. The cell is never blank, and it must not be blank when you upload.

**Changing it for one experiment.** Type a different value in the template. On upload,
a value that differs from the settings **overrides the setting for that experiment**
(for that analyte and antigen only); a value that matches the settings writes
nothing, so the experiment keeps following them. This also applies if the study
value changed between downloading and uploading the template: the number in the file
is the one used.

::: more
The same rule applies to the three lower-asymptote columns in the template
(`l_asy_min_constraint`, `l_asy_max_constraint`, `l_asy_constraint_method`).

Experiments imported before this behaviour was introduced keep the values they were
imported with (older templates pre-filled 100,000). To correct one, change it in the
settings editor at the experiment, analyte and antigen level, or revert the override
there so the experiment follows the study value again.
:::
