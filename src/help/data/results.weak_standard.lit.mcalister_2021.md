---
id: data.results.weak_standard.lit.mcalister_2021
title: "McAlister et al. 2021: optimising a Tdap bead assay"
audience: both
category: conceptual
see_also: [data.results.weak_standard.literature, data.results.weak_standard.lit.mcalister_thesis_2023, data.results.weak_standard.lit.vangageldonk_2008, data.results.weak_standard]
references:
  - text: "McAlister SM, van den Biggelaar AHJ, Thornton RB, Richmond PC (2021). Optimising a 6-plex tetanus-diphtheria-pertussis fluorescent bead-based immunoassay. MethodsX 8:101360. Open access."
    doi: "10.1016/j.mex.2021.101360"
---
**What it is.** The Telethon Kids Institute (Perth) laboratory's published
method for its 6-plex Luminex assay of IgG to pertussis toxin, pertactin, FHA,
fimbriae 2/3, tetanus toxin and diphtheria toxin, adapted from the RIVM assay
(van Gageldonk et al. 2008). The same work, extended, is Chapter 3 of the
first author's PhD thesis.

**Key findings.**
- Standard: "A candidate in-house reference serum was created by pooling sera
  from donors with the highest response (n = 5)" out of 12 screened, calibrated
  against NIBSC 06/140 (pertussis antigens), TE-3 (tetanus) and 10/262
  (diphtheria) (p. 8). It runs as a 10-step, 3-fold curve from 1:150, fitted
  with a 5PL in Bio-Plex Manager 5.0 (pp. 3-4, 8).
- In the published figure the standard's top reaches about 25,000-30,000
  MFI above background, with pertactin, FHA and tetanus flattening over the top
  2-3 points; the bottom point is about 3-30 MFI (Fig. 3, p. 9, read from the
  figure). Plates are accepted only with background below 100 MFI (p. 9), so
  the top standard is at least about 250x the blank.
- Dynamic range was a design goal because of samples out of range: "Longer
  incubations were found to limit the dynamic range of the standard curve. As
  this would result in a higher number of test samples falling out of range, a
  30 min primary incubation time was included in the final assay methods"
  (p. 6).
- The in-house standard is not equally strong for every antigen: against the
  NIBSC references it carries 5-7x more pertactin and fimbriae antibody but
  only 0.38x the pertussis toxin and 0.19x the tetanus antibody (Table 1,
  ratios computed). One QC serum has more than twice the standard's fimbriae
  antibody (553 vs 243 IU/mL).
- Plate acceptance (from the Luminex xMAP cookbook): background below 100 MFI,
  bead count above 50, aggregation below 50%, replicate CV below 25%, standards
  and QCs "within 25% CV of expected values" (p. 9). Run-to-run QC CV below 10%
  (fimbriae below 12%) over 45 runs; MFI more variable "at higher dilutions
  where the MFI is low" (p. 10).

**What it supports here.** What a working standard looks like in a lab whose
data I-SPI analyses: built from the strongest donors, reaching near the top of
the bead's range, hundreds of times above the blank. A weak standard at 4-9x
the blank is two orders of magnitude below it. Standard strength depends on
the antigen, so the check runs per antigen, not per plate. Laboratories design
against samples falling out of range.

**What it does not support.** No threshold for the standard's top or its ratio
to the blank (the 250x is a calculation), no upper limit of quantitation, no
rule for samples out of range ("OOR" is defined but its handling is not), no
hook effect, no IgG subclasses. Several details are "data not shown", and a few
numbers differ between the methods text and the tables.
