class_name ProvingProps
extends Node3D
## Hills, ramps, side slope, boulders, loose stones, trees, winch posts, signs,
## crops and the destruction alley.

const BOULDER := preload("res://assets/boulder/namaqualand_boulder_03.gltf")
const SURF := RallyCourse.Surface

var course: ProvingCourse
var ground: ProvingGround
var mobile := false
var anchors: Array[Node3D] = []
var breakables: Array[Breakable] = []
var stones: Array[RigidBody3D] = []
var field: ProvingField
var _rng := RandomNumberGenerator.new()
var _boulder_mesh: Mesh
var _boulder_shape: Shape3D
var _boulder_mat: Material
var _fixed := {}


func _ready() -> void:
	_rng.seed = 7711
	_load_boulder()
	_hills()
	_camber()
	_jumps()
	_jetty()
	_rock_garden()
	_ford_stones()
	_trees()
	_posts()
	_alley()
	field = ProvingField.new()
	field.course = course
	field.mobile = mobile
	add_child(field)
	_signs()


func _fixed_mat(splat: Color) -> ShaderMaterial:
	var key := splat.to_html()
	if not _fixed.has(key):
		var m := ground.ground_mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("use_fixed", true)
		m.set_shader_parameter("fixed_splat", Vector4(splat.r, splat.g, splat.b, splat.a))
		_fixed[key] = m
	return _fixed[key]


func _surface_splat(s: int) -> Color:
	match s:
		SURF.DIRT: return Color(0, 1, 0, 0)
		SURF.MUD: return Color(1, 0, 0, 0)
		SURF.ASPHALT: return Color(0, 0, 1, 0)
		_: return Color(0, 0, 0, 0)


## Solid from a list of convex points plus explicit faces (quads/tris as index
## lists) for flat-shaded rendering.
func _solid(points: PackedVector3Array, faces: Array, surface: int, footprint: Rect2, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("impact_surface", "ground")
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centroid := Vector3.ZERO
	for p in points:
		centroid += p
	centroid /= points.size()
	for f: Array in faces:
		var fc := Vector3.ZERO
		for i in f:
			fc += points[i]
		fc /= f.size()
		for k in range(1, f.size() - 1):
			var a := points[f[0]]
			var b := points[f[k]]
			var c := points[f[k + 1]]
			var n := (b - a).cross(c - a)
			if n.length() < 1e-6:
				continue
			# Godot draws clockwise triangles as front faces.
			if n.dot(fc - centroid) > 0.0:
				var t := b
				b = c
				c = t
			var out := -(b - a).cross(c - a).normalized()
			st.set_normal(out)
			st.add_vertex(a)
			st.set_normal(out)
			st.add_vertex(b)
			st.set_normal(out)
			st.add_vertex(c)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _fixed_mat(_surface_splat(surface))
	body.add_child(mi)
	add_child(body)
	course.pads.append([footprint, yaw, surface])
	return body


## Ramp lane along +z: up at `deg`, flat top, gentle way down.
func _lane(x: float, z0: float, width: float, height: float, deg: float, top: float, down_deg: float, surface: int) -> float:
	# A toe at half the slope eases the approach (cars have overhangs).
	var toe_len := 0.0 if deg > 80.0 else 3.0
	var toe_h := toe_len * tan(deg_to_rad(deg * 0.5))
	var up := (height - toe_h) / tan(deg_to_rad(deg))
	var down := height / tan(deg_to_rad(down_deg))
	var w := width * 0.5
	var b := -0.6
	var zt := z0 + toe_len
	var zs := [z0, zt + up, zt + up + top, zt + up + top + down]
	var pts := PackedVector3Array([
		Vector3(x - w, b, zs[0]), Vector3(x + w, b, zs[0]), Vector3(x - w, b, zs[3]), Vector3(x + w, b, zs[3]),
		Vector3(x - w, 0.0, zs[0]), Vector3(x + w, 0.0, zs[0]),
		Vector3(x - w, height, zs[1]), Vector3(x + w, height, zs[1]),
		Vector3(x - w, height, zs[2]), Vector3(x + w, height, zs[2]),
		Vector3(x - w, 0.0, zs[3]), Vector3(x + w, 0.0, zs[3]),
		Vector3(x - w, toe_h, zt), Vector3(x + w, toe_h, zt),
	])
	# The toe breaks convexity, so the slope is two solids sharing the toe edge.
	if toe_len > 0.0:
		var toe := PackedVector3Array([pts[0], pts[1], Vector3(x - w, b, zt), Vector3(x + w, b, zt), pts[4], pts[5], pts[12], pts[13]])
		_solid(toe, [[4, 6, 7, 5], [0, 4, 5, 1], [0, 2, 6, 4], [1, 5, 7, 3], [2, 3, 7, 6]], surface, Rect2(x - w, z0, width, toe_len))
		pts[0] = Vector3(x - w, b, zt)
		pts[1] = Vector3(x + w, b, zt)
		pts[4] = pts[12]
		pts[5] = pts[13]
	pts.resize(12)
	var faces := [[4, 6, 7, 5], [6, 8, 9, 7], [8, 10, 11, 9], [0, 4, 5, 1], [2, 3, 11, 10],
		[0, 2, 10, 8, 6, 4], [1, 5, 7, 9, 11, 3]]
	_solid(pts, faces, surface, Rect2(x - w, zt, width, zs[3] - zt))
	return zs[3]


func _hills() -> void:
	# Four lanes up to a 7 m plateau: 15° dirt, 25° grass, 35° dirt, 25° slick clay.
	var lanes := [[-18.0, 15.0, SURF.DIRT], [-6.0, 25.0, SURF.GRASS], [6.0, 35.0, SURF.DIRT], [18.0, 25.0, SURF.MUD]]
	for l in lanes:
		_lane(l[0], 50.0, 12.0, 7.0, l[1], 10.0, 14.0, l[2])
		var post := _anchor_post(Vector3(l[0] + 3.5, 7.0, 50.0 + 7.0 / tan(deg_to_rad(l[1])) + 8.0))
		post.name = "HillPost%d" % int(l[1])


func _camber() -> void:
	# Side slope: drive along +z with the left side 5 m up (≈ 20–30° roll).
	var r := course.CAMBER
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	for seg in 2:
		var height := 5.0 if seg == 0 else 7.6
		var za := z0 + seg * 40.0
		var zb := za + 38.0
		var ramp := 12.0
		var pts := PackedVector3Array([
			Vector3(x0, -0.6, za), Vector3(x1, -0.6, za), Vector3(x0, -0.6, zb), Vector3(x1, -0.6, zb),
			Vector3(x1, 0.0, za), Vector3(x1, 0.0, zb),
			Vector3(x0, 0.0, za), Vector3(x0, 0.0, zb),
			Vector3(x0, height, za + ramp), Vector3(x0, height, zb - ramp),
		])
		var faces := [[4, 6, 8], [6, 7, 9, 8], [5, 9, 7], [4, 8, 9, 5], [0, 1, 4, 6], [2, 7, 5, 3]]
		_solid(pts, faces, SURF.GRASS, Rect2(x0, za, x1 - x0, zb - za))


func _kicker(x: float, z: float, h: float, length: float, width: float, landing_gap: float, landing_len: float) -> void:
	var w := width * 0.5
	var pts := PackedVector3Array([
		Vector3(x - w, -0.6, z), Vector3(x + w, -0.6, z), Vector3(x - w, -0.6, z + length), Vector3(x + w, -0.6, z + length),
		Vector3(x - w, 0.0, z), Vector3(x + w, 0.0, z), Vector3(x - w, h, z + length), Vector3(x + w, h, z + length),
	])
	# Curved lip feel: two slopes, steeper at the end.
	var mid := z + length * 0.55
	pts.append(Vector3(x - w, h * 0.38, mid))
	pts.append(Vector3(x + w, h * 0.38, mid))
	var faces := [[4, 8, 9, 5], [8, 6, 7, 9], [6, 2, 3, 7], [0, 1, 5, 4], [0, 4, 8, 6, 2], [1, 3, 7, 9, 5]]
	_solid(pts, faces, SURF.DIRT, Rect2(x - w, z, width, length))
	if landing_len > 0.0:
		# Tabletop: a short jump lands on the flat top, a full one on the slope.
		var zt := z + length
		var zl := zt + landing_gap
		var tw := w + 1.0
		var table := PackedVector3Array([
			Vector3(x - tw, -0.6, zt), Vector3(x + tw, -0.6, zt), Vector3(x - tw, -0.6, zl), Vector3(x + tw, -0.6, zl),
			Vector3(x - tw, h * 0.92, zt), Vector3(x + tw, h * 0.92, zt), Vector3(x - tw, h * 0.92, zl), Vector3(x + tw, h * 0.92, zl),
		])
		_solid(table, [[4, 6, 7, 5], [0, 4, 5, 1], [0, 2, 6, 4], [1, 5, 7, 3], [2, 3, 7, 6]], SURF.GRASS, Rect2(x - tw, zt, tw * 2.0, landing_gap))
		var pl := PackedVector3Array([
			Vector3(x - tw, -0.6, zl), Vector3(x + tw, -0.6, zl), Vector3(x - tw, -0.6, zl + landing_len), Vector3(x + tw, -0.6, zl + landing_len),
			Vector3(x - tw, h * 0.92, zl), Vector3(x + tw, h * 0.92, zl), Vector3(x - tw, 0.0, zl + landing_len), Vector3(x + tw, 0.0, zl + landing_len),
		])
		_solid(pl, [[4, 6, 7, 5], [0, 4, 5, 1], [0, 2, 6, 4], [1, 5, 7, 3], [2, 3, 7, 6]], SURF.DIRT,
			Rect2(x - tw, zl, tw * 2.0, landing_len))


func _jumps() -> void:
	_kicker(-106.0, 36.0, 1.0, 5.0, 6.0, 7.0, 9.0)
	_kicker(-90.0, 36.0, 2.0, 8.0, 7.0, 13.0, 13.0)
	_kicker(-72.0, 36.0, 3.2, 11.0, 8.0, 19.0, 17.0)
	# A free kicker for flips and a tabletop further on.
	_kicker(-106.0, 80.0, 1.6, 4.5, 5.0, 0.0, 0.0)
	_kicker(-82.0, 82.0, 2.2, 9.0, 10.0, -0.01, 0.0)
	_lane(-82.0, 91.0, 10.0, 2.2, 89.0, 8.0, 14.0, SURF.DIRT)


func _jetty() -> void:
	# A launch ramp into the lake from the west beach.
	var x := course.LAKE_C.x - course.LAKE_R - 6.0
	var z := course.LAKE_C.y
	var h := 1.8
	var length := 9.0
	var base := ProvingCourse.base_height(x, z)
	var pts := PackedVector3Array([
		Vector3(x, base - 0.6, z - 2.5), Vector3(x, base - 0.6, z + 2.5), Vector3(x + length, base - 0.6, z - 2.5), Vector3(x + length, base - 0.6, z + 2.5),
		Vector3(x, base, z - 2.5), Vector3(x, base, z + 2.5), Vector3(x + length, base + h, z - 2.5), Vector3(x + length, base + h, z + 2.5),
	])
	var body := _solid(pts, [[4, 5, 7, 6], [0, 4, 6, 2], [1, 3, 7, 5], [2, 6, 7, 3], [0, 1, 5, 4]], SURF.ASPHALT,
		Rect2(x, z - 2.5, length, 5.0))
	(body.get_child(1) as MeshInstance3D).material_override = Breakable._mat(Color("#8a6a45"))


func _load_boulder() -> void:
	var scene := BOULDER.instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_boulder_mesh = mi.mesh
	_boulder_mat = mi.get_active_material(0)
	var aabb := _boulder_mesh.get_aabb()
	set_meta("boulder_aabb", aabb)
	_boulder_shape = _boulder_mesh.create_convex_shape(true, true)
	scene.free()


func _boulder(at: Vector3, diameter: float, solid_ground := true) -> StaticBody3D:
	var aabb: AABB = get_meta("boulder_aabb")
	var s := diameter / maxf(aabb.size.x, aabb.size.z)
	var body := StaticBody3D.new()
	body.collision_layer = 1 if solid_ground else 4
	body.collision_mask = 0
	body.set_meta("impact_surface", "stone")
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
	body.transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at)
	var cs := CollisionShape3D.new()
	cs.shape = _boulder_shape
	cs.scale = Vector3.ONE * s
	cs.position = -aabb.get_center() * s + Vector3(0, aabb.size.y * s * 0.5, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _boulder_mesh
	mi.scale = Vector3.ONE * s
	mi.position = cs.position
	body.add_child(mi)
	add_child(body)
	return body


func _rock_garden() -> void:
	var r := course.ROCKS
	var placed: Array[Vector3] = []
	var tries := 0
	while placed.size() < (26 if mobile else 38) and tries < 400:
		tries += 1
		var p := Vector2(_rng.randf_range(r.position.x + 2, r.end.x - 2), _rng.randf_range(r.position.y + 2, r.end.y - 2))
		var d := _rng.randf_range(0.5, 1.4) if _rng.randf() < 0.8 else _rng.randf_range(2.6, 3.6)
		var ok := true
		for q in placed:
			if Vector2(q.x, q.z).distance_to(p) < (d + q.y) * 0.62:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector3(p.x, d, p.y))
		# Half buried.
		var b := _boulder(Vector3(p.x, ProvingCourse.base_height(p.x, p.y) - d * 0.32, p.y), d)
		if d > 2.5:
			_mark_anchor(b, Vector3(p.x, ProvingCourse.base_height(p.x, p.y) + d * 0.3, p.y))
	# Loose stones that tumble under the tyres.
	for i in (40 if mobile else 80):
		var p := Vector2(_rng.randf_range(r.position.x, r.end.x), _rng.randf_range(r.position.y, r.end.y))
		_stone(Vector3(p.x, ProvingCourse.base_height(p.x, p.y) + 0.3, p.y), _rng.randf_range(0.18, 0.42))
	# Scree strip on the main line through the garden: stones the tyres spit out.
	for i in (16 if mobile else 36):
		var p := Vector2(_rng.randf_range(r.position.x + 2.0, r.position.x + 34.0), _rng.randf_range(8.0, 16.0))
		_stone(Vector3(p.x, ProvingCourse.base_height(p.x, p.y) + 0.3, p.y), _rng.randf_range(0.16, 0.3))
	# Also a scatter along the ford and on the gravel track.
	for i in 24:
		var x := _rng.randf_range(-14, 14)
		var z := ProvingCourse._river_mid(x) + _rng.randf_range(-9, 9)
		_stone(Vector3(x, ProvingCourse.base_height(x, z) + 0.3, z), _rng.randf_range(0.2, 0.35))


func _stone(at: Vector3, d: float) -> void:
	var aabb: AABB = get_meta("boulder_aabb")
	var s := d / maxf(aabb.size.x, aabb.size.z)
	var rb := RigidBody3D.new()
	rb.mass = 2600.0 * 0.5 * d * d * d
	rb.collision_layer = 16
	rb.collision_mask = 1 | 4 | 16
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = d * 0.42
	cs.shape = sphere
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _boulder_mesh
	mi.scale = Vector3.ONE * s
	mi.position = -aabb.get_center() * s
	rb.add_child(mi)
	rb.position = at
	rb.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)
	rb.can_sleep = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.15
	rb.physics_material_override = pm
	add_child(rb)
	stones.append(rb)


func _ford_stones() -> void:
	# Bigger stones on the river bed: bumps under the water.
	for i in 22:
		var x := _rng.randf_range(-16, 16)
		var z := ProvingCourse._river_mid(x) + _rng.randf_range(-7, 7)
		_boulder(Vector3(x, ProvingCourse.base_height(x, z) - 0.25, z), _rng.randf_range(0.6, 1.3))
	# Stones along the lake's east bank.
	for i in 14:
		var a := _rng.randf_range(-0.9, 0.9)
		var p := course.LAKE_C + Vector2(cos(a), sin(a)) * course.LAKE_R * _rng.randf_range(0.92, 1.1)
		_boulder(Vector3(p.x, ProvingCourse.base_height(p.x, p.y) - 0.4, p.y), _rng.randf_range(1.0, 2.6))


var _tree_meshes: Array[Mesh] = []
var _tree_mat: StandardMaterial3D


func _tree_mesh(i: int) -> Mesh:
	if _tree_meshes.is_empty():
		_tree_mat = StandardMaterial3D.new()
		_tree_mat.vertex_color_use_as_albedo = true
		_tree_mat.roughness = 0.9
		for n in ["fir_a", "fir_b", "tree_a", "tree_b", "bush_a", "bush_b"]:
			var scene := (load("res://assets/mestia/%s.glb" % n) as PackedScene).instantiate()
			_tree_meshes.append((scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh)
			scene.free()
	return _tree_meshes[i]


func _tree(at: Vector2, h: float, kind: int, anchor := true) -> StaticBody3D:
	var y := ProvingCourse.base_height(at.x, at.y)
	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.set_meta("impact_surface", "tree")
	body.position = Vector3(at.x, y, at.y)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.16 + h * 0.012
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _tree_mesh(kind)
	mi.material_override = _tree_mat
	mi.scale = Vector3.ONE * h
	mi.rotation.y = _rng.randf() * TAU
	mi.visibility_range_end = 150.0 if mobile else 240.0
	body.add_child(mi)
	body.set_meta("crown", mi)
	add_child(body)
	if anchor:
		_mark_anchor(body, body.position + Vector3.UP * 0.9)
	return body


func _trees() -> void:
	# Ring of trees around the mud basin (winch anchors) and along the river.
	for i in 22:
		var a := TAU * i / 22.0 + _rng.randf_range(-0.08, 0.08)
		var q := course.MUD_C + Vector2(cos(a) * (course.MUD_R.x + 6.0), sin(a) * (course.MUD_R.y + 6.0))
		if Vector2(q.x, q.y).distance_to(Vector2(-46, -26)) < 8.0:
			continue
		_tree(q, _rng.randf_range(7.0, 11.0), _rng.randi() % 4)
	for i in 40:
		var x := _rng.randf_range(-140, 140)
		if absf(x) < 26.0:
			continue
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var z := ProvingCourse._river_mid(x) + side * _rng.randf_range(15, 22)
		if Vector2(x, z).distance_to(course.LAKE_C) < course.LAKE_R * 1.4:
			continue
		_tree(Vector2(x, z), _rng.randf_range(7.0, 12.0), _rng.randi() % 4)
	# Forest backdrop near the edges.
	for i in (90 if mobile else 180):
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(126.0, 146.0)
		var p := Vector2(cos(a), sin(a)) * r
		p = p.clamp(Vector2(-146, -146), Vector2(146, 146))
		if Rect2(-148, 8, 34, 114).has_point(p):
			continue  # keep the whoops / cargo corridor open
		_tree(p, _rng.randf_range(9.0, 15.0), _rng.randi() % 2, false)
	# Bushes dotted on the grass.
	for i in 60:
		var p := Vector2(_rng.randf_range(-130, 130), _rng.randf_range(-130, 130))
		if course.surface_at(Vector3(p.x, ProvingCourse.base_height(p.x, p.y), p.y)) != SURF.GRASS:
			continue
		if course.HILLS.grow(4).has_point(p) or course.JUMPS.grow(4).has_point(p) or course.FIELD.grow(4).has_point(p) or course.CAMBER.grow(4).has_point(p):
			continue
		if p.length() < 30.0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _tree_mesh(4 + _rng.randi() % 2)
		mi.material_override = _tree_mat
		mi.scale = Vector3.ONE * _rng.randf_range(1.2, 2.2)
		mi.position = Vector3(p.x, ProvingCourse.base_height(p.x, p.y), p.y)
		mi.visibility_range_end = 120.0
		add_child(mi)


func _mark_anchor(node: Node3D, point: Vector3) -> void:
	node.add_to_group("winch_anchor")
	node.set_meta("anchor_point", point)
	anchors.append(node)


func _anchor_post(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.set_meta("impact_surface", "rail")
	body.position = at
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.18
	cyl.height = 1.4
	cs.shape = cyl
	cs.position.y = 0.7
	body.add_child(cs)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.16
	mesh.bottom_radius = 0.2
	mesh.height = 1.4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = 0.7
	mi.material_override = Breakable._mat(Color("#e7b416"))
	body.add_child(mi)
	var cap := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.2
	cap.mesh = tm
	cap.position.y = 1.35
	cap.rotation.x = PI * 0.5
	cap.material_override = Breakable._mat(Color("#3a3f44"))
	body.add_child(cap)
	add_child(body)
	_mark_anchor(body, at + Vector3.UP * 1.2)
	return body


func _posts() -> void:
	# Posts at the mud pit and the ford exit for winch practice.
	for p in [Vector2(-104, -40), Vector2(-60, -54), Vector2(4, -124), Vector2(-6, -92)]:
		_anchor_post(Vector3(p.x, ProvingCourse.base_height(p.x, p.y), p.y))


func _place(kind: Breakable.Kind, x: float, z: float, yaw := 0.0, lift := 0.0) -> Breakable:
	var b := Breakable.make(kind, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, ProvingCourse.base_height(x, z) + lift, z)))
	add_child(b)
	breakables.append(b)
	return b


func _alley() -> void:
	# Crate pyramid.
	for row in 3:
		for i in 3 - row:
			for d in 2:
				_place(Breakable.Kind.CRATE, -1.0 + i * 0.95 + row * 0.47, -46.0 - d * 0.95, 0.0, row * 0.91)
	# Barrel pyramid.
	for row in 3:
		for i in 3 - row:
			_place(Breakable.Kind.BARREL, 9.0 + i * 0.66 + row * 0.33, -46.0, 0.0, row * 0.93)
	# Fence across the left half.
	for i in 7:
		_place(Breakable.Kind.FENCE, -22.5 + i * 3.0, -56.0)
	# Bus-stop glass.
	_place(Breakable.Kind.GLASS, 12.0, -58.0)
	_place(Breakable.Kind.GLASS, 14.4, -58.0)
	# Saplings.
	for i in 9:
		_place(Breakable.Kind.SAPLING, -18.0 + i * 4.5, -68.0 + (i % 2) * 1.5)
	# Mailboxes and cones.
	for i in 6:
		_place(Breakable.Kind.MAILBOX, 21.0, -38.0 - i * 8.0, PI * 0.5)
	for i in 8:
		_place(Breakable.Kind.CONE, -14.0 + (i % 2) * 4.0, -38.0 - i * 5.5)
	for i in 3:
		_place(Breakable.Kind.BALE, -6.0 + i * 1.6, -76.0, 0.0)
	# Tyre wall at the end.
	for i in 14:
		_place(Breakable.Kind.TYRES, -10.0 + i * 0.8, -83.0)
		_place(Breakable.Kind.TYRES, -9.6 + i * 0.8, -83.0, 0.0, 1.2)
	# A concrete jersey barrier for full-speed damage tests.
	var wall := StaticBody3D.new()
	wall.collision_layer = 4
	wall.set_meta("impact_surface", "wall")
	wall.position = Vector3(-20.0, 0.0, -44.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 1.0, 0.8)
	cs.shape = box
	cs.position.y = 0.5
	wall.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	mi.position.y = 0.5
	mi.material_override = Breakable._mat(Color("#bdb8ad"))
	wall.add_child(mi)
	add_child(wall)


func _signs() -> void:
	var labels := [
		[Vector3(-40, 3.0, -20), "ГРЯЗЬ · яма 0,6 м"], [Vector3(0, 3.0, -92), "БРОД · 0,8 м · течение"],
		[Vector3(52, 3.0, -60), "ОЗЕРО · трамплин"], [Vector3(40, 3.0, 6), "КАМНИ"],
		[Vector3(-18, 3.0, 46), "15°"], [Vector3(-6, 3.0, 46), "25°"], [Vector3(6, 3.0, 46), "35°"],
		[Vector3(18, 3.0, 46), "25° скользко"], [Vector3(-45, 3.0, 40), "КРЕН 20° / 30°"],
		[Vector3(-89, 3.0, 30), "ТРАМПЛИНЫ 1 / 2 / 3 м"], [Vector3(-132, 3.0, 16), "ГРЕБЁНКА"],
		[Vector3(34, 3.0, 36), "ПОЛЕ · пшеница · кукуруза · трава"], [Vector3(0, 3.0, -30), "РАЗРУШЕНИЯ"],
	]
	for l in labels:
		var t := Label3D.new()
		t.text = l[1]
		t.font_size = 72
		t.outline_size = 18
		t.pixel_size = 0.012
		t.modulate = Color("#fff6e0")
		t.outline_modulate = Color("#2a2420")
		t.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		var p: Vector3 = l[0]
		t.position = Vector3(p.x, ProvingCourse.base_height(p.x, p.z) + p.y, p.z)
		t.visibility_range_end = 90.0
		add_child(t)
