# Asphalt simulator: roadmap

**Every thread working on the asphalt simulator starts by reading this file and ends by updating it.** It shows
the topics, the order they come in, what each one takes in and gives out, its sources and where it stands. The
detail of each model (equations, constants, checks) lives in `docs/ASPHALT_SCIENCE.md`; papers are in
`References/Asphalt/` (see its README).

The goal (from ASPHALT_SCIENCE.md): **an accurate visual representation of an asphalt pavement as it ages, in plan
and in section.** The build-up, the climate and the traffic make one state through sourced equations; the plan,
the section and the distress map are drawn from that state.

## How the topics fit together

Inputs on the left, the topics in the middle, the drawings on the right. Each arrow is a named quantity in the
**shared quantities** table below; a topic may only use what arrives on an arrow.

```mermaid
flowchart LR
  subgraph IN[Inputs]
    BU[Build-up<br/>layers, thicknesses,<br/>materials, CBR, binder grade]
    CL[Climate<br/>monthly air highs and lows,<br/>latitude]
    TR[Traffic<br/>ESALs per year]
    LY[Road layout<br/>lanes, wheel paths, markings]
  end
  subgraph TOP[Topics]
    T1[T1 Structure]
    T2[T2 Binder ageing]
    T3[T3 Thermal cracking]
    T4[T4 Loads:<br/>fatigue and rutting]
    T5[T5 Water and potholes]
    T6[T6 Repairs]
  end
  subgraph OUT[Drawings, T0 UI and graphics]
    PL[Plan:<br/>colour and height map]
    SE[Section A-B]
    DM[LTPP distress map]
  end
  BU --> T1
  BU --> T2
  CL --> T2
  CL --> T3
  TR --> T4
  LY --> T4
  T1 -- slip length, stiffness --> T3
  T1 -- stiffness, subgrade k --> T4
  T2 -- pavement temperature --> T3
  T2 -- pavement temperature --> T4
  T2 -- binder stiffness by depth --> T3
  T2 -- binder stiffness by depth --> T4
  T3 -- cracks --> T5
  T4 -- cracks, ruts --> T5
  T3 -- cracks --> T6
  T4 -- cracks, ruts --> T6
  T5 -- potholes --> T6
  T6 -. overlay: new layer, ageing restarts .-> T1
  T6 -. overlay .-> T2
  T2 -- albedo --> PL
  T2 -- binder stiffness by depth --> SE
  T1 -- layers --> SE
  T3 --> PL
  T4 --> PL
  T5 --> PL
  T6 --> PL
  PL --> DM
  SE --> DM
```

The dotted arrows are the one loop: an overlay (T6) adds a layer to the build-up and starts a fresh surface
ageing, so the build-up is not fixed over time once repairs are in.

**Links deliberately left out** (so nobody adds them by accident):
- Albedo does not feed back into pavement temperature. Pomerantz 2000 measures about -4 C per +0.1 albedo, but
  the LTPP temperature model (FHWA-RD-97-103) was fitted to real, ageing pavements, so its average already
  contains the greying. Adding the feedback would count it twice.
- Cracks do not weaken the structure (T3/T4 back to T1) until T4 is written: MEPDG handles that through its
  damage sum, not by changing the layer moduli.

## Topics

Status: **Done**, **Current**, **Next**, **Later**, **Blocked**. Source status: **Read** (understood and used),
**In hand** (in References, not yet read for this topic), **Wanted** (not in References), **Gap** (no source
found yet).

### T0 UI and graphics (cross-cutting): Current (own thread from Nov 29; review written, waiting for zack)

What it does: turns the state into the LTPP drawings: the plan (colour and height map), the section A-B and the
LTPP distress map with its survey totals; and the lab around them (panels, inputs, readouts, the paper style). It
never makes damage; it only draws and measures what the topics made.

Who draws what: T0 owns the frame of every drawing (layout, sheet, scales, legends, captions, units, line weights,
type, the paper theme) and the lab UI. Each topic draws its own model's features inside that frame (T2 the
stiffness shading and the surface, T3 thermal cracks, T4 crocodile cells and ruts) and adds its own inputs to the
panel. A change to a shared drawing file is agreed in the hub first.

| Source | Status | Used for |
|---|---|---|
| LTPP Distress Identification Manual, FHWA-HRT-13-092 (2014) | Read | Distress definitions, severities, wheel paths (fig. 136), map symbols (figs. 137-138), data sheets |
| MUTCD (marking widths, broken-line pattern) | Read (values only, not filed) | Edge and centre lines |

Code: `asphalt_canvas.gd`, `cross_section_canvas.gd`, `distress_map_canvas.gd`, `asphalt_survey.gd`.
Checks: "LTPP survey keeps the manual's rules", "cross-section slices the road", "clicking the plan moves the
cut", "distress map view shows the survey".

#### Review (Nov 29): the drawings and the panel against the LTPP manual

Looked at: `asphalt_screenshot.gd` at its stages (placeholder road, as the game runs it), and the lab as it runs
(`placeholders` off) in all seven views at years 0, 10 and 30 (a scratch script; not committed). Compared with the
DIM (FHWA-HRT-13-092): appendix A pp. 88-92 (figs. 134, 136, 137, 138 and the text), the blank map form (p. 122),
data sheets 1-3 (pp. 127-129), and the section figures 1 (crack width), 31 (rutting) and 34 (shoving); and the
layered sections of NCHRP 1-37A Part 3 ch. 3 (figs. 3.3.2, 3.3.9). The graphic rules taken from them are listed
in ASPHALT_SCIENCE.md, "T0: graphic standards".

**Distress map (LTPP).** Matches: the fig. 137 symbols (fatigue an outlined area of X's, potholes an ellipse with a
cross, patches solid, edge hatched); circled codes with number, a/b and L/M/H; both wheel paths drawn and bracketed
"Wheel Path"; metres on the bottom and left, feet on the top and right; 0.5 m dashed grid; drawn to true scale
(about 71 px/m both ways, as fig. 138); a comments line under each map; data sheet 1-2 totals by severity; a symbol
legend; the sheet 1 heading. Does not match or missing:
- Empty cells are "-". Data sheet 1's instructions say enter "0" for a distress not found ("a positive indication
  that the distress was not overlooked"). Distresses the sim cannot make (10-13, 15) should then read "not
  simulated", kept apart from 0, as they are now in a note.
- The map form's header is missing: section ID, survey date, raters, pavement temperature, and above all **OWP, IWP
  (wheel path offsets) and LW (lane width)**. Fig. 136: wheel path "location and width MUST be recorded on distress
  maps"; p. 88: the section width goes in the comments on map sheet 1. The form's Sheet Summary and Section Summary
  boxes are missing too.
- The form's map is always 0-5 m across; ours is the lane's 3.65 m. Ours is the more honest scale for one lane;
  keep it, say so in the header.
- Text overflows: the sub-heading ("... 76 mm asphalt / 102 mm ba") and the comments ("block cracking rated over")
  are cut off at the map's edge.
- Labels pile on top of each other and on the symbols on a worn road (year 18: clusters of "8M", "8H", "4aM"
  unreadable). Fig. 138 places each label beside its distress, clear of the others.
- Wheel path edges are drawn heavier than the crack lines; in fig. 138 they are the same weight as the cracks, and
  the grid lighter (dashed). The grid matches.
- Rutting: sheet 3 is a straightedge depth every 15.25 m per wheel path (SPS-3 only); a 10 m section has one
  station. Ours gives the mean and max over the wheel path, labelled as a 1.2 m straightedge. Fine as a summary;
  the row should say it is not sheet 3's format.

**Section A-B.** Matches: fig. 31's frame (A and B at the ends, the centreline, the shoulder hatched as in fig. 136,
a labelled leader for rut depth); crack width between two inward arrows as fig. 1; a horizontal 1 m bar and a
vertical 50 mm bar; "Depth drawn 10x" stated; layer labels with thickness in mm and inches (c620 is in inches);
a legend and a two-line caption. Does not match or missing:
- The centreline mark is a "C" with a small "L" drawn beside it (it reads as "C"); the DIM's mark is the
  centreline symbol (C and L overlapped).
- "Crack Width 21 mm (1)" is written across the surface line; rut labels collide with "Pavement Edge". The DIM
  puts every label clear of the lines, on a leader.
- "SECTION A-B" is made bold by drawing it twice, one pixel apart; shoulder tags are 7 px (unreadable at 1080p).
- About 70 px of empty panel between the subgrade and the legend.
- The legend lists heavy patch, cold patch and the placeholder crack depth even when nothing of the kind is drawn
  (`placeholders` off). A legend should list what is on the drawing.
- The shoulder is drawn as a hatched block to the depth of the base. No input describes the shoulder's build-up;
  label it as a schematic or draw only its surface.
- "CBR 9 (Mr ~72 MPa)": Mr = 2555 CBR^0.64 is "Wanted (primary text not read)" in T1. Not a vetted readout yet.
- Plan and section are at different horizontal scales (about 51 and 103 px/m) and not aligned, so a point on the
  cut line is not above the same point in the section. In a drawing set a section is projected from its plan at
  the same scale.
- The cut marks on the plan point along the cut line. They should point the way the section is viewed (across
  it). This is ordinary drafting practice, not from the DIM: listed as a proposal, not a rule.

**Plan (Colour, Height, Both, Colour + relief, 3D preview).** With `placeholders` off the plan is T2's flat albedo
grey with the MUTCD paint; the shoulders carry a gravel texture. The DIM draws its plans (figs. 1, 3, 31, 34, 136)
as line drawings with a dashed centreline marked with the centreline symbol, the edge stripe, the shoulder
hatched and a "Traffic" arrow. Missing in ours:
- Any frame: no title, no scale (bar or axes), no stationing along or offset across, no direction-of-travel
  arrows (the panel's subtitle says traffic runs up the right lane and down the left; the drawing doesn't), no
  caption with year and section.
- The plan runs up the screen, the distress map left to right (as LTPP does). Nothing links the two orientations.
- Height and Both: no key from grey to mm. Relief: its 6x slope exaggeration and light direction are not stated.
  3D preview: no scale.
- With `placeholders` off the height, relief and 3D views show a flat road (the paint is 0.8 mm): nothing sourced
  to show yet.
- The shoulder's gravel texture has no source (the subtitle's "gravel shoulders" is a layout choice, not a model).

**Type and line weights, all drawings.** The panel is set in a serif (Times family, `paper_theme.tres`); the
drawings use Godot's fallback sans (`ThemeDB.fallback_font`, not chosen), at 7 to 12 px. The DIM sets its figures
in a plain sans and its data sheets in a typewriter face. The canvases use eleven line widths (0.5 to 4.5 px); the
DIM's drawings use about three (light grid and hatching, medium distress lines and outlines, heavy frame).

**The panel: vetted inputs and readouts.**

| Item | Feeds | Vetted? |
|---|---|---|
| Asphalt (50-300 mm) | T1 slip length (Li & Marasteanu eq. 4), T2 depth, section | Yes; the range is not checked against Li & Marasteanu's data |
| Binder grade PG (46-82, step 6) | T2 (NCHRP 973 eqs. 26-27) | Yes at 64; the range should be the one 973's fit covers (to check in ch. 4) |
| Aggregate base (100-600 mm) | Only the section drawing (slip length uses the base's C and tan phi, not its thickness) | It moves nothing modelled; keep as a build-up input, say it is drawn only |
| Subgrade CBR (3-20) | Mr and k (T1, "Wanted"), wheel spread (uses the uncited 3 GPa warm modulus) | No |
| Seed | Only the placeholder road | No: does nothing with `placeholders` off |
| Readout "wheel spread 0.17 m (Westergaard)" | T1, to be replaced in T4 | No (3 GPa uncited) |
| Readout "Sources: References/Levels/c620content.pdf ..." | | Sourced, but a file path, and it repeats the line above |
| Readout "Simulated so far ... see docs/ASPHALT_SCIENCE.md" | | Status prose, not a readout |
| Views Height, Both, Colour + relief, 3D preview | | Flat with `placeholders` off (above) |
| Timeline 0-30 years | | No ticks or year labels |

Also: `asphalt_screenshot.gd` turns `placeholders` on for every shot, so none of its section and map shots show
the lab as zack runs it.

#### Proposals, in order (each one commit, its own check; for zack's review before any code)

1. **Legibility bugs.** Fit the map's sub-heading and comments to the sheet; place map labels clear of each other
   and of the symbols (beside the distress, as fig. 138, with a short leader when crowded); section labels on
   leaders clear of the lines; the centreline symbol drawn as one mark; no double-drawn bold.
2. **Only vetted inputs and readouts on the panel.** Hide Seed while `placeholders` is off; take Subgrade CBR off
   the panel, and the Mr and wheel spread readouts off the panel and the section, until T1's sources are read; mark
   Aggregate base as "drawn only"; set the PG and asphalt ranges to what the sources cover; one source line, by
   name, not file path; the section legend lists only what is drawn.
3. **One frame for every drawing**, from the DIM's figures: a title block (drawing, section, year, build-up,
   climate), a scale bar (1 m) and the exaggeration where there is one, stationing in m along and offset across,
   direction-of-travel arrows per lane, the centreline and edge stripe named, a caption. The plan gets it first.
4. **Plan and section as one drawing set.** Same horizontal scale, the section projected under the plan so the cut
   lines up; cut arrows across the cut, pointing the way the section is viewed.
5. **Distress map to the form.** Header with section, survey year, OWP, IWP and LW; "0" for none found and "not
   simulated" kept apart; Sheet Summary box; the rutting row says it is a wheel-path summary, not sheet 3.
6. **Three line weights and one typeface.** Light (grid, hatching), medium (distresses, outlines, wheel paths),
   heavy (frame, section outline). One sans, bundled with the project rather than the fallback font, in three
   sizes (no text under 9 px); the panel in the same face. The paper theme stays.
7. **Keys for the other views.** Height: a grey-to-mm key; Relief: exaggeration and light stated; 3D: a scale.
   While `placeholders` is off and the surface is flat, show them with a note that nothing has height yet, or hide
   them (zack's choice).
8. **Screenshots of the lab as it runs.** `asphalt_screenshot.gd` also writes each view with `placeholders` off.

Not proposed (other topics' content): what the plan's surface looks like (T2 step 6b), the crack, fatigue and rut
geometry (T3, T4), the stiffness shading (T2).

Steps:
- [x] Review and proposals (this section; ASPHALT_SCIENCE.md "T0: graphic standards") **-> zack's review**
- [ ] 1-8 above, in the order zack keeps

### T1 Structure: Done (first pass)

What it does: from the build-up, works out how the pavement spreads stress: the slip length (spacing of
shrinkage cracks), the Westergaard radius (size of fatigue cells) and the subgrade support.

```mermaid
flowchart LR
  BU[Build-up: h, E, nu, sigma_t, rho, C, tan phi, CBR] --> XC[Slip length Xc<br/>Li and Marasteanu]
  BU --> MR[Subgrade Mr, k<br/>from CBR]
  MR --> RW[Westergaard radius]
  BU --> RW
  XC --> T3[to T3]
  RW --> T4[to T4]
```

| Source | Status | Used for |
|---|---|---|
| c620 parking lot design guide, Table 3B (`References/Levels/c620content.pdf`) | Read | Baseline build-up: 3.0 in asphalt on 4.0 in aggregate, CBR 9 |
| Li & Marasteanu 2005, low-temperature crack spacing | Read | Slip length eq. 4; MnROAD material values (Table 4) |
| Mr = 2555 CBR^0.64 (MEPDG), k = Mr / 19.4 (AASHTO 1993) | Wanted (primary texts not read) | Subgrade support |
| Layered elastic analysis (Burmister; MEPDG) | Wanted | Replaces Westergaard when T4 starts |

Code: `pavement_layer.gd`, `pavement_buildup.gd`, `assets/asphalt/buildups/`, helpers in `asphalt_sim_state.gd`.
Check: "the build-up can be edited". Open item: the asphalt's warm modulus (3 GPa) has no citation; T2's binder
stiffness and NCHRP 973 chapter 6 should replace it.

### T2 Binder ageing: Current

What it does: hardens the binder year by year, fastest at the surface and in hot weather. In section: binder
stiffness drawn as a gradient through the asphalt. In plan: the surface greys (albedo rises).

```mermaid
flowchart LR
  CL[Climate: monthly air highs, lows, latitude] --> PT[Pavement temperature<br/>LTPP eqs. 7, 8 + daily cycle]
  PT --> K[Surface kinetics<br/>NCHRP 973 eqs. 1-3]
  HPG[Binder grade HPG] --> G0["log G*0 and M<br/>eqs. 26, 27"]
  G0 --> K
  K --> D[Stiffness with depth<br/>eq. 22]
  D --> SE[Section gradient]
  D --> AL[Albedo<br/>Pomerantz, calibrated]
  AL --> PL[Plan grey]
  D --> NEXT[to T3, T4]
  PT --> NEXT
```

| Source | Status | Used for |
|---|---|---|
| NCHRP 973 (Kim et al. 2021), ch. 2, 4, 5, Table 9 | Read | The Pavement Aging Model |
| NCHRP 871 (Kim et al. 2018), Table 16 | Read (that table) | Corrects 973's misprinted Af |
| FHWA-RD-97-103 (Mohseni 1998) | Read | Pavement temperature from air temperature |
| Pomerantz et al. 2000, LBNL-43442 | Read | Albedo against age, fig. 1 |
| NOAA 1991-2020 monthly normals (Burlington VT, Concord CA) | Data, collected | Climate input |
| NCHRP 973 ch. 6 (AMAC: binder to mixture) | In hand | Hands stiffness on to T3 and T4; read when T3 starts |
| TTI 0-6009-2 (Glover et al. 2014) | In hand | Background only; the model does not use it |
| FHWA-RD-98-087 Superpave summary (1998) | Read | Gradation limits and volumetrics for the surface composition (step 6b) |
| Pomerantz et al. 2000, Table 1 and p. 3 | Read | Binder 0.05, aggregates 0.10-0.28, chip seal 0.67 of aggregate, 15 / 85 % by volume (step 6b) |
| Mn/DOT 97-06 (1997), Tables 2.1 and 3.5: MnROAD mix and cell 18 as built | Read | Gradation, volumetrics and rock types of the surface (step 6b) |
| Mn/ROAD aggregate profile (1996), Table 1 | In hand | Base gradation (Class 6sp), for the section's base later |
| LTPP AG04 gradation for the section | Wanted (InfoPave) | Replaces cell 18's when the section is verified |
| TRR 2676 (2022), albedo change mechanism (abstract) | Read | Oxidation leaves albedo at 0.05; abrasion exposes aggregate (step 6b) |
| NCAT 19-09 (2019), Quantifying Pavement Albedo | Read (model, ch. on asphalt) | Albedo against age and aggregate grayscale, field (step 6b) |
| FHWA-HRT-25-100 (2025) macrotexture TechBrief; VTRC 23-R15 (2023) | Read | MPD target for the packed surface: 0.35 mm predicted, 0.39-0.49 measured (step 6b) |
| FHWA AIMS2 HIF-11-030 (aggregate shape) | Read | Shape check: Xu stones sphericity 0.70, gravel 0.68-0.70, granite 0.60-0.68 (step 6b) |
| Xu et al. 2010, polyhedral aggregate generation and packing | Read | Stone shapes and packing (step 6b; prototype `docs/asphalt_checks/stone_packing.py`: 38.5 % stone against the mix's 38.1 %) |
| Herold & Roberts 2005, spectral ageing of asphalt roads | Read | What ageing, cracks, ravelling and repairs do to reflectance (step 6b) |
| Physics-engine / DEM packing of asphalt (Wan et al.) | Not needed for the bulk | The stones float in the mastic at 38 %; random packing guided by a free-space map reaches it |
| Mastic level at the surface; stone orientation under compaction | Gap (searched; Airey & Collop orientation paper refused by its repository) | Makes MPD a check instead of a calibration (step 6b) |
| TRR 2676 (2022) full text | Paywalled (abstract read) | Abrasion procedure and numbers (step 6b) |
| RVE size of asphalt (Romero & Masad 2001; Kim et al. 2009) | Paywalled (summaries read: 50-60 mm for dense-graded; Materials 2024 mortar RVE read online) | Tile size; our 50 vs 100 mm check agrees (step 6b) |
| Wang / corner tiles (Lagae 2007 thesis, filed; Cohen et al. 2003, host blocked) | Read, used | Corner-tile road: 16 tiles, no overlaps, 38.5 % stone, seams not visible (`docs/asphalt_checks/corner_tiles.py`, step 6b) |
| Surface wear rate under traffic | Studded tyres in hand (Alaska 2019, WSU 2018, filed); ordinary tyres Gap | Wear depth against time and traffic, for the exposure (step 6b, then T4; studded wear is winter climate in Vermont) |

Steps (one commit each, each with its own check):
- [x] Model written up for review (ASPHALT_SCIENCE.md, Model 1)
- [x] Whole chain checked in Python (`docs/asphalt_checks/binder_ageing_chain.py`)
- [x] 1. Climate resource with the NOAA normals and latitude (`SiteClimate`, `assets/asphalt/climates/`; check "climate holds the NOAA normals")
- [x] 2. Pavement temperature: reproduces the Python chain's hours above 20 C (`PavementTemperature`; Burlington 4,399 h, Concord 5,600 h, -8.4 to 50.0 C and 4.9 to 53.8 C at the surface; checks "LTPP pavement temperature equations", "pavement temperature matches the chain")
- [x] 3. Surface kinetics and depth: reproduces the chain table (`BinderAgeing`; Burlington surface 0.96 / 1.75 / 2.47 at 1 / 5 / 10 years, Concord 1.05 / 1.97 / 2.74; checks "NCHRP 973 kinetics constants", "binder ageing matches the chain", "binder hardens with age, most at the surface", "a hotter climate ages the binder faster")
- [x] 4. Binder grade on the build-up; inputs from HPG (PG 64: 0.72, 0.832) (`PavementLayer.binder_hpg`, 64 on the c620 preset; `BinderAgeing.unaged_log_g()`, `susceptibility()`, `for_layer()`; check "binder grade sets the ageing inputs"; lab box added in step 5)
- [x] 5. Section draws the stiffness gradient (`CrossSectionCanvas`: asphalt shaded paper to grey from unaged binder to log abs(G*) 4.5, 24 bands, under the stipple; PG and top/bottom log abs(G*) in the layer label. The sim takes a `site_climate` (Burlington by default) and caches `binder()` per climate and grade, aged by `surface_age()`, so a placeholder overlay restarts it. Lab: Binder grade PG box. Check "the section's stiffness gradient is the model's")
- [ ] 6. Plan grey from albedo. **Reopened (zack, Nov 27):** the first version greyed a ChatGPT photo and scaled it with two constants measured off our own render; neither is data. Now: `BinderAgeing.albedo()` (a_fresh 0.04, a_limit 0.13, p0 0.15, Pomerantz fig. 1) and `AsphaltSim.albedo()`; with `placeholders` off the plan is drawn **flat** at the albedo as a linear reflectance (white paper = 1), no texture. Checks "albedo follows Pomerantz", "the plan is drawn at the model's albedo". Next: the surface made of what it is made of (6b)
- [x] 6b. Surface composition: **Python model accepted (zack, Nov 29): corner tiles kept as built (the ctest3 set); surface variability and the Cohen diamond tiling deferred.** Earlier: **written up for review (ASPHALT_SCIENCE.md, Model 1b, with a second pass: wear not oxidation drives the albedo, Jolt packing of low-poly stones, macrotexture from the stones checked against MPD) and checked in Python (`docs/asphalt_checks/surface_composition.py`); waiting for zack's review before code.** Mix: MnROAD cell 18 wear course (Mn/DOT 97-06). Original note: binder (0.05) and exposed aggregate (its measured albedo, Pomerantz Table 1: 0.10-0.28) drawn as stones; exposed fraction from the surface ageing up to the chip-seal ceiling (0.67 +- 0.11 of the aggregate's albedo); stone sizes from the gradation, area fraction from the volume fraction (Delesse). The mean albedo then comes out of the picture and becomes a check. Gradation limits in hand: FHWA-RD-98-087 (12.5 mm control points, restricted zone, VMA 14 %, air voids 4 %); an actual curve wanted: LTPP AG04 for the section (InfoPave), or MnROAD cell 18's job-mix formula (AC-20 = PG 64-22, the build-up's strength source; MnDOT library host blocked from this session). Aggregate albedo: Pomerantz Table 1 for now (option A, zack). Gaps: binder lightening with oxidation; aggregate weathering (rock oxidises too: iron staining, feldspar to clay); aggregate shape. The section must draw the same stones: one 3D stone field that the plan (z = 0) and the section (the cut) both slice, so scrubbing the cut moves through it
- [x] 6c. Stones into the lab, in three parts, one commit each:
  - [x] 1. Bake: `docs/asphalt_checks/bake_stone_tiles.py` writes the accepted corner-tile set into `assets/asphalt/stones/`: `cell18_share_atlas.png` (for each of the 16 tiles, the share of each 5 mm cell where stone shows, at 10 wear depths) and `cell18_corner_tiles.tres` (`StoneTileSet`: atlas, mean share against wear, binder and stone albedo, worn depth against age). Worn depth against age is inverted from Pomerantz fig. 1 (Concord) through the stones: 0.31 / 1.28 / 1.80 mm at 1 / 3 / 5 yr, a calibration until T4 gives wear. Mean share 22.1 % at 0.5 mm, 43.8 % at 2 mm. The bake takes 5 s. Checks "stone tile set baked", "stone albedo against age follows Pomerantz"
  - [x] 2. Plan from the stone shares: with placeholders off, `asphalt_base.gdshader` draws each 5 mm cell at binder + (stone - binder) x share from the atlas; `AsphaltCanvas.stone_tiles` (set on the lab's colour plan) lays the 100 mm tiles from corner colours (`StoneTileSet.corner_colours`, seeded by the sim's seed and surface, so an overlay gets new stones). The worn depth is the one whose mean albedo is `AsphaltSim.albedo()`, so the binder model (and its climate) still sets how fast the plan greys; the Concord table in the set stays as the reference. Measured on renders: drawn mean within 0.0005 of the model at 0-20 yr, fresh flat at 0.04, cell spread sd 0.016-0.027; the tile seams leave about +-2 % across a tile. Check "the plan is drawn from the stones". Follow-up (zack, Nov 29): the lab plan is now 200 px/m (2000 px for 10 m), so one pixel is one 5 mm cell; checked in the same check. The faint marks zack saw were not that, though: folded by the 100 mm tile, half the pixel variance is a pattern fixed in tile position, because the corner patches and edge strips (shared by every tile with those corner colours) cover about 69 % of each tile, and a distinctive stone cluster in a corner patch recurs every 10 cm. Options, not started: more corner colours (3 colours = 81 tiles, each part shared by fewer tiles), or a narrower seam band
  - [x] 3. Section: `StoneDetail` (`StoneDetailCanvas`, beside the plan in Plan + section) draws 150 mm of the wear course at cut A-B at true scale, following the cut. `bake_stone_tiles.py` also writes `cell18_section_atlas.png`: each tile cut through the middle of each row of cells at 0.5 mm, each stone's pixels holding how deep it reaches (so whether it is held when worn is the plan's rule). `StoneTileSet.section_slice` lays the tiles by the plan's corner colours (`surface_seed`, shared) and drapes the fresh surface over the stone tops (render_road.py's 18 mm closing plus film); `worn_surface` wears it to the plan's worn depth: mastic down to the worn level, held stones standing to their tops, stones wholly above it ravelled out. Section bake: 38.6 % stone (mix 38.1 % by volume); stone showing 25.4 / 45.6 % at 0.5 / 2 mm against the plan's 22.1 / 43.8 % (the 0.5 mm depth pixels count tops up to 0.25 mm under the worn level). In the lab, four 1.5 m cuts: 40.2 % stone, 25.1 / 48.8 % showing, fresh MPD 0.45 mm (Python 0.41; measured 0.39-0.49), all within the sampling range of four lines. Check "the stone detail cuts the plan's stones". Follow-up (zack, Nov 29: the worn depth didn't show): the rolled level (0) dotted, the worn depth dimensioned beside the detail, and a close-up of the top (detail E: 25 mm by the top 6 mm, 6x detail D, 1 mm ticks) marked on detail D
- [ ] 7. Roadmap and science register updated

### T3 Thermal cracking: Current (research; Model 2 checked in Python, waiting for zack's review)

What it does: in cold weather the aged, stiffer layer shrinks, the base holds it back and it cracks across the
road where the restrained stress reaches the mix's strength, at a spacing set by the slip length. Places the
transverse cracks, their depth and their seasonal opening. Model: ASPHALT_SCIENCE.md, Model 2.

```mermaid
flowchart LR
  CLD[Daily air minimum<br/>year by year: NEW input] --> PT
  PT[Pavement temperature<br/>T2, built] --> ST
  LG["log abs(G*) by depth and year<br/>T2, built"] --> AA["Ageing shift aA<br/>AMAC eq. 51, c 1.71"]
  MIX[Mix data: creep compliance,<br/>alpha with Tg, strength<br/>Mn/DOT 2007-43] --> RX[Relaxation modulus<br/>TCMODEL eqs. 24-29]
  AA --> RX
  RX --> ST[Restrained thermal stress<br/>by depth, eqs. 30-32]
  MIX --> ST
  ST --> IN{"stress >= strength<br/>and segment >= 2 Xc?"}
  XC[Slip length Xc<br/>T1, built] --> IN
  IN --> CR[Crack at segment middle,<br/>down to where stress < strength]
  CR --> W[Seasonal opening<br/>derived]
  CR --> OUT[to T0 plan, section, survey;<br/>to T5, T6]
  W --> OUT
```

| Source | Status | Used for |
|---|---|---|
| Li & Marasteanu 2005 | Read (for T3) | Strength criterion; slip length eq. 4; spacing 1.5 Xc; Jones alpha eq. 3; MnROAD spacings; TCMODEL predicted none there |
| Chen et al. 2022 | Read (for T3) | Halving: mean spacing 3/4 of the largest (= Li's 1.5 Xc, derived); measured asphalt alpha 15-22 x 10^-6/C |
| Bohn et al. 2005; Shorlin et al. 1999 | Read (for T3) | New crack near a domain's middle; 90 deg junctions; spacing proportional to thickness |
| Mn/DOT 2007-43 (Marasteanu et al.), low-temperature cracking pooled fund | Read (ch. 2, 3-6, 9); filed this thread | TCMODEL as implemented (eqs. 22-40); PG 64-22 mix data (creep, strength, dilatometric alpha, TSRST); MnROAD cores; TCMODEL against field (Table 9.1) |
| MassDOT 24-067 (Von Quintus et al. 2024) | Read (ch. 5.1); filed | Current TC equations; 2018 calibration kt = 3e-7 MAAT^4.0317 |
| NCHRP 973 ch. 6 (AMAC) | Read | Binder log abs(G*) change to the mix's modulus master curve shift (eq. 51). **Gives modulus and fatigue, not strength** (corrected) |
| FHWA-HRT-16-084 (2019) | Read (ch. 1); filed | Mechanisms; widths grow over time (no rate) |
| NCHRP 1-37A Appendix HH (2003), field calibration of TCMODEL (`nchrp_1-37a_2003_appendix_hh_...`, zack) | Read (main text, Annex A ch. 2 and 4, Annex B, Annex C conclusions) | TCMODEL in full: alpha (eq. 2.1, passes TSRST), stress, Paris law with sublayers, lognormal crack sites, calibration; MnROAD AC-20 cores (Table A-1) |
| NCHRP 1-37A Part 3 ch. 3; aashtowarepavementme.org documents | Wanted (trb.org and aashtowarepavementme.org refused by this session's network) | Background |
| AASHTO MEPDG Manual of Practice, 2008 interim edition (`AASHTO08.pdf`, zack) | Read (5.2.4) | TCMODEL equations from the primary text; kt by input level |
| NRC Canada RR-216 (Ali 2005); Maryland SHA vol. 2 (Schwartz & Carvalho 2007) (zack) | Read (TC sections) | TC amount is ft per 500 ft, at most 200 of 400; TCMODEL does not age the mix |
| Lytton, Shanmugham & Garrett 1983, TTI 284-4, thermal fatigue cracking (`lytton_1983_tti_284-4_...`) | Read (ch. 2, 3, 5) | A thermal-fatigue law (dc/dN = A dK^n; n, A from tests; inch-psi units); Michigan verification |
| SHRP-A-357 (Lytton et al. 1993) | Wanted (onlinepubs.trb.org blocked) | TCMODEL's development |
| AAPTP 06-01 (Blankenship et al. 2010), non-load associated cracking of airfield HMA (`Report.Final.06-01.pdf`, zack) | In hand (executive summary read) | Ageing-driven (block) cracking onset thresholds: G'/(eta'/G'), Delta Tc, mix m-value, DC(T) energy |
| Hiltunen & Roque 1994; Jones et al. 1968 (AAPT) | Wanted (paywalled) | Originals of TCMODEL and of alpha's volumetric estimate |
| Thermal contraction coefficient of the mix | **Sourced** (was Gap): measured, Mn/DOT 2007-43 Tables 6.19, 6.22 | Thermal stress |
| Crack width growth over the years | Gap (Alaska AK-RD-86-26 host refused; LTPP surveys in InfoPave, blocked) | LTPP severity (L/M/H by width) |
| Block cracking | Gap: the criterion predicts no longitudinal crack inside a 3.65 m lane (needs 2 Xc = 5.4 m) | Block cracks |

New quantities Model 2 needs (proposed; to agree in the hub before any code, then added to the shared table):

| Quantity | Unit | Made by | Note |
|---|---|---|---|
| Daily air minimum, year by year | C | Input (climate) | NOAA GHCN-Daily for the site; the normals never crack anything |
| Mix contraction: Tg, alpha_g, alpha_l | C, 1/C | Input (asphalt layer) | Mn/DOT 2007-43 |
| Mix creep compliance master curve (unaged) and its aT | 1/Pa, - | Input (asphalt layer) | Mn/DOT 2007-43 Table 6.5 |
| Mix low-temperature strength sigma_t and its scatter | Pa, - | Input (asphalt layer) | Replaces the build-up's 2.27 MPa, which T1's slip length uses: one owner |
| Ageing shift aA(z, year) | - | T3 (AMAC) | From `BinderAgeing.log_g()` |
| Thermal stress sigma(z, t) | Pa | T3 | |

Steps (one commit each; stop for zack's review where marked):
- [x] Sources read and filed; Model 2 written up (ASPHALT_SCIENCE.md) **-> zack's review**
- [x] Decisions (zack): daily climate = Burlington GHCN-Daily 1991-2020 (`docs/asphalt_checks/data/`); strength =
  TSRST 2.92 MPa
- [x] Whole chain checked in Python (`docs/asphalt_checks/thermal_cracking_chain.py`; results in Model 2). Passes:
  master curve, Soules recursion, Li's Table 4, halving (1.35 Xc), the ageing / colder / thicker trends, MnROAD's
  cracks in winter 1995-96. **Fails: TSRST with the measured alpha (-20.7 against -25.9 C); AMAC over-hardens at
  low temperature against aged MnROAD cores.** Also: all cracks in one winter, half the field's scatter, few
  full-depth cracks.
- [x] Appendix HH read (Nov 28): alpha from its eq. 2.1 passes TSRST (-25.4 against -25.9 C); TCMODEL's crack sites
  and Paris law give the progression; TCMODEL has no ageing. **Revised proposal in Model 2 -> zack's review**
  (sites from the frictional model, growth from TCMODEL; alpha from eq. 2.1; MnROAD AC-20 core properties;
  ageing: a, b or c)
- [x] Ageing from T2 (zack). Second run (`--revised`): AMAC c fitted at low temperature to MnROAD 19 cores = 0.54
  (one fitted number); TSRST -25.2 C; fracture temperature warms with age plausibly; cracks start winter after
  winter (Burlington 2008-09, 2014-15). TCMODEL's Paris term is negligible: growth is its strength jump, and with
  the IDT strength no Burlington crack goes through; MnROAD 1995-96 now missed. **Proposal: one strength (TSRST)
  for starting and deepening -> zack's review**
- [x] Option c (zack): per-site strength sets the depth, no lognormal. Depth study (`--depth`): T2's temperatures
  match Minnesota sensors to 2 C; the stress falls with depth mostly because of the ageing gradient (NCHRP 973's
  1 cm skin); cracks stop at 1-5 cm, none through; a crack-tip (toughness) rule doesn't go deeper; MnROAD's miss is
  the reference mix's strength (2.92 against AC-20's 2.23-2.44 MPa). **Choices (a) shallow ageing cracks, (b) the
  build-up's own strength, (c) a thermal-fatigue law -> zack's review**
- [x] Decision (zack): (a) shallow ageing cracks; keep looking for (c)
- [ ] (c) Thermal fatigue: Lytton et al. 1983 (TTI 284-4) filed. It is TCMODEL's source for n and A: its lab law
  (log A from n, eq. 35) gives A about 10^7 larger than TCMODEL's calibrated form, and settles the units (inch, psi).
  Read in full (Nov 29): its K is an elastic regression on air temperature (eq. 25) and its n comes from the 25 C
  relaxation slope, so its A can't be grafted onto our chain; its Michigan fit is R2 0.17-0.40. Eq. 35 reproduces its
  Table 3. Run as published on our weather, it takes the first crack through in about 2 years everywhere
  (`therm_lytton_1983.py`). The two sourced rates differ by 10^7 and neither works; a rate between them would be one
  fitted number. **-> zack's review: fit A to MnROAD / LTPP crack counts, or stay with (a)**
- [ ] 1. Daily climate input and the new layer inputs (shared table rows agreed in the hub first)
- [ ] 2. Relaxation modulus with the AMAC shift, by depth and year (own file)
- [ ] 3. Restrained thermal stress through the winter, by depth (own file)
- [ ] 4. Initiation and halving: cracks placed in the sim, with depth
- [ ] 5. Drawn: plan, section, distress map; seasonal opening
- [ ] 6. Checks between topics (thicker layer, aged binder, colder climate)
- [ ] 7. Roadmap and science register updated

### T3b Block cracking: Current (research; Model 3b second pass written up, waiting for zack's review)

Why (zack, Nov 28): severe block cracking in warm-climate parking lots, which neither T3 (needs cold) nor T4
(c620 lots at design traffic don't alligator-crack in 20 years) explains. What it does: decides when an aged surface
is close to block cracking and when it has cracked, from the binder's ageing. Model: ASPHALT_SCIENCE.md, Model 3b.
**Short version (Nov 29): the cause is agreed (oxidation lowers the phase angle, so slow nightly cooling stresses
can't relax; worst on hot, porous, untrafficked surfaces). A binder criterion exists, but it is lab-defined with
thin field support, and there is no route to it from T2's binder at 64 C. Block size, amount and severity have no
source; depth is "near the surface" only. Nothing is drawable yet.**

```mermaid
flowchart LR
  LG["log abs(G*) at 64 C, by depth and year<br/>T2, built"] -. "no route: NCHRP 871 App. D not found;<br/>needs a low-temperature ageing model" .-> LT["Binder at low temperature:<br/>delta Tc (BBR) or Glover-Rowe at 15 C<br/>NEW shared quantity"]
  LT --> CR{"delta Tc <= -2.5 C warning<br/>delta Tc <= -5.0 C cracked<br/>AAPTP 06-01, IS-240"}
  VA[In-place air voids<br/>Indiana SR 13] -.-> LT
  CR --> OUT[Block cracked area in plan;<br/>ACP 2]
  SZ[Block size, stress model,<br/>amount, severity] --> GAP[Gap]
  FR["Frictional halving (Model 2)<br/>13-27 m2: too big"] -. check only .-> GAP
```

| Source | Status | Used for |
|---|---|---|
| AAPTP 06-01 final report (2010), Blankenship, Anderson, King, Hanson (filed by zack Nov 29) | Read (all) | The block cracking study: mechanism hypothesis (low phase angle against slow cooling); delta Tc 2.5 / 5.0 C and G'/(eta'/G') 9.00E-04 limits; four field pavements, none heavily cracked; cracks near the surface. Misprint found: the 3 cm limit is 3.00E-03, not 1.00E-03 |
| Asphalt Institute IS-240 (2019) (filed by zack Nov 29) | Read (ch. 2, 5-9) | Delta Tc's origin and sign change; Indiana SR 13 (map cracking at 8.3 % voids, delta Tc <= -5 C); NCAT and PANYNJ cases |
| PAVER airfield distress manual (2009) (filed by zack Nov 29) | Read (distresses 41, 43) | Blocks 0.3-3 m a side; shrinkage and daily cycling; severity with spalling |
| FHWA-HRT-16-084 (2019), Table 3, ch. 9, fig. 163 | Read | Cause; LTPP climate effects on the pooled durability distress; fig. 163 as a check. **Fig. 89 is a definition, not a prediction** |
| LTPP DIM (FHWA-HRT-13-092), ACP 2 | Read | Definition, 0.1-10 m2, 15 m minimum, severities |
| Glover et al. 2005, TTI 0-1872-2 (filed Nov 28) | Read (ch. 1, 4, 6) | Field ductility record; ductility = 0.23 (G'/(eta'/G'))^-0.44 (loose at low ductility on AAPTP's data) |
| NCHRP 871, ch. 3 | Read (that part) | GR defined; "highly correlated with log G\* at 64 C" |
| NCHRP 871 Appendix D | **Not found (zack, Nov 29)** | Would have given the route from T2 |
| Shahin & McCullough 1972, CTR 123-14; Darter et al. 2014, FHWA-AZ-14-606 (filed Nov 28) | Read | Thermal-fatigue frame (cross-check only); Arizona's warm-climate wide cracks |
| Bohn 2005; Shorlin 1999; Li & Marasteanu 2005 (Model 2) | Read | Frictional halving: **withdrawn as the block size** (too big, and AAPTP argues against it); kept as a check |
| NCHRP 09-59 final report (Christensen: Glover-Rowe, R-value, ageing); NCHRP 09-60 final report (WRI: Black Space and durability); Bennert et al. (PANYNJ: PAV hours against field years) | Wanted (candidates for the route from T2) | A low-temperature binder ageing model T2 could own |
| Kandhal 1977 (ASTM STP 628); Anderson et al. 2011 (J. AAPT 80); Rowe 2011; ASTM D6433 | Wanted (paywalled) | Originals |
| Block size; the stress model; ACP 2 area against age (LTPP yearly); traffic as an aggravator | Gap | |

**For zack (optional, if he wants to keep looking):** the NCHRP 09-59 or 09-60 final report, or Bennert et al.'s
PANYNJ study. Any one could give the route from T2's ageing to delta Tc or the Glover-Rowe value.

Decisions for zack and the hub (Model 3b):
1. The criterion: delta Tc (proposed: climate-independent; flagged AAPTP's cracked pavement; Indiana supports -5 C)
   or the Glover-Rowe / DSR value at 15 C (calibrated in Pennsylvania; AAPTP doubts it for other climates).
2. Without a route from T2, either keep T3b in research, or take a binder's aged low-temperature properties as given
   data (no ageing link), as TCMODEL does for T3's option (a).
3. In-place air voids: Indiana says they drive the ageing that cracks; NCHRP 973 (Model 1) found them insignificant.

New quantities Model 3b needs (proposed; to agree in the hub before any code, then added to the shared table):

| Quantity | Unit | Made by | Note |
|---|---|---|---|
| Binder low-temperature state by depth and year: delta Tc (or Glover-Rowe at 15 C) | C (or Pa) | T2 (proposed) | No source for it from T2's model yet |
| Block cracking state (none / warning / cracked) and cracked area by severity | -, m2 | T3b | Feeds cracks (the existing row) |

Reused, not re-derived: pavement temperature and log abs(G\*) (T2, built); Va (T4's proposed input).

Steps (one commit each; stop for zack's review where marked):
- [x] Sources found, read and filed; Model 3b written up (ASPHALT_SCIENCE.md) **-> zack's review**
- [x] AAPTP 06-01, IS-240 and PAVER filed (zack), read; Model 3b second pass (criterion revised, frictional size
  withdrawn) **-> zack's review**. NCHRP 871 App. D not found
- [ ] A route from T2 to the criterion, or zack's decision to take aged binder properties as data
- [ ] Python check (`docs/asphalt_checks/block_cracking_chain.py`): eqs. 2-4 against the published limits and
  AAPTP Tables 3.10 and 4.4; IS-240's worked example; onset in Burlington and Concord (if the route exists);
  the frictional halving's size against the manuals **-> zack's review, before any code**
- [ ] 1. New shared quantities agreed in the hub
- [ ] 2. Criterion, by depth and year (own file)
- [ ] 3. Drawn: plan (only once size has a source), section, distress map ACP 2
- [ ] 4. Checks between topics (hotter climate cracks sooner; more porous surface cracks sooner)
- [ ] 5. Roadmap and science register updated

### T4 Loads: fatigue cracking and rutting: Done (first pass, Nov 29: ruts drawn; alligator area computed, not drawn)

What it does: repeated axle loads bend the layer; damage adds up (Miner's rule) until the wheel paths crack into
crocodile cells; the layers also deform permanently (ruts). Rutting sits here, not in T5, because the same
layered analysis drives both. Model: ASPHALT_SCIENCE.md, Model 3 (MEPDG bottom-up fatigue and rutting).

```mermaid
flowchart LR
  TR[ESALs per year<br/>NEW input] --> AX[Standard axle passes<br/>80 kN duals, 827 kPa]
  BU[Build-up: h, nu, subgrade Mr<br/>T1, built] --> LE
  BM[Base Mr, soil class, GWT<br/>NEW inputs] --> LE
  PT[Pavement temperature<br/>T2, built] --> Q[Monthly quintiles<br/>MOP fig. 5-1]
  EM["Mix modulus E(z, T, year)<br/>AMAC on an unaged curve<br/>SHARED, owner set by hub"] --> LE
  Q --> EM
  AX --> LE["Layered elastic strains<br/>(Burmister / JULEA:<br/>equations Wanted)"]
  LE --> FA["Fatigue Nf, Miner DI<br/>eqs. 5-4, 5-5"]
  LE --> RU["Rutting by layer<br/>eqs. 5-1, 5-2"]
  WA[Wander N 0, 254 mm<br/>NEW input] --> FA
  WA --> RU
  FA --> FC["Alligator area, % lane<br/>eq. 5-6"]
  FC --> OUT[to T0 plan, section, survey;<br/>to T5, T6]
  RU --> OUT
```

| Source | Status | Used for |
|---|---|---|
| NCHRP 1-37A Part 3 ch. 3, flexible design (2004) (`nchrp_1-37a_2004_part3_ch3_flexible_design.pdf`, filed by zack Nov 28) | Read (ch. 3.3) | Primary text of the original models: confirms the unbound rutting model in full, strain hardening, sublayering (a 4 in base is one layer), the wander method for fatigue, analysis locations, load pulse from speed; 2004 constants. No layered elastic equations |
| AASHTO MEPDG Manual of Practice, interim ed. 2008 (`AASHTO08.pdf`, filed by zack) | Read (ch. 3-5, 8, 9.1, 11.5) | Rutting eqs. 5-1 to 5-3, fatigue eqs. 5-4 to 5-7 (1-40D constants), JULEA, quintiles, tires, wander 10 in, design limits, level 3 unbound Mr |
| MassDOT 24-067 (2024), ch. 4.1, 6.1 | Read | The 2015 global constants as Pavement ME runs them; a x 100 inconsistency in its eqs. 23-24 |
| Schwartz & Carvalho 2007, Maryland SHA, NCHRP 1-37A implementation vol. 2 (filed by zack) | Read (ch. 3.2) | Sublayering, evaluation points, Burmister assumptions, unbound rutting in full (eqs. 36-41), 1-37A fatigue constants |
| Ali 2005, NRC Canada RR-216 (filed by zack) | Read (ch. 3, appendix) | Wander normal with sigma 10 in; Mr = 2555 CBR^0.64 restated |
| Gungor & Al-Qadi 2018, ICT-20-010 (filed this thread) | Read (ch. 2-3) | NCHRP's 5-point wander average for fatigue; damage profile across the lane as an expectation |
| Sharpe 2001, NCHRP 1-37 overview slides (filed by zack) | Read | Background only |
| Mn/DOT 97-06, Table 5.1 | Read (that table) | Candidate unaged warm modulus of the build-up's own mix (AC-20 Marshall), for the hub |
| Traffic: c620 Table 5 ESALs | Read | Design totals only, no design life; yearly figure for the default road is zack's call |
| LTPP traffic (FHWA-RD-03-094; TRF tables) | Summaries only (FHWA PDF erroring, InfoPave blocked) | Spectra from WIM; ESALs kept for QA. For the V thread |
| Pan, Alkasawneh & Chen 2007, FHWA/OH-2007/12, ch. 7 (`pan_2007_fhwa-oh-2007-12_multilayer_elastic.pdf`, filed this thread from ROSAP) | Read (ch. 1.2, 7) | Multilayer elastic solution: transformed ODEs, propagation, circular load, back-transform, superposition; Boussinesq (Table 1.1); a 3-layer example beside Everstress. Propagator elements derived (not printed). Not enough on their own: the 1993 AASHTO SN method (no strains); Burmister's two-layer deflection chart (kept as a check) |
| Wang, Roesler & Guo 2011 (IDEALS); Huang ch. 2 | Optional (to check the derived propagator against print) | Layered elastic |
| NCHRP 1-37A Part 2 ch. 2 and Appendices UU, GG-1, II-1 | Wanted (trb.org blocked) | Level 3 E* equation, pulse time from speed, the calibrations |
| AASHTO MEPDG MOP 2015 or 2020 | Wanted (paywalled) | Settles the 2015 constants |
| LTPP DIM (fatigue cells under 0.3 m; rutting) | Read | Checks |
| FHWA-RD-03-041 (2002), LTPP layer thickness data (filed this thread from ROSAP) | Read (Tables 25-26, ch. 5) | Within-section thickness spread for weakest-point placement: asphalt COV 9.8 %, base 8.8 %, normal |
| Where along the path cracking starts; cell size; fatigue severity; rut shoulders | Gap | See Model 3, "Not in it" |

**For zack to file in `References/Asphalt/`, none blocking** (blocked from this session): Wang, Roesler & Guo
2011 (www.ideals.illinois.edu/items/18926) or Huang ch. 2, to check the derived propagator; 1-37A Part 2 ch. 2
and Appendix UU; the 2015 or 2020 MEPDG Manual of Practice. (1-37A Part 3 ch. 3 and the layered elastic
solution, Pan et al. 2007: filed Nov 28.)

For the hub to carry into T1's rows: Mr = 2555 CBR^0.64 is restated as the 1-37A level 2 correlation in NRC
RR-216 (appendix); T1's 3 GPa warm modulus is replaced by the shared mix modulus once agreed.

Decisions (zack, Nov 28; Model 3, "Decisions"):
1. Constants: 2008 MOP. 2. ESALs as passes of the standard axle (ESALs per year for the default road still to
set). 3. Mix: Mn/DOT 97-06 AC-20 Marshall; **for the hub:** which thread codes the shared mix modulus, and whether
T3 moves to the same mix. 4. Fatigue cracking placed weakest point first, as in T3; the along-road spread it needs
is Wanted (measured within-section thickness or air-void variability), not invented.

New quantities Model 3 needs (proposed; to agree in the hub before any code, then added to the shared table):

| Quantity | Unit | Made by | Note |
|---|---|---|---|
| Traffic: ESALs per year | - | Input | Already a "not decided" row; c620 gives totals only |
| Lateral wander sigma | m | Input | 0.254 (MOP); already in the traffic row |
| Base resilient modulus Mr; soil class (granular / fine) of base and subgrade | Pa, - | Input (build-up) | MOP Table 11-10: A-1-a base 276 MPa |
| Groundwater table depth | m | Input (site) | For Wc (1-37A, via MDSHA eq. 39); none in hand |
| Mix volumetrics Va, Vbe | % | Input (asphalt layer) | Cell 18 wear course: 3.2, 12.1 |
| Unaged warm mix modulus master curve and its aT | Pa, - | Input (asphalt layer) | The hub picks it; with T3's AMAC shift it makes the shared mix modulus |
| Fatigue damage DI(x, year) at the bottom of the asphalt | - | T4 | Internal to T4 unless T5 wants it |
| Alligator area per wheel path (FC) | m2 | T4 | Feeds cracks |
| Rut depth across the road, by layer | m | T4 | Refines the existing "rut depth across the road" row |

Steps (one commit each; stop for zack's review where marked):
- [x] Sources read and filed; Model 3 written up (ASPHALT_SCIENCE.md) **-> zack's review**
- [x] Layered elastic equations found (Pan et al. 2007), read, written into Model 3; decisions 1-4 recorded
- [x] Whole chain checked in Python (`docs/asphalt_checks/loads_chain.py`, output `loads_chain_output.txt`): solver
  matches Boussinesq and Pan's Everstress example; wander methods agree; rutting trends right; **the default road
  and every c620 Table 5 build-up at its design traffic rut 4-10 mm and don't alligator-crack in 20 years** (10 %
  needs about 530,000 ESAL/yr on the default road); findings in Model 3 **-> zack's review, before any code**
- [x] 1. New inputs (zack: code now, Nov 28; shared table rows added): traffic, wander, Poisson's ratios, base Mr, soil class, water table, Va, Vbe (`PavementLayer`, `PavementBuildup`, `AsphaltSim.esals_per_year`, `wander`; check "the build-up carries the load inputs")
- [x] 2. Layered elastic solver (`LayeredElastic`, Pan 2007, propagator derived) and the mix modulus (`MixModulus`: 97-06 AC-20 curve, AMAC c 0.54 as T3); checks "layered elastic: one layer is Boussinesq" (0.000 %), "layered elastic matches the reference" (0.39 %), "mix modulus follows its fit"
- [x] 3. Fatigue damage and alligator area per wheel path, year by year (`PavementLoads`; strains at 1, 5, 10, 20, 30 years on the worker pool, about 12 s once per build-up and site)
- [x] 4. Rutting by layer, year by year, with wander; check "loads match the chain" (default road at 20 years: 4.95 mm rut, DI 2.07e-4; chain 4.94, 2.06e-4)
- [x] 5. Drawn: rut in the height map (plan, relief, 3D preview) and the section by layer, measured by the survey's straightedge (ACP 9); lab Traffic box. **Alligator area: computed and shown as a number, not drawn** (where it starts needs the thickness correlation length, its cell size has no source); checks "the plan ruts with the loads", "more traffic ruts deeper"
- [x] 6. Checks between topics: "thicker ruts less, more traffic more" (20 yr: 5.0 mm at 76 mm, 3.9 at 127 mm; damage x 10 at x 10 traffic). Aged binder: not checked separately (ageing is inside every run)
- [x] 7. Roadmap and science register updated
- [ ] Later: draw the alligator area (weakest point first; needs a thickness correlation length and a cell size source); revisit the "light lots don't crack" verdict against the LTPP section (V)

### T5 Water and potholes: Current (research; decisions recorded; EICM formulations Wanted before the Python check)

What it does: water in the base and subgrade (equilibrium with the water table, frozen in winter, weakened after the
thaw) sets their modulus, which T4's fatigue and rutting use; cracked areas breaking up into potholes. Model:
ASPHALT_SCIENCE.md, Model 5. Opened Nov 28 at zack's request from T4, whose Python check found no alligator cracking
on the c620 lots with the unbound layers at optimum all year. Revised Nov 29 after zack filed 1-37A Part 2 ch. 3,
Appendix DD and HDM-III vol. 1.

**What the sources say** (details in Model 5):
- MEPDG's flexible models were calibrated with **no infiltration** (1-37A Part 3 p. 3.3.28). What T4 can use inside
  its calibration is the EICM's Fenv: equilibrium moisture from the water table, frozen, thaw, recovery (Part 2 ch. 3).
- **At equilibrium a non-plastic granular base is far drier than optimum, so the EICM makes it about twice as stiff**
  (Appendix DD-2 Table 4: S_equil 5.5-7.5 % against S_opt 78 %, factor 2.00); seasonal moisture swings are minor next
  to that, freeze-thaw aside (DD-2). Expected, to test in Python: T4's lot cracks even less with seasonal moduli.
  The field record agrees: LTPP SPS-8 low-traffic sections stay under about 5 % fatigue at 15 years (HRT-16-084).
- Cracks do let water in (HRT-20-006, wet-freeze SMP sections), but nothing calibrated turns it into a modulus.
- Potholes: **HDM-III's model is in hand** (initiation a few years after wide cracking passes 20 % of the area;
  growth with axles, structure, surfacing, base, rain). It needs a link from T4's alligator area to HDM's wide
  cracking, axle counts of all vehicles, and (for drawn potholes) a count and size rule from HDM-4. LTPP sections
  average 0.02 % of lane area in potholes at 15 years.

```mermaid
flowchart LR
  CLD[Daily air max and min, wind,<br/>sunshine, vapour pressure<br/>T3's row widened] --> FT["EICM temperature column<br/>energy balance (eqs. 2.3.16-2.3.27)<br/>+ conduction with latent heat<br/>frost line = 30 F isotherm"]
  GWT[Water table depth<br/>T4's proposed row] --> SE["S_equil: suction = y_GWT x gamma_w<br/>SWCC (Part 2 Tables 2.3.3, 2.3.6)"]
  MAT[Base and subgrade:<br/>P4, P200, D60, PI, Mr_opt<br/>build-up] --> SE
  MAT --> RF["RF, T_R, Mr_frz<br/>(Tables 2.3.9-2.3.12)"]
  SE --> F["FU, FF, FR<br/>(eq. 2.3.5, Tables 2.3.11-2.3.13)"]
  FT --> F
  RF --> F
  F --> FE["Layer Fenv per half-month<br/>(eq. 2.3.13)"]
  FE --> MR["Mr = Fenv x Mr_opt<br/>NEW shared quantity"]
  MR --> T4[to T4: strains, fatigue, rutting]
  T4C[T4 alligator area, T3 cracks] -- link: zack's call --> ACRW[Wide cracking ACRW]
  ACRW --> PH["Potholed area<br/>HDM-III 4.2.4"]
  YAX[Axles per lane per year<br/>NEW input] --> PH
  PH --> OUT[to T0 survey (ACP 8), T6]
  CR[Cracks] -. option 2b, uncalibrated .-> SE
```

| Source | Status | Used for |
|---|---|---|
| LTPP DIM (pothole size and depth classes, pumping, standing water in ruts) | Read | Definitions and checks |
| NCHRP 1-37A Part 2 ch. 3 (2004), Environmental Effects (`Part2_Chapter3_Environmen.pdf`, zack) | Read (2.3.1-2.3.3; 2.3.4 skimmed) | **Primary of the EICM equations**: Level 2 correlations, SWCC, Fenv, frozen, thaw, recovery, composite |
| NCHRP 1-37A Appendix DD-1 to DD-4 (`NHCRP_DD.pdf`, zack) | Read (DD-1 model, DD-2 in full, DD-3 and DD-4 conclusions) | Model origin; equilibrium dominates; S_equil by hand and its check table; frozen and thawed moduli; suction assumption's limits |
| NCHRP 1-37A Part 3 ch. 3 (2004) | Read for T5 | No infiltration in the calibration; half-month steps; frozen layers don't rut |
| AASHTO MEPDG MOP 2008, pp. 17, 34-35, 127-133 | Read | ICM's role; default hydraulic inputs; water problems assumed handled by design |
| HDM-III vol. 1, Watanatada et al. 1987 (World Bank) (zack) | Read (4.2.2 definitions, 4.2.4-4.2.5, Tables 4.1-4.2) | **The pothole model**: initiation and growth |
| LTRC 621 (Gaspard, Zapata et al. 2020) (filed) | Read; demoted to background | Restates the later 1-40D EICM, whose correlations differ from 1-37A's |
| FHWA-HRT-04-079 (Richter 2006), LTPP SMP seasonal moduli (filed) | Read (ch. 1, 4, 7) | Size of seasonal variation; moisture often not the main driver; EICM accuracy by version |
| Mn/DOT 2000-35 (Ovik et al.), MnROAD seasonal moduli (filed) | Read (ch. 3, 4 parts) | MnROAD freeze-thaw timing and measured base and subgrade factors by season: checks |
| Larson & Dempsey 1997, ICM 2.0 manual (filed this thread) | Read (ch. 1, 3) | The EICM's parts in words; crack infiltration 0.1 ft3/h per ft of crack (for step 5b) |
| EICM formulations: FHWA-RD-90-033 (Lytton et al. 1990); FHWA/RD-84/115 vol. 3 (Dempsey et al. 1985); CRREL (Guymon et al. 1986) | **Wanted** (NTIS, DTIC refused) | Conduction grid, wet and frozen thermal properties, deep temperature, infiltration equations |
| FHWA-HRT-20-006 (Masud & Haider 2020) (filed) | Read | Base moisture rises after cracking in wet-freeze climates; data only |
| FHWA-SA-92-008 (1992), Drainable Pavement Systems (filed) | Read (ch. 5, 9) | Crack infiltration rate; time to drain (chart); option 2b only |
| FHWA-HRT-16-084 (2019) | Read for T5 (Table 3, ch. 6, figs. 166-167) | SPS-8 low-traffic fatigue record; potholes and patching on LTPP |
| HDM-4 vol. 6 (Morosiuk, Riley & Odoki 2004); Paterson 1987 | **Wanted** (PIARC sold; book) | Pothole count and size; the undefined CR in HDM-III's U |
| Iwama 2009, Nottingham MPhil (`MPhil_Thesis(M.Iwama).pdf`, zack) | In hand, not T5's | Aggregate orientation in compacted specimens: for T2 step 6b's gap, not read here |
| Pumping, ponding, stripping | Gap | See Model 5, "Not in it" |

**For zack to file** (blocked from this session):
- **Paterson 1987**, *Road Deterioration and Maintenance Effects* (World Bank / Johns Hopkins): you uploaded it, but it
  isn't on any branch (the Nov 29 References commit holds ΔTc IS-240, the PAVER airfield manual and AAPTP 06-01).
  For pothole counts and sizes and HDM-III's undefined CR.
- **The EICM's formulations, for decision 3:** Lytton, Pufahl, Michalak, Liang & Dempsey, "An Integrated Model of the
  Climatic Effects on Pavements", FHWA-RD-90-033 (1990; NTIS PB94121043) as `lytton_1990_fhwa-rd-90-033_icm.pdf`;
  and/or Dempsey, Herlach & Patel, "Environmental Effects on Pavements, Vol. 3: Theory Manual", FHWA/RD-84/115 (1985)
  as `dempsey_1985_fhwa-rd-84-115_cms_theory.pdf`. They hold the conduction grid, wet and frozen thermal properties,
  the deep ground temperature, and the infiltration model's equations. Without them the Python check uses a textbook
  heat equation in their place, labelled as such.
- (`NHCRP_HH.pdf` is byte-identical to the Appendix HH already filed and can go.)

Decisions (zack, Nov 29; details in Model 5, "Decisions"):
1. 1-37A's Fenv into T4, half-monthly; MnROAD as the check.
2. Water through cracks: out for now, **but needed**: its own step after the moduli, with the EICM's infiltration
   model, checked by V on SMP 83-1801.
3. Freeze and thaw: **the EICM's model** (surface energy balance and conduction with latent heat), not the index
   stand-in. Needs wind, sunshine and vapour pressure as climate inputs, and one owner for temperature (the hub).
4. Potholes: HDM-III as proposed; wide cracking by HDM's own definition (3 mm or wider, spalled) once T3/T4 give
   crack widths (my reading; to confirm); axle counts as an input; area in the survey only for now.
5. Subgrade fine-grained, water table 10 ft; Scope now takes in water in the unbound layers.

New quantities Model 5 needs (proposed; to agree in the hub before any code, then added to the shared table):

| Quantity | Unit | Made by | Note |
|---|---|---|---|
| Base and subgrade resilient modulus by period, Mr(layer, half-month, year) = Fenv x Mr_opt | Pa | T5 | Used by T4 in place of a constant Mr |
| Unbound moisture: degree of saturation S and water content Wc by layer and period | -, % | T5 | T4's unbound rutting takes Wc from here instead of computing its own from the water table: one owner |
| Frozen / recovering / normal state by layer and period | - | T5 | Used by T4 (half-month steps; no rutting when frozen) and the section |
| Daily air maximum and minimum, year by year | C | Input (climate) | Widens T3's proposed "daily air minimum" row |
| Groundwater table depth | m | Input (site) | Same row T4 proposed |
| Base and subgrade gradation (P4, P200, D60), PI, soil class | %, mm, - | Input (build-up) | Widens T4's proposed soil class row |
| Axles per lane per year, all vehicle classes (YAX) | - | Input (traffic) | For HDM-III potholes; not ESALs |
| Mean monthly precipitation | m/month | Input (climate) | For HDM-III pothole enlargement |
| Potholes: area (then position, size, depth) | m2, m | T5 | Existing row; area from HDM-III, the rest once sourced |

Steps (one commit each; stop for zack's review where marked):
- [x] Sources read and filed; Model 5 written up (ASPHALT_SCIENCE.md) **-> zack's review**
- [x] Primaries filed by zack and read (1-37A Part 2 ch. 3, Appendix DD, HDM-III vol. 1); Model 5 revised **-> zack's review**
- [x] Decisions recorded (Nov 29); Scope changed; ICM 2.0 manual filed and read
- [ ] EICM formulations filed (Lytton 1990 or Dempsey 1985) and Paterson 1987, read
- [ ] Whole chain checked in Python (`docs/asphalt_checks/water_chain.py`): eq. 2.3.5, DD-2 Table 4 reproduced,
  fig. 2.3.9's composite, freeze-thaw timing on Minneapolis against MnROAD, the base through a Burlington year
  against Ovik Table 4.15, the EICM column against T2's asphalt temperatures, T4's chain with seasonal Mr against SPS-8, HDM-III against its fig. 4.9 **-> zack's
  review, before any code**
- [ ] 1. New inputs (shared table rows agreed in the hub first)
- [ ] 2. EICM temperature column, freeze-thaw state and Fenv per half-month (own file)
- [ ] 3. Seasonal Mr handed to T4 (through the shared quantity; T4's code unchanged until then)
- [ ] 4. Section draws the unbound layers' state by season
- [ ] 5. Potholed area from HDM-III (own file); ACP 8 in the survey; drawn once a count and size rule is sourced
- [ ] 5b. Water through cracks (EICM infiltration model), checked by V on SMP 83-1801
- [ ] 6. Checks between topics ("potholes form only where there are cracks"; wetter base, more fatigue)
- [ ] 7. Roadmap and science register updated

### T6 Repairs: Later

What it does: crack sealing, patching and overlays. An overlay adds a layer to the build-up and restarts T2 for
the new surface.

| Source | Status | Used for |
|---|---|---|
| LTPP DIM (patch definitions, sealant condition) | Read | Definitions and checks |
| LTPP SPS-3 and SPS-5 (maintenance and rehabilitation experiments) | Wanted | How long each repair lasts |

### V Checking against a real LTPP section: Blocked

What it does: runs the simulator with a real section's build-up, climate and traffic and compares the result with
its yearly distress surveys. Shortlist (unverified): 50-1002 Vermont (best documented), 56-1007 Wyoming, 83-1801
Manitoba. Blocked: InfoPave down for maintenance (Nov 27 2026). Research only: a side thread can do it at any time
without touching the code.

### G Back into the game: Later

Bake the 3D sections and lots (`asphalt_section.tscn`, `asphalt_lot.tscn`, `lot90.tscn`) from the sourced models
instead of the placeholders. Until then the game keeps `placeholders` on and is unchanged.

## Shared quantities

Each quantity has one name, one unit and one owner. A topic that needs a new quantity adds a row here **before**
writing the code, and the owner's file is the only one that computes it. Units in the simulator are SI; feet
appear only on the distress map's second axis.

| Quantity | Unit | Made by | Used by | Where (planned for those not built) | Status |
|---|---|---|---|---|---|
| Layers: thickness h, modulus E, Poisson nu, density rho, cold tensile strength sigma_t | m, Pa, -, kg/m3, Pa | Input (build-up) | T1, T3, T4, T0 section | `PavementBuildup`, `PavementLayer` | Built |
| Base cohesion C, friction tan phi | Pa, - | Input | T1 | `PavementLayer` | Built |
| Subgrade CBR; Mr; k | -, Pa, Pa/m | Input; T1 | T1, T4 | `PavementBuildup.subgrade_mr()`, `subgrade_k()` | Built |
| Binder high grade HPG | C | Input (asphalt layer) | T2 | `PavementLayer.binder_hpg` | Built |
| Road layout: lanes, wheel paths, markings | m | Input | T4, T0 | `AsphaltSim` exports | Built |
| Monthly air high and low, latitude | C, degrees | Input (climate) | T2, T3 | `SiteClimate` (stored in F as NOAA publishes); the sim's `site_climate` | Built |
| Pavement temperature T(depth, hour) | C | T2 | T2, T3, T4 | `PavementTemperature` | Built |
| Binder stiffness log abs(G*)(depth, year) | log kPa (64 C, 10 rad/s) | T2 | T3, T4 (through AMAC), T0 section | `BinderAgeing.log_g()` | Built |
| Surface ageing p | - (0 to 1) | T2 | T2 albedo | `BinderAgeing.surface_progress()` | Built |
| Albedo | - (0 to 1) | T2 | T0 plan | `BinderAgeing.albedo()`, `AsphaltSim.albedo()`; per 5 mm cell from `StoneTileSet` | Built (plan drawn from the stones, step 6c) |
| Slip length Xc | m | T1 | T3 | `AsphaltSimState.slip_length()` | Built |
| Westergaard radius (wheel spread) | m | T1 | placeholder fatigue cells only | `AsphaltSimState.wheel_spread()` | Built; T4's strains come from `LayeredElastic` instead |
| Mixture modulus (from binder stiffness; AMAC gives no strength, see T3) | Pa | T4 codes it (zack: code now, Nov 28): the Mn/DOT 97-06 AC-20 warm curve with Model 2's AMAC shift, c = 0.54 (T3's fit) | T4 (T3 may use the shift) | `MixModulus` | T4 step 2 |
| Traffic: ESALs per year, lateral wander | -, m | Input | T4 | `AsphaltSim.esals_per_year` (500, assumption), `wander` (0.254, MOP) | Built (T4 step 1) |
| Poisson's ratio of every layer; base resilient modulus; subgrade Poisson, soil class, water table | -, Pa, -, -, m | Input (build-up) | T4 | `PavementLayer.poisson`, `resilient_modulus`; `PavementBuildup.subgrade_poisson`, `subgrade_fine_grained`, `water_table` | Built (T4 step 1; zack: code now, Nov 28) |
| Mix volumetrics Va, Vbe | % | Input (asphalt layer) | T4 | `PavementLayer.air_voids`, `effective_binder` | Built (T4 step 1) |
| Cracks: path, type, width, depth | m | T3, T4 | T5, T6, T0 | `AsphaltSim.cracks` | Built (geometry); widths and depths still placeholders |
| Rut depth across the road, by layer; alligator area per wheel path | m, m2 | T4 | T0, T5, T6 | `PavementLoads` (via `AsphaltSim`) | T4 steps 3-5 |
| Potholes: position, size, depth | m | T5 | T6, T0 | `AsphaltSim` | Placeholder |
| Repairs: patches, seals, overlays | m, year | T6 | T1, T2 (overlay), T0 | `asphalt_sim_repairs.gd` | Placeholder |

## Checks between topics

The tests in `tests/asphalt_test.gd` check each topic against its source. These check the links; each is written
as soon as both of its topics exist.

| Check | Topics | Status |
|---|---|---|
| Plan and section agree: every crack crossing the cut appears in the section, the section's rut equals the height map's | T0 | Built |
| With `placeholders` off nothing without a source is drawn | all | Built ("the lab shows only sourced models") |
| A hotter climate ages the binder faster | T2 | Built |
| The section's stiffness gradient is the model's, layer by layer | T2, T0 | Built |
| A thicker asphalt layer gives a longer slip length and wider crack spacing | T1, T3 | T3 |
| A more aged (stiffer) binder cracks sooner in the cold | T2, T3 | T3 |
| A colder climate gives more thermal cracks | T2, T3 | T3 |
| A thicker structure gives less rutting; more ESALs give more (fatigue too small on c620 build-ups to test) | T1, T4 | Built |
| Potholes form only where there are cracks | T3/T4, T5 | T5 |
| An overlay adds a layer, resets the albedo to fresh and restarts the ageing | T6, T1, T2 | T6 |

## Data to collect

| Data | For | Source | Status |
|---|---|---|---|
| Monthly normals (air highs and lows) for the default site | T2, T3 | NOAA 1991-2020 normals | Collected (Burlington, Concord), in `binder_ageing_chain.py` |
| Binder grade of the default road | T2 | PG 64-22 (chosen with zack; LTPP section's when verified) | Chosen; on the c620 preset |
| Traffic for the default road | T4 | c620 Table 5; then the LTPP section | Not yet |
| LTPP section: build-up, climate, traffic, yearly surveys | V | InfoPave | Blocked |
| Mix thermal contraction coefficient | T3 | Mn/DOT 2007-43 dilatometry (PG 64-22 lab mix; MnROAD cell 19 core) | Collected (in Model 2) |
| Daily air minimum, year by year, for the default site | T3 | NOAA GHCN-Daily | Not yet |

## Threads and branches

Threads are grouped under the **Asphalt simulator** thread, like the cart's. Each is named after its topic, and so
is its git branch:

| Thread | Branch | Status |
|---|---|---|
| Asphalt simulator (the hub: roadmap, planning, reviews) | `claude/focused-hamilton-r9x9hq` (made before this rule) | Open |
| Asphalt T2: binder ageing | `asphalt/t2-binder-ageing` | Open |
| Asphalt T3: thermal cracking | `asphalt/t3-thermal-cracking` | Open (started before T2 finished, see below) |
| Asphalt T4: loads (fatigue and rutting) | `asphalt/t4-loads` | Open (first pass coded; alligator drawing and the LTPP check left) |
| Asphalt T0: UI and graphics | `asphalt/t0-ui-graphics` | Open (review and proposals written; waiting for zack's review) |
| Asphalt T3b: block cracking | `asphalt/t3b-block-cracking` | Open (research, opened from T4 at zack's request Nov 28; Model 3b second pass waiting for review) |
| Asphalt V: LTPP section check | `asphalt/v-ltpp-section` | Waiting for InfoPave |
| Asphalt T5: water and potholes | `asphalt/t5-water-potholes` | Open (research; decisions recorded; waiting for the EICM formulations, then the Python check) |

Later topics follow the same pattern (`Asphalt T5: water and potholes` on `asphalt/t5-water-potholes`, and so on). Normally a topic's branch
is merged before the next topic's thread starts.

**T2 and T3 overlap (zack, Nov 27).** T3 started while T2 was finishing step 6b, because everything T3 takes from T2
is built: pavement temperature (`PavementTemperature`) and binder stiffness by depth (`BinderAgeing.log_g()`). Step
6b is the surface's look in plan, which T3 doesn't use. To keep the two from colliding:
- T3 reads and writes up first (sources, Model 2 in ASPHALT_SCIENCE.md, a Python check), touching only the docs.
- When T3 codes, it puts its model in its own new files, its checks in their own function in `asphalt_test.gd`, and
  edits only its own sections of the docs. It doesn't change `BinderAgeing`, `PavementTemperature` or the surface
  drawing; if it needs something new from T2, that is a new row in the shared quantities table, agreed in the hub.
- Both merge the hub branch before each push.

**T4 alongside T3 (zack, Nov 27).** T4 started in research while T3 was in review, on the same rules as T3 (docs
first; own files and own test function when it codes; nothing of T2's changed). T3 and T4 share one thing: the mix's
modulus from the aged binder (NCHRP 973 AMAC, eq. 51, written up in Model 2). **One owner computes it**: T4 uses
Model 2's write-up and doesn't derive its own; the hub decides which thread codes the shared file before either
codes it. T4 adds traffic, wander and rut depth to the shared quantities table only through the hub.

**T0 UI and graphics alongside the others (zack, Nov 29).** T0 has its own thread for the drawings and the lab UI,
working on the frame each topic draws into (see T0 above). It starts by reviewing what is there against the LTPP
graphic standard and writing proposals, touching only the docs. When it codes, it changes the canvases and the lab
around the topics' content, not the content; T2's surface drawing (step 6b) stays T2's until T2 is merged.

## How we work

- **One coding thread at a time** on the simulator, the lab and the tests, in topic order: each topic uses what the
  one before it gives out. **Side threads only research** (read papers, collect data, write notes in the docs);
  they don't edit the code.
- **A topic goes:** read its sources -> write the model in ASPHALT_SCIENCE.md for review -> check it in Python
  against the papers' numbers -> code it in its own file with tests -> draw it -> write the checks between topics
  -> update this file.
- **A new quantity goes in the shared quantities table first.**
- **Start of a thread:** read this file, then the topic's part of ASPHALT_SCIENCE.md. **End of a thread:** tick the
  steps done, update the statuses and the commit log below, push.

## Log

| Date | Topic | What | Commit |
|---|---|---|---|
| Nov 26 2026 | T0 | LTPP survey, distress map, cross-section | see DEV_NOTES |
| Nov 27 2026 | T0, T1 | Two-lane road, paper style, editable build-up, sim split, placeholders out of the lab | see DEV_NOTES |
| Nov 27 2026 | T2 | Ageing model written up; chain checked in Python | 095bfbf |
| Nov 27 2026 | all | This roadmap | 4621cd9 |
| Nov 27 2026 | T2 | Steps 1-2: climate table, pavement temperature | e9e64ca |
| Nov 27 2026 | T2 | Step 3: surface kinetics and depth (`BinderAgeing`) | a4a8d82 |
| Nov 27 2026 | T2 | Step 4: binder grade on the build-up, inputs from HPG | 9d2391a |
| Nov 27 2026 | T2 | Step 5: section draws the stiffness gradient | ef9dad2, e4303ad |
| Nov 27 2026 | T2 | Step 6: plan grey from albedo | 13dba8d |
| Nov 27 2026 | T2 | Step 6 reopened: photo and scaling out, plan flat at the albedo | this commit |
| Nov 27 2026 | T3 | Sources read and filed; Model 2 (thermal cracking) written up for review | 67ba5ea |
| Nov 27 2026 | T3 | Decisions recorded; chain checked in Python (two inputs fail; options in Model 2) | d482562 |
| Nov 28 2026 | T3 | Appendix HH filed and read; alpha resolved; revised proposal | b232e15 |
| Nov 28 2026 | T3 | Ageing from T2 (c fitted at low T); second Python run | 2aab93e |
| Nov 27 2026 | T4 | Sources read and filed; Model 3 (fatigue and rutting) written up for review | 4bf704e |
| Nov 28 2026 | T4 | NCHRP 1-37A Part 3 ch. 3 filed and read; Model 3 revised | 96dff6d |
| Nov 29 2026 | T2 | Step 6c part 1: stone tile set baked into the project (`StoneTileSet`) | d7a9098 |
| Nov 29 2026 | T2 | Step 6c part 2: the lab plan drawn from the stones | 7372272 |
| Nov 29 2026 | T2 | Step 6c part 2 follow-up: lab plan at 200 px/m; repeated corner patches found | c2e898a |
| Nov 29 2026 | T2 | Step 6c part 3: true-scale stone detail at the cut | d071486 |
| Nov 29 2026 | T2 | Step 6c part 3 follow-up: worn depth dimensioned; close-up of the top | 0010e5a |
| Nov 29 2026 | T3 | Option c; depth study | 7ae7a66 |
| Nov 29 2026 | T3 | Decision (a); Lytton 1983 thermal-fatigue law filed and first read | f165d72 |
| Nov 29 2026 | T3 | Lytton 1983 read in full and run: no usable sourced fatigue rate | 66638f7 |
| Nov 28 2026 | T3b | Sources read and filed; Model 3b (block cracking) written up for review | e2939c7 |
| Nov 29 2026 | T3b | AAPTP 06-01, IS-240, PAVER read; Model 3b second pass | c159868 |
| Nov 28 2026 | T4 | Layered elastic source (Pan 2007) filed; zack's decisions recorded | 6874292 |
| Nov 28 2026 | T4 | Chain checked in Python; LTPP thickness spread filed | e4eb899 |
| Nov 28 2026 | T4 | zack's review of the check: deep-subgrade fix accepted; verdict waits for LTPP; block cracking noted as the likely warm-lot cracking (no model) | 410f9c6 |
| Nov 29 2026 | T4 | Steps 1-7 coded: inputs, layered elastic, mix modulus, fatigue and rutting, ruts drawn by layer, checks | 177c9d5, fd81e01, 9aef61f, a6c3951, 85bfa0a |
| Nov 28 2026 | T5 | Thread opened from T4; sources read and filed; Model 5 (water and potholes) written up for review | 5cd7bbb |
| Nov 29 2026 | T5 | 1-37A Part 2 ch. 3, Appendix DD, HDM-III read; Model 5 revised from the primaries | 222899c |
| Nov 29 2026 | T5 | zack's decisions recorded; EICM chosen for freeze-thaw; ICM 2.0 manual filed | 3e499ae |
| Nov 29 2026 | T0 | Review of the drawings and panel against the LTPP manual; proposals | 105b28c |
