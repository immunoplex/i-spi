---
id: glossary.weak_standard
title: Weak standard
audience: user
category: glossary
topic: Detection and quantification limits
see_also: [data.results.weak_standard, data.results.weak_standard.mechanisms, data.results.weak_standard.evidence, data.results.weak_standard.literature, glossary.assay_dynamic_range, glossary.standard_wells, glossary.censoring]
---

A standard is **weak** for an antigen and feature when its signal range is
too small for the samples measured with it: its most concentrated level reads
too little above the blank (below 10 times on bead arrays, 5 times on ELISA),
or many samples read above its highest signal while the plate reads at least
10 times higher elsewhere. The standard levels off because of what the standard
serum contains, not because the assay cannot read higher. Samples above it get
only a lower bound, and values inside its range are relative to that standard.
See [[data.results.weak_standard|Weak standard]] for why this happens, what to
do, the I-SPI analysis behind the thresholds and the literature.
