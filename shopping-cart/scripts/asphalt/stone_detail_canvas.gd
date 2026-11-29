class_name StoneDetailCanvas
extends Control
## Detail of the section at true scale (T2 step 6c): the stones of the wear course where cut A-B crosses the road,
## from the baked stone tiles (StoneTileSet), laid by the same corner colours as the plan, so this is a cut through
## the stones the plan shows. The main section's depth is exaggerated and its pixels are centimetres wide, so the
## stones only show here. Line art in the section's style: stones outlined on paper, mastic grey; the fresh surface
## (the mastic draped over the stone tops) dashed, the surface now (worn to the depth that matches the plan's
## albedo) solid, with the air above it.

@export var sim: AsphaltSim
@export var section: CrossSectionCanvas        ## the section whose cut this follows
@export var stone_tiles: StoneTileSet
@export var at_x := 1.95                       ## m across the road where the detail is centred (outer left wheel path)
@export var width_mm := 150.0                  ## mm of the cut shown
@export var headroom_mm := 3.0                 ## mm drawn above the roller plane
@export var close_mm := 25.0                   ## mm of the cut in the close-up of the top, centred in the detail
@export var close_depth_mm := 6.0              ## mm below the roller plane the close-up shows (more if worn deeper)
@export var paper := Color(1.0, 1.0, 1.0)
@export var ink := Color(0.0, 0.0, 0.0)
@export var mastic := Color(0.78, 0.78, 0.78)

const MARGIN := Vector2(14.0, 46.0)            ## px: sides and top (title and units)
const FOOT := 72.0                             ## px at the bottom: caption
const TICKS := 26.0                            ## px on the left for the depth ticks
const RIGHT := 70.0                            ## px on the right for the worn-depth dimension
const GAP := 58.0                              ## px between the detail and the close-up: scale bar and close-up title
const CLOSE_UP := 1.0                          ## mm above the roller plane in the close-up
const FONT := 10

## What the detail shows, for the caption and the test: the slice, the surfaces and the worn depth.
var slice := {}
var fresh := PackedFloat32Array()
var surface := PackedFloat32Array()
var worn_mm := 0.0
var _corners_key := -1
var _corners: Image
var _image: ImageTexture


func _ready() -> void:
	if sim:
		sim.changed.connect(refresh)
	if section:
		section.cut_moved.connect(func(_y: float) -> void: refresh())
	visibility_changed.connect(refresh)
	resized.connect(queue_redraw)
	refresh()


func refresh() -> void:
	if not (sim and stone_tiles and section and is_visible_in_tree()):
		return
	var key := StoneTileSet.surface_seed(sim.seed, sim.surface_born, sim.size)
	if key != _corners_key:
		_corners_key = key
		_corners = stone_tiles.corner_colours(key, sim.size)
	var px := stone_tiles.section_px_mm
	var cols := int(round(width_mm / px))
	slice = stone_tiles.section_slice(_corners, section.cut_y, at_x * 1000.0 - width_mm * 0.5, cols)
	fresh = slice["fresh"]
	worn_mm = stone_tiles.depth_for_albedo(sim.albedo())
	surface = stone_tiles.worn_surface(slice, worn_mm)
	_image = ImageTexture.create_from_image(_draw_image())
	queue_redraw()


## The slice as an image, one pixel per section pixel, with the rows above the roller plane (headroom) on top:
## air (paper) above the surface, mastic, stones with their outlines in ink.
func _draw_image() -> Image:
	var px := stone_tiles.section_px_mm
	var rows: int = slice["rows"]
	var cols: int = slice["cols"]
	var cls: PackedByteArray = slice["cls"]
	var up := int(round(headroom_mm / px))
	var img := Image.create(cols, rows + up, false, Image.FORMAT_RGB8)
	img.fill(paper)
	var at := func(i: int, k: int) -> int:
		# 0 mastic, 1-5 stone (1 + class), -1 air, at column i and depth row k
		if i < 0 or i >= cols or k < 0 or k >= rows:
			return -2
		var z := -(k + 0.5) * px
		return -1 if z > surface[i] else cls[i * rows + k]
	for i in cols:
		for k in rows:
			var v: int = at.call(i, k)
			if v == -1:
				continue
			var c := mastic
			if v > 0:
				c = paper
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var o: int = at.call(i + d.x, k + d.y)
					if o != v and o != -2:
						c = ink
						break
			img.set_pixel(i, k + up, c)
	return img


func _draw() -> void:
	var panel := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
	draw_rect(panel, paper)
	draw_rect(panel, ink, false, 1.0)
	var font := ThemeDB.fallback_font
	if slice.is_empty() or _image == null:
		return
	var px_mm := stone_tiles.section_px_mm
	var left := MARGIN.x + TICKS
	var wide := size.x - left - MARGIN.x - RIGHT
	var depth := stone_tiles.depth_mm + headroom_mm
	var close_depth := maxf(close_depth_mm, worn_mm + 2.0)
	var high := size.y - MARGIN.y - FOOT - GAP
	# the detail takes its width; the close-up what is left (each the same scale both ways)
	var s1 := minf(wide / width_mm, high * 0.5 / depth)
	var s2 := minf(wide / close_mm, (high - depth * s1) / (close_depth + CLOSE_UP))
	var r1 := Rect2(Vector2(left, MARGIN.y), Vector2(width_mm, depth) * s1)
	var r2 := Rect2(Vector2(left, r1.end.y + GAP), Vector2(close_mm, close_depth + CLOSE_UP) * s2)
	var c0 := int(round((width_mm - close_mm) * 0.5 / px_mm))
	draw_string(font, Vector2(MARGIN.x, 20.0), "DETAIL D: WEAR COURSE AT CUT A-B, TRUE SCALE", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT + 1, ink)
	_view(r1, 0, int(slice["cols"]), headroom_mm, -stone_tiles.depth_mm, s1, 10, font)
	# where the close-up is, on the detail
	draw_rect(Rect2(r1.position + Vector2(c0 * px_mm * s1, (headroom_mm - CLOSE_UP) * s1), Vector2(close_mm, close_depth + CLOSE_UP) * s1), ink, false, 1.0)
	draw_string(font, Vector2(r1.position.x + c0 * px_mm * s1 + 3.0, r1.position.y + (headroom_mm + close_depth) * s1 + 11.0), "E",
		HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, ink)
	var by := r1.end.y + 14.0
	draw_line(Vector2(r1.position.x, by), Vector2(r1.position.x + 10.0 * s1, by), ink, 2.0)
	draw_string(font, Vector2(r1.position.x + 10.0 * s1 + 6.0, by + 4.0), "10 mm", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT - 1, ink)
	draw_string(font, Vector2(MARGIN.x, r2.position.y - 22.0), "DETAIL E: THE TOP, %.0f x" % (s2 / s1) + " DETAIL D", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT, ink)
	_view(r2, c0, int(round(close_mm / px_mm)), CLOSE_UP, -close_depth, s2, 1, font)
	var lines := [
		"At %.2f m across, %.2f m along the road; year %.1f." % [at_x, section.cut_y, sim.time],
		"Worn %.2f mm below the rolled level (0, dotted). Dashed: fresh surface; solid: now." % worn_mm,
		"Stone %.0f %% of this cut; stone showing on the plan %.0f %%." % [100.0 * stone_share(), 100.0 * stone_tiles.share_at(worn_mm)],
		"MnROAD cell 18 wear course (Mn/DOT 97-06), stones on 0.5 mm pixels."]
	for j in lines.size():
		draw_string(font, Vector2(MARGIN.x, size.y - 12.0 - 12.0 * (lines.size() - 1 - j)), lines[j], HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * MARGIN.x, FONT - 1, ink)


## One view of the slice: columns c0 .. c0 + n, z_top down to z_bot (mm), s px per mm, into `rect`; the fresh surface
## dashed, the surface now solid, depth ticks every `tick` mm, the rolled level (0) dotted and, once worn, the worn
## depth dimensioned on the right.
func _view(rect: Rect2, c0: int, n: int, z_top: float, z_bot: float, s: float, tick: int, font: Font) -> void:
	var px_mm := stone_tiles.section_px_mm
	var src := Rect2(c0, (headroom_mm - z_top) / px_mm, n, (z_top - z_bot) / px_mm)
	draw_texture_rect_region(_image, rect, src)
	var X := func(i: float) -> float: return rect.position.x + (i - c0 + 0.5) * px_mm * s
	var Y := func(z: float) -> float: return rect.position.y + (z_top - z) * s
	var line_f := PackedVector2Array()
	var line_s := PackedVector2Array()
	for i in range(c0, c0 + n):
		line_f.append(Vector2(X.call(i), Y.call(fresh[i])))
		line_s.append(Vector2(X.call(i), Y.call(surface[i])))
	var dash := maxi(2, int(6.0 / (px_mm * s)))
	if worn_mm > 0.0:
		for j in range(0, line_f.size() - 1, 2 * dash):
			draw_polyline(line_f.slice(j, mini(j + dash + 1, line_f.size())), ink, 1.0)
	draw_polyline(line_s, ink, 1.5)
	# the rolled level, dotted
	var y0: float = Y.call(0.0)
	for x in range(int(rect.position.x), int(rect.end.x), 6):
		draw_line(Vector2(x, y0), Vector2(x + 2.0, y0), ink, 1.0)
	draw_rect(rect, ink, false, 1.0)
	for z in range(0, int(floor(-z_bot)) + 1, tick):
		var y: float = Y.call(-float(z))
		draw_line(Vector2(rect.position.x - 5.0, y), Vector2(rect.position.x, y), ink, 1.0)
		draw_string(font, Vector2(rect.position.x - TICKS - 4.0, y + 4.0), "%d" % z, HORIZONTAL_ALIGNMENT_RIGHT, TICKS - 2.0, FONT - 1, ink)
	draw_string(font, Vector2(rect.position.x - TICKS - 4.0, rect.position.y - 4.0), "mm", HORIZONTAL_ALIGNMENT_RIGHT, TICKS - 2.0, FONT - 1, ink)
	if worn_mm > 0.0:
		# dimension: from the rolled level down to the worn level, beside the view
		var yw: float = Y.call(-worn_mm)
		var xd := rect.end.x + 10.0
		draw_line(Vector2(rect.end.x + 2.0, yw), Vector2(xd + 4.0, yw), ink, 1.0)
		draw_line(Vector2(rect.end.x + 2.0, y0), Vector2(xd + 4.0, y0), ink, 1.0)
		draw_line(Vector2(xd, y0), Vector2(xd, yw), ink, 1.0)
		for e in [[y0, 1.0], [yw, -1.0]]:
			var a := minf(4.0, absf(yw - y0) * 0.5)
			draw_line(Vector2(xd, e[0]), Vector2(xd - 2.5, e[0] + a * e[1]), ink, 1.0)
			draw_line(Vector2(xd, e[0]), Vector2(xd + 2.5, e[0] + a * e[1]), ink, 1.0)
		draw_string(font, Vector2(xd + 6.0, (y0 + yw) * 0.5 + 4.0), "worn %.2f" % worn_mm, HORIZONTAL_ALIGNMENT_LEFT, RIGHT - 16.0, FONT - 1, ink)


## Share of the cut's area below the surface that is stone.
func stone_share() -> float:
	var rows: int = slice["rows"]
	var cls: PackedByteArray = slice["cls"]
	var px := stone_tiles.section_px_mm
	var n := 0
	var st := 0
	for i in int(slice["cols"]):
		for k in rows:
			if -(k + 0.5) * px <= surface[i]:
				n += 1
				st += int(cls[i * rows + k] > 0)
	return float(st) / maxi(n, 1)
