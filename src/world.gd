class_name RallyWorld
extends Node3D

const SAND: Shader = preload("res://shaders/sand.gdshader")
const WATER: Shader = preload("res://shaders/water.gdshader")
const ASPHALT: Shader = preload("res://shaders/asphalt.gdshader")

var course: RallyCourse
var district: MiamiDistrict
var environment: Environment
var sun: DirectionalLight3D
var ground_material: ShaderMaterial
var water_material: ShaderMaterial

var _gate_faces: Array[StandardMaterial3D] = []
var _gate_numbers: Array[Label3D] = []
var _active_gate := 0
var _random := RandomNumberGenerator.new()
var _iron: StandardMaterial3D = RallyArt.material(Color("#27373d"), 0.54, 0.35)
var _pale: StandardMaterial3D = RallyArt.material(Color("#c5c6ad"), 0.79)


func _ready() -> void:
	_random.seed = 42073 if course.night else 62791
	_make_light()
	if course is AlpineCourse:
		var valley := AlpineLand.new()
		add_child(valley)
		valley.build(self,course)
		return
	_make_terrain()
	if course.city:
		_make_sea()
		district = MiamiDistrict.new()
		district.course = course
		add_child(district)
		return
	if course.night:
		_make_terminal()
	else:
		_make_coast()
	_make_gates()


func set_target(index: int) -> void:
	_active_gate = index
	for gate_index in _gate_faces.size():
		var active: bool = gate_index == index
		var paint: StandardMaterial3D = _gate_faces[gate_index]
		paint.albedo_color = Color("#37be9a") if active else Color("#576c64")
		paint.emission = paint.albedo_color
		paint.emission_energy_multiplier = 0.84 if active else 0.08
		_gate_numbers[gate_index].visible = active


func _make_light() -> void:
	var env := Environment.new()
	environment = env
	var sky := Sky.new()
	if course.night:
		var stars := PanoramaSkyMaterial.new()
		stars.panorama = preload("res://assets/moonless_golf.hdr")
		stars.energy_multiplier = 0.27
		sky.sky_material = stars
	else:
		var sea_sky := ShaderMaterial.new()
		sea_sky.shader = preload("res://shaders/coastal_sky.gdshader")
		sea_sky.set_shader_parameter("panorama", preload("res://assets/secluded_beach.hdr"))
		sky.sky_material = sea_sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04 if course.night else 0.82
	env.adjustment_enabled = true
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.7
	env.ssr_enabled = course.night
	env.ssr_max_steps = 54
	env.glow_enabled = true
	env.glow_intensity = 0.64 if course.night else 0.21
	env.glow_bloom = 0.095 if course.night else 0.0
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a5c2d5") if course.night else Color("#c4dcf9")
	env.ambient_light_energy = 0.245 if course.night else 0.32
	env.fog_enabled = true
	env.fog_density = 0.0039 if course.night else (0.00165 if course.city else 0.0026)
	env.fog_light_color = Color("#303e51") if course.night else Color("#e0dfd8")
	env.fog_sky_affect = 0.21
	var world_environment := WorldEnvironment.new()
	world_environment.environment = env
	add_child(world_environment)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-33.0, -43.0, 0.0)
	sun.light_color = Color("#aed1ea") if course.night else Color("#fff2df")
	sun.light_energy = 0.19 if course.night else 1.24
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)


func _make_terrain() -> void:
	var paint := ShaderMaterial.new()
	ground_material = paint
	paint.shader = ASPHALT if course.night else SAND
	if course.city:
		paint.shader = preload("res://shaders/miami.gdshader")
		paint.set_shader_parameter("grass",preload("res://assets/grass_path_2.jpg"))
		paint.set_shader_parameter("mud",preload("res://assets/brown_mud_02.jpg"))
		paint.set_shader_parameter("gravel",preload("res://assets/gravel_road.jpg"))
		paint.set_shader_parameter("sand",preload("res://assets/coast_sand_02_diff.jpg"))
		paint.set_shader_parameter("asphalt",preload("res://assets/asphalt_02_diff.jpg"))
		paint.set_shader_parameter("normal_map",preload("res://assets/asphalt_02_nor_gl.jpg"))
		for row in 10:
			for col in 12:
				_terrain_tile(Vector2(-288+col*48,-120+row*48),48.0,48 if row>=5 else 24,paint)
		return
	if course.night:
		paint.set_shader_parameter("diffuse_map", preload("res://assets/asphalt_02_diff.jpg"))
		paint.set_shader_parameter("normal_map", preload("res://assets/asphalt_02_nor_gl.jpg"))
	else:
		paint.set_shader_parameter("diffuse_map", preload("res://assets/coast_sand_02_diff.jpg"))
		paint.set_shader_parameter("normal_map", preload("res://assets/coast_sand_02_nor_gl.jpg"))
		paint.set_shader_parameter("dunes", preload("res://assets/aerial_sand_diff.jpg"))
	var x_tiles: int = 6 if course.night else 10
	var z_tiles: int = 5 if course.night else 7
	var tile_size: float = 21.0 if course.night else 40.0
	var start := Vector2(-63, -49) if course.night else Vector2(-200, -124)
	var cells: int = 14 if course.night else 20
	for z_index in z_tiles:
		for x_index in x_tiles:
			_terrain_tile(start + Vector2(x_index, z_index) * tile_size, tile_size, cells, paint)


func _terrain_tile(origin: Vector2, width: float, cells: int, paint: Material) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var spacing: float = width / cells
	for row in cells + 1:
		for column in cells + 1:
			var x: float = origin.x + column * spacing
			var z: float = origin.y + row * spacing
			var y: float = course.height_at(x, z)
			var dx: float = course.height_at(x + 0.20, z) - course.height_at(x - 0.20, z)
			var dz: float = course.height_at(x, z + 0.20) - course.height_at(x, z - 0.20)
			points.append(Vector3(x, y, z))
			normals.append(Vector3(-dx, 0.40, -dz).normalized())
			if row < cells and column < cells:
				var a: int = row * (cells + 1) + column
				var b: int = a + 1
				var c: int = a + cells + 1
				indices.append_array(PackedInt32Array([a, b, c, b, c + 1, c]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var visible_tile: MeshInstance3D = RallyArt.mesh(self, Vector3.ZERO, geometry, paint)
	var land := StaticBody3D.new()
	land.collision_layer = 1
	land.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = geometry.create_trimesh_shape()
	land.add_child(shape)
	visible_tile.add_child(land)


func _make_sea() -> void:
	var sea := PlaneMesh.new()
	sea.size = Vector2(1450, 978)
	var water := ShaderMaterial.new()
	water_material = water
	water.shader = WATER
	var surface: MeshInstance3D = RallyArt.mesh(self, Vector3(0, 0.059, -547.6), sea, water)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_coast() -> void:
	_make_sea()
	_sand_lane()
	_rocks()
	_grasses()
	_camp(Vector2(-97, 30), -0.24, Color("#68756b"))
	_camp(Vector2(-51, -2), -0.22, Color("#637d73"))
	_camp(Vector2(68, 87), 0.34, Color("#b86543"))
	_coast_poles()


func _sand_lane() -> void:
	var strips := SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lane in [-1.0, 1.0]:
		var previous := PackedVector3Array()
		for gate_index in range(course.gates.size() - 1):
			var a: Vector2 = course.gates[gate_index]
			var b: Vector2 = course.gates[gate_index + 1]
			var pre: Vector2 = course.gates[maxi(gate_index - 1, 0)]
			var post: Vector2 = course.gates[mini(gate_index + 2, course.gates.size() - 1)]
			var steps: int = ceili(a.distance_to(b) / 1.2)
			for index in steps + 1:
				var t: float = float(index) / steps
				var center: Vector2 = a.cubic_interpolate(b, pre, post, t)
				var tangent: Vector2 = a.cubic_interpolate(b, pre, post, t + 0.002) - center
				var normal := Vector2(tangent.y, -tangent.x).normalized()
				var edge := PackedVector3Array()
				for spread in [-0.29, 0.29]:
					var p: Vector2 = center + normal * (lane * 1.31 + spread)
					edge.append(_ground(p, 0.051))
				if not previous.is_empty():
					for vertex in [previous[0], previous[1], edge[0], previous[1], edge[1], edge[0]]:
						strips.add_vertex(vertex)
				previous = edge
	strips.generate_normals()
	var paint: StandardMaterial3D = RallyArt.material(Color(0.52, 0.36, 0.20, 0.15))
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	RallyArt.mesh(self, Vector3.ZERO, strips.commit(), paint).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _rocks() -> void:
	var scanned := preload("res://assets/boulder/namaqualand_boulder_03.gltf").instantiate()
	var source := scanned.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var origin := source.mesh
	var bounds := origin.get_aabb()
	var scale_factor := 2.0 / bounds.size.x
	scanned.free()
	for rock_index in 145:
		var p := Vector2(_random.randf_range(-164, 164), _random.randf_range(-58, 128))
		if p.y < RallyCourse.shore_z(p.x) + 32.0 or _route_distance(p) < 10.8:
			continue
		if p.distance_to(Vector2(-97, 30)) < 10.0 or p.distance_to(Vector2(-88, 46)) < 6.7:
			continue
		var size: float = _random.randf_range(0.36, 2.7)
		if rock_index % 19 == 0:
			size *= 1.65
		var y: float = size * _random.randf_range(0.66, 1.13)
		var rock: MeshInstance3D = RallyArt.mesh(self, _ground(p, y * 0.29), origin, null)
		rock.rotation_degrees = Vector3(_random.randf_range(-26, 26), _random.randf_range(0, 360), 12)
		rock.scale = Vector3(size, y, size * _random.randf_range(0.65, 1.13)) * scale_factor
		rock.position -= rock.basis * bounds.get_center()
		if size > 1.03:
			var collider := StaticBody3D.new()
			collider.position = _ground(p, y * 0.29)
			collider.rotation = rock.rotation
			collider.collision_layer = 4
			collider.collision_mask = 0
			var shape := CollisionShape3D.new()
			var geometry := SphereShape3D.new()
			geometry.radius = size * 0.78
			shape.shape = geometry
			collider.add_child(shape)
			add_child(collider)


func _grasses() -> void:
	var shrubs := preload("res://assets/wild_rooibos_bush/wild_rooibos_bush.gltf").instantiate()
	var grass := preload("res://assets/grass_bermuda_01/grass_bermuda_01.gltf").instantiate()
	var bush_variants := shrubs.find_children("*", "MeshInstance3D", true, false)
	var grasses := grass.find_children("*", "MeshInstance3D", true, false)
	for variant in 6:
		var is_bush := variant < 3
		var source: MeshInstance3D = bush_variants[variant] if is_bush else grasses[variant-3]
		var plant := source.mesh
		if not is_bush:
			var cutout := ShaderMaterial.new()
			cutout.shader = preload("res://shaders/beach_grass.gdshader")
			cutout.set_shader_parameter("leaf", preload("res://assets/grass_bermuda_01/textures/grass_bermuda_01_diff_1k.jpg"))
			plant = plant.duplicate() as Mesh
			plant.surface_set_material(0, cutout)
		var box := plant.get_aabb()
		var patches: Array[Transform3D] = []
		for _i in (78 if is_bush else 290):
			var x := _random.randf_range(-162, 162)
			var p := Vector2(x, _random.randf_range(-58, 125))
			if _random.randf() < 0.31:
				p.y = RallyCourse.shore_z(x) + _random.randf_range(20, 38) + 3.5 * sin(x * 0.12)
			if _route_distance(p) < 5.0 or p.y < RallyCourse.shore_z(x) + 18.0:
				continue
			var width := _random.randf_range(0.53, 1.49) if is_bush else _random.randf_range(0.35, 0.87)
			var size := width / maxf(box.size.x, box.size.z)
			var spin := Basis(Vector3.UP, _random.randf_range(-PI, PI)).scaled(Vector3.ONE * size)
			if p.distance_to(Vector2(-86.67, 46.67)) < 6.0:
				continue
			var pivot := box.get_center()
			pivot.y = box.position.y
			patches.append(Transform3D(spin, _ground(p, -0.047) - spin * pivot))
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = plant
		multimesh.instance_count = patches.size()
		for i in patches.size():
			multimesh.set_instance_transform(i, patches[i])
		var clumps := MultiMeshInstance3D.new()
		clumps.multimesh = multimesh
		if not is_bush:
			clumps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(clumps)
	shrubs.free()
	grass.free()


func _camp(center: Vector2, yaw: float, color: Color) -> void:
	var hut := Node3D.new()
	hut.position = _ground(center)
	hut.rotation.y = yaw
	add_child(hut)
	var siding: StandardMaterial3D = RallyArt.material(color)
	RallyArt.box(hut, Vector3(0, 1.1, 0), Vector3(9.8, 2.55, 4.6), siding)
	RallyArt.solid_box(hut, Vector3(0, 1.15, 0), Vector3(9.6, 2.75, 4.5))
	RallyArt.box(hut, Vector3(0, 2.58, -0.03), Vector3(10.2, 0.17, 5.2), _pale)
	for stripe_index in 17:
		RallyArt.box(hut, Vector3(-4.65 + stripe_index * 0.57, 1.1, 2.31), Vector3(0.025, 2.45, 0.026), _iron)
	RallyArt.box(hut, Vector3(-2.7, 0.97, 2.36), Vector3(1.37, 1.94, 0.08), _iron)
	RallyArt.box(hut, Vector3(1.6, 1.62, 2.36), Vector3(3.19, 0.82, 0.09), _iron)
	RallyArt.box(hut, Vector3(1.6, 1.16, 2.49), Vector3(3.35, 0.067, 0.25), _pale)
	RallyArt.box(hut, Vector3(0, 2.55, 3.50), Vector3(10.2, 0.12, 2.55), _pale).rotation.x = -0.08
	for side in [-1.0, 1.0]:
		RallyArt.cylinder(hut, Vector3(side * 4.85, 1.15, 4.54), 0.07, 2.51, _iron, 8)
		RallyArt.box(hut, Vector3(side * 5.2, 0.23, 3.0), Vector3(0.50, 0.46, 0.63), _pale)
	var tank: MeshInstance3D = RallyArt.cylinder(hut, Vector3(7.5, 0.79, 0.45), 0.88, 3.58, _pale, 14)
	tank.rotation.z = PI / 2.0
	RallyArt.solid_box(hut, tank.position, Vector3(3.6, 1.61, 1.60))
	RallyArt.box(hut, Vector3(0, 2.93, 2.31), Vector3(7.32, 0.64, 0.08), _iron)
	_sign(hut, Vector3(0, 2.94, 2.36), "СОЛЯНАЯ СТАНЦИЯ", Color("#e1e8dd"), 0.0105)


func _coast_poles() -> void:
	var top := Vector3.ZERO
	for index in 8:
		var x: float = -132.0 + index * 28.5
		var ground: Vector3 = _ground(Vector2(x, 81 + sin(index * 0.52) * 7.5))
		var new_top: Vector3 = ground + Vector3(0.0, 5.7, 0.0)
		RallyArt.cylinder(self, ground + Vector3.UP * 2.82, 0.088, 5.69, _iron, 8)
		RallyArt.box(self, new_top, Vector3(1.44, 0.085, 0.15), _iron)
		if index > 0:
			for offset in [-0.48, 0.48]:
				var side := Vector3(offset, 0, 0)
				var mid: Vector3 = top.lerp(new_top, 0.5) + Vector3.DOWN * 0.71
				RallyArt.beam(self, top + side, mid + side, 0.02, _iron)
				RallyArt.beam(self, mid + side, new_top + side, 0.02, _iron)
		top = new_top


func _make_terminal() -> void:
	var lines: StandardMaterial3D = RallyArt.material(Color("#9fa197"), 0.68)
	var amber: StandardMaterial3D = RallyArt.material(Color("#ba894c"), 0.66)
	var concrete: StandardMaterial3D = RallyArt.material(Color("#667476"))
	for x in [-54.0, 54.0]:
		_set_wall(Vector2(x, 1.0), Vector3(0.45, 1.17, 73.5), concrete)
	for z in [-38.0, 40.0]:
		_set_wall(Vector2(0, z), Vector3(108, 1.11, 0.48), concrete)

	for row in [-10.0, 11.0]:
		for index in 10:
			var p := Vector2(-24.4 + index * 5.31, row)
			RallyArt.box(self, _ground(p + Vector2(-2.30, 0), 0.024), Vector3(0.094, 0.024, 5.85), lines)
			if (index + (1 if row > 0 else 0)) % 4 != 0:
				_parked_car(p + Vector2(0, _random.randf_range(-0.47, 0.47)), PI if row > 0 else 0.0, index)
		RallyArt.box(self, _ground(Vector2(-0.8, row - 3.03), 0.03), Vector3(53, 0.027, 0.112), lines)
		RallyArt.box(self, _ground(Vector2(-0.8, row + 3.03), 0.03), Vector3(53, 0.027, 0.112), lines)
	for index in 15:
		RallyArt.box(self, _ground(Vector2(-39 + index * 5.57, -20.6), 0.025), Vector3(2.6, 0.026, 0.096), amber)
	for x in [-32.0, -13.0, 13.0, 32.0]:
		_lamp(Vector2(x, -19.2), false)
		_lamp(Vector2(x, 18.5), absf(x) > 20.0)
	_lamp(Vector2(-3, 0.2), true)
	_lamp(Vector2(-53, 27.1), true)
	_lamp(Vector2(52.6, -29.8), false)
	_terminal_building()
	for index in 6:
		var p := Vector2(-37.0 + index * 15.0, 37.0)
		_container(p, _iron if index % 2 == 0 else RallyArt.material(Color("#815043")))
	_container(Vector2(8, 2), RallyArt.material(Color("#1b5058")))
	_container(Vector2(21.3, 2), RallyArt.material(Color("#4b5357")))


func _set_wall(center: Vector2, size: Vector3, paint: Material) -> void:
	var p: Vector3 = _ground(center, size.y * 0.49)
	RallyArt.box(self, p, size, paint)
	RallyArt.solid_box(self, p, size).set_meta("impact_surface","rail")
	RallyArt.box(self, p + Vector3.UP * (size.y * 0.48), Vector3(size.x, 0.072, size.z), _pale)


func _terminal_building() -> void:
	var wall: StandardMaterial3D = RallyArt.material(Color("#49585f"), 0.84)
	var panes: StandardMaterial3D = RallyArt.luminous(Color("#e1a557"), 1.0)
	var front := Vector2(0, -43)
	var raised: Vector3 = _ground(front, 2.35)
	RallyArt.box(self, raised, Vector3(43, 4.65, 8.15), wall)
	RallyArt.solid_box(self, raised, Vector3(43, 4.65, 8.15))
	RallyArt.box(self, raised + Vector3(0, 2.39, 0), Vector3(44, 0.32, 9.02), _iron)
	RallyArt.box(self, raised + Vector3(0, 0.43, 4.17), Vector3(44, 0.16, 0.38), _pale)
	for index in 7:
		var x: float = -17.5 + index * 5.8
		RallyArt.box(self, Vector3(x, 1.57, -38.89), Vector3(4.26, 1.03, 0.055), panes)
		RallyArt.box(self, Vector3(x, 1.57, -38.84), Vector3(0.059, 1.03, 0.038), _iron)
	_sign(self, Vector3(-0.3, 3.55, -38.84), "НОЧНОЙ ТЕРМИНАЛ", Color("#b7e5d7"), 0.039)


func _lamp(point: Vector2, warm: bool) -> void:
	var p: Vector3 = _ground(point)
	var arm := Vector3(0.1, 0, 1.12 if point.y < 0 else -1.12)
	var color: Color = Color("#ffc582") if warm else Color("#bbddf5")
	RallyArt.cylinder(self, p + Vector3.UP * 3.62, 0.098, 7.23, _iron, 10)
	RallyArt.cylinder(self, p + Vector3.UP * 0.22, 0.31, 0.46, _pale, 8)
	RallyArt.solid_box(self, p + Vector3.UP * 1.57, Vector3(0.27, 3.14, 0.26))
	RallyArt.beam(self, p + Vector3.UP * 7.19, p + Vector3.UP * 7.19 + arm, 0.095, _iron)
	RallyArt.box(self, p + Vector3.UP * 7.142 + arm, Vector3(0.41, 0.092, 0.59), RallyArt.luminous(color, 2.0))
	var globe := SpotLight3D.new()
	globe.position = p + Vector3.UP * 7.01 + arm
	globe.rotation.x = -PI / 2.0
	globe.light_color = color
	globe.light_energy = 16.0
	globe.spot_range = 17.4
	globe.spot_angle = 59.0
	globe.spot_angle_attenuation = 0.64
	globe.spot_attenuation = 0.83
	add_child(globe)


func _container(point: Vector2, paint: Material) -> void:
	var p: Vector3 = _ground(point, 1.17)
	RallyArt.box(self, p, Vector3(9.2, 2.35, 2.42), paint)
	RallyArt.solid_box(self, p, Vector3(9.2, 2.35, 2.45))
	for side in [-1.0, 1.0]:
		for index in 19:
			RallyArt.box(self, p + Vector3(-4.42 + index * 0.49, 0, side * 1.21),
				Vector3(0.082, 2.29, 0.09), paint)
		RallyArt.box(self, p + Vector3(0, 1.13, side * 1.22), Vector3(9.25, 0.109, 0.112), _iron)


func _parked_car(point: Vector2, yaw: float, index: int) -> void:
	var car := Node3D.new()
	car.position = _ground(point)
	car.rotation.y = yaw
	add_child(car)
	var hues: Array[Color] = [Color("#486264"), Color("#aeaba0"), Color("#955f43"), Color("#253a48")]
	var paint: StandardMaterial3D = RallyArt.material(hues[index % 4], 0.31, 0.35)
	var windows: StandardMaterial3D = RallyArt.material(Color("#1a2934"), 0.18, 0.44)
	RallyArt.box(car, Vector3(0, 0.46, 0), Vector3(1.83, 0.56, 4.02), paint)
	RallyArt.box(car, Vector3(0, 0.92, 0.20), Vector3(1.62, 0.45, 2.18), windows)
	RallyArt.box(car, Vector3(0, 1.166, 0.22), Vector3(1.54, 0.093, 1.94), paint)
	RallyArt.solid_box(car, Vector3(0, 0.60, 0), Vector3(1.85, 1.07, 4.11))
	for side in [-1.0, 1.0]:
		for z in [-1.26, 1.35]:
			RallyArt.cylinder(car, Vector3(side * 0.85, 0.30, z), 0.32, 0.21, _iron).rotation.z = PI / 2.0
		RallyArt.box(car, Vector3(side * 0.61, 0.55, -2.02), Vector3(0.29, 0.13, 0.043), _pale)


func _make_gates() -> void:
	for gate_index in course.gates.size():
		var p: Vector2 = course.gates[gate_index]
		var gate := Node3D.new()
		var pose: Transform3D = course.gate_transform(gate_index)
		pose.origin = _ground(p)
		gate.transform = pose
		add_child(gate)
		var paint: StandardMaterial3D = RallyArt.luminous(Color("#62dfb9"), 1.55)
		_gate_faces.append(paint)
		var width: float = course.gate_width
		for side in [-1.0, 1.0]:
			var x: float = side * width * 0.5
			var foot: Vector3 = gate.to_global(Vector3(x, 0, 0))
			var base: float = course.height_at(foot.x, foot.z) - gate.position.y
			RallyArt.box(gate, Vector3(x, base + 0.08, 0), Vector3(0.76, 0.23, 0.60), _iron)
			RallyArt.box(gate, Vector3(x, base + 1.32, 0), Vector3(0.112, 2.65, 0.12), _iron)
			RallyArt.box(gate, Vector3(x, base + 2.54, 0), Vector3(0.36, 1.05, 0.18), paint)
			RallyArt.box(gate, Vector3(x - side * 0.18, base + 2.99, 0), Vector3(0.73, 0.14, 0.18), paint)
		var caption: String = "%02d" % gate_index
		if gate_index == 0:
			caption = "СТАРТ"
		elif gate_index == course.gates.size() - 1:
			caption = "ФИНИШ"
		var badge: Label3D = _sign(gate, Vector3(0, 3.4, 0), caption, Color("#a6ffe4"), 0.0092)
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.outline_size = 9
		_gate_numbers.append(badge)
	set_target(0)


func _sign(parent: Node3D, where: Vector3, message: String, tint: Color, size: float) -> Label3D:
	var sign := Label3D.new()
	sign.text = message
	sign.modulate = tint
	sign.font_size = 62
	sign.outline_size = 0
	sign.pixel_size = size
	sign.position = where
	parent.add_child(sign)
	return sign


func _ground(point: Vector2, offset: float = 0.0) -> Vector3:
	return Vector3(point.x, course.height_at(point.x, point.y) + offset, point.y)


func _route_distance(point: Vector2) -> float:
	var nearest: float = INF
	for index in range(course.gates.size() - 1):
		var edge: Vector2 = Geometry2D.get_closest_point_to_segment(
			point, course.gates[index], course.gates[index + 1]
		)
		nearest = minf(nearest, point.distance_squared_to(edge))
	return sqrt(nearest)


func set_labels(enabled: bool) -> void:
	for i in _gate_numbers.size():
		_gate_numbers[i].visible = enabled and i == _active_gate
