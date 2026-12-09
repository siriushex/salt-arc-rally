# Blender headless: animals in the Truckful style (docs/plans/2026-12-08-truckful-look.md,
# шаг 4; ref references/screens/2026-12-08_18-sheep-on-road): sheep are round mint-white
# fleece clumps with a small dark face and thin legs; cows are rounded brown bodies with
# pale patches. Per-face vertex colour in four tone steps by sun (as tools/foliage_kit.py).
# Forward = +Y in Blender (-Z in Godot), base at origin, real size in metres.
# blender -b --python tools/animal_kit.py -- <out_dir> [preview_dir]
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PREV = a[1] if len(a) > 1 else ""
rng = random.Random(21)


def hexc(h, j=0.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    k = 1 + rng.uniform(-j, j)
    return tuple(min(1, max(0, x * k)) ** 2.2 for x in c) + (1.0,)


SUN = Vector((-.45, .25, .86)).normalized()
FLEECE = ["#b9ddd3", "#d9eee7", "#eff8f3", "#ffffff"]
FACE = ["#2e2b33", "#3d3a42", "#514d56", "#645f69"]
COW = ["#5e3b2a", "#83553a", "#a57048", "#c48d5c"]
PALE = ["#a9a191", "#cfc6b5", "#e9e1d1", "#fbf5e9"]
HOOF = "#2b2626"
PINK = "#d98c8c"


def tone(n, pal, j=.05):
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

    def blob(self, c, s, pal, spikes=0., spike_len=.2, jit=.12, sub=2, paint=None):
        """Displaced icosphere scaled by s=(x,y,z); spikes make fleece tufts.
        paint(point)->palette overrides the palette per face (cow patches)."""
        c = Vector(c); s = Vector(s)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        off = {v.index: 1 + rng.uniform(-jit, jit) for v in bm.verts}
        P = {v.index: c + Vector((v.co.x * s.x, v.co.y * s.y, v.co.z * s.z)) * off[v.index] for v in bm.verts}
        r = min(s)
        for f in bm.faces:
            q = [P[v.index] for v in f.verts]
            n = (q[1] - q[0]).cross(q[2] - q[0])
            if n.dot(q[0] - c) < 0: q = [q[0], q[2], q[1]]; n = -n
            n.normalize()
            m = (q[0] + q[1] + q[2]) / 3
            pl = paint(m) if paint else pal
            if spikes and n.z > -.5 and rng.random() < spikes:
                tip = m + n * r * rng.uniform(.5, 1.) * spike_len
                for k in range(3):
                    self.ftri([q[k], q[(k + 1) % 3], tip], pl)
            else:
                self.ftri(q, pl)
        bm.free()

    def leg(self, base, r, h, col):
        base = Vector(base)
        for k in range(5):
            a0, a1 = k / 5 * math.tau, (k + 1) / 5 * math.tau
            p0 = base + Vector((math.cos(a0) * r, math.sin(a0) * r, 0))
            p1 = base + Vector((math.cos(a1) * r, math.sin(a1) * r, 0))
            q0 = p0 + Vector((0, 0, h)); q1 = p1 + Vector((0, 0, h))
            sh = .8 + .2 * math.cos(a0 - 2.6)
            cc = tuple(x * sh for x in col[:3]) + (1.0,)
            self.tri([p0, p1, q1], cc); self.tri([p0, q1, q0], cc)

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


def sheep(seed, head_down):
    """~1.05 m long, ~0.95 m tall: a round fleece cloud on thin dark legs."""
    rng.seed(seed)
    k = Kit()
    for x in (-.15, .15):
        for y in (-.27, .27):
            k.leg((x, y, 0), .035, .4, hexc(FACE[0]))
    k.blob((0, 0, .62), (.36, .5, .34), FLEECE, spikes=.9, spike_len=.3, jit=.1, sub=3)
    k.blob((0, -.08, .84), (.27, .34, .17), FLEECE, spikes=.9, spike_len=.35, jit=.12, sub=2)
    hz = .5 if head_down else .72
    hy = .58 if head_down else .55
    k.blob((0, hy, hz), (.11, .17, .12), FACE, jit=.08, sub=1)
    k.blob((0, hy - .08, hz + .1), (.13, .1, .07), FLEECE, spikes=.6, spike_len=.3, sub=1)
    for s in (-1, 1):
        e = Vector((s * .15, hy - .1, hz + .03))
        k.tri([e, e + Vector((s * .13, -.02, .03)), e + Vector((s * .02, -.08, -.04))], hexc(PINK))
        k.tri([e, e + Vector((s * .02, -.08, -.04)), e + Vector((s * .13, -.02, .03))], hexc(PINK, .05))
    return k


def cow(seed):
    """~2.0 m long, ~1.4 m tall: rounded body, pale patches, pale muzzle, horns."""
    rng.seed(seed)
    k = Kit()
    spots = [Vector((rng.choice((-.45, .45)) * rng.uniform(.6, 1.), rng.uniform(-.7, .7), rng.uniform(.85, 1.3))) for _ in range(4)]

    def patch(m):
        return PALE if any((m - s).length < .36 for s in spots) else COW
    for x in (-.24, .24):
        for y in (-.58, .58):
            k.leg((x, y, 0), .075, .12, hexc(HOOF))
            k.leg((x, y, .12), .075, .6, hexc(COW[1]))
    k.blob((0, 0, 1.0), (.46, .9, .42), None, jit=.06, sub=3, paint=patch)
    k.blob((0, -.15, .74), (.18, .22, .1), PALE, jit=.05, sub=1)
    k.blob((0, .98, 1.12), (.22, .3, .25), COW, jit=.06, sub=2)
    k.blob((0, 1.22, .98), (.19, .14, .14), PALE, jit=.05, sub=1)
    for s in (-1, 1):
        h = Vector((s * .17, .92, 1.34))
        k.tri([h + Vector((0, -.05, 0)), h + Vector((0, .05, 0)), h + Vector((s * .16, 0, .1))], hexc(PALE[3]))
        k.tri([h + Vector((0, .05, 0)), h + Vector((0, -.05, 0)), h + Vector((s * .16, 0, .1))], hexc(PALE[1]))
        e = Vector((s * .22, .86, 1.2))
        k.tri([e, e + Vector((s * .16, -.04, -.02)), e + Vector((s * .02, -.06, -.1))], hexc(COW[2]))
        k.tri([e, e + Vector((s * .02, -.06, -.1)), e + Vector((s * .16, -.04, -.02))], hexc(COW[1]))
    t = Vector((0, -.86, 1.2))
    k.leg(t + Vector((0, -.04, -.6)), .025, .6, hexc(COW[0]))
    return k


MODELS = [("sheep_a", lambda: sheep(3, False)), ("sheep_b", lambda: sheep(5, True)),
          ("cow_a", lambda: cow(7)), ("cow_b", lambda: cow(11))]

bpy.ops.wm.read_factory_settings(use_empty=True)
for name, fn in MODELS:
    for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
    ob = fn().build(name)
    lo = min(v.co.z for v in ob.data.vertices)
    ob.data.transform(Matrix.Translation((0, 0, -lo)))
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
        d = 4.2 if name.startswith("cow") else 2.2
        cam.location = Vector((d * .9, d * .5, d * .75))
        cam.rotation_euler = (Vector((0, 0, .5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3
        sun.rotation_euler = (math.radians(35), 0, math.radians(-30)); sc.collection.objects.link(sun)
        w = bpy.data.worlds.new("w"); w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.35, .45, .2, 1); sc.world = w
        sc.render.filepath = f"{PREV}/{name}.png"
        bpy.ops.render.render(write_still=True)
