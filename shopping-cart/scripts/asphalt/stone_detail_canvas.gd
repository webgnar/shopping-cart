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
@export var paper := Color(1.0, 1.0, 1.0)
@export var ink := Color(0.0, 0.0, 0.0)
@export var mastic := Color(0.78, 0.78, 0.78)

const MARGIN := Vector2(14.0, 46.0)            ## px: sides and top (title and units)
const FOOT := 62.0                             ## px under the drawing: scale and caption
const TICKS := 26.0                            ## px on the left for the depth ticks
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
	var area := Rect2(MARGIN + Vector2(TICKS, 0.0), size - MARGIN - Vector2(MARGIN.x + TICKS, FOOT))
	var depth := stone_tiles.depth_mm + headroom_mm
	var s := minf(area.size.x / width_mm, area.size.y / depth)          # px per mm, the same both ways
	var rect := Rect2(area.position, Vector2(width_mm, depth) * s)
	draw_string(font, Vector2(MARGIN.x, 20.0), "DETAIL D: WEAR COURSE AT CUT A-B, TRUE SCALE", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT + 1, ink)
	draw_texture_rect(_image, rect, false)
	var X := func(i: float) -> float: return rect.position.x + (i + 0.5) * px_mm * s
	var Y := func(z: float) -> float: return rect.position.y + (headroom_mm - z) * s
	# fresh surface dashed, the surface now solid
	var line_f := PackedVector2Array()
	var line_s := PackedVector2Array()
	for i in fresh.size():
		line_f.append(Vector2(X.call(i), Y.call(fresh[i])))
		line_s.append(Vector2(X.call(i), Y.call(surface[i])))
	if worn_mm > 0.0:
		for j in range(0, line_f.size() - 1, 4):
			draw_line(line_f[j], line_f[mini(j + 2, line_f.size() - 1)], ink, 1.0)
	draw_polyline(line_s, ink, 1.5)
	draw_rect(rect, ink, false, 1.0)
	# depth ticks every 10 mm below the roller plane
	for z in range(0, int(stone_tiles.depth_mm) + 1, 10):
		var y: float = Y.call(-float(z))
		draw_line(Vector2(rect.position.x - 5.0, y), Vector2(rect.position.x, y), ink, 1.0)
		draw_string(font, Vector2(MARGIN.x - 4.0, y + 4.0), "%d" % z, HORIZONTAL_ALIGNMENT_RIGHT, TICKS - 2.0, FONT - 1, ink)
	draw_string(font, Vector2(MARGIN.x - 4.0, rect.position.y - 10.0), "mm", HORIZONTAL_ALIGNMENT_RIGHT, TICKS - 2.0, FONT - 1, ink)
	# scale bar and caption
	var by := rect.end.y + 14.0
	draw_line(Vector2(rect.position.x, by), Vector2(rect.position.x + 10.0 * s, by), ink, 2.0)
	draw_string(font, Vector2(rect.position.x + 10.0 * s + 6.0, by + 4.0), "10 mm", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT - 1, ink)
	var lines := [
		"At %.2f m across, %.2f m along the road; year %.1f, worn %.2f mm." % [at_x, section.cut_y, sim.time, worn_mm],
		"Stone %.0f %% of this cut; stone showing on the plan %.0f %%." % [100.0 * stone_share(), 100.0 * stone_tiles.share_at(worn_mm)],
		"MnROAD cell 18 wear course (Mn/DOT 97-06). Dashed: fresh surface; solid: now."]
	for j in lines.size():
		draw_string(font, Vector2(rect.position.x, by + 18.0 + 12.0 * j), lines[j], HORIZONTAL_ALIGNMENT_LEFT,
			size.x - rect.position.x - 8.0, FONT - 1, ink)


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
