"""Blender blockout of the Gomis Mta track from docs/track_v1/route.json.

Renders the plan (A) and game-camera frames (B, C, D + extra check views) with the
real chase-camera of the pickup (src/proving/proving_camera.gd, view 0):
  big = clamp(5.59/4, .9, 1.5) = 1.40 ; dist 6.6*big = 9.2 m ; height 2.35*big = 3.3 m
  eye = focus + back*dist*(1+speed*.008) + up*h ; look = focus + up*.9 + fwd*2
  vertical FOV 62 + min(speed*.38, 14)
Run: Blender -b -P tools/track_v1/blockout.py -- <outdir> [shots=a,b,...] [samples=N]
"""
import bpy, bmesh, json, math, os, sys
import numpy as np
from mathutils import Vector, Euler, Matrix
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUTDIR = argv[0] if argv else os.path.join(ROOT, "docs", "track_v1", "blockout")
opts = dict(a.split("=", 1) for a in argv[1:] if "=" in a)
os.makedirs(OUTDIR, exist_ok=True)
R = json.load(open(os.path.join(ROOT, "docs", "track_v1", "route.json")))
P = R["pts"]
PX = np.array([p["x"] for p in P]); PY = np.array([p["y"] for p in P]); PZ = np.array([p["z"] for p in P])
PW = np.array([p["w"] for p in P]); PH = np.array([p["h"] for p in P]); PS = np.array([p["s"] for p in P])
SEGN = [s[5] for s in R["segs"]]
PSEG = [SEGN[p["seg"]] for p in P]
YARD = R["yard"]
rng = np.random.default_rng(7)

CAR_L, CAR_W = 5.59, 2.01

# ---------------------------------------------------------------------------
def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, color, rough=.9, emit=None, emit_s=0.0, alpha=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_s
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
    return m

def vc_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Col"
    nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .95
    return m

def hexc(h):
    h = h.lstrip("#"); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x ** 2.2 for x in c)

def mesh_obj(name, verts, faces, material=None, colors=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    if colors is not None:
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        flat = np.ones((len(verts), 4), dtype=np.float32); flat[:, :3] = colors
        ca.data.foreach_set("color", flat.ravel())
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if material:
        ob.data.materials.append(material)
    return ob

class Batch:
    """accumulate many simple primitives into one mesh per material."""
    def __init__(self): self.v = []; self.f = []
    def add(self, verts, faces):
        o = len(self.v); self.v += verts; self.f += [[i + o for i in f] for f in faces]
    def box(self, c, size, yaw=0.0, pitch=0.0, roll=0.0):
        sx, sy, sz = [s / 2 for s in size]
        M = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(pitch, 4, "Y") @ Matrix.Rotation(roll, 4, "X")
        vs = [Vector(c) + (M @ Vector((x, y, z))) for z in (-sz, sz) for y in (-sy, sy) for x in (-sx, sx)]
        self.add([tuple(v) for v in vs], [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]])
    def cone(self, c, r, h, n=7, r2=0.0, yaw=0.0):
        vs = [(c[0] + r * math.cos(yaw + 2 * math.pi * i / n), c[1] + r * math.sin(yaw + 2 * math.pi * i / n), c[2]) for i in range(n)]
        if r2 > 0:
            vs += [(c[0] + r2 * math.cos(yaw + 2 * math.pi * i / n), c[1] + r2 * math.sin(yaw + 2 * math.pi * i / n), c[2] + h) for i in range(n)]
            fs = [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)] + [list(range(n))[::-1], list(range(n, 2 * n))]
        else:
            vs.append((c[0], c[1], c[2] + h))
            fs = [[i, (i + 1) % n, n] for i in range(n)] + [list(range(n))[::-1]]
        self.add(vs, fs)
    def rock(self, c, r, h, n=6, seed=0):
        g = np.random.default_rng(seed)
        ring = [(c[0] + r * (0.7 + .5 * g.random()) * math.cos(2 * math.pi * i / n), c[1] + r * (0.7 + .5 * g.random()) * math.sin(2 * math.pi * i / n), c[2] - .3) for i in range(n)]
        mid = [(c[0] + .6 * (x - c[0]), c[1] + .6 * (y - c[1]), c[2] + h * (0.6 + .3 * g.random())) for x, y, _ in ring]
        top = [(c[0] + .15 * g.standard_normal(), c[1] + .15 * g.standard_normal(), c[2] + h)]
        vs = ring + mid + top
        fs = [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)] + [[n + i, n + (i + 1) % n, 2 * n] for i in range(n)]
        self.add(vs, fs)
    def build(self, name, material):
        if not self.v:
            return None
        return mesh_obj(name, self.v, self.f, material)

# ---------------------------------------------------------------------------
def frame(i):
    """position, forward, right vectors of route sample i."""
    h = math.radians(PH[i])
    f = Vector((math.cos(h), math.sin(h), 0)); r = Vector((math.sin(h), -math.cos(h), 0))
    return Vector((PX[i], PY[i], PZ[i])), f, r

def idx_at(s):
    return int(min(len(PS) - 1, np.searchsorted(PS, s)))

STEEP = {"cliff traverse": 1.5, "brake H3": 1.5, "H3 upper hairpin": 1.7, "leg 5": 1.1, "onto ridge": 1.0,
         "ridge crest": 1.05, "ridge bend": 1.0, "village ramp": .9, "village gate": .9}

def terrain():
    xs0, xs1 = PX.min() - 170, PX.max() + 170
    ys0, ys1 = PY.min() - 170, PY.max() + 170
    st = 2.0
    gx = np.arange(xs0, xs1 + st, st); gy = np.arange(ys0, ys1 + st, st)
    X, Y = np.meshgrid(gx, gy)
    sub = slice(None, None, 2)
    rx, ry, rz, rw = PX[sub], PY[sub], PZ[sub], PW[sub]
    rk = np.array([STEEP.get(n, .62) for n in PSEG])[sub]
    rs = PS[sub]
    env = np.full(X.shape, -60.0); dmin = np.full(X.shape, 1e9); zroad = np.zeros(X.shape); wroad = np.zeros(X.shape)
    snear = np.zeros(X.shape); knear = np.zeros(X.shape); ax = np.zeros(X.shape); ay = np.zeros(X.shape)
    for i in range(len(rx)):
        d = np.hypot(X - rx[i], Y - ry[i])
        e = rz[i] - rk[i] * np.maximum(0, d - rw[i] / 2 - .6)
        env = np.maximum(env, e)
        m = d < dmin
        dmin = np.where(m, d, dmin); zroad = np.where(m, rz[i], zroad); wroad = np.where(m, rw[i], wroad)
        snear = np.where(m, rs[i], snear); knear = np.where(m, rk[i], knear); ax = np.where(m, rx[i], ax); ay = np.where(m, ry[i], ay)
    # second road leg (>45 m away along the route): is the point between two legs?
    d2 = np.full(X.shape, 1e9); z2 = np.zeros(X.shape); bx = np.zeros(X.shape); by = np.zeros(X.shape)
    for i in range(len(rx)):
        d = np.hypot(X - rx[i], Y - ry[i])
        opp = ((ax - X) * (rx[i] - X) + (ay - Y) * (ry[i] - Y)) < -0.3 * dmin * d
        m = (d < d2) & (np.abs(rs[i] - snear) > 45) & opp
        d2 = np.where(m, d, d2); z2 = np.where(m, rz[i], z2); bx = np.where(m, rx[i], bx); by = np.where(m, ry[i], by)
    dot = (ax - X) * (bx - X) + (ay - Y) * (by - Y)
    between = (dot < -0.5 * dmin * d2) & (d2 < 95)
    interp = (zroad * d2 + z2 * dmin) / (dmin + d2 + 1e-6)
    fall = zroad - knear * np.maximum(0, dmin - wroad / 2 - .6)
    env = np.where(between, interp, np.maximum(env, fall))
    # summit plateau + knoll behind the warehouse
    yx, yy, yz = YARD["x"], YARD["y"], YARD["z"]
    hy = math.radians(YARD["h"])
    dy = np.hypot(X - yx, Y - yy)
    env = np.maximum(env, yz - .9 * np.maximum(0, dy - YARD["r"] - 2))
    kx, ky = yx + 40 * math.cos(hy + .5), yy + 40 * math.sin(hy + .5)
    env = np.maximum(env, yz + 16 - .55 * np.hypot(X - kx, Y - ky))
    # gentle noise away from the road
    nz = (1.3 * np.sin(X * .045 + 1.3) * np.cos(Y * .038 - .4) + .8 * np.sin(X * .11 + Y * .07 + 2.1) + .4 * np.sin(Y * .21 - X * .05))
    fade = np.clip((dmin - wroad / 2 - 5) / 18, 0, 1) * np.clip((dy - YARD["r"] - 4) / 10, 0, 1)
    Z = env + nz * fade * 1.4
    # carve road: flat across, cut slope 1.6 up, fill follows env
    half = wroad / 2
    inside = dmin <= half + .4
    near = (dmin < half + 14) & ~inside
    up = zroad + 1.6 * (dmin - half - .4)
    Z = np.where(near, np.minimum(Z, up), Z)
    Z = np.where(inside, zroad - .12, Z)
    Z = np.where(dy <= YARD["r"], yz - .03, Z)
    Z = np.maximum(Z, -70)
    # colours
    gzy, gzx = np.gradient(Z, st)
    slope = np.hypot(gzx, gzy)
    t = np.clip((Z + 20) / 100, 0, 1)
    grass = np.stack([.16 + .10 * t, .30 + .06 * t, .05 + .0 * t], -1)
    grass *= (0.9 + .12 * np.sin(X * .07) * np.sin(Y * .05))[..., None]
    rock = np.array([.30, .27, .31])
    rockk = np.clip((slope - .85) / .5, 0, 1)[..., None]
    col = grass * (1 - rockk) + rock * rockk
    dirt = np.array([.42, .25, .13]); shoulder = np.array([.30, .24, .09])
    # ruts: two darker stripes at +-0.93 m from the centreline
    col = np.where(((dmin < half + 1.6) & ~inside)[..., None], shoulder, col)
    col = np.where(inside[..., None], dirt, col)
    col = np.where((dy <= YARD["r"])[..., None], np.array([.40, .30, .19]), col)
    ny, nx = Z.shape
    verts = np.stack([X.ravel(), Y.ravel(), Z.ravel()], -1)
    ii = np.arange(nx * ny).reshape(ny, nx)
    faces = np.stack([ii[:-1, :-1].ravel(), ii[:-1, 1:].ravel(), ii[1:, 1:].ravel(), ii[1:, :-1].ravel()], -1)
    ob = mesh_obj("terrain", verts, faces, vc_mat("terrain_mat"), col.reshape(-1, 3).astype(np.float32), smooth=True)
    return dict(X=X, Y=Y, Z=Z, x0=xs0, y0=ys0, st=st, slope=slope, dmin=dmin, dy=dy)

def ground(T, x, y):
    i = int(round((y - T["y0"]) / T["st"])); j = int(round((x - T["x0"]) / T["st"]))
    i = max(0, min(T["Z"].shape[0] - 1, i)); j = max(0, min(T["Z"].shape[1] - 1, j))
    return float(T["Z"][i, j]), float(T["slope"][i, j]), float(T["dmin"][i, j])

# ---------------------------------------------------------------------------
def road_ribbon():
    """thin dirt ribbon + ruts slightly above the carved terrain (readable tracks)."""
    v = []; f = []; c = []
    lanes = [(-1.0, .42), (-.28, .52), (-.18, .30), (.0, .46), (.18, .30), (.28, .52), (1.0, .42)]
    n = len(lanes)
    for i in range(len(PX)):
        p, fw, rt = frame(i)
        half = PW[i] / 2
        for k, (u, shade) in enumerate(lanes):
            off = u * half
            if abs(u) in (.28, .18):
                off = math.copysign(.93 + (.25 if abs(u) == .28 else -.25), u)
            q = p + rt * off; v.append((q.x, q.y, q.z + .10))
            c.append((shade * .95, shade * .62, shade * .36))
        if i:
            b = (i - 1) * n; a = i * n
            for k in range(n - 1):
                f.append([b + k, b + k + 1, a + k + 1, a + k])
    mesh_obj("road", v, f, vc_mat("road_mat"), np.array(c, np.float32))

def edge_props(T):
    posts = Batch(); stripes = Batch(); stones = Batch(); fence = Batch()
    last = -99
    for i in range(0, len(PX), 1):
        if PS[i] - last < 4.0:
            continue
        p, fw, rt = frame(i)
        half = PW[i] / 2
        for side in (-1, 1):
            q = p + rt * side * (half + .55)
            g, _, _ = ground(T, q.x + rt.x * side * 3, q.y + rt.y * side * 3)
            drop = p.z - g
            if drop > 2.2 and PS[i] > 30:
                posts.box((q.x, q.y, p.z + .45), (.22, .22, .95), yaw=math.radians(PH[i]))
                stripes.box((q.x, q.y, p.z + .82), (.24, .24, .16), yaw=math.radians(PH[i]))
                last = PS[i]
    # start fence (left, as in the old sketch B)
    for s in np.arange(0, 60, 2.5):
        i = idx_at(s); p, fw, rt = frame(i)
        q = p - rt * (PW[i] / 2 + .9)
        fence.box((q.x, q.y, p.z + .5), (.18, .18, 1.0))
        if s < 57.5:
            q2 = q + fw * 1.25
            fence.box((q2.x, q2.y, p.z + .78), (2.5, .1, .12), yaw=math.radians(PH[i]))
            fence.box((q2.x, q2.y, p.z + .42), (2.5, .1, .12), yaw=math.radians(PH[i]))
    posts.build("posts", mat("post", hexc("#e9e1d0"), .8))
    stripes.build("post_stripes", mat("stripe", hexc("#c8402c"), .7))
    fence.build("fence_start", mat("wood", hexc("#7a5636")))

def trees_rocks(T):
    trunk = Batch(); crown = Batch(); crown2 = Batch(); rocks = Batch()
    X, Y, Z = T["X"], T["Y"], T["Z"]
    n = 0
    ny, nx = Z.shape
    for k in range(9000):
        i = rng.integers(0, ny); j = rng.integers(0, nx)
        x, y, z = X[i, j] + rng.random() * 2, Y[i, j] + rng.random() * 2, Z[i, j]
        sl, dm, dy = T["slope"][i, j], T["dmin"][i, j], T["dy"][i, j]
        if dm < 9 or dy < YARD["r"] + 6 or z < -14 or sl > 1.15:
            continue
        dens = .25 + .55 * (z < 35) + .2 * (dm > 25)
        if rng.random() > dens * .5:
            continue
        h = 6 + rng.random() * 7
        trunk.cone((x, y, z - .2), .25, 1.4, n=5, r2=.2)
        (crown if rng.random() < .7 else crown2).cone((x, y, z + 1.0), h * .23, h, n=7, yaw=rng.random() * 6)
        n += 1
        if n > 900:
            break
    for k in range(2500):
        i = rng.integers(0, ny); j = rng.integers(0, nx)
        x, y, z = X[i, j], Y[i, j], Z[i, j]
        sl, dm = T["slope"][i, j], T["dmin"][i, j]
        if dm < 5 or z < -16 or T["dy"][i, j] < YARD["r"] + 2:
            continue
        if rng.random() < (.12 + .6 * (sl > .8)):
            r = .6 + rng.random() * (2.8 if sl > .8 else 1.4)
            rocks.rock((x, y, z), r, r * .9, seed=k)
    # roadside small stones along the edges
    for i in range(0, len(PX), 3):
        p, fw, rt = frame(i)
        if rng.random() < .35:
            side = rng.choice((-1, 1)); q = p + rt * side * (PW[i] / 2 + .3 + rng.random() * 1.2)
            rocks.rock((q.x, q.y, p.z), .25 + rng.random() * .35, .3, seed=i)
    trunk.build("trunks", mat("trunk", hexc("#4a3426")))
    crown.build("pines", mat("pine", hexc("#1f4a33"), .9))
    crown2.build("pines2", mat("pine2", hexc("#2c5a36"), .9))
    rocks.build("rocks", mat("rock", hexc("#8a8290"), .95))

def at_s(s, off=0.0, up=0.0):
    i = idx_at(s); p, fw, rt = frame(i)
    return p + rt * off + Vector((0, 0, up)), fw, rt, math.radians(PH[i])

def house(B, roofB, c, yaw, w, d, h, win=None):
    B.box((c.x, c.y, c.z + h / 2), (w, d, h), yaw=yaw)
    # gable roof as two slabs
    M = Matrix.Rotation(yaw, 4, "Z")
    for s in (-1, 1):
        off = M @ Vector((0, s * d / 4, 0))
        roofB.box((c.x + off.x, c.y + off.y, c.z + h + d * .16), (w + .8, d / 2 + .7, .22), yaw=yaw, pitch=0)
        ob = roofB  # pitch handled by tilted boxes below
    return

def gable(B, c, yaw, w, d, h, pitch_h):
    """roof prism along local x."""
    M = Matrix.Rotation(yaw, 4, "Z")
    pts = [(-w / 2 - .4, -d / 2 - .5, h), (w / 2 + .4, -d / 2 - .5, h), (w / 2 + .4, d / 2 + .5, h), (-w / 2 - .4, d / 2 + .5, h),
           (-w / 2 - .4, 0, h + pitch_h), (w / 2 + .4, 0, h + pitch_h)]
    vs = [tuple(Vector(c) + M @ Vector(p)) for p in pts]
    B.add(vs, [[0, 1, 5, 4], [2, 3, 4, 5], [0, 4, 3], [1, 2, 5], [0, 3, 2, 1]])

def landmarks(T):
    marks = R["marks"]
    red = Batch(); wood = Batch(); stone = Batch(); roof = Batch(); dark = Batch(); white = Batch(); crate = Batch(); pine = Batch(); yellow = Batch()
    for m in marks:
        x, y, z, h = m["x"], m["y"], m["z"], math.radians(m["h"])
        g, _, _ = ground(T, x, y); g = max(g, z - .1) if abs(m["off"]) < 9 else g
        lab = m["label"]
        if lab.startswith("1 "):   # start shed with crates
            c = Vector((x, y, z))
            wood.box((c.x, c.y, c.z + 1.6), (6, 4, .2), yaw=h)
            for dx in (-2.7, 2.7):
                for dy in (-1.8, 1.8):
                    o = Matrix.Rotation(h, 4, "Z") @ Vector((dx, dy, 0)); wood.box((c.x + o.x, c.y + o.y, c.z + .8), (.2, .2, 1.6))
            for k in range(5):
                o = Matrix.Rotation(h, 4, "Z") @ Vector((-1.5 + k * .8, .5 * (k % 2), 0))
                crate.box((c.x + o.x, c.y + o.y, c.z + .35 + .7 * (k == 2)), (.7, .7, .7), yaw=h)
        elif lab.startswith("2 "):  # red barrel + arrow sign
            red.cone((x, y, g), .45, 1.0, n=10, r2=.45)
            white.box((x, y, g + 1.9), (.12, .12, 1.8))
            red.box((x, y, g + 2.5), (1.3, .1, .45), yaw=h - math.pi / 2)
        elif lab.startswith("3 "):  # lone big pine on spur
            pine.cone((x, y, g + 1.2), 3.6, 17, n=9); wood.cone((x, y, g), .5, 2.5, n=6, r2=.4)
        elif lab.startswith("4 "):  # shepherd stone hut
            c = Vector((x, y, g)); stone.box((c.x, c.y, c.z + 1.2), (5, 4, 2.4), yaw=h); gable(roof, (c.x, c.y, c.z), h, 5, 4, 2.4, 1.3)
        elif lab.startswith("5 "):  # bridge deck + rails-less beams
            for k in range(-6, 7):
                o = Vector((math.cos(h), math.sin(h), 0)) * k
                wood.box((x + o.x, y + o.y, z + .12), (.9, 4.4, .18), yaw=h)
            for sd in (-1, 1):
                o = Vector((math.sin(h), -math.cos(h), 0)) * 2.4 * sd
                dark.box((x + o.x, y + o.y, z - .15), (13, .35, .35), yaw=h)
                for k in (-6, 0, 6):
                    o2 = o + Vector((math.cos(h), math.sin(h), 0)) * k
                    white.box((x + o2.x, y + o2.y, z + .55), (.25, .25, 1.1))
        elif lab.startswith("6 "):  # rock tooth
            stone.rock((x, y, g - 2), 5, 22, n=7, seed=66)
        elif lab.startswith("7 "):  # wind pump
            white.box((x, y, g + 5), (.35, .35, 10)); c = (x, y, g + 10)
            for k in range(6):
                a = k * math.pi / 3
                red.box((x + 1.2 * math.cos(a) * math.sin(h), y - 1.2 * math.cos(a) * math.cos(h), g + 10 + 1.2 * math.sin(a)), (.15, .4, 2.2), yaw=h)
        elif lab.startswith("О1"):
            pass
        elif lab.startswith("О3"):  # rockfall boulders on the right half
            i = idx_at(m["s"]); p, fw, rt = frame(i)
            for k in range(7):
                r_ = .6 + rng.random() * .5; q = p + rt * (1.0 + r_ * 1.2 + rng.random() * .8) + fw * (-6 + k * 2)
                stone.rock((q.x, q.y, p.z), r_, 1.1, seed=300 + k)
        elif lab.startswith("О4"):  # washboard stripes
            i = idx_at(m["s"]); p, fw, rt = frame(i)
            for k in range(-15, 16, 2):
                j = idx_at(m["s"] + k); q, _, _ = frame(j)
                dark.box((q.x, q.y, q.z + .10 + .03), (.45, 5.6, .06), yaw=math.radians(PH[j]))
    # puddle O1
    m1 = [m for m in marks if m["label"].startswith("О1")][0]
    i = idx_at(m1["s"]); p, fw, rt = frame(i)
    pv = []; pf = []
    for k in range(16):
        a = 2 * math.pi * k / 16
        q = p + rt * 1.4 + fw * math.cos(a) * 8 + rt * math.sin(a) * 1.6
        pv.append((q.x, q.y, p.z + .06))
    pv.append(((p + rt * 1.4).x, (p + rt * 1.4).y, p.z + .06))
    pf = [[k, (k + 1) % 16, 16] for k in range(16)]
    mesh_obj("puddle", pv, pf, mat("puddle", hexc("#5d5a78"), .08))
    # brake boards: 3 striped posts at 3/3, 2/3, 1/3 of the braking distance, outer side
    for m in marks:
        if m["kind"] != "brake":
            continue
        s0 = m["s"]; d = m.get("dist", 18)
        for k, before in enumerate((35, 22, 10) if d >= 35 else (30, 18, 8)):
            i = idx_at(s0 + d - before); p, fw, rt = frame(i)
            for side in (-1, 1):
                q = p + rt * side * (PW[i] / 2 + .9)
                white.box((q.x, q.y, p.z + 1.0), (.2, .2, 2.0))
                for b in range(3 - k):
                    yellow.box((q.x, q.y, p.z + 1.7 - b * .35), (.5, .08, .22), yaw=math.radians(PH[i]) + math.pi / 2)
    # chevron boards (red with white arrow) on the outer edge every 6 m + advance arrow sign 32 m before entry
    for name in ("H1", "H2", "H3 upper hairpin"):
        a, b = R["spans"][name]
        seg = [sg for sg in R["segs"] if sg[5] == name][0]
        outer = 1 if seg[0] == "L" else -1   # right hairpin -> outer edge on the left
        turn = -outer                         # arrow points into the turn
        def chevron(i, off, big=1.0):
            p, fw, rt = frame(i)
            q = p + rt * off; yaw = math.radians(PH[i])
            white.box((q.x, q.y, p.z + .9 * big), (.15, .15, 1.8 * big))
            red.box((q.x, q.y, p.z + 1.85 * big), (.08, 1.2 * big, .75 * big), yaw=yaw)
            for sgn in (-1, 1):   # ">" arrow from two bars
                c = Vector((q.x, q.y, p.z + 1.85 * big + sgn * .14 * big)) + rt * turn * (-.05 * big) - fw * .06
                white.box(tuple(c), (.03, .5 * big, .1 * big), yaw=yaw, roll=sgn * turn * .75)
        for s in np.arange(a + 2, b - 1, 6.0):
            i = idx_at(s); chevron(i, outer * (PW[i] / 2 + 1.0))
        i = idx_at(a - 32); chevron(i, turn * (PW[i] / 2 + 1.2), big=1.4)
    red.build("lm_red", mat("lm_red", hexc("#c0392b"), .6))
    wood.build("lm_wood", mat("lm_wood", hexc("#8a6440")))
    stone.build("lm_stone", mat("lm_stone", hexc("#9b8f86")))
    roof.build("lm_roof", mat("roof_rust", hexc("#9b5a36"), .7))
    dark.build("lm_dark", mat("lm_dark", hexc("#3b2a20")))
    white.build("lm_white", mat("lm_white", hexc("#efe8da")))
    crate.build("lm_crates", mat("crate", hexc("#c79a5c")))
    pine.build("lm_pine", mat("pine_big", hexc("#1b4630")))
    yellow.build("lm_yellow", mat("brake_y", hexc("#f2c230"), .5, emit=hexc("#f2c230"), emit_s=.4))

def village(T):
    """yard = roundabout: island with a low well in the centre, lane centreline R=loop_r,
    unloading pad on the far side of the loop, parallel to the warehouse dock (side unloading, no reversing)."""
    yx, yy, yz, yh = YARD["x"], YARD["y"], YARD["z"], math.radians(YARD["h"])
    fw = Vector((math.cos(yh), math.sin(yh), 0)); rt = Vector((math.sin(yh), -math.cos(yh), 0))
    C = Vector((yx, yy, yz))
    LR, LW, IR = YARD["loop_r"], YARD["loop_w"], YARD["island_r"]
    za, zb, zl, zw = YARD["zone"]; wa, wb, wd, ww = YARD["warehouse"]
    wall = Batch(); stone = Batch(); roof = Batch(); dark = Batch(); fence = Batch(); zone = Batch(); white = Batch(); crate = Batch(); grass = Batch()
    # warehouse at the far side, big door + dock facing the yard centre
    wc = C + fw * wa
    wall.box((wc.x, wc.y, wc.z + 3.2), (wd, ww, 6.4), yaw=yh)
    gable(roof, (wc.x, wc.y, wc.z), yh + math.pi / 2, ww, wd, 6.4, 3.4)
    door = wc - fw * (wd / 2 + .05)
    dark.box((door.x, door.y, door.z + 2.1), (.12, 5.2, 4.2), yaw=yh)
    lamp = wc - fw * (wd / 2 + .7) + Vector((0, 0, 5.4))
    dk = wc - fw * (wd / 2 + 1.2)       # dock deck 2.4 m deep, 1 m high
    wall.box((dk.x, dk.y, dk.z + .5), (2.4, 11, 1.0), yaw=yh)
    for sd in (-5.3, 5.3):
        q = wc - fw * (wd / 2 + 2.2) + rt * sd; wall.box((q.x, q.y, q.z + 2.6), (.25, .25, 5.2))
    for k in range(6):
        q = dk + rt * (-4 + k * 1.6) + fw * .3; crate.box((q.x, q.y, q.z + 1.35), (.75, .75, .7), yaw=yh)
    # unloading pad on the loop, long axis along rt (car stands side-on to the dock)
    zc = C + fw * za + rt * zb
    for (a, b, L, Wd) in ((zw / 2, 0, .6, zl), (-zw / 2, 0, .6, zl), (0, zl / 2, zw, .6), (0, -zl / 2, zw, .8)):
        q = zc + fw * a + rt * b
        zone.box((q.x, q.y, q.z + .05), (L, Wd, .06), yaw=yh)
    for sa in (-1, 1):    # glowing bollards at the pad corners (vertical cue for a phone screen)
        for sb in (-1, 1):
            q = zc + fw * sa * (zw / 2 + .4) + rt * sb * (zl / 2 + .4)
            zone.box((q.x, q.y, q.z + 1.1), (.45, .45, 2.2))
    for k in range(-3, 4):   # hatching inside
        q = zc + rt * k * 1.2; zone.box((q.x, q.y, q.z + .04), (.12, .9, .04), yaw=yh + .6)
    # dock sign with crate pictogram (2.4 m) above the door
    sg = wc - fw * (wd / 2 + .3) + Vector((0, 0, 4.6))
    white.box((sg.x, sg.y, sg.z), (.1, 2.4, 1.1), yaw=yh)
    crate.box(tuple(sg - fw * .1), (.1, .8, .7), yaw=yh)
    # roundabout island: grass + low stone well with crank (does not block the view)
    wl = C + fw * YARD["island"][0] + rt * YARD["island"][1]
    grass.cone((wl.x, wl.y, wl.z), IR, .35, n=24, r2=IR - .2)
    stone.cone((wl.x, wl.y, wl.z + .35), 1.3, .8, n=12, r2=1.3)
    for sd in (-1, 1):
        q = wl + rt * 1.0 * sd; dark.box((q.x, q.y, q.z + 1.4), (.15, .15, 1.3))
    dark.box((wl.x, wl.y, wl.z + 2.0), (.12, 2.2, .12), yaw=yh)
    # lane arrows (direction: enter, keep the island on the left, counter-clockwise from above)
    for k in range(8):
        a = math.radians(-90 + 45 * k)
        q = wl + (fw * math.cos(a) + rt * -math.sin(a)) * LR
        white.box((q.x, q.y, q.z + .05), (1.4, .35, .04), yaw=yh + a + math.pi / 2 * 0 + math.pi / 2)
    # houses on the rim, facing the centre
    for th in (62, -62, 118, -118, 150):
        a = math.radians(th); dist = 20.5 if abs(th) < 140 else 21.5
        q = C + (fw * math.cos(a) + rt * math.sin(a)) * dist
        if th == 150:
            continue
        stone.box((q.x, q.y, yz + 1.6), (6, 7, 3.2), yaw=yh + a)
        gable(roof, (q.x, q.y, yz), yh + a + math.pi / 2, 7, 6, 3.2, 1.8)
    # gate posts at the yard entrance (5 m clear)
    gt = Vector((PX[-1], PY[-1], PZ[-1])) - fw * 4
    q = gt; fence.box((q.x, q.y, q.z + 4.55), (.3, 6.1, .3), yaw=yh)
    for sd in (-1, 1):
        q = gt + rt * 2.7 * sd; fence.box((q.x, q.y, q.z + 2.3), (.35, .35, 4.6))
    # rim fence (cliff edge), gaps at the gate and the warehouse
    for k in range(56):
        a = 2 * math.pi * k / 56
        q = C + Vector((math.cos(a), math.sin(a), 0)) * (YARD["r"] + 1)
        if (q - (C - fw * YARD["r"])).length < 6 or (q - wc).length < 10:
            continue
        fence.box((q.x, q.y, yz + .55), (.18, .18, 1.1))
        q2 = C + Vector((math.cos(a + math.pi / 56), math.sin(a + math.pi / 56), 0)) * (YARD["r"] + 1)
        fence.box((q2.x, q2.y, yz + .8), (2.9, .1, .12), yaw=a + math.pi / 2)
    wall.build("v_wood", mat("v_wood", hexc("#8b6a4a")))
    stone.build("v_stone", mat("v_stone", hexc("#a49789")))
    roof.build("v_roof", mat("v_roof", hexc("#a35a35"), .7))
    dark.build("v_dark", mat("v_dark", hexc("#3a2616")))
    fence.build("v_fence", mat("v_fence", hexc("#6e4c30")))
    zone.build("v_zone", mat("v_zone", hexc("#ffc34a"), .5, emit=hexc("#ffb43a"), emit_s=2.0))
    crate.build("v_crates", mat("crate", hexc("#c79a5c")))
    white.build("v_arrows", mat("lm_white", hexc("#efe8da")))
    grass.build("v_island", mat("island", hexc("#5f7a2e")))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.45, location=lamp)
    bpy.context.object.data.materials.append(mat("lamp", hexc("#ffd27a"), .3, emit=hexc("#ffb347"), emit_s=40))
    bpy.ops.object.light_add(type="POINT", location=lamp - fw * .6)
    L = bpy.context.object; L.data.energy = 6000; L.data.color = (1, .72, .38); L.data.shadow_soft_size = .5
    for th in (62, -62, 118, -118):
        a = math.radians(th)
        q = C + (fw * math.cos(a) + rt * math.sin(a)) * (20.5 - 3.05)
        bpy.ops.mesh.primitive_plane_add(size=1, location=(q.x, q.y, yz + 1.7))
        o = bpy.context.object; o.scale = (1, .8, 1); o.rotation_euler = (math.pi / 2, 0, yh + a + math.pi / 2)
        o.data.materials.append(mat("win", hexc("#ffcf7a"), .3, emit=hexc("#ffb347"), emit_s=8))
    return dict(warehouse=wc, zone=zc, well=wl, gate=gt, lamp=lamp)

def clouds(T):
    """cloud sea below the road: soft blobs + a base layer."""
    xs0, ys0 = T["x0"] - 900, T["y0"] - 900
    bpy.ops.mesh.primitive_plane_add(size=1, location=((PX.min() + PX.max()) / 2, (PY.min() + PY.max()) / 2, -19))
    o = bpy.context.object; o.scale = (4000, 4000, 1)
    o.data.materials.append(mat("cloud_base", hexc("#efd9e6"), 1.0, emit=hexc("#f6dfe2"), emit_s=.35))
    blob = Batch()
    X, Y, Z = T["X"], T["Y"], T["Z"]
    for k in range(700):
        a = rng.random() * 2 * math.pi; r = 40 + rng.random() * 700
        cx = (PX.min() + PX.max()) / 2 + math.cos(a) * r * 1.2; cy = (PY.min() + PY.max()) / 2 + math.sin(a) * r
        g, _, _ = ground(T, cx, cy)
        if g > -10:
            continue
        rad = 6 + rng.random() * 16
        blob.cone((cx, cy, -18.5), rad, rad * .55, n=9, r2=rad * .45)
    blob.build("cloud_puffs", mat("cloud", hexc("#f3e3ea"), 1.0, emit=hexc("#f6e0e0"), emit_s=.3))
    # distant ranges
    far = Batch()
    for k in range(70):
        a = rng.random() * 2 * math.pi; r = 900 + rng.random() * 900
        cx = (PX.min() + PX.max()) / 2 + math.cos(a) * r; cy = (PY.min() + PY.max()) / 2 + math.sin(a) * r
        far.cone((cx, cy, -30), 150 + rng.random() * 200, 90 + rng.random() * 170, n=6, yaw=rng.random() * 6)
    far.build("far_ranges", mat("far", hexc("#7d7fa8"), 1.0))
    snow = Batch()
    for o in []:
        pass

def pickup(pos, yaw, pitch=0.0):
    col = bpy.data.collections.new("pickup"); bpy.context.scene.collection.children.link(col)
    red = mat("car_red", hexc("#a8352a"), .55); glass = mat("glass", hexc("#2b3440"), .2); tyre = mat("tyre", hexc("#1c1a1a"), .9)
    crt = mat("crate", hexc("#c79a5c")); light = mat("tail", hexc("#ff3b2a"), .3, emit=hexc("#ff3b2a"), emit_s=6)
    B = {"red": Batch(), "glass": Batch(), "tyre": Batch(), "crate": Batch(), "tail": Batch()}
    # local: x forward, y left, z up ; ground at z=0
    B["red"].box((1.75, 0, .95), (2.1, 2.0, .7))            # hood/front
    B["red"].box((.35, 0, 1.35), (1.6, 1.9, 1.3))           # cab
    B["glass"].box((.95, 0, 1.55), (.12, 1.7, .6))          # windshield
    B["glass"].box((-.43, 0, 1.6), (.06, 1.6, .5))          # rear window
    B["red"].box((-1.55, 0, .75), (2.6, 2.0, .3))           # bed floor
    for sd in (-1, 1):
        B["red"].box((-1.55, sd * .95, 1.05), (2.6, .1, .55))
    B["red"].box((-2.82, 0, 1.05), (.1, 2.0, .55))          # tailgate
    for sd in (-1, 1):
        B["tail"].box((-2.86, sd * .82, 1.0), (.04, .25, .25))
    for (x, y, z, s) in ((-1.0, .45, 1.32, .8), (-1.0, -.45, 1.32, .8), (-2.0, .4, 1.25, .65), (-1.9, -.45, 1.25, .65), (-1.2, 0, 2.05, .62)):
        B["crate"].box((x, y, z), (s, s, s))
    for wx in (1.89, -1.89):
        for sd in (-1, 1):
            c = (wx, sd * .93, .46)
            n = 12
            vs = [(c[0] + .456 * math.cos(2 * math.pi * k / n), c[1] + sd * .17 * (1 if j else -1), c[2] + .456 * math.sin(2 * math.pi * k / n)) for j in (0, 1) for k in range(n)]
            fs = [[k, (k + 1) % n, n + (k + 1) % n, n + k] for k in range(n)] + [list(range(n)), list(range(n, 2 * n))]
            B["tyre"].add(vs, fs)
    mats = {"red": red, "glass": glass, "tyre": tyre, "crate": crt, "tail": light}
    obs = []
    for k, b in B.items():
        o = b.build("car_" + k, mats[k]); obs.append(o)
        for c in o.users_collection: c.objects.unlink(o)
        col.objects.link(o)
        o.matrix_world = Matrix.Translation(pos) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(-pitch, 4, "Y")
    return obs

# ---------------------------------------------------------------------------
def setup_world():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    try:
        sc.eevee.taa_render_samples = int(opts.get("samples", 32))
        sc.eevee.use_shadows = True
    except Exception:
        pass
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast" if "AgX - Medium High Contrast" in [i.identifier for i in sc.view_settings.bl_rna.properties["look"].enum_items] else "None"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    nt = w.node_tree; bg = nt.nodes["Background"]
    sky = nt.nodes.new("ShaderNodeTexGradient") if False else None
    tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    el = ramp.color_ramp.elements
    el[0].position = 0.0; el[0].color = (*hexc("#f4c48e"), 1)
    el[1].position = 0.35; el[1].color = (*hexc("#9a8fc2"), 1)
    e2 = el.new(0.08); e2.color = (*hexc("#f0a98a"), 1)
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"]); bg.inputs["Strength"].default_value = .9
    # sun low in the north-west (warm), cool fill from the sky
    bpy.ops.object.light_add(type="SUN", rotation=Euler((math.radians(76), 0, math.radians(-40)), "XYZ"))
    s = bpy.context.object; s.data.energy = 4.2; s.data.color = (1, .78, .55); s.data.angle = math.radians(2)
    bpy.ops.object.light_add(type="SUN", rotation=Euler((math.radians(20), 0, math.radians(150)), "XYZ"))
    f = bpy.context.object; f.data.energy = .6; f.data.color = (.6, .66, 1.0); f.data.use_shadow = False
    sc.render.film_transparent = False

def chase_cam(name, s, speed=8.0, yaw_lead=0.0, view=0):
    big = min(1.5, max(.9, CAR_L / 4))
    dist, h, fov = 6.6 * big, 2.35 * big, 62.0
    if view == 1:
        dist, h, fov = 11.5 * big, 7.0 * big, 48.0
    i = idx_at(s); p, fw, rt = frame(i)
    # car yaw lags the road in a turn: camera yaw lerps toward car heading; use heading of a point ~0.6 s back
    ib = idx_at(max(0, s - speed * .35)); _, fwb, _ = frame(ib)
    back = -(fw * .5 + fwb * .5).normalized()
    if yaw_lead:
        back = Matrix.Rotation(math.radians(yaw_lead), 4, "Z") @ back
    focus = p + fw * min(speed * .22, 3)
    eye = focus + back * dist * (1 + speed * .008) + Vector((0, 0, h))
    look = focus + Vector((0, 0, .9 if view == 0 else .4)) - back * 2.0
    cam = bpy.data.cameras.new(name); cam.sensor_fit = "VERTICAL"; cam.angle = math.radians(fov + min(speed * .38, 14))
    cam.clip_start = .1; cam.clip_end = 6000
    o = bpy.data.objects.new(name, cam); bpy.context.collection.objects.link(o)
    o.location = eye
    o.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
    return o, p, fw

def render(cam, path, res=(1600, 900)):
    sc = bpy.context.scene; sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

# ---------------------------------------------------------------------------
clear(); setup_world()
T = terrain(); road_ribbon(); edge_props(T); trees_rocks(T); landmarks(T); V = village(T); clouds(T)
SP = R["spans"]
shots = opts.get("shots", "A,B,C1,C2,C3,D,X1,X2").split(",")
H3 = SP["H3 upper hairpin"]
SHOTS = {
    "B": dict(s=12, speed=7),
    "C1": dict(s=H3[0] - 30, speed=12),         # first brake board, 12 m/s
    "C2": dict(s=H3[0] + (H3[1] - H3[0]) * .4, speed=5),
    "C3": dict(s=H3[1] + 6, speed=6),
    "D": dict(s=R["total"] - 1, speed=4),
    "X1": dict(s=SP["brake H1"][0] - 6, speed=11),
    "X2": dict(s=SP["ridge crest"][0] + 20, speed=11),
}
meta = {}
car_objs = []
for name in shots:
    for o in car_objs:
        bpy.data.objects.remove(o)
    car_objs = []
    if name == "A":
        cam = bpy.data.cameras.new("top"); cam.type = "ORTHO"
        x0, x1 = PX.min() - 40, max(PX.max(), YARD["x"] + YARD["r"]) + 40
        y0, y1 = PY.min() - 40, max(PY.max(), YARD["y"] + YARD["r"]) + 40
        cam.ortho_scale = max(x1 - x0, (y1 - y0) * 1.6 / 1.3); cam.clip_end = 2000
        o = bpy.data.objects.new("top", cam); bpy.context.collection.objects.link(o)
        o.location = ((x0 + x1) / 2, (y0 + y1) / 2, 600); o.rotation_euler = (0, 0, 0)
        meta["A"] = dict(cx=(x0 + x1) / 2, cy=(y0 + y1) / 2, scale=cam.ortho_scale, res=[2000, 1625])
        render(o, os.path.join(OUTDIR, "A_top.png"), (2000, 1625))
        continue
    sh = SHOTS[name]
    i = idx_at(sh["s"]); p, fw, rt = frame(i)
    g = (PZ[min(len(PZ) - 1, i + 3)] - PZ[max(0, i - 3)]) / max(1e-3, PS[min(len(PZ) - 1, i + 3)] - PS[max(0, i - 3)])
    car_objs = pickup(p, math.radians(PH[i]), math.atan(g)) if opts.get("car", "0") == "1" else []
    cam, _, _ = chase_cam("cam_" + name, sh["s"], sh["speed"])
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1600, 900
    bpy.context.view_layer.update(); pts2d = {}
    def proj(key, v):
        c = world_to_camera_view(bpy.context.scene, cam, Vector(v))
        if c.z > 0 and -0.2 < c.x < 1.2 and -0.2 < c.y < 1.2:
            pts2d[key] = [round(c.x * 1600, 1), round((1 - c.y) * 900, 1), round(c.z, 1)]
    proj("car", p + Vector((0, 0, 1.2)))
    for k in (10, 25, 45, 70):
        j = idx_at(sh["s"] + k); q, f2, r2 = frame(j)
        proj(f"L{k}", q - r2 * PW[j] / 2); proj(f"R{k}", q + r2 * PW[j] / 2); proj(f"C{k}", q)
    for m in R["marks"]:
        proj("m:" + m["label"], (m["x"], m["y"], m["z"] + 1.0))
    for k, v in V.items():
        proj("v:" + k, v)
    for hpn in ("H1", "H2", "H3 upper hairpin"):
        a, b = R["spans"][hpn]
        for tag, s_ in (("in", a), ("apex", (a + b) / 2), ("out", b), ("out+20", b + 20)):
            q, _, _ = frame(idx_at(s_)); proj(f"{hpn.split()[0]}:{tag}", q)
    meta[name] = dict(s=sh["s"], speed=sh["speed"], eye=list(cam.location), fov=math.degrees(cam.data.angle), pts=pts2d,
                      fwd=list((cam.matrix_world.to_3x3() @ Vector((0, 0, -1)))))
    render(cam, os.path.join(OUTDIR, f"{name}.png"))
json.dump(dict(meta=meta, village={k: list(v) for k, v in V.items()}), open(os.path.join(OUTDIR, "meta.json"), "w"), indent=1)
print("DONE", shots)

# --- sight-line analysis: what the chase camera sees approaching each hairpin / the yard ----------
def visible(eye, target, slack=.3):
    dg = bpy.context.evaluated_depsgraph_get()
    d = Vector(target) - eye; L = d.length
    hit, loc, *_ = bpy.context.scene.ray_cast(dg, eye, d.normalized(), distance=L - slack)
    return not hit

def cam_eye(s, speed):
    big = min(1.5, max(.9, CAR_L / 4)); dist, h = 6.6 * big, 2.35 * big
    i = idx_at(s); p, fw, rt = frame(i)
    ib = idx_at(max(0, s - speed * .35)); _, fwb, _ = frame(ib)
    back = -(fw * .5 + fwb * .5).normalized()
    focus = p + fw * min(speed * .22, 3)
    eye = focus + back * dist * (1 + speed * .008) + Vector((0, 0, h))
    look = focus + Vector((0, 0, .9)) - back * 2.0
    return eye, (look - eye).normalized()

if opts.get("sight", "1") == "1":
    for o in car_objs:
        bpy.data.objects.remove(o)
    bpy.context.view_layer.update()
    sight = {}
    hfov = 2 * math.degrees(math.atan(math.tan(math.radians(65) / 2) * 16 / 9))
    for hpn in ("H1", "H2", "H3 upper hairpin"):
        a, b = R["spans"][hpn]; rows = []
        for back_m in (40, 30, 20, 10, 0, -((b - a) * .25), -((b - a) * .5)):
            s = a - back_m; eye, fwd = cam_eye(s, 10 if back_m > 0 else 5)
            row = dict(s=round(s, 1), before_in=round(back_m, 1))
            for tag, s_ in (("apex", (a + b) / 2), ("out", b), ("out+15", b + 15)):
                q, _, _ = frame(idx_at(s_)); tgt = q + Vector((0, 0, 1.0))
                v = tgt - eye; ang = math.degrees(math.atan2(fwd.x * v.y - fwd.y * v.x, fwd.x * v.x + fwd.y * v.y))
                row[tag] = ("в кадре" if abs(ang) < hfov / 2 else f"вне кадра {ang:+.0f}°") + (", виден" if visible(eye, tgt) else ", ЗАКРЫТ")
            rows.append(row)
        sight[hpn.split()[0]] = rows
    rows = []
    for back_m in (60, 40, 25, 10):
        s = R["total"] - back_m; eye, fwd = cam_eye(s, 8)
        row = dict(s=round(s, 1), before_end=back_m)
        for k in ("lamp", "zone", "well"):
            tgt = Vector(V[k]) + Vector((0, 0, 1.8 if k == "well" else .3)) + (Vector((math.cos(math.radians(YARD['h'])), math.sin(math.radians(YARD['h'])), 0)) * 3 if k == 'zone' else Vector())
            row[k] = "виден" if visible(eye, tgt, 1.0) else "ЗАКРЫТ"
        rows.append(row)
    sight["village"] = rows
    json.dump(sight, open(os.path.join(OUTDIR, "sight.json"), "w"), ensure_ascii=False, indent=1)
    print("SIGHT", json.dumps(sight, ensure_ascii=False, indent=1))
