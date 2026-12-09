# Blender headless: Mestia breakable props — apple crate, wine barrel, milk
# churn, mailbox, wattle fence, square bale, scarecrow. Low-poly with per-face
# vertex colours for shaders/painterly_world.gdshader (same as mestia_kit.py).
# blender -b --python tools/props_kit.py -- <out_dir> [preview_dir]
# Origin at the base centre; Blender X = width, Y = depth, Z = up.
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PREV = a[1] if len(a) > 1 else ""
rng = random.Random(1209)


def hexc(h, j=0.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    k = 1 + rng.uniform(-j, j)
    return tuple(min(1, max(0, x * k)) for x in c) + (1.0,)


WOOD = ["#a8754a", "#9a6a3e", "#b07d4f", "#94653c"]
WOOD_DARK = "#6b4426"
GREY_WOOD = ["#8f8579", "#9b9083", "#857b70"]
IRON = "#3b3a3d"
TWIG = ["#7a5a3a", "#6e5034", "#86664a", "#5f4630"]
STRAW = ["#e3c46a", "#d9b85a", "#ead07a", "#cfae52"]
ALU = ["#b9bec4", "#c6cacf", "#aeb3b9"]
BLUE = "#3d6fb0"


class Kit:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def poly(self, p, col):
        i = len(self.v)
        self.v += [Vector(x) for x in p]
        self.f.append(tuple(range(i, i + len(p))))
        self.c.append(col)

    def box(self, c, s, col, rot=Matrix.Identity(3), skip=()):
        c = Vector(c); h = Vector(s) / 2
        P = [rot @ Vector((x * h.x, y * h.y, z * h.z)) + c for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        F = {"-x": (0, 1, 3, 2), "+x": (4, 6, 7, 5), "-y": (0, 4, 5, 1), "+y": (2, 3, 7, 6), "-z": (0, 2, 6, 4), "+z": (1, 5, 7, 3)}
        for k, q in F.items():
            if k in skip: continue
            self.poly([P[i] for i in q], col() if callable(col) else col)

    def prism(self, a, b, r, n, col, r2=None):
        """Closed n-sided rod from a to b (stakes, rods, posts)."""
        a = Vector(a); b = Vector(b); d = (b - a).normalized()
        u = d.orthogonal().normalized(); w = d.cross(u)
        r2 = r if r2 is None else r2
        ring = lambda o, rr: [o + (u * math.cos(t) + w * math.sin(t)) * rr for t in [2 * math.pi * k / n for k in range(n)]]
        A = ring(a, r); B = ring(b, r2)
        for k in range(n):
            j = (k + 1) % n
            self.poly([A[k], A[j], B[j], B[k]], col() if callable(col) else col)
        self.poly(list(reversed(A)), col() if callable(col) else col)
        self.poly(B, col() if callable(col) else col)

    def lathe(self, prof, n, col, z0=0.0, cap_top=True, cap_bot=True, phase=0.0):
        """Surface of revolution through (r, z) points; per-face colour callable(k, j)."""
        rings = [[Vector((r * math.cos(2 * math.pi * k / n + phase), r * math.sin(2 * math.pi * k / n + phase), z + z0)) for k in range(n)] for r, z in prof]
        for j in range(len(rings) - 1):
            for k in range(n):
                q = (k + 1) % n
                self.poly([rings[j][k], rings[j][q], rings[j + 1][q], rings[j + 1][k]], col(k, j))
        if cap_bot: self.poly(list(reversed(rings[0])), col(0, -1))
        if cap_top: self.poly(rings[-1], col(0, len(prof)))

    def ball(self, c, r, col, sub=1):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
        for f in bm.faces:
            self.poly([Vector(c) + v.co for v in f.verts], col() if callable(col) else col)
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
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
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


def wood(j=.08, pal=WOOD):
    return lambda: hexc(rng.choice(pal), j)


# ---- apple crate 0.8 x 0.55 x 0.5 --------------------------------------------
def crate():
    k = Kit(); W, D, H = .8, .55, .5
    for sx in (-1, 1):
        for sy in (-1, 1):
            k.box((sx * (W / 2 - .03), sy * (D / 2 - .03), H / 2), (.06, .06, H), hexc(WOOD_DARK, .06))
    # Slats with gaps on the long and short sides; a bottom of three boards.
    for z in (.07, .24, .41):
        for sy in (-1, 1):
            k.box((0, sy * (D / 2 - .012), z), (W - .1, .024, .12), wood())
        for sx in (-1, 1):
            k.box((sx * (W / 2 - .012), 0, z), (.024, D - .1, .12), wood())
    for y in (-.17, 0, .17):
        k.box((0, y, .012), (W - .04, .15, .024), wood(.05))
    # Hand-holes as dark patches on the short ends.
    for sx in (-1, 1):
        k.box((sx * (W / 2 + .001), 0, .41), (.004, .14, .045), hexc("#3a2616"))
    # Heaped apples: red, yellow and green, slightly mounded in the middle.
    cols = ["#c8352b", "#d94a2c", "#b42a25", "#e8b23a", "#9fbf3e", "#c8352b"]
    for i in range(7):
        for jx in range(5):
            x = -W / 2 + .1 + i * (W - .2) / 6
            y = -D / 2 + .1 + jx * (D - .2) / 4
            mound = .03 * (1 - (x / (W / 2)) ** 2) * (1 - (y / (D / 2)) ** 2)
            z = H - .05 + mound + rng.uniform(-.015, .02)
            k.ball((x + rng.uniform(-.02, .02), y + rng.uniform(-.02, .02), z), .058, lambda: hexc(rng.choice(cols), .1))
    return k.build("crate")


# ---- wine barrel r .31 h .92 --------------------------------------------------
def barrel():
    k = Kit(); n = 14; H = .92; R = .27
    prof = [(R * (1 + .15 * math.sin(math.pi * z / H)), z) for z in [H * j / 6 for j in range(7)]]
    stave = [hexc(rng.choice(WOOD), .1) for _ in range(n)]
    k.lathe(prof, n, lambda kk, j: stave[kk] if 0 <= j < 6 else hexc(WOOD_DARK, .05))
    # Hoops sit a touch outside the staves.
    for z in (.08, .3, .62, .84):
        r = R * (1 + .15 * math.sin(math.pi * z / H)) + .008
        k.lathe([(r, z - .025), (r, z + .025)], n, lambda kk, j: hexc(IRON, .1), cap_top=False, cap_bot=False)
    # Lid boards and a bung.
    for i in range(-2, 3):
        k.box((i * .1, 0, H + .004), (.09, .46 - abs(i) * .09, .01), wood(.06))
    k.box((0, .12, H + .012), (.05, .05, .02), hexc("#3a2616"))
    return k.build("barrel")


# ---- milk churn r .17 h .62 ---------------------------------------------------
def churn():
    k = Kit(); n = 12
    prof = [(.15, 0), (.17, .02), (.17, .36), (.165, .40), (.1, .47), (.085, .52), (.085, .56)]
    k.lathe(prof, n, lambda kk, j: hexc(ALU[kk % 3], .05))
    k.lathe([(.105, .56), (.105, .6), (.06, .62)], n, lambda kk, j: hexc("#9ca2a9", .05), z0=0)
    for sx in (-1, 1):  # handles
        k.prism((sx * .1, -.04, .47), (sx * .16, -.04, .5), .012, 5, hexc(IRON))
        k.prism((sx * .1, .04, .47), (sx * .16, .04, .5), .012, 5, hexc(IRON))
        k.prism((sx * .16, -.04, .5), (sx * .16, .04, .5), .014, 5, hexc(IRON))
    # A painted band so it reads from the road.
    k.lathe([(.172, .2), (.172, .26)], n, lambda kk, j: hexc("#c23b2b", .05), cap_top=False, cap_bot=False)
    return k.build("churn")


# ---- mailbox on a post 0.45 x 1.3 ---------------------------------------------
def mailbox():
    k = Kit()
    k.box((0, 0, .5), (.08, .08, 1.0), wood(.06, GREY_WOOD))
    k.box((0, .05, .86), (.06, .14, .05), hexc(WOOD_DARK))  # bracket
    k.box((0, 0, 1.05), (.42, .26, .32), hexc(BLUE, .04))
    # Slanted lid and the dark slot, a white envelope badge.
    roof = Matrix.Rotation(math.radians(-14), 3, "X")
    k.box((0, .0, 1.235), (.46, .3, .04), hexc("#2f5a94", .04), roof)
    k.box((0, -.131, 1.13), (.22, .004, .03), hexc("#1a1c22"))
    k.box((0, -.132, 1.02), (.14, .004, .09), hexc("#f1ece0"))
    k.poly([(-.07, -.1345, 1.065), (.07, -.1345, 1.065), (0, -.1345, 1.02)], hexc("#c9c2b2"))
    return k.build("mailbox")


# ---- Svan wattle fence 3.0 x 1.1 ----------------------------------------------
def wattle():
    k = Kit(); W = 3.0
    xs = [-1.45, -.72, 0, .72, 1.45]
    for x in xs:
        lean = rng.uniform(-.03, .03)
        k.prism((x, 0, -.02), (x + lean, lean * .5, 1.15 + rng.uniform(-.05, .06)), .04, 6, wood(.08, GREY_WOOD), .03)
    # Woven rods: each passes in front of one stake and behind the next.
    for row in range(12):
        z = .12 + row * .08
        pts = []
        for i in range(17):
            x = -W / 2 + W * i / 16
            ph = (x - xs[0]) / .72 * math.pi + row * math.pi
            pts.append(Vector((x, .045 * math.cos(ph), z + .012 * math.sin(i * 1.7 + row))))
        col = hexc(rng.choice(TWIG), .12)
        for i in range(16):
            k.prism(pts[i], pts[i + 1], .027, 4, col)
    return k.build("wattle")


# ---- square bale 1.0 x 0.5 x 0.45 ---------------------------------------------
def bale():
    k = Kit(); W, D, H = 1.0, .5, .45
    # Layered flakes: thin slabs along X, each its own straw shade.
    n = 7
    for i in range(n):
        x = -W / 2 + (i + .5) * W / n
        k.box((x, 0, H / 2), (W / n - .006, D + rng.uniform(-.01, .02), H + rng.uniform(-.01, .02)), lambda: hexc(rng.choice(STRAW), .08))
    for y in (-.13, .13):  # twine
        k.box((0, y, H + .008), (W + .01, .02, .012), hexc("#c0392b"))
        for sx in (-1, 1):
            k.box((sx * (W / 2 + .008), y, H / 2), (.012, .02, H + .01), hexc("#c0392b"))
    # Loose straw ends sticking out.
    for _ in range(14):
        x = rng.uniform(-W / 2, W / 2); sy = rng.choice((-1, 1))
        a = Vector((x, sy * D / 2, rng.uniform(.05, H - .05)))
        b = a + Vector((rng.uniform(-.06, .06), sy * rng.uniform(.04, .1), rng.uniform(-.03, .05)))
        k.prism(a, b, .006, 3, hexc(rng.choice(STRAW), .1))
    return k.build("bale_sq")


# ---- scarecrow 1.3 x 1.9 ------------------------------------------------------
def scarecrow():
    k = Kit()
    k.prism((0, 0, -.1), (0, 0, 1.75), .045, 6, wood(.06, GREY_WOOD))
    k.prism((-.62, 0, 1.35), (.62, 0, 1.35), .035, 6, wood(.06, GREY_WOOD))
    # Patched shirt: a flared body and two sleeves, a red and a blue patch.
    k.lathe([(.2, .82), (.24, 1.0), (.2, 1.3), (.13, 1.42)], 8, lambda kk, j: hexc("#4f7a9e", .07), cap_bot=True, cap_top=True)
    k.lathe([(.135, 1.38), (.15, 1.43), (.1, 1.46)], 8, lambda kk, j: hexc("#c9483a", .05), cap_bot=False)
    for sx in (-1, 1):
        k.prism((sx * .12, 0, 1.35), (sx * .5, 0, 1.33), .085, 6, hexc("#4f7a9e", .06), .07)
        for t in range(4):  # straw hands
            k.prism((sx * .52, 0, 1.33), (sx * rng.uniform(.6, .66), rng.uniform(-.05, .05), 1.33 + rng.uniform(-.1, .03)), .012, 3, hexc(rng.choice(STRAW)))
    k.box((.07, -.21, 1.06), (.12, .02, .12), hexc("#d9a43a"))
    # Sack head with stitched eyes, a wide-brimmed felt hat.
    k.ball((0, 0, 1.56), .15, lambda: hexc("#cdb68a", .06))
    for sx in (-1, 1):
        k.box((sx * .055, -.14, 1.6), (.04, .02, .012), hexc("#2c2a2e"))
    k.box((0, -.145, 1.5), (.09, .02, .01), hexc("#2c2a2e"))
    k.lathe([(.27, 1.68), (.27, 1.7), (.13, 1.7), (.12, 1.84), (.06, 1.86)], 10, lambda kk, j: hexc("#5b4a3c", .06))
    k.lathe([(.08, .8), (.0, .78)], 5, lambda kk, j: hexc(rng.choice(STRAW)), cap_top=False)
    return k.build("scarecrow")


bpy.ops.wm.read_factory_settings(use_empty=True)
for fn in (crate, barrel, churn, mailbox, wattle, bale, scarecrow):
    for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
    ob = fn()
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = f"{OUT}/{ob.name}.glb"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_yup=True, export_materials="EXPORT")
    print("REPORT out", path)
    if PREV:
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 480, 480
        lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
        c = (lo + hi) / 2; r = (hi - lo).length
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
        cam.location = c + Vector((r * .75, -r * 1.1, r * .5))
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.5
        sun.rotation_euler = (math.radians(50), 0, math.radians(35)); sc.collection.objects.link(sun)
        w = bpy.data.worlds.new("w"); w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.6, .62, .7, 1); sc.world = w
        sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else sc.render.engine
        sc.render.filepath = f"{PREV}/{ob.name}.png"
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(cam); bpy.data.objects.remove(sun)
