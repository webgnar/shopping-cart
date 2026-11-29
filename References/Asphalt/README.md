# Asphalt cracking papers

Papers behind the crack lattice experiment (`shopping-cart/scenes/asphalt/crack_lattice_lab.tscn`). Put the PDFs
in this folder with the file names below.

## Distress definitions (what we draw and how it is measured)
- `fhwa_2014_ltpp_distress_identification_manual.pdf`: Miller & Bellinger, "Distress Identification Manual for the
  Long-Term Pavement Performance Program", 5th revised edition, FHWA-HRT-13-092 (2014). Public domain (US DOT).
  https://www.fhwa.dot.gov/publications/research/infrastructure/pavements/ltpp/13092/13092.pdf
  Asphalt chapter (distresses 1-15, pp. 1-30) and appendix A (wheel paths, fig. 136, p. 91). Crack severity by mean
  width (<= 6 mm, 6-19 mm, > 19 mm), pothole severity by depth (< 25, 25-50, > 50 mm, at least 150 mm across),
  fatigue pieces usually under 0.3 m, blocks 0.1-10 m2, edge cracking within 0.6 m of the edge. Our notes on it:
  `docs/ASPHALT_SCIENCE.md`.

## Binder ageing
- `Long-Term Aging of Asphalt Mixtures for Performance Testing and Prediction Phase I & II Results .pdf`: Kim et al.,
  NCHRP Research Report 871 (2018). The original NCHRP 09-54 work: lab ageing procedure, the first Pavement Aging Model.
- `Long-Term Aging of Asphalt Mixtures for Performance Testing and Prediction Phase III Results .pdf`: Kim et al.,
  NCHRP Research Report 973 (2021). The field-calibrated Pavement Aging Model (Table 9), inputs from the binder's PG
  (eqs. 26-28), and the AMAC model (chapter 6). Notes: docs/ASPHALT_SCIENCE.md, Model 1.
- `glover_2014_tti_0-6009-2_binder_aging.pdf`: Glover et al., "Evaluation of Binder Aging and Its Influence in Aging of
  Hot Mix Asphalt Concrete", TTI report FHWA/TX-14/0-6009-2 (2014), 526 pp. Pavement temperature model, oxidation
  kinetics, diffusion with depth. https://library.ctr.utexas.edu/hostedPDFs/tti/0-6009-2.pdf

## Pavement temperature and colour
- `fhwa_1998_rd-97-103_ltpp_pavement_temperature_models.pdf`: Mohseni, "LTPP Seasonal Asphalt Concrete (AC) Pavement
  Temperature Models", FHWA-RD-97-103 (1998). High and low pavement temperature from air temperature, latitude and
  depth (eqs. 7, 8), from 30 LTPP seasonal monitoring sites.
- `pomerantz_2000_lbnl-43442_pavement_albedo.pdf`: Pomerantz, Pon, Akbari, Chang, "The Effect of Pavements'
  Temperatures on Air Temperatures in Large Cities", LBNL-43442 (2000). Measured albedo of asphalt pavements against
  age (fig. 1): 0.04 fresh, 0.12 +- 0.03 after 5 years; chip seal about 2/3 of the aggregate's albedo.

## Mix design (aggregate gradation and volumetrics)
- `fhwa_1998_rd-98-087_superpave_summary.pdf`: FHWA Research and Development, "Superpave Mixture Design" summary
  chart, FHWA-RD-98-087 (1998), 2 pp. Public domain (US DOT). https://rosap.ntl.bts.gov/view/dot/89514
  Gradation control points by nominal maximum size; for 12.5 mm: 100 % passing 19.0, 90-100 at 12.5, 28-58 at
  2.36, 2-10 at 0.075 mm; restricted zone 39.1 (2.36), 25.6-31.6 (1.18), 19.1-23.1 (0.60), 15.5 (0.30). Minimum VMA
  14 % (12.5 mm); design air voids 4 % (Ndes at 96 % Gmm); VFA 65-78 % (0.3-3 million ESALs). Limits, not a mix:
  a job-mix formula (LTPP test AG04 for a section) gives the actual curve.

- `mndot_1997_97-06_mnroad_hma_mixtures.pdf`: Stroup-Gardiner & Newcomb, "Investigation of Hot Mix Asphalt Mixtures
  at Mn/ROAD", Mn/DOT report 97-06 (1997). https://rosap.ntl.bts.gov/view/dot/14717
  Table 2.1 (p. 10): the job mix formula used for every Mn/ROAD asphalt cell (Crow River partially crushed gravel,
  fines 66 % and coarse 24 %, plus 10 % crushed granite CA-50; bulk specific gravity 2.702 field); cells 15-19 used
  AC-20 (PG 64-22). Table 3.5 (p. 25 of the report): as-built tests per cell and lift; cell 18 wear course (4th
  lift, 38 mm): 100 / 99 / 93 / 84 / 67 / 55 / 43 / 25 / 9 / 4.6 % passing 19 / 16 / 12.5 / 9.0 / 4.75 / 2.0 /
  1.0 / 0.45 / 0.25 / 0.075 mm, 5.8 % asphalt, 3.2 % air voids, VMA 15.3 %, Gmb 2.360, Gmm 2.439; listed as a
  50-blow Marshall mix (as the 2001 MnROAD forensic report, 2001MRRDOC006, also lists it).
- `mndot_1996_mnroad_aggregate_profile.pdf`: "Mn/ROAD Aggregate Profile" (Mn/DOT, 1996), 3 pp.
  https://sll.dot.state.mn.us/research/pdf/1996MRRDOC002.pdf. Measured gradations of the Class 3sp-6sp base
  materials (Table 1); Class 6sp (the build-up's base, Li & Marasteanu): 100 / 97.7 / 69.7 / 46 / 27.8 / 15.1 /
  10.4 / 8.1 / 6.3 / 4.7 % passing 25 / 19 / 9.5 / 4.75 / 2 / 0.85 / 0.425 / 0.25 / 0.15 / 0.075 mm.

## Albedo and macrotexture (surface composition, T2 step 6b)
- `ncat_2019_19-09_quantifying_pavement_albedo.pdf`: NCAT Report 19-09 / National Concrete Pavement Technology
  Center, "Quantifying Pavement Albedo" (Dec 2019). https://rosap.ntl.bts.gov/view/dot/62003. Asphalt albedo against
  surface age and coarse aggregate grayscale (Table 23, figs. 90 and 97); grayscale procedure in the appendix.
- `fhwa_2025_hrt-25-100_macrotexture_model.pdf`: FHWA TechBrief FHWA-HRT-25-100, "Macrotexture Model Development for
  Asphalt Mixtures Aimed at Safety Analysis" (2025). https://rosap.ntl.bts.gov/view/dot/88867. Eq. 1: MPD from mix
  type, Cu, P8, P200 and VFA.
- `vtrc_2023_23-r15_dense_graded_surface_functional.pdf`: Boz, Flintsch et al., "Functional Characteristics of
  Dense-Graded Asphalt Surface Mixtures", VTRC 23-R15 (2023). https://rosap.ntl.bts.gov/view/dot/67231. Measured MPD of
  Virginia dense-graded surfaces (Table 3, 0.39-0.49 mm) and a regression (eq. 3).
- `herold_roberts_2005_spectral_asphalt_road_aging.pdf`: Herold & Roberts, "Spectral characteristics of asphalt road
  aging and deterioration: implications for remote-sensing applications", Applied Optics 44(20), 4327-4334 (2005).
  Field spectra (350-2500 nm) of Santa Barbara roads: ageing and erosion raise reflectance (loss of hydrocarbons,
  more than 10 % in the near IR and SWIR) and bring out the minerals (iron oxide features at 520, 670, 870 nm);
  cracks darken by shadow (up to 7-8 %); ravelling brightens; slurry crack seal stays at about 5 %; patches look
  like fresh pavement; chip seal is much brighter. Spectral change is largest in the first years.
- Not filed (paywalled): "Albedo change mechanism of asphalt concrete surfaces", Transportation Research Record
  2676 (2022) 763-772, doi 10.1177/03611981221082567: lab oxidation leaves albedo at about 0.05; abrasion of the
  surface binder reproduces the field rise.

## Aggregate shape and packing (surface composition, T2 step 6b)
- `xu_2010_3d_aggregate_generation_packing.pdf`: Xu, Yang, Yin, Yang, Ye, "A three-dimensional aggregate generation
  and packing algorithm for modeling asphalt mixture with graded aggregates", Journal of Mechanics 26(2), 165-171
  (2010), doi 10.1017/S1727719100003026. Convex polyhedral stones grown from a random acute triangle (eq. 1:
  convexity by the sign of the tetrahedron volume), at most 10 faces, sharpness Lmax / Lmin <= 5 (eq. 2); stone
  counts per size group n_i = 6 phi g_i G / (pi D_i^3 rho) (eq. 4); packing largest first, a smaller stone tried
  where one doesn't fit; fines under 2.36 mm treated as mastic.

- `fhwa_2011_hif-11-030_aims2_aggregate_shape.pdf`: Gates, Masad, Pyle, Bushee (Texas A&M), "Aggregate Imaging
  Measurement System 2 (AIMS2): Final Report", FHWA-HIF-11-030 (Jan 2011). Interlaboratory averages (Tables 3.4-3.6):
  crushed gravel sphericity 0.68-0.70 (4.75-25 mm), flat or elongated beyond 3:1 0.6-3.8 %, gradient angularity
  1,900-2,800; granite sphericity 0.60-0.68, 3:1 5.2-9.7 %, angularity 2,900-3,200. Sphericity per AIMS is
  cbrt(d_s d_i / d_l^2) (Masad; AASHTO TP 81; the formula is not printed in this report).

- `iwama_2009_specimen_size_orientation_thesis.pdf` (from zack): Masahiko Iwama, "Influence of Specimen Size and
  Orientation on the Mechanical Properties of Laboratory Compacted Asphalt Specimens", MPhil thesis, University of
  Nottingham (July 2009). Ch. 2 reviews aggregate orientation: vector magnitude (Masad et al. 1999, eq. 2.2); Hunter et
  al. 2004: mould compaction (gyratory, vibratory) orients aggregate, roller compaction gives random particle
  orientation; Airey et al. 2006: roller-compacted specimens resemble field cores; Tashman et al. 2001: field cores
  more random than gyratory specimens, whatever the rolling pattern. Its own orientation slopes (Tables 6.1-6.4)
  measure circumferential orientation in cores (mould and coring effects), not horizontal alignment in a road.

## Road tiling (surface composition, T2 step 6b)
- `lagae_2007_tile_based_methods_thesis.pdf`: Ares Lagae, "Tile-Based Methods in Computer Graphics", PhD thesis,
  KU Leuven (2007), promotor Philip Dutré. Wang tiles and corner tiles, stochastic tilings, texture synthesis and
  Poisson disk distributions over tiles; covers Cohen et al. 2003 ("Wang Tiles for Image and Texture Generation",
  SIGGRAPH; host still blocked from this session).
- Not filed (PDF behind a browser check): "Determining the Size of Representative Volume Elements for a
  Two-Dimensional Random Aggregate Numerical Model of Asphalt Mortar without Damage", Materials 17, 3387 (2024),
  https://pmc.ncbi.nlm.nih.gov/articles/PMC11277837/. Mortar RVEs of 3-6 mm, growing with the largest particle.
  The dense-graded mix RVE (about 50-60 mm) is in Romero & Masad, J. Materials in Civil Engineering 13(1) 77-84
  (2001) and Kim et al. 2009 (TRR 2127), both paywalled.

## Surface wear
- `akdot_2019_4000-175_studded_tire_pavement_impacts.pdf`: Abaza, "Survey and Economic Analysis of Pavement Impacts
  from Studded Tire Use in Alaska", FHWA-AK-RD-4000(175) (May 2019). Asphalt wear 0.0116 in (0.29 mm) per 100,000
  studded vehicles on freeways, 0.0062 / 0.0045 in on arterials / collectors; rutting from heavy loads 0.0049 in
  per 100,000 trucks (deformation, T4); cites 0.0295 in per 100,000 studded passes for asphalt (Malik 2000).
- `bahadori_2018_asphalt_studded_tire_wear.pdf`: Bahadori, Zhang, Li, Muhunthan, "Development of Asphalt Materials
  to Mitigate Studded Tire Wear of Pavements" (WSU, Aug 2018). Lab and field studded wear of asphalt mixes.
- Still wanted: surface wear under ordinary (non-studded) tyres; none found.

## Crack patterns in shrinking layers
- `bohn_2005_hierarchical_crack_pattern_II.pdf`: Bohn, Platkiewicz, Andreotti, Adda-Bedia, Couder, "Hierarchical
  crack pattern as formed by successive domain divisions. II. From disordered to deterministic behavior", Phys. Rev. E
  71, 046215 (2005). https://www.phys.ens.fr/~foldingslidingstretchinglab/papers/A22_PhysRevE_71_046215.pdf
  Cracks form one at a time and meet older ones at 90 deg; cell size ~5.5 x layer thickness (starch).
- `shorlin_1999_shrinkage_crack_patterns.pdf`: Shorlin, de Bruyn, Graham, Morris, "Development and geometry of
  isotropic and directional shrinkage crack patterns", arXiv patt-sol/9911003. https://arxiv.org/pdf/patt-sol/9911003
  Mean junction angle 90 deg, mostly 4-sided cells, spacing proportional to depth, larger on a slippery base; how
  much disorder decides straight, wavy or scattered cracks.

## How asphalt breaks
- `wagoner_buttlar_paulino_2005_dct_test.pdf`: Wagoner, Buttlar, Paulino, "Disk-Shaped Compact Tension Test for
  Asphalt Concrete Fracture", Experimental Mechanics 45(3), 2005.
  https://paulino.princeton.edu/journal_papers/2005/EM_05_DiskShapedCompactTension..pdf
- `wagoner_2005_hma_fracture_resistance_dct.pdf`: Wagoner, Buttlar, Paulino, Blankenship, "Investigation of the
  Fracture Resistance of Hot-Mix Asphalt Concrete Using a Disk-Shaped Compact Tension Test", TRR 1929, 2005.
  https://paulino.princeton.edu/journal_papers/2005/TRR_05_InvestigationOfTheFracture.pdf
- Fracture of asphalt concrete, a cohesive zone approach with viscoelastic effects (Illinois thesis).
  https://ideals.illinois.edu/items/84588

## Thermal cracking (T3)
- `mndot_2007-43_low_temperature_cracking_pooled_fund.pdf`: Marasteanu, Zofka, Turos, Li, Velasquez, Li, Buttlar,
  Paulino, Braham, Dave, Ojo, Bahia, Williams et al., "Investigation of Low Temperature Cracking in Asphalt
  Pavements: A Transportation Pooled Fund Study", Mn/DOT report MN/RC 2007-43 (2007).
  https://rosap.ntl.bts.gov/view/dot/38925. Ch. 2: the MEPDG thermal cracking model (TCMODEL) as implemented,
  eqs. 22-40; ch. 6: IDT creep (Table 6.5) and strength (6.6), TSRST at 10 C/h (6.17), dilatometric contraction
  coefficients with Tg (6.19) for 12.5 mm lab mixes incl. PG 64-22 granite; MnROAD field cores (6.13, 6.14, 6.22);
  ch. 9: TCMODEL against field cracking (Table 9.1). Notes: docs/ASPHALT_SCIENCE.md, Model 2.
- `massdot_2024_24-067_mepdg_calibration_phase3.pdf`: Von Quintus, Sufian, Brink, Gopisetti, Mogawer, "Improving the
  Long-Term Condition of Pavements in Massachusetts ... Implementing the AASHTO MEPDG, Phase III", MassDOT 24-067
  (2024). https://rosap.ntl.bts.gov/view/dot/86815. Ch. 5.1: the transverse cracking equations (eqs. 12-17) and the
  2018 global calibration kt = 3e-7 MAAT^4.0317 (MAAT < 57 F).
- `fhwa_2019_hrt-16-084_environmental_factors.pdf`: "Impact of Environmental Factors on Pavement Performance in the
  Absence of Heavy Loads", FHWA-HRT-16-084 (2019). Ch. 1: transverse cracking mechanisms; shrinkage crack widths
  grow over time (no rates).
- `AASHTO08.pdf` (filed by zack): AASHTO, "Mechanistic-Empirical Pavement Design Guide: A Manual of Practice", July 2008
  interim edition. Section 5.2.4: the thermal cracking model, eqs. 5-11a to 5-11e (kt 5.0 / 1.5 / 3.0 by input level,
  beta_t1 400, sigma_d 0.769) and standard errors 5-12. Copyrighted: the PDF says duplication is not allowed.
- `20377776.pdf` (filed by zack): Ali, "Evaluation of the Mechanistic Empirical Pavement Design Guide (NCHRP 1-37A)", NRC
  Canada research report RR-216 (2005), https://doi.org/10.4224/20377776. TC model pp. 20-23: ft per 500 ft, 400 ft
  maximum (a 12 ft crack every 15 ft), 50 % of it predictable; level 3 creep and strength from regressions (p. 43).
- `MDSHAEvaluationofMechanistic-EmpiricalDeisgnProcedure-Volume2.pdf` (filed by zack): Schwartz & Carvalho,
  "Implementation of the NCHRP 1-37A Design Guide, Vol. 2: Evaluation of Mechanistic-Empirical Design Procedure",
  Maryland SHA SP0077B41 (2007). TC model eqs. 29-31 (C_f in ft/500 ft, beta 400; kt by level).
- `2003-Overview-of-NCHRP-1-37A.pdf` (filed by zack): Sharpe, NCHRP 1-37A project overview slides (2003). Background.
- `nchrp_1-37a_2003_appendix_hh_thermal_cracking.pdf` (filed by zack): ARA-ERES / ASU, NCHRP 1-37A final document,
  Appendix HH, "Field Calibration of the Thermal Cracking Model" (Dec 2003). TCMODEL in full (Annex A ch. 2: alpha eq.
  2.1, Soules stress, CRACKTIP K, Paris law with four sublayers, lognormal crack-depth sites, 15 ft minimum spacing);
  calibration (Annex A ch. 4, Annex B: k 10,000, beta1 400, sigma 0.769, beta2 5 / 1.5 / 3 by level); creep and strength
  of the 42 calibration mixes incl. MnROAD cells 16, 17, 26, 27, 30 (Table A-1); level 3 regressions (eqs. 8-10);
  sensitivity by climate (Annex C).
- `lytton_1983_tti_284-4_thermal_fatigue_cracking.pdf`: Lytton, Shanmugham & Garrett, "Design of Asphalt Pavements
  for Thermal Fatigue Cracking", TTI research report 284-4 (1983), https://library.ctr.utexas.edu/hostedPDFs/tti/284-4.pdf
  (also rosap dot/85736). Thermal-fatigue model THERM: Paris law per daily cycle (eq. 1), stress intensity regression
  (eqs. 4, 14-20; inch, psi), n = (2/b)(1 + 1/m) with b 2.5 (eq. 34), log A from n by TTI crack tests (eq. 35), yearly
  ageing (eqs. 32-33); verified on 32 Michigan pavements (ch. 3).
- Wanted (blocked or paywalled): SHRP-A-357 (Lytton et al. 1993); NCHRP 1-37A Part 3 ch. 3 is now filed by the T4 thread; aashtowarepavementme.org documents (host refused); the 2020 Manual of Practice; Hiltunen & Roque 1994 and Jones, Darter & Littlefield 1968 (AAPT); Alaska DOT AK-RD-86-26 (crack widths).

## Block cracking (T3b)
- `fhwa_2019_hrt-16-084_environmental_factors.pdf` (filed for T3, read again for T3b): Table 3 (block cracking caused
  by permanent shrinking and hardening with age and temperature, material the primary cause, load not a cause,
  aggravated by low traffic); ch. 9 (SPS-8: "materials durability" distress, block cracking pooled with bleeding,
  potholes and raveling; warm, low-traffic sections worst); fig. 89 (only the definition of percent lane area, not a
  prediction); fig. 163 (block cracking on 122 trafficked GPS-1/SPS-1 sections after 15-25 years: mean 5.1 %, SD 22.3).
- `shahin_mccullough_1972_ctr-123-14_thermal_fatigue_cracking.pdf`: Shahin & McCullough, "Prediction of
  Low-Temperature and Thermal-Fatigue Cracking in Flexible Pavements", CTR Research Report 123-14, Texas Highway
  Department / TTI / CTR (1972). https://library.ctr.utexas.edu/digitized/TexasArchive/phase1/123-14-CHR.pdf
  Ch. 7 (daily thermal stress), ch. 9 (thermal fatigue: Miner's sum over daily cycles, eqs. 9.4-9.7), ch. 10
  (constants fitted to one Ontario test road). The original daily-cycle model.
- `glover_2005_tti_0-1872-2_binder_durability_ductility.pdf`: Glover, Davison, Domke, Ruan, Juristyarini, Knorr, Jung,
  "Development of a New Method for Assessing Asphalt Binder Durability with Field Validation", TTI Report 0-1872-2
  (2005). https://library.ctr.utexas.edu/hostedPDFs/tti/0-1872-2.pdf  Ch. 1 and 4: the field ductility record
  (Kandhal, Doyle, Clark, Halstead); fig. 4-12: ductility = 0.23 (G'/(eta'/G'))^-0.44 at 15 C; ch. 6: 0.003 MPa/s as
  the failure limit (about 3 cm).
- `adot_2014_fhwa-az-14-606_mepdg_calibration_arizona.pdf`: Darter, Titus-Glover, Von Quintus, Bhattacharya, Mallela,
  "Calibration and Implementation of the AASHTO MEPDG in Arizona", FHWA-AZ-14-606 (2014).
  https://rosap.ntl.bts.gov/view/dot/27993  pp. 69-73: transverse cracks about 30 ft apart in 10-15 years in
  Phoenix and Tucson, up to 1 in wide; shrinkage suspected; MEPDG can't predict them.
- `Report.Final.06-01.pdf` (filed by zack): Blankenship, Anderson, King, Hanson, "A Laboratory and Field Investigation
  to Develop Test Procedures for Predicting Non-Load Associated Cracking of Airfield HMA Pavements", AAPTP Project
  06-01 final report (Dec. 2010). The block cracking study: delta Tc and G'/(eta'/G') limits, four field pavements,
  the low-phase-angle / slow-cooling hypothesis (App. A). Its p. 34 prints the 3 cm limit as 1.00E-03 MPa/s: a
  misprint for 3.00E-03 (Model 3b).
- `AI_IS240_DeltaTC.pdf` (filed by zack): Asphalt Institute, "State-of-the-Knowledge: Use of the Delta Tc Parameter
  to Characterize Asphalt Binder Behavior", IS-240 (2019). Origin and sign of delta Tc; Indiana SR 13 map cracking
  against in-place air voids; NCAT and PANYNJ cases. Copyrighted (Asphalt Institute).
- `Asphalt-Surfaced-Airfields-Distress-Manual.pdf` (filed by zack): "Asphalt Surfaced Airfields PAVER Distress
  Identification Manual" (June 2009). Block cracking (43): blocks 0.3-3 m a side, shrinkage and daily temperature
  cycling, severity by width and spalling.

## Loads: fatigue cracking and rutting (T4)
- `AASHTO08.pdf` (filed by zack): AASHTO, "Mechanistic-Empirical Pavement Design Guide: A Manual of Practice",
  interim edition (July 2008). Ch. 5: rutting eqs. 5-1 to 5-3 and bottom-up fatigue eqs. 5-4 to 5-7 with the NCHRP
  1-40D constants; JULEA (pp. 28, 34); temperature quintiles (fig. 5-1); dual tires 12 in, 120 psi, wander 10 in
  (pp. 82-83); design limits (Table 8-1); level 3 unbound moduli (Table 11-10). Notes: docs/ASPHALT_SCIENCE.md,
  Model 3.
- `MDSHAEvaluationofMechanistic-EmpiricalDeisgnProcedure-Volume2.pdf` (filed by zack): Schwartz & Carvalho,
  "Implementation of the NCHRP 1-37A Design Guide, Vol. 2: Evaluation of Mechanistic-Empirical Design Procedure",
  Maryland SHA project SP0077B41 (2007). Ch. 3.2.4-3.2.5: layered elastic assumptions, sublayering, evaluation
  points (fig. 4), 1-37A fatigue and rutting models incl. the unbound model in full (eqs. 36-41).
- `20377776.pdf` (filed by zack): Ali, "Evaluation of the Mechanistic Empirical Pavement Design Guide (NCHRP 1-37A)",
  NRC Canada RR-216 (2005), doi 10.4224/20377776. Wander normally distributed, sigma 10 in (p. 15); level 2
  correlations incl. Mr = 2555 CBR^0.64; standard error equations.
- `2003-Overview-of-NCHRP-1-37A.pdf` (filed by zack): Sharpe, NCHRP 1-37 project overview slides (TRB 2001).
  Background only.
- `gungor_alqadi_2018_ict-20-010_wheel_wander.pdf`: Gungor & Al-Qadi, "Development of a Flexible Pavement Design
  Framework for Autonomous and Connected Trucks", Illinois Center for Transportation ICT-20-010 (2018),
  https://rosap.ntl.bts.gov/view/dot/60755. NCHRP 2004's five-point wander average for fatigue (fig. 3); damage
  profile across the lane under wander as an expectation (figs. 25-28).
- `nchrp_1-37a_2004_part3_ch3_flexible_design.pdf` (filed by zack, Nov 28): NCHRP 1-37A, "Guide for
  Mechanistic-Empirical Design of New and Rehabilitated Pavement Structures", Part 3 ch. 3, "Design of New and
  Reconstructed Flexible Pavements" (2004). Ch. 3.3: speed and load pulse (Table 3.3.1), wander (eqs.
  3.3.1-3.3.2, fig. 3.3.8), sublayering (fig. 3.3.9), JULEA analysis locations (fig. 3.3.12), rutting eqs.
  3.3.5-3.3.23 incl. strain hardening, fatigue eqs. 3.3.26-3.3.31.
- `pan_2007_fhwa-oh-2007-12_multilayer_elastic.pdf`: Pan, Alkasawneh & Chen, "An Exploratory Study on
  Functionally Graded Materials with Applications to Multilayered Pavement Design", FHWA/OH-2007/12, Ohio DOT
  (2007), https://rosap.ntl.bts.gov/view/dot/37840. Ch. 7: the multilayer elastic solution (transformed ODEs eqs.
  7.12-7.14, propagator, circular load eq. 7.18, back-transform eqs. 7.22-7.23, superposition eq. 7.24); ch. 1:
  Boussinesq (Table 1.1); ch. 6: a three-layer example beside Everstress 5.0. Notes: Model 3.
- `fhwa_2002_rd-03-041_ltpp_layer_thickness.pdf`: "Evaluation and Analysis of LTPP Pavement Layer Thickness Data",
  FHWA-RD-03-041 (2002), https://rosap.ntl.bts.gov/view/dot/5542. Table 25: within-section layer thickness COV from
  cores (asphalt surface 9.76 %, SD 5.44 mm); Table 26: from SPS elevations (dense-graded base 8.78 %); ch. 5:
  normality. For weakest-point placement of fatigue cracking (Model 3).
- MassDOT 24-067 (filed under thermal cracking) ch. 4.1 and 6.1: the 2015 global rutting and fatigue constants.
- Wanted (blocked or paywalled): Wang, Roesler & Guo 2011, J. Transp. Eng. 137(4), open access at
  www.ideals.illinois.edu/items/18926 (file as `wang_roesler_guo_2011_multilayer_axisymmetric.pdf`); Burmister 1945, J. Applied Physics 16, 89-94, 126-127, 296-302, or his DTIC
  reports AD0614693 / AD0646986 (file as `burmister_1945_layered_systems.pdf`); Huang, "Pavement Analysis and
  Design" (2004) ch. 2; NCHRP 1-37A Part 2 ch. 2 and Appendix UU; AASHTO MEPDG Manual of Practice 2015 or 2020;
  FHWA-RD-03-094 (LTPP traffic, phase 2), www.fhwa.dot.gov/pavement/ltpp/03094/03094.pdf (FHWA server erroring).

## Water and potholes (T5)
- `ltrc_2020_621_seasonal_base_subgrade_eicm.pdf`: Gaspard, Zhang, Gautreau, Abu-Farsakh, Zapata, Martinez, "Assessment of
  Environmental, Seasonal, and Regional Variations in Pavement Base and Subgrade Properties", Louisiana Transportation
  Research Center Final Report 621, FHWA/LA.18/621 (2020). https://rosap.ntl.bts.gov/view/dot/56242. EICM chapter
  (pp. 5-27): the unbound-layer equations restated (eqs. 1-46), incl. the moisture-modulus model (eq. 35, Table 3),
  frozen modulus, thaw reduction factor (Tables 4-5), recovery, Fenv. Notes: docs/ASPHALT_SCIENCE.md, Model 5.
- `fhwa_2006_hrt-04-079_ltpp_smp_seasonal_moduli.pdf`: Richter, "Seasonal Variations in the Moduli of Unbound Pavement
  Layers", FHWA-HRT-04-079 (2006). LTPP Seasonal Monitoring Program: size of seasonal variation (non-frozen), EICM
  moisture accuracy by version, moisture often not the main driver (ch. 7).
- `mndot_2000-35_mnroad_seasonal_moduli.pdf`: Ovik, Birgisson, Newcomb, "Characterizing Seasonal Variations in Pavement
  Material Properties for Use in a Mechanistic-Empirical Design Procedure", Mn/DOT MN/RC-2000-35 (2000).
  https://rosap.ntl.bts.gov/view/dot/14706. Scanned. Freezing and thawing indices (eqs. 3.4-3.5, p. 63); five seasons
  (Table 3.9); MnROAD base factors by season (Table 4.15), subgrade moduli (Table 4.27).
- `fhwa_2020_hrt-20-006_smp_moisture_fatigue_cracking.pdf`: Masud & Haider, "Use of LTPP SMP Data to Quantify Moisture
  Impacts on Fatigue Cracking in Flexible Pavements", FHWA-HRT-20-006 (2020). Base moisture against cracking on four
  SMP sections (36-0801, 83-1801 wet-freeze; 16-1010, 30-0114 dry-freeze). Its eq. 1 prints a = +0.3123 (misprint).
- `fhwa_1992_sa-92-008_drainable_pavement_systems.pdf`: FHWA Demonstration Project 87, "Drainable Pavement Systems,
  Participant Notebook", FHWA-SA-92-008 (1992). https://www.fhwa.dot.gov/pavement/pubs/013226.pdf. Crack infiltration
  (pp. 26-29: I_c = 2.4 ft3/day/ft), time to drain (pp. 55-58, chart).
- Also used: FHWA-HRT-16-084 (filed for T3), ch. 6 (SPS-8 fatigue) and fig. 167 (potholes on LTPP).
- `Part2_Chapter3_Environmen.pdf` (filed by zack, Nov 29): NCHRP 1-37A (2004), Guide for Mechanistic-Empirical Design,
  Part 2 ch. 3, "Environmental Effects". The EICM: Level 2 correlations (Table 2.3.3), SWCC (Table 2.3.6), Fenv
  (eqs. 2.3.4-2.3.13, Tables 2.3.8-2.3.13), CMS heat model (2.3.4). The primary for Model 5's unbound moduli.
- `NHCRP_DD.pdf` (filed by zack): NCHRP 1-37A Appendix DD-1 to DD-4 (Witczak, Andrei, Houston and others, 2000):
  resilient modulus as a function of moisture (DD-1), its expected changes at 10 LTPP sites with a hand calculation
  of S_equil (DD-2, Table 4), frozen and thawed moduli (DD-3), EICM moisture predictions (DD-4).
- `The Highway Design and Maintenance Model - Description of the HDM-III Model.pdf` (filed by zack): Watanatada,
  Harral, Paterson, Dhareshwar, Bhandari, Tsunokawa, The Highway Design and Maintenance Standards Model, vol. 1 (World
  Bank, 1987). Sec. 4.2.4 (pp. 101-104): pothole initiation and progression, after Paterson 1987.
- `MPhil_Thesis(M.Iwama).pdf` (filed by zack): Iwama, "Influence of Specimen Size and Orientation on the Mechanical
  Properties of Laboratory Compacted Asphalt Specimens", MPhil, University of Nottingham (2009). Aggregate orientation
  and segregation by image analysis: for T2 step 6b (stone orientation), not T5; not yet read.
- `mndot_1997_larson_dempsey_icm_v2.pdf`: Larson & Dempsey, "Enhanced Integrated Climatic Model Version 2.0", Mn/DOT
  DTFA MN/DOT 72114 (1997), https://sll.dot.state.mn.us/research/pdf/1997MRRDOC002.pdf. Scanned user manual: the
  EICM's component models in words (ch. 1), crack infiltration 0.1 ft3/h per ft of crack for asphalt (ch. 3).
- Wanted for the EICM's equations: Lytton et al., FHWA-RD-90-033 (1990; NTIS PB94121043); Dempsey, Herlach & Patel,
  FHWA/RD-84/115 vol. 3 (1985); Guymon, Berg & Johnson, CRREL (1986).
- `NHCRP_HH.pdf`: byte-identical copy of `nchrp_1-37a_2003_appendix_hh_thermal_cracking.pdf`.
- LTRC 621 (above) restates the later NCHRP 1-40D EICM; its correlations differ from 1-37A's, so Model 5 uses 1-37A.
- Wanted (sold or not found): HDM-4 vol. 6, Morosiuk, Riley & Odoki 2004 (PIARC); Paterson 1987 (World Bank / Johns
  Hopkins); NCHRP 1-40D report (EICM).

## Crack spacing in pavements
- `chen_2022_transverse_crack_spacing_semi_rigid_base.pdf`: Chen, Li, Zhao et al., "Investigation of transverse
  crack spacing in an asphalt pavement with a semi-rigid base", Scientific Reports 12, 18079 (2022).
  https://www.nature.com/articles/s41598-022-23122-y
- `li_marasteanu_2005_low_temp_crack_spacing.pdf`: Li, Marasteanu, Dai, Lukanen, "Prediction of Low Temperature
  Crack Spacing in Asphalt Pavements", Bearing Capacity of Roads, Railways and Airfields (2005).
  https://www.ntnu.no/ojs/index.php/BCRRA/article/download/3192/3076

## Lattice models of asphalt (NC State theses)
- Microstructure Generation of Asphalt Concrete and Lattice Modeling of Its Cracking Behavior under Low Temperature.
  https://repository.lib.ncsu.edu/items/85ad3164-49d1-4b94-a93e-de07496230e1
- `feng_2003_multiscale_lattice_fatigue_cracking.txt` (text only, from zack): Feng, NC State PhD 2003, "Micromechanics-based Multiscale Lattice Modeling of Fatigue Cracking in Hot Mixed Asphalt".
  https://repository.lib.ncsu.edu/items/e9f2dfdc-9b39-44e7-a56b-5665b3741e9b
- Cracking of asphalt mixture by discrete element modelling with real aggregate shapes. https://trid.trb.org/View/2103190

Pavement thicknesses for lots: `References/Levels/c620content.pdf`, tables 3-6.
