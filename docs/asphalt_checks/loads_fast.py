"""T4: the layered elastic solver in the form the game codes it (LayeredElastic, layered_elastic.gd), checked against
the reference solver of loads_chain.py. Run: python3 docs/asphalt_checks/loads_fast.py

What changes from the reference, each checked here:
  1. Layer-by-layer recursion from the half-space up (a 4x2 basis per interface, orthonormalised each layer, and
     the e^(lam h) growth factored out), instead of one (4n-2) system per lam: same numbers, far less work.
  2. A lam grid of width 6/m per 8-point Gauss-Legendre segment, cut at 40/z for a point at depth z (the integrand
     decays as e^(-lam z)); the reference used 3/m up to 30/(0.05 a) for every depth.
  3. The surface (z = 0), which 1-37A's shallow-sublayer rule needs (p. 3.3.63: interpolate between the surface and
     0.2 a): the closed form for a uniform circular load on a half-space of the top layer's E and nu, plus the
     integral of (layered - half-space), which decays fast. Closed form (derived by integrating Boussinesq's point
     load, Pan Table 1.1, over the circle; checked numerically below): under the load eps_zz = -q(1+nu)(1-2nu)/E,
     eps_rr = eps_tt = -q(1+nu)(1-2nu)/(2E); outside eps_zz = 0, eps_rr = -eps_tt = q(1+nu)(1-2nu)a^2/(2Er^2) ...
     see halfspace_surface() for the exact signs.
"""
import math, sys, os
import numpy as np
from scipy.special import j0, j1
sys.argv = [sys.argv[0]]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import loads_chain as R

def mats(E, nu):
    M, Bp, Bm, c11, c12 = R.layer_matrix(E/1e6, nu)
    return M, Bp, Bm, c11, c12

def gram(U):
    """QR of a 4x2 (Gram-Schmidt): Q, R."""
    a, b = U[:, 0], U[:, 1]
    r11 = np.linalg.norm(a); q1 = a/r11
    r12 = q1 @ b; b2 = b - r12*q1; r22 = np.linalg.norm(b2); q2 = b2/r22
    return np.stack([q1, q2], 1), np.array([[r11, r12], [0, r22]])

def solve_recursive(layers, lam, q, a):
    """Per lam: basis T_k (4x2) at the top of each layer, coefficients d_k, from the half-space up (derived)."""
    n = len(layers); ms = [mats(l[1], l[2]) for l in layers]
    h = [l[0] for l in layers[:-1]]
    I = np.eye(4)
    out = []
    for L in lam:
        T = [None]*n; Rk = [None]*n; sc = [0.0]*n
        T[n-1] = ms[n-1][2]                                # bounded: B- at the top of the half-space
        for k in range(n-2, -1, -1):
            M, Bp, Bm = ms[k][:3]
            t = L*h[k]
            # going up by h: exp(-t M) = e^-t (I - t(M-I)) P+ + e^t (I - t(M+I)) P-; times e^-t:
            Pp = Bp @ np.linalg.pinv(np.hstack([Bp, Bm]))[:2]     # projectors onto the two eigenspaces
            Pm = Bm @ np.linalg.pinv(np.hstack([Bp, Bm]))[2:]
            G = math.exp(-2*t)*((I - t*(M - I)) @ Pp) + (I - t*(M + I)) @ Pm
            Q, Rr = gram(G @ T[k+1]); T[k] = Q; Rk[k] = Rr; sc[k] = t
        # surface: rows 3, 4 of T[0] d0 = (-q a J1(lam a)/lam^2, 0)
        A = T[0][2:4, :]; rhs = np.array([-q/1e6*a*j1(L*a)/L**2, 0.0])
        d = [None]*n; d[0] = np.linalg.solve(A, rhs)
        for k in range(n-1):                                # y_top(k) = e^t T[k] d_k ... = e^t Q R d_{k+1}
            d[k+1] = math.exp(-sc[k])*np.linalg.solve(Rk[k], d[k])
        out.append((T, d, ms, h))
    return out

def state_rec(sol, z, zt):
    T, d, ms, h = sol; n = len(ms); I = np.eye(4)
    k = int(np.searchsorted(zt[1:], z, side='left')); k = min(k, n-1)
    return k

def fields_fast(layers, q, a, r, depths, seg=6.0, cut=40.0, lmax=None):
    """eps_zz, eps_rr, eps_tt at each depth and radius, the game's way (vectorised over lam here)."""
    n = len(layers); h = [l[0] for l in layers[:-1]]; zt = np.concatenate([[0.0], np.cumsum(h)])
    ms = [mats(l[1], l[2]) for l in layers]; I = np.eye(4)
    zmin = min(z for z in depths if z > 0)
    lam, wt = R.lam_grid(lmax or cut/zmin, seg)
    N = len(lam)
    # recursion, vectorised over lam
    T = [None]*n; Rk = [None]*n; sc = [None]*n
    T[n-1] = np.broadcast_to(ms[n-1][2], (N, 4, 2)).copy()
    for k in range(n-2, -1, -1):
        M, Bp, Bm = ms[k][:3]; t = lam*h[k]
        PB = np.linalg.inv(np.hstack([Bp, Bm])); Pp = Bp @ PB[:2]; Pm = Bm @ PB[2:]
        G = np.exp(-2*t)[:, None, None]*(I - t[:, None, None]*(M - I)) @ Pp + (I - t[:, None, None]*(M + I)) @ Pm
        U = G @ T[k+1]
        a1 = U[:, :, 0]; r11 = np.linalg.norm(a1, axis=1); q1 = a1/r11[:, None]
        b = U[:, :, 1]; r12 = (q1*b).sum(1); b2 = b - r12[:, None]*q1; r22 = np.linalg.norm(b2, axis=1); q2 = b2/r22[:, None]
        T[k] = np.stack([q1, q2], 2); Rk[k] = (r11, r12, r22); sc[k] = t
    A = T[0][:, 2:4, :]; rhs = np.stack([-q/1e6*a*j1(lam*a)/lam**2, np.zeros(N)], 1)
    d = [None]*n; d[0] = np.linalg.solve(A, rhs[..., None])[..., 0]
    for k in range(n-1):
        r11, r12, r22 = Rk[k]; dk = d[k]
        y2 = dk[:, 1]/r22; y1 = (dk[:, 0] - r12*y2)/r11
        d[k+1] = np.exp(-sc[k])[:, None]*np.stack([y1, y2], 1)
    out = []
    r = np.asarray(r, float)
    for z in depths:
        k = int(np.searchsorted(zt[1:], z, side='left')); k = min(k, n-1)
        M, Bp, Bm, c11, c12 = ms[k]
        if k < n-1:
            s = zt[k+1] - z                       # up from the bottom of layer k
            PB = np.linalg.inv(np.hstack([Bp, Bm])); Pp = Bp @ PB[:2]; Pm = Bm @ PB[2:]
            ls = lam*s
            # y(z) = exp(-ls M) T[k+1] d[k+1]
            E1 = np.exp(-ls)[:, None, None]*((I - ls[:, None, None]*(M - I)) @ Pp)
            E2 = np.exp(ls)[:, None, None]*((I - ls[:, None, None]*(M + I)) @ Pm)
            y = ((E1 + E2) @ T[k+1] @ d[k+1][..., None])[..., 0]
        else:
            s = z - zt[k]; ls = lam*s
            y = ((np.exp(-ls)[:, None, None]*(I + ls[:, None, None]*(M + I)) @ Bm) @ d[k][..., None])[..., 0]
        use = lam <= (cut/z if z > 0 else lam.max())
        L = lam[use]; w = (wt*lam)[use]; yy = y[use]
        lr = np.outer(L, r); J0 = j0(lr); J1 = j1(lr)
        with np.errstate(divide='ignore', invalid='ignore'):
            J1r = np.where(r[None] > 0, J1/r[None], L[:, None]/2)
        ezz = (w[:, None]*(L*(c12*yy[:, 1] + yy[:, 2])/c11)[:, None]*J0).sum(0)
        ett = -(w[:, None]*yy[:, 1:2]*J1r).sum(0)
        err = -(w[:, None]*yy[:, 1:2]*(L[:, None]*J0 - J1r)).sum(0)
        out.append((ezz, err, ett))
    return out

def halfspace_surface(E, nu, q, a, r):
    """Surface strains of a half-space under a uniform circular load (derived from Boussinesq; checked below)."""
    k = q*(1 + nu)*(1 - 2*nu)/E
    r = np.asarray(r, float)
    inside = r < a
    ezz = np.where(inside, -k, 0.0)
    err = np.where(inside, -k/2, k*a*a/(2*np.maximum(r, 1e-12)**2))
    ett = np.where(inside, -k/2, -k*a*a/(2*np.maximum(r, 1e-12)**2))
    return ezz, err, ett

def main():
    q, a = 827.4e3, 0.0877
    # A: closed-form half-space surface against the reference solver near the surface (z = 0.2 mm)
    E, nu = 3e9, 0.35
    st = R.Structure([(None, E, nu)]); lam, wt = R.lam_grid(60000.0, 3.0)
    rr = [0.0, 0.05, 0.15, 0.3]
    ker = R.Kernel(lam, wt, rr); coef = st.solve(lam, q, a)
    uz, szz, ezz, err, ett = ker.fields(st, coef, 0.0002)
    hz, hr, ht = halfspace_surface(E, nu, q, a, rr)
    print("A. half-space surface strains (microstrain): reference solver at 0.2 mm / closed form")
    for i, r_ in enumerate(rr):
        print(f"   r {r_:.2f}: eps_zz {ezz[i]*1e6:8.2f} / {hz[i]*1e6:8.2f}, eps_rr {err[i]*1e6:8.2f} / {hr[i]*1e6:8.2f}, eps_tt {ett[i]*1e6:8.2f} / {ht[i]*1e6:8.2f}")
    # B: the default road's July structure (year 10, median): fast against reference at the depths T4 uses
    p, res, alt = R.fit_mix()
    AP = R.binder_ap(10)
    road = R.Road(3.0, 4.0, 9, 500, mixp=p, AP={**AP, **{y: AP[10] for y in range(11, 21)}}, sample_years=(10,))
    st_, Es = road.structure(10, 6, 2)
    layers = [(h*R.IN, E_, 0.35) for h, E_ in zip(road.hs, Es)] + [(4*R.IN, road.Ebase, 0.35), (None, road.Esub, 0.35)]
    xs = np.array([-0.6, -0.3, -0.1525, -0.05, 0.003, 0.1, 0.25, 0.5]); tires = [-0.1525, 0.1525]
    r = np.abs(np.subtract.outer(np.array(tires), xs)).ravel()
    depths_in = [0.2*0.0877/R.IN, 1.5, 2.5, 3.0 - 1e-4/R.IN, 5.0, 7.0 + 1e-3, 13.0, 26.1, 51.5, 89.6, 96.0]
    depths = [d*R.IN for d in depths_in]
    ref_lam, ref_wt = R.lam_grid(30/(0.05*0.0877), 2.0)
    kref = R.Kernel(ref_lam, ref_wt, r); cref = st_.solve(ref_lam, q, a)
    fast = fields_fast(layers, q, a, r, depths)
    worst = 0.0
    print("B. default road (July, year 10): fast / reference, summed over the dual set, microstrain")
    for z_in, zz, (fz, fr, ft) in zip(depths_in, depths, fast):
        _, _, rz, rr_, rt = kref.fields(st_, cref, zz)
        f = lambda v: v.reshape(2, -1).sum(0)
        a_ = f(fz); b_ = f(rz); c_ = f(fr); d_ = f(rr_)
        scale = max(np.abs(b_).max(), np.abs(d_).max())
        e = max(np.abs(a_ - b_).max(), np.abs(c_ - d_).max())/scale; worst = max(worst, e)
        print(f"   z {z_in:6.2f} in: eps_zz under the duals {a_[4]*1e6:8.2f} / {b_[4]*1e6:8.2f}; eps_xx {c_[2]*1e6:8.2f} / {d_[2]*1e6:8.2f}; worst diff {e*100:.2f} % of peak")
    # C: surface by subtraction against the reference at 0.2 mm (with a very long grid)
    top = layers[0]
    lam2, wt2 = R.lam_grid(60000.0, 3.0); k2 = R.Kernel(lam2, wt2, r); c2 = st_.solve(lam2, q, a)
    _, _, rz, rr_, rt = k2.fields(st_, c2, 0.0002)
    hs = [(None, top[1], top[2])]
    lay_fast = fields_fast(layers, q, a, r, [1e-9], lmax=40/(0.2*0.0877*0.5))[0]
    hs_fast = fields_fast(hs, q, a, r, [1e-9], lmax=40/(0.2*0.0877*0.5))[0]
    cz, cr, ct = halfspace_surface(top[1], top[2], q, a, r)
    sz = cz + lay_fast[0] - hs_fast[0]; sr = cr + lay_fast[1] - hs_fast[1]
    f = lambda v: v.reshape(2, -1).sum(0)
    print("C. surface by subtraction / reference at 0.2 mm with lam to 60000: eps_zz " +
          ", ".join(f"{u*1e6:.1f}/{v*1e6:.1f}" for u, v in zip(f(sz), f(rz))))
    print("   eps_xx " + ", ".join(f"{u*1e6:.1f}/{v*1e6:.1f}" for u, v in zip(f(sr), f(rr_))))
    print(f"   lam points: fast {len(R.lam_grid(40/(0.2*0.0877), 6.0)[0])}, reference {len(ref_lam)}; worst B difference {worst*100:.2f} %")

if __name__ == "__main__":
    main()
