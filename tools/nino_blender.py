# Blender headless: grandmother Nino, modelled from primitives by hand
# (ref docs/concept_v3/characters/nino_ref.png, sketches_v6/09.png).
# Pear silhouette, head ~1/4.5 of height, cream blouse with puffed sleeves,
# burgundy skirt, beige apron with a burgundy pocket, dark hair with a bun,
# gold earrings. Vertex colours, smooth shading, 22-bone Mixamo skeleton,
# rigid per-part skinning (stylised doll, no stretching).
# blender -b --python tools/nino_blender.py -- out.glb [front.png]
# Output convention as tools/tripo_clean.py: faces Godot +Z, feet at 0, height 1.
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
SHOT = a[1] if len(a) > 1 else ""
bpy.ops.wm.read_factory_settings(use_empty=True)


def col(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1.0,)


SKIN = col("#eab38f"); SKIN_D = col("#d99a78"); CHEEK = col("#e8907f")
HAIR = col("#4a2e22"); HAIR_L = col("#5c3a2a")
BLOUSE = col("#ecdcc0"); SKIRT = col("#7c2f37"); SKIRT_D = col("#62242b")
APRON = col("#e2cba6"); APRON_D = col("#c9ae86"); POCKET = col("#8b3a40")
SHOE = col("#5a3a28"); STOCK = col("#cfa489"); WHITE = col("#f6f1ea")
DARK = col("#2b1f1c"); LIP = col("#a8463f"); GOLD = col("#d6a23a")

parts = []   # (object, bone)


def finish(bm, name, colour, bone, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    attr = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for d in attr.data: d.color_srgb = colour
    for p in me.polygons: p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    parts.append((ob, bone))
    return ob


def ellipsoid(name, c, r, colour, bone, seg=12, rings=8, cut=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + Vector(c)
    if cut:
        dead = [f for f in bm.faces if cut(f.calc_center_median())]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
    return finish(bm, name, colour, bone)


def tube(name, p0, p1, r0, r1, colour, bone, seg=10, caps=True, sy=1.0):
    """Tapered cylinder from p0 to p1 (radius r0 -> r1), optional y squash."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, segments=seg, radius1=r0, radius2=r1, depth=d.length)
    for v in bm.verts: v.co.y *= sy
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    for v in bm.verts: v.co = q @ (v.co + Vector((0, 0, d.length / 2))) + p0
    return finish(bm, name, colour, bone)


def lathe(name, prof, colour, bone, seg=16, sy=1.0, y0=0.0):
    """Surface of revolution around Z from [(radius, z), ...]."""
    bm = bmesh.new()
    rings = []
    for r, z in prof:
        ring = [bm.verts.new((math.cos(t) * r, math.sin(t) * r * sy + y0, z))
                for t in [i * 2 * math.pi / seg for i in range(seg)]]
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, colour, bone)


def panel(name, surf, u0, u1, z0, z1, colour, bone, nu=6, nv=6, off=.012):
    """Thin cloth panel lying on a surface: surf(u, z) -> point, normal."""
    bm = bmesh.new()
    grid = []
    for j in range(nv + 1):
        z = z0 + (z1 - z0) * j / nv
        row = []
        for i in range(nu + 1):
            u = u0 + (u1 - u0) * i / nu
            p, n = surf(u, z)
            row.append(bm.verts.new(p + n * off))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    # Give it a little thickness so it reads from the side.
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=.008)
    return finish(bm, name, colour, bone)


# ---- Proportions (metres, total height ~1.55) -------------------------
SKIRT_PROF = [(.29, .25), (.335, .27), (.33, .40), (.305, .55), (.265, .70), (.225, .80)]
SY = .82  # front-back squash of the skirt and body


def skirt_r(z):
    for (r0, z0), (r1, z1) in zip(SKIRT_PROF, SKIRT_PROF[1:]):
        if z0 <= z <= z1: return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return SKIRT_PROF[-1][0]


def skirt_front(u, z):
    """Point on the skirt at angle u (0 = straight ahead, -Y) and height z."""
    r = skirt_r(z)
    t = -math.pi / 2 + u
    p = Vector((math.cos(t) * r, math.sin(t) * r * SY, z))
    n = Vector((math.cos(t), math.sin(t) / SY, 0)).normalized()
    return p, n


TORSO_C = Vector((0, 0, .96)); TORSO_R = (.24, .195, .24)


def torso_front(u, z):
    dz = (z - TORSO_C.z) / TORSO_R[2]
    k = math.sqrt(max(.05, 1 - dz * dz))
    t = -math.pi / 2 + u
    p = Vector((math.cos(t) * TORSO_R[0] * k, math.sin(t) * TORSO_R[1] * k, z))
    n = Vector((p.x / TORSO_R[0] ** 2, p.y / TORSO_R[1] ** 2, dz / TORSO_R[2])).normalized()
    return p, n


# Legs, shoes.
for s, side in ((1, "Left"), (-1, "Right")):
    x = s * .085
    tube(side + "Shin", (x, 0, .06), (x, 0, .34), .045, .05, STOCK, side + "Leg", seg=8)
    ellipsoid(side + "Shoe", (x, -.03, .04), (.065, .115, .045), SHOE, side + "Foot", seg=10, rings=6)
# Skirt with a darker hem band.
lathe("Skirt", SKIRT_PROF, SKIRT, "Hips", seg=18, sy=SY)
lathe("Hem", [(.293, .245), (.338, .265), (.337, .29)], SKIRT_D, "Hips", seg=18, sy=SY)
# Apron: skirt part with pocket, waist band, bib.
panel("Apron", skirt_front, -.95, .95, .36, .79, APRON, "Hips", nu=8, nv=6)
panel("Pocket", lambda u, z: (skirt_front(u, z)[0] + skirt_front(u, z)[1] * .012, skirt_front(u, z)[1]),
      -.42, .42, .48, .62, POCKET, "Hips", nu=4, nv=2)
lathe("Waist", [(.232, .785), (.23, .83)], APRON_D, "Hips", seg=18, sy=SY * 1.02)
ellipsoid("Bow", (0, .205, .80), (.06, .025, .035), APRON_D, "Hips", seg=8, rings=6)
# Torso (blouse) and bib.
ellipsoid("Torso", TORSO_C, TORSO_R, BLOUSE, "Spine1", seg=14, rings=10, cut=lambda c: c.z < .80)
panel("Bib", torso_front, -.62, .62, .83, 1.08, APRON, "Spine2", nu=6, nv=5)
for s in (1, -1):
    tube("Strap%d" % s, (s * .1, -.13, 1.07), (s * .12, .02, 1.17), .018, .018, APRON_D, "Spine2", seg=6)
# Collar.
lathe("Collar", [(.075, 1.13), (.1, 1.155), (.085, 1.17)], WHITE, "Spine2", seg=12, sy=.9)
# Arms in A-pose (35 degrees below horizontal), puffed sleeves.
dirv = lambda s: Vector((s * math.cos(math.radians(35)), 0, -math.sin(math.radians(35))))
SH = {s: Vector((s * .22, 0, 1.09)) for s in (1, -1)}
for s, side in ((1, "Left"), (-1, "Right")):
    d = dirv(s)
    sh = SH[s]; el = sh + d * .25; wr = el + d * .21
    ellipsoid(side + "Sleeve", sh + d * .07, (.1, .095, .085), BLOUSE, side + "Arm", seg=10, rings=8)
    tube(side + "Upper", sh + d * .1, el, .052, .045, SKIN, side + "Arm", seg=8)
    tube(side + "Fore", el, wr, .045, .038, SKIN, side + "ForeArm", seg=8)
    hc = wr + d * .055
    ellipsoid(side + "Palm", hc, (.05, .028, .06), SKIN, side + "Hand", seg=8, rings=6)
    ellipsoid(side + "Thumb", hc + Vector((0, -.03, .03)) - d * .01, (.018, .018, .03), SKIN, side + "Hand", seg=6, rings=4)
# Neck and head.
tube("Neck", (0, 0, 1.12), (0, 0, 1.2), .058, .055, SKIN, "Neck", seg=8)
HC = Vector((0, -.005, 1.33))
ellipsoid("Head", HC, (.162, .15, .172), SKIN, "Head", seg=14, rings=10)
# Hair: a cap over the back and top, a bun, side waves.
ellipsoid("Hair", HC + Vector((0, .012, .02)), (.175, .163, .18), HAIR, "Head", seg=14, rings=10,
          cut=lambda c: (c.y < -.05 and c.z < HC.z + .1) or c.z < HC.z - .06)
ellipsoid("Bun", HC + Vector((0, .11, .12)), (.075, .07, .07), HAIR_L, "Head", seg=10, rings=8)
for s in (1, -1):
    ellipsoid("Wave%d" % s, HC + Vector((s * .135, -.01, -.02)), (.05, .07, .08), HAIR_L, "Head", seg=8, rings=6)
    ellipsoid("Ear%d" % s, HC + Vector((s * .148, .01, -.02)), (.02, .03, .04), SKIN_D, "Head", seg=6, rings=4)
    ellipsoid("Earring%d" % s, HC + Vector((s * .15, .0, -.075)), (.018, .018, .018), GOLD, "Head", seg=6, rings=4)
    # Face: eyes, pupils, brows, cheeks.
    ellipsoid("Eye%d" % s, HC + Vector((s * .052, -.122, .03)), (.03, .018, .034), WHITE, "Head", seg=8, rings=6)
    ellipsoid("Pupil%d" % s, HC + Vector((s * .05, -.139, .028)), (.015, .008, .018), DARK, "Head", seg=6, rings=4)
    tube("Brow%d" % s, HC + Vector((s * .025, -.13, .078)), HC + Vector((s * .085, -.118, .072)), .008, .006, HAIR, "Head", seg=5)
    ellipsoid("Cheek%d" % s, HC + Vector((s * .085, -.112, -.025)), (.036, .02, .028), CHEEK, "Head", seg=8, rings=6)
ellipsoid("Nose", HC + Vector((0, -.15, 0)), (.028, .03, .03), SKIN_D, "Head", seg=8, rings=6)
# Smile: a flattened dark-red crescent made from a squashed half-ellipsoid.
ellipsoid("Mouth", HC + Vector((0, -.128, -.062)), (.048, .016, .022), LIP, "Head", seg=10, rings=6,
          cut=lambda c: c.z > HC.z - .062)
ellipsoid("Teeth", HC + Vector((0, -.135, -.058)), (.036, .01, .008), WHITE, "Head", seg=8, rings=4)

# ---- Skeleton -----------------------------------------------------------
arm = bpy.data.armatures.new("rig")
rig = bpy.data.objects.new("Armature", arm)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
E = arm.edit_bones
def bone(n, h, t, parent=None, conn=False):
    b = E.new("mixamorig:" + n); b.head, b.tail = Vector(h), Vector(t)
    if parent: b.parent = E["mixamorig:" + parent]; b.use_connect = conn
bone("Hips", (0, 0, .72), (0, 0, .8))
bone("Spine", (0, 0, .8), (0, 0, .9), "Hips", True)
bone("Spine1", (0, 0, .9), (0, 0, 1.0), "Spine", True)
bone("Spine2", (0, 0, 1.0), (0, 0, 1.12), "Spine1", True)
bone("Neck", (0, 0, 1.12), (0, 0, 1.2), "Spine2", True)
bone("Head", (0, 0, 1.2), (0, 0, 1.52), "Neck", True)
for s, side in ((1, "Left"), (-1, "Right")):
    d = dirv(s); sh = SH[s]; el = sh + d * .25; wr = el + d * .21
    bone(side + "Shoulder", (s * .05, 0, 1.08), sh, "Spine2")
    bone(side + "Arm", sh, el, side + "Shoulder", True)
    bone(side + "ForeArm", el, wr, side + "Arm", True)
    bone(side + "Hand", wr, wr + d * .11, side + "ForeArm", True)
    x = s * .085
    bone(side + "UpLeg", (x, 0, .7), (x, 0, .34), "Hips")
    bone(side + "Leg", (x, 0, .34), (x, 0, .07), side + "UpLeg", True)
    bone(side + "Foot", (x, 0, .07), (x, -.08, .02), side + "Leg", True)
    bone(side + "ToeBase", (x, -.08, .02), (x, -.14, .02), side + "Foot", True)
bpy.ops.object.mode_set(mode="OBJECT")

# Join all parts into one mesh, rigid weights per part.
for ob, b in parts:
    g = ob.vertex_groups.new(name="mixamorig:" + b)
    g.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
for ob, _ in parts: ob.select_set(True)
body = parts[0][0]
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "Nino"
me = body.data
me.color_attributes.active_color_name = "Color"
me.color_attributes.render_color_index = me.color_attributes.find("Color")
mat = bpy.data.materials.new("nino_vc"); mat.use_nodes = True
nt = mat.node_tree
vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Color"
bs = nt.nodes["Principled BSDF"]
nt.links.new(vc.outputs["Color"], bs.inputs["Base Color"])
bs.inputs["Roughness"].default_value = 1
me.materials.clear(); me.materials.append(mat)
mod = body.modifiers.new("rig", "ARMATURE"); mod.object = rig
body.parent = rig
# Normalise: height 1, feet on 0 (same convention as the Tripo characters).
zs = [v.co.z for v in me.vertices]
k = 1 / (max(zs) - min(zs))
rig.scale = (k, k, k)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me.calc_loop_triangles()
print("REPORT tris", len(me.loop_triangles), "bones", len(arm.bones), "height", round(max(zs) - min(zs), 3))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False, export_skins=True,
                          export_yup=True, export_vertex_color="ACTIVE")
print("REPORT out", OUT)

if SHOT:
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    for o in [o for o in sc.objects if o.type == "LIGHT" or o.type == "CAMERA"]: bpy.data.objects.remove(o)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    cam.data.lens = 50
    cam.location = (.9, -2.1, .62); cam.rotation_euler = (math.radians(86), 0, math.radians(23))
    sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30)); sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.75, .75, .75, 1); sc.world = w
    sc.render.filepath = SHOT
    bpy.ops.render.render(write_still=True)
