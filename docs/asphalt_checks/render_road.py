"""Renders a piece of packed road for viewing: the plan at a range of wear depths and the vertical section at every
2 mm, from a corner-tile set (corner_tiles.py's corner_tiles.pkl).

    python3 render_road.py <corner_tiles.pkl> <out_dir> [tiles_across]

Plan: each pixel shows binder (albedo 0.05, Pomerantz Table 1) or exposed stone (the rock's albedo, 0.216 for cell 18's
gravel and granite stand-in). A stone shows once the surface has worn to within its top and it is still held below
the worn level (surface_exposure.py). Grey = linear reflectance on white paper = 1, encoded sRGB.
Section: stone or mastic along x at a given y, 0.5 mm pixels, 38 mm deep.
Writes plan_w<mm>.png, sections.png (all slices stacked), road.json (sizes, wear depths, mean albedo per depth).
"""
import json, math, os, pickle, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_argv, sys.argv = sys.argv, sys.argv[:1]
import corner_tiles as ct
import surface_composition as mix
sys.argv = _argv
import __main__
__main__.Placed = ct.Placed      # the pickle was written by corner_tiles.py run as a script

PLAN_PX = 0.25                   # mm
SEC_PX = 0.5                     # mm
SEC_STEP = 2.0                   # mm between sections
WEAR = [0.0, 0.05, 0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0]   # mm worn
BAND_PX = 0.1                    # mm: close-up of the top of each section
BAND_TOP, BAND_BOTTOM = 0.5, -5.5   # mm above / below the roller plane
MASTIC_LEVEL = -0.5              # mm: depth mark drawn in the close-up (old flat mastic level, kept for reference)
DRAPE = 18.0                     # mm: radius of the arcs the mastic surface makes between stone tops (zack: the mastic
                                 # drapes over the stones as one smooth surface); set so the fresh MPD matches measured
FILM = 0.1                       # mm drawn: the mastic covering the stone tops when fresh (thinner in reality: binder
                                 # films are microns; drawn one close-up pixel so it shows)
AIR, MASTIC = 6, 0


def srgb(r):
    r = np.clip(r, 0, 1)
    return np.where(r <= 0.0031308, 12.92 * r, 1.055 * r ** (1 / 2.4) - 0.055)


def plan_columns(stones, L):
    """For each stone reaching near the surface: its pixel block and, per pixel, its top and whether it is in it;
    plus its lowest point (a stone wholly above the worn level has ravelled out)."""
    n = int(L / PLAN_PX)
    cols = []
    for o in stones:
        if o.v[:, 2].max() < -max(WEAR) - 0.01:
            continue
        lo, hi = o.v.min(axis=0), o.v.max(axis=0)
        i0, i1 = max(0, int(lo[0] / PLAN_PX)), min(n, int(hi[0] / PLAN_PX) + 1)
        j0, j1 = max(0, int(lo[1] / PLAN_PX)), min(n, int(hi[1] / PLAN_PX) + 1)
        if i0 >= i1 or j0 >= j1:
            continue
        X, Y = np.meshgrid((np.arange(i0, i1) + 0.5) * PLAN_PX, (np.arange(j0, j1) + 0.5) * PLAN_PX, indexing="ij")
        top = np.full(X.shape, np.inf); bot = np.full(X.shape, -np.inf)
        for (a, b, c), nn in zip(o.faces, o.n):
            if abs(nn[2]) < 1e-12:
                continue
            z = o.v[a, 2] - (nn[0] * (X - o.v[a, 0]) + nn[1] * (Y - o.v[a, 1])) / nn[2]
            if nn[2] > 0:
                top = np.minimum(top, z)
            else:
                bot = np.maximum(bot, z)
        cols.append((i0, i1, j0, j1, np.where(top >= bot, top, -np.inf), lo[2]))
    return n, cols


def plan_at(n, cols, w):
    shown = np.zeros((n, n), dtype=bool)
    if w <= 0:                   # fresh: the binder film still covers every stone (0.04-0.05 measured fresh)
        return shown
    for i0, i1, j0, j1, top, low in cols:
        if low >= -w:            # wholly above the worn level: ravelled out
            continue
        shown[i0:i1, j0:j1] |= top >= -w
    return shown


def section_at(stones, y, L, depth):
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
        shade = 1 + o.cls          # 1 (largest) .. 5 (smallest): the page colours by size class
        img[i0:i1, k0:k1][ok] = shade
    return img


def drape(top, rho, px=BAND_PX):
    """Morphological closing of a profile (mm) with a disc of radius rho (mm): dilate upward, then erode."""
    n = len(top)
    k = int(rho / px)
    u = np.arange(-k, k + 1)
    cap = np.sqrt(np.maximum(rho ** 2 - (u * px) ** 2, 0))
    pad = np.pad(top, k, mode="edge")
    dil = np.max(np.stack([pad[k + j: k + j + n] + c for j, c in zip(u, cap)]), axis=0)
    padd = np.pad(dil, k, mode="edge")
    return np.min(np.stack([padd[k + j: k + j + n] - c for j, c in zip(u, cap)]), axis=0)


def band_at(stones, y, L):
    """Close-up of the top of the section at y: stone classes 1-5, mastic 0, air 6 above the fresh surface. The fresh
    surface follows the stone tops (plus the mastic film) and lies at MASTIC_LEVEL between them."""
    nx, nz = int(round(L / BAND_PX)), int(round((BAND_TOP - BAND_BOTTOM) / BAND_PX))
    img = np.zeros((nx, nz), dtype=np.uint8)
    xs = (np.arange(nx) + 0.5) * BAND_PX
    zs = BAND_TOP - (np.arange(nz) + 0.5) * BAND_PX
    for o in stones:
        lo, hi = o.v.min(axis=0), o.v.max(axis=0)
        if not (lo[1] <= y <= hi[1]) or hi[2] < BAND_BOTTOM:
            continue
        i0, i1 = max(0, int(lo[0] / BAND_PX)), min(nx, int(hi[0] / BAND_PX) + 1)
        k0 = max(0, int((BAND_TOP - hi[2]) / BAND_PX)); k1 = min(nz, int((BAND_TOP - lo[2]) / BAND_PX) + 1)
        if i0 >= i1 or k0 >= k1:
            continue
        X, Z = np.meshgrid(xs[i0:i1], zs[k0:k1], indexing="ij")
        ok = np.ones(X.shape, dtype=bool)
        for (a, b, c), nn in zip(o.faces, o.n):
            ok &= (X - o.v[a, 0]) * nn[0] + (y - o.v[a, 1]) * nn[1] + (Z - o.v[a, 2]) * nn[2] <= 0
        img[i0:i1, k0:k1][ok] = 1 + o.cls
    # fresh surface: the mastic drapes over the stone tops as one smooth surface (a closing of the stone-top profile
    # with a disc of radius DRAPE: never below a stone top, bridging gaps in arcs), plus the film over the tops
    stone = img > 0
    top_k = np.where(stone.any(axis=1), stone.argmax(axis=1), nz)          # first stone row from the top
    top_z = np.where(top_k < nz, BAND_TOP - top_k * BAND_PX, BAND_BOTTOM)
    surf = drape(top_z, DRAPE) + FILM
    air = zs[None, :] > surf[:, None]
    img[air] = AIR
    return img, surf


if __name__ == "__main__":
    src, out = sys.argv[1], sys.argv[2]
    n_tiles = int(sys.argv[3]) if len(sys.argv) > 3 else 2
    os.makedirs(out, exist_ok=True)
    d = pickle.load(open(src, "rb"))
    ct.TILE, ct.R = d["tile"], d["R"]
    road, col = ct.assemble(n_tiles, d["tiles"], d["P"], d["H"], d["V"])
    L, depth = n_tiles * d["tile"], d["depth"]
    road = [o for o in road if o.v[:, 0].max() > 0 and o.v[:, 0].min() < L and o.v[:, 1].max() > 0 and o.v[:, 1].min() < L]
    print("%d stones in %.0f x %.0f mm" % (len(road), L, L))
    a_b, a_g = mix.A_BINDER, mix.A_AGG
    n, cols = plan_columns(road, L)
    info = {"size_mm": L, "depth_mm": depth, "plan_px_mm": PLAN_PX, "sec_px_mm": SEC_PX, "sec_step_mm": SEC_STEP,
            "binder_albedo": a_b, "stone_albedo": round(a_g, 3), "tiles": n_tiles, "tile_mm": d["tile"], "wear": []}
    for w in WEAR:
        shown = plan_at(n, cols, w)
        refl = np.where(shown, a_g, a_b)
        Image.fromarray((srgb(refl) * 255 + 0.5).astype(np.uint8).T[::-1]).save(os.path.join(out, "plan_w%.2f.png" % w))
        info["wear"].append({"mm": w, "file": "plan_w%.2f.png" % w, "stone_share": round(float(shown.mean()), 4),
                             "albedo": round(float(refl.mean()), 4)})
        print("  worn %.2f mm: stone showing %.1f %%, albedo %.3f" % (w, 100 * shown.mean(), refl.mean()))
    ys = np.arange(SEC_STEP / 2, L, SEC_STEP)
    secs, bands, surfs = [], [], []
    for y in ys:
        band, surf = band_at(road, y, L)
        sec = section_at(road, y, L, depth)
        # air above the fresh surface in the full section too (at its coarser pixels)
        zc = -(np.arange(sec.shape[1]) + 0.5) * SEC_PX
        sc = surf.reshape(sec.shape[0], -1).max(axis=1)
        sec[zc[None, :] > sc[:, None]] = AIR
        secs.append(sec.T); bands.append(band.T); surfs.append(surf)
    sheet = np.concatenate(secs, axis=0)   # rows: slice after slice
    Image.fromarray(np.concatenate(bands, axis=0)).save(os.path.join(out, "bands.png"), optimize=True)
    allsurf = np.concatenate(surfs)
    info["bands"] = {"file": "bands.png", "rows_each": bands[0].shape[0], "cols": bands[0].shape[1], "px_mm": BAND_PX,
                     "top_mm": BAND_TOP, "mastic_level_mm": MASTIC_LEVEL, "film_mm": FILM}
    prof = allsurf.reshape(len(ys), -1)
    mpd = np.mean([0.5 * (p[: len(p) // 2][:1000].max() + p[len(p) // 2:][:1000].max()) - p.mean() for p in
                   [q[i:i + 1000] for q in prof for i in range(0, len(q) - 999, 1000)]])
    info["fresh_mpd_mm"] = round(float(mpd), 3)
    print("fresh surface: MPD %.2f mm along the sections (FHWA-HRT-25-100 0.35, VTRC 0.39-0.49)" % mpd)
    Image.fromarray(sheet).save(os.path.join(out, "sections.png"), optimize=True)
    info["sections"] = {"file": "sections.png", "count": len(ys), "rows_each": int(depth / SEC_PX), "cols": int(L / SEC_PX),
                        "first_y_mm": float(ys[0])}
    json.dump(info, open(os.path.join(out, "road.json"), "w"), indent=1)
    print("sections: %d, sheet %s" % (len(ys), sheet.shape))
