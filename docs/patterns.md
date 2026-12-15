<!-- Copied from the stored pattern card library (rule version cards-1.1, made by curveRpatterns); a static copy, edited by hand -->

# Pattern reference

Each pattern card describes one way in which a standard curve can look, why it happens, what to check first and what I-SPI shows. The 19 patterns are grouped by the end of the curve they concern. Each entry gives the one-line summary of the card and the evidence labels that the card uses.

**Evidence labels.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

The cut-offs of the detectors are Conventions. A cause marked Hypothesis or Supported is a candidate explanation, not a diagnosis; I-SPI cannot tell the causes apart from stored data unless the card says so.

## Upper end of the curve

| Id | Title | In brief | Evidence labels |
|---|---|---|---|
| P1 | Shared high ceiling (saturation) | The standards and the strongest samples flatten at the same high signal. The assay is at its limit and not the standard; dilute the samples and re-assay them. | Supported, Hypothesis, Convention |
| P2 | Samples above a good standard | Many samples lie above a standard that is itself strong. The standard behaves correctly; dilute and re-assay the samples. | Shown, Hypothesis, Convention |
| P3 | ELISA absorbance ceiling | On an ELISA the plate maximum lies close to the top of the standard, because the absorbance scale tops out. This is an assay ceiling and not a weak standard. | Shown, Hypothesis, Convention |
| P4 | Weak standard | The standard levels off low, where many samples exceed it, while the plate reads far higher. The standard is at fault, and no change of curve model can repair it. Use a better standard, dilute the samples, and treat values above the standard as censored. | Shown, Supported, Hypothesis, Convention |
| P5 | Shallow hook (one or two levels) | The one or two most concentrated standards read below a more dilute level. Let the I-SPI rule mask them; do not use the prozone correction. | Supported, Hypothesis, Convention |
| P6 | Deep hook, or no plateau after masking | Three or more top levels are affected, or masking leaves a curve that is still rising. The upper range is unresolved; change the standard series and report the samples above the highest included standard as censored. | Shown, Convention |
| P7 | Sample past the peak (hook on the sample side) | A sample whose true concentration lies past the peak of the curve can read too low without any flag. Re-run it at a second, higher dilution. | Shown, Supported, Hypothesis |
| P8 | Samples that do not behave like the standard | The dilution curves of the samples differ in shape from the curve of the standard. Check parallelism, consider a standard closer to the samples, and report the values as relative. | Supported, Convention |
| P9 | A single aberrant top well | One replicate of a top standard lies far from its partner on one plate. Review the plate and, if the well is masked, record the reason. | Hypothesis, Convention |

## Lower end of the curve

| Id | Title | In brief | Evidence labels |
|---|---|---|---|
| L1 | Clean floor | A normal floor. The limit is a property of the assay; report it and correct nothing. | Shown, Convention |
| L2 | Isolated spike | One well is far too high at the dilute end, most probably through carry-over of beads (bead arrays only) or a pipetting slip. Flag it; mask it by rule only if the study uses masking; put duplicates at the dilute levels next time. | Shown, Supported, Hypothesis, Convention |
| L3 | Isolated dip | One well is far too low at the dilute end, most probably through a missed pipetting step or too few beads. Handle it as for L2. | Supported, Hypothesis, Convention |
| L4 | Noisy low plateau | Several dilute wells scatter and the floor moves between plates. Check the number of beads and the blank wells, and treat the floor as unresolved. | Shown, Supported, Convention, Stated, not shown |
| L5 | The standard series stops above the blank | The standard series stops above background. Extend the series, and read the share of samples below the limit of detection as "not reached". | Shown, Convention, Not shown |
| L6 | Standards or samples read below the blank | The lowest standards or samples give less signal than the blank. Do not subtract the blank, and check that the diluents match. | Shown, Supported, Convention |
| L7 | No blank wells | There are no blank wells. Record the fact and add at least two blank wells to each plate next time. | Convention |
| L8 | The whole low end of one plate reads high or low | The whole low end of one plate reads high or low. This is a plate effect and not a spike; correct it when the plates are placed on a common scale. | Shown, Convention |
| L9 | Samples at high dilution do not behave like the standard | Samples at high dilution do not agree with the standard. Run them at two dilutions and report them as censored. | Shown, Supported, Hypothesis, Convention |
| L10 | No dose response at the low end, or a weak series | The series is flat or weak, so the standard is at fault. See the upper-end guide. | Shown, Hypothesis, Convention |

## Upper end of the curve: the cards

### P1. Shared high ceiling (saturation)

Pattern P1, upper end of the curve.

**In brief.** The standards and the strongest samples flatten at the same high signal. The assay is at its limit and not the standard; dilute the samples and re-assay them.

**What it looks like.**

- The top standards and the strongest samples flatten at about the same high signal. On bead arrays this is usually near the top of the instrument's range: for 90% of bead-array curves in the database the highest signal on the plate is at most about 30,500 MFI (**shown**, I-SPI data). The standard is strong relative to the blank, and the plate maximum is less than 10 times the top of the standard.

**Why it happens** (the likely causes, each with its evidence label):

- The antigen on the beads is used up: **supported** (Brown et al. 2012 state that antigen binding sites become limiting when saturating quantities of plasma IgG are used, in a subclass assay with HIV antigens. McAlister et al. 2021 and McAlister 2023 chose the coating dose as the lowest dose beyond which the signal at the middle of the curve no longer rose, and their standards plateau at about 28,000 to 32,000 MFI (values read from figures); the papers give no cause for the plateau, so that attributing it to saturation of the bead is an inference) (Evidence label: Supported)
- The reader reaches its maximum: **supported** (van Gageldonk et al. 2008 diluted their reference sera "up to the maximum MFI signal of the Bio-Plex". McAlister 2023 states no instrument maximum for its plateau, so that a ceiling of about 30,000 MFI cannot be attributed to the reader without another source) (Evidence label: Supported)
- Too little detection reagent sets the ceiling: **hypothesis**. McAlister 2023 titrated each new lot of reagent so that its signal matched that of the old lot, which shows that the reagent affects the level of the signal and not that it sets the ceiling (Evidence label: Hypothesis)
- Binding of antibody to antigen reaches equilibrium, at a maximum set by affinity and by the washes: **hypothesis**. Plikaytis et al. (1994) and Tu and Bennett (2017) show that differences in the binding characteristics of antibodies change the shape of dilution curves, which is related but is not this mechanism (Evidence label: Hypothesis)

**How to tell the causes apart.**

- The same ceiling for every analyte on the instrument points to the reader
- A ceiling that moves with the dilution or the lot of the detection reagent points to the reagent
- A ceiling that moves with the coating dose points to the capacity of the bead
- In a bead assay for antibodies to malaria antigens, the standard curves of six purified classes of antibody, each captured on its own bead, level off at about 25,000 to 32,000 MFI, with no fall at the top in the examples shown (Vidal et al. 2018, Figure 1; values read from the figure and approximate; **shown** for that assay). The authors give no cause for the plateau and did not look for a shared ceiling, so that it is consistent with a ceiling of the reader but does not show one (**hypothesis**)

**What to check first.**

- The same ceiling for every analyte on the instrument points to the reader
- A ceiling that moves with the dilution or the lot of the detection reagent points to the reagent

**What I-SPI shows.** No finding of its own. The weak-standard finding is not raised, and the strongest samples fall in the classes "above the ULOQ" or "saturated"

**What to do.**

- Samples above the ULOQ are genuinely high: do not extrapolate beyond the curve
- Re-assay them at a higher dilution so that they fall within the measuring range, the approach that guideline EP34 describes for specimens above the upper limit (preview only)
- Until then, report them as above the ULOQ (censored, with a lower bound)
- For future runs, check the titration of the reagent and the coating dose if the ceiling is lower than expected

**Evidence labels of this card.**

- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Plate maximum below this multiple of the top standard (the P1 versus P2 split uses p1_headroom_max). Value: 10. Source: FD_WEAK_THRESH$bead_array$headroom.
- Top standard at least this multiple of the blank (the weak-standard finding is not raised). Value: 10. Source: FD_WEAK_THRESH$bead_array$weak.
- Highest signal on 90% of bead-array curves, in MFI (reference value, not a rule). Value: 30500. Source: guide Section 5, pattern P1.
- Plate maximum no more than this multiple of the top standard, with flat top levels: P1 (otherwise P2); Convention. Value: 1.5. Source: convention. Status: accepted by owner.
- Top two included standard levels within this many log10: flat; Convention. Value: 0.05. Source: FD_THRESH$hook_drop_log10. Status: accepted by owner.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks that separate the reader, the reagent and the bead (other analytes, reagent dilution, coating dose) need the bench; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** Platform is flow or ECL (not judged), the plate has no samples, or no blank and no lowest standard exist to scale against.

**References.**

- Brown et al. 2012
- McAlister et al. 2021
- McAlister 2023
- van Gageldonk et al. 2008
- Plikaytis et al. 1994
- Tu and Bennett 2017
- Vidal et al. 2018

### P2. Samples above a good standard

Pattern P2, upper end of the curve.

**In brief.** Many samples lie above a standard that is itself strong. The standard behaves correctly; dilute and re-assay the samples.

**What it looks like.**

- The samples-above-standard finding is raised (10% or more of the samples lie above the highest signal of the standard). The standard is strong (a top-to-blank ratio well above 10 on bead arrays). The plate maximum is less than 10 times the top of the standard.

**Why it happens** (the likely causes, each with its evidence label):

- The samples are simply more concentrated than the top of the standard series: **shown** as a pattern. Where the headroom was up to 3, 68% to 76% of fits were eligible and the dynamic range was 1.9 decades; at 3 to 10, 51% were eligible and the dynamic range was 1.3 decades (Section 8.4). The explanation is the plain reading of this pattern and no source tests it (Evidence label: Shown)
- Non-specific signal in some of the samples: **hypothesis** for the plates of this guide. In a bead assay for antibodies to pneumococcal polysaccharides, 33 sera that gave very high false-positive results (about 15 of every 1,000 sera tested) read between 905 and 18,674 MFI on beads that carried no antigen, against 38 MFI for a control serum, and a change of the bead buffer removed on average 99.7% of that signal (Pickering et al. 2010; **shown** for that assay, which used one lot of one bead type and a small panel of sera). Whether such sera add to the samples that read above the standards in I-SPI data has not been examined (Evidence label: Hypothesis, Shown)

**How to tell the causes apart.**

- Headroom below 10, with a strong standard
- Compare with pattern P4, in which the headroom is 10 or more
- A sample that reads high for many unrelated antigens at once, or on a bead without antigen, points to non-specific binding and not to a high concentration (**hypothesis**; Pickering et al. 2010 found it for sera with false-positive results against many serotypes at once)

**What to check first.**

- Headroom below 10, with a strong standard
- Compare with pattern P4, in which the headroom is 10 or more

**What I-SPI shows.** The samples-above-standard finding: information at 10% or more, and a warning on bead arrays when half or more of the plates have 30% or more of their samples above (Convention)

**What to do.**

- Dilute and re-assay the samples above the ULOQ
- Report them as above the ULOQ meanwhile, and do not give them a value from outside the curve
- If this is common across a study, start the dilution of the samples higher in future runs, or extend the standard series upward (a higher top concentration), and never narrow it (Findlay and Dillard 2007 found that widening the range with anchor points is better than narrowing it)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Share of samples above the top standard that raises the finding. Value: 0.1. Source: FD_WEAK_THRESH$bead_array$above_info.
- Share of samples above on one plate that counts toward a warning. Value: 0.3. Source: FD_WEAK_THRESH$bead_array$above_warn.
- Plate maximum below this multiple of the top standard. Value: 10. Source: FD_WEAK_THRESH$bead_array$headroom.
- Top standard at least this multiple of the blank. Value: 10. Source: FD_WEAK_THRESH$bead_array$weak.
- Share of the plates of a fit unit at 30% or more that makes it a warning. Value: 0.5. Source: FD_THRESH$weak_unit_share.
- Plate maximum up to this multiple of the top standard with flat top levels is P1, not P2; Convention. Value: 1.5. Source: convention. Status: accepted by owner.
- Top two included standard levels within this many log10: flat; Convention. Value: 0.05. Source: FD_THRESH$hook_drop_log10. Status: accepted by owner.
- ELISA: a headroom of this or more is P2 (below it: P3); Convention. Value: 3. Source: convention. Status: accepted by owner.

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** Platform is flow or ECL (not judged), the plate has no samples, or the top standard cannot be scaled against a blank.

**References.**

- Pickering et al. 2010
- Findlay and Dillard 2007

### P3. ELISA absorbance ceiling

Pattern P3, upper end of the curve.

**In brief.** On an ELISA the plate maximum lies close to the top of the standard, because the absorbance scale tops out. This is an assay ceiling and not a weak standard.

**What it looks like.**

- The highest well of an ELISA plate is less than 3 times the top of the standard. The standards and the strong samples flatten together. In the database, 86% of the ELISA curves with 10% or more of their samples above the standard had a headroom below 3 (the samples lay about 1.5 times above the top standard).

**Why it happens** (the likely causes, each with its evidence label):

- The absorbance scale reaches its limit: the pattern is **shown** in I-SPI data (Section 8.4); that the limit lies in the reader is **hypothesis**, and no source in this guide examines it (Evidence label: Shown, Hypothesis)

**What to check first.**

- Dilute the samples above the ULOQ and re-assay them
- For absorbance data, use the additive-plus-proportional noise model

**What I-SPI shows.** The samples-above-standard finding, described as an assay ceiling for ELISA. No weak-standard verdict follows from it

**What to do.**

- Dilute the samples above the ULOQ and re-assay them
- For absorbance data, use the additive-plus-proportional noise model (**convention**); for the logarithm of MFI in bead arrays, constant noise gave more eligible curves in the comparison of Section 8.7

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Share of samples above the top standard that raises the finding. Value: 0.1. Source: FD_WEAK_THRESH$ELISA$above_info.
- Plate maximum below this multiple of the top standard (not yet tested in the code: ELISA headroom is set to infinity); Convention (the ceiling test is now applied). Value: 3. Source: guide Section 5, pattern P3. Status: accepted by owner.
- Top standard at least this multiple of the blank (below it the card is P4). Value: 5. Source: FD_WEAK_THRESH$ELISA$weak.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks to separate mechanisms and no source tests the cause of the ceiling; I-SPI reports the pattern only.

**When I-SPI reports this pattern as not assessed.** Platform is not ELISA (absorbance), or the plate has no samples.

**References.**

- (none)

### P4. Weak standard

Pattern P4, upper end of the curve.

**In brief.** The standard levels off low, where many samples exceed it, while the plate reads far higher. The standard is at fault, and no change of curve model can repair it. Use a better standard, dilute the samples, and treat values above the standard as censored.

**What it looks like.**

- The top-to-blank ratio is below 10 (bead array) or below 5 (ELISA), and the weak-standard finding is raised
- The plate reads 10 or more times higher than the top of the standard
- Many samples lie above the standard, often for one feature (for example IgG2, IgG3 or IgG4) or for antigens for which the reference serum carries no assigned units, while other antigens on the same plate behave normally

**Why it happens** (the likely causes, each with its evidence label):

- Composition of the standard: **shown** for IgG1 and **hypothesis** for IgG3. In I-SPI data the IgG1 standard was weak for some antigens only when the WHO pertussis antiserum was used, which carries no units for those antigens, and was sound with the in-house standard (Section 8.5). For IgG3 no comparison with another standard has been made (Section 9), so that the explanation is a hypothesis there. The comparison of standards is to be extended to the other subclasses, including IgG2. The subclass profile belongs to the person and not to the antigen, so that a pool can be low in IgG3 against every antigen while some samples are rich in it: in one published figure a pooled control gave about 50 to 80 MFI in IgG2, IgG3 and IgG4 on one bead, while one subject reached about 10,000 MFI in IgG3 (Brown et al. 2012, Figure 1C; values read from the figure) (Evidence label: Shown, Hypothesis)
- Competition between subclasses: **hypothesis**. Abundant IgG1 might occupy most antigen sites and cap a minor subclass at its share of the serum. Brown et al. (2012) report that antibodies to the same site compete, but state the supporting data as not shown, and no source has tested competition between subclasses (Evidence label: Hypothesis)
- A detection reagent that reads the standard and the samples differently: **supported**. Howie et al. (2017) tested subclass reagents on recombinant antibodies of known type, read on red blood cells: both monoclonal anti-IgG3 reagents missed one IgG3 variant, and polyclonal anti-IgG3 reagents also detected two IgG1 variants at about 10% to 18% of the signal given by the correct target (stain index). Diluting the reagent did not remove the cross-reaction. A blind spot of a monoclonal reagent would make samples read lower, so it cannot by itself explain samples above a standard; a cross-reaction of a polyclonal reagent could raise the apparent IgG3 of samples rich in IgG1 (**hypothesis**) (Evidence label: Supported, Hypothesis)
- Antibody that binds to the bead itself and adds signal in some samples: **shown** for the assay studied. In a bead assay for antibodies to pneumococcal polysaccharides, 33 sera that gave very high false-positive results (about 15 of every 1,000 sera tested) read between 905 and 18,674 MFI on beads that carried no antigen, against 38 MFI for a control serum, and a change of the bead buffer removed on average 99.7% of that signal (Pickering et al. 2010; one lot of one bead type, one laboratory and a small panel of sera) (Evidence label: Shown)
- Antibody directed at something other than the target antigen, which inflates the reading of a serum: **shown** for the assay studied. In a bead assay for antibodies to pneumococcal polysaccharides, adding 2.5 µg/mL of a commercial mixture of competing antigens (CWPS-Multi) to the diluent of the standard serum lowered the highest signal of its seven-step dilution series from about 26,000 to about 13,500 MFI for serotype 4 and from about 32,000 to about 26,000 MFI for serotype 19F, and the levels below it fell by about half or more (McAlister 2023, Figure 3.12; values read from the figure). The thesis attributes the signal that was removed to cross-reacting antibodies against a contaminating cell wall polysaccharide and against other structures shared by polysaccharides of different serotypes, and it calls them non-specific in the legend of the figure; it does not say that they bind to the bead itself (Evidence label: Shown)
- That non-specific signal of either kind puts samples above the standard on the plates of this guide: **hypothesis**. Such signal adds to the reading of a sample, whereas a standard that carries less of it, for example a serum from which it has been removed, would level off lower. Neither paper compares samples with a standard in this way, and no analysis of I-SPI data has looked for it (Evidence label: Hypothesis)
- A difference of population: **supported**. Plikaytis et al. (1994) state that antibodies of the standard may bind differently from those of the samples, as commonly occurs when values for infants are read from curves built on diluted adult sera (an ELISA for antibodies to bacterial polysaccharides). That recently vaccinated or infected people differ from a pooled adult reference in subclass mix and affinity is reasoning of the I-SPI team (**hypothesis**) (Evidence label: Supported, Hypothesis)

**How to tell the causes apart.**

- A pool of high-responding study samples that reaches the signal of the samples points to composition
- A standard-to-sample gap that changes between a monoclonal and a polyclonal reagent points to the reagent
- The same antigen weak with one standard source and sound with another points to the standard (Section 8.5)
- Spiking IgG1 into the standard, if it lowers the IgG3 plateau, would point to competition (not yet tested)
- The same samples read on a bead that carries no antigen: a high signal there points to binding to the bead itself. Pickering et al. (2010) found it in this way, with uncoupled beads of two types read in the same run (**shown** for that assay as a way of finding the effect; **hypothesis** that it will separate this mechanism on the plates of this guide)
- A change of the bead buffer, or of the additives of the diluent, that lowers the signal of the samples points to binding to the bead. In the same study a change of bead buffer removed 99.7% of the signal on one bead type, 0.05% Tween 20 in the diluent raised it by about 40% (with the usual blocking buffer), and a reagent sold to remove heterophile antibodies lowered it by about 25%; pre-absorption of the serum in tubes made to remove heterophile antibodies had no effect (**shown** for that assay; **hypothesis** for these plates)
- A fall of the signal of a serum when competing antigens are added to its diluent points to antibody that is not specific for the target (McAlister 2023, as described above; **shown** for that assay and **hypothesis** for these plates). A non-parallelism that disappears with greater dilution points the same way (Tu and Bennett 2017; pattern P8)

**What to check first.**

- A pool of high-responding study samples that reaches the signal of the samples points to composition
- A standard-to-sample gap that changes between a monoclonal and a polyclonal reagent points to the reagent

**What I-SPI shows.** The weak-standard finding in the fit diagnostics (an error when half or more of the plates of a fit unit are very weak, a warning when half or more are weak) and the samples-above-standard finding, with a panel for each feature, antigen and standard source

**What to do.**

- Changing the curve model or the fit settings cannot fix a weak standard. A value beyond the signal of the standard assumes that the samples behave like the standard, which is exactly what has failed
- Use a standard richer in what is measured: a pool of high-responding study samples, or standards matched in subclass (Tu and Bennett 2017; McAlister et al. 2021)
- Run the samples at a higher dilution so that they fall inside the signal range of the standard
- For this feature and antigen, analyse the signal (MFI or OD) or relative values, and treat values above the standard as censored
- Values inside the range are in arbitrary units relative to the standard, and are not comparable across features or antigens
- Record which subclass reagents were used (monoclonal or polyclonal, and the catalogue number)
- If a bead without antigen reads high for the same samples, treat the samples that read above the standard as not interpretable for that antigen until the blocking or the diluent has been changed and the samples have been run again (**hypothesis**; Pickering et al. 2010 removed the effect by a change of bead buffer in one assay)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Top standard below this multiple of the blank on bead arrays: very weak. Value: 5. Source: FD_WEAK_THRESH$bead_array$very_weak.
- Top standard below this multiple of the blank on bead arrays: weak. Value: 10. Source: FD_WEAK_THRESH$bead_array$weak.
- Top standard below this multiple of the blank on ELISA: very weak. Value: 3. Source: FD_WEAK_THRESH$ELISA$very_weak.
- Top standard below this multiple of the blank on ELISA: weak. Value: 5. Source: FD_WEAK_THRESH$ELISA$weak.
- Share of samples above the top standard (with the plate reading far higher). Value: 0.1. Source: FD_WEAK_THRESH$bead_array$above_info.
- Plate maximum at least this multiple of the top standard: the standard is below the samples. Value: 10. Source: FD_WEAK_THRESH$bead_array$headroom.
- Share of the plates of a fit unit that makes the finding an error (very weak) or a warning (weak). Value: 0.5. Source: FD_THRESH$weak_unit_share.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks that separate the mechanisms (a pool of high-responding samples, another reagent, another standard source, spiking, beads without antigen) need the bench or data I-SPI does not hold; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** Platform is flow or ECL (measured, not judged), or no standard strength could be measured for the plate.

**References.**

- Brown et al. 2012
- Howie et al. 2017
- Pickering et al. 2010
- McAlister 2023
- Plikaytis et al. 1994
- Tu and Bennett 2017
- McAlister et al. 2021
- I-SPI help: Weak standard
- I-SPI help: Weak standard (results note)

### P5. Shallow hook (one or two levels)

Pattern P5, upper end of the curve.

**In brief.** The one or two most concentrated standards read below a more dilute level. Let the I-SPI rule mask them; do not use the prozone correction.

**What it looks like.**

- The most concentrated one or two standards read more than one noise standard deviation below a more dilute level. Unless handled, the top of the fitted curve is pulled down, the ULOQ is lowered and high samples read low. In the database 38% of bead-array curves and 9% of ELISA curves have a hook (Section 8.1).

**Why it happens** (the likely causes, each with its evidence label):

- Matrix at high serum concentration: **supported**. The top standard carries much more serum than a sample diluted for the study (for example 1:10 against 1:200). Tu and Bennett (2017) list the high-dose hook among the interferences caused by matrix components, without any treatment of it; that the serum concentration is the cause here is reasoning of the I-SPI team (Evidence label: Supported)
- Competition or displacement on the bead: **hypothesis**. It would fit the minor subclasses, but hooks are as common for the two features labelled IgG and Total_IgG (59% to 72% of curves) as for the three minor subclasses (56% to 67%), and less common for the main subclass (33%; Section 8.6), so that it cannot be the whole explanation (Evidence label: Hypothesis)
- Crowding on the bead, where dense bound antibody hinders the detection reagent: **hypothesis** (Evidence label: Hypothesis)
- Antigen excess in solution: **supported** as a principle, in another assay. Egner et al. (2016) show in a laboratory assay of total IgG4, in which antibody and antigen react in solution, that one signal can be produced by a sample in antibody excess and by a sample in antigen excess, so that one reading is falsely low (7 to 83 times too low in their series). The antigen is fixed on the bead in a bead array, so that this is not the mechanism of a bead assay (Evidence label: Supported)

**How to tell the causes apart.**

- A hook that disappears when the standard series starts at a higher dilution points to matrix or competition
- A hook that depends on the coating density points to crowding

**What to check first.**

- A hook that disappears when the standard series starts at a higher dilution points to matrix or competition
- A hook that depends on the coating density points to crowding

**What I-SPI shows.** With hook handling at "mask", levels masked by the rule are drawn as orange open downward triangles, apart from manual masks, and the fit diagnostics list them; the caption of the curve gives the number of levels masked and the size of the drop

**What to do.**

- Let I-SPI mask the clearly affected levels with the hook rule (a threshold of one noise standard deviation, no cap on the number of levels, and guards that always keep the peak and at least the larger of five levels and one more than the number of parameters). Section 8.7 shows that this beat the other ways at every hook depth
- Avoid the prozone correction. It replaces the responses beyond the peak with artificial values that keep rising, which pushes the upper asymptote to its bound, distorts the slope on data on the natural scale, and on the 1,470 curves of project 17 without a hook gave 939 eligible curves against 979 without it (Section 8.7; **shown**)
- Avoid blanket masking of the top one or two levels on every curve: it removes good points, lowers the ULOD and moves samples to "saturated" (McAlister 2023 masked plateaued top points routinely, which concerned a plateau and not a hook)
- A rule from another field qualifies this advice. For the calibrators of pharmacokinetic ligand-binding assays, Azadeh et al. (2018) state that no two consecutive calibrators may be masked (two or more consecutive anchor points may be), that at most 25% of the duplicate calibrators may be masked, and that at least six valid points must remain. This is a **convention** of that field, written for validated pharmacokinetic assays, and it has not been tested on bead arrays here. The rule of I-SPI does not follow it: it masks consecutive top levels when the hook is two or more levels deep, because masking fewer levels than are affected left hooked points in the fit (Section 8.7). The thresholds of this guide are unchanged
- Check the samples that lie near the peak signal (pattern P7)
- For future runs, start the standard series at a higher dilution

**Evidence labels of this card.**

- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Noise standard deviations a top level must lie below a more dilute level. Value: 1. Source: setting hook_mask_sd.
- Top included level this far below the peak on the log10 scale (used when the worker's own record is absent). Value: 0.05. Source: FD_THRESH$hook_drop_log10.
- One or two top levels affected (three or more is P6). Value: 2. Source: guide Section 5, pattern P5. Status: accepted by owner (guide value).
- Levels always kept by the masking rule (guard). Value: max(5, number of parameters + 1). Source: guide Section 5, pattern P5.
- Hook depth from which the card is P6. Value: 3. Source: guide Section 5, pattern P6. Status: accepted by owner (guide value).

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks that separate the mechanisms (a higher starting dilution, the coating density) need the bench; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** Hook handling is none and the curves carry no worker record of the hook (only the drop of the standards themselves is available).

**References.**

- Tu and Bennett 2017
- Egner et al. 2016
- McAlister 2023
- Azadeh et al. 2018
- I-SPI help: Hook effect
- I-SPI help: Automatic masking

### P6. Deep hook, or no plateau after masking

Pattern P6, upper end of the curve.

**In brief.** Three or more top levels are affected, or masking leaves a curve that is still rising. The upper range is unresolved; change the standard series and report the samples above the highest included standard as censored.

**What it looks like.**

- Three or more top levels are clearly affected; or, after masking, the remaining standards are still climbing. The upper asymptote lies at its bound, and the ULOQ is missing or very low. In project 17, for one subclass experiment, the asymptote was at its bound for 146 of 330 curves after masking by rule (64 under the earlier practice).

**Why it happens** (the likely causes, each with its evidence label):

- The same as for P5, but the dilution series never captured the plateau before the hook began, so that masking leaves too little of the curve: **shown** as a pattern (Section 8.7); the cause of the hook is as uncertain as for P5 (Evidence label: Shown)

**What to check first.**

- Treat the upper part of the curve as unresolved
- Report samples above the highest included standard as censored

**What I-SPI shows.** The curve is flagged as "hook unresolved" when the guards or the cap stopped the rule, and the finding appears in the fit diagnostics. Some hooked points remain in the fit

**What to do.**

- Treat the upper part of the curve as unresolved: do not trust the upper asymptote, the ULOQ or estimates close to them
- Report samples above the highest included standard as censored
- At the bench, redesign the series so that a plateau is captured below the hook, for example by starting at a higher dilution and adding levels between the peak and the next dilution (**hypothesis**; no source tests this; McAlister 2023 extended a series by further dilution steps and masked the plateau at the top when its top points levelled off, which concerned a plateau and not a hook)
- Until a curve model that uses every standard is available (Appendix A), masking together with censoring is the safe course

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Three or more top levels affected. Value: 3. Source: guide Section 5, pattern P6.
- Masking cap (0 = no cap); a stopped rule makes the hook unresolved. Value: 0. Source: setting hook_mask_max_levels.
- Upper asymptote still at its bound on a hooked curve. Value: d at bound after masking. Source: code .fd_unit, gate at_bound.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks to separate mechanisms, and the cause is as uncertain as for P5; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** Hook handling is none, or the curve has no hook record.

**References.**

- McAlister 2023
- I-SPI help: Hook effect
- I-SPI help: Hook unresolved

### P7. Sample past the peak (hook on the sample side)

Pattern P7, upper end of the curve.

**In brief.** A sample whose true concentration lies past the peak of the curve can read too low without any flag. Re-run it at a second, higher dilution.

**What it looks like.**

- Usually nothing at a single dilution: the sample reads within the range. Warning signs are sample signals close to the peak signal of the standard, known high responders that read moderate, and results that disagree with other antigens, features or time points.

**Why it happens** (the likely causes, each with its evidence label):

- A sample past the peak is read from the rising part of a curve that is monotone, and so reads too low: **shown** for hooked standards read back as if they were samples (none was within 0.15 of its known concentration on the logarithmic scale, and 59% to 64% were too low; Section 8.7), and **supported** for samples by Egner et al. (2016), who found falsely low results in a fluid-phase assay that were recovered by a further dilution. For bead-array samples it is **hypothesis**: no test on samples of known concentration has been made (Evidence label: Shown, Supported, Hypothesis)

**How to tell the causes apart.**

- Re-run the sample at a second, higher dilution. After correction for dilution the two results should agree
- A higher value at the higher dilution may indicate a sample past the peak, but it is also common for other reasons: in real data a more dilute reading that is higher than the more concentrated one is common even when both readings are in range, and is most probably non-parallelism (the paragraph below this card). The reading points to a hook only if the less dilute reading lies in the hook zone of its curve

**What to check first.**

- Re-run the sample at a second, higher dilution
- Use the result from the dilution that falls on the rising part of the curve

**What I-SPI shows.** Nothing for single dilutions; masking the standards does not protect these samples. A flag for samples in the hook zone is under evaluation and not available (Appendix A)

**What to do.**

- Use the result from the dilution that falls on the rising part of the curve
- For studies with many high responders, plan two dilutions of the samples from the start. In a bead assay for antibodies to malaria antigens, Vidal et al. (2018) found that individual responses of IgM, IgG1 and IgG3 were "of very different magnitudes", and so used at least two dilutions of each sample to increase the chance that one falls on the linear part of the standard curve; they kept one dilution for IgG2 and IgG4, whose responses were weak. They warn that serial dilutions must be tested to avoid out-of-range signals "or other difficulties like the prozone or hook effect", but show no data on a hook (**supported**: the authors' recommendation for that assay)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.

**Conventions** (the thresholds the detector of this card uses):

- The detector of this card uses no thresholds.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. Needs a second, higher dilution of the same sample, which single-dilution data do not hold; I-SPI cannot report this pattern for them.

**When I-SPI reports this pattern as not assessed.** Always for samples read at one dilution: no sample-side hook flag exists (guide Appendix A: under evaluation).

**References.**

- Egner et al. 2016
- Vidal et al. 2018

### P8. Samples that do not behave like the standard

Pattern P8, upper end of the curve.

**In brief.** The dilution curves of the samples differ in shape from the curve of the standard. Check parallelism, consider a standard closer to the samples, and report the values as relative.

**What it looks like.**

- A sample run at two dilutions gives different values after correction for dilution. The curves of the samples level off at a different height, or with a different slope, from the curve of the standard. If all the samples behave alike but differ from the standard, the quality of the reference material is in doubt (Tu and Bennett 2017).

**Why it happens** (the likely causes, each with its evidence label):

- Differences in the binding characteristics of the antibodies (differences of avidity are the usual reading), which change the shape of the curve: **supported** (Plikaytis et al. 1994, who speak of the antibody-binding characteristics of standard and sample, with ELISA for polysaccharide antibodies; Tu and Bennett 2017, who name a difference between the immunoaffinity of the calibrator and that of the analyte in the samples, in assays for protein biomarkers) (Evidence label: Supported)
- Biological differences between the standard and the samples, for example infant samples read against adult reference sera: **supported** (Plikaytis et al. 1994) (Evidence label: Supported)
- Differences of matrix between the standard and the samples: **supported** (Tu and Bennett 2017) (Evidence label: Supported)

**How to tell the causes apart.**

- A parallelism check: several dilutions of representative samples compared with the standard
- If a lack of parallelism disappears at greater dilution, non-specific binding is likely; if it persists, a specific interference is likely (Tu and Bennett 2017)
- A slope-only test of parallelism does not detect a standard whose upper asymptote differs from that of the samples (Plikaytis et al. 1994, Figure 3)

**What to check first.**

- A parallelism check: several dilutions of representative samples compared with the standard
- If a lack of parallelism disappears at greater dilution, non-specific binding is likely

**What I-SPI shows.** Nothing automatic for single dilutions. The weak-standard check is a surrogate for one form of mismatch only

**What to do.**

- Run a parallelism check, with several dilutions of representative samples
- Consider a standard closer to the study population, and report the affected concentrations as relative
- A check on one plate can say that the standard may not behave like the samples; it cannot declare the standard non-commutable, which needs a formal study that compares measurement procedures (Miller et al. 2018)

**Evidence labels of this card.**

- **Supported**: a source describes the mechanism in a related setting.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- More dilute reading above the more concentrated reading by more than this on the log10 scale (a factor of about 1.4), both readings quantified. Value: 0.15. Source: guide Section 5, evidence paragraph after pattern P7. Status: accepted by owner.
- A fit unit is flagged when this share of its pairs (or more) exceed the gap; Convention. Value: 0.25. Source: convention. Status: accepted by owner.
- ... and it holds at least this many pairs; Convention. Value: 10. Source: convention. Status: accepted by owner.
- More dilute reading within this many log10 of the LLOQ: L9; otherwise P8; Convention. Value: 0.5. Source: convention. Status: accepted by owner.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks (several dilutions of representative samples, behaviour at greater dilution) need the bench; I-SPI can show a disagreement between two dilutions only where a study ran them.

**When I-SPI reports this pattern as not assessed.** No sample of the fit unit was read at two dilutions (single dilutions: nothing automatic).

**References.**

- Tu and Bennett 2017
- Plikaytis et al. 1994
- Miller et al. 2018

### P9. A single aberrant top well

Pattern P9, upper end of the curve.

**In brief.** One replicate of a top standard lies far from its partner on one plate. Review the plate and, if the well is masked, record the reason.

**What it looks like.**

- One replicate of a top standard level lies far from its partner, on one plate, with no consistent drop across plates.

**Why it happens** (the likely causes, each with its evidence label):

- A pipetting error, a low bead count, a bubble or another problem of the single well: **hypothesis** at the top of the curve. The evidence on such events at the dilute end is set out in pattern L3 of the lower-curve guide (Evidence label: Hypothesis)

**What to check first.**

- Mask that single well manually after reviewing the plate, and record the reason
- Do not use manual masks to remove a whole hooked level that the rule already handles

**What I-SPI shows.** Nothing: the hook rule does not look for single bad duplicates

**What to do.**

- Mask that single well manually after reviewing the plate, and record the reason
- In studies with duplicate wells, manual masks of such wells gave more quantified samples than the rule did (Section 8.7)
- Do not use manual masks to remove a whole hooked level that the rule already handles
- A fit that gives outlying wells less weight is an alternative to masking one well; it has not been tested at the top of the curve (Step 6; **hypothesis**)
- A caution from another field, which is a **convention** and has not been tested on bead arrays here: for the calibrators of pharmacokinetic ligand-binding assays that are run in duplicate, Azadeh et al. (2018) accept a calibrator on its two passing wells when the curve is fitted to the mean of the replicates, and state that it is not recommended to exclude one well and use the result from the remaining well alone. They also state that no two consecutive calibrators may be masked, and that a calibration curve may be edited only for an assignable cause (such as a documented spiking or pipetting error) or by criteria fixed in advance, which agrees with recording the reason. In I-SPI, masking one of two wells leaves its partner alone for that level. In the studies with separate duplicates of the ELISA project (Section 8.7), manual masks of single wells gave more quantified samples than the rule, but masking both wells of a level was not compared. The advice of this guide is therefore to review the plate, decide, and record the reason; the thresholds are unchanged

**Evidence labels of this card.**

- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- A top duplicate pair differing by more than this many pair-noise SDs is aberrant; Convention. Value: 4. Source: convention. Status: accepted by owner.
- Floor of the pair-noise SD (log10), as the low-end rule (low_end_min_sd); Convention. Value: 0.03. Source: convention. Status: accepted by owner.
- Resulting cut-off at the floor, 4 x sqrt(2) x 0.03 (exactly 0.1697); Convention. Value: 0.17. Source: convention. Status: accepted by owner.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks to separate mechanisms; a single-well event leaves no trace beyond the discordance itself.

**When I-SPI reports this pattern as not assessed.** The standards are single wells (no duplicates), so there is no partner to compare.

**References.**

- Azadeh et al. 2018

## Lower end of the curve: the cards

### L1. Clean floor

Pattern L1, lower end of the curve.

**In brief.** A normal floor. The limit is a property of the assay; report it and correct nothing.

**What it looks like.**

- The most dilute standards lie within about 20% of the blank signal and agree across plates. The fitted floor lies at the blank. The LLOQ lies where the precision profile crosses the chosen threshold.

**Why it happens** (the likely causes, each with its evidence label):

- The floor is reached, and the noise of the assay there is small (**shown**; in projects 17 and 50, the lowest standard gives 1.02 times the blank signal, with a middle half from 0.94 to 1.06) (Evidence label: Shown)
- The LLOQ is a limit on precision and not a limit on the floor: precision falls as the curve flattens (**shown**; Belanger et al. 1996; O'Connell et al. 1993; Giltinan and Davidian 1994) (Evidence label: Shown)
- The variability of the signal is greatest at high dilutions, where the signal is low: **shown** in 45 runs over three years, without an effect on the concentrations assigned to the standards and controls (McAlister et al. 2021); low-intensity measurements also varied more in the multiplexed subclass assay of Brown et al. (2012) (Evidence label: Shown)

**What to check first.**

- Report the limit of detection, the LLOQ and the reliable detection limit together with the data
- Give a sample that lies between the limit of detection and the LLOQ an interval and a probability, and not a constant

**What I-SPI shows.** The floor at the blank; limits of detection and quantification defined; no flags for isolated wells; samples assigned to the low-end classes according to their position

**What to do.**

- Report the limit of detection, the LLOQ and the reliable detection limit together with the data
- Give a sample that lies between the limit of detection and the LLOQ an interval and a probability, and not a constant (Section 7)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Lowest standards within about 20% of the blank signal. Value: 1.2. Source: guide Section 5, pattern L1.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks to separate mechanisms; a clean floor has no competing mechanisms to separate.

**When I-SPI reports this pattern as not assessed.** Any of L2 to L10 could not itself be assessed: then the floor is 'no fault found', not 'clean'.

**References.**

- Belanger et al. 1996
- O'Connell et al. 1993
- Giltinan and Davidian 1994
- McAlister et al. 2021
- Brown et al. 2012

### L2. Isolated spike

Pattern L2, lower end of the curve.

**In brief.** One well is far too high at the dilute end, most probably through carry-over of beads (bead arrays only) or a pipetting slip. Flag it; mask it by rule only if the study uses masking; put duplicates at the dilute levels next time.

**What it looks like.**

- One well, at one of the three most dilute levels, gives far more signal than the same dilution gives on the other plates (a median of 1.56 times, and a 95th percentile of 6 times, in projects 17 and 50). Its neighbours agree with one another. The curve bends toward the well.

**Why it happens** (the likely causes, each with its evidence label):

- Carry-over of beads from a well of high signal, which applies to bead arrays only (a consensus guide to the validation of ELISA calls carry-over not applicable to an ELISA: Andreasson et al. 2015; **supported**): **shown** for bead counts in empty wells, some of which held 24 to 114 beads (Hanley 2007); the effect on the signal is the author's deduction and is therefore **supported** (Evidence label: Supported, Shown)
- A small-volume pipetting error or double inoculation: **shown** in a bench test at 3 microlitres (Hanley 2007), though not within an assay (Evidence label: Shown)
- Bead artefacts and aggregation, or a spike in background: **hypothesis** (Hanley 2008 saw no evidence) (Evidence label: Hypothesis)
- A low bead count is not the usual cause: flagged wells had a median of 67 beads against 80 for the others (**shown**, I-SPI data) (Evidence label: Shown)

**How to tell the causes apart.**

- Check the other plates: a spike is not reproduced there
- Does the odd well follow a well of high signal in the order of reading? That suggests carry-over
- Does the same well read high for other antigens (an event in the well) or only for this one?
- Is it the same dilution level on several plates (a dilution error) or a different level each time?

**What to check first.**

- Check the other plates: a spike is not reproduced there
- Does the odd well follow a well of high signal in the order of reading? That suggests carry-over

**What I-SPI shows.** An open purple diamond on the curve plot (flagged or masked), the size of the deviation when the cursor rests on it, and a "low-end spike" finding in the fit diagnostics when 25% or more of the curves of a fit unit are flagged

**What to do.**

- Keep the setting at "flag" and review the wells; use "mask" for studies in which flagged wells are frequent
- Do not delete a well by hand unless there is an assignable cause
- A fit that gives outlying wells less weight is an alternative to masking (Step 6)
- In the next run, put duplicates at the three most dilute levels and a blank well after the top standard (Section 6)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Robust standard deviations from the other plates that flag a dilute well. Value: 4. Source: setting low_end_sd.
- Floor on the noise standard deviation (log10). Value: 0.03. Source: setting low_end_min_sd.
- Number of most dilute levels examined. Value: 3. Source: setting low_end_levels.
- Plates sharing the dilution series that the cross-plate reference needs. Value: 6. Source: setting low_end_min_plates.
- Share of the fit unit's curves with a flagged well that makes the finding a warning. Value: 0.25. Source: code .fd_unit literal (not in FD_THRESH).

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** Low-end handling is none; fewer than low_end_min_plates plates share the dilution series; fewer than three levels have enough plates.

**References.**

- Andreasson et al. 2015
- Hanley 2007
- Hanley 2008
- I-SPI help: Low-end outlier

### L3. Isolated dip

Pattern L3, lower end of the curve.

**In brief.** One well is far too low at the dilute end, most probably through a missed pipetting step or too few beads. Handle it as for L2.

**What it looks like.**

- One dilute well gives far less signal than the same dilution gives on the other plates (a median of 0.66 times). Of the wells flagged in the database, 45% are dips.

**Why it happens** (the likely causes, each with its evidence label):

- Omission of a pipetting step, or incomplete addition of a reagent: **supported** (Matson et al. 2024 describe events along a row or a column, in a synthetic demonstration only) (Evidence label: Supported)
- A low bead count: **supported** (Hanley 2008 shows that counts vary widely and that some fall below the target; Maecker and Rosenberg-Hasson 2017 regard counts below 20 as unreliable, which is a rule of practice) (Evidence label: Supported)
- Loss or aggregation of beads: **hypothesis** (Evidence label: Hypothesis)

**How to tell the causes apart.**

- Examine the bead count for that region and well: if one region is low while the others in the same well are normal, the count is implicated
- A pattern across several antigens in the same well, or along a row or column, points to a handling event

**What to check first.**

- Examine the bead count for that region and well
- A pattern across several antigens in the same well, or along a row or column, points to a handling event

**What I-SPI shows.** The well is flagged only if the setting allows both directions (the default). The stricter check within each curve is poor at finding dips

**What to do.**

- As for L2. A dip lowers the floor, and with it the limit of detection, so it matters as much as a spike

**Evidence labels of this card.**

- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Robust standard deviations from the other plates that flag a dilute well. Value: 4. Source: setting low_end_sd.
- Directions checked (a dip is found only when both are checked; the default). Value: both. Source: setting low_end_sides.
- Plates sharing the dilution series that the cross-plate reference needs. Value: 6. Source: setting low_end_min_plates.
- Share of the fit unit's curves with a flagged well that makes the finding a warning. Value: 0.25. Source: code .fd_unit literal (not in FD_THRESH).

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** Low-end handling is none, low_end_sides is high only, or too few plates share the dilution series.

**References.**

- Matson et al. 2024
- Hanley 2008
- Maecker and Rosenberg-Hasson 2017
- I-SPI help: Low-end outlier

### L4. Noisy low plateau

Pattern L4, lower end of the curve.

**In brief.** Several dilute wells scatter and the floor moves between plates. Check the number of beads and the blank wells, and treat the floor as unresolved.

**What it looks like.**

- Several dilute wells scatter, the lowest standards disagree, and the fitted floor moves from plate to plate. Examples in projects 17 and 50 are one antigen of project 50 and one functional-readout experiment of project 17.

**Why it happens** (the likely causes, each with its evidence label):

- A background subtracted by the instrument at the level of single beads, together with a low bead count: the effect is **shown** in one model system (Jacobson et al. 2006: subtraction produced many zero values and a higher variance at low signal, and precision improved as more beads were read); the explanation, random counting noise in the subtracted background, is the authors' reasoning and was not tested, and is therefore **supported** (Evidence label: Shown, Supported)
- A noisy or contaminated blank that pulls the floor: **shown** in simulation (Sanz et al. 2017); the blank signal differed between operators (Ubillos et al. 2018, **shown** for the operator only; the same study did not show an effect of coupling, temperature or washing on the blank level) (Evidence label: Shown)
- An antibody class (assay) with a higher background: **shown** descriptively (Vidal et al. 2018: blank wells read about 60 to 150 MFI for the IgG subclasses and IgM, and up to about 275 MFI for antigen-specific IgE; the class is confounded with the set of reagents) (Evidence label: Shown)
- A reagent lot that raises background: **stated, not shown** (Vidal et al. 2018 report that secondary-antibody batches varied in activity, so that each new lot was titrated and tested for background; no data on lots are given) (Evidence label: Stated, not shown)
- Non-specific binding of antibody to the beads, which raises low readings: **shown** in serological assays (Pickering et al. 2010, on uncoupled beads, where a change to a different bead buffer, a commercial stabiliser without bovine serum albumin, removed 99.7% of it on average in one bead type; this is the effect of the buffer product as a whole, and it was not shown to be due to the absence of albumin; van Gageldonk et al. 2011, where sera without detectable antibody read about 0.004 to 0.02 IU/mL on toxin-coupled beads and about 0.001 to 0.008 IU/mL on toxoid-coupled beads, read from plots); that the antibody binds to the bead itself is the authors' interpretation (Evidence label: Shown)

**How to tell the causes apart.**

- The bead count for each region and well: scatter that shrinks when more beads are read is count noise
- Replicate blank wells, and whether the blank agrees across plates
- A bead that carries no antigen, in the same well, that also reads high

**What to check first.**

- The bead count for each region and well: scatter that shrinks when more beads are read is count noise
- Replicate blank wells, and whether the blank agrees across plates

**What I-SPI shows.** A wide spread of the floor across plates; a floor that is not at the blank; often a share of flagged curves above 10% (for example, 38.5% of the assessable curves of one functional-readout experiment of project 17, at four times the typical scatter)

**What to do.**

- Treat the floor as unresolved and read the limits with care
- The Bayesian procedure combines information across plates and is more stable here
- In the next run, use duplicates, read more beads and use a consistent blank

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.
- **Stated, not shown**

**Conventions** (the thresholds the detector of this card uses):

- Median blank standard deviation as a share of the lowest raw standard. Value: 0.25. Source: FD_THRESH$blank_sd_frac.
- Share of assessable curves with a flagged dilute well; the guide says 'often above 10%' (descriptive, not a rule). Value: 0.1. Source: guide Section 5, pattern L4.
- Example in the guide: four times the typical scatter (descriptive, not a rule). Value: 4. Source: guide Section 5, pattern L4.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks (bead count per region and well, replicate blanks, beads without antigen) need the bench or data I-SPI does not hold; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** No blank wells, or the low-end check could not be assessed (too few plates).

**References.**

- Jacobson et al. 2006
- Sanz et al. 2017
- Ubillos et al. 2018
- Vidal et al. 2018
- Pickering et al. 2010
- van Gageldonk et al. 2011

### L5. The standard series stops above the blank

Pattern L5, lower end of the curve.

**In brief.** The standard series stops above background. Extend the series, and read the share of samples below the limit of detection as "not reached".

**What it looks like.**

- The lowest standard gives more than 1.2 times the blank signal (39% of bead-array curves; 11% give more than 5 times). Many samples read below the limit of detection.

**Why it happens** (the likely causes, each with its evidence label):

- The standard series ends before background is reached: **shown** as a pattern (Section 8), but not separated from a real floor (Evidence label: Shown)
- A background specific to a reagent that is higher than the blank: **not shown** (the blank wells of Vidal et al. 2018 went through every detection step and so already include the reagents; the authors chose reagents for a background below 300 MFI and discarded some for a higher background, without a comparison against the blank) (Evidence label: Not shown)

**How to tell the causes apart.**

- Do the lowest samples on the plate give the same signal as the lowest standard, or less?
- Does the next lower dilution of the standard, if it is run, continue to fall?

**What to check first.**

- Do the lowest samples on the plate give the same signal as the lowest standard, or less?
- Does the next lower dilution of the standard, if it is run, continue to fall?

**What I-SPI shows.** The frequentist floor at its bound in 31% (2 to 5 times the blank) to 41% (over 5 times) of fits; and 33% (Bayesian) to 54% (frequentist) of samples below the limit of detection when the series stops above 5 times the blank

**What to do.**

- Extend the dilution series by two or three levels
- Until then, read the share below the limit of detection as "not reached" and not as "absent"
- Treat the lower asymptote as unresolved

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.
- **Not shown**

**Conventions** (the thresholds the detector of this card uses):

- Lowest standard above this multiple of the blank. Value: 1.2. Source: guide Section 5, pattern L5. Status: accepted by owner (guide value).
- Lowest standard above this multiple of the blank (the stronger case). Value: 5. Source: guide Section 5, pattern L5. Status: accepted by owner (guide value); detected above this, indicated between the two (implementation choice).
- Frequentist floor at its bound (31% to 41% of fits in the guide). Value: lower asymptote at its bound. Source: guide Section 5, pattern L5. Status: accepted by owner (guide value).

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** No blank wells (the strength ratio then falls back on the lowest standard, which cannot be compared with itself).

**References.**

- Vidal et al. 2018

### L6. Standards or samples read below the blank

Pattern L6, lower end of the curve.

**In brief.** The lowest standards or samples give less signal than the blank. Do not subtract the blank, and check that the diluents match.

**What it looks like.**

- The lowest standard (22% of bead-array curves) or the lowest samples give less signal than the blank. After subtraction of the blank, some values are zero or negative and are lost when logarithms are taken.

**Why it happens** (the likely causes, each with its evidence label):

- Subtraction of the blank: **shown** to remove the lower tail and to discard negative values on a logarithmic scale (Sanz et al. 2017; Breen et al. 2015; for the instrument's own subtraction at the level of single beads, and not for blank wells, Jacobson et al. 2006) (Evidence label: Shown)
- A blank that lies above the lowest standard and above the low samples, because the matrix blocks signal or does not match: **supported** (Breen et al. 2015; the explanation is the authors' belief) (Evidence label: Supported)
- A contaminated blank: **shown** in simulation (Sanz et al. 2017) (Evidence label: Shown)

**How to tell the causes apart.**

- The raw signal of those wells is still positive and close to the blank, and becomes negative only after subtraction
- The same antigen shows a blank above the samples on several plates

**What to check first.**

- The raw signal of those wells is still positive and close to the blank, and becomes negative only after subtraction
- The same antigen shows a blank above the samples on several plates

**What I-SPI shows.** By default the blank is not subtracted, so the values remain positive. Frequentist fits whose standards lie below the blank lose their floor in 44% of cases

**What to do.**

- Keep blank handling at "ignored"
- Check that the blank, the standards and the samples share one diluent
- Do not include the blank in the fit unless it is a verified, clean calibrator (Findlay and Dillard 2007)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Lowest standard or sample below the blank signal (ratio below 1). Value: 1. Source: guide Section 5, pattern L6. Status: accepted by owner (guide value).

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** No blank wells.

**References.**

- Sanz et al. 2017
- Breen et al. 2015
- Jacobson et al. 2006
- Findlay and Dillard 2007

### L7. No blank wells

Pattern L7, lower end of the curve.

**In brief.** There are no blank wells. Record the fact and add at least two blank wells to each plate next time.

**What it looks like.**

- The plate has no blank wells (18% of bead-array curves; 36% of the curves in projects 17 and 50).

**Why it happens** (the likely causes, each with its evidence label):

- Plate layout: a design choice and not a fault of measurement (Evidence label: Convention; assigned by the editor; the guide gives no label)

**What to check first.**

- Record the fact
- Add at least two blank wells to each plate next time

**What I-SPI shows.** The lowest standard stands in for the blank in the low-end checks. The Bayesian fit does not use blank wells in its likelihood

**What to do.**

- Record the fact
- Add at least two blank wells to each plate next time; where they exist, their standard deviation is about 1 MFI unit, so they are inexpensive and informative about the level of the floor
- Do not infer the level of the floor from the blank wells of other plates without checking

**Evidence labels of this card.**

- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- The detector of this card uses no thresholds.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks; the absence of blank wells is a design choice and not a fault to be explained.

**References.**

- I-SPI help: Blank wells

### L8. The whole low end of one plate reads high or low

Pattern L8, lower end of the curve.

**In brief.** The whole low end of one plate reads high or low. This is a plate effect and not a spike; correct it when the plates are placed on a common scale.

**What it looks like.**

- All the dilute levels of one plate lie above or below the same levels on the other plates, by a similar amount, and so do the lowest samples.

**Why it happens** (the likely causes, each with its evidence label):

- Plate-level effects of reagents, timing or temperature: **shown** to be large in bead-array and ELISA data (Entine et al. 2015 report shifts of about 1 unit in the logarithm of the optical density between plates; Hong et al. 2016 report that the plate effect separated four plates and explained 67% of the variance before normalisation) (Evidence label: Shown)
- A plate-wide effect that is larger at low signal: **shown** in one dataset of 24 samples from a proximity extension assay (Smits et al. 2025; a different platform) (Evidence label: Shown)

**How to tell the causes apart.**

- Compare the control series (the same serum on every plate): do the controls shift as well?
- The rule removes the overall level of each plate before wells are compared, so a shift of a whole plate is not flagged

**What to check first.**

- Compare the control series (the same serum on every plate): do the controls shift as well?
- Correct it when the plates are placed on a common scale

**What I-SPI shows.** No flag. The shift appears in the floor and the limits of the plate and in the recovery of the controls

**What to do.**

- This is not a spike, and the plate should not be masked
- Correct it when the plates are placed on a common scale: an offset for each plate, estimated on the logarithmic scale from the controls (Fang et al. 2017; Hong et al. 2016); this assumes that the samples were allocated to plates at random
- Report the plate and the size of the shift

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Robust z of a plate's lower asymptote (shared with the other parameters). Value: 3.5. Source: FD_THRESH$outlier_z.
- Plates needed before an outlier is judged. Value: 5. Source: FD_THRESH$outlier_min_plates.
- Plate offset of the lowest levels beyond this many robust SDs of the plate offsets; Convention. Value: 4. Source: convention. Status: accepted by owner.
- Plates sharing the dilution series needed (as low_end_min_plates); Convention. Value: 6. Source: convention. Status: accepted by owner.
- Most dilute levels examined; Convention. Value: 3. Source: setting low_end_levels. Status: accepted by owner.
- Floor on the robust SD of the plate offsets (log10); Convention. Value: 0.03. Source: convention. Status: accepted by owner.
- At least this many of the levels move in the direction of the offset; Convention. Value: 2. Source: convention. Status: accepted by owner.

**What cannot be told from the stored data.**

Nothing further is stated for this card.

**When I-SPI reports this pattern as not assessed.** Fewer than five plates, or a frequentist fit (the existing finding covers pooled Bayesian fits only).

**References.**

- Entine et al. 2015
- Hong et al. 2016
- Smits et al. 2025
- Fang et al. 2017

### L9. Samples at high dilution do not behave like the standard

Pattern L9, lower end of the curve.

**In brief.** Samples at high dilution do not agree with the standard. Run them at two dilutions and report them as censored.

**What it looks like.**

- The standard behaves well, but a sample at a high dilution reads higher or lower than its reading at a lower dilution would predict, or the same sample gives different concentrations at two dilutions after correction for dilution.

**Why it happens** (the likely causes, each with its evidence label):

- Non-specific binding of antibody to the beads, which raises low readings: **shown** in serological assays (Pickering et al. 2010, on uncoupled beads; van Gageldonk et al. 2011, where it depended on the coupled antigen and was reduced by a change of antigen and of buffer additives); on a control bead the background was higher in serum than in sodium-heparin plasma, **shown** in one cytokine-assay study (Rosenberg-Hasson et al. 2014, eight donors; other anticoagulants were not tested) (Evidence label: Shown)
- Differences of diluent that change the results at low concentration: **shown** (van Gageldonk et al. 2008, where a buffer with Tween-20 and bovine serum albumin improved the low-concentration region, mainly by reducing overestimation, and results at 1/200 and 1/4000 dilution agreed within a coefficient of variation of 20%) (Evidence label: Shown)
- Dilution curves that are not parallel to the standard: **supported** (Plikaytis et al. 1994, whose example with a sample slope below the standard slope gives concentrations that rise steadily toward the lowest signals, the direction seen in the project 17 data below; Tu and Bennett 2017, who treat a nonparallelism that disappears at greater dilution as a sign of non-specific binding; see the upper-end guide) (Evidence label: Supported)
- Disagreement between two dilutions of the same sample, in real data: **shown** for the counts and **hypothesis** for the cause (the description, with the numbers and the caution, follows this card) (Evidence label: Shown, Hypothesis)
- A rise in recovery with dilution appears in an example figure of a guideline on dilution (Clinical and Laboratory Standards Institute 2018, EP34, public preview only: recovery about 111% to 119% at 10% specimen content and 126% to 146% at about 5%, against limits of 85% to 115%); the cause is not given: **supported** (Evidence label: Supported)
- A reagent for one antibody subclass that also recognises another subclass raises readings in samples rich in that subclass: **hypothesis** for bead arrays (Howie et al. 2017 found that a polyclonal anti-IgG3 reagent stained some IgG1 variants at about 10% to 18% of its IgG3 signal (stain index) and that titration did not remove it, in recombinant antibodies on red cells) (Evidence label: Hypothesis)

**How to tell the causes apart.**

- Run the samples at two dilutions: disagreement points to the matrix or to a lack of parallelism; if it disappears at greater dilution, non-specific binding is likely (Tu and Bennett 2017)
- A bead without antigen, in the same well, that also reads high

**What to check first.**

- Run the samples at two dilutions
- A bead without antigen, in the same well, that also reads high

**What I-SPI shows.** Nothing automatic: the classes and intervals treat the sample as if its dilution curve were parallel to the standard. Published acceptance rules ask for a coefficient of variation of 15% or less between replicates of one dilution and 20% or less across at least three dilutions (Plikaytis et al. 1994; **convention**); the same paper advises discarding readings below the lower limit, which is a rule for judging parallelism and not for reporting

**What to do.**

- Report the affected samples as censored
- Use a diluent matched to the samples
- Test the recovery of a known addition at the low end (Section 6)

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Supported**: a source describes the mechanism in a related setting.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- More dilute reading above the more concentrated reading by more than this on the log10 scale (a factor of about 1.4), both readings quantified. Value: 0.15. Source: guide Section 5, evidence paragraph after pattern L9. Status: accepted by owner.
- Coefficient of variation between replicates of one dilution (published acceptance rule). Value: 0.15. Source: guide Section 5, pattern L9 (Plikaytis et al. 1994; convention).
- Coefficient of variation across at least three dilutions (published acceptance rule). Value: 0.2. Source: guide Section 5, pattern L9 (Plikaytis et al. 1994; convention).
- A fit unit is flagged when this share of its pairs (or more) exceed the gap; Convention. Value: 0.25. Source: convention. Status: accepted by owner.
- ... and it holds at least this many pairs; Convention. Value: 10. Source: convention. Status: accepted by owner.
- More dilute reading within this many log10 of the LLOQ: L9; otherwise P8; Convention. Value: 0.5. Source: convention. Status: accepted by owner.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The checks (two dilutions, recovery of a known addition, a bead without antigen) need the bench or data I-SPI does not hold; I-SPI reports the pattern but not the mechanism.

**When I-SPI reports this pattern as not assessed.** No sample of the fit unit was read at two dilutions.

**References.**

- Plikaytis et al. 1994
- Pickering et al. 2010
- van Gageldonk et al. 2011
- Rosenberg-Hasson et al. 2014
- van Gageldonk et al. 2008
- Tu and Bennett 2017
- Clinical and Laboratory Standards Institute 2018
- Howie et al. 2017

### L10. No dose response at the low end, or a weak series

Pattern L10, lower end of the curve.

**In brief.** The series is flat or weak, so the standard is at fault. See the upper-end guide.

**What it looks like.**

- The whole dilution series is flat or very weak: the standard never rises far above the blank. Only 5% of flagged curves have a signal range below 0.5 on the logarithmic scale, and masking does not correct them. An example is one antigen of project 50.

**Why it happens** (the likely causes, each with its evidence label):

- A standard serum that contains little of the analyte, or a mismatched standard: **shown** for IgG1 and **hypothesis** for IgG3 against the pertussis reference serum (upper-end guide; the comparison is to be extended to the other subclasses, including IgG2) (Evidence label: Shown, Hypothesis)
- A pooled control that is strong in one subclass and near the floor in others, while single donors read far higher: **shown** for one bead (Brown et al. 2012, Fig. 1C; values read from the figure) (Evidence label: Shown)
- A difference between a calibrator and the samples that depends on concentration is called noncommutability, and a material used diluted must be judged as diluted (Miller et al. 2018; **convention**); one plate cannot decide it (Evidence label: Convention)

**What to check first.**

- See the upper-end guide (pattern P4)
- Report the plate as signal only, or rebuild the standard

**What I-SPI shows.** The weak-standard finding in the fit diagnostics; no meaningful LLOQ

**What to do.**

- See the upper-end guide (pattern P4). Report the plate as signal only, or rebuild the standard

**Evidence labels of this card.**

- **Shown**: measured in I-SPI data or reported in a source.
- **Hypothesis**: the I-SPI team's reasoning, not yet tested.
- **Convention**: a rule, cut-off or choice made by agreement, not derived from data.

**Conventions** (the thresholds the detector of this card uses):

- Signal range of the series below this on the log10 scale (descriptive: 5% of flagged curves). Value: 0.5. Source: guide Section 5, pattern L10. Status: accepted by owner (guide value).
- Top standard below this multiple of the blank on bead arrays. Value: 5. Source: FD_WEAK_THRESH$bead_array$very_weak.
- Top standard below this multiple of the blank on ELISA. Value: 3. Source: FD_WEAK_THRESH$ELISA$very_weak.

**What cannot be told from the stored data.**

The likely causes of this pattern cannot be told apart from the stored data. The guide has no checks of its own and refers to P4; separating a weak standard from a mismatched one needs another standard source or the bench.

**When I-SPI reports this pattern as not assessed.** Platform is flow or ECL (not judged).

**References.**

- Brown et al. 2012
- Miller et al. 2018
- I-SPI help: Weak standard

**How this document is made.** The text of this document was copied from the stored pattern card library (rule version cards-1.1, made by curveRpatterns). The library in the database is the source; this file is a static copy that is edited by hand.

