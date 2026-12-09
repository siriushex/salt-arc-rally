class_name ProvingField
extends Node3D
## Wheat, corn, tall grass and shrubs on the field. Clumps are MultiMesh
## instances in 12 m chunks (visibility range); the crop shader bends them by
## wind, the car hull and the crush map. Shrubs are separate nodes: they shake,
## shed leaves and drag the car when it ploughs through.

const CROP := preload("res://shaders/proving_crop.gdshader")
const CHUNK := 12.0

var course: ProvingCourse
var mobile := false
var materials: Array[ShaderMaterial] = []
var shrubs: Array[Node3D] = []
var _shake: PackedFloat32Array
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1923
	var f := course.FIELD
	var half_x := f.size.x * 0.5
	var half_z := f.size.y * 0.5
	var dens := 0.6 if mobile else 1.0
	# Four blocks: wheat | corn / tall grass | shrubs+reeds.
	_block(Rect2(f.position, Vector2(half_x, half_z)), _wheat_mesh(), _crop_mat(1.0, 1.0, 0.0, Color("#b8902f"), Color("#f2d77a"), Color("#8f7a3c")), 2.6 * dens)
	_block(Rect2(f.position + Vector2(half_x, 0), Vector2(half_x, half_z)), _corn_mesh(), _crop_mat(2.3, 1.25, 0.0, Color("#4f7d2a"), Color("#a7c65a"), Color("#7b7a3e")), 0.75 * dens)
	_block(Rect2(f.position + Vector2(0, half_z), Vector2(half_x, half_z)), _grass_mesh(), _crop_mat(0.85, 0.8, 0.55, Color("#4d8a35"), Color("#c3d968"), Color("#6c8a3a")), 2.2 * dens)
	_shrubs(Rect2(f.position + Vector2(half_x, half_z), Vector2(half_x, half_z)))


func _crop_mat(h: float, stiff: float, spring: float, base: Color, tip: Color, crushed: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CROP
	m.set_shader_parameter("crush", course.crush.texture)
	m.set_shader_parameter("crush_rect", Vector4(course.crush.rect.position.x, course.crush.rect.position.y,
		course.crush.rect.size.x + course.crush.cell, course.crush.rect.size.y + course.crush.cell))
	m.set_shader_parameter("height", h)
	m.set_shader_parameter("stiffness", stiff)
	m.set_shader_parameter("springback", spring)
	m.set_shader_parameter("base_col", base)
	m.set_shader_parameter("tip_col", tip)
	m.set_shader_parameter("crushed_col", crushed)
	materials.append(m)
	return m


func update_car(car: RallyVehicle, t: float) -> void:
	var fwd := -car.global_basis.z
	for m in materials:
		m.set_shader_parameter("car_pos", car.global_position)
		m.set_shader_parameter("car_fwd", fwd)
		m.set_shader_parameter("car_vel", car.linear_velocity)
		m.set_shader_parameter("car_half", Vector2(car.tune.body_size.x * 0.5, car.tune.body_size.z * 0.5))
		m.set_shader_parameter("time_s", t)


func _block(area: Rect2, mesh: Mesh, mat: ShaderMaterial, per_m2: float) -> void:
	var cx := ceili(area.size.x / CHUNK)
	var cz := ceili(area.size.y / CHUNK)
	for iz in cz:
		for ix in cx:
			var r := Rect2(area.position + Vector2(ix, iz) * CHUNK, Vector2(CHUNK, CHUNK)).intersection(area)
			var count := int(r.get_area() * per_m2)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = count
			for i in count:
				var x := _rng.randf_range(r.position.x, r.end.x)
				var z := _rng.randf_range(r.position.y, r.end.y)
				var s := _rng.randf_range(0.8, 1.2)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.15), s))
				mm.set_instance_transform(i, Transform3D(basis, Vector3(x, ProvingCourse.base_height(x, z) - 0.03, z)))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.visibility_range_end = 70.0 if mobile else 110.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.extra_cull_margin = 3.0
			add_child(mi)


## A clump of thin blades with seed heads, ~0.95 m tall.
func _wheat_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := TAU * i / 9.0 + _rng.randf() * 0.5
		var r := _rng.randf_range(0.02, 0.13)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := _rng.randf_range(0.8, 1.0)
		var lean := Vector3(cos(a), 0, sin(a)) * 0.06
		_blade(st, base, base + lean + Vector3.UP * h * 0.82, 0.012, a + PI * 0.5)
		# Ear: a thicker spindle at the top.
		_blade(st, base + lean + Vector3.UP * h * 0.8, base + lean * 1.3 + Vector3.UP * h, 0.03, a)
		_blade(st, base + lean + Vector3.UP * h * 0.8, base + lean * 1.3 + Vector3.UP * h, 0.03, a + PI * 0.5)
	st.generate_normals()
	return st.commit()


## Corn stalk with broad drooping leaves, ~2.3 m.
func _corn_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blade(st, Vector3.ZERO, Vector3(0, 2.25, 0), 0.035, 0.0)
	_blade(st, Vector3.ZERO, Vector3(0, 2.25, 0), 0.035, PI * 0.5)
	for i in 7:
		var y := 0.35 + i * 0.27
		var a := i * 2.4
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := dir * 0.38 + Vector3.UP * (y + 0.22)
		var tip := dir * 0.7 + Vector3.UP * (y - 0.05)
		var side := Vector3(-dir.z, 0, dir.x) * 0.06
		_quad(st, Vector3.UP * y - side * 0.3, Vector3.UP * y + side * 0.3, mid + side, mid - side)
		_quad(st, mid - side, mid + side, tip + side * 0.2, tip - side * 0.2)
	# Tassel and cob.
	_blade(st, Vector3(0, 2.2, 0), Vector3(0.05, 2.45, 0), 0.05, 0.3)
	_blade(st, Vector3(0.05, 1.1, 0), Vector3(0.12, 1.45, 0.02), 0.05, 1.0)
	st.generate_normals()
	return st.commit()


func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.0, 0.18)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := _rng.randf_range(0.5, 0.85)
		var lean := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.1, 0.25)
		_blade(st, base, base + lean + Vector3.UP * h, 0.03, a + PI * 0.5, true)
	st.generate_normals()
	return st.commit()


func _blade(st: SurfaceTool, a: Vector3, b: Vector3, w: float, ang: float, taper := false) -> void:
	var side := Vector3(cos(ang), 0, sin(ang)) * w
	var top := side * (0.15 if taper else 0.6)
	_quad(st, a - side, a + side, b + top, b - top)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _shrubs(area: Rect2) -> void:
	var mats := []
	var meshes: Array[Mesh] = []
	for n in ["bush_a", "bush_b"]:
		var scene := (load("res://assets/mestia/%s.glb" % n) as PackedScene).instantiate()
		meshes.append((scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh)
		scene.free()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	# Reeds along the low side.
	_block(Rect2(area.position, Vector2(area.size.x, area.size.y * 0.25)), _grass_mesh(),
		_crop_mat(1.3, 0.9, 0.7, Color("#556b2f"), Color("#b5b065"), Color("#6b6a3a")), 1.6)
	var count := 34 if mobile else 55
	_shake.resize(count)
	for i in count:
		var p := Vector2(_rng.randf_range(area.position.x + 1, area.end.x - 1), _rng.randf_range(area.position.y + area.size.y * 0.3, area.end.y - 1))
		var root := Node3D.new()
		root.position = Vector3(p.x, ProvingCourse.base_height(p.x, p.y), p.y)
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i % 2]
		mi.material_override = mat
		mi.scale = Vector3.ONE * _rng.randf_range(1.6, 2.6)
		mi.rotation.y = _rng.randf() * TAU
		root.add_child(mi)
		root.set_meta("radius", mi.scale.x * 0.45)
		add_child(root)
		shrubs.append(root)


## Shrubs the car is ploughing through: drag, shake, leaves. Returns the drag
## force to apply to the car this tick.
func shrub_drag(car: RallyVehicle, dt: float) -> Vector3:
	var drag := Vector3.ZERO
	var p := car.global_position
	if not course.FIELD.grow(6.0).has_point(Vector2(p.x, p.z)):
		return drag
	for i in shrubs.size():
		var s := shrubs[i]
		var d := Vector2(s.position.x - p.x, s.position.z - p.z).length()
		var r: float = s.get_meta("radius") + car.tune.body_size.x * 0.5
		if d < r and car.speed > 0.5:
			var depth := 1.0 - d / r
			drag -= car.linear_velocity * depth * car.mass * 0.9
			if _shake[i] < 0.3:
				ProvingFx.leaves(self, s.position + Vector3.UP * 1.0, int(6 + car.speed * 1.5))
				ProvingAudioBus.play_hit("BUSH", s.position, car.speed)
			_shake[i] = minf(1.0, _shake[i] + dt * (3.0 + car.speed * 0.4))
		if _shake[i] > 0.0:
			_shake[i] = maxf(0.0, _shake[i] - dt * 1.4)
			var mi := s.get_child(0) as Node3D
			var t := Time.get_ticks_msec() * 0.001
			var away := Vector3(s.position.x - p.x, 0, s.position.z - p.z).normalized()
			mi.rotation.x = (sin(t * 23.0) * 0.12 + away.z * 0.35) * _shake[i]
			mi.rotation.z = (cos(t * 19.0) * 0.12 - away.x * 0.35) * _shake[i]
	return drag
