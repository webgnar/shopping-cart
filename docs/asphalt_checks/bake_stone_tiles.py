"""Bakes a corner-tile stone set (corner_tiles.py's corner_tiles.pkl) into the game: for each of the 16 tiles, the
share of the plan where stone shows, on a 5 mm grid, at each wear depth; and the worn depth that matches the
measured albedo against age. Writes an atlas image and a StoneTileSet resource the lab loads.

    python3 bake_stone_tiles.py <corner_tiles.pkl> <project dir (shopping-cart/)>

Atlas: one row of 16 tiles per wear depth, each tile CELLS x CELLS pixels, tile code = bl + 2 br + 4 tr + 8 tl
(corner colours, bottom-left first) at x = code * CELLS; wear depth k at y = k * CELLS (top row = fresh).
Pixel value = share of the 5 mm cell where stone shows x 255 (render_road.py's plan rule: a stone shows once the
surface has worn to within its top and it is still held below the worn level; fresh = binder film over all).

Section atlas: the stones cut by a vertical plane across the road (along tile x) through the middle of each row of
cells (tile y = 2.5, 7.5 ... 97.5 mm), at SEC_PX over the wear course's depth: tile code at x = code * T / SEC_PX,
cut c at y = c * depth / SEC_PX, z down from the roller plane. Pixel value = how deep the stone reaches, in
SEC_PX (ceil, 1 to 255), 0 = mastic: whether the stone is held once the surface has worn to w is then the plan's
rule (it reaches below w), and touching stones differ. The game drapes the fresh surface over these stones itself (render_road.py's closing),
since the drape at a tile's edge depends on the next tile.
"""
import os, pickle, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_argv, sys.argv = sys.argv, sys.argv[:1]
import corner_tiles as ct
import render_road as rr
import surface_composition as mix
sys.argv = _argv
import __main__
__main__.Placed = ct.Placed

CELL_MM = 5.0
WEAR = rr.WEAR
SEC_PX = rr.SEC_PX


def tile_share(code, d):
    """Share of stone showing per 5 mm cell of tile `code`, at each wear depth (array wear x cells x cells)."""
    T = d["tile"]
    stones = ct.tile_fixed(code, d["P"], d["H"], d["V"]) + list(d["tiles"][code])
    n, cols = rr.plan_columns(stones, T)
    k = int(round(CELL_MM / rr.PLAN_PX))
    out = []
    for w in WEAR:
        s = rr.plan_at(n, cols, w).astype(float)
        out.append(s.reshape(n // k, k, n // k, k).mean(axis=(1, 3)))   # [x cell, y cell]
    return np.array(out)


def tile_sections(code, d):
    """The tile's stones cut at the middle of each row of cells: array cuts x columns x depth rows, 1 + class."""
    T = d["tile"]
    stones = ct.tile_fixed(code, d["P"], d["H"], d["V"]) + list(d["tiles"][code])
    return np.array([section_at(stones, (c + 0.5) * CELL_MM, T, d["depth"]) for c in range(int(round(T / CELL_MM)))])


def section_at(stones, y, L, depth):
    """render_road.section_at, but each stone's pixels hold how deep the stone reaches (SEC_PX, ceil, 1-255)."""
    nx, nz = int(L / SEC_PX), int(depth / SEC_PX)
    img = np.zeros((nx, nz), dtype=np.uint8)
    xs = (np.arange(nx) + 0.5) * SEC_PX
    zs = -(np.arange(nz) + 0.5) * SEC_PX
    for o in stones:
        lo, hi = o.v.min(axis=0), o.v.max(axis=0)
        if not (lo[1] <= y <= hi[1]):
            continue
        i0, i1 = max(0, int(lo[0] / SEC_PX)), min(nx, int(hi[0] / SEC_PX) + 1)
        k0, k1 = max(0, int(-hi[2] / SEC_PX)), min(nz, int(-lo[2] / SEC_PX) + 1)
        if i0 >= i1 or k0 >= k1:
            continue
        X, Z = np.meshgrid(xs[i0:i1], zs[k0:k1], indexing="ij")
        ok = np.ones(X.shape, dtype=bool)
        for (a, b, c), nn in zip(o.faces, o.n):
            ok &= (X - o.v[a, 0]) * nn[0] + (y - o.v[a, 1]) * nn[1] + (Z - o.v[a, 2]) * nn[2] <= 0
        img[i0:i1, k0:k1][ok] = min(255, max(1, int(np.ceil(-lo[2] / SEC_PX))))
    return img


if __name__ == "__main__":
    src, proj = sys.argv[1], sys.argv[2]
    d = pickle.load(open(src, "rb"))
    ct.TILE, ct.R = d["tile"], d["R"]
    T = d["tile"]
    cells = int(round(T / CELL_MM))
    codes = [(bl, br, tr, tl) for tl in (0, 1) for tr in (0, 1) for br in (0, 1) for bl in (0, 1)]
    atlas = np.zeros((len(WEAR) * cells, 16 * cells), dtype=np.uint8)
    means = np.zeros(len(WEAR))
    sx, sz = int(round(T / SEC_PX)), int(round(d["depth"] / SEC_PX))
    sec_atlas = np.zeros((cells * sz, 16 * sx), dtype=np.uint8)
    stone_area = 0.0
    for code in codes:
        idx = code[0] + 2 * code[1] + 4 * code[2] + 8 * code[3]
        sh = tile_share(code, d)
        means += sh.mean(axis=(1, 2)) / 16
        for k in range(len(WEAR)):
            # image rows go down the page: put tile y (north) up, so row = (cells - 1 - y)
            atlas[k * cells:(k + 1) * cells, idx * cells:(idx + 1) * cells] = (sh[k].T[::-1] * 255 + 0.5).astype(np.uint8)
        sec = tile_sections(code, d)
        stone_area += (sec > 0).mean() / 16
        for c in range(cells):
            sec_atlas[c * sz:(c + 1) * sz, idx * sx:(idx + 1) * sx] = sec[c].T
        print("tile %2d %s: share at 0.5 / 2 mm worn %.3f / %.3f" % (idx, code, sh[WEAR.index(0.5)].mean(), sh[WEAR.index(2.0)].mean()))
    out_dir = os.path.join(proj, "assets", "asphalt", "stones")
    os.makedirs(out_dir, exist_ok=True)
    Image.fromarray(atlas).save(os.path.join(out_dir, "cell18_share_atlas.png"))
    Image.fromarray(sec_atlas).save(os.path.join(out_dir, "cell18_section_atlas.png"), optimize=True)
    print("sections: stone %.1f %% of the cut area (mix 38.1 %% by volume, Delesse)" % (100 * stone_area))
    # share of the cut lines where stone shows at each wear depth, by the plan's rule on the section pixels (a held
    # stone's top within the worn depth; the 0.5 mm pixels count tops up to 0.25 mm under it)
    cube = sec_atlas.reshape(cells, sz, 16 * sx).astype(int)
    sec_show = []
    for w in WEAR:
        if w <= 0:
            sec_show.append(0.0); continue
        top = cube[:, :int(np.floor(w / SEC_PX + 1e-4)) + 1, :]
        sec_show.append(float(((top > 0) & (top * SEC_PX > w)).any(axis=1).mean()))
    print("section lines, stone showing:", " ".join("%.2f:%.3f" % (w, v) for w, v in zip(WEAR, sec_show)))
    a_b, a_g = mix.A_BINDER, mix.A_AGG
    alb = a_b + (a_g - a_b) * means
    # Worn depth against age: the depth whose albedo matches Pomerantz fig. 1 (Concord), straight line between the
    # baked depths. A calibration until traffic wear (T4) gives the depth.
    years, depths = [0.0], [0.0]
    for yr, target in sorted(mix.POMERANTZ.items()):
        dmm = float(np.interp(target, alb, WEAR)) if target < alb[-1] else WEAR[-1]
        years.append(float(yr)); depths.append(max(dmm, depths[-1]))
    fmt = lambda a, p=4: "PackedFloat32Array(" + ", ".join(("%." + str(p) + "f") % v for v in a) + ")"
    tres = f'''[gd_resource type="Resource" script_class="StoneTileSet" load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/asphalt/stone_tile_set.gd" id="1_set"]
[ext_resource type="Texture2D" path="res://assets/asphalt/stones/cell18_share_atlas.png" id="2_atlas"]
[ext_resource type="Texture2D" path="res://assets/asphalt/stones/cell18_section_atlas.png" id="3_sections"]

[resource]
script = ExtResource("1_set")
title = "MnROAD cell 18 wear course, corner tiles"
source = "Baked by docs/asphalt_checks/bake_stone_tiles.py from the corner-tile set of corner_tiles.py (16 tiles of {T:.0f} mm, two corner colours). Mix: Mn/DOT 97-06 Table 3.5 (cell 18 wear course). Stones: Xu et al. 2010 rules. Albedos: Pomerantz et al. 2000 Table 1 (binder 0.05; aggregate 0.216, river pebble and granite stand-ins for Crow River gravel). Wear against age: calibrated to Pomerantz fig. 1 (Concord) until traffic wear (T4)."
tile_mm = {T:.1f}
cell_mm = {CELL_MM:.1f}
atlas = ExtResource("2_atlas")
wear_mm = {fmt(WEAR, 2)}
mean_share = {fmt(means)}
binder_albedo = {a_b:.3f}
stone_albedo = {a_g:.4f}
wear_years = {fmt(years, 1)}
wear_depth_mm = {fmt(depths, 3)}
section_atlas = ExtResource("3_sections")
section_px_mm = {SEC_PX:.2f}
depth_mm = {d["depth"]:.1f}
section_stone_share = {stone_area:.4f}
section_show_share = {fmt(sec_show)}
drape_mm = {rr.DRAPE:.1f}
film_mm = {rr.FILM:.2f}
'''
    open(os.path.join(out_dir, "cell18_corner_tiles.tres"), "w").write(tres)
    print("mean share by wear:", " ".join("%.2f:%.3f" % (w, m) for w, m in zip(WEAR, means)))
    print("albedo by wear:    ", " ".join("%.2f:%.3f" % (w, a) for w, a in zip(WEAR, alb)))
    print("worn depth against age (Pomerantz):", list(zip(years, [round(x, 3) for x in depths])))
