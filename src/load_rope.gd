class_name LoadRope
## Rope lashing around a lying item, as in the sketches: two cross loops,
## plus one along the top for long items. Thin tubes, one shared material.

const R := .026
const SIDES := 6
const COL := Color("#cdb183")
static var _mat: ShaderMaterial


static func mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/painterly_skin.gdshader")
		_mat.set_shader_parameter("tint", COL)
		_mat.set_shader_parameter("stroke_amt", .16)
		_mat.set_shader_parameter("stroke_scale", 14.)
	return _mat


## size: item box in parent space (already scaled), k: parent scale to undo.
static func lash(parent: Node3D, size: Vector3, k := 1.) -> MeshInstance3D:
	var h := size*.5+Vector3.ONE*.012
	var paths: Array = []
	var zs := [-.3, .3] if size.z > .7 else [0.]
	for z in zs:
		var zz: float = z*size.z
		paths.append([Vector3(-h.x, -h.y+.04, zz), Vector3(-h.x, h.y, zz), Vector3(h.x, h.y, zz), Vector3(h.x, -h.y+.04, zz)])
	if size.z > 1.:
		paths.append([Vector3(0, -h.y+.04, -h.z), Vector3(0, h.y, -h.z), Vector3(0, h.y, h.z), Vector3(0, -h.y+.04, h.z)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in paths:
		_tube(st, _round(p), k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Rope"
	mi.mesh = st.commit()
	mi.material_override = mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Upright comic items (cow, safe, aquarium, piano): one belt around the
## lower body, tied to the rack at the corners, so the silhouette stays clear.
static func belt(parent: Node3D, size: Vector3, k := 1.) -> MeshInstance3D:
	var h := size*.5+Vector3.ONE*.014
	var y := -h.y+size.y*.3
	var loop := [Vector3(0, y, -h.z), Vector3(h.x, y, -h.z), Vector3(h.x, y, h.z), Vector3(-h.x, y, h.z), Vector3(-h.x, y, -h.z), Vector3(0, y, -h.z)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st, _round(loop), k)
	for x in [-1., 1.]:
		for z in [-1., 1.]:
			_tube(st, PackedVector3Array([Vector3(x*h.x, y, z*h.z*.8), Vector3(x*(h.x+.06), -h.y+.02, z*h.z*.8)]), k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Rope"
	mi.mesh = st.commit()
	mi.material_override = mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Round the corners a little and add slight slack sag on the top run.
static func _round(p: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.append(p[0])
	for i in range(1, p.size()-1):
		var a: Vector3 = p[i-1]
		var b: Vector3 = p[i]
		var c: Vector3 = p[i+1]
		var r := minf(.06, minf(a.distance_to(b), b.distance_to(c))*.4)
		var u := b+(a-b).normalized()*r
		var v := b+(c-b).normalized()*r
		for t in [0., .33, .66, 1.]:
			out.append(u.lerp(b, t).lerp(b.lerp(v, t), t))
	out.append(p[p.size()-1])
	return out


static func _tube(st: SurfaceTool, pts: PackedVector3Array, k: float) -> void:
	var rings: Array = []
	for i in pts.size():
		var d := (pts[mini(i+1, pts.size()-1)]-pts[maxi(i-1, 0)]).normalized()
		var side := d.cross(Vector3.UP if absf(d.y) < .9 else Vector3.RIGHT).normalized()
		var up := side.cross(d).normalized()
		var ring: Array = []
		for s in SIDES:
			var a := TAU*s/SIDES
			ring.append((pts[i]+(side*cos(a)+up*sin(a))*R)/k)
		rings.append(ring)
	for i in rings.size()-1:
		for s in SIDES:
			var n := (s+1)%SIDES
			var a: Vector3 = rings[i][s]
			var b: Vector3 = rings[i][n]
			var c: Vector3 = rings[i+1][s]
			var d: Vector3 = rings[i+1][n]
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
			st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)
