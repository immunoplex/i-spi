---
id: data.results.weak_standard.mechanisms
title: "Why standard curves level off, hook, or stop below the samples"
audience: both
category: conceptual
see_also: [data.results.weak_standard, data.results.weak_standard.evidence, data.results.weak_standard.literature, glossary.hook_effect, glossary.auto_mask, settings.hook_handling, glossary.assay_dynamic_range]
---
The top of a standard curve can do three different things, and each has
different causes:

- **Level off** (an upper plateau): more standard gives no more signal.
- **Hook** (prozone): the most concentrated standards give *less* signal than
  a more dilute one.
- **Stop below the samples** (a weak standard): the curve levels off at a
  signal that many samples on the same plate exceed.

This note goes through the physical, chemical, biochemical, biological and
immunological reasons, what each predicts on a plate, and what the I-SPI data
and the literature show. Each point is marked **shown** (measured in I-SPI
data or reported in a source), **supported** (a source describes the mechanism
in a related setting) or **hypothesis** (I-SPI's reasoning, not yet tested).

### Why a curve levels off

**1. The bead's antigen runs out (physics and chemistry; shown).** A bead
carries a fixed amount of antigen. Once its binding sites are occupied, more
antibody cannot bind: "when saturating quantities of plasma IgG are utilized,
antigen binding sites become limiting" (Brown et al. 2012). Laboratories
choose the coating dose at the point of bead saturation and see the standards
level off at about 28,000-32,000 MFI (McAlister 2021, 2023).
*Predicts:* standards and strong samples level off at the same high signal.

**2. The reader tops out (physics; supported).** The fluorescence reader has a
maximum it can report; standards designed "up to the maximum MFI signal of the
Bio-Plex" level off there (van Gageldonk et al. 2008). In the I-SPI database,
for 90% of bead-array curves the plate's highest signal is at most about
31,000 MFI.
*Predicts:* the same ceiling for every analyte on the instrument.

**3. The detection reagent is limiting (chemistry; supported).** If too
little labelled anti-IgG is added, it, not the antibody, sets the ceiling.
Laboratories titrate each lot of detection reagent for this reason (McAlister
2023, section 3.6.3).
*Predicts:* the ceiling moves with the reagent dilution or lot.

**4. The antigen-antibody reaction reaches its equilibrium (biochemistry;
supported).** Binding approaches a maximum set by the antibody's affinity and
the washes, which remove weakly bound antibody. Antibodies of different
avidity give dilution curves of different shape (Plikaytis et al. 1994; Tu &
Bennett 2017).
*Predicts:* sera of different avidity level off at different heights and
slopes.

These four explain a **healthy** plateau: high, near the top of the
instrument, and shared by standard and samples. They do not explain a standard
that levels off at 200 MFI on a plate that reads 30,000.

### Why a standard can stop below the samples

**5. The standard contains too little of what is measured (biology and
immunology; shown).** A reference serum has units assigned for what it was
made for, for example total IgG against a few pertussis antigens. Its content
of one IgG subclass, or of antibody to another antigen, can be very low. A
subclass profile belongs to the person, not the antigen, so a pool can be low
in IgG2, IgG3 or IgG4 against every antigen at once while individual samples
are rich in it; one study's pooled control gave 50-80 MFI in IgG2-4 while a
single subject reached 10,000 MFI in IgG3 (Brown et al. 2012). In I-SPI data
the IgG1 standard was weak only with the WHO pertussis serum and only for
diphtheria, polio and the pentamer, the antigens it carries no units for.
*Predicts:* the standard levels off low, samples exceed it, the plate reads
much higher elsewhere, and a stronger standard (a high-titre pool) fixes it.

**6. Abundant antibodies crowd out a minor one (chemistry; hypothesis).** At
the standard's most concentrated dilutions the bead's antigen sites fill
(mechanism 1), mostly with the most abundant antibodies, usually IgG1. The
signal of a minor subclass then levels off at that serum's share of the bound
antibody, not at the bead's capacity. A sample with a larger share levels off
higher. Brown et al. show that antibodies to the same site compete; competition
between subclasses has not been tested.
*Predicts:* a low plateau for minor subclasses, higher for samples with a
larger share; spiking IgG1 into the standard lowers its IgG3 plateau.

**7. The detection reagent reads standard and samples differently
(immunology and genetics; supported).** Subclass reagents can miss or
mis-assign natural variants (allotypes) of the subclasses: both monoclonal
anti-IgG3 reagents tested missed one IgG3 variant entirely, and polyclonal
anti-IgG3 reagents also detected some IgG1 variants at about 10-18% of the
correct signal (Howie et al. 2017). A standard and samples from different
populations can therefore be read with different efficiency. A polyclonal
reagent's cross-reaction with IgG1 could raise the apparent IgG3 of IgG1-rich
samples (hypothesis).
*Predicts:* the gap between standard and samples changes when a reagent of the
other type (monoclonal vs polyclonal) is used.

**8. The samples are biologically different from the standard (immunology;
supported).** "This commonly occurs when infant serum antibody values are
interpolated from standard reference curves constructed from values for
serially diluted adult sera" (Plikaytis et al. 1994). Recently vaccinated or
infected people can carry antibodies of a different subclass mix and avidity
than a pooled adult reference; maternal antibody puts many infant baseline
samples high (McAlister 2023).
*Predicts:* the curves of standard and samples differ in shape, not only in
height.

**Not saturation.** If the bead or the reader set the limit (mechanisms 1-2),
standard and samples would share one high ceiling. When the plate reads 10 or
more times higher than the standard, the standard is the limit; that is the
basis of the weak-standard check (see [[data.results.weak_standard.evidence|the I-SPI analysis]]).

### Why a curve hooks

**9. Antigen excess in solution (chemistry; supported, other assay type).** In
fluid-phase assays too much analyte dissolves the immune complexes, so "the
same output signal, can be produced by two samples of differing antigen
concentration ... One measurement is correct the other is falsely low"
(Egner et al. 2016). That is the classic prozone, in a nephelometric assay of
total IgG4. It shows the principle and its cure (dilute and check linearity),
but it is not the mechanism of a bead assay, where the antigen is fixed on the
bead.

**10. Competition and displacement on the bead (chemistry; hypothesis).** At
the highest serum concentrations, higher-affinity or more abundant antibodies
can displace others from the limited antigen, so the measured antibody falls
as the serum gets stronger. This fits a minor subclass, but total IgG and IgG1
hook almost as often in the same study (92% and 87%), so it cannot be the
whole story.

**11. Matrix at high serum concentration (biochemistry; supported).** The
most concentrated standard carries far more serum than a sample diluted for
the study (for example 1:10 against 1:200): more serum proteins, lipids,
rheumatoid factor, complement and other interfering antibodies. Tu & Bennett
list the high-dose hook among matrix interferences and note that interference
that disappears on dilution is non-specific. Unbound antibody left in the well
could also consume detection reagent if washing is incomplete (hypothesis).
*Predicts:* the hook sits at the 1-2 most concentrated levels and goes away
with a higher starting dilution; it affects every feature, including total
IgG.

**12. Crowding on the bead (physics; hypothesis).** At very high antibody
density on the bead, bound antibodies may hinder each other or the detection
reagent's access to their Fc region, lowering the signal per antibody.
*Predicts:* a hook that depends on the coating density.

Coating dose also matters: in coating titrations, the signal of some
pneumococcal serotypes fell at the highest coating dose (McAlister 2023); that
is a bead-preparation effect, not a hook in the serum dilution series.

**What a hook does to results (shown).** Hooked top standards pull the fitted
top of the curve down, which lowers the ULOQ and makes high samples read low.
Read back as unknowns, hooked standard levels came out too low in 59-64% of
cases and never within 0.15 log10. I-SPI masks hooked standard levels
automatically (see [[settings.hook_handling|Hook (prozone) handling]]). A
*sample* whose signal is past the peak can also read too low, and masking the
standards does not protect it; a second, higher dilution is the check.

### How to tell the mechanisms apart

| Check | Points to |
|---|---|
| The plate reads 10x or more above the standard | the standard's content (5-8), not saturation (1-2) |
| Standard and strong samples share one high ceiling | bead or reader saturation (1-2); dilute the samples |
| The hook disappears with a higher starting dilution of the standard | matrix (11) or competition (10) at high serum concentration |
| Spiking IgG1 into the standard lowers its IgG3 plateau | competition (6, 10) |
| The standard-to-sample gap changes with a different detection reagent | the detection reagent (7) |
| A pool of high-responding study samples reaches the samples' signal | the standard's composition (5) |
| Samples run at two dilutions disagree after correcting for dilution | non-parallel curves (4, 8) or a sample past the peak |

These checks need dilution series and spiking at the bench; a single plate can
point to a mechanism but cannot prove it.
