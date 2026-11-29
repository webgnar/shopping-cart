class_name PavementLoads
extends RefCounted
## Loads (T4): bottom-up fatigue damage and rutting by layer under the traffic, year by year, across a wheel path.
## docs/ASPHALT_SCIENCE.md, Model 3; reproduces docs/asphalt_checks/loads_chain.py.
##
## Traffic: each ESAL is one pass of the 80 kN single axle on dual tires that defines it (the LTPP traffic report),
## 20 kN per tire at 120 psi, the duals 12 in apart (AASHTO MEPDG Manual of Practice 2008, MOP, pp. 82-83).
## Strains: LayeredElastic, at 1-37A's points (NCHRP 1-37A Part 3 ch. 3, fig. 3.3.9: asphalt sublayers 0.5, 0.5,
## then 1 in to 4 in, 4 in to 8 in, the rest; an unbound base over 6 in in a 2 in sublayer and at least 4 in ones;
## subgrade sublayers of at least 12 in down to 8 ft; the bottom of the asphalt for fatigue; asphalt sublayer middles
## shallower than 0.2 a interpolated between the surface and 0.2 a, p. 3.3.63).
## Each month in five temperature quintiles (normal deviates -1.2816, -0.5244, 0, 0.5244, 1.2816 of the month's
## hourly pavement temperature at the depth, 1-37A fig. 3.3.18), a fifth of the month's traffic in each. The asphalt
## modulus from MixModulus at that temperature, aged by T2's binder (BinderAgeing) through Model 2's AMAC shift.
## Fatigue: MOP eqs. 5-4a-d (2008 constants), Miner's sum (5-5), area cracked from the peak damage (5-6).
## Rutting: asphalt MOP 5-1a-d; base and subgrade 1-37A eqs. 3.3.9-3.3.12 (eps0/epsr read as a ratio; the printed
## "log" is a misprint, Model 3), water content from the water table (3.3.10e); months joined by strain hardening
## (1-37A fig. 3.3.19); the subgrade below 8 ft by eqs. 3.3.18-3.3.23 with k from the two deepest points (1-37A's own k
## goes unbounded off the wheels without bedrock: Model 3, Python check 8). Wander: the expectation over a normal
## lateral offset (ICT-20-010 fig. 27), on the profile for a load at one place.
## Responses are worked out at SAMPLE_YEARS and interpolated between them, as the Python check does.

const SAMPLE_YEARS := [1, 5, 10, 20, 30]   ## years the strains are worked out at; held after the last
const DX := 0.05                           ## m: the lateral grid across a wheel path (and the strain points out to FINE_TO)
const FINE_TO := 1.0                       ## m: strains every DX this far from the wheel path's centre, then at FAR
const FAR := [1.25, 1.5, 1.75, 2.0, 2.5, 3.0]   ## m: sparser points out where the subgrade's broad rut fades
const HALF := 3.0                          ## m: the profiles run this far either side of the wheel path
const TIRE_GAP := 0.3048                   ## m: dual tires 12 in centre to centre (MOP p. 82)
const PRESSURE := 827370.0                 ## Pa: 120 psi (MOP p. 83)
const TIRE_LOAD := 20016.5                 ## N: a quarter of the 18,000 lb (80 kN) standard axle
const IN := 0.0254
const PSI := 6894.757
const QUINTILES := [-1.2816, -0.5244, 0.0, 0.5244, 1.2816]
# MOP 2008 (NCHRP 1-40D) constants; local betas 1.
const KF1 := 0.007566
const KF2 := -3.9492
const KF3 := -1.281
const K1R := -3.35412
const KN := 0.4791                         ## exponent of N (MOP labels it k2r)
const KT := 1.5606                         ## exponent of T (MOP labels it k3r)
const KS_GRANULAR := 1.673
const KS_FINE := 1.35

var buildup: PavementBuildup
var climate: SiteClimate
var binder: BinderAgeing
var esals_per_year := 500.0
var wander := 0.254
var radius := 0.0                          ## m: tire contact radius
var h_ac := 0.0                            ## in: total asphalt thickness
var ac_h := PackedFloat64Array()           ## in: asphalt sublayer thicknesses
var ac_mid := PackedFloat64Array()         ## in: their middles
var base_h := PackedFloat64Array()         ## in: base sublayer thicknesses
var base_mid := PackedFloat64Array()
var sg_pts := PackedFloat64Array()         ## in: subgrade points: top, 6 in down, sublayer middles, 8 ft
var sg_h := 0.0                            ## in: subgrade sublayer thickness
var xs := PackedFloat64Array()             ## m: the strain points, 0 (wheel path centre) to HALF
var temps: Array = []                      ## per asphalt sublayer: 12 months x 5 quintiles, C
var samples: Array = []                    ## per sample year: 12 x 5 response dictionaries
var years: Array[Dictionary] = []          ## per year (index 0: as built): accumulated damage and ruts (full grid)
var _unbound_base := []
var _unbound_sg := []
var _state := { }


## Sets up the structure's points and works out the strains at the sample years (the slow part).
func _init(pavement: PavementBuildup, site: SiteClimate, ageing: BinderAgeing) -> void:
	buildup = pavement
	climate = site
	binder = ageing
	radius = sqrt(TIRE_LOAD / (PI * PRESSURE))
	h_ac = pavement.asphalt_thickness() / IN
	var z := 0.0
	for step: float in [0.5, 0.5, 1.0, 1.0, 1.0, 4.0, 1000.0]:
		if z >= h_ac - 1e-9:
			break
		var d := minf(step, h_ac - z)
		ac_h.append(d)
		ac_mid.append(z + d * 0.5)
		z += d
	var b := pavement.base()
	var hb := b.thickness / IN if b else 0.0
	if hb > 0.0:
		if hb <= 6.0:
			base_h.append(hb)
		else:
			base_h.append(2.0)
			var nb := maxi(1, int(floor((hb - 2.0) / 4.0)))
			for k in nb:
				base_h.append((hb - 2.0) / nb)
		var zb := h_ac
		for h in base_h:
			base_mid.append(zb + h * 0.5)
			zb += h
	var top_sg := h_ac + hb
	var n_sg := maxi(1, int((96.0 - top_sg) / 12.0))
	sg_h = (96.0 - top_sg) / n_sg
	sg_pts = PackedFloat64Array([top_sg + 1e-3, top_sg + 6.0])
	for k in n_sg:
		sg_pts.append(top_sg + sg_h * (k + 0.5))
	sg_pts.append(96.0)
	for i in int(round(FINE_TO / DX)) + 1:
		xs.append(i * DX)
	for x: float in FAR:
		xs.append(x)
	for zm in ac_mid:
		temps.append(_quintiles(zm * IN * 1000.0))
	var base_mr := b.resilient_modulus if b else pavement.subgrade_mr()
	_unbound_base = unbound_constants(water_content(base_mr / PSI, pavement.water_table / 0.3048))
	_unbound_sg = unbound_constants(water_content(pavement.subgrade_mr() / PSI, pavement.water_table / 0.3048))
	_solve_samples()


## The water content (%) of an unbound layer from its resilient modulus (psi) and the water table depth (ft),
## NCHRP 1-37A eq. 3.3.10e.
static func water_content(mr_psi: float, gwt_ft: float) -> float:
	return 51.712 * pow(pow(mr_psi / 2555.0, 1.0 / 0.64), -0.3586 * pow(gwt_ft, 0.1192))


## [beta, rho, eps0/epsr] of NCHRP 1-37A eqs. 3.3.10a-d (a1 0.15, a9 20, b1 = b9 = 0).
static func unbound_constants(wc: float) -> Array:
	var beta := pow(10.0, -0.61119 - 0.017638 * wc)
	var c0 := log(0.15 / 20.0)
	var rho := 1e9 * pow(c0 / (1.0 - pow(1e9, beta)), 1.0 / beta)
	var ratio := (exp(pow(rho, beta)) * 0.15 + exp(pow(rho / 1e9, beta)) * 20.0) * 0.5
	return [beta, rho, ratio]


## MOP eq. 5-6: alligator cracking, percent of lane area, from the damage DI (a fraction) and the asphalt (in).
static func cracked_percent(di: float, h_in: float) -> float:
	var c2 := -2.40874 - 39.748 * pow(1.0 + h_in, -2.856)
	var c1 := -2.0 * c2
	return 6000.0 / (1.0 + exp(c1 + c2 * log(maxf(di, 1e-12) * 100.0) / log(10.0))) / 60.0


## MOP eq. 5-4d: the bottom-up thickness correction CH (h in in).
static func thickness_factor(h_in: float) -> float:
	return 1.0 / (0.000398 + 0.003602 / (1.0 + exp(11.02 - 3.49 * h_in)))


## 12 x 5 pavement temperatures (C) at `depth_mm`: each month's 24 hourly values on its normal high and low
## (PavementTemperature, T2), as five quintiles of a normal distribution with their mean and standard deviation.
func _quintiles(depth_mm: float) -> Array:
	var out := []
	for m in 12:
		var hi := PavementTemperature.high(SiteClimate.f_to_c(climate.air_high_f[m]), climate.latitude, depth_mm)
		var lo := PavementTemperature.low(SiteClimate.f_to_c(climate.air_low_f[m]), climate.latitude, depth_mm)
		var hrs := PackedFloat64Array()
		var mean := 0.0
		for h in 24:
			var t := lo + (hi - lo) * PavementTemperature.day_shape(h)
			hrs.append(t)
			mean += t / 24.0
		var sd := 0.0
		for t in hrs:
			sd += (t - mean) * (t - mean) / 24.0
		sd = sqrt(sd)
		var row := PackedFloat64Array()
		for zq: float in QUINTILES:
			row.append(mean + zq * sd)
		out.append(row)
	return out


## The strains of every month and quintile of every sample year, spread over the worker threads.
func _solve_samples() -> void:
	var radii := PackedFloat64Array()
	for x in xs:
		radii.append(absf(x + TIRE_GAP * 0.5))
		radii.append(absf(x - TIRE_GAP * 0.5))
	var depths := PackedFloat64Array([0.0, 0.2 * radius, h_ac * IN - 1e-6])
	for zm in ac_mid:
		depths.append(maxf(zm * IN, 0.2 * radius))   # shallower ones are interpolated (_responses): no deeper lam grid
	for zm in base_mid:
		depths.append(zm * IN)
	for zs in sg_pts:
		depths.append(zs * IN)
	var le := LayeredElastic.new(radii, depths)
	var jobs := SAMPLE_YEARS.size() * 60
	var results := []
	results.resize(jobs)
	var mutex := Mutex.new()
	var task := func(j: int) -> void:
		var r := _responses(le, SAMPLE_YEARS[j / 60], (j % 60) / 5, j % 5)
		mutex.lock()
		results[j] = r
		mutex.unlock()
	var id := WorkerThreadPool.add_group_task(task, jobs, -1, true)   # high priority: low uses ~30 % of the cores
	WorkerThreadPool.wait_for_group_task_completion(id)
	samples.clear()
	for s in SAMPLE_YEARS.size():
		samples.append(results.slice(s * 60, (s + 1) * 60))


## The structure and its strains for one year, month and quintile, on the half grid.
func _responses(le: LayeredElastic, year: int, month: int, q: int) -> Dictionary:
	var thick := PackedFloat64Array()
	var mods := PackedFloat64Array()
	var nus := PackedFloat64Array()
	var nu_ac := buildup.surface().poisson
	for k in ac_h.size():
		var dlg := binder.log_g(ac_mid[k] * IN, year) - binder.log_g0
		thick.append(ac_h[k] * IN)
		mods.append(MixModulus.modulus(temps[k][month][q], MixModulus.ageing_shift(dlg)))
		nus.append(nu_ac)
	var b := buildup.base()
	if b:
		thick.append(b.thickness)
		mods.append(b.resilient_modulus)
		nus.append(b.poisson)
	mods.append(buildup.subgrade_mr())
	nus.append(buildup.subgrade_poisson)
	var st := le.strains(thick, mods, nus, PRESSURE, radius)
	var nx := xs.size()
	var sum := func(arr: PackedFloat64Array, off: int) -> PackedFloat64Array:
		var o := PackedFloat64Array()
		o.resize(nx)
		for i in nx:
			o[i] = arr[off + 2 * i] + arr[off + 2 * i + 1]
		return o
	var nr := 2 * nx
	var vert := func(d: int) -> PackedFloat64Array:
		var e: PackedFloat64Array = sum.call(st[d], 0)
		for i in nx:
			e[i] = maxf(-e[i], 0.0)
		return e
	var out := { }
	var exx: PackedFloat64Array = sum.call(st[2], nr)
	var eyy: PackedFloat64Array = sum.call(st[2], 2 * nr)
	var et := PackedFloat64Array()
	for i in nx:
		et.append(maxf(maxf(exx[i], eyy[i]), 0.0))
	out.et = et
	out.ebot = mods[ac_h.size() - 1]
	var surf: PackedFloat64Array = sum.call(st[0], 0)
	var at02: PackedFloat64Array = sum.call(st[1], 0)
	var a02 := 0.2 * radius / IN
	var er: Array[PackedFloat64Array] = []
	for k in ac_mid.size():
		var e := PackedFloat64Array()
		if ac_mid[k] < a02:
			for i in nx:
				e.append(maxf(-(surf[i] + (at02[i] - surf[i]) * ac_mid[k] / a02), 0.0))
		else:
			e = vert.call(3 + k)
		er.append(e)
	out.er = er
	var eb: Array[PackedFloat64Array] = []
	for k in base_mid.size():
		eb.append(vert.call(3 + ac_mid.size() + k))
	out.eb = eb
	var esg: Array[PackedFloat64Array] = []
	for k in sg_pts.size():
		esg.append(vert.call(3 + ac_mid.size() + base_mid.size() + k))
	out.esg = esg
	return out


## The responses of a year between the sample years (straight line; the bottom modulus geometric).
func _year_responses(year: int) -> Array:
	var ys: Array = SAMPLE_YEARS
	if year <= ys[0]:
		return samples[0]
	if year >= ys[-1]:
		return samples[-1]
	var hi := 1
	while ys[hi] < year:
		hi += 1
	var lo := hi - 1
	if ys[hi] == year:
		return samples[hi]
	var f: float = float(year - ys[lo]) / float(ys[hi] - ys[lo])
	var out := []
	for j in 60:
		var a: Dictionary = samples[lo][j]
		var b: Dictionary = samples[hi][j]
		var mix := func(u: PackedFloat64Array, v: PackedFloat64Array) -> PackedFloat64Array:
			var o := PackedFloat64Array()
			for i in u.size():
				o.append(u[i] * (1.0 - f) + v[i] * f)
			return o
		var r := { et = mix.call(a.et, b.et), ebot = pow(a.ebot, 1.0 - f) * pow(b.ebot, f) }
		for key in ["er", "eb", "esg"]:
			var arr: Array[PackedFloat64Array] = []
			for k in a[key].size():
				arr.append(mix.call(a[key][k], b[key][k]))
			r[key] = arr
		out.append(r)
	return out


## Damage and ruts year by year up to `last` (whole years), for the traffic set now. Cheap: the strains are kept.
func accumulate(last: int) -> void:
	var nx := xs.size()
	if years.is_empty() or _state.get("esals", -1.0) != esals_per_year or _state.get("wander", -1.0) != wander:
		years.clear()
		var zeros := PackedFloat64Array()
		zeros.resize(2 * int(round(HALF / DX)) + 1)
		zeros.fill(0.0)
		years.append({ g = zeros, ac = zeros, base = zeros, sg = zeros, damage = 0.0, cracked = 0.0 })
		var ep_ac: Array[PackedFloat64Array] = []
		for k in ac_mid.size():
			ep_ac.append(_zeros(nx))
		var ep_b: Array[PackedFloat64Array] = []
		for k in base_mid.size():
			ep_b.append(_zeros(nx))
		var ep_sg: Array[PackedFloat64Array] = []
		for k in sg_pts.size():
			ep_sg.append(_zeros(nx))
		_state = { esals = esals_per_year, wander = wander, g = _zeros(nx), ep_ac = ep_ac, ep_b = ep_b, ep_sg = ep_sg }
	var s := buildup.surface()
	var c := pow(10.0, 4.84 * (s.effective_binder / (s.air_voids + s.effective_binder) - 0.69))
	var ch := thickness_factor(h_ac)
	var n_sub := esals_per_year / 60.0
	var ks_sg := KS_FINE if buildup.subgrade_fine_grained else KS_GRANULAR
	var g: PackedFloat64Array = _state.g
	var ep_ac: Array[PackedFloat64Array] = _state.ep_ac
	var ep_b: Array[PackedFloat64Array] = _state.ep_b
	var ep_sg: Array[PackedFloat64Array] = _state.ep_sg
	while years.size() <= last:
		var yr := years.size()
		var resp := _year_responses(yr)
		for m in 12:
			for q in 5:
				var r: Dictionary = resp[m * 5 + q]
				var e_psi: float = r.ebot / PSI
				for i in nx:
					var et := maxf(r.et[i], 1e-9)
					g[i] += n_sub / (KF1 * c * ch * pow(et, KF2) * pow(e_psi, KF3))
				for k in ac_mid.size():
					var tf: float = temps[k][m][q] * 1.8 + 32.0
					if tf <= 0.0:
						continue   # T^1.56 is undefined at or below 0 F (Model 3 gap); such hours add almost nothing
					var d := ac_mid[k]
					var c1 := -0.1039 * h_ac * h_ac + 2.4868 * h_ac - 17.342
					var c2 := 0.0172 * h_ac * h_ac - 1.7331 * h_ac + 27.428
					var kz := (c1 + c2 * d) * pow(0.328196, d)
					var a_coef := kz * pow(10.0, K1R) * pow(tf, KT)
					var ep := ep_ac[k]
					for i in nx:
						var aa := a_coef * maxf(r.er[k][i], 1e-12)
						var neq := pow(ep[i] / aa, 1.0 / KN)
						ep[i] = aa * pow(neq + n_sub, KN)
					ep_ac[k] = ep
				_unbound(ep_b, r.eb, _unbound_base, KS_GRANULAR, n_sub)
				_unbound(ep_sg, r.esg, _unbound_sg, ks_sg, n_sub)
		# Rut depths (in) at each lateral point, without wander.
		var ac := _zeros(nx)
		for k in ac_mid.size():
			for i in nx:
				ac[i] += ep_ac[k][i] * ac_h[k]
		var bs := _zeros(nx)
		for k in base_mid.size():
			for i in nx:
				bs[i] += ep_b[k][i] * base_h[k]
		var sg := _zeros(nx)
		var nsg := sg_pts.size()
		for i in nx:
			for k in range(2, nsg - 1):
				sg[i] += ep_sg[k][i] * sg_h
			var kk := log(maxf(ep_sg[nsg - 2][i], 1e-15) / maxf(ep_sg[nsg - 1][i], 1e-15)) / (sg_pts[nsg - 1] - sg_pts[nsg - 2])
			sg[i] += ep_sg[nsg - 1][i] / maxf(kk, 1e-3)
		_state.g = g
		var gw := _wandered(_to_grid(g))
		var peak := 0.0
		for v in gw:
			peak = maxf(peak, v)
		years.append({ g = gw, ac = _wandered(_to_grid(ac), IN), base = _wandered(_to_grid(bs), IN),
			sg = _wandered(_to_grid(sg), IN), damage = peak,
			cracked = cracked_percent(peak, h_ac) })


func _unbound(arr: Array[PackedFloat64Array], ev: Array[PackedFloat64Array], ub: Array, ks: float, n_sub: float) -> void:
	var beta: float = ub[0]
	var rho: float = ub[1]
	var ratio: float = ub[2]
	for k in arr.size():
		var ep := arr[k]
		for i in ep.size():
			var aa := ks * maxf(ev[k][i], 1e-12) * ratio
			var neq := 0.0
			if ep[i] > 0.0:
				neq = rho / pow(-log(clampf(ep[i] / aa, 1e-300, 1.0 - 1e-12)), 1.0 / beta)
			ep[i] = aa * exp(-pow(rho / (neq + n_sub), beta))
		arr[k] = ep


## Values at the strain points onto the even half grid 0, DX, ... HALF (straight line between points).
func _to_grid(v: PackedFloat64Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	var j := 0
	for i in int(round(HALF / DX)) + 1:
		var x := i * DX
		while j < xs.size() - 2 and xs[j + 1] < x - 1e-9:
			j += 1
		o.append(lerpf(v[j], v[j + 1], clampf((x - xs[j]) / (xs[j + 1] - xs[j]), 0.0, 1.0)))
	return o


static func _zeros(n: int) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	o.resize(n)
	o.fill(0.0)
	return o


## The half profile mirrored onto the full grid (-HALF to HALF) and averaged over the wander (normal, sd `wander`,
## cut at 4 sd, zero beyond the grid, as the Python check), times `scale`.
func _wandered(half: PackedFloat64Array, scale := 1.0) -> PackedFloat64Array:
	var nx := half.size()
	var full := PackedFloat64Array()
	for i in range(nx - 1, 0, -1):
		full.append(half[i])
	full.append_array(half)
	var kn := int(4.0 * wander / DX)
	var w := PackedFloat64Array()
	var tot := 0.0
	for k in range(-kn, kn + 1):
		var v := exp(-0.5 * pow(k * DX / wander, 2.0))
		w.append(v)
		tot += v
	var out := PackedFloat64Array()
	out.resize(full.size())
	for i in full.size():
		var s := 0.0
		for k in range(-kn, kn + 1):
			var j := i - k
			if j >= 0 and j < full.size():
				s += full[j] * w[k + kn]
		out[i] = s / tot * scale
	return out


## The state at `year` (straight line between year ends): damage (peak, with wander), cracked (percent of lane),
## and the rut profiles in m across the wheel path (ac, base, sg; full grid, -HALF to HALF).
func at(year: float) -> Dictionary:
	var y := maxf(year, 0.0)
	accumulate(int(ceil(y)))
	var i := mini(int(y), years.size() - 2)
	var f := y - i
	var a: Dictionary = years[i]
	var b: Dictionary = years[i + 1]
	var out := { damage = lerpf(a.damage, b.damage, f), cracked = lerpf(a.cracked, b.cracked, f) }
	for key in ["ac", "base", "sg"]:
		var o := PackedFloat64Array()
		for j in a[key].size():
			o.append(lerpf(a[key][j], b[key][j], f))
		out[key] = o
	return out


## m: the rut of each layer at a lateral offset `dx` (m) from the wheel path's centre, at `year`:
## { ac, base, sg }; the surface drops by their sum, the top of the base by base + sg, the top of the subgrade by sg.
func rut_at(state: Dictionary, dx: float) -> Dictionary:
	var u := (dx + HALF) / DX
	if u <= 0.0 or u >= 2.0 * HALF / DX:
		return { ac = 0.0, base = 0.0, sg = 0.0 }
	var i := int(u)
	var f := u - i
	var out := { }
	for key in ["ac", "base", "sg"]:
		var arr: PackedFloat64Array = state[key]
		out[key] = lerpf(arr[i], arr[i + 1], f)
	return out
