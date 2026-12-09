"""Gomis Mta track v1 — route geometry, terrain envelope and design checks.

Single source of truth for the plan (A) and game-camera views (B–D).
Units: metres. x east, y north, z up. Pickup = src/cybertruck.tres
(body 2.01 x 5.59, wheelbase 3.78, track 1.86, steer 38 deg at low speed).

Run:  /usr/bin/python3 tools/track_v1/route.py  -> docs/track_v1/route.json + checks.txt
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "docs", "track_v1")

# --- pickup (from src/cybertruck.tres) -------------------------------------
CAR_L, CAR_W, WB, TRACK, STEER_MAX = 5.59, 2.01, 3.78, 1.86, 38.0
OVERHANG = (CAR_L - WB) / 2  # ~0.9 m front/rear (hypothesis: body centred on axles)

# --- route as turtle segments ---------------------------------------------
# (kind, a, b, grade, width, name)
#  kind S: straight length a.  kind R/L: arc radius a, angle b deg (right/left)
START_H = 170.0  # plan sheet frame; the Godot bake uses 90 (forward = +y)
W = 6.0     # base road width = 3 car widths
WH = 9.5    # hairpin width
SEGS = [
    # south face of the massif, uphill = north; ridge on top runs west->east to the summit village
    ("S", 70, 0, .04, W, "start straight"),
    ("R", 40, 25, .06, W, "turn 1 (open right)"),
    ("S", 75, 0, .08, W, "puddle straight"),
    ("L", 55, 15, .07, W, "kink A"),
    ("S", 30, 0, .05, W, "brake H1"),
    ("R", 11, 160, .03, WH, "H1"),
    ("S", 100, 0, .09, W, "leg 2"),
    ("L", 45, 20, .07, W, "kink B"),
    ("S", 30, 0, .05, W, "brake H2"),
    ("L", 11, 150, .03, WH, "H2"),
    ("S", 90, 0, .09, W, "leg 3"),
    ("L", 60, 25, .05, W, "into gully"),
    ("S", 30, 0, .02, W, "bridge approach"),
    ("R", 50, 45, .06, W, "out of gully"),
    ("S", 70, 0, .085, W, "rockfall straight"),
    ("R", 70, 50, .07, W, "shoulder"),
    ("S", 60, 0, .08, W, "cliff traverse"),
    ("S", 30, 0, .04, W + 1.0, "brake H3"),
    ("R", 12, 170, .03, WH + 0.5, "H3 upper hairpin"),
    ("S", 55, 0, .09, W, "leg 5"),
    ("L", 60, 70, .06, W, "onto ridge"),
    ("S", 160, 0, .03, W, "ridge crest"),
    ("R", 80, 20, .04, W, "ridge bend"),
    ("S", 45, 0, .07, W, "village ramp"),
    ("S", 24, 0, .0, W, "village gate"),
]

# Named points of interest at route distance s (m) and lateral offset (+ right of travel)
POI = []  # filled after sampling


def sample(step=1.0):
    x, y, z, h = 0.0, 0.0, 0.0, START_H  # heading deg (math); start going west, slope rises to the north (right)
    pts = [dict(s=0.0, x=x, y=y, z=z, h=h, w=SEGS[0][4], seg=0, curv=0.0)]
    s = 0.0
    for i, (k, a, b, g, w, name) in enumerate(SEGS):
        if k == "S":
            n = max(1, int(round(a / step)))
            for _ in range(n):
                d = a / n
                x += d * math.cos(math.radians(h)); y += d * math.sin(math.radians(h))
                z += d * g; s += d
                pts.append(dict(s=s, x=x, y=y, z=z, h=h, w=w, seg=i, curv=0.0))
        else:
            R, ang = a, b
            sign = -1 if k == "R" else 1
            L = R * math.radians(ang)
            n = max(2, int(round(L / step)))
            # centre of turn
            hc = math.radians(h + sign * 90)
            cx, cy = x + R * math.cos(hc), y + R * math.sin(hc)
            a0 = math.atan2(y - cy, x - cx)
            for j in range(1, n + 1):
                t = j / n
                aa = a0 + sign * math.radians(ang) * t
                x, y = cx + R * math.cos(aa), cy + R * math.sin(aa)
                hh = h + sign * ang * t
                z += (L / n) * g; s += L / n
                pts.append(dict(s=s, x=x, y=y, z=z, h=hh, w=w, seg=i, curv=sign / R))
            h += sign * ang
    # smooth width transitions (15 m) and grade (z) a little
    ws = [p["w"] for p in pts]
    for i, p in enumerate(pts):
        lo, hi = max(0, i - 12), min(len(pts), i + 13)
        p["w"] = max(ws[lo:hi]) if any(ws[j] > W for j in range(lo, hi)) else ws[i]
    return pts


def at(pts, s):
    for p in pts:
        if p["s"] >= s:
            return p
    return pts[-1]


def lateral(p, off):
    """point offset to the right (+) of travel direction."""
    hr = math.radians(p["h"] - 90)
    return p["x"] + off * math.cos(hr), p["y"] + off * math.sin(hr)


def seg_range(pts, idx):
    ss = [p["s"] for p in pts if p["seg"] == idx]
    return ss[0], ss[-1]


def build():
    pts = sample()
    S = {name: seg_range(pts, i) for i, (*_, name) in enumerate(SEGS)}
    total = pts[-1]["s"]
    end = pts[-1]
    # village plateau beyond the gate: yard centre 26 m ahead along final heading
    hr = math.radians(end["h"])
    yard = dict(x=end["x"] + 27 * math.cos(hr), y=end["y"] + 27 * math.sin(hr), z=end["z"], r=26.0, h=end["h"],
                loop_r=11.0, loop_w=7.0, island_r=5.5, island=[0.0, -3.0], zone=[11.0, 0.0, 9.0, 6.0], warehouse=[22.0, 0.0, 12.0, 15.0])

    def ev(name, frac=.5):
        a, b = S[name]; return a + (b - a) * frac

    marks = []
    def m(kind, s, off=0.0, label="", **kw):
        p = at(pts, s); x, y = lateral(p, off)
        marks.append(dict(kind=kind, s=round(s, 1), off=off, x=x, y=y, z=p["z"], h=p["h"], label=label, **kw))

    # landmarks (visible from road)
    m("landmark", S["start straight"][0] + 4, -9, "1 Старт: навес с ящиками")
    m("landmark", ev("turn 1 (open right)", .35), 7.5, "2 Красная бочка-указатель")
    m("landmark", ev("H1", .5), -16, "3 Одинокая сосна на выступе")
    m("landmark", ev("leg 3", .6), 13, "4 Каменный кош пастуха")
    m("landmark", ev("bridge approach", .5), 0, "5 Мостик через ручей")
    m("landmark", ev("H3 upper hairpin", .5), -18, "6 Скала-зуб над облаками")
    m("landmark", ev("ridge crest", .45), 9, "7 Ветряк-насос на гребне")
    # obstacles (laconic: one per stretch)
    m("obstacle", ev("puddle straight", .55), 1.4, "О1 Лужа-колея (правая половина)", length=16, width=3.2)
    m("obstacle", ev("bridge approach", .5), 0, "О2 Мостик 4,4 м, без бортов", length=12, width=4.4)
    m("obstacle", ev("rockfall straight", .5), 2.0, "О3 Осыпь справа: свободно 4 м у скалы", length=14, width=2.0)
    m("obstacle", ev("ridge crest", .25), 0, "О4 Гребёнка 6 см на гребне", length=30, width=6)
    m("obstacle", pts[-1]["s"] - 4, 0, "О5 Ворота 5,4 м в свету, перекладина 4,4 м", length=2, width=5.4)
    # brake markers: 3 posts with stripes before each hairpin
    # review fix: loose dirt a=3 m/s2, touch reaction 0.8-1.0 s -> 29-32 m; boards at 35/22/10 m
    def brake_s(name, v_in, v_turn=5.0, a=3.0, react=0.9):
        a0, _ = S[name]
        d = v_in * react + (v_in ** 2 - v_turn ** 2) / (2 * a)
        d = max(35.0, math.ceil(d))
        return a0 - d, d
    for hp, vin in (("H1", 12.0), ("H2", 12.0), ("H3 upper hairpin", 12.0)):
        sb, d = brake_s(hp, vin)
        m("brake", sb, 3.6, f"Тормоз {hp.split()[0]}: доски за 35/22/10 м", dist=round(d, 1))
    sb = pts[-1]["s"] - 4 - 30
    m("brake", sb, 3.6, "Сбавить у ворот посёлка (30 м)", dist=30)
    # hairpin apex info
    hp = []
    for name in ("H1", "H2", "H3 upper hairpin"):
        a, b = S[name]
        i = [k for k, sg in enumerate(SEGS) if sg[5] == name][0]
        hp.append(dict(name=name.split()[0], s_in=round(a, 1), s_out=round(b, 1), R=SEGS[i][1], ang=SEGS[i][2],
                       w=SEGS[i][4], dir=SEGS[i][0], z=at(pts, (a + b) / 2)["z"]))
    return dict(pts=pts, segs=[list(sg) for sg in SEGS], spans={k: [round(a, 1), round(b, 1)] for k, (a, b) in S.items()},
                total=round(total, 1), yard=yard, marks=marks, hairpins=hp)


def checks(R):
    pts = R["pts"]
    out = []
    pr = out.append
    pr(f"Длина маршрута: {R['total']:.0f} м, подъём {pts[-1]['z']:.1f} м (средний уклон {100*pts[-1]['z']/R['total']:.1f}%)")
    rmin_axle = WB / math.tan(math.radians(STEER_MAX))
    outer = math.hypot(rmin_axle + CAR_W / 2, WB + OVERHANG)
    inner = rmin_axle - CAR_W / 2
    pr(f"Пикап: мин. радиус задней оси {rmin_axle:.2f} м; габаритный коридор на полном руле {inner:.2f}..{outer:.2f} м "
       f"(ширина заметания {outer-inner:.2f} м = {(outer-inner)/CAR_W:.1f} W)")
    for h in R["hairpins"]:
        Rc, w = h["R"], h["w"]
        rin, rout = Rc - w / 2, Rc + w / 2
        steer = math.degrees(math.atan(WB / Rc))
        # tightest legal line: inner body side on inner edge
        r_axle_min = rin + CAR_W / 2
        # widest: outer front corner on outer edge
        r_axle_max = math.sqrt(max(0, rout ** 2 - (WB + OVERHANG) ** 2)) - CAR_W / 2
        ok = r_axle_min >= rmin_axle - 1e-6 or r_axle_max >= rmin_axle
        pr(f"{h['name']}: R осевой {Rc} м, ширина {w} м ({w/CAR_W:.1f} W), кромки {rin:.1f}..{rout:.1f} м, руль по оси {steer:.0f}°; "
           f"проходимые радиусы задней оси {max(r_axle_min, rmin_axle):.1f}..{r_axle_max:.1f} м -> "
           f"{'БЕЗ заднего хода' if ok and r_axle_max > max(r_axle_min, rmin_axle) else 'НУЖЕН задний ход'}; "
           f"скорость при μ0,55 ≈ {math.sqrt(.55*9.81*Rc)*3.6:.0f} км/ч")
    # grades
    gmax = max(sg[3] for sg in R["segs"])
    pr(f"Макс. продольный уклон {gmax*100:.1f}%, в шпильках {min(h['ang'] and 3 for h in R['hairpins'])}%")
    # leg separation: min plan distance between points >60 m apart along s, and z diff
    worst = []
    P = pts[::3]
    for i, p in enumerate(P):
        best = None
        for q in P:
            if abs(q["s"] - p["s"]) < 70:
                continue
            d = math.hypot(p["x"] - q["x"], p["y"] - q["y"])
            if best is None or d < best[0]:
                best = (d, q)
        if best:
            worst.append((best[0], p["s"], best[1]["s"], abs(best[1]["z"] - p["z"])))
    worst.sort()
    seen = []
    for d, s1, s2, dz in worst:
        if any(abs(s1 - a) < 40 for a in seen):
            continue
        seen.append(s1)
        pr(f"Сближение веток: s={s1:.0f} и s={s2:.0f} — {d:.1f} м в плане, Δz {dz:.1f} м, откос {dz/max(1,d-6):.2f}")
        if len(seen) >= 5:
            break
    for mk in R["marks"]:
        if mk["kind"] == "brake":
            pr(f"{mk['label']} @ s={mk['s']}")
    return out


if __name__ == "__main__":
    R = build()
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "route.json"), "w") as f:
        json.dump(R, f, ensure_ascii=False)
    c = checks(R)
    with open(os.path.join(OUT, "checks.txt"), "w") as f:
        f.write("\n".join(c) + "\n")
    print("\n".join(c))
    print({k: v for k, v in R["spans"].items()})
