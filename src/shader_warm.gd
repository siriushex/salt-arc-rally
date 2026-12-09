class_name ShaderWarm
extends Node3D
## Shader / pipeline warm-up at level load. A cold shader cache stalls the
## drive for ~1 s the first time a crag, cloud puff or house comes into view
## (gomis_check --perf, 2026-12-09). Here one tiny copy of every unique
## (mesh format, material, instancing) pair is drawn right in front of the
## camera for a few frames, then freed. Copies are ~1 mm (under a pixel), so the start frame
## does not change visibly. Particles and sprites are skipped (a copy
## would flash full-size particles in front of the lens). `--no-warm` turns it off for A/B measurements.

const FRAMES := 4
const SIZE := .001

var scope: Node
var made := 0
var cost_ms := 0.


static func run(where: Node) -> ShaderWarm:
	if "--no-warm" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return null
	var w := ShaderWarm.new()
	w.name = "ShaderWarm"
	w.scope = where
	where.add_child(w)
	return w


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var cam: Camera3D
	for i in 60:
		await get_tree().process_frame
		cam = get_viewport().get_camera_3d()
		if cam: break
	if cam == null or not is_instance_valid(scope):
		queue_free()
		return
	var t0 := Time.get_ticks_usec()
	var holder := Node3D.new()
	holder.name = "ShaderWarmCopies"
	cam.add_child(holder)
	var seen := {}
	# The whole tree, not only the land: tyre dust, mud clods and the car
	# are spawned next to it and first drawn when the road turns to dirt.
	await get_tree().process_frame
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if n == self or is_ancestor_of(n): continue
		var copy := _copy(n as GeometryInstance3D, seen)
		if copy == null: continue
		# Spread on a small grid 1.5 m ahead so nothing is culled.
		var k := made
		made += 1
		copy.position = Vector3(((k % 24) - 11.5) * .002, ((k / 24) % 16 - 7.5) * .002, -1.5)
		holder.add_child(copy)
	for i in FRAMES:
		await RenderingServer.frame_post_draw
	cost_ms = (Time.get_ticks_usec() - t0) / 1000.
	print("ShaderWarm: %d copies, %.0f ms" % [made, cost_ms])
	holder.queue_free()
	queue_free()


func _copy(n: GeometryInstance3D, seen: Dictionary) -> GeometryInstance3D:
	var out: GeometryInstance3D
	var mesh: Mesh
	var tag := ""
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
		if mesh == null: return null
		tag = "m"
	elif n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null: return null
		mesh = mm.mesh
		tag = "mm%d%d%d" % [int(mm.use_colors), int(mm.use_custom_data), mm.transform_format]
	else:
		return null
	var fresh := false
	for i in mesh.get_surface_count():
		var fmt: int = (mesh as ArrayMesh).surface_get_format(i) if mesh is ArrayMesh else 0
		var mat: Material = n.material_override
		if mat == null and n is MeshInstance3D: mat = (n as MeshInstance3D).get_active_material(i)
		if mat == null: mat = mesh.surface_get_material(i)
		var key := "%s|%s|%d|%s|%d|%d" % [tag, mesh.get_class(), fmt, mat, n.cast_shadow, int(n.transparency > 0.)]
		if not seen.has(key):
			seen[key] = true
			fresh = true
	if not fresh: return null
	if n is MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		for i in mesh.get_surface_count():
			mi.set_surface_override_material(i, (n as MeshInstance3D).get_surface_override_material(i))
		out = mi
	else:
		var src := (n as MultiMeshInstance3D).multimesh
		var mm := MultiMesh.new()
		mm.transform_format = src.transform_format
		mm.use_colors = src.use_colors
		mm.use_custom_data = src.use_custom_data
		mm.mesh = mesh
		mm.instance_count = 1
		if mm.transform_format == MultiMesh.TRANSFORM_3D: mm.set_instance_transform(0, Transform3D.IDENTITY)
		else: mm.set_instance_transform_2d(0, Transform2D.IDENTITY)
		if mm.use_colors: mm.set_instance_color(0, Color.WHITE)
		if mm.use_custom_data: mm.set_instance_custom_data(0, Color())
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		out = node
	out.material_override = n.material_override
	out.material_overlay = n.material_overlay
	out.cast_shadow = n.cast_shadow
	out.transparency = n.transparency
	var big := maxf(mesh.get_aabb().get_longest_axis_size(), .001)
	out.scale = Vector3.ONE * (SIZE / big)
	return out
