class_name LayeredElastic
extends RefCounted
## Multilayer linear elastic analysis (T4): the strains under uniform circular loads on bonded, isotropic, linear
## elastic layers over a half-space, as the MEPDG's JULEA computes them (NCHRP 1-37A Part 3 ch. 3; MDSHA vol. 2
## p. 25). docs/ASPHALT_SCIENCE.md, Model 3.
##
## Source: Pan, Alkasawneh & Chen 2007, FHWA/OH-2007/12, ch. 7. In each layer the Hankel-transformed state
## y = [U_L, lam U_M, T_L / lam, T_M] (eq. 7.14a) obeys dy/dz = lam M y (from eqs. 7.12-7.13, derived), with
##   M = [[0, c12/c11, 1/c11, 0], [-1, 0, 0, 1/c44], [0, 0, 0, 1], [0, c11 - c12^2/c11, -c12/c11, 0]]
## and c11, c12, c44 from E and nu (eq. 7.3). Pan prints no propagator; derived here: M has eigenvalues +1 and -1,
## each twice, so exp(t M) = e^t (I + t (M - I)) P+ + e^-t (I + t (M + I)) P-, with the projectors
## P+ = (M + I)^2 (2I - M) / 4 and P- = (M - I)^2 (2I + M) / 4. The solution is carried from the half-space up,
## a 4x2 basis per interface orthonormalised each layer with the growing exponential factored out (Pan's overflow
## fix); the surface load fixes the last two numbers: T_L(lam, 0) = -q a J1(lam a) / lam (eq. 7.18 with our
## transform weighting), T_M = 0. Strains back from the transform (eqs. 7.22-7.23, derived for strain):
##   eps_zz = int lam (c12 y2 + y3) / c11 J0(lam r) lam dlam,   eps_tt = -int y2 J1(lam r)/r lam dlam,
##   eps_rr = -int y2 (lam J0(lam r) - J1(lam r)/r) lam dlam.
## Integration: 8-point Gauss-Legendre on segments of SEGMENT per metre, a point at depth z stopping at CUT / z (its
## integrand decays as e^(-lam z)). The surface (z = 0), which 1-37A's shallow-sublayer rule needs: the closed form
## for a half-space of the top layer's E and nu (derived from Boussinesq, Pan Table 1.1) plus the integral of the
## difference, which decays fast. Checked in docs/asphalt_checks/loads_fast.py against the reference solver (0.06 %),
## and that solver against Boussinesq (0.01 %) and Pan's three-layer Everstress example.
## Bessel J0, J1: Abramowitz & Stegun (1964) 9.4.1-9.4.6 (error under 1e-7).

const SEGMENT := 6.0          ## 1/m: width of a Gauss-Legendre segment in lam
const CUT := 40.0             ## a point at depth z integrates lam up to CUT / z
const GL_X := [-0.9602898564975362, -0.7966664774136267, -0.525532409916329, -0.18343464249564978,
	0.18343464249564978, 0.525532409916329, 0.7966664774136267, 0.9602898564975362]
const GL_W := [0.10122853629037706, 0.22238103445337443, 0.3137066458778869, 0.36268378337836166,
	0.36268378337836166, 0.3137066458778869, 0.22238103445337443, 0.10122853629037706]

var radii := PackedFloat64Array()     ## m: the horizontal distances strains are wanted at
var depths := PackedFloat64Array()    ## m: depths (0 allowed: the surface)
var lam := PackedFloat64Array()       ## 1/m
var wt := PackedFloat64Array()        ## Gauss-Legendre weight times lam
var _j0 := PackedFloat64Array()       ## J0(lam r), lam-major
var _j1r := PackedFloat64Array()      ## J1(lam r) / r (lam / 2 at r = 0)
var _cut := PackedInt32Array()        ## per depth: how many lam to use


## Bessel tables for these radii and depths (reused for every structure solved).
func _init(at_radii: PackedFloat64Array, at_depths: PackedFloat64Array) -> void:
	radii = at_radii
	depths = at_depths
	var zmin := INF
	for z in depths:
		if z > 0.0:
			zmin = minf(zmin, z)
	var lmax := CUT / zmin
	var nseg := int(ceil(lmax / SEGMENT))
	for s in nseg:
		var a := s * SEGMENT
		for k in 8:
			var l: float = a + SEGMENT * 0.5 * (1.0 + GL_X[k])
			lam.append(l)
			wt.append(SEGMENT * 0.5 * GL_W[k] * l)
	var nr := radii.size()
	_j0.resize(lam.size() * nr)
	_j1r.resize(lam.size() * nr)
	for i in lam.size():
		for j in nr:
			var x := lam[i] * radii[j]
			_j0[i * nr + j] = bessel_j0(x)
			_j1r[i * nr + j] = lam[i] * bessel_j1_over_x(x)
	for z in depths:
		var c := lam.size()
		if z > 0.0:
			c = 0
			while c < lam.size() and lam[c] <= CUT / z:
				c += 1
		_cut.append(c)


## Strains at every depth and radius under one circular load of pressure `q` (Pa) and radius `a` (m), on layers of
## `thickness` (m, one fewer than the moduli: the last is the half-space), `modulus` (Pa) and `poisson`.
## Returns per depth a PackedFloat64Array of 3 x radii: eps_zz, then eps_rr, then eps_tt (compression negative).
func strains(thickness: PackedFloat64Array, modulus: PackedFloat64Array, poisson: PackedFloat64Array, q: float,
		a: float) -> Array[PackedFloat64Array]:
	var n := modulus.size()
	var nr := radii.size()
	var nd := depths.size()
	var layers: Array[Dictionary] = []
	for k in n:
		layers.append(_layer(modulus[k] / 1e6, poisson[k]))
	var top_hs := layers[0]                      # the top layer as a half-space, for the surface
	var z_top := PackedFloat64Array([0.0])
	for h in thickness:
		z_top.append(z_top[-1] + h)
	var where := PackedInt32Array()              # layer of each depth (an interface counts as the layer above)
	for z in depths:
		var k := 0
		while k < n - 1 and z > z_top[k + 1]:
			k += 1
		where.append(k)
	var acc := PackedFloat64Array()      # all depths, flat: 3 x radii per depth (one array: no copy on write)
	acc.resize(nd * 3 * nr)
	acc.fill(0.0)
	var qm := q / 1e6
	# Per layer, hoisted out of the lam loop.
	var PP: Array[PackedFloat64Array] = []
	var PM: Array[PackedFloat64Array] = []
	var AP: Array[PackedFloat64Array] = []
	var AM: Array[PackedFloat64Array] = []
	var MI: Array[PackedFloat64Array] = []
	var C11 := PackedFloat64Array()
	var C12 := PackedFloat64Array()
	for k in n:
		PP.append(layers[k].pp)
		PM.append(layers[k].pm)
		AP.append(layers[k].ap)
		AM.append(layers[k].am)
		MI.append(layers[k].mi)
		C11.append(layers[k].c11)
		C12.append(layers[k].c12)
	var hb: PackedFloat64Array = top_hs.bm
	var hdet := hb[4] * hb[7] - hb[5] * hb[6]
	# Per lam: bases T (4x2 at the top of each layer, 8 floats per layer), R (r11, r12, r22), coefficients D.
	var T := PackedFloat64Array()
	T.resize(8 * n)
	var R := PackedFloat64Array()
	R.resize(3 * n)
	var D := PackedFloat64Array()
	D.resize(2 * n)
	var bmn: PackedFloat64Array = layers[n - 1].bm
	var g := PackedFloat64Array()
	g.resize(16)
	var y := PackedFloat64Array([0, 0, 0, 0])
	var v := PackedFloat64Array([0, 0, 0, 0])
	for i in lam.size():
		var l := lam[i]
		for m in 8:
			T[8 * (n - 1) + m] = bmn[m]
		for k in range(n - 2, -1, -1):
			var pp := PP[k]
			var pm := PM[k]
			var ap := AP[k]
			var am := AM[k]
			var t := l * thickness[k]
			var e2 := exp(-2.0 * t)
			# G = e^-2t (P+ - t (M - I) P+) + (P- - t (M + I) P-): going up the layer, times e^-t
			for m in 16:
				g[m] = e2 * (pp[m] - t * ap[m]) + (pm[m] - t * am[m])
			# U = G T[k+1], then Gram-Schmidt into T[k], R[k]
			var b0 := 8 * (k + 1)
			var u0 := 0.0; var u1 := 0.0; var u2 := 0.0; var u3 := 0.0
			var w0 := 0.0; var w1 := 0.0; var w2 := 0.0; var w3 := 0.0
			for r in 4:
				var ga := g[r * 4]; var gb := g[r * 4 + 1]; var gc := g[r * 4 + 2]; var gd := g[r * 4 + 3]
				var c0 := ga * T[b0] + gb * T[b0 + 2] + gc * T[b0 + 4] + gd * T[b0 + 6]
				var c1 := ga * T[b0 + 1] + gb * T[b0 + 3] + gc * T[b0 + 5] + gd * T[b0 + 7]
				match r:
					0: u0 = c0; w0 = c1
					1: u1 = c0; w1 = c1
					2: u2 = c0; w2 = c1
					3: u3 = c0; w3 = c1
			var r11 := sqrt(u0 * u0 + u1 * u1 + u2 * u2 + u3 * u3)
			u0 /= r11; u1 /= r11; u2 /= r11; u3 /= r11
			var r12 := u0 * w0 + u1 * w1 + u2 * w2 + u3 * w3
			w0 -= r12 * u0; w1 -= r12 * u1; w2 -= r12 * u2; w3 -= r12 * u3
			var r22 := sqrt(w0 * w0 + w1 * w1 + w2 * w2 + w3 * w3)
			var o := 8 * k
			T[o] = u0; T[o + 1] = w0 / r22
			T[o + 2] = u1; T[o + 3] = w1 / r22
			T[o + 4] = u2; T[o + 5] = w2 / r22
			T[o + 6] = u3; T[o + 7] = w3 / r22
			R[3 * k] = r11; R[3 * k + 1] = r12; R[3 * k + 2] = r22
		# Surface: rows 3 and 4 of T[0] d0 = (-q a J1(lam a) / lam^2, 0).
		var rhs := -qm * a * (l * a * bessel_j1_over_x(l * a)) / (l * l)
		var det := T[4] * T[7] - T[5] * T[6]
		D[0] = rhs * T[7] / det
		D[1] = -rhs * T[6] / det
		for k in n - 1:
			var f := exp(-l * thickness[k])
			var c2 := D[2 * k + 1] / R[3 * k + 2]
			D[2 * k + 2] = f * (D[2 * k] - R[3 * k + 1] * c2) / R[3 * k]
			D[2 * k + 3] = f * c2
		var w := wt[i]
		for di in nd:
			if i >= _cut[di]:
				continue
			var z := depths[di]
			var k := where[di]
			if z <= 0.0:
				# layered minus the top layer as a half-space, both at the surface
				var h0 := rhs * hb[7] / hdet
				var h1 := -rhs * hb[6] / hdet
				for m in 4:
					y[m] = T[2 * m] * D[0] + T[2 * m + 1] * D[1] - (hb[m * 2] * h0 + hb[m * 2 + 1] * h1)
			elif k < n - 1:
				var ls := l * (z_top[k + 1] - z)            # up from the bottom of layer k
				var e1 := exp(-ls)
				var eg := exp(ls)
				var b1 := 8 * (k + 1)
				var d0 := D[2 * k + 2]
				var d1 := D[2 * k + 3]
				for m in 4:
					v[m] = T[b1 + 2 * m] * d0 + T[b1 + 2 * m + 1] * d1
				var pp := PP[k]
				var pm := PM[k]
				var ap := AP[k]
				var am := AM[k]
				for m in 4:
					var s := 0.0
					for c in 4:
						var mi := m * 4 + c
						s += (e1 * (pp[mi] - ls * ap[mi]) + eg * (pm[mi] - ls * am[mi])) * v[c]
					y[m] = s
			else:
				var ls := l * (z - z_top[k])
				var e1 := exp(-ls)
				var b1 := 8 * k
				for m in 4:
					v[m] = T[b1 + 2 * m] * D[2 * k] + T[b1 + 2 * m + 1] * D[2 * k + 1]
				var mi := MI[k]
				for m in 4:
					var s := v[m]
					for c in 4:
						s += ls * mi[m * 4 + c] * v[c]
					y[m] = e1 * s
			var fz := w * l * (C12[k] * y[1] + y[2]) / C11[k]
			var fy := w * y[1]
			var base := i * nr
			var o0 := di * 3 * nr
			for j in nr:
				var jj := _j0[base + j]
				var j1r := _j1r[base + j]
				acc[o0 + j] += fz * jj
				acc[o0 + nr + j] -= fy * (l * jj - j1r)
				acc[o0 + 2 * nr + j] -= fy * j1r
	# The surface: add the half-space closed form (top layer).
	for di in nd:
		if depths[di] > 0.0:
			continue
		var o0 := di * 3 * nr
		var e: float = modulus[0]
		var nu: float = poisson[0]
		var kk := q * (1.0 + nu) * (1.0 - 2.0 * nu) / e
		for j in nr:
			var r := radii[j]
			if r < a:
				acc[o0 + j] += -kk
				acc[o0 + nr + j] += -kk * 0.5
				acc[o0 + 2 * nr + j] += -kk * 0.5
			else:
				var o := kk * a * a / (2.0 * r * r)
				acc[o0 + nr + j] += o
				acc[o0 + 2 * nr + j] -= o
	var out: Array[PackedFloat64Array] = []
	for di in nd:
		out.append(acc.slice(di * 3 * nr, (di + 1) * 3 * nr))
	return out


## Per layer, in MPa: c11, c12, M, the projectors and the bounded basis.
static func _layer(e: float, nu: float) -> Dictionary:
	var c11 := e * (1.0 - nu) / ((1.0 + nu) * (1.0 - 2.0 * nu))
	var c12 := e * nu / ((1.0 + nu) * (1.0 - 2.0 * nu))
	var c44 := e / (2.0 * (1.0 + nu))
	var m := PackedFloat64Array([0, c12 / c11, 1.0 / c11, 0, -1, 0, 0, 1.0 / c44, 0, 0, 0, 1,
		0, c11 - c12 * c12 / c11, -c12 / c11, 0])
	var eye := PackedFloat64Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])
	var mp := _add(m, eye, 1.0)       # M + I
	var mm := _add(m, eye, -1.0)      # M - I
	var pp := _scale(_mul44(_mul44(mp, mp), _add(_scale(eye, 2.0), m, -1.0)), 0.25)
	var pm := _scale(_mul44(_mul44(mm, mm), _add(_scale(eye, 2.0), m, 1.0)), 0.25)
	var ap := _mul44(mm, pp)
	var am := _mul44(mp, pm)
	# Bounded basis: two independent columns of P-, orthonormalised (pivoted Gram-Schmidt).
	var best := 0
	var bn := -1.0
	for c in 4:
		var s := 0.0
		for r in 4:
			s += pm[r * 4 + c] * pm[r * 4 + c]
		if s > bn:
			bn = s
			best = c
	var q1 := PackedFloat64Array([0, 0, 0, 0])
	for r in 4:
		q1[r] = pm[r * 4 + best] / sqrt(bn)
	var q2 := PackedFloat64Array([0, 0, 0, 0])
	var b2n := -1.0
	for c in 4:
		var dot := 0.0
		for r in 4:
			dot += q1[r] * pm[r * 4 + c]
		var v := PackedFloat64Array([0, 0, 0, 0])
		var s := 0.0
		for r in 4:
			v[r] = pm[r * 4 + c] - dot * q1[r]
			s += v[r] * v[r]
		if s > b2n:
			b2n = s
			for r in 4:
				q2[r] = v[r]
	var bm := PackedFloat64Array()
	for r in 4:
		bm.append(q1[r])
		bm.append(q2[r] / sqrt(b2n))
	return { c11 = c11, c12 = c12, pp = pp, pm = pm, ap = ap, am = am, mi = mp, bm = bm }


static func _mul44(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	o.resize(16)
	for r in 4:
		for c in 4:
			var s := 0.0
			for k in 4:
				s += a[r * 4 + k] * b[k * 4 + c]
			o[r * 4 + c] = s
	return o


static func _add(a: PackedFloat64Array, b: PackedFloat64Array, f: float) -> PackedFloat64Array:
	var o := a.duplicate()
	for i in o.size():
		o[i] += f * b[i]
	return o


static func _scale(a: PackedFloat64Array, f: float) -> PackedFloat64Array:
	var o := a.duplicate()
	for i in o.size():
		o[i] *= f
	return o


## 4x4 times 4x2.
static func _mul42(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	o.resize(8)
	for r in 4:
		var a0 := a[r * 4]
		var a1 := a[r * 4 + 1]
		var a2 := a[r * 4 + 2]
		var a3 := a[r * 4 + 3]
		o[r * 2] = a0 * b[0] + a1 * b[2] + a2 * b[4] + a3 * b[6]
		o[r * 2 + 1] = a0 * b[1] + a1 * b[3] + a2 * b[5] + a3 * b[7]
	return o


## 4x2 times 2-vector.
static func _mulv(b: PackedFloat64Array, d: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([b[0] * d[0] + b[1] * d[1], b[2] * d[0] + b[3] * d[1],
		b[4] * d[0] + b[5] * d[1], b[6] * d[0] + b[7] * d[1]])


## QR of a 4x2 by Gram-Schmidt: [Q (4x2), (r11, r12, r22)].
static func _gram(u: PackedFloat64Array) -> Array:
	var r11 := sqrt(u[0] * u[0] + u[2] * u[2] + u[4] * u[4] + u[6] * u[6])
	var q := PackedFloat64Array()
	q.resize(8)
	for r in 4:
		q[r * 2] = u[r * 2] / r11
	var r12 := q[0] * u[1] + q[2] * u[3] + q[4] * u[5] + q[6] * u[7]
	var v := PackedFloat64Array([u[1] - r12 * q[0], u[3] - r12 * q[2], u[5] - r12 * q[4], u[7] - r12 * q[6]])
	var r22 := sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
	for r in 4:
		q[r * 2 + 1] = v[r] / r22
	return [q, PackedFloat64Array([r11, r12, r22])]


## Bessel J0 (Abramowitz & Stegun 9.4.1, 9.4.3).
static func bessel_j0(x: float) -> float:
	x = absf(x)
	if x <= 3.0:
		var y := (x / 3.0) * (x / 3.0)
		return 1.0 + y * (-2.2499997 + y * (1.2656208 + y * (-0.3163866 + y * (0.0444479 + y * (-0.0039444 + y * 0.00021)))))
	var u := 3.0 / x
	var f := 0.79788456 + u * (-0.00000077 + u * (-0.0055274 + u * (-0.00009512 + u * (0.00137237 + u * (-0.00072805 + u * 0.00014476)))))
	var th := x - 0.78539816 + u * (-0.04166397 + u * (-0.00003954 + u * (0.00262573 + u * (-0.00054125 + u * (-0.00029333 + u * 0.00013558)))))
	return f * cos(th) / sqrt(x)


## Bessel J1(x) / x (Abramowitz & Stegun 9.4.4, 9.4.6); 1/2 at x = 0.
static func bessel_j1_over_x(x: float) -> float:
	x = absf(x)
	if x <= 3.0:
		var y := (x / 3.0) * (x / 3.0)
		return 0.5 + y * (-0.56249985 + y * (0.21093573 + y * (-0.03954289 + y * (0.00443319 + y * (-0.00031761 + y * 0.00001109)))))
	var u := 3.0 / x
	var f := 0.79788456 + u * (0.00000156 + u * (0.01659667 + u * (0.00017105 + u * (-0.00249511 + u * (0.00113653 - u * 0.00020033)))))
	var th := x - 2.35619449 + u * (0.12499612 + u * (0.0000565 + u * (-0.00637879 + u * (0.00074348 + u * (0.00079824 - u * 0.00029166)))))
	return f * cos(th) / sqrt(x) / x
