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

var _image: Image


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


## Share of stone showing in cell (cx, cy) of tile `tile_code` (cy counted north from the tile's south edge), at
## worn depth `w` mm, straight line between the baked depths.
func cell_share(tile_code: int, cx: int, cy: int, w: float) -> float:
	if _image == null:
		_image = atlas.get_image()
	var n := cells()
	var k := wear_mm.size() - 1
	var i := 0
	while i < k - 1 and w > wear_mm[i + 1]:
		i += 1
	var f := clampf((w - wear_mm[i]) / (wear_mm[i + 1] - wear_mm[i]), 0.0, 1.0)
	var x := tile_code * n + cx
	var a := _image.get_pixel(x, i * n + n - 1 - cy).r
	var b := _image.get_pixel(x, (i + 1) * n + n - 1 - cy).r
	return lerpf(a, b, f)
