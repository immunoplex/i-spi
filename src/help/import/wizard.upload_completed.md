---
id: import.wizard.upload_completed
title: Uploading the completed layout template
audience: user
category: procedural
see_also: [import.wizard.layout_template, import.wizard.validation]
---
Upload the workbook you downloaded and (optionally) edited in the previous step.
I-SPI parses it and runs [[import.wizard.validation|validation]] immediately on
upload — there's no separate "check" button, so the **Validation** and **Preview**
sections below update as soon as the file finishes uploading. If you need to make
another change, just edit the workbook again and re-upload it; each upload
replaces the previous one.

The four fit settings in the `antigen_list` sheet must have a value; a blank cell is a
validation error. A value that differs from your study's settings overrides them for
this experiment; a value that matches them leaves the experiment following the study
([[settings.top_standard_concentration|how this works]]).
