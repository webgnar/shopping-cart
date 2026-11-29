"""THERM (Lytton, Shanmugham & Garrett 1983, TTI 284-4) crack growth, its own equations only: eq. 25 K (inch, psi, deg F),
dc = A dK^n per day (eq. 3), dK = K at the day's minimum air temperature - K at its maximum.
    python3 therm_lytton_1983.py data      (from docs/asphalt_checks/)"""
import csv, math, sys
def ms(E, d):                                   # eqs. 17-21, 10,000 <= E <= 100,000 psi
    e = E / 1000.0
    m1 = 8.8988 + (29.1063 - d) * (1.3573 - 0.01357 * e)
    m2 = 2.0599 - (129.3215 - d) * (0.01687 - 0.000169 * e)
    m3 = 0.8481 + (2.7811 - d) * (0.002738 * e) if d < 4 else 0.8481 - (6.5835 - 4) * (0.12919 - 0.0012919 * e)
    m4 = -0.00157 + (5.0472 - d) * (0.001129 - 0.00001129 * e)
    return m1, m2, m3, m4
def K(TR, c, E, d):                              # eq. 25
    m1, m2, m3, m4 = ms(E, d)
    if TR <= m1: return 0.0
    return (TR - m1) * m2 * c ** (m3 + m4 * TR)
def run(path, d_in, m, c0=0.2, E=100000.0, start="1991-07-01", years=30):
    n = 0.8 * (1 + 1 / m); A = 10 ** (-(n + 0.69) / 0.511)
    rows = [r for r in csv.DictReader(open(path)) if r["DATE"] >= start]
    c = c0; out = []
    for r in rows:
        tmax = float(r["TMAX"]) * 1.8 + 32; tmin = float(r["TMIN"]) * 1.8 + 32
        dK = K(75 - tmin, c, E, d_in) - K(75 - tmax, c, E, d_in)
        if dK > 0: c += A * dK ** n
        if c >= d_in:
            return n, A, r["DATE"], c
        if r["DATE"][5:] == "06-30": out.append((r["DATE"][:4], round(c, 3)))
    return n, A, None, out
for name, f in (("Burlington", "ghcnd_USW00014742_burlington_vt_1991-2020.csv"), ("Minneapolis", "ghcnd_USW00014922_minneapolis_mn_1991-2020.csv")):
    for d in (3.0, 7.9):
        for m in (0.49, 0.506, 0.6):
            res = run(sys.argv[1] + "/" + f, d, m)
            print(name, f"d {d} in, m {m}: n {res[0]:.2f}, A {res[1]:.2e}, through on {res[2]}", "" if res[2] else res[3][:5])
print("K at c = 0.5 in, d = 3 in, E 100,000 psi, TR = 30 / 60 / 90 F:", [round(K(t, 0.5, 1e5, 3.0), 1) for t in (30, 60, 90)])
