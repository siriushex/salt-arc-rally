# Blender headless: rig an unrigged A-pose character (Tripo raw mesh) with a
# 22-bone Mixamo-named skeleton and automatic (heat) weights.
# blender -b --python tools/auto_rig.py -- in.glb out.glb [front.png] [yaw_deg] [head_frac]
# Same output convention as tools/tripo_clean.py: faces Godot +Z, feet at 0, height 1.
import bpy, sys, math
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
src, dst = a[0], a[1]
shot = a[2] if len(a) > 2 else ""
yaw = float(a[3]) if len(a) > 3 else -90.0
head = float(a[4]) if len(a) > 4 else .17     # head height / body height
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
ob = max(meshes, key=lambda o: len(o.data.vertices))
for o in meshes:
    if o != ob: bpy.data.objects.remove(o)
# Flatten hierarchy and normalise: yaw, height 1, feet on 0, centred.
mw = ob.matrix_world.copy()
ob.parent = None
ob.matrix_world = mw
for o in list(bpy.context.scene.objects):
    if o != ob: bpy.data.objects.remove(o)
ob.rotation_mode = "XYZ"
ob.rotation_euler.z += math.radians(yaw)
bpy.context.view_layer.update()
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# Tripo splits vertices along UV seams; weld them so skin weights stay continuous.
import bmesh
bm = bmesh.new(); bm.from_mesh(ob.data)
n0 = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0015)
print("REPORT welded", n0, "->", len(bm.verts))
bm.to_mesh(ob.data); bm.free()
V = [v.co.copy() for v in ob.data.vertices]
lo = Vector([min(v[i] for v in V) for i in range(3)])
hi = Vector([max(v[i] for v in V) for i in range(3)])
k = 1 / (hi.z - lo.z)
for v in ob.data.vertices:
    v.co = (v.co - Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))) * k
V = [v.co.copy() for v in ob.data.vertices]

def band(z0, z1):
    return [v for v in V if z0 <= v.z <= z1]

def centre_y(z0, z1):
    b = band(z0, z1)
    return sum(v.y for v in b) / max(len(b), 1)

# Landmarks from proportions and the mesh itself.
neck_z = 1 - head
shoulder_z = neck_z - .03
hip_z = .50 if head < .2 else .44
# Hands: the farthest points sideways between the hips and the shoulders.
arm_band = band(hip_z - .1, shoulder_z)
hand = {s: max(arm_band, key=lambda v: s * v.x) for s in (1, -1)}
# Torso half-width at chest height, from the vertices close to the centre line.
chest = [abs(v.x) for v in band(shoulder_z - .08, shoulder_z - .02)]
chest.sort()
half_w = chest[int(len(chest) * .6)] if chest else .1
legs = band(.08, .2)
leg_x = sorted(abs(v.x) for v in legs)[len(legs) // 2] if legs else .06

arm = bpy.data.armatures.new("rig")
rig = bpy.data.objects.new("Armature", arm)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
E = arm.edit_bones
def bone(name, h, t, parent=None, conn=False):
    b = E.new("mixamorig:" + name)
    b.head, b.tail = Vector(h), Vector(t)
    if parent: b.parent = E["mixamorig:" + parent]; b.use_connect = conn
    return b
cy = centre_y(hip_z - .05, hip_z + .05)
bone("Hips", (0, cy, hip_z), (0, cy, hip_z + .06))
sp = (neck_z - hip_z - .06) / 3
bone("Spine", (0, cy, hip_z + .06), (0, cy, hip_z + .06 + sp), "Hips", True)
bone("Spine1", (0, cy, hip_z + .06 + sp), (0, cy, hip_z + .06 + 2 * sp), "Spine", True)
bone("Spine2", (0, cy, hip_z + .06 + 2 * sp), (0, cy, neck_z), "Spine1", True)
hy = centre_y(neck_z + .02, 1)
bone("Neck", (0, cy, neck_z), (0, hy, neck_z + head * .25), "Spine2", True)
bone("Head", (0, hy, neck_z + head * .25), (0, hy, 1.0), "Neck", True)
for s, side in ((1, "Left"), (-1, "Right")):
    # Character left is +X after the yaw (faces -Y in Blender).
    sh = Vector((s * half_w * .35, cy, shoulder_z))
    up = Vector((s * half_w * .95, cy, shoulder_z))
    hv = hand[s]
    wrist = up.lerp(hv, .86)
    elbow = up.lerp(wrist, .5) + Vector((0, .02, 0))
    bone(side + "Shoulder", sh, up, "Spine2")
    bone(side + "Arm", up, elbow, side + "Shoulder", True)
    bone(side + "ForeArm", elbow, wrist, side + "Arm", True)
    bone(side + "Hand", wrist, hv, side + "ForeArm", True)
    hipj = Vector((s * leg_x, cy, hip_z - .02))
    knee = Vector((s * leg_x, cy - .01, .27))
    ank = Vector((s * leg_x, cy + .01, .06))
    toe_y = min(v.y for v in band(0, .05)) if band(0, .05) else cy - .08
    bone(side + "UpLeg", hipj, knee, "Hips")
    bone(side + "Leg", knee, ank, side + "UpLeg", True)
    bone(side + "Foot", ank, (s * leg_x, (ank.y + toe_y) / 2, .02), side + "Leg", True)
    bone(side + "ToeBase", (s * leg_x, (ank.y + toe_y) / 2, .02), (s * leg_x, toe_y, .02), side + "Foot", True)
bpy.ops.object.mode_set(mode="OBJECT")

bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True); rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
empty = sum(1 for v in ob.data.vertices if not v.groups)
print("REPORT unweighted", empty, "of", len(ob.data.vertices))
if empty > len(ob.data.vertices) * .02:
    # Heat failed on parts of the mesh: fall back to envelope weights.
    ob.modifiers.clear(); ob.vertex_groups.clear()
    bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE")
    print("REPORT fallback envelope")
ob.data.calc_loop_triangles()
print("REPORT tris", len(ob.data.loop_triangles), "bones", len(arm.bones))
tex = int(a[5]) if len(a) > 5 else 1024
for img in bpy.data.images:
    if img.size[0] > tex:
        img.scale(tex, tex)
        import os, tempfile
        tmp = os.path.join(tempfile.gettempdir(), "autorig_tex.png")
        img.filepath_raw = tmp; img.file_format = "PNG"; img.save()
        img.unpack(method="USE_ORIGINAL") if img.packed_file else None
        print("REPORT texture", img.name, tuple(img.size))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_animations=False, export_skins=True, export_yup=True, export_image_format="AUTO")
print("REPORT out", dst)

if shot:
    # Test pose: arms down, a step, to see the weights work.
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    P = rig.pose.bones
    P["mixamorig:LeftArm"].rotation_mode = P["mixamorig:RightArm"].rotation_mode = "XYZ"
    P["mixamorig:LeftArm"].rotation_euler = (0, 0, -.6)
    P["mixamorig:RightArm"].rotation_euler = (0, 0, .6)
    P["mixamorig:LeftUpLeg"].rotation_mode = "XYZ"; P["mixamorig:LeftUpLeg"].rotation_euler = (.5, 0, 0)
    P["mixamorig:LeftLeg"].rotation_mode = "XYZ"; P["mixamorig:LeftLeg"].rotation_euler = (-.8, 0, 0)
    bpy.ops.object.mode_set(mode="OBJECT")
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 1000, 700
    for i, (loc, rot) in enumerate([((0, -2.6, .55), (90, 0, 0))]):
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
        cam.location = loc; cam.rotation_euler = [math.radians(x) for x in rot]
        cam.data.lens = 40
        sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30)); sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.75, .75, .75, 1); sc.world = w
    sc.render.filepath = shot
    bpy.ops.render.render(write_still=True)
