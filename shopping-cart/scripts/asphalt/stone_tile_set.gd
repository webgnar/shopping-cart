class_name StoneTileSet
extends Resource
## A baked set of 16 corner tiles of packed stones (Lagae corner tiles, two corner colours), for the plan of the
## wear course: per tile, the share of each 5 mm cell where stone shows, at each wear depth. Baked offline by
## docs/asphalt_checks/bake_stone_tiles.py (docs/ASPHALT_SCIENCE.md, Model 1b). Nothing in it is tuned by eye: the
## shares come from the stones packed to the measured mix, the albedos from measurements, and only the worn depth
## against age is calibrated (to the measured albedo against age) until traffic wear (T4) gives it.

const TILES := 16

@export var title := ""
@export_multiline var source := ""
## Tile side, mm.
@export var tile_mm := 100.0
## Plan cell side, mm. The atlas has tile_mm / cell_mm pixels per tile side.
@export var cell_mm := 5.0
## One row of 16 tiles per wear depth (top row fresh); tile code = bl + 2 br + 4 tr + 8 tl at x = code * cells;
## north up. Value = share of the cell where stone shows.
@export var atlas: Texture2D
## Worn depths of the atlas rows, mm below the as-built surface.
@export var wear_mm := PackedFloat32Array()
## Mean share of stone showing over all 16 tiles, at each wear depth.
@export var mean_share := PackedFloat32Array()
@export var binder_albedo := 0.05
@export var stone_albedo := 0.216
## Worn depth against age, mm (calibration, see source).
@export var wear_years := PackedFloat32Array()
@export var wear_depth_mm := PackedFloat32Array()

@export_group("Section")
## The stones cut across the road (along tile x) through the middle of each row of cells: tile code at
## x = code * tile_mm / section_px_mm, cut c at y = c * depth_mm / section_px_mm, z down from the roller plane.
## Value = how deep the stone reaches, in section_px_mm (1 to 255), 0 = mastic; touching stones differ.
@export var section_atlas: Texture2D
@export var section_px_mm := 0.5
## Depth of the packed wear course, mm.
@export var depth_mm := 38.0
## Share of the cut area that is stone, over the whole atlas (the mix's stone volume share, by Delesse).
@export var section_stone_share := 0.0
## Share of the cut lines where stone shows at each of wear_mm, by the plan's rule on the section pixels (checks
## the section against mean_share; the 0.5 mm depth pixels count tops up to 0.25 mm under the worn level).
@export var section_show_share := PackedFloat32Array()
## Radius of the arcs the fresh mastic surface makes between stone tops, mm (render_road.py: set so the fresh
## MPD matches measured), and the film drawn over the stone tops, mm.
@export var drape_mm := 18.0
@export var film_mm := 0.1

var _image: Image
var _sections: Image


## Cells per tile side.
func cells() -> int:
	return int(round(tile_mm / cell_mm))


## Tile index from its four corner colours (0 or 1).
static func code(bl: int, br: int, tr: int, tl: int) -> int:
	return bl + 2 * br + 4 * tr + 8 * tl


## Straight-line lookup of y against x in two parallel tables, held at the ends.
static func _lerp_table(xs: PackedFloat32Array, ys: PackedFloat32Array, x: float) -> float:
	if xs.is_empty():
		return 0.0
	if x <= xs[0]:
		return ys[0]
	for i in range(1, xs.size()):
		if x <= xs[i]:
			return lerpf(ys[i - 1], ys[i], (x - xs[i - 1]) / (xs[i] - xs[i - 1]))
	return ys[ys.size() - 1]


## Mean share of stone showing at worn depth `w` mm.
func share_at(w: float) -> float:
	return _lerp_table(wear_mm, mean_share, w)


## Mean albedo at worn depth `w` mm: area-weighted binder and stone.
func albedo_at(w: float) -> float:
	return binder_albedo + (stone_albedo - binder_albedo) * share_at(w)


## Worn depth, mm, after `years`.
func depth_at(years: float) -> float:
	return _lerp_table(wear_years, wear_depth_mm, years)


## Worn depth, mm, at which the tiles' mean albedo is `a`: the inverse of albedo_at. Below the binder's albedo
## (the fresh film) it is 0; above the deepest baked depth it holds there.
func depth_for_albedo(a: float) -> float:
	var alb := PackedFloat32Array()
	for s in mean_share:
		alb.append(binder_albedo + (stone_albedo - binder_albedo) * s)
	return _lerp_table(alb, wear_mm, a)


## The atlas rows either side of worn depth `w` mm: x = the shallower row, y = how far towards the next (0 to 1).
func row_at(w: float) -> Vector2:
	var k := wear_mm.size() - 1
	var i := 0
	while i < k - 1 and w > wear_mm[i + 1]:
		i += 1
	return Vector2(i, clampf((w - wear_mm[i]) / (wear_mm[i + 1] - wear_mm[i]), 0.0, 1.0))


## Share of stone showing in cell (cx, cy) of tile `tile_code` (cy counted along the tile's +y from its low edge),
## at worn depth `w` mm, straight line between the baked depths.
func cell_share(tile_code: int, cx: int, cy: int, w: float) -> float:
	if _image == null:
		_image = atlas.get_image()
	var n := cells()
	var r := row_at(w)
	var x := tile_code * n + cx
	var a := _image.get_pixel(x, int(r.x) * n + n - 1 - cy).r
	var b := _image.get_pixel(x, int(r.x + 1) * n + n - 1 - cy).r
	return lerpf(a, b, r.y)


## Corner colours for a road `size_m` across, one per tile corner ((tiles + 1) per side), 0 or 255, drawn at random
## from `seed` with even odds (Lagae 2007: any colouring tiles, since every corner combination has a tile). A new
## surface (overlay) gets a new seed and so new stones.
func corner_colours(seed: int, size_m: Vector2) -> Image:
	var nx := int(ceil(size_m.x * 1000.0 / tile_mm)) + 1
	var ny := int(ceil(size_m.y * 1000.0 / tile_mm)) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bytes := PackedByteArray()
	bytes.resize(nx * ny)
	for i in nx * ny:
		bytes[i] = 255 if rng.randi() & 1 else 0
	return Image.create_from_data(nx, ny, false, Image.FORMAT_R8, bytes)


## The seed of a surface's corner colours: the sim's seed, when the surface was laid (an overlay is a new one) and
## the road's size. The plan and the section use it, so they show the same stones.
static func surface_seed(sim_seed: int, born: float, size_m: Vector2) -> int:
	return hash("%d %.3f %s" % [sim_seed, born, size_m])


## Depth rows of the section atlas.
func section_rows() -> int:
	return int(round(depth_mm / section_px_mm))


## The stones under a cut across the road at `cut_y_m`, from `x0_mm` for `cols` columns of section_px_mm, the tiles
## laid by `corners` (corner_colours). Returns { "cls": PackedByteArray cols x rows (row-major by column: i * rows
## + k; how deep the stone reaches in section pixels, 0 mastic), "fresh": PackedFloat32Array of the fresh surface per column, mm (0 = roller plane, up
## positive) }. The fresh surface is the closing of the stone-top profile with a disc of drape_mm, plus film_mm
## (render_road.py's drape): never below a stone top, bridging between them in arcs.
func section_slice(corners: Image, cut_y_m: float, x0_mm: float, cols: int) -> Dictionary:
	if _sections == null:
		_sections = section_atlas.get_image()
	var rows := section_rows()
	var sx := int(round(tile_mm / section_px_mm))
	var n := cells()
	var cut_mm := cut_y_m * 1000.0
	var nx := corners.get_width() - 1
	var ny := corners.get_height() - 1
	var ty := clampi(int(floor(cut_mm / tile_mm)), 0, ny - 1)
	var c := clampi(int(floor((cut_mm - ty * tile_mm) / cell_mm)), 0, n - 1)
	# the drape reaches drape_mm either side: look that far past the window
	var pad := int(ceil(drape_mm / section_px_mm))
	var all := cols + 2 * pad
	var cls := PackedByteArray()
	cls.resize(all * rows)
	var top := PackedFloat32Array()
	top.resize(all)
	for i in all:
		var x := x0_mm + (i - pad + 0.5) * section_px_mm
		var tx := clampi(int(floor(x / tile_mm)), 0, nx - 1)
		var ix := clampi(int(floor((x - tx * tile_mm) / section_px_mm)), 0, sx - 1)
		var code_i := code(int(corners.get_pixel(tx, ty).r > 0.5), int(corners.get_pixel(tx + 1, ty).r > 0.5),
			int(corners.get_pixel(tx + 1, ty + 1).r > 0.5), int(corners.get_pixel(tx, ty + 1).r > 0.5))
		var ax := code_i * sx + ix
		top[i] = -depth_mm
		for k in rows:
			var v := int(round(_sections.get_pixel(ax, c * rows + k).r * 255.0))
			cls[i * rows + k] = v
			if v > 0 and top[i] == -depth_mm:
				top[i] = -k * section_px_mm
	var fresh := _closing(top, drape_mm / section_px_mm, section_px_mm)
	var out_cls := cls.slice(pad * rows, (pad + cols) * rows)
	var out_fresh := PackedFloat32Array()
	for i in cols:
		out_fresh.append(fresh[pad + i] + film_mm)
	return {"cls": out_cls, "fresh": out_fresh, "cols": cols, "rows": rows}


## Morphological closing of a profile with a disc of radius `r_px` columns (dilate upward, then erode), `px` mm per
## column; held at the ends.
static func _closing(top: PackedFloat32Array, r_px: float, px: float) -> PackedFloat32Array:
	var n := top.size()
	var k := int(r_px)
	var cap := PackedFloat32Array()
	for j in range(-k, k + 1):
		cap.append(sqrt(maxf((r_px * px) ** 2 - (j * px) ** 2, 0.0)))
	var dil := PackedFloat32Array()
	dil.resize(n)
	for i in n:
		var m := -INF
		for j in range(-k, k + 1):
			m = maxf(m, top[clampi(i + j, 0, n - 1)] + cap[j + k])
		dil[i] = m
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var m := INF
		for j in range(-k, k + 1):
			m = minf(m, dil[clampi(i + j, 0, n - 1)] - cap[j + k])
		out[i] = m
	return out


## The surface along a slice once worn `w` mm below the roller plane, by the plan's rule: the mastic wears down to
## -w; a stone whose top is above -w and which reaches below it is held and stands up to its top; a stone wholly
## above -w has ravelled out. Never above the fresh surface. Per column, mm.
func worn_surface(slice: Dictionary, w: float) -> PackedFloat32Array:
	var rows: int = slice["rows"]
	var cls: PackedByteArray = slice["cls"]
	var fresh: PackedFloat32Array = slice["fresh"]
	var out := PackedFloat32Array()
	for i in int(slice["cols"]):
		var k := held_top(slice, i, w)
		out.append(fresh[i] if w <= 0.0 else minf(fresh[i], -w if k < 0 else -k * section_px_mm))
	return out


## The top row of the highest held stone in column `i` once worn `w` mm (its top above -w, reaching below it), or
## -1 where no stone shows: the plan's rule for a stone showing.
func held_top(slice: Dictionary, i: int, w: float) -> int:
	var rows: int = slice["rows"]
	var cls: PackedByteArray = slice["cls"]
	for k in mini(rows, int(floor(w / section_px_mm + 1e-4)) + 1):
		var v := cls[i * rows + k]
		if v > 0 and v * section_px_mm > w:
			return k
	return -1
