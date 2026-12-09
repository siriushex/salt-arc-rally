"""Bake the Gomis Mta track for Godot (assets/gomis/).

Local frame: x = right of the start direction, y = forward (beyond the Mestia seam), z = up,
metres; heights are relative to the seam road level (Godot adds the Mestia base height).
Godot maps local -> world with the seam point and direction of the Mestia road (src/gomis_route.gd).

Outputs:
  assets/gomis/gomis.json     header: grid, road samples, spans, marks, yard, hairpins
  assets/gomis/height.bin     float32 [ny][nx]
  assets/gomis/surf.bin       uint8   [ny][nx]  RallyCourse.Surface
  assets/gomis/near.bin       uint16  [ny][nx]  index of the nearest road sample
Run: /usr/bin/python3 tools/track_v1/bake_godot.py
"""
import json, math, os, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import route

OUT = os.path.join(ROOT, "assets", "gomis")
W = route.W
# Lead-in from the end of the Mestia fields to the foot of the massif: a gentle S through a meadow.
LEAD = [
    ("S", 60, 0, .015, W, "lead asphalt end"),
    ("L", 170, 60, .035, W, "lead bend L"),
    ("S", 50, 0, .06, W, "foot"),
]
# Godot draft (Alex 2026-12-09): steeper switchbacks, the road climbs through the
# cloud layer and comes out above it. Grades per segment, the plan sheet keeps its own.
GRADE = {"start straight": .08, "turn 1 (open right)": .09, "puddle straight": .10, "kink A": .10,
         "brake H1": .07, "H1": .055, "leg 2": .135, "kink B": .11, "brake H2": .07, "H2": .055,
         "leg 3": .135, "into gully": .09, "bridge approach": .03, "out of gully": .10,
         "rockfall straight": .12, "shoulder": .11, "cliff traverse": .12, "brake H3": .07,
         "H3 upper hairpin": .055, "leg 5": .135, "onto ridge": .10, "ridge crest": .05,
         "ridge bend": .07, "village ramp": .10, "village gate": .0}
STEP = 1.25
K_DEFAULT, K_LEAD = .62, .075
STEEP = {"cliff traverse": 1.5, "brake H3": 1.5, "H3 upper hairpin": 1.7, "leg 5": 1.1, "onto ridge": 1.0,
         "ridge crest": 1.05, "ridge bend": 1.0, "village ramp": .9, "village gate": .9}
SURF = dict(SAND=0, WET_SAND=1, WATER=2, ASPHALT=3, GRASS=4, DIRT=5, MUD=6, CORN=7, SNOW=8)
CLOUDS = -19.0


def main():
    t0 = time.time()
    route.START_H = 90.0
    route.SEGS = LEAD + [(a, b, c, GRADE.get(n, g), w, n) for a, b, c, g, w, n in route.SEGS]
    R = route.build()
    P = R["pts"]
    # Mestia asphalt is 9.4 m wide at the seam: narrow smoothly to the dirt road over 70 m.
    for p in P:
        if p["s"] < 70:
            t = p["s"] / 70; t = t * t * (3 - 2 * t)
            p["w"] = 9.4 + (p["w"] - 9.4) * t
    names = [sg[5] for sg in R["segs"]]
    PX = np.array([p["x"] for p in P]); PY = np.array([p["y"] for p in P]); PZ = np.array([p["z"] for p in P])
    PW = np.array([p["w"] for p in P]); PS = np.array([p["s"] for p in P]); PH = np.array([p["h"] for p in P])
    PK = np.array([K_LEAD if names[p["seg"]].startswith("lead") or names[p["seg"]] == "foot" else STEEP.get(names[p["seg"]], K_DEFAULT) for p in P])
    Y = R["yard"]
    h1 = next(h for h in R["hairpins"] if h["name"] == "H1")
    clouds = round(h1["z"] + 2.0, 1)
    lead_len = R["spans"]["foot"][1]
    # grid: wide enough to meet the Mestia terrain (x -340..350) at the seam row
    x0 = min(-340.0, PX.min() - 140); x1 = max(350.0, PX.max() + 140, Y["x"] + 140)
    y0 = 0.0; y1 = max(PY.max(), Y["y"]) + 170
    gx = np.arange(x0, x1 + STEP, STEP); gy = np.arange(y0, y1 + STEP, STEP)
    X, Yg = np.meshgrid(gx, gy)
    ny, nx = X.shape
    print("grid", nx, ny, nx * ny)
    sub = np.arange(0, len(PX), 2)
    rx, ry, rz, rw, rk, rs = PX[sub], PY[sub], PZ[sub], PW[sub], PK[sub], PS[sub]
    KUP = 1.2  # the bank above any road sample rises no steeper than this (no canyon walls)
    up = np.full(X.shape, 1e9)
    env = np.full(X.shape, -80.0); dmin = np.full(X.shape, 1e9); zr = np.zeros(X.shape); wr = np.zeros(X.shape)
    sn = np.zeros(X.shape); kn = np.zeros(X.shape); ax = np.zeros(X.shape); ay = np.zeros(X.shape); near = np.zeros(X.shape, np.int32)
    for j, i in enumerate(sub):
        d = np.hypot(X - rx[j], Yg - ry[j])
        env = np.maximum(env, rz[j] - rk[j] * np.maximum(0, d - rw[j] / 2 - .6))
        up = np.minimum(up, rz[j] + KUP * np.maximum(0, d - rw[j] / 2 - .6))
        m = d < dmin
        dmin[m] = d[m]; zr[m] = rz[j]; wr[m] = rw[j]; sn[m] = rs[j]; kn[m] = rk[j]; ax[m] = rx[j]; ay[m] = ry[j]; near[m] = i
    d2 = np.full(X.shape, 1e9); z2 = np.zeros(X.shape)
    for j in range(len(rx)):
        d = np.hypot(X - rx[j], Yg - ry[j])
        opp = ((ax - X) * (rx[j] - X) + (ay - Yg) * (ry[j] - Yg)) < -0.3 * dmin * d
        m = (d < d2) & (np.abs(rs[j] - sn) > 45) & opp
        d2[m] = d[m]; z2[m] = rz[j]
    print("envelope", round(time.time() - t0, 1), "s")
    between = d2 < 95
    interp = (zr * d2 + z2 * dmin) / (dmin + d2 + 1e-6)
    fall = zr - kn * np.maximum(0, dmin - wr / 2 - .6)
    Z = np.where(between, interp, np.maximum(env, fall))
    Z = np.minimum(Z, up)
    # summit plateau + knoll behind the warehouse
    hy = math.radians(Y["h"])
    dy = np.hypot(X - Y["x"], Yg - Y["y"])
    Z = np.maximum(Z, Y["z"] - .9 * np.maximum(0, dy - Y["r"] - 2))
    kx, ky = Y["x"] + 42 * math.cos(hy + .5), Y["y"] + 42 * math.sin(hy + .5)
    Z = np.maximum(Z, Y["z"] + 16 - 1.1 * np.hypot(X - kx, Yg - ky))
    # rocky peaks above the summit village and the ridge (seen from the whole climb)
    # Only the shoulders are terrain; the crags on top are faceted meshes (GomisLand._crags).
    peaks = []
    for ang, dist, top, k in ((.5, 75, 46, 1.5), (2.3, 100, 62, 1.6), (-1.9, 125, 38, 1.4)):
        # keep the crag and its satellites clear of every road leg (>= 75 m)
        while True:
            px, py = Y["x"] + dist * math.cos(hy + ang), Y["y"] + dist * math.sin(hy + ang)
            if np.min(np.hypot(PX - px, PY - py)) >= 75 or dist > 400: break
            dist += 5
        dpk = np.hypot(X - px, Yg - py)
        Z = np.maximum(Z, Y["z"] + top * .45 - k * .8 * dpk - 3 * np.sin(np.arctan2(Yg - py, X - px) * 5 + top) * np.clip(dpk / 40, 0, 1))
        print("peak", round(dist), "m from the yard, road clearance", round(float(np.min(np.hypot(PX - px, PY - py)))))
        peaks.append(dict(x=px, y=py, top=Y["z"] + top + 14, base=Y["z"] + top * .45 - 6))
    Z = np.minimum(Z, np.maximum(up, Y["z"] - .9 * np.maximum(0, dy - Y["r"] - 2)))
    # natural noise away from the road
    nz = 1.3 * np.sin(X * .045 + 1.3) * np.cos(Yg * .038 - .4) + .8 * np.sin(X * .11 + Yg * .07 + 2.1) + .4 * np.sin(Yg * .21 - X * .05)
    fade = np.clip((dmin - wr / 2 - 5) / 18, 0, 1) * np.clip((dy - Y["r"] - 4) / 10, 0, 1)
    Z = Z + nz * fade * 1.4
    # carve the road: flat across, cut slope 1:0.6 above, verge
    half = wr / 2
    inside = dmin <= half + .4
    nearr = (dmin < half + 14) & ~inside
    Z = np.where(nearr, np.minimum(Z, zr + 1.6 * (dmin - half - .4)), Z)
    Z = np.where(inside, zr, Z)
    Z = np.where(dy <= Y["r"], Y["z"], Z)
    surf = np.where(inside, SURF["DIRT"], SURF["GRASS"]).astype(np.uint8)
    surf[dy <= Y["r"]] = SURF["DIRT"]
    # lead-in: asphalt for the first 40 m (end of the Mestia road)
    surf[inside & (sn < 40)] = SURF["ASPHALT"]
    # obstacles ----------------------------------------------------------------
    marks = {m["label"].split()[0]: m for m in R["marks"]}
    lat = np.zeros(X.shape)   # signed lateral offset (right +) from the nearest sample
    hh = np.radians(PH[near]); fx, fy = np.cos(hh), np.sin(hh)
    lat = (X - PX[near]) * fy - (Yg - PY[near]) * fx
    s_at = PS[near]
    def on_span(s0, s1, pad=0.0): return (s_at >= s0 - pad) & (s_at <= s1 + pad)
    # O1 puddle: right half, 16 m, -8 cm, MUD
    o1 = marks["О1"]; pm = inside & on_span(o1["s"] - 8, o1["s"] + 8) & (lat > -.2) & (lat < 3.0)
    Z[pm] -= .08 * np.clip(1 - np.abs(lat[pm] - 1.4) / 1.6, 0, 1); surf[pm] = SURF["MUD"]
    # O2 bridge: stream gully across the road (deck is a separate body in Godot)
    o2 = marks["О2"]; ds = np.abs(s_at - o2["s"])
    gully = (ds < 6.5) & (dmin < 70)
    depth = 2.2 * np.clip(1 - ds / 6.5, 0, 1) ** .6
    Z = np.where(gully, Z - depth, Z)
    surf[gully & (ds < 3.5)] = SURF["WET_SAND"]
    # O3 rockfall: boulders are bodies; ground under them gravelly dirt
    # O4 washboard on the ridge: 7 cm ripples, period 3.75 m, 30 m long
    o4 = marks["О4"]; wb = inside & (np.abs(s_at - o4["s"]) < 15)
    Z[wb] += .07 * np.sin((s_at[wb] - o4["s"]) * 2 * math.pi / 3.75) * np.clip(1 - (np.abs(s_at[wb] - o4["s"]) - 12) / 3, 0, 1)
    # rock slabs on steep faces (hard ground)
    gzy, gzx = np.gradient(Z, STEP)
    slope = np.hypot(gzx, gzy)
    surf[(slope > 1.35) & ~inside] = SURF["ASPHALT"]
    Z = np.maximum(Z, -80.0)
    os.makedirs(OUT, exist_ok=True)
    Z.astype(np.float32).tofile(os.path.join(OUT, "height.bin"))
    surf.tofile(os.path.join(OUT, "surf.bin"))
    near.astype(np.uint16).tofile(os.path.join(OUT, "near.bin"))
    gzy, gzx = np.gradient(Z, STEP)
    attr = np.stack([lat, PW[near] / 2, np.hypot(gzx, gzy)], -1).astype(np.float32)
    attr.tofile(os.path.join(OUT, "attr.bin"))  # [ny][nx][lateral, half width, slope]
    hdr = dict(nx=int(nx), ny=int(ny), x0=float(x0), y0=float(y0), step=STEP, clouds=clouds, lead=float(lead_len),
               total=float(R["total"]), peaks=peaks, spans=R["spans"], marks=R["marks"], yard=Y, hairpins=R["hairpins"],
               s=[round(float(v), 3) for v in PS], x=[round(float(v), 3) for v in PX], y=[round(float(v), 3) for v in PY],
               z=[round(float(v), 3) for v in PZ], h=[round(float(v), 3) for v in PH], w=[round(float(v), 2) for v in PW])
    json.dump(hdr, open(os.path.join(OUT, "gomis.json"), "w"), ensure_ascii=False)
    print("baked", OUT, "clouds", clouds, "rise", round(float(PZ.max()), 1), "lead", lead_len, "total", R["total"], "z range", float(Z.min()), float(Z.max()), round(time.time() - t0, 1), "s")


if __name__ == "__main__":
    main()
