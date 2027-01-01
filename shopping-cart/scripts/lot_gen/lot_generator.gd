@tool
class_name LotGenerator
extends Node3D
## Lays out a surface parking lot from a few parameters (scenes/lot_gen/lot_generator.tscn): rows of stalls at
## 90, 60, 45 or 30 degrees, the drive aisles between them, curbed islands at the row ends, wheel stops, stall
## striping, a perimeter curb with an entrance, and cart corrals in some stalls. Sizes come from "Complete Parking
## Lot Design" (References/Levels/c620content.pdf): 8.5 x 18 ft stalls, Table 1 for the angles and aisle widths,
## 4 in stripes, wheel stops set back for a 2 ft overhang.
##
## The lot runs +X from this node's origin, which is the middle of the entrance on the lot's -X edge; it is
## size.y deep, centred on Z. Rows run along X. Across Z it goes: a single row against the edge, then
## aisle / double row / aisle ... and a single row against the far edge. Round the row ends is an end drive.
##
## With `section_scene` set, the lot is paved with 10 x 10 m AsphaltSections aged to `asphalt_year`, and the stall
## lines are painted by the asphalt sim (AsphaltSim.paint_lines) so they wear and crack with the road; size must
## then be a multiple of 10 m. Otherwise the asphalt is `surface` and the stripes are `stripe_scene` meshes.
##
## Everything is built from the piece scenes below and put under the group nodes. If they are all empty when the
## scene loads, the lot is generated then. In the editor, Generate builds it into the scene (saved, hand-editable);
## Clear empties it again so it is generated on load.

const FT := 0.3048
const STRIPE_WIDTH := 4.0 * 0.0254          ## 4 in stall stripes
const OVERHANG := 2.0 * FT                  ## a car's nose goes this far past its wheel stop
const ISLAND_RADIUS := 0.45                 ## island corner radius (fill stays under the curb top, see _island)
const ISLAND_FILL_INSET := 0.14             ## fill edge inside the curb line, under the 6" curb top
const ISLAND_FILL_TOP := 0.13               ## m, just under the curb top
const PERIMETER_RADIUS := 1.5
## Table 1: one-way aisle width (ft) by stall angle. Two-way aisles are 24 ft at every angle.
const ONE_WAY_AISLE_FT := {90: 22.0, 60: 16.0, 45: 14.0, 30: 12.0}
const TWO_WAY_AISLE_FT := 24.0

@export_tool_button("Generate", "Reload") var generate_button := _generate_in_editor
@export_tool_button("Clear", "Clear") var clear_button := clear

@export var seed := 1                       ## picks the corral stalls
@export var size := Vector2(70.0, 60.0)     ## m: X along the rows (entrance to back), Z across them
@export_enum("90:90", "60:60", "45:45", "30:30") var stall_angle := 90
@export var two_way := true                 ## two-way aisles (24 ft); off: one-way, narrower, alternating direction
@export var stall_width := 8.5 * FT
@export var stall_length := 18.0 * FT
@export var end_drive := 24.0 * FT          ## drive round the ends of the rows
@export var end_islands := true             ## curbed planting islands at the ends of the double rows
@export var island_length := 2.4            ## m along the row
@export var wheel_stops := true
@export var perimeter_curb := true
@export var entrance_width := 24.0 * FT     ## gap in the perimeter curb, middle of the -X edge
@export var corrals := 2                    ## cart corrals, each in a stall of a double row

@export_group("Asphalt")
@export var section_scene: PackedScene      ## scenes/asphalt/asphalt_section.tscn, or none for the flat surface
@export var asphalt_year := 12.0            ## age of the sections' asphalt
@export var road_crew := false              ## the sections' road crew repairs them as they age
## Sections' traffic load (AsphaltSim.traffic): a lot's cars are slow and few, so less than a road's 1.0. It sets
## how deep the aisles rut and how fast the wheel paths crack and wear the paint.
@export_range(0.0, 2.0, 0.05) var asphalt_traffic := 0.35

@export_group("Nodes")
@export var surface: Node3D                 ## the asphalt: a 1 x 1 m plane, scaled to the lot
@export var stripes: Node3D                 ## generated pieces go under these
@export var stops: Node3D
@export var curbs: Node3D
@export var islands: Node3D
@export var corral_group: Node3D
@export var sections: Node3D

@export_group("Pieces")
@export var stripe_scene: PackedScene       ## a 1 x 1 m painted stripe, scaled to length and width
@export var curb_scene: PackedScene         ## scenes/curb/curb.tscn
@export var wheel_stop_scene: PackedScene   ## the Nitterhouse 6 ft wheel stop, long along X
@export var island_fill_scene: PackedScene  ## an IslandFill (mulch box with collision), sized per island
@export var corral_scene: PackedScene       ## a cart corral, long along Z

## Set by the console's `lotgen` before the level loads; used once, then cleared.
static var next_options := {}
## What the last one that loaded was made with (multiplayer sends it to the guests).
static var last_options := {}

var stall_count := 0                        ## stalls laid out last time (corral stalls included)
var _bake_owner: Node                       ## set while baking: pieces get this owner, so they save with the scene
var _paint := PackedVector3Array()          ## stall lines (start, end pairs, lot space) for the asphalt sections
var _wheel_z := PackedFloat32Array()        ## lot z of every aisle's wheel paths, where the sections wear and rut


func _ready() -> void:
	last_options = next_options
	if not next_options.is_empty() and not Engine.is_editor_hint():
		for k: String in next_options:
			set(k, next_options[k])
		next_options = {}
		clear()
	if _groups().all(func(g: Node3D) -> bool: return g.get_child_count() == 0):
		generate()


## Stall depth at right angles to the aisle (Table 1, D).
func stall_depth() -> float:
	var a := deg_to_rad(stall_angle)
	return stall_length * sin(a) + stall_width * cos(a)


## Aisle width for the angle and traffic (Table 1, E).
func aisle_width() -> float:
	return (TWO_WAY_AISLE_FT if two_way else ONE_WAY_AISLE_FT[stall_angle]) * FT


## Removes the generated lot.
func clear() -> void:
	for g in _groups():
		for c in g.get_children():
			g.remove_child(c)
			c.queue_free()
	stall_count = 0


## Builds the lot from the parameters.
func generate() -> void:
	clear()
	surface.position = Vector3(size.x * 0.5, 0.0, 0.0)
	surface.scale = Vector3(size.x, 1.0, size.y)
	surface.visible = section_scene == null
	_paint.clear()
	_wheel_z.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var d := stall_depth()
	var e := aisle_width()
	var aisles := maxi(1, int(size.y / (2.0 * d + e)))
	var margin := (size.y - aisles * (2.0 * d + e)) * 0.5   # spare depth, left as asphalt at both edges
	var x0 := end_drive
	var x1 := size.x - end_drive
	var stalls: Array[Dictionary] = []      # double-row stalls, where corrals may go
	var aisle_z := PackedFloat32Array()      # each aisle's -Z edge
	var z := -size.y * 0.5 + margin
	for j in aisles:
		var za := z + d
		aisle_z.append(za)
		for lane in ([0.25, 0.75] if two_way else [0.5]):   # wheels 1.7 m apart, either side of each lane's middle
			_wheel_z.append_array([za + e * lane - 0.85, za + e * lane + 0.85])
		z = za + e + d
	var a := deg_to_rad(stall_angle)
	var run := d * cos(a) / sin(a)           # how far along X a stripe goes as it crosses its row
	var pitch := stall_width / sin(a)         # along the aisle (Table 1, C)
	# Row k lies between aisle k - 1 (its +Z side) and aisle k (its -Z side): the first and last are single rows
	# against the lot edge, the rest double rows. Both halves of a double row share their head line's stripe
	# ends, so at an angle the stripes run straight on across it.
	for k in aisles + 1:
		var halves: Array[Dictionary] = []
		if k > 0:
			halves.append({ za = aisle_z[k - 1] + e, side = 1.0, dir = _dir(k - 1, 1.0) })
		if k < aisles:
			halves.append({ za = aisle_z[k], side = -1.0, dir = _dir(k, -1.0) })
		var double := halves.size() == 2
		var inset := island_length if (end_islands and double) else 0.0
		var lo := x0 + inset                 # head-line ends: each stripe's aisle end must stay in the row too
		var hi := x1 - inset
		for half in halves:
			if half.dir > 0.0:
				lo = maxf(lo, x0 + inset + run)
			else:
				hi = minf(hi, x1 - inset - run)
		var n := int(floor((hi - lo) / pitch))
		if n >= 1:
			var h0 := lo + (hi - lo - n * pitch) * 0.5
			for half in halves:
				var row := _row(half.za, half.side, half.dir, h0, n)
				if double:
					stalls.append_array(row)
		if end_islands and double:
			_island(Rect2(x0, aisle_z[k - 1] + e, island_length, 2.0 * d))
			_island(Rect2(x1 - island_length, aisle_z[k - 1] + e, island_length, 2.0 * d))
	if perimeter_curb:
		var h := size.y * 0.5
		var g := entrance_width * 0.5
		var c: Curb = curb_scene.instantiate()
		c.name = "Perimeter"
		# Wound so the lot is on the curb's right (the street side).
		c.curve = Curb.curve_through(PackedVector3Array([Vector3(0, 0, -g), Vector3(0, 0, -h), Vector3(size.x, 0, -h),
				Vector3(size.x, 0, h), Vector3(0, 0, h), Vector3(0, 0, g)]), PERIMETER_RADIUS)
		_add(curbs, c)
	for i in mini(corrals, stalls.size()):
		var s: Dictionary = stalls.pop_at(rng.randi_range(0, stalls.size() - 1))
		var corral: Node3D = corral_scene.instantiate()
		corral.transform = Transform3D(Basis(Vector3.UP, s.yaw), s.center)
		_add(corral_group, corral)
		if s.stop:
			stops.remove_child(s.stop)
			s.stop.free()
	if section_scene:
		_pave()


## Which way cars go along aisle j past its `side` (+1: +Z) row, +1 for +X. Two-way aisles drive on the right, so
## each side's stalls lean with the traffic on that side; one-way aisles alternate, so cars snake up the lot.
func _dir(j: int, side: float) -> float:
	if two_way:
		return side
	return 1.0 if j % 2 == 0 else -1.0


## Stripes one row of n stalls. The aisle edge is at z = za and the stalls go off it toward `side` (+1: +Z). Cars
## drive along the aisle toward `dir` (+1: +X) and turn into the stalls. Stripe i ends on the head line at
## x = h0 + i * pitch. Returns the stalls as { center, yaw (turns local +Z onto the stall axis), stop (its wheel
## stop or null) }.
func _row(za: float, side: float, dir: float, h0: float, n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := deg_to_rad(stall_angle)
	var d := stall_depth()
	var pitch := stall_width / sin(a)            # along the aisle (Table 1, C)
	var run := d * cos(a) / sin(a)               # how far along X a stripe goes as it crosses the row
	var u := Vector3(dir * cos(a), 0.0, side * sin(a))   # stall axis, aisle to head
	var g := d / sin(a)                          # stripe length (Table 1, G)
	var first := h0 - dir * run                  # stripe 0's aisle end
	for i in n + 1:
		var p := Vector3(first + i * pitch, 0.0, za)
		_stripe(p, p + u * g)
	var yaw := atan2(u.x, u.z)
	for i in n:
		var aisle_mid := Vector3(first + (i + 0.5) * pitch, 0.0, za)
		var head_mid := aisle_mid + u * g
		var stall := { center = (aisle_mid + head_mid) * 0.5, yaw = yaw, stop = null }
		if wheel_stops:
			# The car's nose corner touches the head line; its front edge centre is (W/2) cot A short of it.
			var front := head_mid - u * (stall_width * 0.5 * cos(a) / sin(a))
			var w: Node3D = wheel_stop_scene.instantiate()
			w.transform = Transform3D(Basis(Vector3.UP, yaw), front - u * OVERHANG)
			_add(stops, w)
			stall.stop = w
		out.append(stall)
		stall_count += 1
	return out


func _stripe(from: Vector3, to: Vector3) -> void:
	if section_scene:
		_paint.append_array([from, to])
		return
	var s: Node3D = stripe_scene.instantiate()
	var v := to - from
	# The stripe's mesh is 1 m along X and 1 m along Z: X becomes the stripe's length, Z its width.
	var basis := Basis(Vector3.UP, atan2(-v.z, v.x))
	s.transform = Transform3D(basis.scaled_local(Vector3(v.length(), 1.0, STRIPE_WIDTH)), (from + to) * 0.5)
	_add(stripes, s)


## A curbed island over `r` (x along the row, y across it, in lot X/Z), with a mulch fill.
func _island(r: Rect2) -> void:
	var c: Curb = curb_scene.instantiate()
	# Wound so the street side of the curb faces out.
	c.curve = Curb.curve_through(PackedVector3Array([Vector3(r.position.x, 0, r.end.y), Vector3(r.end.x, 0, r.end.y),
			Vector3(r.end.x, 0, r.position.y), Vector3(r.position.x, 0, r.position.y)]), ISLAND_RADIUS, true)
	_add(curbs, c)
	var fill: IslandFill = island_fill_scene.instantiate()
	var centre := r.get_center()
	fill.position = Vector3(centre.x, 0.0, centre.y)
	fill.size = Vector3(r.size.x - 2.0 * ISLAND_FILL_INSET, ISLAND_FILL_TOP, r.size.y - 2.0 * ISLAND_FILL_INSET)
	_add(islands, fill)


func _groups() -> Array[Node3D]:
	return [stripes, stops, curbs, islands, corral_group, sections]


## Tiles the lot with asphalt sections. Each is turned so its sim's along-the-road axis (Y) runs along the aisles
## (lot X), and gets the stall lines that cross it and the wheel paths of the nearest aisle, in its sim's metres,
## so the traffic wears and ruts the aisles rather than running through the stalls.
func _pave() -> void:
	const SECTION := 10.0
	var nx := int(round(size.x / SECTION))
	var nz := int(round(size.y / SECTION))
	if not is_equal_approx(nx * SECTION, size.x) or not is_equal_approx(nz * SECTION, size.y):
		push_warning("LotGenerator: size %s isn't a multiple of 10 m; the asphalt sections won't fit" % size)
	var turn := Basis(Vector3.UP, PI * 0.5)       # local +Z (sim Y) onto lot +X; local +X (sim X) onto lot -Z
	for i in nx:
		for k in nz:
			var c := Vector3((i + 0.5) * SECTION, 0.0, -size.y * 0.5 + (k + 0.5) * SECTION)
			var s: AsphaltSection = section_scene.instantiate()
			s.name = "Section_%d_%d" % [i, k]
			s.transform = Transform3D(turn, c)
			s.seed = seed * 1000 + i * 37 + k + 1
			s.year = asphalt_year
			s.road_crew = road_crew
			s.sim.traffic = asphalt_traffic
			var lines := PackedVector2Array()
			for j in range(0, _paint.size(), 2):
				var ends := _clip(_to_sim(_paint[j], c), _to_sim(_paint[j + 1], c), SECTION)
				lines.append_array(ends)
			s.sim.paint_lines = lines
			var paths := Array(_wheel_z)
			paths.sort_custom(func(a: float, b: float) -> bool: return absf(a - c.z) < absf(b - c.z))
			paths = paths.slice(0, 4).map(func(z: float) -> float: return 5.0 - (z - c.z))
			paths.sort()
			s.sim.wheel_paths = PackedFloat32Array(paths)
			_add(sections, s)
			if _bake_owner:
				_bake_owner.set_editable_instance(s, true)   # so the sim's paint lines are saved


## A lot point in the sim space of the section centred at c (sim X across, Y along; 0..10 m).
static func _to_sim(q: Vector3, c: Vector3) -> Vector2:
	return Vector2(5.0 - (q.z - c.z), (q.x - c.x) + 5.0)


## The part of segment a-b inside [0, s] x [0, s], as a start, end pair (empty if none).
static func _clip(a: Vector2, b: Vector2, s: float) -> PackedVector2Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var p := a[axis]
		var v := d[axis]
		if absf(v) < 1e-9:
			if p < 0.0 or p > s:
				return PackedVector2Array()
			continue
		var ta := (0.0 - p) / v
		var tb := (s - p) / v
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	if t1 - t0 < 1e-4:
		return PackedVector2Array()
	return PackedVector2Array([a + d * t0, a + d * t1])


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child, true)
	if _bake_owner:
		child.owner = _bake_owner


## Generates the lot as part of `scene_root`'s scene, so it is saved with it (the Generate button, and
## tools/bake_lot_cli.gd).
func generate_into(scene_root: Node) -> void:
	if scene_root != self:
		scene_root.set_editable_instance(self, true)   # pieces go under this scene's own group nodes
	_bake_owner = scene_root
	generate()
	_bake_owner = null


func _generate_in_editor() -> void:
	generate_into(get_tree().edited_scene_root)
