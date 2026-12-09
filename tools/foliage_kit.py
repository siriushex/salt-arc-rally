# Blender headless: foliage kit in the Truckful style (docs/plans/2026-12-08-truckful-look.md,
# шаг 2; refs references/screens/2026-12-08_01-road, 07-forest, 16-forest-signs):
# ragged crowns of jagged leaf clumps, firs of drooping sawtooth branch tiers, bushes.
# Per-face vertex colour baked in three tone steps (lit top / mid / dark under) for
# shaders/painterly_world.gdshader. All models 1 m tall, base at origin, Z up.
# blender -b --python tools/foliage_kit.py -- <out_dir> [preview_dir]
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PREV = a[1] if len(a) > 1 else ""
rng = random.Random(11)


def hexc(h, j=0.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    k = 1 + rng.uniform(-j, j)
    return tuple(min(1, max(0, x * k)) ** 2.2 for x in c) + (1.0,)


SUN = Vector((-.45, .25, .86)).normalized()
LEAF = ["#3c6e35", "#5e9a3c", "#8fbf3e", "#bcd255"]       # dark, mid, lit, highlight
PINE = ["#1f4a35", "#2c6444", "#437f4b", "#6ea85a"]
BARK = "#5a3f2e"
BARK_DARK = "#3c2a22"


def tone(n, pal, j=.06):
    d = n.normalized().dot(SUN)
    i = 0 if d < -.15 else (1 if d < .35 else (2 if d < .8 else 3))
    return hexc(pal[i], j)


class Kit:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def tri(self, p, col):
        i = len(self.v)
        self.v += [Vector(x) for x in p]
        self.f.append((i, i + 1, i + 2))
        self.c.append(col)

    def ftri(self, p, pal):
        n = (p[1] - p[0]).cross(p[2] - p[0])
        if n.length < 1e-9: return
        self.tri(p, tone(n, pal))

    def prism(self, base, r0, r1, h, sides, col):
        base = Vector(base)
        for k in range(sides):
            a0, a1 = k / sides * math.tau, (k + 1) / sides * math.tau
            p0 = base + Vector((math.cos(a0) * r0, math.sin(a0) * r0, 0))
            p1 = base + Vector((math.cos(a1) * r0, math.sin(a1) * r0, 0))
            q0 = base + Vector((math.cos(a0) * r1, math.sin(a0) * r1, h))
            q1 = base + Vector((math.cos(a1) * r1, math.sin(a1) * r1, h))
            sh = .85 + .15 * math.cos(a0 - 2.6)
            cc = tuple(x * sh for x in col[:3]) + (1.0,)
            self.tri([p0, p1, q1], cc); self.tri([p0, q1, q0], cc)

    def clump(self, c, r, pal, spikes=.6, squash=.85):
        """Jagged leaf clump: displaced icosphere + leaf spikes on the outline."""
        c = Vector(c)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        off = {v.index: 1 + rng.uniform(-.22, .18) for v in bm.verts}
        P = {v.index: c + Vector((v.co.x * r * off[v.index], v.co.y * r * off[v.index], v.co.z * r * squash * off[v.index])) for v in bm.verts}
        for f in bm.faces:
            q = [P[v.index] for v in f.verts]
            n = (q[1] - q[0]).cross(q[2] - q[0])
            if n.dot(q[0] - c) < 0: q = [q[0], q[2], q[1]]; n = -n
            n.normalize()
            if n.z < -.55 and rng.random() < .5:
                self.ftri(q, pal); continue
            if rng.random() < spikes:
                m = (q[0] + q[1] + q[2]) / 3
                side = Vector((n.x, n.y, 0))
                tip = m + n * r * rng.uniform(.12, .3) + Vector((0, 0, -r * .12)) + side * r * .05
                for k in range(3):
                    self.ftri([q[k], q[(k + 1) % 3], tip], pal)
            else:
                self.ftri(q, pal)
        bm.free()

    def build(self, name):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in self.v]
        lay = bm.loops.layers.color.new("Color")
        for face, col in zip(self.f, self.c):
            try:
                bf = bm.faces.new([vs[i] for i in face])
            except ValueError:
                continue
            for l in bf.loops: l[lay] = col
        bm.to_mesh(me); bm.free()
        for p in me.polygons: p.use_smooth = False
        me.color_attributes.active_color_name = "Color"
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new(name + "_vc")
        mat.use_nodes = True
        nt = mat.node_tree
        attr = nt.nodes.new("ShaderNodeVertexColor"); attr.layer_name = "Color"
        bsdf = nt.nodes["Principled BSDF"]
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 1
        me.materials.append(mat)
        me.calc_loop_triangles()
        print("REPORT", name, "tris", len(me.loop_triangles))
        return ob


def leafy(seed, n, spread):
    """Broadleaf tree: short trunk with two limbs, crown of ragged clumps."""
    rng.seed(seed)
    k = Kit()
    k.prism((0, 0, -.05), .045, .03, .5, 6, hexc(BARK))
    for s in (-1, 1):
        k.prism((0, 0, .38), .025, .012, .22, 4, hexc(BARK_DARK))
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-.4, .4)
        rr = spread * rng.uniform(.3, 1.)
        z = .62 + rng.uniform(-.05, .2) - rr * .15
        k.clump((math.cos(a) * rr, math.sin(a) * rr, z), rng.uniform(.17, .24), LEAF)
    k.clump((0, 0, .82), .22, LEAF)
    return k


def fir(seed, tiers):
    """Fir: tiers of drooping branches with sawtooth outer edges."""
    rng.seed(seed)
    k = Kit()
    k.prism((0, 0, -.05), .03, .012, 1.0, 5, hexc(BARK_DARK))
    for t in range(tiers):
        f = t / (tiers - 1)
        y = .16 + f * .74
        r = .36 * (1 - f) ** .9 + .05
        nb = max(5, int(9 - f * 4))
        a0 = rng.uniform(0, math.tau)
        top = Vector((0, 0, y + .1 + .05 * (1 - f)))
        for b in range(nb):
            a = a0 + b / nb * math.tau + rng.uniform(-.15, .15)
            w = math.tau / nb * .62
            rr = r * rng.uniform(.85, 1.1)
            droop = -.09 - .05 * (1 - f)

            def P(ang, rad, dz=0.):
                return Vector((math.cos(ang) * rad, math.sin(ang) * rad, y + droop * rad / r + dz))
            pts = [P(a - w, rr * .55), P(a - w * .55, rr * .82, .01), P(a - w * .35, rr * .68),
                   P(a - w * .12, rr * 1.02), P(a, rr * .86), P(a + w * .12, rr * 1.04),
                   P(a + w * .35, rr * .7), P(a + w * .55, rr * .84, .01), P(a + w, rr * .55)]
            for i in range(len(pts) - 1):
                k.ftri([top, pts[i], pts[i + 1]], PINE)
            under = Vector((0, 0, y - .02))
            for i in range(0, len(pts) - 1, 2):
                k.tri([under, pts[min(i + 2, len(pts) - 1)], pts[i]], hexc(PINE[0], .05))
    return k


def bush(seed, n):
    rng.seed(seed)
    k = Kit()
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-.5, .5)
        rr = rng.uniform(.1, .32)
        k.clump((math.cos(a) * rr, math.sin(a) * rr, .3 + rng.uniform(-.05, .12)), rng.uniform(.25, .36), LEAF, .7, .75)
    return k


MODELS = [("tree_a", lambda: leafy(3, 6, .3)), ("tree_b", lambda: leafy(5, 5, .26)),
          ("fir_a", lambda: fir(7, 7)), ("fir_b", lambda: fir(9, 6)),
          ("bush_a", lambda: bush(13, 4)), ("bush_b", lambda: bush(17, 3))]

bpy.ops.wm.read_factory_settings(use_empty=True)
for name, fn in MODELS:
    for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
    ob = fn().build(name)
    lo = min(v.co.z for v in ob.data.vertices); hi = max(v.co.z for v in ob.data.vertices)
    s = 1.0 / (hi - max(lo, 0.0)) if name.startswith(("tree", "fir")) else 1.0 / (hi - lo) * .9
    ob.data.transform(Matrix.Scale(s, 4))
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = f"{OUT}/{name}.glb"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_yup=True, export_materials="EXPORT")
    print("REPORT out", path)
    if PREV:
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 600, 600
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
        cam.location = Vector((1.5, -2.0, 1.1)); cam.rotation_euler = (Vector((0, 0, .5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3
        sun.rotation_euler = (math.radians(35), 0, math.radians(-30)); sc.collection.objects.link(sun)
        w = bpy.data.worlds.new("w"); w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .75, 1); sc.world = w
        sc.render.filepath = f"{PREV}/{name}.png"
        bpy.ops.render.render(write_still=True)
