# Blender headless: отчёт по GLB (треугольники, кости, материалы, текстуры, габарит).
# blender -b --python tools/glb_check.py -- <file.glb> [out.png]
import bpy, sys, math
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
src = args[0]
shot = args[1] if len(args) > 1 else ""
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

tris = 0
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        dg = bpy.context.evaluated_depsgraph_get()
        m = o.evaluated_get(dg).to_mesh()
        m.calc_loop_triangles()
        tris += len(m.loop_triangles)
        for v in m.vertices:
            w = o.matrix_world @ v.co
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
        o.evaluated_get(dg).to_mesh_clear()
arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
print("REPORT tris", tris)
print("REPORT meshes", sum(o.type == "MESH" for o in bpy.context.scene.objects))
print("REPORT materials", [m.name for m in bpy.data.materials if m.users])
print("REPORT images", [(i.name, tuple(i.size)) for i in bpy.data.images])
print("REPORT size", tuple(round(x, 3) for x in (hi - lo)), "min", tuple(round(x, 3) for x in lo))
for a in arms:
    print("REPORT bones", len(a.data.bones), [b.name for b in a.data.bones])
print("REPORT actions", [a.name for a in bpy.data.actions])

if shot:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 768, 1024
    c = (lo + hi) / 2
    h = (hi - lo).z
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    d = h * 2.3
    cam.location = (c.x, c.y - d, c.z + h * .05)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.75, .75, .75, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .9
    sc.world = w
    sc.render.filepath = shot
    bpy.ops.render.render(write_still=True)
    print("REPORT shot", shot)
