---
id: data.results.weak_standard
title: Weak standard
audience: both
category: conceptual
see_also: [data.results.weak_standard.mechanisms, data.results.weak_standard.evidence, data.results.weak_standard.literature, glossary.weak_standard, data.results.fit_diagnostics, glossary.standard_wells, glossary.assay_dynamic_range, glossary.censoring, glossary.hook_effect, data.analysis.downstream_censoring]
references:
  - text: "Plikaytis BD, Holder PF, Pais LB, Maslanka SE, Gheesling LL, Carlone GM (1994). Determination of parallelism and nonparallelism in bioassay dilution curves. J Clin Microbiol 32(10):2441-2447."
    doi: "10.1128/jcm.32.10.2441-2447.1994"
  - text: "Miller WG et al., IFCC Working Group on Commutability (2018). Recommendations for assessing commutability, Part 1: general experimental design. Clin Chem 64(3):447-454."
    doi: "10.1373/clinchem.2017.277525"
  - text: "Nilsson G et al., IFCC Working Group on Commutability (2018). Part 2: using the difference in bias between a reference material and clinical samples. Clin Chem 64(3):455-464."
    doi: "10.1373/clinchem.2017.277541"
  - text: "Tu J, Bennett P (2017). Parallelism experiments to evaluate matrix effects, selectivity and sensitivity in ligand-binding assay method development: pros and cons. Bioanalysis 9(14):1107-1122."
    doi: "10.4155/bio-2017-0084"
  - text: "Findlay JWA, Dillard RF (2007). Appropriate calibration curve fitting in ligand binding assays. AAPS J 9(2):E260-E267."
    doi: "10.1208/aapsj0902029"
  - text: "CLSI (2018, reaffirmed 2023). EP34: Establishing and verifying an extended measuring interval through specimen dilution and spiking, 1st ed. (I-SPI has read the public preview only.)"
    url: "https://clsi.org/shop/standards/ep34/"
  - text: "Brown EP, Licht AF, Dugast AS, Choi I, Bailey-Kellogg C, Alter G, Ackerman ME (2012). High-throughput, multiplexed IgG subclassing of antigen-specific antibodies from clinical samples. J Immunol Methods 386(1-2):117-123."
    doi: "10.1016/j.jim.2012.09.007"
  - text: "van Gageldonk PGM, van Schaijk FG, van der Klis FR, Berbers GAM (2008). Development and validation of a multiplex immunoassay for the simultaneous determination of serum antibodies to Bordetella pertussis, diphtheria and tetanus. J Immunol Methods 335:79-89."
    doi: "10.1016/j.jim.2008.02.018"
  - text: "Howie HL, Delaney M, Wang X, Er LS, Kapp L, Lebedev JN, Zimring JC (2017). Errors in data interpretation from genetic variation of human analytes. JCI Insight 2(13):e94532."
    doi: "10.1172/jci.insight.94532"
  - text: "Egner W, Swallow K, Lock RJ, Patel D (2016). Falsely low IgG4 in routine analysis: how not to miss IgG4 disease. Clin Exp Immunol 186(1):57-63."
    doi: "10.1111/cei.12805"
  - text: "McAlister SM, van den Biggelaar AHJ, Thornton RB, Richmond PC (2021). Optimising a 6-plex tetanus-diphtheria-pertussis fluorescent bead-based immunoassay. MethodsX 8:101360."
    doi: "10.1016/j.mex.2021.101360"
  - text: "McAlister SM (2023). Unlocking the immunology of pertussis vaccines to guide the development of improved vaccines and schedules in Australia. PhD thesis, The University of Western Australia."
---
A standard curve can only turn a signal into a concentration **within the
signal range the standard itself produces**. A standard is **weak** for an
antigen and feature when that range is too small for the samples measured
with it: the standard levels off because of what the standard serum contains,
not because the assay cannot read higher.

**What the fit diagnostics check, per plate (raw signal):**

| | Bead array | ELISA |
|---|---|---|
| **Very weak**: top standard / blank | below 5 | below 3 |
| **Weak signal**: top standard / blank | below 10 | below 5 |
| **Samples above the standard**: share of test samples above the standard's highest signal | 10% or more (information); 30% or more (warning) | 10% or more |
| **Is the standard or the assay the limit?** How much higher the plate reads than the standard | 10x or more: **weak standard**. Less than 10x: the samples are simply above a good standard; dilute them | almost always less than 3x: **assay ceiling** (absorbance tops out); dilute the samples |

The blank is the median of the included blank wells; without blanks the lowest
standard level is used (on plates with both they agree within a few percent).
Flow cytometry and ECL plates are measured and shown but not judged: the
database does not yet hold enough fitted data to set their thresholds. The
platform comes from the plate header; when it is not recorded, the bead-array
thresholds are used and the report says so.

In the fit diagnostics the finding *weak-standard* is an **error** when half or
more of a fit unit's plates are very weak, a **warning** when half or more are
weak, and **information** otherwise. *samples-above-standard* (samples above a
good standard, or the ELISA ceiling) is a **warning** on bead arrays when half or
more of the plates have 30% or more of their samples above, otherwise
information.

**What it means for your results.** Samples above the standard's signal are
reported as above the ULOQ or saturated, with a lower bound only. No curve
fitted to this standard can give them a concentration: reading a value beyond
the standard's own signal assumes that the samples behave like the standard,
which is exactly what has failed. Values inside the range are *relative to the
standard*: by default the top standard is 10,000 arbitrary units for every
feature, so a value is a position on that standard serum's dilution scale, not
an amount of antibody, and is not comparable across features or antigens.

**What you can do.**
1. Use a standard richer in what is measured: a pool of high-responding study
   samples, or subclass-matched standards.
2. Run the samples at a higher dilution, so that they fall inside the
   standard's signal range.
3. For this feature and antigen, analyse the signal (MFI or OD) or relative
   values instead of concentrations, and treat values above the standard as
   censored (see [[data.analysis.downstream_censoring|Analysing exported concentrations downstream]]).

Changing the curve model or fit settings cannot fix a weak standard.

**Where the thresholds come from.** No published guideline gives a number for
any of these checks. Laboratories that design their own standards build them
far stronger: the Perth laboratory's accepted bead-assay standards reach about
600-8,000 times the blank, so 10 times is a minimum, not a generous bar. The cut-offs are I-SPI conventions set from every standard
curve in the I-SPI database (52,894 curves, 297 studies), where curve quality
changes sharply at exactly these points; see
[[data.results.weak_standard.evidence|Weak standard: the I-SPI analysis]].
The reasoning behind them, and what each published source does and does not
support, is in [[data.results.weak_standard.literature|Weak standard: what the literature says]].
The physical, chemical, biological and immunological reasons a standard
levels off, hooks or stops below the samples are in
[[data.results.weak_standard.mechanisms|Why standard curves level off, hook, or stop below the samples]].

::: more
**Why a standard can level off below the samples.** (The full assessment,
including why curves level off and hook, is in
[[data.results.weak_standard.mechanisms|Why standard curves level off, hook, or stop below the samples]].) The top of a standard
curve is often read as "the most signal the assay can give". It is the most
signal *that standard serum* can give. Several mechanisms can make the two
differ:

- **Composition (biology).** A reference serum has units assigned for what it
  was made for, often total IgG against a few antigens. Its content of one
  subclass can be very low. Subclass make-up is a property of the person, not
  the antigen, so a pool can be low in IgG2, IgG3 or IgG4 against every
  antigen at once, while some study samples are rich in it (Brown et al. 2012
  show exactly this for their pooled positive control).
- **Competition (chemistry).** A bead carries a fixed amount of antigen; at
  high serum input the binding sites become limiting. A plausible but untested
  consequence is that abundant IgG1 occupies most sites, capping the signal of
  a minor subclass at that serum's share.
- **Matrix.** The most concentrated standard carries far more serum than a
  sample diluted for the cohort (for example 1:10 against 1:200), which can
  lower binding at the top of the standard and produce a hook.
- **Detection reagent.** Subclass reagents can miss or mis-assign natural
  variants (allotypes) of the subclasses; a monoclonal anti-IgG3 can be blind
  to one IgG3 variant, a polyclonal anti-IgG3 can also see some IgG1 variants
  (Howie et al. 2017). Standard and samples from different populations can then
  be read with different efficiency.
- **Not saturation (physics).** Bead or detector saturation would cap the
  standard and the samples at the same high signal. When the plate reads many
  times higher than the standard, saturation is not the cause.

In the assay literature the general requirements are called **parallelism**
(a sample's dilution curve must have the same shape as the standard's) and,
for reference materials, **commutability** (the standard must behave like the
samples). A per-plate check cannot prove either; a weak standard means the
standard **may not behave like the samples** for this feature.

**How the check is computed.** Per plate, on the raw response: the
standard's highest and lowest level mean (wells in the fit or masked by the
hook rule; your manual masks left out), the median of the included blank
wells, the test samples of the same plate, antigen and feature, and the highest
response of any well on the plate. Severity is set per fit unit as described
above.
:::
