class_name ProvingGround
extends Node3D
## Builds the proving ground: light, terrain (heightfield collision, chunked
## mesh, finer displaced mud patch), lake and river, then hands over to
## ProvingProps for hills, ramps, rocks, trees, crops and breakables.

const GROUND := preload("res://shaders/proving_ground.gdshader")
const WATER := preload("res://shaders/proving_water.gdshader")
const N := 301  # samples per side, 1 m spacing over 300 m

var course: ProvingCourse
var mobile := false
var environment: Environment
var sun: DirectionalLight3D
var ground_mat: ShaderMaterial
var mud_mat: ShaderMaterial
var lake_mat: ShaderMaterial
var river_mat: ShaderMaterial
var heights_img: Image
var props: ProvingProps
var water_rings: Array[Vector4] = []
var _ring_cursor := 0
var _clock := 0.0


func _ready() -> void:
	for i in 24:
		water_rings.append(Vector4.ZERO)
	_light()
	_terrain()
	_water()
	props = ProvingProps.new()
	props.course = course
	props.ground = self
	props.mobile = mobile
	add_child(props)


func _process(dt: float) -> void:
	_clock += dt
	course.time = _clock
	course.ruts.flush(dt)
	course.crush.flush(dt)
	for m in [lake_mat, river_mat]:
		m.set_shader_parameter("time_s", _clock)
		m.set_shader_parameter("rings", water_rings)


## Start a ring wave on the water at p (xz), strength 0…2.
func ring(p: Vector3, strength: float) -> void:
	water_rings[_ring_cursor] = Vector4(p.x, strength, p.z, _clock)
	_ring_cursor = (_ring_cursor + 1) % water_rings.size()


func _light() -> void:
	var env := Environment.new()
	environment = env
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("#4d8fd6")
	mat.sky_horizon_color = Color("#bcd8ee")
	mat.ground_horizon_color = Color("#a9c0c9")
	mat.ground_bottom_color = Color("#4a5a43")
	mat.sun_angle_max = 18.0
	mat.sky_curve = 0.12
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	env.fog_enabled = true
	env.fog_light_color = Color("#c9dbe8")
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.25
	if not mobile:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38.0 if mobile else 110.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)


func _terrain() -> void:
	# Heights and splat weights, 1 sample per metre.
	var hdata := PackedFloat32Array()
	hdata.resize(N * N)
	heights_img = Image.create_empty(N, N, false, Image.FORMAT_RF)
	var splat := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for iz in N:
		var z := -150.0 + iz
		for ix in N:
			var x := -150.0 + ix
			var h := ProvingCourse.base_height(x, z)
			hdata[iz * N + ix] = h
			heights_img.set_pixel(ix, iz, Color(h, 0, 0))
			splat.set_pixel(ix, iz, _splat(x, z, h))
	var tex := ImageTexture.create_from_image(splat)
	var htex := ImageTexture.create_from_image(heights_img)
	# Collision.
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("impact_surface", "ground")
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = hdata
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	# Materials.
	ground_mat = _ground_material(tex)
	mud_mat = _ground_material(tex)
	mud_mat.set_shader_parameter("mud_mesh", true)
	var ruts := course.ruts
	mud_mat.set_shader_parameter("ruts", ruts.texture)
	mud_mat.set_shader_parameter("rut_rect", Vector4(ruts.rect.position.x, ruts.rect.position.y, ruts.rect.size.x + ruts.cell, ruts.rect.size.y + ruts.cell))
	mud_mat.set_shader_parameter("rut_cell", ruts.cell)
	# Chunked mesh (30 m; 50 m on phones = fewer draw calls); the mud rectangle
	# is left open for the fine patch.
	var hole := ruts.rect
	var chunk := 50 if mobile else 30
	var count := 300 / chunk
	for cz in count:
		for cx in count:
			var mesh := _grid(Vector2(-150 + cx * chunk, -150 + cz * chunk), chunk, 1.0, hole)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = ground_mat
			add_child(mi)
	var step := 0.5 if mobile else 0.25
	var patch := _grid(hole.position, hole.size.x, step, Rect2(), hole.size.y)
	var mud := MeshInstance3D.new()
	mud.name = "MudPatch"
	mud.mesh = patch
	mud.material_override = mud_mat
	mud.extra_cull_margin = 1.0
	add_child(mud)
	_water_textures = htex


var _water_textures: Texture2D


func _ground_material(splat: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND
	m.set_shader_parameter("splat", splat)
	m.set_shader_parameter("grass_tex", preload("res://assets/grass_path_2.jpg"))
	m.set_shader_parameter("dirt_tex", preload("res://assets/gravel_road.jpg"))
	m.set_shader_parameter("mud_tex", preload("res://assets/brown_mud_02.jpg"))
	m.set_shader_parameter("sand_tex", preload("res://assets/coast_sand_02_diff.jpg"))
	m.set_shader_parameter("asphalt_tex", preload("res://assets/asphalt_02_diff.jpg"))
	return m


func _splat(x: float, z: float, h: float) -> Color:
	var p := Vector2(x, z)
	var mud := clampf(course.mud_depth(x, z) * 8.0, 0.0, 1.0)
	var wet := 0.0
	var level := course.water_level(x, z)
	if level != -INF:
		wet = 1.0 - smoothstep(level + 0.2, level + 1.1, h)
	var asphalt := 1.0 - smoothstep(22.0, 24.0, maxf(absf(x), absf(z)))
	asphalt = maxf(asphalt, 1.0 - smoothstep(0.0, 2.0, ProvingCourse._rect_distance(p, course.ALLEY)))
	var dirt := 1.0 - smoothstep(0.0, 3.0, ProvingCourse._rect_distance(p, course.ROCKS))
	dirt = maxf(dirt, 1.0 - smoothstep(0.0, 3.0, ProvingCourse._rect_distance(p, course.JUMPS)))
	if x < -120.0 and z > 16.0 and z < 114.0:
		dirt = 1.0
	# Gravel tracks linking the zones.
	for track in _tracks():
		var d := Geometry2D.get_closest_point_to_segment(p, track[0], track[1]).distance_to(p)
		dirt = maxf(dirt, 1.0 - smoothstep(2.6, 3.6, d))
	if level != -INF and h < level + 0.05:
		dirt = maxf(dirt, 0.7)
	var total := mud + dirt + asphalt + wet
	if total > 1.0:
		mud /= total
		dirt /= total
		asphalt /= total
		wet /= total
	return Color(mud, dirt, asphalt, wet)


static func _tracks() -> Array:
	return [
		[Vector2(0, -24), Vector2(0, -95)], [Vector2(-24, -20), Vector2(-46, -26)],
		[Vector2(24, 8), Vector2(44, 12)], [Vector2(0, 24), Vector2(0, 44)],
		[Vector2(-20, 20), Vector2(-80, 26)], [Vector2(20, 20), Vector2(36, 46)],
		[Vector2(24, -16), Vector2(56, -60)],
	]


## Grid mesh of the base heights. `hole` skips quads inside it.
func _grid(origin: Vector2, width: float, step: float, hole: Rect2, depth := -1.0) -> ArrayMesh:
	if depth < 0.0:
		depth = width
	var nx := int(round(width / step))
	var nz := int(round(depth / step))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize((nx + 1) * (nz + 1))
	normals.resize(verts.size())
	for iz in nz + 1:
		for ix in nx + 1:
			var x := origin.x + ix * step
			var z := origin.y + iz * step
			var h := ProvingCourse.base_height(x, z)
			verts[iz * (nx + 1) + ix] = Vector3(x, h, z)
			var e := 0.5
			var n := Vector3(ProvingCourse.base_height(x - e, z) - ProvingCourse.base_height(x + e, z), 2.0 * e,
				ProvingCourse.base_height(x, z - e) - ProvingCourse.base_height(x, z + e)).normalized()
			normals[iz * (nx + 1) + ix] = n
	var has_hole := hole.size != Vector2.ZERO
	for iz in nz:
		for ix in nx:
			if has_hole:
				var cx := origin.x + (ix + 0.5) * step
				var cz := origin.y + (iz + 0.5) * step
				if hole.has_point(Vector2(cx, cz)):
					continue
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	if idx.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _water() -> void:
	lake_mat = _water_material(course.LAKE_LEVEL, Vector2.ZERO, 0.15)
	river_mat = _water_material(course.RIVER_LEVEL, Vector2(1.6, 0.0), 0.42)
	var spacing := 1.0 if mobile else 0.6
	var r := course.LAKE_R * 1.3
	var lake := _plane(Rect2(course.LAKE_C.x - r, course.LAKE_C.y - r, r * 2.0, r * 2.0), spacing, course.LAKE_LEVEL,
		func(x: float, z: float) -> bool: return ProvingCourse.base_height(x, z) < course.LAKE_LEVEL + 0.3 and Vector2(x, z).distance_to(course.LAKE_C) < r)
	lake.material_override = lake_mat
	lake.name = "Lake"
	add_child(lake)
	var river := _plane(Rect2(-150, course.RIVER_Z - 24, 300, 48), spacing, course.RIVER_LEVEL,
		func(x: float, z: float) -> bool: return ProvingCourse.base_height(x, z) < course.RIVER_LEVEL + 0.3 and absf(z - ProvingCourse._river_mid(x)) < 18.0 and Vector2(x, z).distance_to(course.LAKE_C) > course.LAKE_R * 1.3)
	river.material_override = river_mat
	river.name = "River"
	add_child(river)


func _water_material(level: float, flow: Vector2, murk: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER
	m.set_shader_parameter("heights", _water_textures)
	m.set_shader_parameter("level", level)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("murk", murk)
	m.set_shader_parameter("rings", water_rings)
	return m


func _plane(area: Rect2, step: float, level: float, keep: Callable) -> MeshInstance3D:
	var nx := int(area.size.x / step)
	var nz := int(area.size.y / step)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize((nx + 1) * (nz + 1))
	for iz in nz + 1:
		for ix in nx + 1:
			verts[iz * (nx + 1) + ix] = Vector3(area.position.x + ix * step, level, area.position.y + iz * step)
	for iz in nz:
		for ix in nx:
			var x := area.position.x + (ix + 0.5) * step
			var z := area.position.y + (iz + 0.5) * step
			if not keep.call(x, z):
				continue
			var a := iz * (nx + 1) + ix
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
