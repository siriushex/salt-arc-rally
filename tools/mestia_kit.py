# Blender headless: Mestia kit — Svan tower and village house, low-poly with
# per-stone vertex colours for shaders/painterly_world.gdshader.
# blender -b --python tools/mestia_kit.py -- <out_dir> [preview_dir]
# Refs: docs/concept_v3/characters/tower_ref.png, house_ref.png, sketches_v6.
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PREV = a[1] if len(a) > 1 else ""
rng = random.Random(7)


def hexc(h, j=0.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    k = 1 + rng.uniform(-j, j)
    return tuple(min(1, max(0, x * k)) for x in c) + (1.0,)


STONE = ["#a5957f", "#ad9c84", "#9c8c77", "#b3a38a", "#988873", "#a99880"]
MORTAR = "#6f665b"
SLATE = ["#5d6068", "#676a72", "#545760", "#71737a"]
WOOD = "#9a6a3e"
WOOD_DARK = "#6b4426"
SHADOW = "#2c2a2e"


class Kit:
    def __init__(self):
        self.v = []
        self.f = []
        self.c = []

    def quad(self, p, col):
        i = len(self.v)
        self.v += [Vector(x) for x in p]
        self.f.append((i, i + 1, i + 2, i + 3))
        self.c.append(col)

    def tri(self, p, col):
        i = len(self.v)
        self.v += [Vector(x) for x in p]
        self.f.append((i, i + 1, i + 2))
        self.c.append(col)

    def box(self, c, s, col, rot=Matrix.Identity(3), sides=None):
        c = Vector(c); h = Vector(s) / 2
        P = [rot @ Vector((x * h.x, y * h.y, z * h.z)) + c for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        F = {"-x": (0, 1, 3, 2), "+x": (4, 6, 7, 5), "-y": (0, 4, 5, 1), "+y": (2, 3, 7, 6), "-z": (0, 2, 6, 4), "+z": (1, 5, 7, 3)}
        for k, q in F.items():
            if sides and k not in sides: continue
            self.quad([P[i] for i in q], col if not callable(col) else col())

    def wall(self, o, u, v, nu, nv, pal, jit=0.0, rows=None, stagger=True):
        """Grid of stone cells on the plane o + s*u + t*v; per-cell colour,
        staggered courses, slight relief so courses catch the light."""
        o = Vector(o); u = Vector(u); v = Vector(v)
        n = u.cross(v).normalized()
        for j in range(nv):
            off = .5 if (stagger and j % 2) else 0
            cuts = [0] + [min(1, (i + off) / nu) for i in range(1, nu + 1)]
            if off: cuts = [0] + [(i + off) / nu for i in range(0, nu)] + [1]
            cuts = sorted(set(max(0, min(1, x)) for x in cuts))
            t0, t1 = j / nv, (j + 1) / nv
            for i in range(len(cuts) - 1):
                s0, s1 = cuts[i], cuts[i + 1]
                d = n * rng.uniform(0, jit)
                p = [o + u * s0 + v * t0 + d, o + u * s1 + v * t0 + d, o + u * s1 + v * t1 + d, o + u * s0 + v * t1 + d]
                self.quad(p, hexc(rng.choice(pal), .06))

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
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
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


def tower():
    k = Kit()
    H, B, T = 18.0, 3.1, 2.55          # height, base width, top width
    lean = Vector((.18, -.1, 0))
    def at(z, x, y):
        w = B + (T - B) * z / H
        return Vector((x * w / 2, y * w / 2, z)) + lean * (z / H)
    rows = 20
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        # Stone faces: each course is one band split into 3-4 stones.
        for j in range(rows):
            z0, z1 = H * j / rows, H * (j + 1) / rows
            nu = 3 if j % 2 else 4
            for i in range(nu):
                s0, s1 = -1 + 2 * i / nu, -1 + 2 * (i + 1) / nu
                p = [R @ at(z0, s0, -1), R @ at(z0, s1, -1), R @ at(z1, s1, -1), R @ at(z1, s0, -1)]
                k.quad(p, hexc(rng.choice(STONE), .05))
        # Arrow slits.
        for z in (6.5, 11.5):
            c = R @ at(z, 0, -1) + (R @ Vector((0, -.03, 0)))
            k.box(c, (.2, .08, .8), hexc(SHADOW), R)
    # Corbels and the wider fighting gallery.
    g0 = H
    gw = T * 1.18
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        for i in range(5):
            x = -gw / 2 + gw * (i + .5) / 5
            k.box(lean + R @ Vector((x, -T / 2 - .12, g0 - .2)), (.24, .3, .35), hexc(STONE[2], .05), R, ["-y", "+z", "-z", "-x", "+x"])
    # Gallery walls with arched openings (dark arches on light stone).
    gh = 2.0
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        o = lean + R @ Vector((-gw / 2, -gw / 2, g0))
        k.wall(o, R @ Vector((gw, 0, 0)), R @ Vector((0, 0, gh)), 4, 3, STONE, .0)
        for i in range(3):
            x = -gw / 2 + gw * (i + 1) / 4
            c = lean + R @ Vector((x, -gw / 2 - .02, g0 + 1.0))
            k.box(c, (.42, .04, .9), hexc(SHADOW), R, ["-y"])
            # round top: a fan of 4 triangles
            top = c + R @ Vector((0, 0, .45))
            pts = [top + R @ Vector((math.cos(a) * .21, 0, math.sin(a) * .21)) for a in [i * math.pi / 4 for i in range(5)]]
            for q in range(4):
                k.tri([top, pts[q + 1], pts[q]], hexc(SHADOW))
    # Overhanging pyramidal slate roof with tile rows.
    rz = g0 + gh
    over = gw / 2 + .35
    peak = Vector((0, 0, rz + 1.9)) + lean
    n = 4
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        for j in range(n):
            t0, t1 = j / n, (j + 1) / n
            e0 = lean + R @ Vector((0, -over * (1 - t0), rz + 1.9 * t0))
            e1 = lean + R @ Vector((0, -over * (1 - t1), rz + 1.9 * t1))
            w0, w1 = over * (1 - t0), over * (1 - t1)
            drop = R @ Vector((0, -.06, -.08))
            p = [e0 + R @ Vector((-w0, 0, 0)) + drop, e0 + R @ Vector((w0, 0, 0)) + drop, e1 + R @ Vector((w1, 0, 0)), e1 + R @ Vector((-w1, 0, 0))]
            k.quad(p, hexc(rng.choice(SLATE), .05))
        # Eave underside (dark).
        a0 = lean + R @ Vector((-over, -over, rz)); a1 = lean + R @ Vector((over, -over, rz))
        b0 = lean + R @ Vector((-gw / 2, -gw / 2, rz)); b1 = lean + R @ Vector((gw / 2, -gw / 2, rz))
        k.quad([a0 + Vector((0, 0, -.08)), b0, b1, a1 + Vector((0, 0, -.08))], hexc("#3e3a38"))
    return k.build("tower")


def house():
    k = Kit()
    W, D, H1 = 7.6, 5.6, 4.2           # stone floor
    H2 = 2.6                            # wooden floor
    # Stone ground floor: courses with uneven stones, slight relief.
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        L = W if side % 2 == 0 else D
        Dd = D if side % 2 == 0 else W
        o = R @ Vector((-L / 2, -Dd / 2, 0))
        k.wall(o, R @ Vector((L, 0, 0)), R @ Vector((0, 0, H1)), int(L / .7), 7, STONE, .04)
    # Corner quoins: big light blocks.
    for sx in (-1, 1):
        for sy in (-1, 1):
            for j in range(4):
                z = .5 + j * 1.05
                k.box((sx * (W / 2 - .02), sy * (D / 2 - .02), z), (.5 if j % 2 else .32, .32 if j % 2 else .5, .5), hexc(STONE[3], .04))
    # Door and windows on the front (-y).
    k.box((1.6, -D / 2 - .05, 1.05), (1.25, .12, 2.1), hexc(WOOD_DARK))
    k.box((1.6, -D / 2 - .1, 1.05), (1.05, .05, 1.9), hexc(WOOD))
    for i in range(4):
        k.box((1.6 - .39 + i * .26, -D / 2 - .13, 1.05), (.04, .03, 1.85), hexc(WOOD_DARK))
    k.box((1.6, -D / 2 - .14, 2.2), (1.5, .2, .18), hexc(WOOD_DARK))
    for x in (-1.9,):
        k.box((x, -D / 2 - .04, 2.1), (.95, .1, 1.05), hexc(WOOD_DARK))
        k.box((x, -D / 2 - .08, 2.1), (.75, .04, .85), hexc(SHADOW))
        k.box((x, -D / 2 - .1, 2.1), (.06, .03, .85), hexc(WOOD_DARK))
    # Side windows.
    for sx in (-1, 1):
        k.box((sx * (W / 2 + .03), 0, 2.4), (.1, .8, .9), hexc(WOOD_DARK))
        k.box((sx * (W / 2 + .06), 0, 2.4), (.04, .6, .7), hexc(SHADOW))
    # Floor beam and the wooden upper floor (vertical planks).
    k.box((0, 0, H1 + .12), (W + .3, D + .3, .24), hexc(WOOD_DARK))
    for side in range(4):
        R = Matrix.Rotation(side * math.pi / 2, 3, "Z")
        L = W if side % 2 == 0 else D
        Dd = D if side % 2 == 0 else W
        n = int(L / .32)
        for i in range(n):
            x0 = -L / 2 + L * i / n; x1 = -L / 2 + L * (i + 1) / n
            p = [R @ Vector((x0, -Dd / 2, H1 + .24)), R @ Vector((x1, -Dd / 2, H1 + .24)), R @ Vector((x1, -Dd / 2, H1 + H2)), R @ Vector((x0, -Dd / 2, H1 + H2))]
            k.quad(p, hexc(WOOD, .1))
    for x in (-1.9, 1.9):
        k.box((x, -D / 2 - .03, H1 + 1.4), (.95, .1, 1.05), hexc(WOOD_DARK))
        k.box((x, -D / 2 - .07, H1 + 1.4), (.75, .04, .85), hexc(SHADOW))
    # Balcony on the front: deck, brackets, posts, rail and balusters.
    by = -D / 2 - .75
    k.box((0, by, H1 + .2), (W * .88, 1.5, .14), hexc(WOOD))
    for x in (-2.8, -.95, .95, 2.8):
        k.box((x, by + .15, H1 - .35), (.16, 1.0, .16), hexc(WOOD_DARK), Matrix.Rotation(-.6, 3, "X"))
    for x in [-W * .44 + i * W * .88 / 7 for i in range(8)]:
        k.box((x, by - .68, H1 + .8), (.12, .12, 1.1), hexc(WOOD_DARK))
    k.box((0, by - .68, H1 + 1.32), (W * .9, .16, .1), hexc(WOOD))
    k.box((0, by - .68, H1 + .42), (W * .9, .12, .08), hexc(WOOD))
    for i in range(26):
        x = -W * .43 + i * W * .86 / 25
        k.box((x, by - .68, H1 + .86), (.05, .05, .82), hexc(WOOD, .08))
    # Roof posts holding the eave over the balcony.
    for x in (-2.8, 2.8):
        k.box((x, by - .68, H1 + 1.95), (.14, .14, 1.3), hexc(WOOD_DARK))
    # Gable roof of slate rows, ridge along X, wide eaves.
    rz = H1 + H2
    ov_y = D / 2 + 1.55; ov_x = W / 2 + .45
    rise = 1.7
    rows = 7
    for s in (-1, 1):
        for j in range(rows):
            t0, t1 = j / rows, (j + 1) / rows
            y0, y1 = s * ov_y * (1 - t0), s * ov_y * (1 - t1)
            z0, z1 = rz + .1 + rise * t0, rz + .1 + rise * t1
            p = [(-ov_x, y0, z0 - .07), (ov_x, y0, z0 - .07), (ov_x, y1, z1), (-ov_x, y1, z1)]
            if s > 0: p = p[::-1]
            col = hexc(rng.choice(SLATE), .05)
            k.quad(p, col)
            # Tile row lip (front face of the overlap).
            q = [(-ov_x, y0, z0 - .07), (-ov_x, y0, z0 + .02), (ov_x, y0, z0 + .02), (ov_x, y0, z0 - .07)]
            if s > 0: q = q[::-1]
            k.quad(q if s < 0 else q, hexc("#45474e"))
        # Underside.
        p = [(-ov_x, s * ov_y, rz + .03), (-ov_x, 0, rz + .03 + rise), (ov_x, 0, rz + .03 + rise), (ov_x, s * ov_y, rz + .03)]
        if s < 0: p = p[::-1]
        k.quad(p, hexc("#4a3a2c"))
    k.box((0, 0, rz + .1 + rise + .05), (2 * ov_x + .1, .3, .16), hexc("#4b4d54"))
    # Gable triangles (wood) at both ends.
    for sx in (-1, 1):
        p = [(sx * W / 2, -D / 2, rz), (sx * W / 2, D / 2, rz), (sx * W / 2, 0, rz + rise * (D / 2 / ov_y) + rise * (1 - D / 2 / ov_y))]
        if sx < 0: p = [p[1], p[0], p[2]]
        k.tri(p, hexc(WOOD, .05))
        # Purlins sticking out under the eave.
        for y in (-1.6, 0, 1.6):
            k.box((sx * (W / 2 + .3), y, rz + rise * (1 - abs(y) / ov_y) - .1), (.7, .16, .16), hexc(WOOD_DARK))
    # Rafter tails under the front eave.
    for i in range(9):
        x = -W / 2 + i * W / 8
        for s in (-1, 1):
            k.box((x, s * (D / 2 + .9), rz + .25), (.12, 1.4, .12), hexc(WOOD_DARK), Matrix.Rotation(-s * .32, 3, "X"))
    return k.build("house")


bpy.ops.wm.read_factory_settings(use_empty=True)
for fn in (tower, house):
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
        sc.render.resolution_x, sc.render.resolution_y = 800, 800
        lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
        c = (lo + hi) / 2; r = (hi - lo).length
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
        cam.location = c + Vector((r * .9, -r * 1.25, r * .55))
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.5
        sun.rotation_euler = (math.radians(50), 0, math.radians(35)); sc.collection.objects.link(sun)
        w = bpy.data.worlds.new("w"); w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.6, .62, .7, 1); sc.world = w
        sc.render.filepath = f"{PREV}/{ob.name}.png"
        bpy.ops.render.render(write_still=True)
