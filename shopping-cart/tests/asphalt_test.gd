extends SceneTree
## Headless checks for the 2D asphalt lab (AsphaltSim and the lab scene). Run from the Godot project folder:
##   godot --headless -s res://tests/asphalt_test.gd

const LAB := preload("res://scenes/asphalt/asphalt_lab.tscn")
const K := AsphaltSim.Kind
const A := AsphaltSim.Action

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%-5s %-34s %s" % ["PASS" if ok else "FAIL", name, detail])


func _sim(events := [], seed := 1) -> AsphaltSim:
	var sim := AsphaltSim.new()
	sim.seed = seed
	for e: Array in events:
		sim.events.append({ t = e[0], action = e[1] })
	sim.reset()
	return sim


func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for k in poly.size():
		a += poly[k].cross(poly[(k + 1) % poly.size()])
	return a * 0.5


func _near(pts: PackedVector2Array, p: Vector2, r: float) -> bool:
	for q in pts:
		if q.distance_squared_to(p) < r * r:
			return true
	return false


## Whether p is within r of the polyline (a crack can join another between its points).
func _near_line(pts: PackedVector2Array, p: Vector2, r: float) -> bool:
	for i in range(1, pts.size()):
		if Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]).distance_squared_to(p) < r * r:
			return true
	return false


func _holes(sim: AsphaltSim) -> int:
	var n := 0
	for i in sim.nx * sim.ny:
		if sim.hole[i] > 0.0:
			n += 1
	return n


func _run() -> void:
	# Ageing without repairs.
	var sim := _sim()
	var s5: Dictionary
	var s10: Dictionary
	var s15: Dictionary
	sim.advance_to(5.0)
	s5 = sim.stats()
	sim.advance_to(10.0)
	s10 = sim.stats()
	sim.advance_to(15.0)
	s15 = sim.stats()
	var t0 := Time.get_ticks_msec()
	sim.advance_to(24.0)
	var s24 := sim.stats()
	_check("cracks spread with age", s5.crack_m < s10.crack_m and s10.crack_m < s15.crack_m and s15.crack_m < s24.crack_m,
		"%.0f, %.0f, %.0f, %.0f m at 5, 10, 15, 24 years" % [s5.crack_m, s10.crack_m, s15.crack_m, s24.crack_m])
	_check("condition falls with age", s5.pci > s10.pci and s10.pci > s15.pci and s15.pci > s24.pci,
		"%.0f, %.0f, %.0f, %.0f" % [s5.pci, s10.pci, s15.pci, s24.pci])
	_check("no potholes in the first 10 years", s10.potholes == 0 and s5.potholes == 0, "%d" % s10.potholes)
	_check("potholes by year 24 unmaintained", s24.potholes > 0, "%d potholes" % s24.potholes)
	_check("fatigue cells in the wheel paths", s24.alligator_pct > 3.0, "%.1f %%" % s24.alligator_pct)

	# Every crack type from the guide turns up somewhere (poor bond for slippage).
	var weak := _sim([], 3)
	weak.bond = 0.3
	weak.reset()
	weak.advance_to(22.0)
	var kinds: PackedFloat32Array = weak.stats().by_kind
	for k in [K.TRANSVERSE, K.JOINT, K.WHEELPATH, K.FATIGUE, K.BLOCK, K.EDGE, K.SLIPPAGE]:
		_check("crack type: " + AsphaltSim.KIND_NAMES[k], kinds[k] > 0.0, "%.1f m" % kinds[k])
	var fretted := 0.0
	for e in weak.edge_l:
		fretted = maxf(fretted, e)
	_check("edge frets into the shoulder", fretted > 0.05, "%.2f m at worst" % fretted)

	# Thin pavement fails sooner than a strong one.
	var thin := _sim([], 1)
	thin.structure = 0.6
	thin.reset()
	thin.advance_to(12.0)
	var strong := _sim([], 1)
	strong.structure = 1.3
	strong.reset()
	strong.advance_to(12.0)
	_check("thin pavement fails sooner", thin.stats().pci < strong.stats().pci,
		"%.0f vs %.0f at year 12" % [thin.stats().pci, strong.stats().pci])

	# Deterministic, and scrubbing back replays the same road.
	var again := _sim()
	again.advance_to(15.0)
	_check("same seed, same road", again.cracks.size() == _sim_at(15.0).cracks.size() and is_equal_approx(again.stats().crack_m, s15.crack_m),
		"%d cracks" % again.cracks.size())
	sim.seek(15.0)
	_check("seek back replays", is_equal_approx(sim.stats().crack_m, s15.crack_m), "%.1f m" % sim.stats().crack_m)
	_check("30 years simulate quickly", Time.get_ticks_msec() - t0 < 4000, "years 15-24 in %d ms" % (Time.get_ticks_msec() - t0))
	# Lot sections butt onto more pavement: no shoulder, so no edge cracks or fretting.
	var lot := _sim([], 3)
	lot.shoulder = 0.0
	lot.unsealed_edges = false
	lot.reset()
	lot.advance_to(22.0)
	var lot_fret := 0.0
	for i in lot.ny:
		lot_fret = maxf(lot_fret, maxf(lot.edge_l[i], lot.edge_r[i]))
	_check("sealed edges don't crack or fret", lot.stats().by_kind[K.EDGE] == 0.0 and lot_fret == 0.0,
		"%.1f m edge cracks, %.2f m fretted" % [lot.stats().by_kind[K.EDGE], lot_fret])

	# Potholes pluck out whole crocodile cells, and the height map carries real depths.
	var h18 := _sim_at(18.0)
	var plucked := 0
	for d in h18.plucked:
		if d > 0.0:
			plucked += 1
	_check("potholes pluck crocodile cells", plucked > 0, "%d cells" % plucked)
	var hm := h18.bake_height(0.02)
	var hw := int(round(h18.size.x / 0.02)) + 1
	var deepest := 0.0
	for v in hm:
		deepest = minf(deepest, v)
	var joint := 0.0     # the lane joint crack, between the wheel paths where there is no rut
	for row in hw:
		for col in range(245, 256):
			joint = minf(joint, hm[row * hw + col])
	var mid_row := (hw / 2) * hw
	_check("height map: holes and cracks cut in", deepest < -0.02 and joint < -0.004,
		"deepest %.0f mm, lane joint %.1f mm" % [deepest * 1000.0, joint * 1000.0])
	_check("height map: shoulders low, edges flush", is_equal_approx(hm[mid_row + 20], h18.shoulder_drop) and hm[mid_row] == 0.0,
		"%.3f m at 0.4 m in, %.3f m at the edge" % [hm[mid_row + 20], hm[mid_row]])

	# Crack filling: no water in, no widening while the sealant holds.
	var cf := _sim([[10.0, A.CRACK_FILL]])
	cf.advance_to(9.8)   # a repair made at year 10 is already done at year 10
	var open_before: float = cf.stats().crack_m
	cf.advance_to(10.2)
	var sealed: AsphaltSim.Crack = null
	for c in cf.cracks:
		if c.seal_from >= 0.0:
			sealed = c
			break
	_check("crack fill seals the open cracks", cf.stats().crack_m < open_before * 0.5 and sealed != null,
		"open %.0f -> %.0f m" % [open_before, cf.stats().crack_m])
	if sealed:
		var w0 := sealed.width(0, 10.2)
		var w1 := sealed.width(0, 14.0)
		var w2 := sealed.width(0, 20.0)
		_check("sealed crack stops opening", is_equal_approx(w0, w1) and w2 > w1, "%.1f, %.1f, %.1f mm" % [w0 * 1000, w1 * 1000, w2 * 1000])

	# Pothole fill.
	var pf := _sim()
	pf.advance_to(20.0)
	var before := _holes(pf)
	pf.do_action(A.POTHOLE_FILL)
	var filled := 0
	for i in pf.nx * pf.ny:
		if pf.fill_born[i] >= 0.0:
			filled += 1
	_check("pothole fill fills every hole", before > 0 and _holes(pf) == 0 and filled == before, "%d cells filled" % filled)
	# Repairs bring the surface back up: nothing under a fill or a new patch sits below the road.
	var fh := pf.bake_height(0.02)
	var fill_low := 1.0
	for i in pf.nx * pf.ny:
		if pf.fill_born[i] >= 0.0:
			var fc := pf.cell_center(i)
			fill_low = minf(fill_low, fh[int(round(fc.y / 0.02)) * 501 + int(round(fc.x / 0.02))])
	_check("pothole fill comes back up", fill_low > 0.0, "lowest fill centre %.1f mm" % (fill_low * 1000.0))
	pf.advance_to(22.6)
	var joints := 0
	for c in pf.cracks:
		if c.alive and c.kind == AsphaltSim.Kind.SEAM:
			joints += 1
	_check("cold patch joints open into seams", joints > 0, "%d seam cracks 2.6 years on" % joints)
	pf.advance_to(24.0)
	_check("throw-and-roll fails again", _holes(pf) > 0, "%d hole cells 4 years on" % _holes(pf))

	# Heavy patch: cracks dug out inside, seams crack open later.
	var hp := _sim()
	hp.advance_to(16.4)
	hp.do_action(A.HEAVY_PATCH)
	var inside := 0
	for c in hp.cracks:
		if not c.alive:
			continue
		for q in c.pts:
			for p in hp.patches:
				if (p.rect as Rect2).grow(-0.01).has_point(q):
					inside += 1
	_check("heavy patch made", hp.patches.size() > 0, "%d patches" % hp.patches.size())
	_check("heavy patches stay small", hp.stats().patched_pct < 12.0, "%.1f %% of the road" % hp.stats().patched_pct)
	var ph := hp.bake_height(0.02)
	var patch_low := 1.0
	for p in hp.patches:
		var r: Rect2 = (p.rect as Rect2).grow(-0.02)   # the edge row can be a pothole just outside it
		for iy in range(int(ceil(r.position.y / 0.02)), int(r.end.y / 0.02) + 1):
			for ix in range(int(ceil(r.position.x / 0.02)), int(r.end.x / 0.02) + 1):
				patch_low = minf(patch_low, ph[iy * 501 + ix])
	_check("new patch is level", patch_low >= 0.0, "lowest %.1f mm" % (patch_low * 1000.0))
	_check("no cracks inside a new patch", inside == 0, "%d points inside" % inside)
	hp.advance_to(24.0)
	_check("patch seams crack", hp.stats().by_kind[K.SEAM] > 0.5, "%.1f m" % hp.stats().by_kind[K.SEAM])

	# Overlay: a clean surface, then the old cracks reflect through.
	var ov := _sim()
	ov.advance_to(16.0)
	ov.do_action(A.OVERLAY)
	_check("overlay buries the cracks", ov.stats().crack_m == 0.0 and ov.surface_age() == 0.0, "%.0f m" % ov.stats().crack_m)
	ov.advance_to(22.0)
	_check("reflection cracks come back", ov.stats().by_kind[K.REFLECTION] > 1.0, "%.1f m" % ov.stats().by_kind[K.REFLECTION])

	# Paint: stall lines stand a hair proud, wear fastest in the wheel paths, and are repainted with an overlay.
	var pt := _sim()
	pt.paint_lines = PackedVector2Array([Vector2(0.8, 5.03), Vector2(9.2, 5.03)])
	pt.reset()
	pt.advance_to(0.2)
	var ph0 := pt.bake_height(0.02)
	var fresh := ph0[int(round(5.03 / 0.02)) * 501 + int(round(5.0 / 0.02))]
	_check("fresh paint stands proud", fresh > 0.0006 and fresh < 0.001, "%.2f mm" % (fresh * 1000.0))
	pt.advance_to(8.0)
	var in_path := 0.0
	var off_path := 0.0
	for x in pt.wheel_paths:
		in_path += pt.paint_left(Vector2(x, 5.03)) / 4.0
	for x in [3.18, 4.62, 5.38, 6.82]:   # between the wheel paths of each lane, and either side of the centreline
		off_path += pt.paint_left(Vector2(x, 5.03)) / 4.0
	_check("paint wears in the wheel paths", in_path < off_path - 0.2, "%.2f left in the wheel paths, %.2f between" % [in_path, off_path])
	pt.do_action(A.REPAINT)
	_check("repaint makes the lines fresh", pt.paint_left(Vector2(pt.wheel_paths[0], 5.03)) == 1.0, "%.2f" % pt.paint_left(Vector2(pt.wheel_paths[0], 5.03)))
	pt.advance_to(12.0)
	pt.do_action(A.OVERLAY)
	_check("overlay repaints the lines", pt.paint_left(Vector2(pt.wheel_paths[0], 5.03)) == 1.0, "%.2f" % pt.paint_left(Vector2(pt.wheel_paths[0], 5.03)))

	# Crack paths and junctions (from the material, not a fixed recipe).
	var mx := _sim()
	mx.advance_to(18.0)
	var on_crack := 0.0
	var n_on := 0
	var branches := 0
	for c in mx.cracks:
		if not c.alive or c.guide.size() > 0 or c.kind == K.SLIPPAGE:
			continue
		for q in c.pts:
			on_crack += mx.mix_weakness(q)
			n_on += 1
		if c.parent >= 0:
			branches += 1
	var anywhere := 0.0
	var rng := RandomNumberGenerator.new()
	for i in 4000:
		anywhere += mx.mix_weakness(Vector2(rng.randf_range(0.0, 10.0), rng.randf_range(0.0, 10.0)))
	on_crack /= maxf(n_on, 1)
	anywhere /= 4000.0
	_check("cracks follow the weaker mix", on_crack > anywhere + 0.03, "%.2f on cracks, %.2f anywhere" % [on_crack, anywhere])
	_check("cracks branch", branches > 5, "%d branches" % branches)
	# Junctions over four seeds. Shrinkage cracks (transverse, lane joint) meet at 90 +- 15 degrees (Shorlin et
	# al. 1999); fatigue pieces are "many-sided, sharp-angled" (LTPP DIM, ACP 1), with no measured angle to hold them to.
	var jn := _junctions(mx)
	for sd in [2, 3, 4]:
		var more := _sim([], sd)
		more.advance_to(24.0)
		var m2 := _junctions(more)
		for key in ["shrink", "fatigue", "other"]:
			jn[key].append_array(m2[key])
		jn.seam += m2.seam
		jn.ends += m2.ends
		more.free()
	var shrink_mean := _mean(jn.shrink)
	_check("shrinkage cracks meet about square on", jn.shrink.size() >= 20 and shrink_mean > 75.0,
		"mean %.0f degrees at %d junctions (fatigue cracks: %.0f at %d)" % [shrink_mean, jn.shrink.size(), _mean(jn.fatigue), jn.fatigue.size()])
	# The LTPP survey keeps the manual's rules (DIM, FHWA-HRT-13-092).
	var sv := AsphaltSurvey.take(mx)
	var rules_ok := true
	var why := ""
	for a in sv.areas:
		if a.type == 8 and a.counted:
			var rect: Rect2 = a.rect
			var band := "L" if a.depth < 0.025 else ("M" if a.depth <= 0.05 else "H")
			if minf(rect.size.x, rect.size.y) < 0.15 or a.area < 0.02 or a.severity != band:
				rules_ok = false
				why = "pothole %s %.2f x %.2f m, %.0f mm" % [a.code, rect.size.x, rect.size.y, a.depth * 1000.0]
	for l in sv.lines:
		if l.counted and l.type != 16 and l.length < 0.3 and l.type != 6:
			rules_ok = false
			why = "%s only %.2f m" % [l.code, l.length]
	var fatigue_m2 := 0.0
	for lane in 2:
		for v in sv.totals_for(lane)["1"]:
			fatigue_m2 += v
	_check("LTPP survey keeps the manual's rules", rules_ok and fatigue_m2 > 0.0,
		"%.1f m2 fatigue, %d areas, %d lines %s" % [fatigue_m2, sv.areas.size(), sv.lines.size(), why])
	var joined: int = jn.shrink.size() + jn.fatigue.size() + jn.other.size() + jn.seam
	var share := float(joined) / maxf(jn.ends, 1)
	_check("not every crack ends at a T", share > 0.3 and share < 0.9, "%d of %d ends join another crack" % [joined, jn.ends])
	var wide_far := _sim()
	# A slippery base (a quarter of the cohesion and friction): the cracks space out about 4x wider.
	wide_far.buildup = wide_far.pavement().duplicate(true)
	wide_far.buildup.base().cohesion *= 0.25
	wide_far.buildup.base().friction_tan *= 0.25
	wide_far.reset()
	wide_far.advance_to(18.0)
	_check("thermal spacing sets the cross cracks", wide_far.stats().by_kind[K.TRANSVERSE] < mx.stats().by_kind[K.TRANSVERSE],
		"%.1f m on a slippery base, %.1f m at the default" % [wide_far.stats().by_kind[K.TRANSVERSE], mx.stats().by_kind[K.TRANSVERSE]])
	# Standing water: more potholes where the lot holds water.
	var dry := _sim()
	dry.ponding = 0.0
	dry.reset()
	dry.advance_to(20.0)
	var wet := _sim()
	wet.ponding = 2.0
	wet.reset()
	wet.advance_to(20.0)
	_check("standing water makes more potholes", _holes(wet) > _holes(dry), "%d hole cells wet, %d dry" % [_holes(wet), _holes(dry)])
	# Spot sealcoat: a few black spots over the roughest areas; a coat only, so the cracks stay; wears off the
	# wheel paths first.
	var cs := _sim()
	cs.advance_to(16.0)
	var cracked: float = cs.stats().crack_m
	cs.do_action(A.SURFACE_SEAL)
	var spot_area := 0.0
	for sp in cs.seal_spots:
		spot_area += absf(_area(sp.poly))
	_check("spot sealcoat lays a few spots", cs.seal_spots.size() == cs.sealcoat_spots and spot_area > 3.0 and spot_area < 40.0,
		"%d spots, %.1f m2" % [cs.seal_spots.size(), spot_area])
	_check("sealcoat leaves the cracks", is_equal_approx(cs.stats().crack_m, cracked), "%.0f m" % cs.stats().crack_m)
	var spot0: Dictionary = cs.seal_spots[0]
	cs.advance_to(16.0 + cs.sealcoat_life)
	var wheel_left := cs.sealcoat_left(Vector2(cs.wheel_paths[0], 5.0), spot0.born)
	var mid_left := cs.sealcoat_left(Vector2(cs.lane_joint_x - 0.6, 5.0), spot0.born)
	_check("sealcoat wears off the wheel paths first", wheel_left < mid_left and wheel_left < 0.5, "%.2f in a wheel path, %.2f between" % [wheel_left, mid_left])

	# A road crew keeps the road usable.
	var crew := _sim()
	crew.auto_maintain = true
	crew.reset()
	var worst := 100.0
	for y in range(1, 41):
		crew.advance_to(y)
		worst = minf(worst, crew.stats().pci)
	_check("road crew keeps it above 20", worst > 20.0, "worst %.0f over 40 years, %d repairs" % [worst, crew.log_lines.size()])

	# The lab scene: the slider scrubs, the lab runs only sourced models.
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	var lsim: AsphaltSim = lab.get_node("Sim")
	(lab.get_node("Panel/Scroll/Box/Timeline") as HSlider).value = 12.0
	await process_frame
	_check("timeline scrubs the lab", is_equal_approx(lsim.time, 12.0), "year %.1f" % lsim.time)
	# T2 -> T0: the plan's surface is drawn at the model's albedo (the base shader's sourced grey).
	var shaded := 0
	var grey_ok := lsim.albedo() > BinderAgeing.ALBEDO_FRESH
	for cv: AsphaltCanvas in lab.find_children("*", "AsphaltCanvas", true, false):
		if cv.base == null or cv.mode != AsphaltCanvas.Mode.COLOR or not (cv.base.material is ShaderMaterial):
			continue
		var mat: ShaderMaterial = cv.base.material
		shaded += 1
		grey_ok = grey_ok and mat.get_shader_parameter("use_albedo") == true and is_equal_approx(mat.get_shader_parameter("albedo"), lsim.albedo())
	_check("the plan is drawn at the model's albedo", grey_ok and shaded > 0, "albedo %.3f at year %.1f, %d plan(s)"
		% [lsim.albedo(), lsim.surface_age(), shaded])
	_stone_plan_check(lab, lsim)
	# T4 -> T0: the plan and the section rut by the loads model's amounts (placeholders off).
	var wp0: float = lsim.wheel_paths[0]
	var lr := lsim.rut_layers(wp0)
	var model_rut: float = lr.ac + lr.base + lr.sg
	var t4res := 0.02
	var t4hm := lsim.bake_height(t4res)
	var t4w := int(round(lsim.size.x / t4res)) + 1
	var t4row := int(round(5.0 / t4res))
	var t4at := t4hm[t4row * t4w + int(round(wp0 / t4res))]
	var t4between := t4hm[t4row * t4w + int(round((wp0 + 1.07) / t4res))]
	_check("the plan ruts with the loads", model_rut > 0.002 and absf(t4at + model_rut) < 2e-4 and t4between > t4at
		and lr.base > 0.0 and lr.sg > lr.base,
		"%.1f mm in the wheel path at year %.1f (asphalt %.1f, base %.1f, subgrade %.1f), %.1f mm between the paths"
		% [-t4at * 1000.0, lsim.surface_age(), lr.ac * 1000.0, lr.base * 1000.0, lr.sg * 1000.0, -t4between * 1000.0])
	var esals0 := lsim.esals_per_year
	(lab.get_node("Panel/Scroll/Box/TrafficRow/Esals") as SpinBox).value = 5000.0
	var lr2 := lsim.rut_layers(wp0)
	var heavier: float = lr2.ac + lr2.base + lr2.sg
	_check("more traffic ruts deeper", heavier > model_rut and lsim.esals_per_year == 5000.0,
		"%.1f mm at %d ESAL/yr, %.1f mm at 5000" % [model_rut * 1000.0, esals0, heavier * 1000.0])
	(lab.get_node("Panel/Scroll/Box/TrafficRow/Esals") as SpinBox).value = esals0
	# The lab shows only what is sourced: no placeholder damage, ruts or repairs (docs/ASPHALT_SCIENCE.md, Scope).
	_check("the lab shows only sourced models", not lsim.placeholders and lsim.cracks.is_empty() and lsim.rut_depth() == 0.0
		and lab.get_node_or_null("Panel/Scroll/Box/Repair0") == null, "year %.1f, %d cracks, rut %.1f mm" % [lsim.time,
		lsim.cracks.size(), lsim.rut_depth() * 1000.0])
	var panel := lab.get_node("Panel") as Control
	_check("side panel keeps its width", panel.size.x <= 331.0, "%.0f px" % panel.size.x)

	(lab.get_node("Panel/Scroll/Box/Timeline") as HSlider).value = 0.0
	await process_frame
	(lab.get_node("Panel/Scroll/Box/PlayRow/PlayButton") as Button).button_pressed = true
	for i in 30:
		lab._process(1.0 / 60.0)
	_check("Play runs from year 0 at 60 fps", lsim.time >= 0.8, "year %.1f after half a second" % lsim.time)
	(lab.get_node("Panel/Scroll/Box/PlayRow/PlayButton") as Button).button_pressed = false
	(lab.get_node("Panel/Scroll/Box/PlayRow/View") as OptionButton).select(3)
	(lab.get_node("Panel/Scroll/Box/PlayRow/View") as OptionButton).item_selected.emit(3)
	lab.draw_relief()
	var relief: TextureRect = lab.get_node("Stage/Views/ReliefView")
	_check("relief view shows the height map", relief.visible and relief.texture != null and relief.texture.get_width() == 501,
		"%s" % [relief.texture.get_size() if relief.texture else "no texture"])
	# The build-up can be edited: thicker asphalt on the same base and subgrade (the shared preset is left alone).
	var slip0 := lsim.slip_length()
	(lab.get_node("Panel/Scroll/Box/AsphaltRow/AsphaltMM") as SpinBox).value = 150.0
	(lab.get_node("Panel/Scroll/Box/CbrRow/Cbr") as SpinBox).value = 6.0
	lab._process(0.0)
	_check("the build-up can be edited", is_equal_approx(lsim.thickness(), 0.15) and is_equal_approx(lsim.pavement().subgrade_cbr, 6.0)
		and lsim.slip_length() > slip0 and is_equal_approx(AsphaltSim.DEFAULT_BUILDUP.asphalt_thickness(), 3.0 * 0.0254),
		"asphalt %.0f mm, CBR %.0f, slip length %.2f -> %.2f m" % [lsim.thickness() * 1000.0, lsim.pavement().subgrade_cbr, slip0, lsim.slip_length()])
	# Plan + section: the cross-section slices the road at the cut, and clicking on the plan moves the cut.
	var view := lab.get_node("Panel/Scroll/Box/PlayRow/View") as OptionButton
	view.select(5)
	view.item_selected.emit(5)
	_stone_section_check(lab, lsim)
	var section: CrossSectionCanvas = lab.get_node("Stage/SectionView")
	lsim.placeholders = true   # the drawings are checked on the placeholder road, which has distresses to draw
	lsim.reset()
	lsim.advance_to(16.0)
	section.refresh()
	var across := section.crossings()
	var depth_ok := not across.is_empty()
	for cr in across:   # on the road, and as deep as the height map cuts it
		depth_ok = depth_ok and cr.x >= 0.0 and cr.x <= lsim.size.x and (cr.sealed or is_equal_approx(cr.depth, lsim.crack_depth(cr.width)))
	_check("cross-section slices the road", section.visible and section.profile.size() == int(round(lsim.size.x / section.res)) + 1
		and depth_ok, "%d profile samples, %d cracks crossed at %.2f m" % [section.profile.size(), across.size(), section.cut_y])
	var plan := lab.get_node("Stage/Views/ColorView") as TextureRect
	var r := section.plan_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = r.position + Vector2(r.size.x * 0.5, r.size.y * 0.25)
	lab._on_plan_input(click)
	_check("clicking the plan moves the cut", absf(section.cut_y - lsim.size.y * 0.25) < 0.05, "cut at %.2f m" % section.cut_y)
	# T2 -> T0: the binder grade box edits the copy, and the section shades the asphalt by the model's stiffness,
	# worked out again here from the site and grade, at the top, middle and bottom of each asphalt layer.
	(lab.get_node("Panel/Scroll/Box/BinderRow/BinderPG") as SpinBox).value = 70.0
	lab._process(0.0)
	lsim.advance_to(16.0)
	section.refresh()
	var model := BinderAgeing.for_layer(lsim.site(), lsim.pavement().surface(), 20)
	var age := lsim.surface_age()
	var grad_ok := lsim.pavement().surface().binder_hpg == 70.0 and AsphaltSim.DEFAULT_BUILDUP.surface().binder_hpg == 64.0 and age > 1.0
	var top_d := 0.0
	var last_tint := 2.0
	for l in lsim.pavement().layers:
		if l.kind != PavementLayer.Kind.ASPHALT:
			break
		for f: float in [0.0, 0.5, 1.0]:
			var d := top_d + l.thickness * f
			var tint := section.binder_tint(d)
			grad_ok = grad_ok and absf(section.binder_log_g(d) - model.log_g(d, age)) < 1e-9 and tint < last_tint
			last_tint = tint
		top_d += l.thickness
	var top_tint := section.binder_tint(0.0)
	grad_ok = grad_ok and top_tint > 0.0 and is_equal_approx(top_tint, (model.log_g(0.0, age) - model.log_g0) / (4.5 - model.log_g0))
	_check("the section's stiffness gradient is the model's", grad_ok, "PG %.0f at %.1f years: log |G*| %.2f at the top, %.2f at %.0f mm; shade %.2f to %.2f"
		% [lsim.pavement().surface().binder_hpg, age, section.binder_log_g(0.0), section.binder_log_g(top_d), top_d * 1000.0, top_tint, last_tint])
	# LTPP distress map: the survey drawn with the appendix A symbols, and the data sheet totals.
	view.select(6)
	view.item_selected.emit(6)
	var map: DistressMapCanvas = lab.get_node("Stage/MapView")
	map.refresh()
	_check("distress map view shows the survey", map.visible and not section.visible and not plan.get_parent().visible
		and map.survey != null and not map.survey.areas.is_empty(), "%d areas, %d crack lines" % [map.survey.areas.size(), map.survey.lines.size()])

	_binder_ageing_checks()
	_loads_checks()

	print("\n%s: %d failure(s)" % ["FAIL" if failures else "PASS", failures])
	quit(1 if failures else 0)



## Angles (degrees) at which freely growing cracks meet another crack: shrinkage cracks (transverse, lane joint),
## fatigue cracks and the rest (edge); lane joint pieces meeting end on (`seam`); and how many crack ends there are.
func _junctions(sim: AsphaltSim) -> Dictionary:
	var out := { shrink = [], fatigue = [], other = [], seam = 0, ends = 0 }
	for c in sim.cracks:
		if not c.alive or c.guide.size() > 0 or c.kind == K.SLIPPAGE:
			continue
		if c.growing or c.length >= c.max_len - 0.03 or c.pts.size() <= 2:
			continue
		out.ends += 1
		var tip := c.pts[c.pts.size() - 1]
		for o in sim.cracks:
			if o != c and o.alive and o.pts.size() > 1 and _near_line(o.pts, tip, 0.006):
				# the angle they meet at: the last 7.5 cm of this crack against the other one there
				var k := 1
				for j in range(1, o.pts.size()):
					if o.pts[j].distance_squared_to(tip) < o.pts[k].distance_squared_to(tip):
						k = j
				var a := (tip - c.pts[maxi(0, c.pts.size() - 4)]).angle()
				var b := (o.pts[k] - o.pts[k - 1]).angle()
				var ang := absf(angle_difference(a, b))
				var deg := rad_to_deg(minf(ang, PI - ang))
				if c.kind == K.JOINT and o.kind == K.JOINT:
					out.seam += 1        # two pieces of the paving seam meeting end on: one crack, not a junction
				elif c.kind == K.WHEELPATH or c.kind == K.FATIGUE:
					out.fatigue.append(deg)
				elif c.kind == K.TRANSVERSE or c.kind == K.JOINT:
					out.shrink.append(deg)
				else:
					out.other.append(deg)
				break
	return out


func _mean(v: Array) -> float:
	var m := 0.0
	for x in v:
		m += x
	return m / maxf(v.size(), 1)

func _sim_at(t: float) -> AsphaltSim:
	var s := _sim()
	s.advance_to(t)
	return s


## T2 binder ageing (docs/ASPHALT_ROADMAP.md). Targets from docs/asphalt_checks/binder_ageing_chain.py, the Python
## check of the whole chain against the NOAA normals.
func _binder_ageing_checks() -> void:
	var btv: SiteClimate = load("res://assets/asphalt/climates/burlington_vt.tres")
	var ccr: SiteClimate = load("res://assets/asphalt/climates/concord_ca.tres")

	# Step 1: the climate table. July is NOAA's 82.4 F high; Jan 1 lies between the December and January normals.
	_check("climate holds the NOAA normals", btv.air_high_f.size() == 12 and btv.air_low_f.size() == 12
		and is_equal_approx(btv.air_high(15.2 + 30.4 * 6), SiteClimate.f_to_c(82.4))
		and absf(btv.air_low(0) - SiteClimate.f_to_c(lerpf(21.3, 12.9, (365 - 349.6) / 30.4))) < 1e-6,
		"Burlington July high %.1f C, Jan 1 low %.1f C" % [btv.air_high(197.6), btv.air_low(0)])

	# Step 2: pavement temperature. The equations by hand: Tair 30 C, lat 40, surface: 54.32 + 23.4 - 4 - 15.14 log10 25.
	var by_hand := 54.32 + 0.78 * 30.0 - 0.0025 * 1600.0 - 15.14 * 1.39794
	var by_hand_low := -1.56 + 0.72 * -10.0 - 0.004 * 1600.0 + 6.26 * 1.39794
	_check("LTPP pavement temperature equations", absf(PavementTemperature.high(30, 40, 0) - by_hand) < 1e-3
		and absf(PavementTemperature.low(-10, 40, 0) - by_hand_low) < 1e-3
		and is_equal_approx(PavementTemperature.day_shape(6), 0.0) and is_equal_approx(PavementTemperature.day_shape(15), 1.0),
		"high %.2f C, low %.2f C" % [by_hand, by_hand_low])
	var rows := []
	var ok := true
	for site: Array in [[btv, 4399, 50.04, -8.36, 28.173, -6.701], [ccr, 5600, 53.81, 4.90, 40.768, 4.999]]:
		var c: SiteClimate = site[0]
		var temps := PavementTemperature.year(c, 0.0)
		var warm := 0
		for t in temps:
			if t >= 20.0:
				warm += 1
		var hot := Array(temps).max() as float
		var cold := Array(temps).min() as float
		ok = ok and warm == site[1] and absf(hot - site[2]) < 0.01 and absf(cold - site[3]) < 0.01 \
			and absf(temps[15] - site[4]) < 1e-3 and absf(temps[6] - site[5]) < 1e-3
		rows.append("%s %d h >= 20 C, %.1f to %.1f C" % [c.title.get_slice(",", 0), warm, cold, hot])
	_check("pavement temperature matches the chain", ok, "; ".join(rows))

	# Step 4: the binder grade on the build-up, and the binder's inputs from it (eqs. 26, 27): PG 64-22 gives
	# log |G*|0 0.717 and M 0.832 (Model 1: 0.72, 0.83); by hand below. Stiffer grades start harder, age less.
	var asphalt := (load("res://assets/asphalt/buildups/c620_table3b_cbr9.tres") as PavementBuildup).surface()
	var g0 := BinderAgeing.unaged_log_g(asphalt.binder_hpg)
	var mm := BinderAgeing.susceptibility(asphalt.binder_hpg)
	_check("binder grade sets the ageing inputs", asphalt.binder_hpg == 64.0
		and absf(g0 - 6.552 / (1.0 + pow(64.0 / 107.167, -4.068))) < 1e-12 and absf(mm - 0.94 / (1.0 + pow(64.0 / 82.68, 7.96))) < 1e-12
		and absf(g0 - 0.7167) < 1e-4 and absf(mm - 0.8317) < 1e-4
		and BinderAgeing.unaged_log_g(70) > g0 and BinderAgeing.susceptibility(70) < mm,
		"PG %.0f: log |G*|0 %.3f, M %.3f; PG 70: %.3f, %.3f" % [asphalt.binder_hpg, g0, mm,
		BinderAgeing.unaged_log_g(70), BinderAgeing.susceptibility(70)])

	# Step 3: surface kinetics and depth (NCHRP 973 eqs. 1-3, 22), with the build-up's PG 64-22.
	# The rates by hand at 95 C with NCHRP 871's constants (Model 1: about 0.4 /day and 0.054 /day), and the
	# equivalent time inverting eq. 1.
	var t95 := 95.0 + BinderAgeing.KELVIN
	var back := BinderAgeing.equivalent_days(BinderAgeing.rise(20.0, t95, mm), t95, mm)
	_check("NCHRP 973 kinetics constants", absf(BinderAgeing.kf(t95) - 1.25e13 * exp(-95.04 / (0.008314 * 368.15))) < 1e-9
		and absf(BinderAgeing.kc(t95) - 3.68e7 * exp(-62.21 / (0.008314 * 368.15))) < 1e-9 and absf(BinderAgeing.kf(t95) - 0.4) < 0.01
		and absf(BinderAgeing.kc(t95) - 0.054) < 0.001
		and absf(back - 20.0) < 1e-6, "kf %.3f /day, kc %.4f /day at 95 C; 20 days back as %.9f" % [BinderAgeing.kf(t95), BinderAgeing.kc(t95), back])
	# The chain table, log |G*| at the surface and at 2 cm, and AP, to 1e-3 (chain printed to 5 places).
	var chain := {
		btv: [[1, 0.222659, 0.95927, 0.83010], [5, 1.071746, 1.74999, 1.19983], [10, 2.086766, 2.46705, 1.53511], [20, 4.093201, 3.38118, 1.96253]],
		ccr: [[1, 0.450588, 1.04606, 0.87068], [5, 1.997013, 1.97336, 1.30427], [10, 3.798495, 2.74459, 1.66488], [20, 7.385434, 3.64992, 2.08819]],
	}
	var aged := {}
	ok = true
	rows = []
	for c: SiteClimate in chain:
		var b := BinderAgeing.for_layer(c, asphalt, 20)
		aged[c] = b
		for r: Array in chain[c]:
			ok = ok and absf(b.ageing(r[0]) - r[1]) < 1e-3 and absf(b.log_g(0.0, r[0]) - r[2]) < 1e-3 and absf(b.log_g(0.02, r[0]) - r[3]) < 1e-3
		rows.append("%s surface %.2f / %.2f / %.2f at 1 / 5 / 10 yr, 2 cm %.2f at 10" % [c.title.get_slice(",", 0),
			b.log_g(0.0, 1), b.log_g(0.0, 5), b.log_g(0.0, 10), b.log_g(0.02, 10)])
	_check("binder ageing matches the chain", ok, "; ".join(rows))
	# Eq. 22's limits: fully aged, the surface reaches 4.5 and deep down log |G*|0 + 0.916 M; younger is softer, deeper too.
	var full: BinderAgeing = aged[btv]
	var saved := full.n
	full.n = 1e3
	var top := full.log_g(0.0, 20)
	var deep := full.log_g(100.0, 20)
	full.n = saved
	var falls := true
	for z in [0.0, 0.01, 0.02, 0.04, 0.06]:
		for yr in range(1, 21):
			falls = falls and full.log_g(z, yr) > full.log_g(z, yr - 1) and full.log_g(z, yr) > full.log_g(z + 0.01, yr)
	_check("binder hardens with age, most at the surface", absf(top - 4.5) < 1e-9 and absf(deep - (g0 + 0.916 * mm)) < 0.01
		and is_equal_approx(full.log_g(0.0, 0), g0) and falls, "limits %.3f at the surface, %.3f deep" % [top, deep])
	# Between topics: a hotter climate ages the binder faster, at every depth and year.
	var hotter := true
	for z in [0.0, 0.02, 0.06]:
		for yr in range(1, 21):
			hotter = hotter and aged[ccr].log_g(z, yr) > aged[btv].log_g(z, yr)
	# Step 6: albedo against Pomerantz et al. 2000 fig. 1, in the Concord climate it was calibrated on: fresh 0.04,
	# then 0.08, 0.11 and 0.12 at 1, 3 and 5 years; 0.12 +- 0.03 after 5 years and never over ~0.16.
	var cc: BinderAgeing = aged[ccr]
	var alb_ok := (is_equal_approx(cc.albedo(0), 0.04) and absf(cc.albedo(1) - 0.08) < 0.005 and absf(cc.albedo(3) - 0.11) < 0.005
		and absf(cc.albedo(5) - 0.12) < 0.005)
	for yr in range(1, 21):
		alb_ok = alb_ok and cc.albedo(yr) > cc.albedo(yr - 1) and cc.albedo(yr) <= 0.16 and aged[btv].albedo(yr) < cc.albedo(yr)
		if yr >= 5:
			alb_ok = alb_ok and absf(cc.albedo(yr) - 0.12) <= 0.03
	_check("albedo follows Pomerantz", alb_ok, "Concord %.3f / %.3f / %.3f / %.3f / %.3f at 0 / 1 / 3 / 5 / 10 yr; Burlington %.3f at 5"
		% [cc.albedo(0), cc.albedo(1), cc.albedo(3), cc.albedo(5), cc.albedo(10), aged[btv].albedo(5)])
	_check("a hotter climate ages the binder faster", hotter, "Concord %.2f against Burlington %.2f at the surface, 10 yr"
		% [aged[ccr].log_g(0.0, 10), aged[btv].log_g(0.0, 10)])
	_stone_tile_checks()


## T2 step 6c part 2: the plan is drawn from the stones, its mean held at the model's albedo; tiles laid from corner
## colours seeded by the sim, one per 100 mm tile corner, even odds, the same each time and new with each surface.
func _stone_plan_check(lab: Control, lsim: AsphaltSim) -> void:
	var stones_ok := false
	var detail := "no stone plan"
	for cv: AsphaltCanvas in lab.find_children("*", "AsphaltCanvas", true, false):
		if cv.stone_tiles == null or cv.mode != AsphaltCanvas.Mode.COLOR:
			continue
		var mat: ShaderMaterial = cv.base.material
		var set := cv.stone_tiles
		var depth := set.depth_for_albedo(lsim.albedo())
		var row: Vector2 = set.row_at(depth)
		var corners: Image = (mat.get_shader_parameter("stone_corners") as ImageTexture).get_image()
		var ones := 0
		for y in corners.get_height():
			for x in corners.get_width():
				ones += int(corners.get_pixel(x, y).r > 0.5)
		var ones_share := float(ones) / (corners.get_width() * corners.get_height())
		var again := set.corner_colours(7, lsim.size)
		var same := again.get_data() == set.corner_colours(7, lsim.size).get_data() and again.get_data() != set.corner_colours(8, lsim.size).get_data()
		stones_ok = (mat.get_shader_parameter("use_stones") == true and absf(set.albedo_at(depth) - lsim.albedo()) < 0.001
			and mat.get_shader_parameter("stone_row") == int(row.x) and is_equal_approx(mat.get_shader_parameter("stone_row_f"), row.y)
			and corners.get_width() == 101 and corners.get_height() == 101 and absf(ones_share - 0.5) < 0.03 and same
			and set.depth_for_albedo(BinderAgeing.ALBEDO_FRESH) == 0.0
			# one plan pixel per stone cell: a pixel that isn't a whole cell draws some cells twice, a line every ~20 cm
			and is_equal_approx(cv.px_per_m * set.cell_mm / 1000.0, 1.0))
		detail = "%.0f px/m, worn %.2f mm for albedo %.3f (tiles' mean %.3f), %d x %d corners, %.1f %% colour 1" % [cv.px_per_m, depth, lsim.albedo(),
			set.albedo_at(depth), corners.get_width(), corners.get_height(), 100.0 * ones_share]
	_check("the plan is drawn from the stones", stones_ok, detail)


## T2 step 6c part 3: the true-scale detail at the cut shows the stones the plan shows. Along 4 cuts of 1.5 m: the
## stone share of the cut matches the mix (38.6 % of the baked cuts; 38.1 % by volume, Delesse); the fresh surface
## lies on or over every stone top and its MPD is the Python render's (0.41 mm; FHWA-HRT-25-100 0.35, VTRC
## 0.39-0.49); worn, the share of the cut where stone shows matches the plan's share at that depth (the 0.5 mm depth
## pixels count tops up to 0.25 mm under the worn level: about +2 points over the whole atlas).
func _stone_section_check(lab: Control, lsim: AsphaltSim) -> void:
	var detail: StoneDetailCanvas = lab.get_node("Stage/Views/StoneDetail")
	var set := detail.stone_tiles
	detail.refresh()
	var plan_corners: Image = null
	for cv: AsphaltCanvas in lab.find_children("*", "AsphaltCanvas", true, false):
		if cv.stone_tiles and cv.mode == AsphaltCanvas.Mode.COLOR:
			plan_corners = ((cv.base.material as ShaderMaterial).get_shader_parameter("stone_corners") as ImageTexture).get_image()
	var corners := set.corner_colours(StoneTileSet.surface_seed(lsim.seed, lsim.surface_born, lsim.size), lsim.size)
	var same_stones := plan_corners != null and plan_corners.get_data() == corners.get_data()
	var px := set.section_px_mm
	var n := 0
	var st := 0
	var on_top := true
	var mpd := 0.0
	var segs := 0
	var on := [0, 0]
	var cols_all := 0
	for cut_y in [1.07, 3.33, 5.51, 7.89]:
		var sl := set.section_slice(corners, cut_y, 1000.0, int(1500.0 / px))
		var rows: int = sl["rows"]
		var cls: PackedByteArray = sl["cls"]
		var fr: PackedFloat32Array = sl["fresh"]
		for i in int(sl["cols"]):
			var top := -set.depth_mm
			for k in rows:
				if cls[i * rows + k] > 0:
					top = -k * px
					break
			on_top = on_top and fr[i] >= top + set.film_mm - 1e-4
			for k in rows:
				if -(k + 0.5) * px <= fr[i]:
					n += 1
					st += int(cls[i * rows + k] > 0)
			# worn 0.5 and 2 mm: stone shows in this column (the plan's rule)
			on[0] += int(set.held_top(sl, i, 0.5) >= 0)
			on[1] += int(set.held_top(sl, i, 2.0) >= 0)
		cols_all += int(sl["cols"])
		# MPD (ISO 13473-1 as render_road.py): per 100 mm, the mean of the two halves' peaks less the mean level
		var seg := int(100.0 / px)
		for i0 in range(0, fr.size() - seg + 1, seg):
			var p1 := -INF
			var p2 := -INF
			var m := 0.0
			for j in seg:
				var v := fr[i0 + j]
				m += v / seg
				if j < seg / 2:
					p1 = maxf(p1, v)
				else:
					p2 = maxf(p2, v)
			mpd += 0.5 * (p1 + p2) - m
			segs += 1
	mpd /= segs
	var share := float(st) / n
	var shows := [float(on[0]) / cols_all, float(on[1]) / cols_all]
	# The section bake against the plan bake, then the game's cuts against the section bake. Four cuts of 1.5 m
	# sample about 600 stones: their 99 % range (bake_stone_tiles.py's atlas, random layouts) is +-0.025 on the
	# stone share, +-0.035 / +-0.06 on stone showing at 0.5 / 2 mm.
	var s05 := set.section_show_share[set.wear_mm.find(0.5)]
	var s20 := set.section_show_share[set.wear_mm.find(2.0)]
	_check("the stone detail cuts the plan's stones", detail.visible and same_stones and not detail.surface.is_empty() and on_top
		and absf(s05 - set.share_at(0.5)) < 0.04 and absf(s20 - set.share_at(2.0)) < 0.04
		and absf(share - set.section_stone_share) < 0.025 and absf(shows[0] - s05) < 0.035 and absf(shows[1] - s20) < 0.06
		and absf(mpd - 0.412) < 0.08,
		"stone %.1f %% of the cuts (baked %.1f %%); showing %.1f / %.1f %% at 0.5 / 2 mm (section bake %.1f / %.1f, plan %.1f / %.1f %%); fresh MPD %.2f mm"
		% [100.0 * share, 100.0 * set.section_stone_share, 100.0 * shows[0], 100.0 * shows[1], 100.0 * s05, 100.0 * s20,
		100.0 * set.share_at(0.5), 100.0 * set.share_at(2.0), mpd])


## T2 step 6c part 1: the baked stone tile set (docs/asphalt_checks/bake_stone_tiles.py on the accepted corner-tile
## set). Targets from that bake: mean stone share 22.1 % at 0.5 mm worn and 43.8 % at 2 mm; fresh = binder film.
func _stone_tile_checks() -> void:
	var set: StoneTileSet = load("res://assets/asphalt/stones/cell18_corner_tiles.tres")
	var n := set.cells()
	var img := set.atlas.get_image()
	var size_ok := n == 20 and img.get_width() == StoneTileSet.TILES * n and img.get_height() == set.wear_mm.size() * n
	var mono := set.mean_share[0] == 0.0
	for i in range(1, set.wear_mm.size()):
		mono = mono and set.wear_mm[i] > set.wear_mm[i - 1] and set.mean_share[i] > set.mean_share[i - 1]
	# The atlas agrees with the mean table: average every tile's cells at 0.5 mm worn.
	var sum := 0.0
	for c in StoneTileSet.TILES:
		for cy in n:
			for cx in n:
				sum += set.cell_share(c, cx, cy, 0.5)
	var atlas_mean := sum / (StoneTileSet.TILES * n * n)
	_check("stone tile set baked", size_ok and mono and absf(set.share_at(0.5) - 0.221) < 0.002 and absf(set.share_at(2.0) - 0.438) < 0.002
		and absf(atlas_mean - set.share_at(0.5)) < 0.003 and set.cell_share(StoneTileSet.code(1, 0, 1, 0), 3, 7, 0.0) == 0.0,
		"%d tiles of %d cells, share %.3f / %.3f at 0.5 / 2 mm (atlas %.3f), albedo %.3f / %.3f" % [StoneTileSet.TILES, n,
		set.share_at(0.5), set.share_at(2.0), atlas_mean, set.albedo_at(0.5), set.albedo_at(2.0)])
	# Worn depth against age reproduces Pomerantz fig. 1 (Concord) through the stones: 0.08 / 0.11 / 0.12 at 1 / 3 / 5 yr.
	var a1 := set.albedo_at(set.depth_at(1)); var a3 := set.albedo_at(set.depth_at(3)); var a5 := set.albedo_at(set.depth_at(5))
	_check("stone albedo against age follows Pomerantz", absf(a1 - 0.08) < 0.003 and absf(a3 - 0.11) < 0.003 and absf(a5 - 0.12) < 0.003
		and set.depth_at(10) >= set.depth_at(5), "%.3f / %.3f / %.3f at 1 / 3 / 5 yr (worn %.2f / %.2f / %.2f mm)"
		% [a1, a3, a5, set.depth_at(1), set.depth_at(3), set.depth_at(5)])


## T4 loads: fatigue and rutting (docs/ASPHALT_ROADMAP.md, ASPHALT_SCIENCE.md Model 3). Targets from
## docs/asphalt_checks/loads_chain.py and loads_fast.py.
func _loads_checks() -> void:
	var b: PavementBuildup = load("res://assets/asphalt/buildups/c620_table3b_cbr9.tres")
	var sim := AsphaltSim.new()
	# Step 1: the new inputs, as Model 3 sets them.
	_check("the build-up carries the load inputs", b.surface().air_voids == 3.2 and b.surface().effective_binder == 12.1
		and b.base().resilient_modulus == 275790000.0 and b.base().poisson == 0.35 and b.subgrade_poisson == 0.35
		and b.subgrade_fine_grained and absf(b.water_table - 3.048) < 1e-9 and sim.esals_per_year == 500.0
		and sim.wander == 0.254,
		"Va %.1f %%, Vbe %.1f %%, base %.0f MPa, water table %.2f m, %d ESAL/yr, wander %.3f m" % [b.surface().air_voids,
		b.surface().effective_binder, b.base().resilient_modulus / 1e6, b.water_table, sim.esals_per_year, sim.wander])

	# Step 2a: the mix modulus (Mn/DOT 97-06 Table 5.1 fit, loads_chain.py): 13.45 / 7.97 / 2.32 / 0.72 GPa at
	# -18 / 1 / 25 / 40 C, 0.1 s (measured 13.5 / 7.1 / 2.4 / 0.74); stiffer with ageing (AMAC, c 0.54).
	var mods := []
	for t in [-18.0, 1.0, 25.0, 40.0]:
		mods.append(MixModulus.modulus(t) / 1e6)
	_check("mix modulus follows its fit", absf(mods[0] - 13454) < 2 and absf(mods[1] - 7970) < 2 and absf(mods[2] - 2321) < 2
		and absf(mods[3] - 724) < 2 and MixModulus.modulus(25.0, MixModulus.ageing_shift(1.0)) > MixModulus.modulus(25.0)
		and is_equal_approx(MixModulus.ageing_shift(1.0), 0.54),
		"%.0f / %.0f / %.0f / %.0f MPa at -18 / 1 / 25 / 40 C; aged by 1 log unit at 25 C: %.0f MPa" % [mods[0], mods[1],
		mods[2], mods[3], MixModulus.modulus(25.0, 0.54) / 1e6])

	# Step 2b: layered elastic. One layer against Boussinesq's closed form on the axis (Pan Table 1.1 integrated over
	# the circle, derived): eps_z = -(1 + nu) q / E (1 - 2 nu + 2 nu z / sqrt(a^2 + z^2) - z^3 / (a^2 + z^2)^1.5).
	var q := 827.4e3
	var a := 0.0877
	var hs := LayeredElastic.new(PackedFloat64Array([0.0]), PackedFloat64Array([0.05, 0.1, 0.3]))
	var e1 := hs.strains(PackedFloat64Array(), PackedFloat64Array([100e6]), PackedFloat64Array([0.35]), q, a)
	var worst := 0.0
	for k in 3:
		var z: float = [0.05, 0.1, 0.3][k]
		var bz := -(1.35) * q / 100e6 * (1.0 - 0.7 + 0.7 * z / sqrt(a * a + z * z) - pow(z, 3) / pow(a * a + z * z, 1.5))
		worst = maxf(worst, absf(e1[k][0] / bz - 1.0))
	_check("layered elastic: one layer is Boussinesq", worst < 0.002, "worst %.3f %% on the axis at 50, 100, 300 mm" % (worst * 100.0))
	# Six layers (the default road's July structure, year 10) against the reference solver of loads_chain.py.
	var radii := PackedFloat64Array([0.0, 0.1, 0.1525, 0.3, 0.6])
	var depths := PackedFloat64Array([0.0, 0.2 * a, 1.5 * 0.0254, 3.0 * 0.0254 - 1e-6, 7.0 * 0.0254 + 1e-6, 26.1 * 0.0254])
	var le := LayeredElastic.new(radii, depths)
	var t0 := Time.get_ticks_usec()
	var res := le.strains(PackedFloat64Array([0.0127, 0.0127, 0.0254, 0.0254, 0.1016]),
		PackedFloat64Array([4411e6, 3471e6, 3110e6, 2983e6, 275.79e6, 2555.0 * pow(9.0, 0.64) * 6894.757]),
		PackedFloat64Array([0.35, 0.35, 0.35, 0.35, 0.35, 0.35]), q, a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var ref := [   # microstrain: eps_zz then eps_rr (eps_tt equals eps_rr at r = 0)
		[[227.871, 175.392, 98.242, 17.049, -3.08], [-320.124, -75.394, -5.532, 43.454, 25.366]],
		[[13.485, 94.434, 61.86, 13.291, -0.682], [-138.345, -104.602, -26.537, 18.4, 14.054]],
		[[-143.058, -23.81, 9.624, 7.062, 1.978], [29.441, -32.713, -28.471, -7.743, 0.949]],
		[[-418.404, -202.851, -85.296, -4.157, 6.775], [343.767, 79.943, -33.002, -55.759, -23.07]],
		[[-1049.902, -812.715, -608.283, -225.941, -18.446], [391.523, 240.333, 120.95, -49.583, -61.62]],
		[[-190.12, -183.234, -174.614, -138.508, -61.65], [70.644, 66.238, 60.778, 38.67, -2.195]]]
	var worst6 := 0.0
	for d in 6:
		var peak := 0.0
		for v in ref[d][0] + ref[d][1]:
			peak = maxf(peak, absf(v))
		for j in 5:
			worst6 = maxf(worst6, absf(res[d][j] * 1e6 - ref[d][0][j]) / peak)
			worst6 = maxf(worst6, absf(res[d][5 + j] * 1e6 - ref[d][1][j]) / peak)
	_check("layered elastic matches the reference", worst6 < 0.01,
		"worst %.2f %% of each depth's peak (surface against the reference at 0.1 mm); bottom of the asphalt eps_rr %.0f ue under a tire; %.0f ms" % [worst6 * 100.0, res[3][5] * 1e6, ms])

	# Steps 3-4: the default road against loads_chain.py (c 0.54, 0.05 m grid): DI 1.05e-5 / 5.22e-5 / 1.04e-4 /
	# 2.06e-4 and ruts 2.20 / 3.50 / 4.19 / 4.94 mm at 1 / 5 / 10 / 20 years; year 20 asphalt 0.76, base 0.74,
	# subgrade 3.43 mm. The game takes the surface itself where the check used 0.05 a (top sublayer only).
	var btv: SiteClimate = load("res://assets/asphalt/climates/burlington_vt.tres")
	var t1 := Time.get_ticks_msec()
	var loads := PavementLoads.new(b, btv, BinderAgeing.for_layer(btv, b.surface(), 40))
	var solve_ms := Time.get_ticks_msec() - t1
	var want := { 1: [1.046e-5, 2.199], 5: [5.216e-5, 3.505], 10: [1.0393e-4, 4.186], 20: [2.0644e-4, 4.937] }
	var rows := []
	var close := true
	for yr: int in want:
		var st := loads.at(yr)
		var ruts: Array = []
		var peak := 0.0
		var at_peak := {}
		for j in st.ac.size():
			var tot: float = st.ac[j] + st.base[j] + st.sg[j]
			if tot > peak:
				peak = tot
				at_peak = { ac = st.ac[j], base = st.base[j], sg = st.sg[j] }
		close = close and absf(st.damage / want[yr][0] - 1.0) < 0.03 and absf(peak * 1000.0 / want[yr][1] - 1.0) < 0.03
		rows.append("%d yr: DI %.3f e-4, rut %.2f mm (%.2f / %.2f / %.2f)" % [yr, st.damage * 1e4, peak * 1000.0, at_peak.ac * 1000.0,
			at_peak.base * 1000.0, at_peak.sg * 1000.0])
	_check("loads match the chain", close, "; ".join(rows) + "; strains in %d ms" % solve_ms)
	# Step 6, between topics (T1 -> T4): a thicker asphalt ruts less; more traffic damages more (Model 3 check 6).
	var thick := b.duplicate(true) as PavementBuildup
	thick.layers[0].thickness = 0.127
	var lt := PavementLoads.new(thick, btv, BinderAgeing.for_layer(btv, thick.surface(), 40))
	var peak_of := func(st: Dictionary) -> float:
		var pk := 0.0
		for j in st.ac.size():
			pk = maxf(pk, st.ac[j] + st.base[j] + st.sg[j])
		return pk
	var r3: float = peak_of.call(loads.at(20))
	var r5: float = peak_of.call(lt.at(20))
	var d500: float = loads.at(20).damage
	loads.esals_per_year = 5000.0
	var d5000: float = loads.at(20).damage
	var r3h: float = peak_of.call(loads.at(20))
	_check("thicker ruts less, more traffic more", r5 < r3 and r3h > r3 and absf(d5000 / d500 - 10.0) < 0.01,
		"20 yr: 76 mm %.1f mm, 127 mm %.1f mm at 500 ESAL/yr; 76 mm at 5000: %.1f mm, damage x %.2f" % [r3 * 1000.0,
		r5 * 1000.0, r3h * 1000.0, d5000 / d500])
	sim.free()

