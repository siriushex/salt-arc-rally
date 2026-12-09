"""Compose the A–D sheet for the Gomis Mta track v1.
Run: /usr/bin/python3 tools/track_v1/sheet.py  -> docs/track_v1/SHEET_v1.jpg
Inputs: docs/track_v1/blockout/{A_top,B,C2,D}.png, meta.json; docs/track_v1/paint/{B,C,D}.png (preferred); route.json
"""
import json, math, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
D = os.path.join(ROOT, "docs", "track_v1")
R = json.load(open(os.path.join(D, "route.json")))
M = json.load(open(os.path.join(D, "blockout", "meta.json")))
FONT = "/Library/Fonts/Arial Unicode.ttf"
BOLD = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
def F(n, b=False): return ImageFont.truetype(BOLD if b else FONT, n)

PTS = R["pts"]; SP = R["spans"]; Y = R["yard"]
A = M["meta"]["A"]
def wpx(x, y):  # world -> A_top full-res px
    k = A["res"][0] / A["scale"]
    return (A["res"][0] / 2 + (x - A["cx"]) * k, A["res"][1] / 2 - (y - A["cy"]) * k)
PXM = A["res"][0] / A["scale"]   # px per metre on A_top

def at(s):
    for p in PTS:
        if p["s"] >= s: return p
    return PTS[-1]

def pill(d, xy, text, f, fill=(30, 26, 40, 215), fg=(255, 255, 255), anchor="mm", pad=8):
    l, t, r, b = d.textbbox(xy, text, font=f, anchor=anchor)
    d.rounded_rectangle((l - pad, t - pad * .6, r + pad, b + pad * .6), radius=int(pad * 1.2), fill=fill)
    d.text(xy, text, font=f, fill=fg, anchor=anchor)
    return (l - pad, t - pad, r + pad, b + pad)

def callout(d, pt, lab_xy, text, f, col=(255, 214, 120)):
    d.line([pt, lab_xy], fill=(255, 255, 255, 230), width=3)
    d.ellipse((pt[0] - 7, pt[1] - 7, pt[0] + 7, pt[1] + 7), fill=col, outline=(30, 26, 40), width=2)
    pill(d, lab_xy, text, f)

def arrow_head(d, p, h_deg, size, fill, outline=(30, 26, 40)):
    h = math.radians(h_deg)
    f = (math.cos(h), -math.sin(h)); r = (math.sin(h), math.cos(h))  # screen coords (y down)
    tip = (p[0] + f[0] * size, p[1] + f[1] * size)
    a = (p[0] - f[0] * size * .6 + r[0] * size * .7, p[1] - f[1] * size * .6 + r[1] * size * .7)
    b = (p[0] - f[0] * size * .6 - r[0] * size * .7, p[1] - f[1] * size * .6 - r[1] * size * .7)
    d.polygon([tip, a, b], fill=fill, outline=outline, width=3)

# ---------------------------------------------------------------- panel A (plan)
def panel_a():
    im = Image.open(os.path.join(D, "blockout", "A_top.png")).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    # ridge highlight
    a, b = SP["ridge crest"]
    line = [wpx(p["x"], p["y"]) for p in PTS if a <= p["s"] <= b]
    d.line(line, fill=(120, 220, 255, 110), width=int(16 * PXM / 3.94 * 1.0) + 22)
    # route centre dashes
    for i in range(0, len(PTS) - 6, 8):
        d.line([wpx(PTS[i]["x"], PTS[i]["y"]), wpx(PTS[i + 4]["x"], PTS[i + 4]["y"])], fill=(255, 250, 235, 230), width=4)
    # direction arrows
    for s in range(40, int(R["total"]), 85):
        p = at(s); arrow_head(d, wpx(p["x"], p["y"]), p["h"], 16, (255, 255, 255, 255))
    # brake boards (35/22/10 m before entry)
    for mk in R["marks"]:
        if mk["kind"] != "brake": continue
        ent = mk["s"] + mk["dist"]
        for k, before in enumerate((35, 22, 10) if mk["dist"] >= 35 else (30, 18, 8)):
            p = at(ent - before); hr = math.radians(p["h"] - 90); w = p["w"] / 2 + 2.5
            p1 = wpx(p["x"] - w * math.cos(hr), p["y"] - w * math.sin(hr)); p2 = wpx(p["x"] + w * math.cos(hr), p["y"] + w * math.sin(hr))
            d.line([p1, p2], fill=(255, 150, 30, 255), width=7 - k)
        p = at(ent - 35); q = wpx(p["x"], p["y"])
        hr = math.radians(p["h"] - 90)
        lab = wpx(p["x"] + 22 * math.cos(hr), p["y"] + 22 * math.sin(hr))
        d.ellipse((lab[0] - 17, lab[1] - 17, lab[0] + 17, lab[1] + 17), fill=(255, 150, 30, 255), outline=(30, 26, 40), width=3)
        d.text(lab, "Т", font=F(26, True), fill=(30, 26, 40), anchor="mm")
    # hairpins
    for h, off in zip(R["hairpins"], (-38, 40, -40)):
        if h['name'] == 'H3': off = 0
        p = at((h["s_in"] + h["s_out"]) / 2); hr = math.radians(p["h"] - 90)
        side = -1 if h["dir"] == "R" else 1
        dist_ = 30 if h['name'] != 'H3' else -34
        q = wpx(p["x"] + side * dist_ * math.cos(hr), p["y"] + side * dist_ * math.sin(hr) - (40 if h['name'] == 'H3' else 0))
        pill(d, q, f"{h['name']} · R{h['R']:g} · {str(h['w']).replace('.', ',')} м · {h['ang']}°", F(34, True), fill=(160, 40, 30, 230))
    # landmarks + obstacles
    for mk in R["marks"]:
        q = wpx(mk["x"], mk["y"])
        if mk["kind"] == "landmark":
            n = mk["label"].split()[0]
            d.ellipse((q[0] - 25, q[1] - 25, q[0] + 25, q[1] + 25), fill=(255, 205, 70, 255), outline=(30, 26, 40), width=3)
            d.text(q, n, font=F(32, True), fill=(30, 26, 40), anchor="mm")
        elif mk["kind"] == "obstacle":
            n = mk["label"].split()[0]
            hr = math.radians(mk["h"] - 90); o = 16
            q2 = wpx(mk["x"] + o * math.cos(hr), mk["y"] + o * math.sin(hr))
            d.line([q, q2], fill=(230, 60, 50, 255), width=3)
            pill(d, q2, n, F(32, True), fill=(220, 55, 45, 240))
    # start
    p = PTS[0]; q = wpx(p["x"], p["y"])
    pill(d, (q[0] + 10, q[1] + 50), "СТАРТ", F(34, True), fill=(40, 140, 70, 240))
    # s ticks
    for s in range(200, int(R["total"]), 200):
        p = at(s); hr = math.radians(p["h"] - 90)
        q = wpx(p["x"] - 13 * math.cos(hr), p["y"] - 13 * math.sin(hr))
        pill(d, q, f"{s} м", F(26), fill=(255, 255, 255, 200), fg=(40, 36, 50), pad=5)
    # ridge label
    p = at((a + b) / 2 + 30); q = wpx(p["x"], p["y"] + 26)
    pill(d, q, "открытый гребень 160 м · обрыв с двух сторон", F(30), fill=(25, 90, 120, 225))
    # cameras
    for key, letter in (("B", "B"), ("C2", "C"), ("D", "D")):
        mm = M["meta"][key]; e = mm["eye"]; f = mm["fwd"]
        hdg = math.atan2(f[1], f[0]); L = 48
        p0 = wpx(e[0], e[1])
        hf = math.radians(47)
        p1 = wpx(e[0] + L * math.cos(hdg + hf), e[1] + L * math.sin(hdg + hf)); p2 = wpx(e[0] + L * math.cos(hdg - hf), e[1] + L * math.sin(hdg - hf))
        d.polygon([p0, p1, p2], fill=(255, 255, 255, 70), outline=(255, 255, 255, 230), width=3)
        d.ellipse((p0[0] - 22, p0[1] - 22, p0[0] + 22, p0[1] + 22), fill=(40, 34, 60, 245), outline=(255, 255, 255), width=3)
        d.text(p0, letter, font=F(26, True), fill=(255, 255, 255), anchor="mm")
    # north + scale
    W_, H_ = im.size
    nx, ny = 70, 90
    d.polygon([(nx, ny - 40), (nx - 16, ny + 6), (nx + 16, ny + 6)], fill=(255, 255, 255, 240), outline=(30, 26, 40), width=3)
    d.text((nx, ny + 28), "С", font=F(26, True), fill=(255, 255, 255), anchor="mm", stroke_width=3, stroke_fill=(30, 26, 40))
    x0, y0 = 60, H_ - 60; L = 100 * PXM
    d.rectangle((x0 - 8, y0 - 34, x0 + L + 70, y0 + 16), fill=(255, 255, 255, 210))
    d.line([(x0, y0), (x0 + L, y0)], fill=(30, 26, 40), width=6)
    for t in (0, .5, 1): d.line([(x0 + L * t, y0 - 12), (x0 + L * t, y0 + 6)], fill=(30, 26, 40), width=4)
    d.text((x0 + L + 10, y0 - 4), "100 м", font=F(22, True), fill=(30, 26, 40), anchor="lm")
    d.text((x0, y0 - 22), "0", font=F(18), fill=(30, 26, 40), anchor="mm")
    # yard outline on the plan
    q = wpx(Y["x"], Y["y"]); r = Y["r"] * PXM
    d.ellipse((q[0] - r, q[1] - r, q[0] + r, q[1] + r), outline=(255, 205, 70, 255), width=4)
    plan = Image.alpha_composite(im, ov).convert("RGB")
    # crop to content & fit 1108x900
    plan = plan.resize((1108, 900), Image.LANCZOS)
    # --- village inset from the full-res A_top
    full = Image.open(os.path.join(D, "blockout", "A_top.png")).convert("RGBA")
    c = wpx(Y["x"], Y["y"]); rr = 36 * PXM
    crop = full.crop((int(c[0] - rr), int(c[1] - rr), int(c[0] + rr), int(c[1] + rr))).resize((480, 480), Image.LANCZOS)
    k = 480 / (2 * rr)
    def yp(a_, b_):
        h = math.radians(Y["h"]); fw = (math.cos(h), math.sin(h)); rt = (math.sin(h), -math.cos(h))
        x = Y["x"] + fw[0] * a_ + rt[0] * b_; y = Y["y"] + fw[1] * a_ + rt[1] * b_
        p = wpx(x, y); return ((p[0] - (c[0] - rr)) * k, (p[1] - (c[1] - rr)) * k)
    ov2 = Image.new("RGBA", crop.size, (0, 0, 0, 0)); e = ImageDraw.Draw(ov2)
    ia, ib = Y["island"]
    # loop centreline with arrows (enter, keep the island on the left)
    ring = [yp(ia + Y["loop_r"] * math.cos(t / 40 * 2 * math.pi), ib + Y["loop_r"] * math.sin(t / 40 * 2 * math.pi)) for t in range(41)]
    e.line(ring, fill=(255, 255, 255, 235), width=5)
    for t in range(0, 40, 8):   # counter-clockwise in (a,b) frame == island on the left of the driver
        a1 = t / 40 * 2 * math.pi
        p_ = yp(ia + Y["loop_r"] * math.cos(a1), ib + Y["loop_r"] * math.sin(a1))
        p2 = yp(ia + Y["loop_r"] * math.cos(a1 + .2), ib + Y["loop_r"] * math.sin(a1 + .2))
        hd = math.degrees(math.atan2(-(p2[1] - p_[1]), p2[0] - p_[0]))
        arrow_head(e, p_, hd, 13, (255, 255, 255, 255))
    # entry / exit
    e.line([yp(-36, -1.5), yp(-Y["r"] + 2, -1.5)], fill=(120, 230, 120, 255), width=5)
    e.line([yp(-Y["r"] + 2, 1.5), yp(-36, 1.5)], fill=(255, 140, 120, 255), width=5)
    za, zb, zl, zw = Y["zone"]
    poly = [yp(za - zw / 2, zb - zl / 2), yp(za - zw / 2, zb + zl / 2), yp(za + zw / 2, zb + zl / 2), yp(za + zw / 2, zb - zl / 2)]
    e.polygon(poly, outline=(255, 200, 60, 255), width=5)
    f2 = F(17, True)
    pill(e, yp(za, zb - 13), "зона 9×6 м · стоп боком к рампе", f2, fill=(150, 100, 10, 235))
    pill(e, yp(ia - 3, ib - 19), "кольцо R11 · полоса 7 м", f2)
    pill(e, yp(Y["warehouse"][0] + 4, 0), "склад + фонарь", f2, fill=(120, 60, 20, 235))
    pill(e, yp(-31, -9), "въезд", F(16, True), fill=(40, 120, 50, 235)); pill(e, yp(-31, 9), "выезд", F(16, True), fill=(160, 60, 50, 235))
    pill(e, yp(-Y["r"] - 4, 0), "ворота 5,4 м", F(16, True))
    inset = Image.alpha_composite(crop, ov2).convert("RGB")
    P = Image.new("RGB", (1600, 900), (246, 240, 230)); P.paste(plan, (0, 0)); P.paste(inset, (1114, 6))
    g = ImageDraw.Draw(P)
    g.rectangle((1114, 6, 1594, 486), outline=(60, 50, 70), width=3)
    g.text((1124, 14), "Двор на вершине (×3)", font=F(20, True), fill=(255, 255, 255), stroke_width=3, stroke_fill=(30, 26, 40))
    legend = [
        ("→", "направление движения, пунктир — ось"),
        ("Т", "тормозные доски за 35 / 22 / 10 м до шпильки"),
        ("H", "шпильки: R по оси · ширина · угол"),
        ("1", "старт-навес  2 бочка-указатель  3 сосна"),
        ("", "4 кош пастуха  5 мостик  6 скала-зуб"),
        ("", "7 ветряк на гребне   ★ фонарь склада"),
        ("О", "О1 лужа · О2 мостик 4,4 м · О3 осыпь"),
        ("", "О4 гребёнка · О5 ворота 5,4 м"),
        ("▲", "B / C / D — камера игры (FOV 65°)"),
        ("", f"Длина {R['total']:.0f} м · подъём {PTS[-1]['z']:.0f} м · ср. 6 %"),
        ("", "облака на −19 м, ниже старта"),
    ]
    y = 500
    for sym, txt in legend:
        if sym: g.text((1130, y), sym, font=F(22, True), fill=(160, 40, 30))
        g.text((1162, y), txt, font=F(19), fill=(40, 34, 50)); y += 34
    return P

# ---------------------------------------------------------------- B / C / D
def frame_img(key, paint):
    p = os.path.join(D, "paint", paint)
    src = p if os.path.exists(p) else os.path.join(D, "blockout", key + ".png")
    return Image.open(src).convert("RGBA").resize((1600, 900), Image.LANCZOS), src

def panel_b():
    im, src = frame_img("B", "B.png"); ov = Image.new("RGBA", im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    pt = M["meta"]["B"]["pts"]; f = F(24, True)
    callout(d, pt["C10"], (470, 640), "две колеи · полотно 6 м = 3 W", f)
    callout(d, pt["L25"], (300, 470), "левая кромка: ограда, обрыв к облакам", f)
    callout(d, pt["R25"], (1260, 560), "правый откос: скала + камни", f)
    if "m:2 Красная бочка-указатель" in pt:
        callout(d, pt["m:2 Красная бочка-указатель"], (1060, 210), "бочка-указатель: вход в поворот 1 (R40)", f)
    pill(d, (800, 860), "Камера игры: 9,2 м за машиной, 3,3 м вверх, FOV 65° · уклон 4 % → 6 %", F(22))
    return Image.alpha_composite(im, ov).convert("RGB"), src

def panel_c():
    im, src = frame_img("C2", "C.png"); ov = Image.new("RGBA", im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    pt = M["meta"]["C2"]["pts"]; f = F(24, True)
    if "H3:out" in pt: callout(d, pt["H3:out"], (1250, 230), "выход H3: виден с 7 м после входа", f)
    callout(d, pt["L10"], (880, 300), "внешняя кромка: столбики 4 м, шевроны 6 м", f)
    callout(d, pt["C10"], (1240, 650), "полотно шпильки 10 м = 5 W, уклон 3 %", f)
    # inset: hairpin plan + cross-section
    x0, y0, w, h = 14, 450, 900, 436
    d.rounded_rectangle((x0, y0, x0 + w, y0 + h), radius=18, fill=(250, 246, 238, 242), outline=(60, 50, 70), width=3)
    d.text((x0 + 18, y0 + 12), "H3 в плане (м)", font=F(22, True), fill=(40, 34, 50))
    # hairpin: centre (cx,cy); approach leg on the left going up, 170° right turn over the top, exit down-right
    cx, cy, sc = x0 + 200, y0 + 215, 8.5
    def P_(r, deg): a_ = math.radians(deg); return (cx + r * sc * math.cos(a_), cy - r * sc * math.sin(a_))
    degs = [180 - 170 * t / 60 for t in range(61)]
    def arc(r): return [P_(r, g_) for g_ in degs]
    road = arc(17) + arc(7)[::-1]
    L = 13  # leg length in m drawn
    def leg(deg, sign):
        a_ = math.radians(deg); dvx, dvy = math.sin(a_) * sign, math.cos(a_) * sign  # tangent (screen), sign: -1 approach (down), +1 exit
        o, i = P_(17, deg), P_(7, deg)
        return [o, (o[0] + dvx * L * sc, o[1] + dvy * L * sc), (i[0] + dvx * L * sc, i[1] + dvy * L * sc), i]
    dirt = (200, 156, 112, 255)
    d.polygon(leg(180, -1), fill=dirt); d.polygon(leg(10, 1), fill=dirt); d.polygon(road, fill=dirt)
    d.line(arc(12.4), fill=(255, 205, 80, 170), width=int(2.8 * sc))      # body sweep 11.0–13.8
    cl = [ (P_(12, 180)[0], P_(12, 180)[1] + L * sc) ] + arc(12)
    a_ = math.radians(10); cl.append((P_(12, 10)[0] + math.sin(a_) * L * sc, P_(12, 10)[1] + math.cos(a_) * L * sc))
    d.line(cl, fill=(255, 255, 255), width=3)
    arrow_head(d, (P_(12, 180)[0], P_(12, 180)[1] + 70), 90, 11, (255, 255, 255))
    arrow_head(d, (cl[-1][0] - 5, cl[-1][1] - 30), -80, 11, (255, 255, 255))
    for g_ in range(180, 5, -15):
        q = P_(18, g_); d.ellipse((q[0] - 5, q[1] - 5, q[0] + 5, q[1] + 5), fill=(205, 50, 40), outline=(60, 40, 40))
    d.line([(cx, cy), P_(12, 120)], fill=(40, 34, 50), width=2); d.text(P_(6, 140), "R12", font=F(18, True), fill=(40, 34, 50), anchor="mm")
    d.line([P_(7, 60), P_(17, 60)], fill=(40, 34, 50), width=2); d.text(P_(19.5, 60), "10 м", font=F(17, True), fill=(40, 34, 50), anchor="mm")
    d.text((P_(12, 180)[0], P_(12, 180)[1] + L * sc + 14), "вход", font=F(17, True), fill=(40, 120, 50), anchor="mm")
    d.text((cl[-1][0], cl[-1][1] + 14), "выход", font=F(17, True), fill=(160, 60, 50), anchor="mm")
    d.text(P_(0, -4), "склон ↑", font=F(15), fill=(90, 80, 100), anchor="mm")
    d.text(P_(20.5, 95), "обрыв", font=F(16, True), fill=(90, 80, 110), anchor="mm")
    fl = F(16)
    d.text((x0 + 18, y0 + 360), "белое — ось, жёлтое — коридор кузова 11,0–13,8 м", font=fl, fill=(40, 34, 50))
    d.text((x0 + 18, y0 + 382), "запас: 3,2 м до внешней кромки, 4,0 м до внутренней", font=fl, fill=(40, 34, 50))
    d.text((x0 + 18, y0 + 404), "руль по оси ≈17°, цель входа 5 м/с, полный руль не нужен", font=fl, fill=(40, 34, 50))
    # cross-section (outer/cliff on the left, mountain on the right)
    sx0 = x0 + 420
    d.line([(sx0 - 14, y0 + 16), (sx0 - 14, y0 + h - 16)], fill=(200, 190, 180), width=2)
    d.text((sx0, y0 + 12), "Поперечный профиль", font=F(22, True), fill=(40, 34, 50))
    k = 24.0; bx, by = sx0 + 95, y0 + 200
    def S_(u, v): return (bx + u * k, by - v * k)
    # clouds band
    for i_ in range(4):
        q = S_(-3.2 + i_ * .55, -6.2 + (i_ % 2) * .25); d.ellipse((q[0] - 30, q[1] - 13, q[0] + 30, q[1] + 13), fill=(244, 222, 232))
    ground = [S_(-2.6, -6.9), S_(-1.0, -1.2), S_(-.6, 0), S_(0, 0), S_(10, -.3), S_(10.2, -.3), S_(10.6, -.7), S_(11.4, -.7), S_(11.8, -.3), S_(13.4, 2.4), S_(14.6, 2.9), S_(14.6, -6.9)]
    d.polygon(ground, fill=(132, 150, 92), outline=(70, 60, 50))
    d.polygon([S_(0, 0), S_(10, -.3), S_(10, -.6), S_(0, -.3)], fill=(185, 130, 85))
    d.polygon([S_(11.8, -.3), S_(13.4, 2.4), S_(14.6, 2.9), S_(14.6, -.3)], fill=(150, 140, 160))
    # post
    pl, pr = S_(-.45, 1.0), S_(-.25, 0)
    d.rectangle((pl[0], pl[1], pr[0], pr[1]), fill=(240, 235, 225), outline=(60, 50, 40)); d.rectangle((pl[0], pl[1], pr[0], pl[1] + 5), fill=(200, 50, 40))
    # dimension: road width
    d.line([S_(0, .9), S_(10, .9)], fill=(40, 34, 50), width=2)
    for u in (0, 10): d.line([S_(u, .7), S_(u, 1.1)], fill=(40, 34, 50), width=2)
    def lab(xy, text, leader=None, col=(40, 34, 50)):
        if leader: d.line([leader, xy], fill=(90, 80, 100), width=1)
        d.text(xy, text, font=fl, fill=col, anchor="mm")
    lab(S_(5, 1.5), "полотно 10 м в шпильке · 6 м на подъёме")
    lab(S_(5, -1.6), "уклон 3 % внутрь, к кювету")
    lab(S_(1.2, 3.4), "столбик 1 м, 0,5 м от кромки", S_(-.35, 1.0))
    lab(S_(11, -2.2), "кювет 1 × 0,4 м", S_(11, -.7))
    lab(S_(12.6, 4.4), "скальный откос 1:0,6")
    lab(S_(2.6, -4.0), "обрыв ≥ 60°", S_(-1.3, -3.5))
    lab(S_(2.6, -6.2), "облака на 20 м ниже", None, (130, 90, 130))
    return Image.alpha_composite(im, ov).convert("RGB"), src

def panel_d():
    im, src = frame_img("D", "D.png"); ov = Image.new("RGBA", im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    pt = M["meta"]["D"]["pts"]; f = F(24, True)
    callout(d, pt["v:lamp"], (1170, 90), "склад + фонарь: виден с 60 м", f)
    callout(d, pt["v:zone"], (1230, 400), "зона разгрузки 9×6 м: стоп боком к рампе", f)
    callout(d, pt["v:well"], (420, 470), "кольцо вокруг колодца: разворот без заднего хода", f)
    callout(d, pt["v:gate"], (380, 700), "ворота 5,4 м, перекладина 4,4 м", f)
    return Image.alpha_composite(im, ov).convert("RGB"), src

# ---------------------------------------------------------------- compose
def main():
    pa = panel_a(); pb, sb = panel_b(); pc, sc_ = panel_c(); pd, sd = panel_d()
    W, H, m, top = 3220, 1880 + 70, 10, 70
    S = Image.new("RGB", (W, H), (236, 230, 222)); g = ImageDraw.Draw(S)
    g.text((20, 18), "Gomis Mta · трасса v1 · лист A–D", font=F(34, True), fill=(40, 34, 50))
    g.text((700, 24), "блокаут Blender (камера игры) → дорисовка Codex · встречная проверка Codex учтена · 2026-12-09", font=F(22), fill=(90, 80, 100))
    for (img, lab, x, y) in ((pa, "A", m, top), (pb, "B", 1600 + 2 * m, top), (pc, "C", m, top + 900 + m), (pd, "D", 1600 + 2 * m, top + 900 + m)):
        S.paste(img, (x, y))
        g.rounded_rectangle((x + 10, y + 10, x + 62, y + 62), radius=8, fill=(255, 255, 255), outline=(40, 34, 50), width=3)
        g.text((x + 36, y + 36), lab, font=F(34, True), fill=(40, 34, 50), anchor="mm")
    out = os.path.join(D, "SHEET_v1.jpg"); S.save(out, quality=90)
    S.resize((1610, 975), Image.LANCZOS).save(os.path.join(D, "SHEET_v1_small.jpg"), quality=88)
    print(out, "sources:", sb, sc_, sd)

if __name__ == "__main__":
    main()
