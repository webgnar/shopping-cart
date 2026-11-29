# Asphalt simulator: science register

The goal: every number in `AsphaltSim` that shapes what is drawn comes from a source (a paper, a standard, a data
set) or from an equation fed by one. This file tracks where each one stands. Update it whenever a placeholder is
replaced. Papers are in `References/Asphalt/` (see its README).

Status words used below:
- **Sourced**: the value or equation comes from a reference, cited next to it.
- **Derived**: worked out in our own experiment (the CrackLattice runs), not yet checked against a reference.
- **Placeholder**: set by eye so the road looked right.

The topics, their order, what passes between them and where each stands: `docs/ASPHALT_ROADMAP.md`.

## Goal

**An accurate visual representation of an asphalt pavement as it ages, in plan and in section.**

- **Plan:** the road surface seen from above: the colour map, the height map and the LTPP distress map.
- **Section:** the pavement cut across: the build-up (asphalt, base, subgrade) and what happens through it
  (cracks, ruts, potholes, patches).
- Plan and section are two slices of one state. The build-up, the climate and the traffic make that state through
  sourced equations; the plan view comes out of the section, not the other way round.
- Every visible feature must come from a sourced model. What has no source yet is taken out, not hidden or
  guessed (the lab runs with `AsphaltSim.placeholders` off). The drawings follow the LTPP manual.
- It is checked against a real LTPP section: its build-up, climate and traffic in, its yearly distress surveys
  as the target.
- The picture is the purpose; the science is how we earn it. Keep to what the picture needs.

## Scope: what the simulation studies, and what it doesn't

One pavement: an asphalt surface on an untreated aggregate base over a soil subgrade, on a two-lane road (LTPP
GPS-1 type). The causes are studied in order, the most generic first; each is added only when its model is
sourced, and what is not yet sourced is taken out rather than left in as a guess.

**Inputs (given, not simulated):** the build-up (layer thicknesses, materials, subgrade CBR; editable in the
lab), the road layout (lanes, wheel paths, markings), and later the climate (temperatures) and traffic (ESALs) of
the site, from the LTPP section being modelled.

**Studied, in this order:**

1. **The structure (layer thicknesses and stiffness).** How thick and how stiff the layers are sets how the
   pavement carries load and how far stress spreads (crack spacing, crocodile cell size, fatigue strain). Sources
   in hand: c620 build-ups, Li & Marasteanu (slip length), Westergaard; layered elastic analysis (MEPDG) next.
2. **The binder ageing (oxidation).** The asphalt binder hardens and turns brittle with time, fastest at the
   surface and in heat. Every distress below depends on it. Source: TTI 0-6009-2 (Glover et al. 2014); NCHRP 871
   and 973 once they are in References.
3. **Thermal cracking (transverse, then block).** Cold shrinks the hardened layer; friction on the base holds it;
   it cracks across the road at a spacing set by the structure. Sources: Li & Marasteanu, Chen; MEPDG thermal
   cracking model later.
4. **Load fatigue cracking and rutting (wheel paths, crocodile cells).** Repeated axle loads bend the layer; damage
   builds (Miner's rule) until it cracks, and the layers deform permanently. Source: MEPDG bottom-up fatigue and
   rutting (the same layered analysis drives both).
5. **Water and the consequences of cracking:** water in the base and subgrade through the year (equilibrium with
   the water table, freezing, thaw weakening; NCHRP 1-37A's EICM, Model 5), crack widening (LTPP severity), water
   getting in through cracks, potholes.
6. **Repairs:** crack sealing, patching, overlays, judged against LTPP's maintenance experiments (SPS-3, SPS-5).

Throughout: crack geometry (how cracks run and meet: Bohn, Shorlin) and the LTPP manual's definitions, survey and
drawings.

**Not studied (out of scope unless decided otherwise):** binder chemistry beyond its ageing rate; the mix's
microstructure and stones (the lattice is a research tool, not part of the simulation); mix design and
construction quality; drainage design (drains, edge drains) and frost heave; other base types (cement- or lime-treated bases, full-depth
asphalt, concrete); slippage cracking (not an LTPP distress); bleeding, shoving, polished aggregate and raveling
(until a source is found); individual vehicles (traffic is counted in ESALs).

## The ladder of sources

1. **Definitions**: what each distress is and how it is measured. *LTPP Distress Identification Manual (done,
   below).* ASTM D6433 next for parking lots, slippage cracks and the PCI.
2. **Data**: how the distresses grow year by year on real roads. LTPP InfoPave survey maps and photos.
3. **Equations**: the models fitted to that data. MEPDG (fatigue, thermal cracking, rutting), field binder
   ageing (Glover group), crack-pattern physics (Li & Marasteanu, Chen, Bohn, Shorlin, Goehring).

## Size of the code (Nov 2026)

`asphalt_sim.gd` is 1,726 lines with about 377 non-trivial numeric literals. Roughly a dozen trace to a source. By
part: header and exports 227 lines, public API 204, `bake_height` 211, stats 49, the simulation step 404, crack
networks 186, repairs 446. Plan: as each model is replaced with a sourced one, move it into its own file (ageing,
thermal cracking, fatigue, water and potholes, repairs, height map, survey), so each file maps to one set of
references. No big-bang refactor.

## Register

### Layout and pavement

| What | Now | Status | Source / next |
|---|---|---|---|
| Road layout | Two-lane road: 3.65 m (12 ft) lanes, centreline joint at 5 m, 1.35 m gravel shoulders; markings: white edge lines, broken yellow centreline (10 ft dash, 30 ft gap), 4 in wide | Sourced | MUTCD (line widths, broken-line pattern); 12 ft lane as LTPP fig. 136 assumes |
| Wheel paths | 2.11, 4.25, 5.75, 7.89 m: 0.76 m and 2.9 m in from each edge stripe; load still a Gaussian, e-fold 0.35 m | Sourced (positions) / placeholder (load spread) | LTPP fig. 136. Lateral wander of the load comes from MEPDG |
| Edge zone | fretting up to 0.6 m | Sourced | LTPP ACP 3: edge cracking within 0.6 m of the edge, unpaved shoulders only |
| Build-up | `PavementBuildup` resource, layers top to bottom plus subgrade CBR; baseline `assets/asphalt/buildups/c620_table3b_cbr9.tres` | Sourced | c620 Table 3B: 3.0 in asphalt on 4.0 in untreated aggregate base, good subgrade CBR 9 |
| Asphalt thickness | 0.0762 m (sum of the bound asphalt layers) | Sourced | c620 Table 3B |
| Asphalt E (warm), nu | 3 GPa, 0.35 | Typical values | No citation yet. Li & Marasteanu MnROAD: E 16-17.6 GPa at -18 C (cold, not warm) |
| Asphalt cold tensile strength, density | 2.27 MPa, 2289 kg/m3 | Sourced | Li & Marasteanu Table 4 (MnROAD cell 18, AC 20, -18 C) |
| Aggregate base cohesion, friction | 62.1 kPa, tan phi 1.299 | Sourced | Li & Marasteanu Table 4 (Mn/DOT Class 6, room temperature; frozen base likely 1.5-2x the cohesion) |
| Subgrade k | 146 MPa/m from CBR 9 (was 60 by hand) | Correlation | Mr = 2555 CBR^0.64 psi (MEPDG, one of several CBR correlations), k = Mr / 19.4 (AASHTO 1993, plate load). Primary texts not yet read. The aggregate base's support is left out |
| Slip length | 2.69 m (was 2.28) | Sourced | Li & Marasteanu eq. 4, the full form: sigma_t / (C/h + rho g tan phi). Full-depth asphalt (no base) uses a 0.1 MPa placeholder |
| Transverse spacing | 2.0 -> 0.6 slip lengths (5.4 -> 1.6 m) | Derived | Li & Marasteanu: 1.5 Xc (4.0 m). Their MnROAD cracks were closer than predicted. The aged 0.6 has no reference |
| Block size | 0.7 x 1.0 slip lengths (1.9 x 2.7 m, 5.1 m2) | Derived | LTPP ACP 2: blocks 0.1-10 m2, occurrence at least 15 m long. Consistent |
| Crocodile cell | 0.7 x 1.0 Westergaard radius (0.12 x 0.17 m; was 0.15 x 0.21) | Derived | LTPP ACP 1: pieces usually under 0.3 m on the longest side. Consistent. Westergaard is a slab-on-springs model, standing in for layered elastic analysis |
| `structure`, `traffic`, `climate`, `drainage`, `bond`, `ponding` | inside the sim at 1.0 (`bond` 0.7); no longer in the lab UI | Placeholder | Each goes when its model arrives: thickness and compaction (build-up), ESALs (traffic; c620 Table 5 uses them), temperature drop and freeze-thaw cycles (Li, Chen), water |

### Ageing, fatigue, water

| What | Now | Status | Source / next |
|---|---|---|---|
| Binder oxidation | 1 - exp(-t climate / 9 yr) | Placeholder | Field oxidation kinetics (Glover group, Texas A&M) |
| Crack opening drive | 0.4 + 0.9 x oxidation | Placeholder | Thermal stress E alpha dT from a climate record |
| Fatigue rate | Placeholder rule with `placeholders` on; with it off, `PavementLoads`: MEPDG eqs. 5-4, 5-5 (2008 constants) on `LayeredElastic` strains | Sourced (off) / placeholder (on) | Model 3 |
| Fatigue thresholds | Placeholder with it on; off: MEPDG eq. 5-6, percent of lane area (reported, not drawn) | Sourced amount; placement and cell size Gap | Model 3; thickness spread FHWA-RD-03-041, correlation length wanted |
| Water damage, pothole birth | k_d 0.6, birth at damage 1.0 | Placeholder | LTPP data; pumping is ACP 15 |
| Pothole depth | starts 12 mm, +30 mm/yr, stops at 90 mm | Placeholder | LTPP ACP 8 severity classes: < 25, 25-50, > 50 mm. The cross-section shows 90 mm cuts 14 mm into the base under 76 mm of asphalt, though the code says holes stop at the base course |

### Cracks

| What | Now | Status | Source / next |
|---|---|---|---|
| Width | 1 mm + 1.6 mm x drive, capped at 30 mm | Placeholder | LTPP severity bands: <= 6, 6-19, > 19 mm. Rate from InfoPave data |
| Transverse onset | rate 0.8 climate ox per year, opens at 1.6 x spacing gap | Placeholder | Chen 2022: average spacing is 3/4 of the largest gap (halving) |
| Lane joint | 0.45 per year from 0.8 yr | Placeholder | |
| Growth speeds | 3.5, 1.2, 0.5 + 0.3 f m/yr | Placeholder | |
| Junctions | Look-ahead = asphalt thickness, turning harder as the tip nears; shrinkage branches leave at 90 +- 15 deg; 25 % stop short | Sourced (look-ahead: Bohn, influence ~ layer thickness; turn: local symmetry; branches: Shorlin) / stop short placeholder | Shorlin: 90 deg, SD 15 deg. **Shrinkage cracks now 79.5 +- 9.5 deg** (10 seeds, 48 junctions; was 71 +- 20). Fatigue cracks 69 deg: LTPP says "sharp-angled", no measured target. Fatigue branch angles still placeholders |
| Slippage | crescent sets in the wheel paths | Placeholder | Not an LTPP distress; ASTM D6433 / Austroads |
| Edge cracking, fretting | rates 0.5/yr, 0.025 m/yr | Placeholder | LTPP ACP 3 severity: breakup over <= 10 % / > 10 % of the length |
| Reflection | AC-over-AC through overlays, 1.5-5 yr delay | Placeholder | LTPP ACP 5 is only over concrete joints; AC-on-AC is recorded as ACP 4 / 6. Chen: rises about 2.5 cm/yr |

### Height map and surface

| What | Now | Status | Source / next |
|---|---|---|---|
| Crack depth | 4 x width, 4-50 mm (`AsphaltSim.crack_depth`) | Placeholder | Drawn dashed in the cross-section. Next: top-down / bottom-up cracks and how far through the layers they have gone |
| Spalls | 2.2 x width + 8 mm wide, 6 mm deep | Placeholder | LTPP: "spalled" is part of the fatigue and patch severity words |
| Rutting | Placeholder with it on (the game's lots); off: `PavementLoads`, MEPDG 5-1 and 1-37A 3.3.9-3.3.23 by layer with wander; height map and section by layer | Sourced (off) | Model 3. Default road 4.4 mm at 12 years, 5.0 at 20 (500 ESAL/yr, an assumption) |
| Shoulder drop, fret drop | -25 mm, -35 mm (fixed) | Placeholder | LTPP ACP 14 (not measured in LTPP) |
| Patch, fill, sealant, paint proud | 3, 4, 1.5, 0.8 mm | Placeholder | |
| Bleeding, shoving | none | Missing | LTPP ACP 10, 11 |

### Repairs and condition

| What | Now | Status | Source / next |
|---|---|---|---|
| Sealant life | 6 yr | Placeholder | LTPP counts sealant "in good condition" only over >= 1 m continuous (longitudinal) or >= 90 % of the crack (transverse) |
| Patch seams, fill ravel, overlay resets | 2-6 yr, ..., fatigue x 0.45 | Placeholder | |
| Sealcoat, paint life | 3 yr, 8 yr | Placeholder | |
| Patch severity | none | Missing | LTPP ACP 7: by the worst distress in it, rutting < 6 / 6-12 / > 12 mm, patch-in-patch = high |
| Condition index | rough deduct score | Placeholder | LTPP gives quantities, not an index. PCI is ASTM D6433 |

## LTPP Distress Identification Manual: what it gives us

Read in full: the asphalt chapter and appendix A (FHWA-HRT-13-092, 2014). The manual is a dictionary and a
measuring method. It holds **no rates**: how fast things happen comes from the LTPP data and from models
calibrated on it.

Definitions we adopt:
- **Crack severity, by mean width** (block, longitudinal, reflection, transverse): low <= 6 mm (or sealed in good
  condition), moderate 6-19 mm, high > 19 mm. A crack is also moderate (or high) when low (or moderate/high)
  severity random cracking lies within 0.3 m of it. A transverse crack is rated at the highest severity present
  over at least 10 % of its length. Cracks under 0.3 m long are not recorded.
- **Fatigue (ACP 1)**: in the wheel paths; interconnected cracks that become many-sided, sharp-angled pieces,
  usually under 0.3 m on the longest side; must have an area. Low: few connecting cracks, not spalled. Moderate:
  a complete pattern, maybe slightly spalled. High: moderately or severely spalled, pieces may rock, pumping may
  show. Short, closely spaced (< 0.3 m) transverse cracks in a wheel path count as fatigue. A wheel-path
  longitudinal crack with random cracking round it, or one that meanders and has an area, is fatigue.
- **Block (ACP 2)**: roughly rectangular pieces of 0.1-10 m2; fatigue area inside is taken out of it; at least
  15 m long.
- **Edge (ACP 3)**: unpaved shoulders only; crescent or continuous cracks within 0.6 m of the edge. Low: no
  breakup; moderate: breakup or loss over up to 10 % of the affected length; high: over 10 %.
- **Longitudinal (ACP 4)**: 4a in the wheel paths, 4b outside them.
- **Patch (ACP 7)**: at least 0.1 m2; severity from the worst distress in it and its rutting (< 6, 6-12,
  > 12 mm); a patch with another patch in it is high. Sealant without aggregate is not a patch.
- **Pothole (ACP 8)**: bowl-shaped, at least 150 mm across (a 150 mm circle fits inside), about 0.02 m2 at least;
  severity by maximum depth: < 25, 25-50, > 50 mm. Its area is taken out of any fatigue area round it.
- **Rutting (ACP 9)**: depth in mm; no severity levels.
- **Raveling, polished aggregate, bleeding (ACP 11-13)**: area only, no severity.
- **Wheel paths (fig. 136)**: 0.76 m wide, centred 0.76 m and 2.9 m from the edge stripe, unless wear shows
  otherwise.

The sim measured against it (seed 1, defaults, no repairs; probe script, Nov 26 2026):

| Year | Open crack m, low / mod / high | Potholes, low / mod / high (single 10 cm cell) | Alligator % | Rut mm |
|---|---|---|---|---|
| 5 | 11 / 0 / 0 | 0 | 0.0 | 5.5 |
| 10 | 49 / 10 / 0 | 0 | 0.4 | 11.0 |
| 15 | 110 / 149 / 11 | 1 / 4 / 1 (6) | 9.4 | 16.5 |
| 20 | 61 / 262 / 98 | 10 / 21 / 43 (32) | 20.4 | 22.0 |
| 25 | 37 / 142 / 325 | 1 / 0 / 14 (2) | 26.7 | 25.0 |
| 30 | 20 / 89 / 445 | 0 / 1 / 4 (1) | 31.5 | 25.0 |

What this shows:
- Width runs away: by year 25, 64 % of open crack length is high severity, and every crack heads for the 30 mm
  cap. Whether that's real is a question for the LTPP data.
- Many potholes are a single 10 cm cell, which is under LTPP's 150 mm minimum. A real survey wouldn't count them.
- Ruts grow linearly to a hard cap.
- The sim's crack polylines are not distresses: thousands of segments under 0.3 m are pieces of networks. A survey
  layer (fatigue areas, blocks, transverse cracks by severity, patches, potholes) is needed before the sim can be
  compared with LTPP surveys.

## LTPP appendix A: the distress map and its symbols

Appendix A ("Manual for Distress Surveys") says how a survey is drawn and totalled. Read in full: figs. 134
(section limits), 136 (wheel paths), 137 (map symbols for asphalt), 138 (an example map) and data sheets 1-3.

- **The section** (fig. 134): one lane, from the edge stripe to the centreline stripe, extended to a joint, crack or
  pavement edge within 0.3 m outside them. A 152.5 m LTPP section is mapped on five sheets of two 15.25 m strips.
- **The map** (fig. 138): distance along the lane left to right (direction of travel), offset from the edge bottom
  to top (0-5 m, feet on the right), a fine grid, both wheel paths marked (fig. 136: drawn where the traffic runs,
  0.76 m wide by default). Each distress is drawn to scale and labelled with a circled code: its number, a/b for
  longitudinal, L/M/H, and "s" beside well-sealed cracks (e.g. "4aH", "6Ms").
- **The symbols** (fig. 137): 1 fatigue an outlined area of X's; 2 block the cracks forming blocks; 3 edge a hatched
  strip at the edge; 4 longitudinal and 6 transverse the crack lines (S sealed); 5 reflection at joints (concrete
  joints only, not recorded); 7 patch solid black; 8 pothole an ellipse with a cross; 9 rutting and 14 dropoff
  not drawn; 10 shoving a box of wavy lines; 11 bleeding curved hatch; 12 polished aggregate short slashes; 13
  raveling circles in a dotted outline; 15 water bleeding/pumping chevrons along the crack; 16 other, described.
  Sealant applied without aggregate is 16, not a patch.
- **Data sheets 1-2** total the map by severity: m2 (1, 2), m (3, 4a, 4b and their sealed lengths), number and m
  (6), number and m2 (7, 8), m2 (10-13), number and m (15). Sheet 3 is straightedge rutting every 15.25 m (SPS-3).

In the sim: `AsphaltSurvey` (scripts/asphalt/asphalt_survey.gd) classifies the road by these rules, each lane an
LTPP section (lane 1 left of the paving joint). The lab's "Distress map (LTPP)" view (`DistressMapCanvas`) draws
both lanes as one sheet with the fig. 137 symbols and the sheet 1-2 totals; the cross-section uses the same survey
rules (severity, straightedge, codes). Judgment calls, each a placeholder until checked against LTPP maps:

| What | Choice | Why |
|---|---|---|
| Fatigue severity | M once crack density reaches 0.08 m per 10 cm cell (a complete crocodile network at the 3B cell size), H once cracks pass 5 mm (spalling) or a pothole touches it | The manual's words are "few connecting cracks", "complete pattern", "spalled" |
| Fatigue occurrence | patches closer than 0.3 m are one area, rated at its worst severity, drawn as a rounded outline round it | "an area"; fig. 138 draws one outline per occurrence |
| Block area | the box the block cracks span, less fatigue, patches and potholes | Approximation of "the area divided into blocks" |
| Twins | a crack grown both ways from one start is one crack | The sim grows each crack as two |
| Labels | cracks under 0.6 m drawn and counted, not labelled | Legibility; the manual labels every distress |
| Not done | "adjacent random cracking within 0.3 m raises severity" | Needs a random-cracking test per crack |
| Not simulated | 10 shoving, 11 bleeding, 12 polished aggregate, 13 raveling, 15 pumping | The base shader draws polish and ravel, but the sim has no state for them |

Findings from the map: a 10 m section can never meet block cracking's 15 m occurrence rule (noted on the sheet);
straightedge rut depths include the broken surface of failed wheel paths (37 mm against the rut model's 25 mm cap)
and potholes under the straightedge (up to 89 mm), as a real straightedge would.

## T0: graphic standards (what the drawings follow, and where it comes from)

The drawings follow the LTPP manual (FHWA-HRT-13-092, 2014). What it sets for a drawing, page by page; the review
of our drawings against it is in ASPHALT_ROADMAP.md, T0.

| Rule | Source |
|---|---|
| Distresses drawn to scale at their location, labelled with number, a/b and severity ("4aH"); "s" beside well-sealed cracks | App. A p. 89 |
| Section width (lane extent) recorded in the comments on map sheet 1; lane from edge stripe to centreline stripe, extended to a joint, crack or edge within 0.3 m | p. 88, fig. 134 |
| Both wheel paths drawn and identified; location and width recorded on the map (0.76 m wide, 0.76 m and 2.9 m from the edge stripe by default) | p. 90, fig. 136 |
| Map symbols for asphalt; 9 rutting and 14 dropoff not drawn | fig. 137 |
| Map: distance along (m, feet on top) left to right in the direction of travel, offset 0-5 m (feet on the right), 0.5 m grid, comments line under each map | fig. 138; blank form p. 122 |
| Form header: section ID, date, raters, pavement temperature before and after, OWP, IWP, LW; Sheet and Section Summary boxes | Blank form p. 122; data sheets pp. 127-129 |
| Totals by L/M/H in the units each distress names; "0" entered for a distress not found | p. 90; data sheets 1-2 |
| Rutting by 1.2 m straightedge every 15.25 m per wheel path (SPS-3 only) | p. 91; data sheet 3 |
| Section figures: A-B cut on a key plan (dashed centreline with its symbol, edge stripe, shoulder hatched, "Traffic" arrow), labels on leaders, dimensions between arrows | figs. 1, 31, 34 |
| Figures in a plain sans; captions "FIGURE n" then the title | the manual's own figures |

Layered sections in the MEPDG texts (NCHRP 1-37A Part 3 ch. 3, figs. 3.3.2, 3.3.9) are photo-textured columns with
boxed labels; we keep the DIM's line-drawing style instead and borrow only their layer naming. Line weights, a
title block, scale bars and the projection of a section from its plan are ordinary drafting practice, not set by
the DIM; they are proposals (roadmap T0), not citations.

## Model 1: binder ageing, the NCHRP 973 Pavement Aging Model (proposal for review)

**Source:** Kim et al., NCHRP Research Report 973 (2021), "Long-Term Aging of Asphalt Mixtures for Performance
Testing and Prediction: Phase III Results", chapters 2, 4 and 5, Table 9 (`References/Asphalt/Long-Term Aging ...
Phase III Results .pdf`). It builds on NCHRP Report 871 (Phases I and II, same folder). Field-calibrated on cores
from 8 US states and Manitoba (LTPP SPS-8 sections, WesTrack, FHWA ALF, NCAT, MnROAD), with the oxidation
kinetics of Glaser et al. (2013). The report finds it predicts field ageing better than the MEPDG's Global Aging
System (R2 0.71 against 0.38 over all depths, fig. 34).

**What it predicts:** the binder's stiffness, log |G\*| at 64 C and 10 rad/s (kPa), at any age t and depth z.
Higher |G\*| is harder, more brittle binder.

**Equations (report numbering):**

1. Surface kinetics, integrated hour by hour over the surface temperature T (K), log |G\*| carried as the state
   from one hour to the next (fig. 17):
   log|G\*|kin = log|G\*|0 + M [ (1 - kc/kf)(1 - e^(-kf t)) + kc t ]   (1), t in days
   kf = Af exp(-Eaf / RT), kc = Ac exp(-Eac / RT)   (2), (3)
   Af = 1.25e13 /day, Eaf = 95.04 kJ/mol, Ac = 3.68e7 /day, Eac = 62.21 kJ/mol, R = 0.008314 kJ/mol K (universal).
   **Misprint found:** NCHRP 973 Tables 1 and 9 print Af = 1.25 x 10^3; NCHRP 871 Table 16 (where the constants were
   fitted) gives 1.25 x 10^13 for every mixture. With 10^3 the fast reaction would be ~10^9 times slower than the
   constant one and nothing ages; with 10^13, at 95 C kf = 0.41 /day and kc = 0.055 /day, and 8 to 32 lab days raise
   log |G\*| by 1 to 2 x M, as the reports' ageing plots show. 871 labels A in s^-1, but its kinetics equation (and
   973's) take t in days; per day is the reading that matches the data.
   Two reactions: a fast one that runs out, and a slow constant one. Hours below 20 C add almost nothing.
2. Depth (z in cm), from the surface ageing:
   APt = (log|G\*|kin,t - log|G\*|0) / M,  APmax = (4.5 - log|G\*|0) / M,  N = 0.477 exp(-0.226 AP(t=10 yr))
   log|G\*|t,z = log|G\*|0 + M ((0.916 z + APmax) / (z + 1)) (1 - exp(-N APt))   (22)
   At the surface it heads for log |G\*| = 4.5; deep down for 0.916 M above the start. The gradient with depth
   (oxygen reaching less far, UV at the top) comes out of this equation.
3. Asphalt content off the Superpave optimum: x (1 - 0.149 %ACdev)   (23). We take the optimum (factor 1).

**Inputs:**

- log |G\*|0 and M, the binder's: from its high performance grade (HPG), the report's least accurate route but the
  one that needs no lab tests: log|G\*|0 = 6.552 / (1 + (HPG / 107.167)^-4.068)   (26),
  M = 0.94 / (1 + (HPG / 82.68)^7.96)   (27). PG 64-22: log |G\*|0 = 0.72 (5.2 kPa), M = 0.83 (eq. 28 agrees: 0.82).
  The binder grade becomes a build-up input (on the asphalt layer).
- The surface temperature through the year, built from a small climate table instead of hourly records (the
  report used hourly EICM temperatures from MERRA-2 weather):
  - Climate: 12 monthly normals of the mean daily high and low air temperature, and the latitude. NOAA 1991-2020
    normals (www.ncei.noaa.gov, normals-monthly); later the LTPP section's own weather.
  - Pavement temperature from air temperature: the LTPP models of FHWA-RD-97-103 (Mohseni 1998, from 30 LTPP
    seasonal monitoring sites; `fhwa_1998_rd-97-103_ltpp_pavement_temperature_models.pdf`), H = depth in mm:
    high Tpav = 54.32 + 0.78 Tair - 0.0025 Lat^2 - 15.14 log10(H + 25)  (eq. 8, R2 76 %, RMSE 3.0 C)
    low  Tpav = -1.56 + 0.72 Tair - 0.004 Lat^2 + 6.26 log10(H + 25)    (eq. 7, R2 96 %, RMSE 2.1 C)
    They were fitted to monthly high (May-Sep) and low (Nov-Mar) temperatures at 25-275 mm; we apply them to each
    day's normal high and low at the surface (H = 0): a stated extrapolation.
  - The hours between: a daily cycle, coldest at 06:00, hottest at 15:00 (Pomerantz 2000: the pavement peaks at
    least an hour after the sun), half-cosines between. An assumption, labelled as one. Hours below 20 C are
    skipped (NCHRP 973: they add no measurable ageing).

**What it drives, in plan and section:**

- Section: binder stiffness through the asphalt layer, drawn as a gradient (hardest at the top), each year.
- Plan: the surface colour as a parameter, its albedo (solar reflectance, ASTM E1918). Pomerantz et al. 2000
  (LBNL-43442, `pomerantz_2000_lbnl-43442_pavement_albedo.pdf`, fig. 1): fresh asphalt 0.04-0.05; over 5 years
  0.12 +- 0.03, never over ~0.16; rising fast for ~4 years then flat. Causes named: binder wearing off the stones,
  the binder lightening as it oxidises, dirt. Bounded by the aggregate's albedo (0.10-0.28 for their stones).
  Proposal: albedo = a_fresh + (a_limit - a_fresh)(1 - exp(-p / p0)), p = the model's surface ageing
  (1 - exp(-N APt)); a_fresh = 0.04 (measured); a_limit and p0 fitted to fig. 1 in the Bay Area climate (Concord
  normals): about 0.13 and 0.15, giving 0.08 at 1 year, 0.11 at 3, 0.12 at 5 and 0.13 at 10 (0.127; a least-squares fit to 0.08 / 0.11 / 0.12 / 0.12 would give 0.123 and 0.125 instead). A two-number calibration
  against measured data, labelled as such. The grey drawn is the albedo as a linear reflectance.
- Later models: thermal cracking (a stiffer, more brittle layer) and fatigue, through NCHRP 973 chapter 6
  (the AMAC model: binder |G\*| to mixture properties), read when those models start.

**Chain run (docs/asphalt_checks/binder_ageing_chain.py, PG 64-22, NOAA normals), log |G\*| kPa, start 0.72:**

| Year | Burlington VT surface | at 2 cm | Concord CA surface | at 2 cm |
|---|---|---|---|---|
| 1 | 0.96 | 0.83 | 1.05 | 0.87 |
| 5 | 1.75 | 1.20 | 1.97 | 1.30 |
| 10 | 2.47 | 1.54 | 2.74 | 1.66 |
| 20 | 3.38 | 1.96 | 3.65 | 2.09 |

Burlington's surface spends 4,400 h a year above 20 C, Concord's 5,600; the hotter site ages faster, the surface
heads for 4.5, and 2 cm at 10 years (1.5-1.7) sits in the 1-3 range of the report's field cores (figs. 35-39).

**Checks before it is trusted:** the equations reproduce the report's numbers (Table 1 constants, eq. 26-28 for a
known HPG, the surface saturating at 4.5 and the deep value at 0.916 M); its depth profiles have the shape of
figs. 35-39 for a site of similar climate; ageing stalls in cold years and runs in hot ones.

**Not in it:** RAP, warm mix and polymer-modified binders (the report's outliers); air voids (found
insignificant); UV beyond what the depth calibration absorbs.

## Model 1b: the surface made of what the mix is made of (proposal for review; T2 step 6b)

**Why:** Model 1 gives one number, the albedo. Drawing the plan from it needs a texture, and a texture set by eye
(procedural noise, or a picture) is not data. Here the surface is composed from the mix itself: binder and
aggregate in the volumes the mix design measured, stones sized by the measured gradation, each with its measured
albedo. The mean albedo then comes out of the composition, and the plan and the section are two slices of one
3D mix. Like Substance Designer, the texture is computed; unlike it, every distribution is a measured one, and
the random seed only says where each stone lands.

**Sources (References/Asphalt):**
- The mix: MnROAD cell 18, wear course (4th lift, 38 mm), as built (Mn/DOT 97-06, Table 3.5): 100 / 99 / 93 / 84
  / 67 / 55 / 43 / 25 / 9 / 4.6 % passing 19 / 16 / 12.5 / 9.0 / 4.75 / 2.0 / 1.0 / 0.45 / 0.25 / 0.075 mm, 5.8 %
  asphalt, 3.2 % air voids, VMA 15.3 %. AC-20 (PG 64-22, the build-up's binder); the same cell as the build-up's
  cold strength (Li & Marasteanu Table 4). Aggregate: 90 % partially crushed Crow River gravel, 10 % crushed
  granite (97-06 Table 2.1). A 12.5 mm mix in FHWA-RD-98-087's terms (first sieve retaining over 10 %: 9.0 mm);
  its 2.0 mm value (55 %) sits at the top of the Superpave 2.36 mm band (28-58 %): a Marshall-era fine mix.
- Albedos: Pomerantz et al. 2000, Table 1: binder 0.05; aggregates 0.10-0.28; a chip seal (stones as exposed as
  a surface gets) reflects 0.67 +- 0.11 of its aggregate's albedo. Fig. 1: pavement albedo against age.
- Surface ageing p: Model 1.

**The model:**
1. Volumes: aggregate 1 - VMA = 84.7 %, effective binder VMA - air = 12.1 %, air 3.2 % (Pomerantz p. 3: about
   85 / 15).
2. Stones: the aggregate retained on each sieve from 2.0 mm up, one class per sieve pair (diameter the geometric
   mean of its sieves), its share of the aggregate volume from the gradation: 1 / 6 / 9 / 17 / 12 % for 16-19 /
   12.5-16 / 9-12.5 / 4.75-9 / 2-4.75 mm, so stones are 38.1 % of the mix volume. Finer aggregate is part of the
   mastic (binder + fines + air) and is drawn as the mastic's area average.
3. The 3D field: stones as spheres at random positions (a Boolean model: overlaps allowed), with intensities set
   so their union is exactly 38.1 % of the volume (sum lambda_i v_i = -ln(1 - 0.381)). Any plane through it shows
   stones over the volume fraction of its area (Delesse's principle) and cuts of mean diameter pi/4 d. The plan is
   the plane z = 0; the section A-B is the vertical plane at the cut. Scrubbing the cut moves through the same
   stones, and a stone cut at the surface line appears in both.
4. Albedo of each part: binder 0.05; aggregate a_agg, the rock's measured albedo; exposed aggregate shows a_agg,
   covered aggregate shows the binder. As the surface ages the binder wears off the aggregate (Pomerantz names
   this as the main cause), up to a chip seal's 0.67 a_agg:
   albedo = 0.05 + (0.67 a_agg - 0.05)(1 - e^(-p / p0)),
   and the share of the aggregate area that shows is (albedo - 0.05) / ((a_agg - 0.05) x 0.847). Each stone gets a
   random threshold and shows once that share passes it, so the exposed area is the model's at every year.
5. a_agg for cell 18 (option A, zack): no measured albedo for Crow River gravel; Pomerantz's rows of the same rock
   types stand in: river pebbles 0.21, granite 0.26-0.28, blended 90 / 10: 0.216. Ceiling 0.145 +- 0.024.
   **One calibrated number left:** p0, how fast the binder wears off against the surface ageing.

**Check run (docs/asphalt_checks/surface_composition.py):** volumes 84.7 / 12.1 / 3.2 %; a 0.5 m random plane
covers 37.4 % with stones (38.1 % expected) and its cuts average 0.79 d per class, as theory says (pi / 4); a 10 m
section through 76 mm of asphalt cuts about 27,000 stones (cheap to draw each time the cut moves). p0 = 0.26 fits
Pomerantz fig. 1 in Concord with an rms of 0.007: 0.077 / 0.105 / 0.118 / 0.133 at 1 / 3 / 5 / 10 years (his
0.08 / 0.11 / 0.12 / 0.12); Burlington 0.071 / 0.097 / 0.112 / 0.129. Model 1's two fitted numbers (limit 0.13,
p0 0.15) become one (p0), the limit now coming from the chip-seal measurement.

**Assumptions, stated:** spheres (aggregate shape: Gap); overlaps allowed (a hard-core packing would be the next
refinement; the volume and the Delesse fraction are exact either way); the surface is a flat plane through the
field (macrotexture, the stone tops standing proud: Wanted, for the height map); air voids drawn as binder (pore
albedo: Gap); exposure tied to the surface ageing (traffic wear is T4's); one albedo per rock type borrowed from
Pomerantz's California rocks.

**Gaps (left out until sourced):** binder lightening as it oxidises (Pomerantz names it, no number); aggregate
weathering (rock oxidises too: iron staining, feldspar to clay); stone colour (albedo is broadband; the plan stays
neutral grey); dirt and oil.

**Later, same method:** the base from its gradation (Class 6sp, Mn/ROAD aggregate profile 1996, Table 1), the
subgrade from its soil class; the LTPP section's own gradation (AG04) and aggregate when InfoPave is back.

**Scope change this needs:** "the mix's microstructure and stones" moves from *not studied* to studied, for the
drawing (the crack models still don't use it).

### Model 1b, second pass (Nov 27): packing, shape, macrotexture, what drives the albedo

**What drives the greying: wear, not oxidation.** "Albedo change mechanism of asphalt concrete surfaces",
Transportation Research Record 2676 (2022), pp. 763-772, doi 10.1177/03611981221082567 (abstract read; full text
paywalled, not filed): asphalt mixes aged in the lab by several methods kept an albedo of about 0.05 however much
they aged; an abrasion procedure that removes the surface binder reproduced the field rise on four field cores.
So **binder lightening is measured to be negligible** (the gap closes: binder 0.05, constant), and the exposed
aggregate grows with **wear** (traffic and weather), not with oxidation. Model 1's albedo and Model 1b as written
drive exposure by the surface ageing p (oxidation): **proposed change: drive it by age now and by traffic once
T4 exists.** The stiffness gradient (Model 1) is unaffected.

**Field data by aggregate colour.** NCAT Report 19-09, "Quantifying Pavement Albedo" (2019; filed): asphalt
sites in seven central and eastern US states, under 1 to over 30 years old; albedo rises and approaches a steady
value; fitted (fig. 97, recalibrated): albedo = (0.0001 CLR + 0.0033) ln(age) + (0.0001 CLR + 0.0812), CLR the
coarse aggregate's grayscale on 0-255 (measured on a core photo against a printed grey card, appendix); model
against field: mean difference 0.008, sd 0.029. Pomerantz's California curve (0.08 / 0.11 / 0.12 / 0.12) lies
inside NCAT's band for mid-grey aggregates (CLR 110-160: 0.092-0.097 / 0.108-0.118 / 0.115-0.128 /
0.125-0.142): two independent field sets agree. A log in age has no fresh value (age 0) and no ceiling, so it is a
calibration target for the exposure, not the model. Cell 18's Crow River gravel has no measured CLR: a Gap
(a photo of a MnROAD core against a grey card would close it).

**Packing: settle the stones with a physics engine.** Random placement can't reach the mix's stone volume
without overlaps: random sequential addition of equal spheres jams at about 38 %, exactly cell 18's coarse
fraction. Asphalt microstructure studies pack with discrete elements or a physics engine (e.g. Wan, García,
Hernández, "manufacture asphalt concrete virtually with a physics engine"; Xu, J. Mechanics, polyhedral
generation and packing; not yet read). Proposal: an offline bake (a tool, like the section bakes): drop the
stones of the measured gradation, largest first, as low-poly convex rigid bodies into a periodic box in Jolt
(already the game's physics), let them settle, compact (press and shake) until the coarse volume fraction is the
mix's 38 %, then place the 2-4.75 mm class in the remaining space; store the stones (centre, rotation, shape,
size) as a resource. A 0.2 x 0.2 m tile, 40 mm deep, holds about 16,000 stones (minutes, once per mix and seed),
repeated across the section (at the plan's 4.9 mm pixels the repeat is not visible; the section at 1:1 shows a
0.2 m period). Plan and section read the same resource, so they agree stone for stone.

**Shape: low-poly convex polyhedra, as data allows.** In hand: the share of crushed particles (Mn/DOT 97-06,
Table 2.1: Crow River coarse 61.2 % crushed, granite CA-50 100 %): crushed stones as angular hulls with few faces,
uncrushed river gravel as rounded hulls with more; Superpave's flat-and-elongated limit (FHWA-RD-98-087: at most
10 % beyond 5:1). Wanted: measured shape distributions (FHWA AIMS2, HIF-11-030, ch. 3: sphericity, angularity and
form for crushed gravel, limestone and granite; the FHWA page returned a server error on Nov 27).

**Macrotexture is the stones.** Yes: the surface is the top of the settled stones, with the mastic (binder,
fines, air) filled between them to the level its volume sets, not a flat cut. The height map comes from it, and
its mean profile depth becomes a **check**, not an input: FHWA-HRT-25-100 (2025, filed) eq. 1, MPD = 1.03 +
0.224 Type + 0.0034 Cu - 0.0050 P8 - 0.0105 P200 - 0.0049 VFA (field data, seven States), gives 0.35 mm for cell
18 (Cu 11.1, P8 57.3 %, P200 4.6 %, VFA 79.1 %); VTRC 23-R15 (2023, filed) measured 0.39-0.49 mm on Virginia
dense-graded surfaces. Exposure then has a place to happen: the binder film wears off the stone tops first.

### Model 1b, third pass (Nov 27): what each topic does to the albedo; the packing prototype

**Which sources do what.** Every number is sourced, but sources play three roles:
- *Inputs* (what the surface is made of): the mix (MnROAD cell 18, Mn/DOT 97-06), the component albedos
  (Pomerantz Table 1: binder 0.05, aggregates 0.10-0.28), the stone shapes and packing rules (Xu 2010).
- *Mechanism* (why it changes): binder wears off the stones by abrasion, oxidation alone does not lighten it
  (TRR 2022); ageing exposes minerals, cracks darken by shadow, seals stay dark, patches look fresh (Herold &
  Roberts 2005).
- *Targets* (what the result must reproduce): pavement albedo against age measured in the field (Pomerantz fig.
  1, California; NCAT 19-09, seven central and eastern states, by aggregate colour); mean profile depth
  (FHWA-HRT-25-100, VTRC 23-R15). NCAT's equation is a regression through its field data, not a mechanism: it
  calibrates and checks the model, it isn't the model.

**Every topic that changes the surface changes the albedo** (zack): the plan is an area-weighted sum of what lies
on it, each with its reflectance.

| Topic | What it does to the surface | Source so far |
|---|---|---|
| T2 binder ageing | Oxidation: no measurable albedo change (0.05) | TRR 2022 |
| T4 traffic | Abrasion strips binder off the stone tops, wheel paths first | TRR 2022 (mechanism), Pomerantz, NCAT (totals); rate per pass wanted |
| Climate | Weathering wears binder; wet surfaces darker; winter sand and salt | NCAT names it; numbers wanted |
| T3, T4 cracks | Dark by shadow (up to 7-8 % at high severity), expose fresher binder | Herold & Roberts |
| T5 potholes | Exposed base, standing water | Wanted |
| T6 repairs | Overlay and patch: fresh (0.05); crack seal about 5 %; chip seal brighter | Pomerantz, Herold & Roberts |
| The mix | Stone sizes, rock albedo, share exposed | Cell 18; Pomerantz; Xu |

Until T4 exists, age stands in for wear (one rate, calibrated on the field targets).

**Packing prototype** (`docs/asphalt_checks/stone_packing.py`): Xu stones (convex, 4-10 faces, Lmax/Lmin <= 5;
none beyond Superpave's 5:1 flat-and-elongated limit, 7 % beyond 3:1), packed largest first with Xu's
smaller-stone fallback into a 100 x 100 mm tile of cell 18's 38 mm wear course, periodic across. Learned from the
volumetrics: the stones fill only 38 % of the mix, below any settled packing (~55-60 %), so they float in the
mastic and **no physics settling is needed** in the bulk. Learned from the sim's grids: random tries jam at 24 %;
a voxel map of free space (0.5 mm), shrunk by each stone's half size, proposes only positions with room, and the
exact separating-axis test still decides (speed only, not the result). The roller turns stones near the surface
onto their most upward face and pushes them against it (a convex body pressed by a plate rests on a face).
Results: 7,333 stones, **38.5 % stone volume (mix 38.1 %)**, every size class at its share; Delesse: averaged
vertical cuts 38.7 % (sd 1.0 per cut); stone share by depth 27 % in the top 4 mm (the roller's wall effect), about
40 % below; stone tops reach the surface over 14 % of the plan. 900 s in Python, once per mix and seed (a compiled
bake would be far faster). **Not yet a check:** the mean profile depth depends on how far the mastic sits below
the stone tops, which nothing here predicts: 0.45-0.6 mm gives 0.35-0.49 mm (FHWA-HRT-25-100 and VTRC 23-R15).
Until a source sets that level (binder film and mastic at the surface), MPD calibrates it and the albedo targets
check it. Also wanted: a source for how compaction orients stones near the surface (CT studies).

### Model 1b, fourth pass (Nov 27): from a tile to the road; exposure from the packed stones

**Scale: a tile stands for the mix if it holds enough of every stone size.** Studies of asphalt's representative
volume put it at about 50-60 mm for dense-graded Superpave mixes (60 mm for a 12.5 mm mix), roughly 4-5 times the
nominal size (search summaries; Romero & Masad 2001 and Kim et al. 2009 to read). Our check: a 50 mm tile (seed 7)
against the 100 mm tile (seed 1). The exposure curve agrees within about a point of stone share up to 1.5 mm of
wear; the 50 mm tile overshoots on the largest stones (one 17 mm stone is 341 % of that class's share in so small a
tile: 40.3 % stone instead of 38.1 %), the 100 mm tile holds three (114 %). So 50 mm is the smallest that works,
100 mm is comfortable. Per-cut scatter falls with size as expected (Delesse sd 2.3 % at 50 mm, 1.0 % at 100 mm).

**From the tile to a road, without repeats:** periodic copies of one tile repeat every 100 mm, invisible in the
plan at 4.9 mm pixels but visible in the section at full scale. The graphics answer is Wang tiles (Cohen et al.,
SIGGRAPH 2003: a small set of tiles with coloured edges, laid at random with matching edges, tiles the plane
non-periodically; they fill tiles with Poisson distributions and 3D geometry) or corner tiles (Lagae & Dutré, better
for Poisson-disk distributions, which is what stone centres are). Proposal: pack a set of tiles (for Wang tiles
with two edge colours each way, 16) so that the stones crossing each edge colour are shared, then tile the road at
random from them. Packing cost: 16 tiles, once per mix. Variation at the road scale (wheel paths, wear, repairs)
does not come from the tiles: it comes from the topics, as a field the sim already carries over the road (traffic
wears the wheel paths deeper, so more stone shows there). Two scales: the mix in the tile (mm), the state in the
sim (cm to m).

**Exposure from the packed stones** (`docs/asphalt_checks/surface_exposure.py`): the surface wears to a depth w;
a stone shows where its top is above the worn level and it still reaches below it (one entirely above has
ravelled). Share of stone showing A(w), 100 mm tile: 14 % once the binder film is off (0.1 mm), 23 % at 0.5 mm,
32 % at 1 mm, 42 % at 2 mm; albedo = 0.05 + (a_agg - 0.05) A. Two independent data sets meet here: the MPD
calibration puts the mastic about 0.5 mm below the stone tops as built, where 23 % of the plan is stone under its
binder film (microns thick: 6-10 um by the mix-design rule, 0.5-2.4 um measured in one study); once the film wears,
the albedo is 0.088, against Pomerantz's 0.08 and NCAT's 0.09-0.10 at one year, with nothing fitted to albedo.
After that, matching Pomerantz needs about 0.75 mm more mastic wear by year 3 and 1.3 mm by year 5, then little;
NCAT's continued rise (0.12-0.14 at 10 years) needs about 3 mm by year 10. Whether those wear depths are right needs
measured surface wear rates (Wanted; T4's traffic). A stand-in mechanism for the flattening, not sourced: once the
stone tops carry the tyres they shield the mastic between them.

**Stone orientation near the surface:** CT studies find compaction orients stones perpendicular to its direction
(gyratory), slab rolling mimics field orientation better than gyratory compaction (Airey and Collop), and the
voids are higher at mid-depth than near the surface (search summaries; papers not yet read). Consistent with the
face-down roller and with fewer stones in the top 4 mm (27 %); quantitative orientation data still Wanted.

**Corner-tile road** (`docs/asphalt_checks/corner_tiles.py`; Lagae 2007): two corner colours at random on the road's
100 mm lattice; 16 tiles; 2 corner patches, 8 edge strips and 16 interiors, each packed once and checked against
every part it can meet, so any colouring assembles without overlaps. Seams are 22 mm half-wide: a stone reaching
further is redrawn (4.5 % of the 16-19 mm class, 0.5 % of the 12.5-16 mm, the most elongated). Two lessons on the
way: (1) a part must count the stone volume actually inside its region, neighbours' spill included, not its own
stones by centre (else 39.9 % overall); (2) size classes must go largest first across the whole set, not part by
part (else 36-37 % within 25 mm of a seam and 40-43 % mid-tile). Result, random 4 x 4 road (400 x 400 mm, 55,200
stones in the set, 17 min on 4 cores): **no point in two stones (of 400,000); 38.5 % stone (mix 38.1 %), 37.5-39.2 %
per tile; mid-tile 38.1 %**. Left: about 40 % within 15 mm of a seam line and a narrow dip to 34-35 % where strips
meet interiors (22 mm off the seam), every 100 mm; about 0.002 of albedo, below what the plan can show. A long
section crosses the seams without a visible join. Next refinement if needed: interleave strips and interiors in
two rounds within each class.

**Stone orientation under rolling** (Iwama 2009 thesis, ch. 2, reviewing Hunter et al. 2004, Airey et al. 2006,
Tashman et al. 2001): mould compaction (gyratory, vibratory) orients the aggregate; roller compaction gives random
particle orientation and resembles field cores, which are more random than gyratory specimens whatever the rolling
pattern. So the bulk stays randomly oriented in the model; the roller acts at the surface, where stones lie on a
face (mechanics of a plate pressing a convex body; no measurement of that layer's orientation found).

**The fresh surface** (zack): mastic covers every stone and the surface follows the stones below. Drawn as: the
highest stone point in each column plus a mastic film, never below the mastic level 0.5 mm under the tops (set from
the measured MPD); its MPD along the sections is 0.49 mm (Virginia dense-graded 0.39-0.49 mm; FHWA eq. 0.35).
Film thickness: no source for the mastic skin (binder films are microns); drawn 0.1 mm so it shows.

**Stone shape against measurement** (FHWA AIMS2, HIF-11-030, filed): AIMS sphericity cbrt(d_s d_i / d_l^2) of 3,000
Xu stones: mean 0.70 (10-90 %: 0.60-0.80); 6.8 % beyond 3:1. Measured: crushed gravel 0.68-0.70 and 0.6-3.8 %;
granite 0.60-0.68 and 5.2-9.7 %. Cell 18 is 90 % gravel (61 % of its coarse part crushed): the sphericity matches,
the share beyond 3:1 is a little high; a check to tighten (e.g. a lower S_max for the gravel), not a calibration.

**Where the bake runs (decided with zack, Nov 28):** offline, in Python (numpy), writing the packed tiles as a
resource the game loads; not in GDScript, which would be far slower for 16 tiles of thousands of stones each. It
only runs when the mix changes, like the section bakes. What could haunt us later, and the answer: (1) a Python
dependency to rebake (the repo already has Python tools; numpy only); (2) a second implementation if the game ever
needs to pack at run time (then port the core to a GDExtension; the format stays); (3) the file format, kept simple
and documented (per stone: tile, class, vertex list), so either side can change.

**Rock weathering and dirt: still Gaps.** No measurement for asphalt aggregate found. The nearest are concrete
studies (Levinson and Akbari, LBNL: simulated weathering, soiling and abrasion changed concrete albedo by about
-0.06, -0.05 and -0.19), which are not our material and are not used. NCAT names winter maintenance (sand, salt)
as a possible factor, without numbers.

## Model 2: thermal cracking (proposal for review; T3)

**Status: written up; checked in Python (`docs/asphalt_checks/thermal_cracking_chain.py`, results below; Appendix HH read and second run done Nov 28: proposal at the end of the runs); no code.**

**Decisions (zack, Nov 27):** (1) daily temperatures: the sim is not about one place, so take a representative
cold climate and keep it: the NOAA GHCN-Daily record of the default climate's own station, Burlington VT
(USW00014742), 1991-2020, the same station and period as the normals T2 uses (its monthly means are within 0.7 C
of them); Minneapolis (USW00014922, next to MnROAD) only for the MnROAD timing check. Both filed in
`docs/asphalt_checks/data/`. (2) Strength: the TSRST fracture stress, 2.92 MPa, as proposed; one owner (T3), and
T1's slip length takes it when T3 codes. Every number quoted is from
the report named next to it; "derived" marks our own algebra on a sourced equation; gaps are listed at the end.

### Sources, and what each gives

| Source (References/Asphalt) | Read for | What T3 takes |
|---|---|---|
| Li, Marasteanu, Dai, Lukanen 2005 (`li_marasteanu_2005_...`) | all | Frictional constraint model, eqs. 2 and 4; Jones's alpha, eq. 3; MnROAD cells 18, 21, 22 (Tables 1, 2, 4, 5); TCMODEL predicted no cracking there (Table 3) |
| Marasteanu et al. 2007, Mn/DOT 2007-43, "Investigation of Low Temperature Cracking in Asphalt Pavements", pooled fund study (`mndot_2007-43_...`, filed this thread) | ch. 2 (TC model, alpha), ch. 3-6 (mixes, IDT, TSRST, dilatometry), ch. 9 (TCMODEL against field) | TCMODEL as implemented (eqs. 22-40); a measured low-temperature data set for a PG 64-22 mix; MnROAD field cores; TCMODEL's field record |
| Von Quintus et al. 2024, MassDOT 24-067, Pavement ME calibration phase III (`massdot_2024_...`, filed) | ch. 5.1 | The current transverse cracking equations and the 2018 global calibration (eqs. 12-17) |
| Kim et al. 2021, NCHRP 973, ch. 6 (`Long-Term Aging ... Phase III ...`) | ch. 6 in full | AMAC: binder log abs(G\*) change to a shift of the mix's modulus master curve (eqs. 37, 51) |
| Chen et al. 2022 (`chen_...`) | all | Halving of spacing, eqs. 14-15 (mean = 3/4 of the largest uncracked spacing); shear-lag stress, eq. 7; measured asphalt alpha 15-22 x 10^-6/C (Table 2) |
| Bohn et al. 2005; Shorlin et al. 1999 | all | Cracks one at a time, each dividing a domain near its middle, meeting older cracks at 90 deg; spacing proportional to thickness, larger on a slipperier base |
| FHWA-HRT-16-084 (2019), LTPP environmental factors (`fhwa_2019_...`, filed) | ch. 1 | Mechanisms named (cold events, repeated cycles with oxidation, long-term shrinkage); widths grow over time; no rates |
| AASHTO, MEPDG Manual of Practice, 2008 interim edition (`AASHTO08.pdf`, filed by zack) | 5.2.4 | TCMODEL's equations from the primary text (5-11a to 5-11e), kt by input level, standard errors (5-12) |
| Ali 2005, NRC Canada RR-216 (`20377776.pdf`); Schwartz and Carvalho 2007, Maryland SHA vol. 2 (`MDSHA...pdf`), filed by zack | TC model sections | The ft per 500 ft unit and the 50 % ceiling; TCMODEL does not age the mix (RR-216 p. 43: field ageing "will be incorporated"); level 3 creep and strength come from regressions on Va, VFA, Pen77 and A |

### What it predicts

When and where transverse cracks open in a winter, how far down they go, their spacing as the road ages, and the
seasonal opening of each crack. Not the LTPP severity growth over the years (Gap, below).

### How the sources disagree, and the choice proposed

**The MEPDG thermal cracking model (TCMODEL)** (Hiltunen and Roque 1994, as restated in Mn/DOT 2007-43 ch. 2 and
MassDOT 24-067 ch. 5.1, and in the AASHTO 2008 Manual of Practice, section 5.2.4; NCHRP 1-37A Appendix HH, with
the calibration and the level 3 creep and strength regressions, is still Wanted):
1. Thermal stress: the mix's coefficient of contraction (Jones et al. 1968, Mn/DOT eq. 22:
   alpha_mix = (VMA B_AC + V_agg B_agg) / (3 x 100), B_AC = 3.45 x 10^-4 /C volumetric for every binder),
   creep compliance from IDT tests at -20, -10 and 0 C fitted to a master curve (eqs. 24-27), converted to a
   relaxation modulus (eqs. 28-29), and the 1D hereditary integral solved by the Soules recursion (eqs. 30-32).
2. Crack growth: K_I = sigma (0.45 + 1.99 C0^0.56) (eq. 33), Paris law Delta C = A Delta K^n per daily cycle
   (eqs. 34-35), n = 0.8 (1 + 1/m) (eq. 38), A = 10^(kt beta_t (4.389 - 2.52 log(E sigma_m n))) (MassDOT eq. 15).
   The layer is split in four sublayers and a crack crosses at most one per day, so four severe days make one
   full-depth crack (Li and Marasteanu p. 4).
3. Amount: TC = beta_t1 N(log(C_d / h_ac) / sigma_d) (MassDOT eq. 17), sigma_d = 0.769, beta_t1 = 400.
   **The units, checked by arithmetic:** a crack is counted only at full depth, where N(0) = 0.5, so the model
   gives at most 200 of beta_t1's 400. Mn/DOT 2007-43 says the output is ft per 500 ft and that the model "does not
   predict more than 50 % of the total possible amount" with a minimum spacing of 15 ft: 400 ft per 500 ft is a
   full 12 ft lane crack every 15 ft, so beta_t1 is in ft per 500 ft. MassDOT and the Missouri report label TC ft/mi
   with the same 400. **Settled by the sources zack added:** NRC Canada RR-216 (Ali 2005, p. 22) and the Maryland
   SHA evaluation (Schwartz and Carvalho 2007, eq. 31) both give C_f in ft per 500 ft, "a maximum crack length of
   400 ft in every 500 ft, ... a crack across a lane width of 12 feet spaced at 15 feet", of which "the model can
   only predict 50 %". The 2008 Manual of Practice (eq. 5-11e) prints the output in ft/mi, a reporting unit.
4. Calibration has moved: k = 10,000 and beta = 353.5 (Mn/DOT 2007-43 ch. 2, restating the 2004 guide); a level
   factor 1.0 / 6.0 (version 0.964, Mn/DOT ch. 9); kt = 5.0 / 1.5 / 3.0 for input levels 1 / 2 / 3, beta_t1 = 400,
   sigma_d = 0.769 (**2008 Manual of Practice, eqs. 5-11a to 5-11e**, the primary text, now filed);
   **2018 global: kt = 3 x 10^-7 MAAT^4.0317 for MAAT < 57 F** (MassDOT eq. 16), added because the event-based
   model never predicted cracks in mild climates, where they occur (MassDOT p. 31). Burlington, MAAT 47.6 F from
   the NOAA normals: kt = 1.74.

Its record: at level 3 it predicted **no** cracking in MnROAD cells 18, 21 and 22, which cracked at 4.8-8.2 m
(Li and Marasteanu Tables 3, 5); in Mn/DOT 2007-43 (Table 9.1, version 0.964, ft per 500 ft) it was close on MnROAD 03 (192 against 182) and
34 (0-7 against 6), off by 2-4x on 33, capped below cell 19's observed 547, missed 35 and overpredicted three
other sections. The Mn/DOT authors call the Paris law step "the weakest link". **It gives an amount
(length per section), not positions, spacing or widths,** and it saturates at a 9 m spacing (15 ft at the 400
ceiling).

**The frictional constraint model** (Timm 2001 via Li and Marasteanu): a crack forms at once where the thermal stress
reaches the mix's strength; friction and cohesion on the base rebuild the stress over the slip length
Xc = sigma_t / (C/h + rho g tan phi) (eq. 4) from each free end; spacing 1.5 Xc. Against MnROAD it predicts
spacing about 2x too wide; the authors trace that to base properties measured warm (frozen cohesion is larger;
1.5-2x would match), and it doesn't tell the driving lane from the passing one.

**Proposed for the picture: TCMODEL's stress calculation (part 1, mechanics) with the frictional constraint
model's strength criterion and spacing. TCMODEL's Paris law, crack amount and calibration (parts 2-3) are left
out.** Reasons: the picture needs positions and spacing, which only the frictional model gives; MnROAD's cracks
formed mostly in one winter at -39 C (Li and Marasteanu p. 4), which a strength criterion describes and the
four-sublayer rule cannot; parts 2-3 depend on an empirical kt that changed four times. The TCMODEL amount stays
as a cross-check in the Python run (ft per 500 ft against our crack count), not as a driver. **zack's call.**

### Equations of the proposal

1. **Contraction coefficient, measured.** Mn/DOT 2007-43 dilatometry (eq. in ch. 6, from Bahia et al.):
   v = c_v + alpha_g (T - Tg) + R (alpha_l - alpha_g) ln(1 + exp((T - Tg)/R)),
   a two-slope strain-temperature curve: alpha_l above the glass transition Tg, alpha_g below. (The report's
   definitions after the equation in ch. 5 swap the two; its ch. 2 and ch. 7 text and every table put the larger
   coefficient, alpha_l, above Tg, as physics requires. We read it that way.) Jones's volumetric estimate
   (Li and Marasteanu eq. 3) is kept as a cross-check only: it is one number with no Tg.
2. **Creep compliance and relaxation of the unaged mix** (TCMODEL part 1, Mn/DOT eqs. 24-29): D(xi), xi = t / aT,
   from IDT creep at three temperatures; Prony series to E(xi).
3. **Ageing: AMAC** (NCHRP 973 eq. 51, Level 2): log aA = c (log abs(G\*)_aged - log abs(G\*)_STA), both at 64 C
   and 10 rad/s, **c = 1.71** (the universal value; per-mix c ran 1.00-2.43, Table 21). The aged mix at depth z and
   age t relaxes like the unaged mix at reduced time xi = t / (aT aA). Delta log abs(G\*) is exactly what T2 gives:
   `BinderAgeing.log_g(z, t) - log_g0` (PAM's log abs(G\*)_0 is the short-term-aged value, which AMAC's reference
   is). The temperature shift aT stays the unaged one (AMAC's stated assumption, p. 105).
4. **Thermal stress, fully restrained, through the depth** (Mn/DOT eqs. 30-32, Soules recursion):
   sigma_i(t) = e^(-Delta xi / lambda_i) sigma_i(t - Delta t) + Delta epsilon E_i (lambda_i / Delta xi)(1 - e^(-Delta xi / lambda_i)),
   sigma = sum sigma_i, Delta epsilon = alpha(T) Delta T, with T(z, hour) from T2's `PavementTemperature`.
5. **Initiation, by strength.** A crack forms in a segment when the stress at its middle reaches the strength:
   sigma(z, t) >= sigma_t at the surface. It goes down to the depth where sigma(z, t) falls below sigma_t (the
   colder, stiffer, more aged top cracks first; later events can deepen it). A crack at full depth is a transverse
   crack in the LTPP sense.
6. **Where: spacing by halving (derived, linking Li and Chen).** From a free end, friction builds the stress at
   C/h + rho g tan phi per metre (Li eq. 4), so in a segment of length L between two cracks the stress at its
   middle is at most (L/2)(C/h + rho g tan phi). A new crack forms at the middle (Bohn: nucleation near the
   domain's centre; Shorlin: in the middle of segments where the stress is highest) only if the restrained
   stress reaches sigma_t **and** L >= 2 Xc. Segments therefore end between Xc and 2 Xc long; halving from 2 Xc gives
   Chen's mean of 3/4 x 2 Xc = **1.5 Xc, the same factor Li and Marasteanu use**: the two papers agree.
   Order of cracking: cracks don't all appear in the first cold snap. Each segment gets its own strength, drawn
   from the measured scatter (IDT strength CV mostly 2-19 % on MnROAD cores, Mn/DOT Table 6.14: an assumption that
   specimen scatter stands for scatter along the road), so the weakest crack first and more follow as the binder
   ages and colder winters come. When C/h dominates (here 815 against 29 kPa/m), Xc ~ sigma_t h / C: spacing in
   proportion to thickness, as Bohn and Shorlin found in their layers.
7. **Seasonal opening (derived, a mechanics consequence of eq. 6; no field source yet).** A segment of length L
   between two cracks, cooled by Delta T below its stress-free state, closes its gap by the free shrinkage less
   what friction holds back: w = alpha Delta T L - (C/h + rho g tan phi) L^2 / (4E) for L/2 below the slip
   distance. For L = 4 m, alpha 2 x 10^-5, Delta T 40 C: w ~ 3.2 mm, the friction term about 0.2 micrometre. That is
   low severity at the coldest, and it closes in summer. It is not the permanent widening LTPP grades (Gap).

### Inputs, and where they come from

| Input | Value proposed (source) | Arrives from |
|---|---|---|
| Pavement temperature T(z, hour) | `PavementTemperature` (FHWA-RD-97-103 eqs. 7, 8) | T2, built |
| Binder log abs(G\*)(z, year) | `BinderAgeing.log_g()` | T2, built |
| **Daily air minimum, year by year** | NOAA GHCN-Daily for the site (or the LTPP section's weather) | **New input (climate), decided:** Burlington GHCN-Daily 1991-2020. The normals make the coldest surface -8.4 C, against -25.9 C for the unaged reference mix's TSRST fracture. Thermal cracking is set by the extremes (MnROAD: one -39 C winter). Needs a row in the shared quantities table, agreed in the hub |
| Contraction coefficient: Tg, alpha_g, alpha_l | PG 64-22 granite lab mix "64-22:U1:4:GR": Tg -27.9 C, alpha_g 10.95, alpha_l 33.20 x 10^-6 /C (Mn/DOT Table 6.19, cooling). For the AC-20 binder of the build-up: MnROAD cell 19 core: -15.3 C, 13.26, 38.60 (Table 6.22, one specimen) | New input on the asphalt layer |
| Unaged creep compliance (creep stiffness 1/D) | 64-22:U1:4:GR, Table 6.5, simple averages: 0 C 3.17 / 1.18 GPa, -12 C 10.24 / 5.55 GPa, -24 C 23.87 / 18.32 GPa at 60 / 500 s | New input on the asphalt layer (a master curve fitted to these six points: the Python check) |
| Strength sigma_t | Proposed: the TSRST fracture stress of the same mix, 2.82 and 3.02 MPa at -26.8 and -25.0 C, 10 C/h (Table 6.17): measured under restrained cooling, the load the model describes. IDT at 12.5 mm/min for comparison: 4.16 / 5.98 / 6.28 MPa at 0 / -12 / -24 C (Table 6.6) | Replaces the build-up's 2.27 MPa (cell 18 IDT at a slow rate, Li Table 4), which T1's slip length uses: **one owner for sigma_t, agreed in the hub** |
| Strength scatter | CV mostly 2-19 %, one 38 % (Mn/DOT Table 6.14, field cores) | Assumption, stated |
| h, rho, C, tan phi; Xc | build-up; `AsphaltSimState.slip_length()` (2.69 m now; 3.46 m with sigma_t 2.92 MPa) | T1, built |
| AMAC c | 1.71 (NCHRP 973, Level 2) | constant |

The reference mix (12.5 mm Superpave, PG 64-22, granite, 6.0 % binder, 4 % air) is not cell 18's Marshall mix;
it is the closest complete data set in hand to the build-up's binder grade. Cell 19's cores (AC-20, the
build-up's binder, aged about 12 years) give alpha and aged creep and strength for comparison, not an unaged curve.

### What it drives

- **Plan:** transverse cracks across each lane at the segment middles, appearing in the winters where they form;
  their opening drawn at the season shown (eq. 7). Paths still follow the crack-geometry rules already in the
  code (Bohn, Shorlin: 90 deg junctions).
- **Section:** at a cut crossing a crack, the crack from the surface down to its depth (eq. 5); full depth once
  through.
- **Distress map:** transverse cracks (ACP 6) counted and measured; severity stays low until widening has a source.

### Checks: the Python run (Nov 27; `docs/asphalt_checks/thermal_cracking_chain.py`, numpy only)

| # | Check | Result | Verdict |
|---|---|---|---|
| 1 | Master curve fitted to Table 6.5's six points: D = D0 + D1 xi^m, log aT quadratic (NCHRP 973 eq. 37 form) | rms 0.04 in log; m 0.49; glassy limit 1/D0 = 27 GPa (Hirsch's ~30 GPa) | Passes |
| 2 | Relaxation: the Soules / Prony route (the one code would use) against an exact solve from the compliance | Prony fit within 0.1 %; both give the same TSRST stress to 0.1 C | Passes (implementation) |
| 3 | **TSRST, 10 C/h from +5 C, with the measured two-slope alpha** | **Fracture at -20.7 C (measured -25.9 C); slope 0.39 MPa/C (measured 0.21)**. R 0.5-4 C changes it by under 0.5 C | **Fails by 5 C** |
| 3b | The same with one constant alpha | 18.6 x 10^-6/C (Li's Jones value): -25.4 C | Passes, but that alpha isn't this mix's measurement |
| 4 | Jones eq. 3 as Appendix HH applies it (eq. 2.1: B_AC 3.45 x 10^-4, aggregate "about two orders of magnitude less"), cell 18's wear-course VMA 15.3 % | 18.57 x 10^-6 /C (Li Table 1: 18.62) | **Passes: Li's value reconstructed** |
| 4b | TSRST with that alpha | -25.4 C (measured -25.9 C); slope 0.33 MPa/C (measured 0.21) | **Passes** on the fracture temperature; the slope is still steeper |
| 4c | MnROAD AC-20 cores at three ages, same binder and job mix (Mn/DOT 97-06) | Creep stiffness at -12 C, 60 s: cells 16 / 17 (Appendix HH Table A-1, cores for the 2001-03 calibration) 5.7 / 7.3 GPa; cell 19 (about 12 years, Mn/DOT 2007-43) 13.95 GPa; cell 18 resilient modulus at -18 C (about 3 years, Li) 16.76 GPa | Different labs and tests: no clean low-temperature ageing rate can be read off |
| 5 | Li and Marasteanu Table 4 | Xc 6.68 / 5.94 / 7.04 m (theirs 6.7 / 5.9 / 7.0) | Passes |
| 6 | Halving with strength scatter (CV 6.5 %), stress well over strength | Mean 1.35 Xc, CV 0.21, range 0.9-2.3 Xc | Near Li's 1.5 Xc; **scatter half the field's** (cell 18: CV 0.47) |
| 7 | **AMAC with T2's ageing, against aged cores** (MnROAD 19, about 12 years: 13.95 / 9.89 GPa at -12 C, 60 / 500 s) | The cores match a Delta log abs(G\*) of 0.25-0.4; T2 gives 0.7-2.0 in the top 4 cm at 12 years, which AMAC turns into 20-26 GPa | **Over-hardens** (different mix and climate, so a loose check, but by a wide margin) |
| 8 | TSRST fracture temperature as the binder ages (Burlington) | Surface -20.7 / -18.1 / -9.1 / -2.2 / +1.1 C at 0 / 1 / 5 / 10 / 20 years; 2 cm -20.7 / -15.4 / -11.6 / -6.7 C | Right direction, **implausible size** (fracture above 0 C) |
| 9 | The road, Burlington, 30 winters, default build-up | All 209 cracks per km (32 per 500 ft) in the 2nd winter (1992-93, surface -24.3 C), spacing 4.8 +- 0.9 m; then none new; depth 2-4 cm at first, the first full-depth cracks in 2006-07 | Shape plausible; no progression after the first event |
| 10 | No ageing | 1 crack per km in 30 winters | Ageing is what cracks the road (roadmap check: passes) |
| 11 | Monthly normals | Surface never below -8.8 C, yet 205 cracks by 1998-99: ageing alone breaks it | Implausible: a consequence of 7 |
| 12 | Colder site (Minneapolis) | 217 per km, 3rd winter; 98 full depth in 1995-96 | More and deeper cracks (roadmap check: passes) |
| 13 | Thicker layer (152 mm) | 105 per km, spacing 9.4 m, none full depth | Wider spacing (roadmap check: passes) |
| 14 | **MnROAD cell 18 timing** (200 mm, Minneapolis from 1994, our reference mix) | First cracks in **winter 1995-96**, as in the field; spacing 11.6 m (field 4.8 m); none full depth (6 cm of 20) | Timing passes; spacing 2.4x wide (Li's own finding); depth fails |
| - | TCMODEL's amount beside ours | Not run: crack growth needs the definitions of Delta K, E_HMA and the sublayer rule from Appendix HH (still Wanted) | Deferred |

**What the run says (first pass, before Appendix HH):** the mechanics chain is sound (master curve, Soules
recursion, Li's spacing and halving agree with their sources; the ageing, colder and thicker trends come out the
right way). Two inputs failed their data: the dilatometric alpha (TSRST 5 C off) and AMAC carried to low
temperature (over-hardening against aged cores). The halving rule saturates in one winter, with half the field's
spread, and cracks rarely reach full depth.

### Appendix HH (NCHRP 1-37A, Dec. 2003; filed Nov 28): what it settles

Read: main text (HH.1-34), Annex A ch. 2 (the model), 4 (recalibration), Annex B (2003 recalibration), Annex C
conclusions. The 2008 Manual's equations are the same.
1. **Alpha (eq. 2.1).** TCMODEL computes the mix's coefficient with Jones's volumetric relation, B_AC 3.45 x 10^-4
   for every binder, the aggregate "about two orders of magnitude less", and states that it gave "reasonably
   accurate predictions of thermal stresses and fracture temperatures measured in the TSRST" for four SHRP mixes
   (Lytton et al. 1993). That is exactly our checks 4 and 4b: it reconstructs Li's 18.6 x 10^-6 and puts the
   reference mix's TSRST fracture within 0.5 C. **The dilatometric alpha is not the quantity TCMODEL was
   calibrated with.** Proposed: alpha from eq. 2.1 (VMA from the mix design; for the build-up's mix, cell 18's
   wear course, 15.3 %: 18.6 x 10^-6 /C). No fitted number.
2. **Shift factors:** piecewise linear in ln aT between the test temperatures, extrapolated linearly (Annex A
   2.5.2.4), not the quadratic I borrowed from AMAC. To change in the next run.
3. **Strength:** TCMODEL uses the IDT strength at -10 C, 12.5 mm/min (0.5 in/min), as the undamaged strength at
   all temperatures, for the crack growth. The 2.92 MPa TSRST strength (your choice) stays for the initiation
   criterion; the two play different roles.
4. **Stress through the depth:** the same 1D Soules recursion at nodes every 2 in (we use 1 cm), from site
   weather records of daily minimum and maximum air temperature (the same input we now use). Actual historic
   temperatures gave better predictions than averaged climate files (Table A-4: mean error -9 against 16 ft per
   500 ft at level 1): your daily-record decision is the one the model's authors recommend.
5. **The crack amount model is about positions after all.** Annex A 2.5.5.3: potential crack sites sit at a
   uniform spacing S, each a small surface flaw; their depths spread lognormally along the road (material
   variability) around the computed mean depth C0, sigma 0.769 (in log10); a site counts as a crack once its depth
   passes the layer. The ceiling of 400 ft per 500 ft is one site per 15 ft (4.6 m), chosen because "below a certain
   crack spacing, insufficient friction exists to develop the stresses required to advance another crack": Li's
   argument. Our frictional spacing for the default build-up, 1.35 Xc = 4.7 m, lands on the same 15 ft.
6. **Progression comes from the Paris law and that spread:** each site's crack grows by Delta C = A Delta K^n per
   daily cooling cycle, at most one of four sublayers a day (0.5 in, then 1/6, 2/6, 3/6 of the rest), jumping to the
   sublayer bottom when the stress exceeds the strength; K = sigma_tip (0.45 + 1.99 C0^0.56); n = 0.8 (1 + 1/m);
   A = 10^(beta2 (4.389 - 2.52 log(k sigma_m n))), k = 10,000, beta2 = 5.0 (level 1, Annex B). Cracks appear winter
   after winter as more sites break through: the gradual increase the frictional halving lacked.
7. **Calibration history** (Annex A 4.3, Annex B): k 10,000, beta1 353.5, sigma 0.769, R2 0.88 on 35 sections
   (2001); then beta1 fixed at 400 and beta2 5.0 / 1.5 / 3.0 by level (2003). MnROAD AC-20 cells 16 and 17 were
   among the calibration sections (observed >= 200 ft per 500 ft; level 1 predicted 200 and 134).
8. **Ageing: TCMODEL has none.** It was calibrated on field-aged cores taken when the cracking was surveyed
   (Annex B: "greater than 10 years in service in some cases"); NRC RR-216 notes field ageing was to be added
   later. Its level 3 properties come from regressions on Va, VFA, Pen77 and the RTFO viscosity intercept
   (eqs. 8-10), not from ageing.
9. **Where it works:** Annex C's level 3 sensitivity runs predicted cracking only where MAAT < 53 F (Barrow,
   Fargo, Billings; Chicago almost none); thicker layers crack less, stiffer binders more.

**Revised proposal (for zack; no code until agreed):**
- **Crack sites from the frictional model, crack growth from TCMODEL.** Li and Marasteanu's halving places the
  sites (segment middles, spacing Xc to 2 Xc), as now. Each site carries its own lognormal depth factor
  (sigma 0.769, TCMODEL's spread) and grows by TCMODEL's Paris law through the winters; it shows in plan once its
  depth passes the layer, and in section at its depth before that. This keeps every TCMODEL equation and its
  calibration, and turns its "amount" into positions. Over a section, the fraction of sites through equals
  TCMODEL's N(log(C0/h)/sigma), so its amount is reproduced exactly, and its 15 ft ceiling comes from our Xc.
- **Alpha from Appendix HH eq. 2.1** (passes TSRST; no fit).
- **Mix properties:** the build-up's own family, MnROAD AC-20 cells 16 / 17 (Appendix HH Table A-1, creep at -20,
  -10, 0 C to 1000 s; strength 2.23 / 2.44 MPa), field-aged cores as TCMODEL uses; the PG 64-22 lab mix stays for
  the TSRST check.
- **Ageing: decision needed.** (a) TCMODEL's practice: no ageing link; properties of aged cores; T2's ageing then
  feeds only the section's gradient and the albedo, and the roadmap check "an aged binder cracks sooner" is
  dropped; (b) keep an AMAC-type link with c fitted at low temperature, but the cores in hand (check 4c) come from
  different labs and can't fix c; (c) look for a source on aged cores' low-temperature creep tested in one lab
  at several ages (Wanted).

### Second Python run (Nov 28; `thermal_cracking_chain.py --revised`): T2 kept as the source of ageing

**Decision (zack, Nov 28):** ageing comes from T2. The search for a same-mix, several-ages low-temperature data
set found nothing reachable (MnDOT 2012-23, Phase II of the pooled fund study, is on hosts this session can't
reach), so the fallback: AMAC from T2's log abs(G\*) with **one fitted number**, its c at low temperature. The
base mix must be short-term aged, so the PG 64-22 lab mix stays the base; MnROAD cells 16 / 17 (aged cores) are
for comparison only.

Changes from the first run: TCMODEL's shift factors (piecewise linear in ln aT, Annex A 2.5.2.4); alpha from
Appendix HH eq. 2.1 (18.57 x 10^-6 /C); AMAC's c fitted at low temperature; crack sites from the frictional model,
grown by TCMODEL (Paris law, four sublayers, a jump to the sublayer bottom when the stress at the tip exceeds
the IDT strength, 0.8 x 5.98 MPa = 4.78 MPa as Mn/DOT ch. 9 ran it; lognormal depth factor sd 0.769 per site;
"through" when the site's depth passes the layer).

| # | Check | Result | Verdict |
|---|---|---|---|
| R0 | TSRST with TCMODEL's shift factors | measured alpha -20.4 C; eq. 2.1 alpha **-25.2 C** (measured -25.9 C), slope 0.32 (0.21) | Passes on temperature |
| R1 | **AMAC c fitted at low temperature** to MnROAD 19 cores (T2 with Minneapolis normals, 12 years, mean of 0-5 cm: Delta log abs(G\*) 1.04) | **c = 0.54** (Level 2 value: 1.71). Fitted against core, GPa: -12 C 60 s 15.5 / 13.95; 500 s 8.7 / 9.9; -24 C 25.2 / 20.5; 22.1 / 19.1 | Fits within 10-25 %. The one fitted number, against a different mix and lab |
| R2 | TSRST fracture temperature with age (Burlington) | surface -25.2 / -24.4 / -21.8 / -19.3 / -16.2 / -14.4 C at 0 / 1 / 5 / 10 / 20 / 30 years; 2 cm -25.2 / -23.6 / -22.5 / -21.0 C (0 / 5 / 10 / 20) | Now plausible (first run: above 0 C) |
| R3 | TCMODEL's crack growth | log10 A = -13.8, n 2.43: a cold day moves a crack 10^-6 to 10^-4 in. **The Paris term does nothing; only the jump on stress > strength moves cracks** | See below |
| R4a | Burlington, 30 winters, default build-up | Sites in 2008-09 (158 per km) and 2014-15 (215, spacing 4.7 m), as the surface ages; peak stress 3.3-3.6 MPa; **none through** (never above 4.78 MPa) | Progression: yes. Cracks: none visible |
| R4b | No ageing | No sites | Ageing drives it (passes) |
| R4c | Minneapolis | Sites 1995-96, 2003-04, 2008-09 (39 / 86 / 207 per km); 33 through in 2018-19 (peak 5.37 MPa), 60 ft per 500 ft | Colder: more (passes) |
| R4d | Thicker (152 mm) | 106 sites, none through | Wider spacing (passes) |
| R4e | MnROAD cell 18 structure, Minneapolis 1994-2003 | Peak 2.39 MPa in 1995-96: **no cracks** | **Fails** the timing the first run passed |

**What it says:**
1. **The ageing link from T2 now behaves:** one fitted c (0.54) makes the stresses plausible (3-5 MPa, not
   17-21) and the cracking come winter after winter as the surface ages: the progression the first run lacked.
2. **TCMODEL's growth, as printed, is a strength rule.** With its constants the Paris term is negligible (the
   units in the printed equations are also ambiguous, and the beta2 placement contradicts Annex B; only the
   TCMODEL program would settle them). So the two strengths now conflict: sites start at the TSRST strength
   (2.92 MPa: in the test the bar breaks right through at that stress), but they can only deepen at the IDT
   strength (4.78 MPa), which Burlington's stresses never reach.
3. **MnROAD's 1995-96 cracking is missed:** a fresh, short-term-aged reference mix under T2's pavement
   temperature (Minneapolis -35.6 C air gives a -26.5 C surface; MnROAD itself saw -39 C) doesn't reach 2.92 MPa.
   The first run hit it only because its ageing was too strong.

**Proposal (for zack):** one strength, the TSRST 2.92 MPa (your choice), for both starting and deepening a
crack: TCMODEL's sublayer rule then deepens a crack one sublayer per day whenever the stress at its tip passes
2.92 MPa, and the lognormal spread (sd 0.769) decides which sites show through first. The Paris term (negligible)
and the IDT strength drop out. Then re-run, and check MnROAD's timing again with that alone. If it still misses
1995-96, the gap is in the cold surface temperature (LTPP eq. 7 damps a -36 C air minimum to -27 C at the
surface), which is T2's model, not T3's.

### Option c and the depth study (Nov 29; `thermal_cracking_chain.py --depth`)

**Decision (zack, Nov 29): option c.** No lognormal factor: each site keeps the strength it broke at (drawn from the
measured scatter, CV 6.5 %), and its crack goes down as far as the stress stays at or above that strength.

| # | Check | Result |
|---|---|---|
| D1 | Option c, 30 winters | Burlington: 158 sites in 2008-09, 215 in 2014-15, mean depth 2.5 cm, **none through**. Minneapolis: sites from 1995-96 on, mean depth 2.5 cm, 4.7 cm after 2018-19 (peak 5.37 MPa), none through |
| D2 | **Stress through the layer on the coldest night** (Burlington 24 Feb 2015, 06:00) | Temperature -21.0 at the surface to -17.2 C at 76 mm (3.8 C). Ageing shift c x Delta log abs(G\*): 1.56 at the surface, 0.94 at 1 cm, 0.46 at the bottom. **Stress 3.59 MPa at the surface, 1.89 at 1 cm, 0.71 at the bottom** |
| D3 | Same night, ageing gradient removed (surface ageing at every depth) | Stress 3.59 / 3.20 / 2.12 MPa (surface / 1 cm / bottom): **the drop with depth is mostly the ageing gradient**, the temperature gradient a quarter of it |
| D4 | Crack-tip rule instead of strength (toughness 0.9 MPa m^0.5 measured, Mn/DOT Table 6.4; K = 1.12 sigma sqrt(pi a), or HH eq. 2.20 in either unit reading) | Stops at 0-5 cm: no deeper than the strength rule. At 2.92 MPa a surface crack needs to be 2.4 cm deep before the measured toughness lets it run, so the toughness rule can't start cracks, and below 1-2 cm the stress is too low to carry them |
| D5 | T2's pavement temperature against measurements (FHWA-RD-97-103 Tables 2, 7, 8: site 27SA, MN, 112 mm, Jan 1994, air -40 C) | 25 / 56 / 87 mm: measured -30 / -28 / -26 C, eq. 7 -28.2 / -26.9 / -26.0 C. Within 2 C, slightly warm near the top; the surface itself has no sensor (eq. 7 gives -30.1 C there) |
| D6 | MnROAD 1995-96 | Peak stress 2.39 MPa against the reference mix's 2.92 MPa: no crack. The MnROAD AC-20 mixes measured 2.27 MPa (cell 18, Li Table 4) and 2.23 / 2.44 MPa (cells 16 / 17, Appendix HH Table A-1): with the build-up's own mix strength the stress would pass it that winter |

**What it says about depth:**
1. **T2's temperatures are not the problem.** They match the Minnesota sensors to 2 C, and the gradient through
   76 mm (about 4 C) only takes a quarter of the stress away.
2. **The ageing gradient is.** NCHRP 973 eq. 22 hardens a skin about 1 cm thick (its depth scale is z + 1 cm):
   the surface is far more aged than 1 cm down, and the stress follows. Cracks that ageing starts stop in that skin,
   at 1-2.5 cm (4.7 cm after Minneapolis's 2018-19 cold). On this model, **ageing-driven thermal cracks are shallow
   surface cracks**; a crack through the layer needs cold strong enough to break the less-aged material below.
3. **A crack-tip rule doesn't change that.** With the measured toughness, a crack has to be centimetres deep before
   fracture mechanics lets it run, and by then the stress at its tip is far below what it needs.
4. **What would take cracks deeper over the years is thermal fatigue**, a crack growing a little on each cold
   night below the strength. TCMODEL is built on that (Paris law), but as printed its constants make the growth
   negligible (10^-5 in a day; units and beta2 unresolved). Only the TCMODEL program, or another sourced fatigue law
   for asphalt at low temperature, would settle it.
5. **MnROAD's miss is about the mix, not depth.** The reference lab mix is about 25 % stronger than MnROAD's AC-20
   mixes; with their measured strength (2.23-2.44 MPa) the 1995-96 peak (2.39 MPa) would start cracks.

**Choices for zack:**
- **(a) Accept shallow ageing cracks.** The section draws them 1-5 cm deep, and the plan draws them, held almost
  closed (a crack that hasn't gone through can't open by the segment's shrinkage; eq. 7's opening applies only once
  through). Full-depth cracks come only from extreme cold.
- **(b) Use the build-up's own mix strength** (MnROAD AC-20: about 2.3 MPa, IDT) instead of the reference mix's
  TSRST 2.92 MPa. MnROAD's 1995-96 cracking would then start, but the strength would come from a different mix and
  test than the creep compliance.
- **(c) Find a sourced thermal-fatigue law** (the TCMODEL code, or a low-temperature fatigue study) so cracks deepen
  over the years. Wanted; until then (a).

**Decision (zack, Nov 29): (a), and keep looking for (c).** Ageing-driven thermal cracks are drawn as the model
gives them: 1-5 cm deep in the section, almost closed in plan (a crack that hasn't gone through can't open by the
segment's shrinkage); full-depth cracks come from extreme cold only.

### (c) A thermal-fatigue law: Lytton, Shanmugham and Garrett 1983 (TTI 284-4; filed Nov 29)

"Design of Asphalt Pavements for Thermal Fatigue Cracking", Texas Transportation Institute research report 284-4
(1983), https://library.ctr.utexas.edu/hostedPDFs/tti/284-4.pdf (also ROSAP, dot/85736). The source of TCMODEL's
crack-growth parameters. Read so far: abstract, ch. 2 (the model: fracture mechanics, stress intensity, A and n,
ageing), ch. 3 opening (verification), ch. 5 (conclusions). What it gives:
- **The mechanism we lack:** thermal-fatigue cracking, "temperature cycling that eventually results in the fatigue
  resistance of the asphalt concrete being exceeded", for climates that never reach the fracture temperature.
  Cracks start at the surface and grow down on each daily cycle, dc/dN = A (Delta K)^n, Delta K from the day's
  maximum to minimum temperature (eq. 1).
- **Units, settled:** crack depth in inches, modulus in psi (eq. 4 and the text around it), so Delta K in
  psi in^0.5. That is the reading to use for TCMODEL's eq. 2.20 too (same CRACKTIP finite element program, Chang,
  Lytton and Carpenter).
- **n and A from tests:** n = (2 / b)(1 + 1/m), b = 2.5 (eq. 34: TCMODEL's 0.8 (1 + 1/m)); **A from n by TTI's crack
  propagation tests: n = -0.69 - 0.511 log A** (eq. 35). For our mix (m 0.49, n 2.43): log A = -6.1, against -13.8
  from TCMODEL's calibrated Molenaar form with k = 10,000. Its own examples: A 10^-6 to 10^-7, n 2.0-2.7 (Tables 3, 4).
  So TCMODEL's calibration made the fatigue growth about 10^7 times slower than the lab law; that is why its Paris
  term does nothing and only its strength jump moves cracks.
- **Ageing:** fracture parameters recomputed every year from aged binder properties (penetration, softening
  point; eqs. 32, 33). In our chain, T2 and AMAC would take that role.
- **Verification:** 32 Michigan pavements (Novak 1973 cracking index, cracks per 500 ft, against age); reasonably
  reliable by its authors' standard errors. Limits it states: no healing between cycles; the moduli range of its
  stress-intensity regression is 10,000-100,000 psi (69-690 MPa), treated as glassy above.

**Ch. 2-3 read in full (Nov 29); what changes:**
- **Its stress intensity is not built from a computed stress.** Eq. 25: K = (T_R - m1) m2 c^(m3 + m4 T_R), with T_R the
  day's air temperature below a stress-free 75 F, c the crack depth (in), and m1-m4 from the layer thickness and an
  effective modulus between 10,000 and 100,000 psi (eqs. 17-21), held at 100,000 psi ("glassy") whenever stiffer, as
  it always is in winter. It is an elastic finite-element regression on air temperature.
- **Its n comes from the mix's relaxation slope at 25 C** (computed from the binder's penetration and softening
  point by Van der Poel's nomograph, eqs. 26-31), not from the low-temperature creep slope TCMODEL uses.
- So THERM is consistent only as a whole: its A cannot be put into TCMODEL's crack-tip equation and our
  viscoelastic stress.
- **Its verification is weak.** It doesn't place or count cracks: it sums a daily damage index and regresses the
  Michigan cracking index on it (eq. 40, R2 0.17 with ageing; eq. 41, R2 0.40 without; standard error 5.2 cracks per
  500 ft, observed 0-21). The authors note the result is "very sensitive to the initial crack length" (0.2 in assumed).
  Its Table 8 has the first crack through after about 32 months on most Michigan sections.

**Checks (`docs/asphalt_checks/therm_lytton_1983.py`):**
- Eq. 35 reproduces its Table 3: n 2.16 / 2.36 / 2.45 / 2.67 / 2.73 give A 2.6 / 1.1 / 0.72 / 0.27 / 0.20 x 10^-6, as
  printed.
- THERM as published, on our daily records (its eq. 25, A and n from eqs. 34-35 with m 0.49-0.6, crack 0.2 in to
  start): **the first crack goes through within about 2 years in every case**, Burlington by spring 1993, Minneapolis
  by 1993-94, at 76 mm and at 200 mm alike; Burlington, the milder site, slightly sooner (larger daily ranges).
  That matches its own 32 months, and it doesn't tell climates or thicknesses apart.

**Where that leaves (c):** the two sourced fatigue rates bracket the answer by a factor of about 10^7 and both
fail as a crack-growth law for us. THERM's lab law takes every pavement through in about two years. TCMODEL
calibrated A down by 10^7 against 35 field sections, which makes fatigue negligible and leaves only its strength
jump. A rate between them would be a fit (one number: A, against MnROAD's or LTPP's yearly crack counts), not a
sourced law. Still wanted: SHRP-A-357 (TCMODEL's development report, blocked) and any low-temperature fatigue
crack-growth test on asphalt mixes (e.g. later TTI or Illinois work). Until then (a) stands.

**New in References (zack, Nov 29): AAPTP 06-01** (Blankenship, Anderson, King, Hanson; Asphalt Institute / AMEC, 2010,
`Report.Final.06-01.pdf`), "A Laboratory and Field Investigation to Develop Test Procedures for Predicting Non-Load
Associated Cracking of Airfield HMA Pavements". Executive summary read only. It is about cracking from ageing,
mainly **block cracking** (a Gap here): aged binder or mix loses flexibility until environmental strains exceed its
failure strain. Proposed onset thresholds: binder G'/(eta'/G') = 9 x 10^-4 MPa/s or Delta Tc 2.5 C, mix BBR m-value
0.12 at the lowest pavement temperature, DC(T) fracture energy 300 J/m2. Validation is limited (three binders; four
airfield pavements, none highly cracked). Not a crack-growth law, but possibly an onset criterion tied to binder
ageing; whether T2's log abs(G\*) at 64 C can give those binder parameters is the question for a full read.

### Not in it, and gaps

- **Crack widening over the years (LTPP L/M/H): Gap.** No source with rates found. FHWA-HRT-16-084 (p. 9) says widths
  of shrinkage cracks "continually increase over time" and reach 1 in in Arizona and Utah; Alaskan instrumented
  cracks stayed constant or closed slowly (AK-RD-86-26, not reachable from this session). Needed: LTPP yearly
  transverse crack counts by severity (InfoPave, blocked) or a field width study.
- **Block cracking: not predicted.** The same criterion across a lane: a longitudinal crack needs half the lane
  width to reach Xc; 3.65 m / 2 = 1.83 m < 2.69 m, so no longitudinal thermal crack forms inside a lane of the
  default build-up. LTPP ties block cracking to shrinkage and daily cycling of an aged mix; no model in hand. Gap.
- **Strength ageing: Gap.** AMAC gives the modulus and fatigue (S-VECD) properties, **not strength** (the roadmap
  said strength: corrected). Held at the unaged value. Cell 19's aged cores (4.67 / 4.22 / 3.86 MPa at -12 / -24 /
  -36 C, IDT 12.5 mm/min) only bound it.
- **AMAC at low temperature: an extrapolation.** It was fitted at 4-40 C, with the Hirsch-limited sigmoid
  underestimating the modulus at the cold end (NCHRP 973 p. 82, 105); here it shifts creep compliance at 0 to -30 C.
- **Frozen base:** C and tan phi are room-temperature values (Li and Marasteanu: frozen cohesion larger). Gap.
- **The paving joint** (the centreline) as a weak plane, its own strength: Gap.
- **Driving against passing lane** (traffic shortens the spacing, Li and Marasteanu Fig. 2): not modelled (T4).
- **Long-term shrinkage in mild climates** (the reason for the 2018 kt): out of scope until sourced.
- **Semi-rigid bases** (Chen's subject: cement- or lime-treated base cracking and reflecting): out of scope.

**Wanted (blocked from this session; zack to file in References/Asphalt if he can get them):**
NCHRP 1-37A Part 3 ch. 3 (Appendix HH is now filed: `nchrp_1-37a_2003_appendix_hh_thermal_cracking.pdf`);
the 2020 edition of the Manual of Practice (zack filed the 2008 interim edition, `AASHTO08.pdf`, which carries the
equations; it is marked "duplication is a violation of applicable law"); Hiltunen and Roque 1994 and Jones et al. 1968 (AAPT,
paywalled); Alaska DOT AK-RD-86-26 (crack widths; host refused).

## Model 3: loads, bottom-up fatigue cracking and rutting (proposal for review; T4)

**Status: written up from the sources below; revised Nov 28 after NCHRP 1-37A Part 3 ch. 3 was filed; checked in
Python Nov 28 (results at the end of this model); coded Nov 29 (see "As coded").** Every number quoted is from
the source named next to it. "Derived" marks our own algebra on a sourced equation; "assumption" marks a choice
with no source; gaps are listed at the end. Units: the MEPDG equations are in inches, psi and F, so they keep
those units inside each equation and are converted at the edges (the sim stays SI).

### Sources, and what each gives

| Source (References/Asphalt) | Read for | What T4 takes |
|---|---|---|
| AASHTO, *Mechanistic-Empirical Pavement Design Guide: A Manual of Practice*, interim edition, July 2008 (`AASHTO08.pdf`, filed by zack) | ch. 3-5, 8, 9.1, 11.5 | **Primary text.** Rutting, eqs. 5-1 to 5-3; bottom-up fatigue, eqs. 5-4 to 5-7, all with the NCHRP 1-40D recalibration constants; JULEA as the response model (p. 28, 34); temperature quintiles (fig. 5-1); dual tires 12 in apart, 120 psi, wander 10 in (p. 82-83); design limits (Table 8-1); level 3 unbound moduli (Table 11-10) |
| NCHRP 1-37A (2004), *Guide for Mechanistic-Empirical Design*, Part 3 ch. 3, "Design of New and Reconstructed Flexible Pavements" (`nchrp_1-37a_2004_part3_ch3_flexible_design.pdf`, filed by zack Nov 28) | ch. 3.3 for loads | **Primary text of the original models.** Speed and load pulse (Table 3.3.1); wander, eqs. 3.3.1-3.3.2, fig. 3.3.8; sublayering (fig. 3.3.9); JULEA, analysis locations and depths (fig. 3.3.12); HMA rutting eqs. 3.3.5-3.3.8; unbound rutting eqs. 3.3.9-3.3.12 in full; the half-space subgrade, eqs. 3.3.18-3.3.23; strain hardening (fig. 3.3.19); fatigue eqs. 3.3.26-3.3.31 with the 2004 constants. No layered elastic equations: it names JULEA only |
| Von Quintus et al. 2024, MassDOT 24-067 (`massdot_2024_...`, filed for T3) | ch. 4.1, 6.1 | The same equations with the **2015 global constants** as Pavement ME runs them (screenshots, figs. 1, 2, 36, 37); hourly instead of quintiles; wander as a "traffic path" index |
| Schwartz & Carvalho 2007, *Implementation of the NCHRP 1-37A Design Guide*, vol. 2, Maryland SHA SP0077B41 (`MDSHAEvaluation...Volume2.pdf`, filed by zack) | ch. 3.2.4-3.2.5 | How the guide uses layered elastic theory (Burmister's assumptions, JULEA); sublayering rules; evaluation depths and the plan grid of evaluation points (fig. 4, from NCHRP 2004); the 1-37A fatigue constants (k1 0.00432) and the unbound rutting model in full (eqs. 36-41), which the MOP gives only in part |
| Ali 2005, *Evaluation of the MEPDG (NCHRP 1-37A)*, NRC Canada RR-216 (`20377776.pdf`, filed by zack) | ch. 3.4, App. | Wander "assumed normally distributed and the standard deviation is used as a measure for it" (p. 15); default 10 in; Mr = 2555 CBR^0.64 as the 1-37A level 2 correlation (appendix table) |
| Gungor & Al-Qadi 2018, ICT-20-010, Illinois Center for Transportation (`gungor_alqadi_2018_ict-20-010_wheel_wander.pdf`, filed this thread) | ch. 2-3 | How NCHRP 2004 applies wander to fatigue: damage averaged at five offsets, 20 % of traffic each (fig. 3); for rutting the guide "modifies the actual pavement responses" without saying how; the damage profile across the lane under wander as an expectation (figs. 25-28) |
| Sharpe 2001, NCHRP 1-37 overview slides (`2003-Overview-of-NCHRP-1-37A.pdf`, filed by zack) | all | Background only (project history); nothing quantitative used |
| Stroup-Gardiner & Newcomb 1997, Mn/DOT 97-06 (`mndot_1997_...`, filed for T2) | Table 5.1 | Measured resilient modulus of the MnROAD AC-20 Marshall mix (cell 18's mix design) at -18, 1, 25 and 40 C: a candidate for the unaged warm mix modulus (below) |
| c620 (`References/Levels/c620content.pdf`) | Tables 3-6 | Build-ups and design traffic in ESALs (Table 5) |
| LTPP Distress Identification Manual (FHWA-HRT-13-092) | ACP 1, 9; fig. 136 | Fatigue definition and severities, rutting, wheel path positions |
| FHWA-RD-03-094 (LTPP traffic, phase 2) and the LTPP release notes | search summaries only (FHWA page erroring, InfoPave blocked) | What LTPP records for traffic: axle load spectra from WIM, ESALs only for comparison and QA (below) |

### Decisions (zack, Nov 28)

1. Constants: the 2008 MOP (1-40D) set; the 2015 set only as a swap once the newer MOP is filed.
2. Traffic: one ESAL = one pass of the 80 kN dual-tire standard axle, until the LTPP section's spectra arrive.
   The default road's ESALs per year: still to set.
3. Mix: the Mn/DOT 97-06 AC-20 50-blow Marshall mix (cell 18's mix design) is the unaged mix for the mix modulus,
   Table 5.1 at the warm end. Which thread codes the shared mix-modulus file, and whether T3 moves to the same mix
   (97-06 Tables 5.14-5.15 have its low-temperature creep and strength), is for the hub.
4. Placement of fatigue cracking: weakest point first, as T3 does (see "Not in it").

### What it predicts

For each wheel path, year by year: the bottom-up fatigue damage at the bottom of the asphalt, the area of
alligator cracking it gives (percent of lane area), and the permanent deformation in the asphalt, the base and
the subgrade, which add up to the rut. Across the lane, wander spreads both into a profile.

### How the sources disagree, and the choice proposed

1. **Three sets of constants, never to be mixed.** NCHRP 1-37A (2004) gives the first national calibration; the
   2008 MOP gives the NCHRP 1-40D recalibration; Pavement ME now runs the 2015 global set (MassDOT 24-067 figs. 1,
   2, 36, 37):

   | Model | 2004, 1-37A | 2008 MOP (1-40D) | 2015 global (MassDOT) |
   |---|---|---|---|
   | Asphalt rutting | 10^-3.4488 T^1.5606 N^0.479244 (eq. 3.3.7; lab 10^-3.15552 T^1.734 N^0.39937 times beta 0.509, 0.9, 1.2) | k1r -3.35412, N exponent 0.4791, T exponent 1.5606, beta all 1 | k1r -2.45, k3r 0.22 (N), k2r 3.01 (T); beta1r 0.40, beta3r 1.36 (N), beta2r 0.52 (T) |
   | Unbound rutting ks1 | betaGB 1.673, betaSG 1.35 (eqs. 3.3.11-12) | 1.673 granular, 1.35 fine | 0.965 granular and coarse soils, 0.675 fine, 0.635 sandy |
   | Fatigue Nf | 0.00432 k1' C (1/eps)^3.9492 (1/E)^1.281 (eq. 3.3.29; Asphalt Institute 3.291 and 0.854 times beta 1.2 and 1.5), k1' = the MOP's CH | kf1 0.007566, kf2 -3.9492, kf3 -1.281 | kf1 3.75, kf2 2.87, kf3 1.46 on 1/eps and 1/E; betaf1 0.02054 (under 5 in), betaf2 1.38, betaf3 0.88 |
   | Area transfer | C1 1.0, C2 1.0, 6,000 (eq. 3.3.31a; N 461, se 6.2 %) | C1 1.0, C2 1.0, C4 6,000 | C1 1.31, C2 2.1585 (under 5 in), C3 6,000 |

   From 2004 to 2008 only the two leading constants moved (fatigue 0.00432 to 0.007566, rutting 10^-3.4488 to
   10^-3.35412); the forms are the same. (The 2008 and 2015 documents label k2r and k3r the other way round; the exponent of N is about 0.3-0.48 and of T about
   1.56 in both.) For 3 in of asphalt the 2008 set puts 50 % cracking at damage 1.0; the 2015 set at damage
   0.164 if its damage is a fraction (derived). **A misprint or a unit trap in the 2015 restatement:** MassDOT
   eq. 23 defines FD already in percent (x 100) and eq. 24 then takes log(FD x 100); the MOP's eq. 5-6a takes
   log(DI x 100) with DI a fraction. One of MassDOT's two 100s is extra; only the 2015 or 2020 MOP can say which.
   **Proposed: the 2008 MOP set for the first code, because it is the latest primary text in hand and complete
   (1-37A now confirms its forms); the 2015 set as a swap of constants once the newer MOP is filed. zack's call.**
2. **The unbound rutting model: settled by 1-37A.** The MOP gives eq. 5-2a and the inputs of beta, rho and C0
   (eqs. 5-2b-d) but not eps0/epsr; MDSHA vol. 2 (eqs. 37a-38) quotes an earlier draft (10^7,
   a1 = 1.094 x 10^-18 Er^3.52, a9 = 0.0316 Er^0.5). **1-37A eqs. 3.3.10a-e give the final model in full:**
   eps0/epsr = (e^(rho^beta) a1 Er^b1 + e^((rho/10^9)^beta) a9 Er^b9) / 2, a1 = 0.15, b1 = 0, a9 = 20, b9 = 0, with
   10^9 in rho: exactly the reconstruction the first draft proposed from the MOP's constants. Checked by
   arithmetic: with rho from eq. 3.3.10d the two terms come out exactly equal (22.3 at Wc 7 %, 23.8 at 10 %, 31.9
   at 18 %), which is how rho was built. **1-37A itself prints "log(eps0/epsr) ="**; read as a log the ratio
   would be 10^23 and every base would rut by kilometres, so it is a misprint in the primary (MDSHA copied it);
   we read the ratio. Two more misprints, by arithmetic: the MOP's eq. 5-2d prints
   "C0 = ln(a1 Mr^b1 / a9 Mr^b9) = 0.0075", which is ln(0.0075) = -4.89; MDSHA's eq. 41 divides by k where its own
   eq. 40 has alpha (1-37A eqs. 3.3.18-3.3.23 use k throughout). **A unit trap in 1-37A:** eq. 3.3.20 gives
   k = ln(eps_p,0 / eps_p,6) / 6 per inch, but eq. 3.3.23 labels h_bedrock in feet; we keep inches throughout.
3. **MEPDG uses axle load spectra, not ESALs** (MOP p. 17). Our traffic input is ESALs (c620 Table 5) until the
   LTPP section is in. Proposed: one ESAL = one pass of the standard axle that defines it, an 80 kN single axle
   on dual tires (the LTPP traffic report's definition), each tire 20 kN at 120 psi (827 kPa; MOP p. 83), contact
   radius 87.7 mm (derived), duals 12 in (305 mm) apart centre to centre (MOP p. 82). **Assumption, stated:**
   damage from a real mix of trucks is not ESAL-equivalent in MEPDG (the ESAL is AASHO's fourth-power
   equivalence); with an LTPP section the spectra replace it.
4. **Wander.** Normal, zero mean, standard deviation 10 in (254 mm), used for all of the calibration (MOP p. 83;
   Ali p. 15; ICT-20-010 p. 3). For fatigue 1-37A (pp. 3.3.21-3.3.24, eqs. 3.3.1-3.3.2, fig. 3.3.8) shifts the
   no-wander damage profile to the five quintile offsets z = -1.28155, -0.5244, 0, 0.5244, 1.28155 sigma, 20 % of
   traffic each, and averages (the software uses 11 points for the profile, interpolating); this works "because
   Miner's Law is linear with traffic". For rutting "the Guide software modifies the actual pavement response for
   the effects of wander", without saying how (p. 3.3.24): still unpublished. Proposed (derived): compute
   the damage, and the resilient strains for rutting, on a lateral grid for a load at one position, then take the
   expectation over the wander (ICT-20-010 fig. 27, without ICT-20-010's truncation: the nearer lane edge is 0.76 m, 3 sigma, from
   the outer wheel path, so the tail cut off is 0.1 %, derived). For fatigue this is exact under Miner's rule (damage is linear in passes). For rutting, which is
   not linear in N, the expectation of the rut profile is an approximation (as ICT-20-010 applies it); the Python
   check compares the five-point average with it at the peak.
5. **The structural response: layered elastic theory, from Pan et al. 2007 (filed Nov 28).** The MEPDG computes strains with
   JULEA, a Burmister multilayer linear elastic solution: homogeneous isotropic linear elastic layers, weightless
   and infinite in plan, the last a half-space, uniform circular loads, full continuity at the interfaces,
   wheels combined by superposition (MDSHA vol. 2 p. 25, citing Huang). The equations themselves (Burmister 1945;
   Huang, *Pavement Analysis and Design*, ch. 2) are not in References, and the hosts that serve Burmister's
   reports (DTIC, trb.org) are blocked here. 1-37A Part 3 ch. 3 confirms JULEA, superposition of single-wheel
   axisymmetric solutions, the analysis grid (fig. 3.3.12: X1 = 0 at the centre of the duals, X2 = (S/2 - a)/2,
   X3 = S/2 - a, X4 = S/2, X5 = S/2 + a, then +4, +8, +16, +24, +32 in) and depths (fatigue at the surface, 0.5 in
   and the bottom of each bound layer; rutting at each sublayer's middle, the top of the subgrade and 6 in into
   it), and that vertical strain comes from the stresses by eps_rz = (sigma_z - mu sigma_x - mu sigma_y) / E*
   (eq. 3.3.14); for sublayer middles shallower than 0.2 a the strain is interpolated linearly from the surface
   (p. 3.3.63). It gives no layered elastic equations either. Two things offered on Nov 28 don't stand in: the
   1993 AASHTO page (Pavement Interactive) is the empirical structural-number method MEPDG replaced, and computes
   no strains; Burmister's two-layer surface deflection, Delta = 1.5 p a F2 / E2, reads F2 off a chart and gives
   only the surface deflection of two layers, not strains at depth in three. It is kept as a check for the
   solver (the two-layer case must reproduce Burmister's chart).
   **Found Nov 28, on ROSAP (reachable from here): Pan, Alkasawneh & Chen 2007, "An Exploratory Study on
   Functionally Graded Materials with Applications to Multilayered Pavement Design", FHWA/OH-2007/12, Ohio DOT
   (`pan_2007_fhwa-oh-2007-12_multilayer_elastic.pdf`), ch. 7.** It gives the multilayer solution in a form we can
   code: equilibrium and isotropic constitutive law (eqs. 7.1-7.3, c11 = E(1-nu)/((1+nu)(1-2nu)),
   c12 = E nu/((1+nu)(1-2nu)), c44 = E/(2(1+nu))); the Hankel-type expansion (Bessel J0, J1; eqs. 7.5-7.11); the
   transformed equations, which for each layer are four first-order linear ODEs in z for
   E = [U_L, lambda U_M, T_L/lambda, T_M] (eqs. 7.12-7.14); propagation layer to layer, bounded half-space, the
   circular-load boundary condition T_L(lambda, 0) = -q R sqrt(2 pi) J1(lambda R) / lambda (eqs. 7.16-7.21); the
   back-transform to displacements and stresses (eqs. 7.22-7.23); several wheels by superposition (eq. 7.24); and
   the overflow fix (factor out the growing exponentials). Ch. 1 gives Boussinesq's point-load equations (Table
   1.1, after Ullidtz). **What it doesn't print** are the elements of the layer propagator matrix (it cites Pan
   1989). Proposed (derived): each layer's propagator is the solution of its constant-coefficient system 7.12-7.13
   over the layer's thickness (the matrix exponential, written in closed form with e^(+-lambda h) and the factor
   fix); full bond at interfaces is the continuity of E that the propagation assumes, as in JULEA (MDSHA). Checks:
   one layer against Boussinesq integrated over the circle; two layers against Burmister's chart; three layers
   against the report's worked example beside Everstress 5.0 (18 in at 350 ksi, 6 in at 30 ksi, subgrade 4.8 ksi,
   125 psi on 4.072 in circles; its figs. 6.4-6.9, read off plots). Its normalisation (the 1/sqrt(2 pi) in S and
   the factors in eqs. 7.22-7.23) is to be confirmed by the Boussinesq check, since the text extraction is
   unclear there. This replaces T1's Westergaard radius, a slab-on-springs stand-in.

### Equations of the proposal (2008 MOP numbering unless stated)

1. **Sublayers and points** (1-37A fig. 3.3.9 and pp. 3.3.28-3.3.31; MDSHA p. 25 agrees). Asphalt: 0.5, 0.5,
   then 1 in sublayers to 4 in, 4 in to 8 in, the rest (3 in: 0.5, 0.5, 1, 1). (1-37A's text on ageing says the top
   layer is split into "0.5 in and the remainder"; that is the ageing split, the figure is the response split.)
   Base: unbound bases are sublayered only over 6 in (first sublayer 2 in, then at least 4 in), **so the 4 in
   default base is one layer** (was a gap). Subgrade: sublayers of at least 12 in down to 8 ft below the surface;
   below that a half-space by eqs. 3.3.18-3.3.23 (item 7).
   Fatigue at the bottom of the asphalt; rutting at the middle of each sublayer, at the top of the subgrade and
   6 in below it. In plan, the strains are taken across the lane through the dual set (the guide's line Y1,
   MDSHA fig. 4, extended across the lane for the profile).
2. **Material state each month.** Asphalt sublayer modulus E(z, T, year) from the mix modulus (the shared
   quantity; see Inputs) at the temperature of each of five quintiles of the month at that depth (MOP fig. 5-1;
   traffic split equally among them), T from T2's `PavementTemperature`. Base and subgrade: Mr at optimum
   moisture (no seasonal change; gap). Poisson's ratios: build-up.
3. **Responses.** For the standard axle: horizontal tensile strain eps_t at the bottom of the asphalt, vertical
   resilient strain eps_r (asphalt sublayers) and eps_v (unbound sublayers) at each point, on a lateral grid.
4. **Fatigue** (eqs. 5-4a-d, 5-5):
   Nf = kf1 C CH betaf1 eps_t^(kf2 betaf2) E^(kf3 betaf3), E in psi; C = 10^M, M = 4.84 (Vbe / (Va + Vbe) - 0.69);
   CH = 1 / (0.000398 + 0.003602 / (1 + e^(11.02 - 3.49 H))), H the asphalt thickness in in (3 in: CH = 583).
   DI(x) = sum over months, quintiles and wander of n / Nf (Miner). The MOP's optional endurance limit is left
   out (excluded from the global calibration, MOP p. 28).
5. **Area cracked** (eqs. 5-6a-c): FC = (1/60) C4 / (1 + e^(C1 C1\* + C2 C2\* log10(DI x 100))) percent of lane
   area, C2\* = -2.40874 - 39.748 (1 + H)^-2.856, C1\* = -2 C2\*; DI is the lane's largest (the wheel-path peak).
   3 in: 0.18 / 4.0 / 50 % at DI 0.01 / 0.1 / 1 (derived). Scatter: se = 32.7 + 995.1 / (1 + e^(2 - 2 log10(FC +
   0.0001))) (eq. 5-7, as Ali's appendix prints it; the MOP's typesetting of it is garbled).
6. **Asphalt rutting** (eqs. 5-1a-d): Delta_p = beta1r kz eps_r 10^k1r n^(k2r beta2r) T^(k3r beta3r) h, T in F;
   kz = (C1 + C2 D) 0.328196^D, C1 = -0.1039 H^2 + 2.4868 H - 17.342, C2 = 0.0172 H^2 - 1.7331 H + 27.428, D the
   depth in in. Summed over sublayers. Months are joined by strain hardening (1-37A pp. 3.3.59-3.3.61, fig. 3.3.19): for
   each new sub-season, solve the model for the equivalent number of passes N_eq that gives the plastic strain
   already reached, under the new sub-season's temperature and resilient strain, then add its passes (sourced;
   was our reading, now the text).
7. **Base and subgrade rutting** (eq. 5-2a with item 2 of the choices): Delta_p = betas1 ks1 eps_v h (eps0/epsr)
   e^(-(rho/n)^beta), log beta = -0.61119 - 0.017638 Wc (5-2b), rho = 10^9 (C0 / (1 - (10^9)^beta))^(1/beta) (5-2c),
   C0 = ln(0.0075). Water content from the groundwater table (MDSHA eq. 39, 1-37A):
   Wc = 51.712 CBR^(-0.3586 GWT^0.1192), GWT in ft, with Mr/2555 to the power 1/0.64 written as CBR (derived).
   Subgrade below 8 ft, a half-space (1-37A eqs. 3.3.18-3.3.23, after Ayres; R2 over 97 %): eps_p(z) =
   eps_p0 e^(-k z), k = ln(eps_p,z=0 / eps_p,z=6) / 6, floored at 10^-6 when the strain grows with depth,
   integrated to bedrock: delta = eps_p0 (1 - e^(-k h_bedrock)) / k (no bedrock: eps_p0 / k, derived). Calibration
   statistics: base R2 0.677, se 0.023 in; subgrade R2 0.136, se 0.045 in (1-37A pp. 3.3.52-53): the subgrade
   model is weak.
8. **Across the lane** (choice 4): every profile above is a load-at-one-position profile g(x); the drawn one is
   E[g(x - s)], s ~ N(0, 254 mm), centred on the LTPP wheel paths.

### Inputs, and where they come from

| Input | Value proposed (source) | Arrives from |
|---|---|---|
| Asphalt thickness H, sublayer depths; Poisson's ratios | build-up (c620 Table 3B: 3.0 in); 0.35 asphalt (build-up, unsourced; NRC RR-216 gives 0.15-0.5 for asphalt) | T1, built |
| Subgrade Mr | 2555 CBR^0.64 psi (now also found restated as the 1-37A level 2 correlation in NRC RR-216); CBR 9: 10,430 psi, 72 MPa (corrected Nov 28: the first draft said 104) | T1, built |
| **Base Mr** | A-1-a 40,000 psi (276 MPa) for a flexible base (MOP Table 11-10, LTPP medians); MnROAD Class 6 as A-1-a is an assumption until its gradation is classified (Mn/ROAD aggregate profile, in hand) | **New input on the base layer** |
| **Soil class** of base and subgrade (granular or fine, for ks1) | granular base; subgrade class unknown for c620's "good, CBR 9" (assumption needed) | **New input** |
| **Groundwater table depth** (for Wc) | none in hand (gap; c620 doesn't give one) | **New input** |
| Pavement temperature T(z, hour) | `PavementTemperature` | T2, built |
| Binder log abs(G\*)(z, year) | `BinderAgeing.log_g()` | T2, built |
| **Mix modulus E(z, T, loading time, year)** | **Not derived here.** The aged modulus is Model 2's AMAC step (NCHRP 973 eq. 51, c = 1.71) applied to an unaged mix master curve; T4 needs the curve at 0-50 C, where Model 2's (creep of the 64-22 granite lab mix at -24 to 0 C) does not reach. Candidate for the hub: Mn/DOT 97-06 Table 5.1, AC-20 50-blow Marshall mix (cell 18's mix design, the build-up's own), resilient modulus at 0.1 s load: 12.1-15.1 GPa at -18 C, 6.6-7.7 at 1 C, 2.2-2.6 at 25 C, 0.70-0.80 at 40 C. Caveats: indirect tension resilient modulus, not the |E\*| in compression the MEPDG calibration used (97-06 Tables 5.7-5.8 hold axial complex moduli at 0.1 and 1 Hz to compare); loading time: 1-37A gives the pulse time from speed and depth (fig. 3.3.7, Barksdale; details in Appendix UU,
   Wanted) and frequencies at mid-depth (Table 3.3.1: thin wearing course 1-3 in, 35-70 Hz at 45 mph, 10-25 Hz at
   15 mph, 0.5-1.0 Hz at 0.5 mph); 97-06's 0.1 s pulse is about the urban-street case, proposed for the default
   road, an assumption until the speed is an input. The same report has the mix's low-temperature creep and strength (Tables 5.14-5.15), so T3 could move to it and **both threads use one mix** | **Shared quantity, one owner, agreed in the hub before either codes.** Replaces T1's unsourced 3 GPa |
| Mix volumetrics Va, Vbe | cell 18 wear course: Va 3.2 %, VMA 15.3 % (Mn/DOT 97-06 Table 3.5), so Vbe = VMA - Va = 12.1 % (identity), M = 0.488, C = 3.08 | **New inputs on the asphalt layer** |
| **Traffic: ESALs per year** | c620 Table 5 gives design totals, not yearly, and no design life: lightest row "up to 10,000 ESALs" (2.5 in on 8.5 in, CBR 6-9); the default build-up (3.0 on 4.0, Table 3B, under 50 spaces) has no ESAL figure. Yearly number for the default road: zack's call | **New input** |
| **Lateral wander sigma** | 254 mm (MOP p. 83; 203 mm for lanes under 10 ft, 305 mm over 12 ft) | **New input** (constant for now) |
| Standard axle | 80 kN, duals 305 mm apart, 827 kPa (choice 3) | constant |
| Wheel paths | LTPP fig. 136 (built) | road layout, built |

**What LTPP records for traffic** (from the FHWA traffic report's and release notes' summaries; the PDFs could not
be fetched): axle load spectra by axle type from WIM, truck volumes by class for the study lane, and yearly ESAL
estimates (tables TRF_HIST_EST_ESAL, TRF_MON_EST_ESAL, later TRF_ESAL_COMPUTED, TRF_TREND,
MEPDG_AXLE_LOAD_DIST_FACTOR) kept "mainly for comparison and quality assurance". The V thread takes the spectra.

### What it drives

- **Plan:** alligator cracking in the wheel paths: its amount is FC x lane area (sourced); where along the path
  it appears and the cells' size are gaps (below). The rut as the height map: the surface profile across each
  lane from eq. 8, deepest in the wheel paths.
- **Section:** rut depth by layer: the surface drops by the total, the top of the base by base plus subgrade, the
  top of the subgrade by the subgrade's share, each interface following its own wander profile; inside the
  asphalt, each sublayer's thickness change from eq. 6. Fatigue cracks drawn through the full asphalt depth where
  the plan shows alligator cracking.
- **Distress map and survey:** ACP 1 fatigue area (m2) in the wheel paths, all severities together: "the
  measured cracking used in the calibration is the total summation of the high, medium and low severity
  cracking" (1-37A p. 3.3.68); ACP 9 rut depth, measured as T0 does;
  ACP 1 severity not until a source exists (gap).

### Checks (the Python run, next step)

1. Transfer function arithmetic: CH, C1\*, C2\* for 3 in; FC 50 % at DI 1 (2008); both readings of MassDOT's 2015
   eq. 24.
2. Layered elastic solver (Pan et al. 2007, propagator derived): the one-layer case against Boussinesq's closed form
   for a circular load; the two-layer surface deflection against Burmister's F2 chart (Delta = 1.5 p a F2 / E2,
   flexible load); a published multilayer example (Wang et al. 2011 or Huang, whichever is filed).
3. Unbound rutting: eps0/epsr from the reconstructed form, its two terms equal (above); Wc for CBR 9.
4. Mix modulus (with the hub's choice): the fitted master curve through 97-06 Table 5.1, and AMAC's shift with
   T2's log abs(G\*) at 1, 5, 10, 20 years, Burlington.
5. Wander: the five-point average (NCHRP) against the full expectation at the wheel path peak, fatigue and rut.
6. Against design intent: each c620 Table 5 build-up at its own ESAL row over 20 years (assumed life) should land
   near the MOP's limits for low-volume roads (Table 8-1: 35 % area, 0.65 in rut for "others"), and the thicker
   ones should not fail sooner: the roadmap check "a thicker structure gives less fatigue and less rutting; more
   ESALs give more".
7. The 2008 and 2015 constant sets side by side for the default road, to show what the choice changes (asphalt
   rutting: eps_p/(eps_r kz) is about 250 with 2008 and 68 with 2015 at 10^6 passes and 70 F, derived).

### Python check (Nov 28): `docs/asphalt_checks/loads_chain.py`, output in `loads_chain_output.txt`

**Waiting for zack's review before any code.** Default road: c620 Table 3B (3.0 in asphalt on 4.0 in base, CBR 9),
Burlington normals, PG 64-22 aged by T2's chain, 2008 constants, **500 ESAL/yr for 20 years (assumption: c620's
lightest row, 10,000 ESALs, over an assumed 20-year life)**, base A-1-a 276 MPa, subgrade 72 MPa fine-grained, GWT
10 ft and Poisson's ratio 0.35 throughout (assumptions), load pulse 0.1 s.

1. **Layered elastic solver: passes.** One layer against Boussinesq (Pan Table 1.1 integrated over the circle):
   stresses and strains at five points and the centre deflection agree to 0.01 %. Three layers against Pan's ODOT
   example (Everstress 5.0, values read off Pan figs. 6.5-6.7): deflection 0.1072 in (read 0.107), sigma_xx -141.5 /
   +42.9 psi at the surface / bottom of the asphalt (read -145 / +45), vertical strain in the base and subgrade
   -221, -225, -248 microstrain (read -210, -210, -235), **but only if Pan's "circle with a diameter of 4.072 in" is the
   radius** (with the diameter everything is 4x low; a 1,628 lb tire would be implausibly light for the class 14-15
   truck described): a misprint, by arithmetic. One point disagrees: vertical strain at the bottom of the asphalt,
   -134 against -80 read off fig. 6.6; ours is consistent with our own sigma_xx there through Hooke's law, which
   matches Everstress, so the plot reading or Everstress's interface side is in doubt. Burmister's two-layer chart:
   not run (no chart values in hand; Pan fig. 3.15 doesn't state the interface depth).
2. **Transfer functions:** CH 582.8, C1\* 6.334, C2\* -3.167 for 3 in; FC 0.18 / 4.0 / 50 % at DI 0.01 / 0.1 / 1.
   2015 set: 50 % at DI 0.164 if damage is a fraction; with MassDOT's two 100s it saturates (100 % at DI 0.01),
   which is absurd, so **the fraction reading is right** and MassDOT's eq. 23 x 100 is the misprint (by
   arithmetic). eps0/epsr: the two terms equal (22.3 / 23.8 / 31.9 at Wc 7 / 10 / 18 %). Wc: subgrade 18.3 %, base
   6.8 % at GWT 10 ft.
3. **Mix modulus.** The free six-parameter sigmoid through 97-06 Table 5.1 degenerates (the asymptotes run off):
   -18 to 40 C at 0.1 and 1.0 s don't fix the curve's ends. Bounded (assumption: lower end at least 1 MPa, upper at
   most 25 GPa) it fits to 0.049 log units: 13.5 / 8.0 / 2.3 / 0.72 GPa at -18 / 1 / 25 / 40 C, 0.1 s (measured
   13.5 / 7.1 / 2.4 / 0.74; 1 C is 12 % high); other bounds move the most-aged value by -0.3 to +4.5 %. AMAC with
   T2's ageing raises E at 25 C at the surface from 2.3 GPa to 2.9 / 5.1 / 7.7 / 11.3 GPa at 1 / 5 / 10 / 20 years
   (log aA up to 4.6), at 7 cm to 4.4 GPa at 20 years. **A shift of 4.6 decades is far outside the one decade of
   loading time the 97-06 data span**; AMAC was also fitted at 4-40 C only. The Hirsch maximum (AASHTO TP 133, as
   NCHRP 973 uses it) would pin the upper end: Wanted.
4. **Default road, 20 years: no fatigue cracking; a 4.6 mm rut.** Peak damage (with wander) 1.9 x 10^-4, FC 0.0 %.
   Rut 2.2 / 3.4 / 4.0 / 4.4 / 4.6 mm at 1 / 5 / 10 / 15 / 20 years: asphalt 0.6, base 0.7, subgrade 3.3 mm (of
   which 0.34 mm is the subgrade below 8 ft). Tensile strain at the bottom of the asphalt 250-450 microstrain, but
   at 3 in the thickness factor CH = 583 makes the allowable passes about 2 x 10^7 per pass at 450 microstrain, against
   10,000 passes in 20 years. **To crack 1 / 10 / 25 % of the lane this road would need about 92,000 / 530,000 /
   1,170,000 ESAL a year** (derived: DI is linear in traffic). Rut profile across the wheel path (mm, every 0.1 m):
   0.5 1.0 1.6 2.3 3.2 4.0 4.5 4.6 4.1 3.3 2.5 1.7 1.1 0.6, a single trough about 1.2 m wide over the dual set; no
   humps (MEPDG has none).
5. **Wander: passes.** The five-point average (NCHRP) and the full expectation agree at the peak: DI 1.90 against
   1.92 x 10^-4, rut 4.6 against 4.6 mm.
6. **Trends: pass for rutting; fatigue can't be tested** (all FC under 0.2 %). At 5,000 ESAL/yr: 3.0 on 4.0 in, 8.0
   mm; 4.0 on 4.0 in, 7.0 mm; 3.0 on 8.0 in, 7.3 mm; and 500 against 5,000 ESAL/yr, 4.6 against 8.0 mm. **c620 Table 5
   rows at their own traffic** (CBR 9, 20 years): ruts 4.4 / 5.6 / 6.3 / 7.5 / 8.5 / 9.7 mm from 2.5/8.5 in at 10,000
   ESALs to 6.0/15.5 in at 1,000,000, all under the MOP's 0.65 in (16.5 mm) for low-speed roads; FC 0.0-0.1 % (limit
   35 %). The c620 designs are safe by MEPDG's measure, as a design table should be.
7. **2015 constants:** default road rut 2.6 mm at 20 years (against 4.6), FC 0.0 % either way.
8. **Found in 1-37A's deep subgrade term** (eqs. 3.3.18-3.3.23): away from the wheels the plastic strain grows from
   the top of the subgrade to 6 in down, k comes out negative (down to -2.5 per inch), the floor of 10^-6 applies and,
   with no bedrock, the term is unbounded: the first run gave a 3.7 m rut. Replaced (derived) by k from the two
   deepest computed points (89.6 and 96 in), where the strain falls everywhere: 0.34 mm. A bedrock depth input would
   be the alternative.

**What this means for the picture:** with MEPDG's 2008 calibration the default lot, and every c620 build-up at its
design traffic, ruts a few millimetres and shows no alligator cracking in 20 years. Crocodile cells appear only with
traffic hundreds of times heavier than the lot is designed for, or with a weaker structure than c620's. That is
MEPDG's verdict, not a bug found so far, but it should be checked against the LTPP section (V) before it decides
what the game shows. Points for zack:
- the default traffic (500 ESAL/yr is ours, not c620's);
- whether 97-06's resilient modulus (indirect tension) stands for MEPDG's |E\*| (compression), the AMAC
  extrapolation, and the Hirsch maximum;
- the deep-subgrade replacement.

**zack's review (Nov 28):** the deep-subgrade replacement accepted; the "light lots don't alligator-crack"
verdict to be revisited against the LTPP section when InfoPave is back. zack sees severe cracking in warm-climate
parking lots: by FHWA-HRT-16-084 Table 3 that is most likely **block cracking**, "caused by the permanent shrinking
and hardening of the asphalt due to age" (material primary, load not a cause) and "aggravated by low-traffic
volume", rectangles of 0.1-10 m2 (LTPP ACP 2); no cold needed. It has no sourced model yet (Model 2 lists it as a
gap); it belongs with ageing and shrinkage, not loads. Alligator cracking in real lots sits where trucks drive or
park (aisles, docks, dumpster pads: c620 Table 6's "heavily loaded areas"), and where water softens the base and
subgrade (c620: "drainage problems are also a major cause of pavement failures"). Model 3 leaves out both
aggravators: seasonal moisture in the unbound layers, and slow or standing trucks (longer load pulses make the
asphalt softer: at 25 C the mix is 2.3 GPa at 0.1 s and 1.4 GPa at 1 s).

**Weakest point first: the spread is now sourced.** FHWA-RD-03-041 (2002), "Evaluation and Analysis of LTPP Pavement
Layer Thickness Data" (`fhwa_2002_rd-03-041_ltpp_layer_thickness.pdf`, filed this thread from ROSAP), Table 25:
within-section asphalt surface thickness from cores, mean COV 9.76 % (SD 5.44 mm, 506 GPS layers; SPS 10.21 %);
Table 26: dense-graded aggregate base 8.78 % (elevation data); thickness normally distributed for most sections
(84 % of SPS layers, ch. 5). Proposed: each cell along a wheel path draws its asphalt and base thickness from these
normals; each cell's damage comes from its own thickness; the lane's area FC (at the mean thickness) is filled
weakest cells first. **Still a gap: the length over which thickness stays correlated** (the report gives 1-9 cores per
section, no correlation length), which sets the cell length. On the default road it doesn't matter yet: FC is zero.

### As coded (Nov 29; zack: "code the ruts and fatigue now")

`LayeredElastic` (Pan 2007 ch. 7; propagator and projectors derived; Bessel by Abramowitz & Stegun 9.4), `MixModulus`
(97-06 AC-20 curve; AMAC c = 0.54, T3's fit, one value for both threads), `PavementLoads` (everything above, 2008
constants), wired into `AsphaltSim` (`loads()`, `loads_state()`, `rut_layers()`), the height map, the cross-section and
the lab (Traffic box, status text). Choices made in coding, each checked:
- The fast form of the solver (layer recursion, cut at 40 / z, the surface by subtracting the top layer's half-space
  closed form): 0.06 % from the reference (`docs/asphalt_checks/loads_fast.py`); in GDScript 0.39 % (test).
- Profiles run 3 m either side of a wheel path (the subgrade rut is broad: about 0.5 mm still at 0.9 m), strains
  every 5 cm to 1 m then sparser; far-field strain error under 0.5 microstrain.
- Across the road each point takes the rut of the wheel path deepest there, **not the sum**: the MEPDG analyses one
  dual set (1-37A fig. 3.3.12) and is calibrated that way; summing the neighbours' subgrade tails would raise the
  wheel-path rut by about 30 %.
- The shallow asphalt sublayer interpolates from the true surface (the Python check used 0.05 a); the top sublayer
  is in vertical tension under the duals anyway, so it doesn't rut.
- Reproduces the chain: default road 4.95 mm and DI 2.07e-4 at 20 years (chain 4.94, 2.06e-4).

Not drawn yet: the alligator area (amount computed; placement weakest point first needs the thickness correlation
length, cell size has no source). The game's lots keep the placeholders (and their old ruts) until G.

### Not in it, and gaps

- **Layered elastic equations: found (Pan et al. 2007), no longer blocking.** The propagator's elements are
  derived, not printed; Wang, Roesler & Guo 2011 (www.ideals.illinois.edu/items/18926) or Huang ch. 2 would let
  us check them against print, if zack can get either. Not needed to proceed.
- **NCHRP 1-37A Part 3 ch. 3: filed (zack, Nov 28) and read.** Still Wanted from 1-37A (onlinepubs.trb.org
  blocked): Part 2 ch. 2 (the level 3 E* predictive equation), Appendix UU (pulse time from speed), Appendices
  GG-1 and II-1 (the rutting and fatigue calibrations). How the software applies wander to rutting is not in
  ch. 3 and may not be published anywhere.
- **AASHTO MEPDG Manual of Practice, 2015 or 2020 edition: Wanted** (paywalled): settles the 2015 constants and
  the FD x 100 question.
- **Where along the wheel path the cracking appears: weakest point first (zack, Nov 28).** Spread sourced
  (FHWA-RD-03-041, see the Python check); the correlation length along the road is a gap.
- **Crocodile cell size: Gap.** LTPP ACP 1: pieces usually under 0.3 m. The present 0.7 x 1.0 Westergaard radius
  rule is derived, not sourced, and goes with Westergaard.
- **LTPP fatigue severity (L/M/H): Gap.** MEPDG predicts area only.
- **Top-down (longitudinal) cracking: left out of this pass.** The MOP's eq. 5-8 was replaced in 2015 by a new
  model (MassDOT 6.1.2, in hand for later).
- **Rut shoulders (the humps beside a rut from shear flow): not in MEPDG**, which predicts vertical deformation
  only. Gap.
- **Seasonal base and subgrade moduli** (the EICM's frozen and thaw-weakened months, MOP p. 35): left out; Mr at
  optimum all year.
- **Cold months in the asphalt rutting model:** T^1.56 with T in F is undefined below 0 F; how Pavement ME treats
  it is not stated (gap; such hours add almost nothing).
- **Fatigue through NCHRP 973's own route** (AMAC on S-VECD properties, FlexPAVE): not chosen; it needs AMPT
  cyclic tests of the mix, and MEPDG's route is the one calibrated on LTPP.
- **Cracks don't weaken the structure** for a new pavement in MEPDG (damaged moduli are for rehabilitation): kept
  out, as the roadmap says.

## Model 3b: block cracking (proposal for review; T3b)

**Status: first pass written up Nov 28; second pass Nov 29 after zack filed AAPTP 06-01, Asphalt Institute IS-240
and the PAVER airfield manual (NCHRP 871 Appendix D could not be found); not checked in Python; no code.** Every
number quoted is from the source named next to it. "Derived" marks our own algebra on a sourced equation;
"assumption" marks a choice with no source; gaps are listed at the end.

**The short answer to why this thread exists:** the sources agree on the cause. Oxidation lowers the binder's phase
angle, so it can no longer relax the stresses of slow nightly cooling, and the surface cracks into blocks. The
cracking is fastest where the surface is hot, porous and untrafficked. The sources give a binder **criterion** for
when a surface is close to block cracking, but it rests on lab tests and weak field validation. They give **no model
of block size, of how the cracked area grows or of severity**, and only a qualitative depth ("near the surface").
The criterion also can't yet be reached from T2, which models the binder at 64 C only.

### Sources, and what each gives

| Source (References/Asphalt) | Read for | What T3b takes |
|---|---|---|
| Titus-Glover, Darter, Von Quintus, FHWA-HRT-16-084 (2019) (`fhwa_2019_...`, filed for T3) | ch. 1, Table 3 (p. 20), ch. 9 (pp. 135-144), figs. 162-171 (pp. 214-218), ch. 12 | Cause: "permanent shrinking and hardening of the asphalt due to age and/or environment (temperature)", load **N**egligible, material **P**rimary, moisture, temperature and construction **C**ontributing, "aggravated by low-traffic volume". LTPP climate effects on the pooled durability distress. Block cracking after 15-25 years on trafficked roads (fig. 163) |
| Blankenship, Anderson, King, Hanson, AAPTP Project 06-01 final report (Dec. 2010) (`Report.Final.06-01.pdf`, filed by zack Nov 29) | all: exec. summary, ch. 1-6, App. A | **The block cracking study.** Lightly trafficked airfields; mechanism (ch. 6, App. A); lab ageing of three binders (PAV 0-80 h) against ductility; the binder criteria G'/(eta'/G') 9.00E-04 MPa/s and delta Tc 2.5 / 5.0 C; four field pavements (none heavily cracked); block cracks "visible only near the pavement surface" |
| Asphalt Institute IS-240, *State-of-the-Knowledge: Use of the Delta Tc Parameter* (2019) (`AI_IS240_DeltaTC.pdf`, filed by zack Nov 29) | ch. 2, 5-9 | Origin of delta Tc and its sign change; the later field cases: Indiana SR 13 (map cracking in 5 years at 8.3 % in-place air voids, none at 3.6 %), NCAT untrafficked sections, PANYNJ airfields; the Glover-Rowe parameter as an alternative |
| PAVER *Asphalt Surfaced Airfields Distress Identification Manual* (June 2009) (`Asphalt-Surfaced-Airfields-Distress-Manual.pdf`, filed by zack Nov 29) | distress 43 (p. 10), 41 (p. 6) | Blocks 0.3 x 0.3 to 3 x 3 m; "caused mainly by shrinkage of the AC and daily temperature cycling"; hardened asphalt; over large areas, "sometimes" in non-traffic areas; pattern cracking over unloaded areas is block, not alligator; severity by width and spalling |
| LTPP Distress Identification Manual, FHWA-HRT-13-092 (2014) (filed) | ACP 2 (p. 5) | Definition: "approximately rectangular pieces", 0.1-10 m2; severity by mean width (L <= 6 mm, M 6-19 mm, H > 19 mm, or lower with adjacent random cracking within 0.3 m); area by severity; at least 15 m long |
| Glover et al., TTI 0-1872-2 (2005) (`glover_2005_...`, filed Nov 28) | ch. 1 (pp. 1-15 to 1-17), ch. 4 (pp. 4-1 to 4-17), ch. 6 (p. 6-13) | The field ductility record; ductility = 0.23 [G'/(eta'/G')]^-0.44 (fig. 4-12); 0.003 MPa/s as the failure limit (about 3 cm) |
| NCHRP 871 (Kim et al. 2018) (filed) | ch. 3 (pp. 24-26) | Glover-Rowe defined; it "is highly correlated with log G\* at 64 C and 10 rad/s" (T2's quantity). The correlation is in Appendix D: **not found (zack, Nov 29)** |
| Shahin & McCullough, CTR 123-14 (1972) (`shahin_mccullough_1972_...`, filed Nov 28) | ch. 7, 9, 10 | The original daily-cycle ("thermal-fatigue") model; constants fitted to one data point: cross-check only |
| Darter et al., FHWA-AZ-14-606 (2014) (`adot_2014_...`, filed Nov 28) | pp. 68-73, 176 | Warm-climate wide cracking the MEPDG can't predict; shrinkage suspected, not shown |
| Bohn et al. 2005; Shorlin et al. 1999; Li & Marasteanu 2005, Model 2 (filed) | read again | Shrinkage patterns: scale proportional to thickness, larger on a slipperier base; the frictional halving rule |

### What it would predict, and what of that is sourced

| Output | Sourced? |
|---|---|
| **When** a surface is close to block cracking ("warning") and when it is cracked ("limit") | A binder criterion: yes, from lab ductility, with weak field support (choices 3-5). **From T2: no link** (the criterion is at 15 C or from BBR at low temperature; T2 gives 64 C) |
| Which surfaces crack first | Direction sourced: hotter (HRT-16-084 ch. 9), more porous (IS-240, Indiana SR 13), untrafficked (Table 3; not quantified) |
| **Size** of the blocks | **Gap.** The frictional halving of Model 2 gives 13-27 m2, outside both manuals (eq. 5), and AAPTP's account (blocks keep getting smaller, stress not from confinement) argues against it |
| **Depth** | Qualitative only: "severe block cracking visible only near the pavement surface" (AAPTP p. 103) |
| **Amount** against age; LTPP severity | **Gap**; LTPP fig. 163 and HRT-16-084 ch. 9 give checks only |

### How the sources agree and disagree

1. **The cause is agreed: oxidised binder, not traffic.** FHWA-HRT-16-084 Table 3 (load negligible, material
   primary); PAVER (shrinkage and daily cycling, hardened asphalt); AAPTP ch. 1 ("caused by age-related hardening
   of the asphalt binder"). AAPTP App. A adds that the field survey found "serious block cracking ... on older
   airfield pavements that have been closed for twenty years": no traffic at all.
2. **The mechanism (AAPTP ch. 6 and App. A), as far as anyone has it.** "The primary impact of oxidation is to
   reduce the phase angle of the binder"; BBR stiffness rises "but not appreciably"; with a low phase angle thermal
   stresses last longer and "the dominant cracking mode changes from transverse to block cracking". Rapid cooling
   favours transverse cracks (stiffness); **very slow cooling** favours block cracks (relaxation), "but only after the
   aging binder can no longer relieve building stresses through flow". AAPTP is explicit that this is a hypothesis:
   "the sources of stress causing block cracking have remained elusive", and since "block cracks continue to get
   smaller, damage must be driven by localized differential volume changes or stiffness gradients even when
   materials are not fully confined" (aggregate against mastic contraction, thermal and stiffness gradients with
   depth). "Specific failure criteria and limits cannot be proposed at this time for anything beyond transverse
   cracking." It describes the ageing gradient: after four years in a desert climate the top 1/2 in can be three to
   four high-temperature grades harder than the mix 3 in down; PANYNJ cores (IS-240) found ageing insignificant
   below about 1 in.
3. **Two binder criteria, both from ductility, both lab-defined.** Kandhal 1977 (Pennsylvania test sections) found
   raveling and block cracking "highly related to loss of binder ductility when measured at 15 C" (IS-240 p. 5;
   AAPTP p. 10; the original is still Wanted, paywalled). Glover set 5 cm as "near to cracking" and 3 cm as
   "already exhibited cracking" (IS-240 p. 8). AAPTP turned these into (a) G'/(eta'/G') at 15 C and 0.005 rad/s from
   a master curve, warning 9.00E-04 MPa/s, and (b) delta Tc, the gap between the BBR temperatures where S = 300 MPa
   and m = 0.300, warning 2.5 C and limit 5.0 C, read off a cubic fit through its three binders (fig. 3.24, R2 0.98).
   **The sign has flipped since:** AAPTP wrote Tc,m - Tc,S (positive); IS-240 and current practice write
   Tc,S - Tc,m, so the limits are now -2.5 and -5.0 C.
4. **A misprint in AAPTP (by arithmetic).** It gives the G'/(eta'/G') limits for 5 and 3 cm as "9.00E-04 and
   1.00E-03 MPa/s" (p. 34). Glover's equation gives 9.1E-04 for 5 cm, so the first is right; for 3 cm it gives
   2.9E-03 (Glover's own 0.003 MPa/s), and 1.00E-03 would be 4.8 cm. The 1.00E-03 is a misprint for 3.00E-03.
5. **Glover's equation is loose at low ductility.** On AAPTP's own binders (Table 3.10, master curve) it predicts
   2.1, 2.4 and 3.6 cm where 1 cm was measured, and 7.1 against 6 cm. AAPTP also found Glover's single-point
   method (44.7 C, 10 rad/s) "does not appear to correlate well with delta Tc and can't be recommended" (p. 100).
   The DSR and Glover-Rowe forms are one quantity (eq. 2), so the 180 / 600 kPa Glover-Rowe limits are the same
   ductility limits and carry the same looseness.
6. **Field validation is thin, and partly against.**
   - AAPTP: four pavements (Montana, New Mexico; cold winters, LTPPBind lows -19 to -32 C), "none ... exhibited high
     levels of cracking". The one reported "badly cracked" before its overlay (Roundup bottom lift) has
     G'/(eta'/G') 6.80E-04, **below** the 9.00E-04 warning, but delta Tc 2.9, above 2.5 (Table 4.5). Delta Tc
     ranked the four as their ages and conditions suggest; the DSR value didn't flag the cracked one.
   - Indiana SR 13 (Huber et al., in IS-240 pp. 48-49): after 5 years the section compacted to 8.3 % air voids had
     "extensive map cracking (i.e., block cracking)" with delta Tc at or below -5 C; the one at 3.6 % had none, at or
     above -5 C. The voids aged the binder (permeable above about 7.5 %). It supports the -5 C limit, and points at
     density as a driver.
   - NCAT untrafficked sections, 15 years (Turner, IS-240 Table 17): delta Tc of the top 1/2 in did not separate
     cracked from uncracked sections (E3 and E7 cracked, E6 and E9 not); the cracking type is not stated.
7. **The 15 C criterion is calibrated in a cold climate.** AAPTP (p. 36) and IS-240 (p. 9): Kandhal's sections were
   in Pennsylvania (and Ohio); "warmer or colder climates would logically require the ductility limits be met at
   other temperatures". Delta Tc is put forward as climate-independent instead. **This is exactly zack's case (warm
   lots), so the DSR / Glover-Rowe route is the weaker of the two for it.**
8. **Fig. 89 of FHWA-HRT-16-084 is not a model** (only the definition PCT_BLOCK = 100 BLOCK / (LANE_WIDTH x 500)),
   and **fig. 163 is trafficked roads, not lots** (122 GPS-1 / SPS-1 sections, mean 5.1 %, SD 22.3, about 92 % near
   zero; one near 200 %, unexplained). HRT-16-084 ch. 9 pools block cracking with bleeding, potholes and raveling;
   on that pooled measure warm low-traffic sections were worst (45-52 % of lane area at 15 years, freeze sites near
   0), with the in-situ asphalt temperature the most significant variable.
9. **Block size: the frictional rule is not supported.** Model 2's halving applies in both directions in a lot
   (wider than 2 Xc), but gives blocks of 13-27 m2, larger than the LTPP manual's 10 m2 and PAVER's 9 m2 (eq. 5), and
   only in cold winters. AAPTP's observation that blocks keep shrinking, with the stress not coming from long-range
   restraint, points away from a size set by the base's friction. **Withdrawn from the proposal** (first pass had it
   as the source of the pattern); kept as a check.
10. **Thermal fatigue (Shahin & McCullough 1972)** has AAPTP's ingredients (daily cycles, stiffness rising with
    ageing) but its constants were fitted to one data point. Cross-check only, as in the first pass.

### Equations of the proposal

1. **Glover-Rowe parameter** (NCHRP 871 p. 24; IS-240 p. 56): GR = abs(G\*) cos^2(delta) / sin(delta), at 15 C and
   0.005 rad/s; GR = G'^2 / G'' (identity).
2. **Ductility from the DSR function** (Glover et al. 2005 fig. 4-12; AAPTP p. 21; unmodified binders, under
   10 cm): ductility (cm, 15 C, 1 cm/min) = 0.23 [G'/(eta'/G')]^-0.44, MPa/s at 15 C and 0.005 rad/s.
   G'/(eta'/G') = omega GR (derived), so at 0.005 rad/s GR = 200 x the DSR function.
3. **Delta Tc** (AAPTP p. 104; IS-240 pp. 11-12, current sign): delta Tc = Tc,S - Tc,m, where Tc,S is the temperature
   at which the BBR creep stiffness S(60 s) = 300 MPa and Tc,m where m(60 s) = 0.300, each interpolated between two
   test temperatures (IS-240 gives the interpolation; it subtracts the BBR's 10 C offset).
4. **The criterion, two candidates** (both lab-defined; field support in choice 6):

   | | Warning ("imminent") | Limit ("already cracked") | Source |
   |---|---|---|---|
   | Ductility, 15 C, 1 cm/min | 5 cm | 3 cm | Kandhal 1977 via Glover / IS-240 |
   | G'/(eta'/G'), 15 C, 0.005 rad/s | 9.1E-04 MPa/s | 2.9E-03 MPa/s (AAPTP prints 1.00E-03: misprint) | eq. 2 |
   | Glover-Rowe, 15 C, 0.005 rad/s | 183 kPa | 584 kPa | eq. 2 (derived; 180 / 600 quoted) |
   | Delta Tc (current sign) | -2.5 C | -5.0 C | AAPTP fig. 3.24, ch. 6; Indiana SR 13 supports -5 |

   **Proposed: delta Tc**, because it is the one put forward as climate-independent (choice 7), it flagged
   AAPTP's cracked pavement where the DSR value didn't, and Indiana supports its -5 C. **zack's call**, because
   neither can be computed from T2 yet (below).
5. **Withdrawn: the frictional block size** (first pass eqs. 4-5). Kept as a check: blocks of
   (1.35 x 2.69)^2 = 13 m2 to (1.5 x 3.46)^2 = 27 m2 against 0.1-10 m2 (LTPP) and 0.09-9 m2 (PAVER).

### Inputs, and where they come from

| Input | Value proposed (source) | Arrives from |
|---|---|---|
| Binder log abs(G\*)(z, year), 64 C, 10 rad/s | `BinderAgeing.log_g()` | T2, built |
| **Binder low-temperature state by depth and year: delta Tc (BBR S and m), or GR at 15 C** | **No route from T2's quantity.** NCHRP 871 App. D (not found) would give GR from log abs(G\*) at 64 C; otherwise a master-curve ageing model (e.g. Christensen-Anderson with an ageing R-value, as NCHRP 09-59 uses) that T2 doesn't have | **New shared quantity, proposed owner T2** (binder rheology in one file); blocked on a source |
| Pavement temperature T(z, hour) | `PavementTemperature` | T2, built (for the slow-cooling events AAPTP names, if a stress model is found) |
| In-place air voids of the surface | Cell 18 wear course 3.2 % design (Mn/DOT 97-06); in place unknown | Asphalt layer (T4 already proposes Va); **NCHRP 973 found air voids insignificant to ageing (Model 1, "Not in it"), Indiana found them decisive: the two disagree** |
| Paved domain (lane or lot) | Road layout; lot extent | Only needed if a size model comes back |
| Traffic | Not used: no quantity in any source | (T4) |

### What it drives (once the gaps close)

- **Plan:** block cracking over the surface whose binder has passed the limit; nothing drawn between warning and
  limit (warning is "imminent", not visible). Pattern: rectangular, 90 deg junctions (DIM, PAVER, Bohn). **Size:
  gap, so no blocks drawn until it has a source.**
- **Section:** cracks shallow, near the surface (AAPTP); a number for the depth: gap.
- **Distress map:** ACP 2 area by severity; low severity until widths have a source.

### Checks (the Python run, next step)

1. Eqs. 2-4 against the published limits: 5 / 3 cm give 9.1E-04 / 2.9E-03 MPa/s and 183 / 584 kPa; AAPTP's
   1.00E-03 is 4.8 cm. **Done by hand: passes, with the misprint noted.**
2. Eq. 2 against AAPTP Table 3.10 (nine binders and ages): the misfit at low ductility, as a number.
3. Eq. 3 and the interpolation against IS-240's worked example (S 248 / 466 MPa at -18 / -24 C, m 0.324 / 0.290 at
   -12 / -18 C: Tc,S -29.9, Tc,m -26.2, delta Tc -3.7 C) and against AAPTP Table 4.4 (the four field binders).
4. With a route from T2 (when one is found): the year the surface reaches the warning and the limit in Burlington
   and Concord. Expected direction: Concord first. Against HRT-16-084: warm low-traffic sections with substantial
   durability distress by 15 years, freeze sites near none (pooled: loose).
5. Against fig. 163: on trafficked roads, near zero block cracking at 15-25 years on about 92 % of sections.
   **A tension to watch:** a binder-only criterion cracks every surface of a climate and age alike; the sources say
   traffic and density change that, and only density has a number (Indiana).
6. The frictional halving in 2D on the 50 x 40 m lot, as the check that it fails on size (choice 9).

### Not in it, and gaps

- **The route from T2 to the criterion: Gap (was Wanted).** NCHRP 871 App. D could not be found. Candidates for
  zack, if he wants to keep looking: the NCHRP 09-59 final report (Christensen et al.: Glover-Rowe and the R-value
  from BBR data, aged); the NCHRP 09-60 final report (Western Research Institute: Black Space functions and
  durability); Bennert et al. for PANYNJ (PAV 20 / 40 h equal to about 7 / 10 field years in New York). Without one
  of these, the criterion can only be applied to a binder whose aged rheology is given, not computed.
- **The stress that makes block cracks: Gap** (AAPTP: "elusive"). Its hypothesis names slow cooling against low
  phase angle, aggregate-mastic contraction mismatch, and gradients with depth; no equations.
- **Block size: Gap.** The frictional rule is withdrawn (choice 9); nothing replaces it.
- **Crack depth: qualitative only** ("visible only near the pavement surface", AAPTP).
- **Amount against age, and severity: Gap.** LTPP yearly ACP 2 areas (InfoPave, blocked) or the University of
  Mississippi LTPP dissertation (egrove.olemiss.edu, blocked).
- **Low traffic as an aggravator: Gap**, never quantified. **In-place density: sourced as a driver** (Indiana), but
  it contradicts NCHRP 973's finding that air voids don't matter to ageing, which Model 1 relies on: for the hub.
- **Permanent shrinkage** (absorptive aggregate, Arizona's wide cracks): named, never quantified. Out until sourced.
- **Modified binders:** none of the criteria hold (AAPTP, IS-240).

## Model 5: water and potholes (proposal for review; T5)

**Status: sources read and filed (Nov 28); revised Nov 29 after zack filed the primaries (NCHRP 1-37A Part 2 ch. 3,
Appendix DD, HDM-III vol. 1), which were read and now replace the restatements; zack's decisions recorded Nov 29
(below); the EICM's own temperature model chosen, its missing parts Wanted; no Python check yet, no code.** Every number quoted is from the source named next to it. "Derived" marks our own algebra on a
sourced equation; "assumption" marks a choice with no source; gaps are listed at the end. **Scope (zack, Nov 29):** the
register's Scope now takes in water in the unbound layers (moisture, freezing, thaw weakening) and potholes; drainage
design and **frost heave stay out**.

**Why now** (from T4's Python check): with MEPDG's 2008 calibration the c620 lots don't alligator-crack in 20 years
with base and subgrade at optimum moisture all year. Model 3 left out the EICM's seasonal moduli. c620 (p. 28):
"Drainage problems are also a major cause of pavement failures"; "one of the most important functions of a
pavement is to provide a seal over the underlying soil"; ponding "is an unacceptable consequence of poor parking
lot construction". FHWA-HRT-16-084 Table 3: alligator cracking "is aggravated by ... a weak AC surface, base, or
subgrade layer; thin AC surface or base layer; and poor drainage".

### Decisions (zack, Nov 29)

1. **Unbound moduli:** 1-37A's Fenv (equilibrium from the water table, frozen, thaw, linear recovery), half-monthly,
   into T4; MnROAD's measurements as the check, not a tuning.
2. **Water through cracks: left out for now, but needed** ("this is important. We will need this"). It comes back as
   its own step once the moduli work, with the EICM's own infiltration model (below) and checked by the V thread on
   SMP section 83-1801. Kept in the plan, not dropped.
3. **Freeze and thaw: the EICM's model**, not the Mn/DOT index stand-in (equation 8 below, revised).
4. **Potholes: as proposed.** HDM-III as the model, fed by wide cracking; axle counts of all vehicles as a new input;
   area in the survey until a count and size rule is sourced. **The link (my reading of "as proposed"; to confirm):**
   HDM-III's own definition of wide cracking, cracks 3 mm or wider with spalling (Table 4.1), applied to our cracks
   once T3 and T4 give widths. Until then no crack in the sim is "wide", so no potholes form. LTPP M/H fatigue
   severity was the other candidate; T4 has no severity model either.
5. **Inputs:** subgrade fine-grained and the water table at 10 ft, as T4 assumed; P200, PI and D60 of the subgrade
   stay stated assumptions in the Python check. Scope changed as above.

Paterson 1987: zack uploaded it, but it isn't on any branch yet (Nov 29: the latest References commit holds ΔTc,
the PAVER airfield manual and AAPTP 06-01 instead). HDM-4 vol. 6: not found.

### Sources, and what each gives

| Source (References/Asphalt) | Read for | What T5 takes |
|---|---|---|
| NCHRP 1-37A (2004) Part 2 ch. 3, "Environmental Effects" (`Part2_Chapter3_Environmen.pdf`, filed by zack Nov 29) | 2.3.1-2.3.3 in full; 2.3.4 skimmed | **Primary text of every EICM equation T5 uses.** The EICM's three parts (CMS heat, CRREL frost, Texas A&M infiltration and drainage); water table as the main moisture input (2.3.2.3); infiltration levels none / minor 10 % / moderate 50 % / extreme 100 % of precipitation (2.3.2.4); Level 2 correlations for G_s, S_opt, w_opt, gamma_d,max (Table 2.3.3) and the SWCC (Table 2.3.6, eqs. 2.3.1-2.3.3); Mr = Fenv Mr_opt (2.3.4); the moisture-modulus model (2.3.5, Table 2.3.8); frozen modulus, thaw reduction RF, recovery ratio (2.3.6-2.3.7, Tables 2.3.9-2.3.12); node and layer factors (Tables 2.3.11-2.3.13, eqs. 2.3.8-2.3.13) with a worked example (fig. 2.3.9) |
| NCHRP 1-37A Appendix DD-1 to DD-4 (Witczak, Andrei, Houston and others, 2000) (`NHCRP_DD.pdf`, filed by zack) | DD-1 revised model; DD-2 in full; DD-3 conclusions and recommendations; DD-4 conclusions | DD-1: the model's origin (eq. 12, Table 4: beta = ln(-b/a) = -0.0401 coarse, -0.3944 fine); fitted to lab data within +-30 % of S_opt, flattened beyond; **LTPP SMP bases sit at 3-10 % saturation, over 50 % below S_opt**. DD-2: 10 LTPP sites; **"the changes in MR which occur due to the change from So = Sopt to Sequil are considerably larger than the seasonal oscillations"**, so a constant equilibrium MR "except during periods of freezing, thawing, and recovery" is "a satisfactorily good engineering approximation"; a hand calculation of S_equil and its check against the EICM on 7 layers at 5 sites (Table 4); rainfall through cracks gives "very minor effects on MR" at these sites. DD-3: frozen and thawed moduli from the literature (RF ranges by soil). DD-4: EICM v2.6 against LTPP TDR moisture; the suction = (depth to water table) x gamma_w assumption "is not good, particularly when the water table is deep" |
| Larson & Dempsey, *Enhanced Integrated Climatic Model Version 2.0*, Mn/DOT DTFA MN/DOT 72114 (1997) (`mndot_1997_larson_dempsey_icm_v2.pdf`, filed this thread from the Mn/DOT library; scanned) | ch. 1 (component models), ch. 3 (inputs) | The EICM's parts in words: CMS (surface energy balance, forward finite-difference conduction with latent heat) passes the temperature at the bottom of the bound layers to CRREL (coupled heat and moisture in the soil; phase change isothermal at the freezing point, latent heat 80 cal/g; a segment held at freezing until it has gained or lost the latent heat); freezing range 0 to -1 C for thermal properties; **the infiltration model: 0.1 ft3/h per ft of crack for asphalt** (the FHWA notebook's 2.4 ft3/day/ft), from surveyed crack length per surveyed length; probability of a wet or dry base from rainfall intensity-duration-frequency. The formulations are in Lytton et al. 1990 (FHWA-RD-90-033): Wanted |
| NCHRP 1-37A Part 3 ch. 3 (2004) (`nchrp_1-37a_2004_part3_ch3_...`, filed by zack) | 3.3.3.5-3.3.3.6, seasonal analysis, rutting steps | **The flexible models were calibrated with no infiltration** (p. 3.3.28, quoted below); monthly steps become half-months in freeze-thaw; frozen layers rut "(for all practical purpose)" not at all (pp. 3.3.56-57); cracks "permit water infiltration" (p. 3.3.16), no model of it |
| AASHTO MEPDG Manual of Practice, 2008 (`AASHTO08.pdf`) | pp. 17, 34-35, 127-133 | The ICM adjusts unbound Mr monthly by moisture relative to optimum, raises it frozen, lowers it thawing (p. 35); calibration used the software's default hydraulic inputs (p. 128); "The MEPDG assumes that all water-related problems will be addressed via the materials and construction specifications" (p. 133); water table within 5 ft: subdrainage recommended (p. 132) |
| Watanatada, Harral, Paterson, Dhareshwar, Bhandari, Tsunokawa, *The Highway Design and Maintenance Standards Model*, vol. 1, *Description of the HDM-III Model* (World Bank, 1987) (`The Highway Design and Maintenance Model - Description of the HDM-III Model.pdf`, filed by zack) | 4.2.2 (cracking definitions), 4.2.4-4.2.5 (pp. 101-104), Tables 4.1-4.2 | **The pothole model**, after Paterson 1987: initiation a set time after wide cracking (or ravelling) passes a threshold; growth in area from wide cracking, ravelling and enlargement of existing potholes, driven by axle counts, structure, surfacing thickness, base type and rainfall; equations below |
| Gaspard et al., LTRC Final Report 621 (2020) (`ltrc_2020_621_...`, filed Nov 28) | EICM chapter | **Demoted to background:** it restates the later NCHRP 1-40D version of the EICM, whose Level 3 correlations (e.g. its eqs. 4-5 for w_opt and S_opt) differ from 1-37A's. We use the 1-37A primary |
| Richter, FHWA-HRT-04-079 (2006) (filed Nov 28) | ch. 1, 4, 7 | LTPP SMP, non-frozen: seasonal amplitude of backcalculated moduli from under 10 % (deep subgrade) to over 200 % (bases); "in many instances, variations in moisture content are not the most important driver"; EICM moisture accuracy: v2.1 R2 0.01 (base), 0.30 (subgrade); v2.6 0.71, 0.51 |
| Ovik, Birgisson, Newcomb, Mn/DOT MN/RC-2000-35 (2000) (filed Nov 28) | ch. 3 (pp. 51-68), 4 (pp. 63, 72-74, 102-125) | **MnROAD field data on the build-up's own base classes:** five seasons (Table 3.9) timed by the freezing and thawing indices (eqs. 3.4-3.5); base factors relative to fall (Table 4.15), subgrade moduli by season (Table 4.27); rain "not as influential as the spring recovery from thaw" in Minnesota (p. 64) |
| Masud & Haider, FHWA-HRT-20-006 (2020) (filed Nov 28) | all | Field evidence that cracks let water into the base: base moisture in wet-freeze SMP sections (36-0801 NY, 83-1801 Manitoba) "became very high" once wheel-path cracking reached about 5-7 %; little change in dry-freeze sections (Table 3). No equation. Its eq. 1 prints a = +0.3123 (misprint, below) |
| FHWA-SA-92-008 (1992), Drainable Pavement Systems notebook (filed Nov 28) | ch. 5, 9 | Crack infiltration q_i = I_c (N_c / W + W_c / (W C_s)) + k_p, I_c = 2.4 ft3/day per ft of crack (0.223 m3/day/m), "based on a minimum amount of research data" (p. 29); time to drain from a chart (fig. 19) |
| FHWA-HRT-16-084 (2019) (filed for T3) | Table 3; ch. 6; ch. 9 figs. 166-167 | **SPS-8 (7,586 ESAL/yr mean): fatigue cracking under about 5 % at 15 years in every climate**, a little higher with wet base and subgrade (thin AC 2.3 against 0.01 %, fig. 60); no environmental variable significant on SPS-8 alone (fig. 66); "fatigue cracking is initiated only by repeated loadings" (p. 107); **potholes on 122 LTPP AC sections at 15 years: mean 0.02 % of lane area, SD 0.08** (fig. 167); patching 0.39 % |
| LTPP Distress Identification Manual | ACP 7, 8, 15; ACP 9 fig. 33 | Pothole: at least 150 mm across, severity by depth < 25, 25-50, > 50 mm; pumping counted by occurrences and length, no severity; standing water in ruts |
| c620 (`References/Levels/c620content.pdf`) | pp. 6, 28-29 | Drainage as a cause of failure; no water table, soil class, grading or vehicle counts for the default lot |

### What it predicts

1. **Water in the unbound layers:** for the base and the subgrade, each half-month, the factor Fenv on the resilient
   modulus: an equilibrium value set by the water table, raised while frozen, dropped at thaw and recovering over a
   set period. Mr = Fenv x Mr_opt goes to T4 (strains, fatigue, rutting), replacing Model 3's constant Mr.
2. **Potholes (HDM-III):** where wide cracking has covered at least 20 % of the area for a few years, the potholed
   area and its growth, year by year. Not their number, size or position (choice 4).
3. **Water through cracks:** only as an option (choice 2).
4. **Pumping (ACP 15), standing water in ruts:** gaps (see "Not in it").

### How the sources disagree, and the choice proposed

1. **MEPDG's water is the EICM's, without infiltration; and at equilibrium a granular base is drier, so stiffer,
   than optimum.** 1-37A Part 3 p. 3.3.28: "The calibration of the flexible pavement distress models assumed that no
   infiltration of moisture occurred throughout the design period. Thus, the flexible pavement design procedure does
   not allow the designer to choose any level of infiltration at this time." (Part 2 ch. 3 describes infiltration
   levels and the EICM's infiltration model; Part 3 switches it off for flexible design.) DD-2's conclusion: the
   shift from S_opt to S_equil dominates and seasonal oscillations are minor, except freezing, thawing and
   recovery. DD-2 Table 4: non-plastic bases with the water table 1.75-4.9 m down dry to S_equil 5.5-7.5 % against
   S_opt 78 %, which puts eq. 2.3.5 at its cap, **Fenv = 2.00**; a Vermont subgrade with the water table 0.06 m down
   sits at 100 % and **0.66**. **Proposed:** T5's first part is exactly 1-37A's: Fenv from S_equil (water table),
   plus frozen, thaw and recovery, half-monthly, into T4. **Expected consequence, to be tested in the Python check
   (not assumed):** T4's base (276 MPa at optimum) becomes about twice as stiff most of the year and softer only
   after the thaw, so the default lot cracks even less than in Model 3. That agrees with the field record:
   HRT-16-084 finds low-traffic SPS-8 sections under about 5 % fatigue at 15 years in every climate; water
   aggravates load cracking, it doesn't start it.
2. **Water through cracks is real, but nothing calibrated turns it into a modulus.** HRT-20-006 shows base moisture
   rising after cracking in wet-freeze sections; DD-2 found the rainfall oscillations at its 10 sites minor; Ovik found
   rain draining from MnROAD's bases within days. The EICM has an infiltration model (fraction of precipitation;
   DD-4: crack length as an input) but the flexible calibration ran without it. **Options for zack:** (a) leave it out
   until the V thread can check it on SMP section 83-1801 Manitoba (on V's shortlist; in HRT-20-006; and a DD-2 site:
   its base at S_equil 77-88 %, Fenv 1.09-1.16); (b) an uncalibrated aggravator. **Decided: (a), and it is needed later** (Decisions, 2).
3. **Thaw weakening: the EICM is milder and longer than MnROAD measured.** For the build-up's base (Mn/ROAD Class
   6sp: 46 % passing 4.75 mm, so "mostly gravel"; 4.7 % passing 0.075 mm; non-plastic) Table 2.3.9 gives RF = 0.85 and
   Table 2.3.12 a 90-day linear recovery. MnROAD's thin cells measured 0.54-0.85 of the fall modulus in the four
   weeks after thaw (Season II), 0.85-0.91 in late spring (Ovik Table 4.15; cell 27, thin on Class 6sp: 0.65 and
   0.91), Season II lasting "approx. 28 days" (Table 3.9). (Ovik's text, p. 111, says "less stiff by 65 %"; its table
   gives factors of about 0.65: we read the table.) Two other differences now settled by the primary: **the recovery
   ratio is linear in time,** RR = Delta t / T_R (Part 2 eq. 2.3.7, Table 2.3.12: what the software computes); DD-3
   had recommended a suction-based RR, not adopted. **The frozen modulus is 2.5 x 10^6 psi (17,237 MPa) if
   P200 x PI = 0, else 1 x 10^6 psi** (Table 2.3.11); the 3 / 2 / 1 x 10^6 psi values (coarse / silt / clay) are the
   literature averages DD-3 and Part 2 report, not what is used (the Nov 28 draft called this a contradiction in LTRC
   621; it isn't). **Proposed: the EICM as published (what the calibration ran on), MnROAD as the check, the gap
   reported, not tuned.** Decided (Decisions, 1).
4. **Potholes: HDM-III is now in hand; it can be linked, with three decisions.** HDM-III's potholes need **wide
   cracking** (Table 4.1: "interconnected or line cracks of 3 mm crack width or greater, with spalling", AASHTO
   class 4) over at least 20 % of the carriageway, while T4 gives MEPDG's alligator area (all severities, % of lane).
   (a) The link from T4's (and T3's) cracking to ACRW is not in any source in hand; candidates: LTPP moderate-and-high
   fatigue area (moderate allows "slightly spalled") or cracks wider than 3 mm once T3/T4 give widths. **Taken: the 3 mm with spalling definition** (Decisions, 4; to confirm).
   (b) HDM-III's traffic is **YAX, axles of all vehicle classes** (cars too), in millions per lane per year, not
   ESALs: a new input (vehicle counts for the lot). (c) HDM-III predicts area only; potholes as drawn objects need a
   count, size and place: HDM-4 (vol. 6, not filed) counts potholes; LTPP gives only the 150 mm minimum. HDM-III's
   data are Caribbean, Ghana, Brazil and Kenya roads, "because reliable statistical estimation was impracticable"
   (p. 101): empirical by its own account. LTPP shows potholes are rare on maintained sections (0.02 % at 15 years).
   **Proposed:** HDM-III as the pothole model, fed by T4's alligator area through a link zack picks, with YAX as a new
   input; potholes drawn inside the cracked areas once a count and size rule is sourced (HDM-4 vol. 6 wanted); until
   then the area goes to the survey only (ACP 8 totals).

### Equations of the proposal

**Unbound moduli (NCHRP 1-37A Part 2 ch. 3 numbering).**

1. Mr = Fenv Mr_opt (2.3.4); Mr_opt from the build-up (base: T4's 276 MPa; subgrade: 2555 CBR^0.64 psi, which DD-2
   recommends at Level 3).
2. **Moisture** (2.3.5, Table 2.3.8): log(Mr/Mr_opt) = a + (b - a) / (1 + exp(ln(-b/a) + k_m (S - S_opt))); coarse
   a = -0.3123, b = 0.3, k_m = 6.8157; fine (P200 > 50 %) -0.5934, 0.4, 6.1324. Ratio 1 at S_opt (checked by
   arithmetic). Derived: coarse 1.26 / 1.00 / 0.79 / 0.66 / 0.58 at S - S_opt = -0.1 / 0 / +0.1 / +0.2 / +0.3; fine
   1.36 / 1.00 / 0.71 / 0.51 / 0.40; limits 0.49-2.0 and 0.25-2.5. HRT-20-006's eq. 1 prints a = +0.3123 for coarse
   materials: ln(-b/a) would be undefined; the primary has -0.3123 (misprint).
3. **Mass-volume and S_opt** (Table 2.3.3, Level 2; P200 as a decimal times PI, called wPI): S_opt = 6.752 (wPI)^0.147
   + 78 (%), so 78 % for a non-plastic base; w_opt = 1.3 wPI^0.73 + 11 if wPI > 0, else w_opt(T99) = 8.6425 D60^-0.1038,
   reduced for a base course by Delta w_opt = 0.0156 w_opt(T99)^2 - 0.1465 w_opt(T99) + 0.9; G_s = 0.041 wPI^0.29 + 2.65;
   gamma_d,max = G_s gamma_w / (1 + w_opt G_s / S_opt).
4. **Equilibrium saturation** (Table 2.3.12 step 4; DD-2 pp. 32-36): suction h = y_GWT gamma_w (y_GWT the distance from
   the point to the water table); S_equil from the Fredlund-Xing curve S = C(h) / [ln(e + (h/a_f)^b_f)]^c_f,
   C(h) = 1 - ln(1 + h/h_r) / ln(1 + 1.45 x 10^5 / h_r) (h in psi), parameters from Table 2.3.6: wPI > 0:
   a_f = (0.00364 wPI^3.35 + 4 wPI + 11) / 6.895 psi, b_f / c_f = -2.313 wPI^0.14 + 5, c_f = 0.0514 wPI^0.465 + 0.5,
   h_r / a_f = 32.44 e^(0.0186 wPI); wPI = 0: a_f = 0.8627 D60^-0.751 / 6.895 psi, b_f = 7.5, c_f = 0.1772 ln(D60) + 0.7734,
   h_r / a_f = 1 / (D60 + 9.7 x 10^-4). D60 in mm (to confirm in the Python check against fig. 2.3.3); DD-2 caps the
   curves at D60 = 1 mm (p. 33). Build-up's base: D60 about 7.2 mm (derived, log interpolation of the Class 6sp
   gradation), so the 1 mm curve. FU = Mr/Mr_opt at S_equil (Table 2.3.13).
5. **Frozen** (Table 2.3.11): FF = Mr_frz / Mr_opt, Mr_frz = 2.5 x 10^6 psi if wPI = 0, else 1 x 10^6 psi. T4's base:
   FF = 17,237 / 276 = 62 (derived); Part 2 p. 2.3.23: frozen moduli are "20 to 120 times" the unfrozen.
6. **Thawed and recovering** (2.3.6-2.3.7, Tables 2.3.9, 2.3.10, 2.3.12): RF from P200, PI and P4; RR = Delta t / T_R
   (hours since thaw over the recovery period: 90 days if wPI < 0.1, 120 if 0.1-10, 150 over 10); R_equil = FU at S_equil;
   FR = RF + R_equil RR - RR RF if S_equil < S_opt, else FR = R_equil (RF + RR - RR RF).
7. **Layer factor per period** (2.3.13, springs in series over nodes and hours): Fenv = h_total t_total / sum_t sum_node
   (h_node / F_node,t). Worked example in fig. 2.3.9: base 1.45, subbase 0.92 (the Python check reproduces it).
8. **When the layers freeze and thaw: the EICM (zack, Nov 29).** What is in hand:
   - **Surface energy balance** (Part 2 eqs. 2.3.16-2.3.27): Qi - Qr + Qa - Qe +- Qc +- Qh +- Qg = 0; net short wave
     Qs = a_s R* (A + B Sc/100), A = 0.202, B = 0.539 (Midwest), a_s the shortwave absorptivity (0.85 default; 0.80-0.90
     weathered, 0.90-0.98 fresh), Sc percent sunshine, R* extraterrestrial radiation on a horizontal surface (latitude
     and declination; formula not printed); long wave Ql = (Qz - Qx)(1 - N W/100), Qz = sigma Tair^4 (G - J 10^(-rho p)),
     G = 0.77, J = 0.28, rho = 0.074, p the vapour pressure (1-10 mm Hg), Qx = sigma epsilon Ts^4, epsilon 0.93, N cloud
     base factor 0.8-0.9, W = 100 - Sc; convection Qc = H (Tair - Ts), H = 122.93 [0.00144 Tm^0.3 U^0.7 + 0.00097
     (Ts - Tair)^0.3], capped at 3.0 Btu/(h ft2 F); Qh neglected. Air temperature through the day: a sine with its
     minimum just after sunrise and peak in early afternoon, from the daily max and min (p. 2.3.44).
   - **Conduction downward:** one-dimensional forward finite difference with latent heat, to a constant deep ground
     temperature node (pp. 2.3.39-2.3.40); thermal properties: asphalt K 0.44-0.81 Btu/(ft h F), Q 0.22-0.40 Btu/(lb F)
     (Table 2.3.1); dry unbound K by AASHTO class (A-1-a 0.30, A-4 0.22, A-6 0.18 ...) and Q 0.17-0.20 (Table 2.3.5),
     made wet and frozen from the water and ice content (how: not printed); phase change at the freezing point with
     latent heat 80 cal/g (ICM manual); **frost depth is the 30 F isotherm** (p. 2.3.44).
   - **Frozen, then recovering:** a node below the frost line takes FF; once it thaws, RR runs from 0 (item 6).
   **Missing, Wanted:** the finite-difference grid and conduction formulation, the wet and frozen thermal properties
   and the deep ground temperature (Dempsey, Herlach & Patel 1985, FHWA/RD-84/115 vol. 3; Lytton et al. 1990,
   FHWA-RD-90-033; CRREL: Guymon, Berg & Johnson 1986), and the R* formula. **Proposed until they are filed:** the
   standard heat equation with an apparent heat capacity carrying the latent heat between 0 and -1 C (derived, the
   textbook form of what the ICM manual describes), R* from solar geometry (derived, textbook), and the soil's water
   content from item 4. **New climate inputs:** hourly or daily wind speed, percent sunshine (or cloud cover),
   vapour pressure. GHCN-Daily has wind (AWND) for Burlington; sunshine is not in GHCN-Daily (gap; the MEPDG's
   own climate files have it, on InfoPave, blocked).
   **One owner for temperature:** T2 owns the asphalt's temperature (`PavementTemperature`, FHWA-RD-97-103). The EICM
   would compute a second one. Proposed: T5's EICM computes the whole column, but only its base and subgrade
   temperatures are used; the asphalt's stay T2's, and the Python check compares the two at the bottom of the
   asphalt. For the hub.

**Potholes (HDM-III vol. 1, sec. 4.2.4, pp. 101-104; asphalt concrete on a granular base).**

9. Initiation: TMIN = max(2 + 0.04 HS - 0.5 YAX, 2) years (granular base), HS = HSNEW + HSOLD, the surfacing
   thickness in mm. INPOT = 1 if AGE2 - TYCRW >= TMIN and ACRW >= 20, or potholes are already present (TYCRW, the
   surfacing age at which wide cracking started; ACRW, wide cracking in % of carriageway area). For the build-up's 76 mm:
   TMIN = 5.0 years less half the annual million axles (derived).
10. Growth (% of carriageway area per year): Delta APOT = min(Delta APOTCR + Delta APOTRV + Delta APOTP, 10);
    Delta APOTCR = Kpp INPOT min(2 ACRW U, 6) if ACRW > 20, else 0;
    U = (1 + CR)(YAX / SNC) / ((HSNEW + HSOLD) 0.8 W / ELANES);
    Delta APOTRV = Kpp INPOT min(0.4 ARAV U, 6) if ARAV > 30, else 0 (ravelling: no model of ours, so 0);
    Delta APOTP = min(APOT KBASE YAX (MMP + 0.1), 10), KBASE = max(2 - 0.02 HS, 0.3) for a granular base (0.48 for
    76 mm, derived); MMP mean monthly precipitation in m/month; potholed area capped at 30 % (p. 104).
    Volume to area: an average depth of 80 mm, the factor 0.8 W / ELANES m3/lane-km per percent area (p. 102).
    SNC, the modified structural number: HDM-III sec. 4.1.3 (to read before the Python check). Kpp = 1 (default).
    **Two defects in the print:** "NSOLD" in U is HSOLD (no NSOLD exists in Table 4.2); **CR is not defined in the
    pothole section or Table 4.2** (CR elsewhere is the rolling resistance coefficient; CRT the cracking retardation
    time; CQ the construction quality indicator). Paterson 1987 or HDM-4 vol. 6 would settle it: Wanted.

### Inputs, and where they come from

| Input | Value proposed (source) | Arrives from |
|---|---|---|
| Base: gradation (P4, P200, D60), PI, Mr_opt | Mn/ROAD Class 6sp (aggregate profile Table 1, filed for T2): P4 46 %, P200 4.7 %, D60 about 7.2 mm (derived); non-plastic (assumption until a test); Mr_opt 276 MPa (T4) | build-up; Mr from T4's proposed base row |
| Subgrade: P200, PI, D60, Mr_opt | c620 gives only "good, CBR 9"; fine-grained (zack, Nov 29, as T4 assumed); P200, PI, D60 stated assumptions in the Python check | build-up; Mr = 2555 CBR^0.64 (T1, built) |
| **Groundwater table depth** | T4 assumed 10 ft (3.05 m) | **Input (site), already proposed by T4** |
| **Daily air maximum and minimum, year by year; wind speed; percent sunshine; vapour pressure** | GHCN-Daily, Burlington 1991-2020 (max and min filed by T3; wind available, not filed); sunshine: gap | **T3's proposed row, widened** |
| **Axles per lane per year, all vehicles (YAX)**; carriageway width W, effective lanes | none in hand for a lot (gap; a value is needed before potholes run) | **New input (traffic)**, only for potholes |
| Mean monthly precipitation (MMP) | NOAA normals for the site (not filed) | New input (climate), only for potholes |
| Wide cracking ACRW and its start (TYCRW) | from T4's alligator area (and T3's cracks) through a link zack picks | T4, T3 |

### What it drives

- **T4:** Mr(base, subgrade, half-month, year) replaces Model 3's constant Mr; half-month steps in freeze-thaw.
- **Section:** the base and subgrade drawn by state each half-month (frozen, recovering, normal).
- **Plan and survey:** potholed area (ACP 8 totals) once the cracking link is chosen; drawn potholes once a count and
  size rule is sourced. Pumping: not drawn.

### Checks (the Python run, after zack's review)

1. Eq. 2.3.5 against Part 2 figs. 2.3.4-2.3.5 and DD-1 Table 4; the HRT-20-006 misprint shown impossible.
2. **DD-2 Table 4 reproduced:** S_opt, S_equil and the factor for its 7 layers at 5 LTPP sites (e.g. GA base: water table
   4.9 m, 48 kPa, S_equil 5.5 %, factor 2.00; VT subgrade: 0.06 m, 100 %, 0.66) from the Table 2.3.3 and 2.3.6
   correlations; this also settles the D60 unit.
3. Fig. 2.3.9's composite Fenv (base 1.45, subbase 0.92) from its matrix.
4. The EICM temperature column on Minneapolis weather against MnROAD's frost timing (FI from about November 15, thaw
   about March 20, Ovik p. 73; frost depth against MnROAD's sensors if a record is found); its asphalt temperatures
   against T2's `PavementTemperature`; the base through a Burlington year against Ovik Table 4.15.
5. T4's loads chain with the seasonal moduli for the default lot and the c620 rows, against Model 3's constant-Mr run
   and HRT-16-084's SPS-8 record.
6. HDM-III: TMIN and the growth terms against its fig. 4.9 (a)-(d) (initiation against traffic, annual increments,
   enlargement), and the default lot's potholed area with the link zack picks.

### Not in it, and gaps

- **The EICM's conduction formulation, wet and frozen thermal properties, CRREL: Wanted** (FHWA/RD-84/115 vol. 3,
  FHWA-RD-90-033, Guymon et al. 1986; DTIC, NTIS and trb.org refused from this session); a textbook stand-in until then.
- Moisture flow over time (Darcy, unsaturated conductivity): not
  needed, DD-2's equilibrium approximation replaces it.
- **Equilibrium suction under a deep water table:** DD-4 says the y_GWT gamma_w assumption "is not good, particularly
  when the water table is deep"; 1-37A uses it anyway. The later 1-40D EICM (as LTRC 621 restates it) adds the
  Thornthwaite moisture index; not adopted (not the calibration's).
- **HDM-4 vol. 6 (not found) and Paterson 1987 (uploaded by zack, not yet on a branch): Wanted** for the pothole count
  and size, and CR.
- **Water through cracks: deferred, not dropped** (zack). The EICM's infiltration model (ICM manual) is the candidate.
- **Link from our cracks to HDM wide cracking:** no source; HDM-III's own 3 mm definition taken (to confirm); crack widths are a gap in T3 and T4.
- **Pumping (ACP 15): Gap.** HRT-16-084 Table 3: load primary, moisture, subgrade and material contributing.
- **Standing water in ruts and ponding: Gap as a model** (geometry once the lot's grading is an input).
- **Stripping:** left to materials specifications by MEPDG; out.
- **Frost heave:** out of scope.
- **Stress dependence of unbound moduli:** HRT-04-079 finds it often matters more than moisture; MEPDG Level 2-3
  ignores it (Part 2 p. 2.3.22). Out, with MEPDG.

## Next steps

The roadmap (`docs/ASPHALT_ROADMAP.md`) is the tracker; this list is kept short.

Done (Nov 2026): the build-up as data and editable; LTPP survey, distress map and cross-section; the sim split by
concern; the placeholders taken out of the lab (`placeholders` off: it shows the structure only, and the road
does not age yet).

1. **Binder ageing** (scope step 2): read TTI 0-6009-2 (pavement temperature, oxidation kinetics, oxygen
   diffusion with depth, hardening); write the model and its equations here for review; then code it as its own
   file with its own checks. It drives the surface's greying in plan and the hardening with depth in section.
2. **The LTPP section:** verify a candidate on InfoPave (down for maintenance on Nov 27) and take its build-up,
   climate and traffic as the lab's inputs and its distress surveys as the target. Shortlist (unverified): 50-1002
   Vermont, 56-1007 Wyoming, 83-1801 Manitoba.
3. **Thermal cracking** (scope step 3), then **load fatigue** (step 4), each replacing its part of
   asphalt_sim_rules.gd.
