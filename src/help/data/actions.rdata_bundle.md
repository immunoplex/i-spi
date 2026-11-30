---
id: data.actions.rdata_bundle
title: RData Bundle
audience: user
category: procedural
see_also: [data.actions.json_bundle, data.actions.excel_bundle]
---
Downloads every table on this tab for the current study/experiment as one
`.RData` file — a manifest describing each table, the study's resolved
settings, its annotations, and the full (uncapped) data for every table,
ready to `load()` directly in R. Use [[data.actions.json_bundle|the JSON
export]] or [[data.actions.excel_bundle|the Excel workbook]] instead if you
need the same bundle outside R.

**Settings.** `settings` lists every setting as resolved for the experiment,
with `tier_rank` saying where its value was set (0 system default, 1 project,
2 study, 3 experiment, 4 feature, 5 feature + antigen). A setting can also be
set for one feature or one antigen within the experiment; the layout upload,
for example, writes Top Standard Concentration for each antigen and feature.
Each fit uses the value for its own antigen and feature, so where any of them
differs from the experiment value, the `antigen_feature_values` column says
which value and for which antigen/feature, and `settings_by_antigen` lists it
for every antigen and feature, with where it was set. An empty
`settings_by_antigen` means every curve used the values in `settings`.

**Precision-weights metadata.** The bundle also carries `weights_meta`: which weighting model produced the stored weights (multiplicative or additive), the curveRweights version, how many samples, curve groups and censored samples, and when they were computed. The per-table CSVs for the weights tables carry `model` and `weights_pkg_version` on every row. See [[glossary.precision_weight|precision weights]] and [[glossary.reliability|reliability]].
