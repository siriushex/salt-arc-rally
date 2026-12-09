"""«Снежок» in Blender: rebuild tools/snezhok.py geometry, chamfer the body
edges, export assets/snezhok.glb and render the reference angles.

  python3 tools/snezhok.py --json <tmp>/snezhok.json
  Blender -b -P tools/snezhok_blender.py -- <tmp>/snezhok.json <render dir>

Node layout matches the old GLB: Shell/{Pearl,Solarglass,Tail,...}, Wheel0..3.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
data = json.loads(Path(args[0]).read_text())
renders = Path(args[1]) if len(args) > 1 else None
root = Path(__file__).resolve().parents[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# Chamfer width per material (m); 0 = keep hard facets.
BEVEL = {"Pearl": .014, "Satin carbon": .008, "Rack": 0., "Solar glass": .006}

mats = {}
for m in data["materials"]:
    mat = bpy.data.materials.new(m["name"])
    mat.use_nodes = True
    mat.use_backface_culling = False
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    pbr = m["pbrMetallicRoughness"]
    bsdf.inputs["Base Color"].default_value = pbr["baseColorFactor"]
    bsdf.inputs["Metallic"].default_value = pbr["metallicFactor"]
    bsdf.inputs["Roughness"].default_value = pbr["roughnessFactor"]
    if "emissiveFactor" in m:
        bsdf.inputs["Emission Color"].default_value = (*m["emissiveFactor"], 1)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    mats[m["name"]] = mat


def to_blender(p):
    # glTF Y-up (nose -Z) -> Blender Z-up; the exporter converts back.
    return Vector((p[0], -p[2], p[1]))


def build(name, tris, material, parent):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    for i in range(0, len(tris), 3):
        vs = [bm.verts.new(to_blender(p)) for p in tris[i:i + 3]]
        try:
            bm.faces.new(vs)
        except ValueError:
            pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    for poly in mesh.polygons:
        poly.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    obj.parent = parent
    scene.collection.objects.link(obj)
    width = BEVEL.get(material.name, 0.)
    if width > 0:
        bev = obj.modifiers.new("Chamfer", "BEVEL")
        bev.width = width
        bev.segments = 1
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(28)
        bev.use_clamp_overlap = True
    return obj


for node, parts in data["nodes"].items():
    empty = bpy.data.objects.new(node, None)
    scene.collection.objects.link(empty)
    for mat_name, tris in parts.items():
        child = mat_name.replace(" ", "")
        build(child, tris, mats[mat_name], empty)

out = root / "assets" / "snezhok.glb"
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_apply=True,
                          export_yup=True, export_materials="EXPORT", use_selection=False)
print("EXPORTED", out)

if renders is None:
    sys.exit(0)

# ---- Reference angles: warm studio like concept_v3/car_v5/A.png.
# Wheels at their axles for the render only (in game the code mounts them).
for i in range(4):
    w = bpy.data.objects["Wheel%d" % i]
    w.location = Vector(((-1, 1)[i % 2] * .88, (1.41 if i >= 2 else -1.41), .35))
world = bpy.data.worlds.new("Studio")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (.62, .5, .38, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = .55
scene.world = world
bpy.ops.mesh.primitive_plane_add(size=60)
floor = bpy.context.active_object
fmat = bpy.data.materials.new("Floor")
fmat.use_nodes = True
fmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.22, .2, .22, 1)
fmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .8
floor.data.materials.append(fmat)
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.2
sun.data.angle = math.radians(4)
sun.rotation_euler = (math.radians(48), math.radians(-8), math.radians(-35))
scene.collection.objects.link(sun)
for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        continue
scene.render.resolution_x = 1200
scene.render.resolution_y = 760
scene.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
renders.mkdir(parents=True, exist_ok=True)
# Blender: nose is +Y (glTF -Z), right side is +X.
for label, eye, look, lens in [("front", (-5.2, 5.4, 1.5), (0, .3, .55), 50),
                               ("side", (-9.5, 0, .95), (0, 0, .6), 55),
                               ("rear", (-4.6, -5.8, 2.0), (0, -.3, .7), 50)]:
    cam.location = eye
    cam.data.lens = lens
    d = Vector(look) - Vector(eye)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(renders / ("snezhok_%s.png" % label))
    bpy.ops.render.render(write_still=True)
    print("RENDER", label)
