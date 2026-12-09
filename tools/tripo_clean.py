# Blender headless: чистка рига Tripo под мобайл.
# blender -b --python tools/tripo_clean.py -- in.glb out.glb [front.png] [yaw_deg]
# - удаляет лишние меши без скина, пальцы и *_End кости (веса -> кисть/родитель),
# - поворачивает лицом к -Y Blender (= +Z Godot), ставит стопы на 0, высота 1 м,
# - пишет обычный GLB без meshopt, одна текстура.
import bpy, sys, math
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, dst = a[0], a[1]
shot = a[2] if len(a) > 2 else ""
yaw = float(a[3]) if len(a) > 3 else -90.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    if not any(m.type == "ARMATURE" for m in o.modifiers):
        print("REPORT drop mesh", o.name, len(o.data.polygons))
        bpy.data.objects.remove(o)
skin = [o for o in bpy.context.scene.objects if o.type == "MESH"]

FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")
def drop(name):
    return any(f in name for f in FINGERS) or name.endswith("_End")

# Перенос весов удаляемых костей к ближайшему оставшемуся родителю.
for o in skin:
    vg = o.vertex_groups
    for b in arm.data.bones:
        if not drop(b.name) or b.name not in vg: continue
        p = b.parent
        while p and drop(p.name): p = p.parent
        if p is None: continue
        dst_g = vg.get(p.name) or vg.new(name=p.name)
        src_g = vg[b.name]
        for v in o.data.vertices:
            for g in v.groups:
                if g.group == src_g.index and g.weight > 0:
                    dst_g.add([v.index], g.weight, "ADD")
        vg.remove(src_g)

bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for eb in list(arm.data.edit_bones):
    if drop(eb.name): arm.data.edit_bones.remove(eb)
bpy.ops.object.mode_set(mode="OBJECT")

# Поворот и масштаб на уровне объектов, затем применить.
root = arm
while root.parent: root = root.parent
root.rotation_mode = "XYZ"
root.rotation_euler.z += math.radians(yaw)
bpy.context.view_layer.update()
lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
for o in skin:
    for v in o.data.vertices:
        w = o.matrix_world @ v.co
        lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
k = 1.0 / (hi.z - lo.z)
root.scale = root.scale * k
root.location = (root.location - Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))) * k
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

tris = 0
for o in skin:
    o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
print("REPORT tris", tris, "bones", len(arm.data.bones), "groups", max(len(o.vertex_groups) for o in skin))
print("REPORT bones", [b.name for b in arm.data.bones])
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_animations=False,
                          export_skins=True, export_yup=True, export_image_format="AUTO")
print("REPORT out", dst)

if shot:
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 768, 1024
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    cam.location = (0, -2.6, .55); cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3; sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.75, .75, .75, 1)
    sc.world = w
    sc.render.filepath = shot
    bpy.ops.render.render(write_still=True)
