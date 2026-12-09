# Blender headless: the slice load (sketches_v6/02.png, 06.png) as low-poly
# vertex-coloured models in Godot item space (metres before RoofStack.SCALE,
# centred, front of the sideboard toward Godot -Z).
#   sideboard.glb + sideboard_drawer.glb (drawer local to RoofStack's "Drawer"
#   node at (0, .47, front)), dishcrate.glb, floorlamp.glb (lying along X).
# blender -b --python tools/load_kit.py -- <out_dir> [preview_dir]
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
PREV = a[1] if len(a) > 1 else ""
rng = random.Random(3)


def C(h, j=0.0):
    h = h.lstrip("#")
    k = 1 + rng.uniform(-j, j)
    return tuple(min(1, int(h[i:i + 2], 16) / 255 * k) for i in (0, 2, 4)) + (1.0,)


def G(p):
    """Godot (x, up, z) -> Blender (x, -z, up)."""
    return Vector((p[0], -p[2], p[1]))


class Kit:
    def __init__(s): s.v, s.f, s.c, s.sm = [], [], [], []

    def poly(s, pts, col, smooth=False):
        i = len(s.v); s.v += [G(p) for p in pts]
        s.f.append(tuple(range(i, i + len(pts)))); s.c.append(col); s.sm.append(smooth)

    def box(s, c, size, col, bevel=0.0, rot=None):
        c = Vector(c); h = Vector(size) / 2
        R = rot or Matrix.Identity(3)
        if bevel <= 0:
            P = [c + R @ Vector((x * h.x, y * h.y, z * h.z)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
            for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
                s.poly([P[i] for i in q], col)
            return
        # Chamfered box: inner box faces + bevel strips (knife-cut edges).
        b = bevel
        i0 = len(s.v)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=1, affect="EDGES")
        for f in bm.faces:
            s.poly([c + R @ v.co for v in f.verts], col)
        bm.free()

    def cyl(s, c, r, h, col, axis="y", seg=12, r2=None, caps=True, smooth=True):
        c = Vector(c); r2 = r if r2 is None else r2
        R = {"y": Matrix.Identity(3), "x": Matrix.Rotation(-math.pi / 2, 3, "Z"), "z": Matrix.Rotation(math.pi / 2, 3, "X")}[axis]
        lo = [c + R @ Vector((math.cos(t) * r, -h / 2, math.sin(t) * r)) for t in [i * 2 * math.pi / seg for i in range(seg)]]
        hi = [c + R @ Vector((math.cos(t) * r2, h / 2, math.sin(t) * r2)) for t in [i * 2 * math.pi / seg for i in range(seg)]]
        for i in range(seg):
            j = (i + 1) % seg
            s.poly([lo[i], hi[i], hi[j], lo[j]], col, smooth)
        if caps:
            s.poly(lo[::-1] if True else lo, col); s.poly(hi, col)

    def disc(s, c, r, col, normal="-z", seg=10, sy=1.0):
        c = Vector(c)
        pts = []
        for i in range(seg):
            t = i * 2 * math.pi / seg
            if normal in ("-z", "+z"): pts.append(c + Vector((math.cos(t) * r, math.sin(t) * r * sy, 0)))
            else: pts.append(c + Vector((0, math.sin(t) * r * sy, math.cos(t) * r)))
        if normal == "-z": pts = pts[::-1]
        s.poly(pts, col)

    def build(s, name):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in s.v]
        lay = bm.loops.layers.color.new("Color")
        for face, col, sm in zip(s.f, s.c, s.sm):
            try: bf = bm.faces.new([vs[i] for i in face])
            except ValueError: continue
            bf.smooth = sm
            for l in bf.loops: l[lay] = col
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        me.color_attributes.active_color_name = "Color"
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new(name + "_vc"); mat.use_nodes = True
        nt = mat.node_tree; vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
        nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
        me.materials.append(mat)
        me.calc_loop_triangles()
        print("REPORT", name, "tris", len(me.loop_triangles))
        return ob


TEAL = "#2f6b68"; DEEP = "#23504d"; LIGHT = "#3f8079"; CREAM = "#f2e8d2"; ORANGE = "#d9893a"
BRASS = "#c79a4a"; WOODD = "#3a2a22"; CRATE = "#b98a52"; CRATE_D = "#94693a"


def rosette(k, c, r, petals=8):
    """Daisy: cream petals around an orange heart, on the -Z face."""
    c = Vector(c)
    for i in range(petals):
        t = i * 2 * math.pi / petals
        d = Vector((math.cos(t), math.sin(t), 0))
        side = Vector((-d.y, d.x, 0))
        base = c + d * r * .22; tip = c + d * r
        mid = c + d * r * .62
        k.poly([base, mid - side * r * .2, tip, mid + side * r * .2], C(CREAM))
    k.disc(c + Vector((0, 0, -.004)), r * .26, C(ORANGE), "-z", 8)


def sideboard():
    k = Kit()
    W, H, D = 1.1, 1.52, .52
    f = -D / 2
    # Legs, plinth, body, cornice (stepped), side panels.
    for x in (-1, 1):
        for z in (-1, 1):
            k.box((x * (W / 2 - .08), -H / 2 + .055, z * (D / 2 - .07)), (.08, .11, .08), C(WOODD))
    k.box((0, -H / 2 + .14, 0), (W - .02, .07, D - .02), C(DEEP), .015)
    k.box((0, .03, 0), (W - .06, 1.28, D - .06), C(TEAL), .025)
    k.box((0, H / 2 - .1, 0), (W, .07, D), C(DEEP), .02)
    k.box((0, H / 2 - .045, 0), (W + .04, .05, D + .04), C(DEEP), .015)
    k.box((0, H / 2 - .012, 0), (W - .04, .025, D - .04), C(TEAL), .008)
    # Drawer opening frame (dark recess behind the drawer).
    k.box((0, .47, f - .002), (W - .12, .26, .01), C("#16302e"))
    # Two doors with raised panels, rosettes and brass knobs.
    for s in (-1, 1):
        cx = s * W * .235
        k.box((cx, -.14, f - .012), (W * .44, .86, .024), C(LIGHT), .01)
        k.box((cx, -.14, f - .027), (W * .36, .74, .012), C(TEAL), .004)
        k.cyl((s * .045, -.08, f - .045), .022, .03, C(BRASS), "z", 8)
    rosette(k, (-W * .235, -.08, f - .036), .14)
    rosette(k, (W * .235, -.08, f - .036), .14)
    # Rail between drawer and doors.
    k.box((0, .32, f - .008), (W - .06, .04, .02), C(DEEP))
    return k.build("sideboard")


def drawer():
    k = Kit()
    W = 1.1
    k.box((0, 0, -.02), (W - .16, .22, .05), C(LIGHT), .01)
    k.box((0, 0, .2), (W - .22, .18, .4), C(DEEP))
    k.box((0, 0, -.06), (.16, .045, .03), C(BRASS), .008)
    k.cyl((-.06, 0, -.05), .015, .02, C(BRASS), "z", 6)
    k.cyl((.06, 0, -.05), .015, .02, C(BRASS), "z", 6)
    return k.build("sideboard_drawer")


def dishcrate():
    k = Kit()
    W, H, D = .78, .24, .52
    # Slatted sides with gaps, solid bottom, corner posts, end handles.
    k.box((0, -H / 2 + .015, 0), (W, .03, D), C(CRATE_D))
    for i in range(3):
        y = -H / 2 + .045 + i * .075
        for z in (-1, 1):
            k.box((0, y, z * (D / 2 - .012)), (W, .055, .024), C(CRATE, .08), .006)
    for x in (-1, 1):
        for i in range(3):
            k.box((x * (W / 2 - .012), -H / 2 + .045 + i * .075, 0), (.024, .055, D - .04), C(CRATE, .08), .006)
        for z in (-1, 1):
            k.box((x * (W / 2 - .025), 0, z * (D / 2 - .025)), (.05, H, .05), C(CRATE_D))
        k.box((x * (W / 2 + .005), H / 2 - .05, 0), (.012, .035, .16), C("#2a2420"))
    # Stacked plates on edge, alternating white and pale blue, poking out.
    for i in range(6):
        x = -W * .36 + i * W * .144
        col = C("#ffffff") if i % 2 else C("#dfe9ef")
        k.cyl((x, .02, 0), .13, .1, col, "x", 14)
        k.cyl((x, .02, 0), .095, .102, C("#9fc0d6") if i % 2 else C("#c9d8e2"), "x", 10, caps=True)
    return k.build("dishcrate")


def floorlamp():
    k = Kit()
    L, H, D = 1.25, .46, .4
    y0 = -H / 2
    # Lying along X: round base at -X, brass pole, fluted cream shade at +X.
    k.cyl((-L / 2 + .035, y0 + .15, 0), .15, .05, C(BRASS), "x", 14)
    k.cyl((-L / 2 + .07, y0 + .15, 0), .05, .05, C(BRASS), "x", 8)
    k.cyl((-.04, y0 + .15, 0), .018, L * .8, C(BRASS), "x", 6)
    for x in (-.25, .1):
        k.cyl((x, y0 + .15, 0), .03, .04, C("#a87e34"), "x", 8)
    # Shade: frustum with 12 flutes (alternating light), open ends.
    cx = L / 2 - .2
    seg = 16
    for i in range(seg):
        t0, t1 = i * 2 * math.pi / seg, (i + 1) * 2 * math.pi / seg
        col = C("#f1e4c6") if i % 2 else C("#e5d3ae")
        def P(t, x, r): return (x, y0 + .23 + math.sin(t) * r, math.cos(t) * r)
        k.poly([P(t0, cx - .19, .1), P(t1, cx - .19, .1), P(t1, cx + .19, .22), P(t0, cx + .19, .22)], col, False)
        k.poly([P(t0, cx + .19, .218), P(t1, cx + .19, .218), P(t1, cx - .19, .098), P(t0, cx - .19, .098)], C("#c9b48c"), False)
    k.cyl((cx + .19, y0 + .23, 0), .225, .02, C(BRASS), "x", seg, caps=False)
    return k.build("floorlamp")


# ---- Comic load (Alex: «аквариум, рояль, корова, сейф с золотом») ----------
# Authored upright, long side along Godot Z, nose of the car at -Z; RoofStack
# keeps them upright ("keep") — the piano alone is flipped legs-up on the roof.
GOLD = "#e8b230"; GOLD_HI = "#ffd866"; INK = "#1d1b1f"


def RY(a): return Matrix.Rotation(a, 3, "Y")
def RZ(a): return Matrix.Rotation(a, 3, "Z")
def RX(a): return Matrix.Rotation(a, 3, "X")


def fish(k, c, face, col, s=1.0, flip=1):
    """Goldfish decal on a side (face 'x' -> on the ±X plane, 'z' -> ±Z)."""
    c = Vector(c)
    if face == "x":
        R = RX(0); d = Vector((0, 0, 1)) * flip
        k.box(c, (.008, .07 * s, .07 * s), C(col), 0, RX(math.pi / 4))
        k.box(c + d * .062 * s, (.008, .045 * s, .045 * s), C(col), 0, RX(math.pi / 4))
        k.box(c - d * .03 * s + Vector((0, .01 * s, 0)), (.012, .014 * s, .014 * s), C(INK))
    else:
        d = Vector((1, 0, 0)) * flip
        k.box(c, (.07 * s, .07 * s, .008), C(col), 0, RZ(math.pi / 4))
        k.box(c + d * .062 * s, (.045 * s, .045 * s, .008), C(col), 0, RZ(math.pi / 4))
        k.box(c - d * .03 * s + Vector((0, .01 * s, 0)), (.014 * s, .014 * s, .012), C(INK))


def aquarium():
    k = Kit()
    W, H, D = .42, .52, .82
    y0 = -H / 2
    k.box((0, y0 + .04, 0), (W, .08, D), C("#4a3226"), .012)                 # stand
    k.box((0, y0 + .25, 0), (W - .04, .34, D - .04), C("#3c97b0"))          # water
    k.box((0, y0 + .42 + .002, 0), (W - .05, .006, D - .05), C("#86d3e2"))  # surface
    k.box((0, y0 + .1, 0), (W - .035, .04, D - .035), C("#d9c08a"))         # gravel
    for x in (-1, 1):                                                        # glass edges
        for z in (-1, 1):
            k.box((x * (W / 2 - .02), y0 + .25, z * (D / 2 - .02)), (.022, .36, .022), C("#cfe9ee"))
    k.box((0, y0 + .445, 0), (W, .03, D), C("#22302f"))                      # rim
    k.box((0, y0 + .49, -.08), (W - .06, .05, D * .55), C("#2c3c3b"), .01)   # lid + lamp
    k.box((0, y0 + .505, .3), (.08, .02, .08), C(GOLD))
    # Fish, weed, bubbles and a pink castle on both sides and the back.
    for sx in (-1, 1):
        x = sx * (W / 2 - .018)
        fish(k, (x, y0 + .3, -.16), "x", "#f07f22", 1.2, -sx)
        fish(k, (x, y0 + .2, .2), "x", "#f6c63a", .9, sx)
        for zz, hh in ((-.32, .16), (-.27, .22), (.3, .19)):
            k.box((x, y0 + .12 + hh / 2, zz), (.008, hh, .03), C("#3f8f3a"), 0, RX(.15 * sx))
        for i, (zz, yy) in enumerate(((-.05, .36), (-.03, .32), (-.06, .27))):
            k.box((x, y0 + yy, zz), (.01, .018 - i * .003, .018 - i * .003), C("#e8f6f8"))
        k.box((x, y0 + .16, .08), (.01, .1, .09), C("#e98fa0"))
        k.box((x, y0 + .23, .08), (.01, .04, .04), C("#e98fa0"))
    z = D / 2 - .018
    fish(k, (.0, y0 + .28, z), "z", "#f07f22", 1.5, 1)                       # the one staring at you
    k.box((-.11, y0 + .19, z), (.04, .14, .008), C("#3f8f3a"))
    return k.build("aquarium")


def safe():
    k = Kit()
    W, H, D = .56, .62, .52
    y0 = -H / 2
    for x in (-1, 1):
        for z in (-1, 1):
            k.box((x * (W / 2 - .06), y0 + .025, z * (D / 2 - .06)), (.07, .05, .07), C(INK))
    k.box((0, y0 + .05 + .27, -.02), (W, .54, D - .04), C("#3b4d46"), .035)
    k.box((0, y0 + .58, -.02), (W - .06, .03, D - .1), C("#2f3e38"), .01)
    # Door on the back face (+Z, toward the chase camera), swung ajar.
    zf = D / 2 - .04
    k.box((0, y0 + .32, zf + .003), (W - .1, .44, .01), C("#0e0f10"))       # dark opening
    for row in range(3):                                                     # gold bars inside
        for i in range(3 - row):
            x = -.12 + i * .11 + row * .055
            k.box((x, y0 + .14 + row * .055, zf - .02), (.1, .05, .14), C(GOLD if (i + row) % 2 else GOLD_HI), .008)
    hinge = Vector((-(W / 2 - .05), 0, zf))
    R = RY(-1.05)
    door_c = hinge + R @ Vector(((W - .1) / 2, 0, .03))
    door_c.y = y0 + .32
    k.box(door_c, (W - .1, .46, .05), C("#455a52"), .012, R)
    k.cyl(door_c + R @ Vector((.03, .06, .04)), .07, .03, C("#c9c2a8"), "z", 14)
    k.cyl(door_c + R @ Vector((.03, .06, .058)), .022, .03, C(INK), "z", 8)
    for a in range(3):
        t = a * 2 * math.pi / 3
        k.box(door_c + R @ Vector((.03 + math.cos(t) * .05, -.11 + math.sin(t) * .05, .05)), (.016, .016, .03), C(BRASS))
    # Spilled gold: two bars on top, coins on the lip.
    k.box((-.08, y0 + .63, .02), (.16, .06, .08), C(GOLD_HI), .01, RY(.3))
    k.box((.1, y0 + .63, -.08), (.16, .06, .08), C(GOLD), .01, RY(-.5))
    for i, (x, zz) in enumerate(((.15, zf + .03), (.05, zf + .05), (-.02, zf + .035))):
        k.cyl((x, y0 + .08 + i * .012, zz), .028, .01, C(GOLD_HI), "y", 10)
    return k.build("safe")


def cow():
    k = Kit()
    W, H, D = .62, .78, 1.36
    y0 = -H / 2
    WHITE, SPOT, PINK = "#f3efe6", "#2a2522", "#eaa3a6"
    k.box((0, y0 + .32, .1), (.56, .48, .98), C(WHITE), .07)                 # body, lying
    for (x, y, z, w, h, d) in ((.282, y0 + .34, .2, .01, .24, .3), (-.282, y0 + .3, -.12, .01, .2, .26),
                               (-.282, y0 + .38, .36, .01, .16, .2), (.1, y0 + .563, -.05, .22, .01, .28),
                               (-.12, y0 + .563, .38, .18, .01, .18)):
        k.box((x, y, z), (w, h, d), C(SPOT))
    for x in (-1, 1):                                                         # tucked legs
        for z, l in ((-.28, .34), (.42, .3)):
            k.box((x * .3, y0 + .07, z), (.12, .12, l), C(WHITE), .02)
            k.box((x * .3, y0 + .07, z - l / 2 - .03), (.12, .12, .06), C(SPOT))
    k.box((0, y0 + .1, .45), (.2, .1, .16), C(PINK), .03)                    # udder
    k.box((0, y0 + .45, -.42), (.3, .3, .22), C(WHITE), .05)                 # neck
    R = RY(.55) @ RX(-.15)
    hc = Vector((.04, y0 + .55, -.52))
    k.box(hc, (.3, .3, .34), C(WHITE), .05, R)                                 # head
    k.box(hc + R @ Vector((0, .1, .0)), (.2, .06, .2), C(SPOT), 0, R)         # forelock
    k.box(hc + R @ Vector((0, -.06, -.2)), (.28, .17, .12), C(PINK), .03, R)  # muzzle
    for s in (-1, 1):
        k.box(hc + R @ Vector((s * .06, -.04, -.265)), (.04, .04, .01), C("#6a3c3e"), 0, R)
        k.box(hc + R @ Vector((s * .152, .05, -.08)), (.01, .07, .07), C("#ffffff"), 0, R)   # eyes
        k.box(hc + R @ Vector((s * .158, .05, -.095)), (.01, .04, .04), C(INK), 0, R)
        k.box(hc + R @ Vector((s * .21, .07, .05)), (.13, .05, .09), C(WHITE), .015, R @ RZ(-s * .3))
        k.cyl(hc + R @ Vector((s * .1, .19, .06)), .025, .11, C("#efe2bd"), "y", 6, r2=.012)
    k.cyl((0, y0 + .34, -.52), .055, .09, C(GOLD), "y", 10, r2=.035)          # Alpine bell
    k.box((0, y0 + .4, -.5), (.2, .03, .03), C("#8a3a2c"))
    T = RX(.9)                                                                 # tail up, tuft
    k.box((.05, y0 + .55, .66), (.03, .03, .26), C(WHITE), 0, T)
    k.box((.05, y0 + .65, .74), (.06, .08, .06), C(SPOT))
    return k.build("cow")


def piano():
    k = Kit()
    W, H, D = .92, .82, 1.36
    y0 = -H / 2
    BLACK, BLACK2 = "#1b1a1f", "#2a2930"
    # Grand piano case: convex outline, keyboard at -Z, curved tail at +Z.
    outline = [(-.46, -.52), (.46, -.52), (.46, -.1), (.36, .2), (.16, .45), (-.08, .62), (-.3, .68), (-.46, .68)]
    for yy, hh, col, inset in ((y0 + .5, .24, BLACK, 0), (y0 + .745, .03, BLACK2, .01)):
        lo = [(x * (1 - inset * 2), yy - hh / 2, z) for x, z in outline]
        hi = [(x * (1 - inset * 2), yy + hh / 2, z) for x, z in outline]
        k.poly(lo[::-1], C(col)); k.poly(hi, C(col))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            k.poly([lo[i], lo[j], hi[j], hi[i]], C(col))
    k.box((0, y0 + .5, -.52), (.94, .26, .02), C("#5a3a22"))                 # gold-wood rim front
    k.box((0, y0 + .47, -.6), (.88, .05, .16), C("#f6f2e8"))                 # keys
    for i in range(14):
        if i % 7 in (2, 6): continue
        k.box((-.4 + i * .062, y0 + .505, -.63), (.03, .03, .09), C(INK))
    k.box((0, y0 + .44, -.6), (.92, .04, .17), C(BLACK))                     # key bed
    k.box((0, y0 + .66, -.42), (.5, .16, .02), C(BLACK2), 0, RX(-.25))      # music stand
    k.box((-.1, y0 + .66, -.44), (.16, .12, .005), C("#f2ead6"), 0, RX(-.25))  # sheet music
    for x, z in ((-.38, -.42), (.38, -.42), (-.3, .56)):                      # legs
        k.cyl((x, y0 + .2, z), .05, .38, C(BLACK), "y", 8, r2=.065)
        k.cyl((x, y0 + .02, z), .035, .04, C(BRASS), "y", 8)
    k.box((0, y0 + .2, -.38), (.16, .36, .05), C(BLACK))                      # pedal lyre
    for x in (-.04, 0, .04):
        k.box((x, y0 + .04, -.42), (.025, .015, .07), C(GOLD))
    return k.build("piano")


bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = sys.argv[sys.argv.index("--") + 3:] if len(a) > 2 else []
for fn in (sideboard, drawer, dishcrate, floorlamp, aquarium, safe, cow, piano):
    if ONLY and fn.__name__ not in ONLY: continue
    for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
    ob = fn()
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{ob.name}.glb", export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_yup=True)
    if PREV:
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 700, 700
        for o in [o for o in sc.objects if o.type in ("LIGHT", "CAMERA")]: bpy.data.objects.remove(o)
        lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
        c = (lo + hi) / 2; r = (hi - lo).length
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
        cam.location = c + Vector((-r * .55, r * 1.1, r * .45))   # front is Blender +Y
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.2
        sun.rotation_euler = (math.radians(50), 0, math.radians(200)); sc.collection.objects.link(sun)
        w = bpy.data.worlds.new("w"); w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.7, .7, .72, 1); sc.world = w
        sc.render.filepath = f"{PREV}/{ob.name}.png"
        bpy.ops.render.render(write_still=True)
