class_name ProvingFx
extends Node3D
## CPU particle pools tied to physical contacts: mud clods (ballistic, stick
## where they land), water droplets, spray sheets, ring waves on the water,
## leaves, chips, glass glints, paper and crop chaff. Also owns the body grime
## overlay. Every emitter reads the same wheel state the physics used this tick
## (contact point, normal, slip, spin, sink, water depth).

const GRIME := preload("res://shaders/proving_grime.gdshader")
const CAP_CHUNK := 700
const CAP_DROP := 900
static var main: ProvingFx

class P:
	var pos: Vector3
	var vel: Vector3
	var life := 0.0
	var age := 0.0
	var size := 0.1
	var col := Color.WHITE
	var drag := 0.0
	var stick := false
	var resting := false
	var spin := Vector3.ZERO
	var flutter := false

var car: RallyVehicle
var course: RallyCourse
var ground  # ProvingGround (water rings); null in Mestia
var grime := 0.0
var grime_wet := 0.0
var emitted := 0
var _chunks: Array[P] = []
var _drops: Array[P] = []
var _chunk_mm: MultiMesh
var _drop_mm: MultiMesh
## Scale of drawn droplets (a level can restyle them: set_drop_style).
var drop_scale := 1.0
## How strongly a droplet stretches along its speed (set_drop_style).
var drop_stretch := 0.06
var _ci := 0
var _di := 0
var _credit := PackedFloat32Array([0, 0, 0, 0])
var _ring_t := 0.0
var _grime_mats: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _dirty := true
var _washed := -10.0


func _ready() -> void:
	main = self
	for i in CAP_CHUNK:
		_chunks.append(P.new())
	for i in CAP_DROP:
		_drops.append(P.new())
	var cm := BoxMesh.new()
	cm.size = Vector3.ONE
	_chunk_mm = _multimesh(cm, _chunk_material(), CAP_CHUNK)
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	dm.radial_segments = 6
	dm.rings = 3
	_drop_mm = _multimesh(dm, _drop_material(), CAP_DROP)


## Restyle droplets for a level's look (MestiaWild: two-tone painted drops).
func set_drop_style(mat: Material, scale: float, stretch := 0.06) -> void:
	drop_scale = scale
	drop_stretch = stretch
	for n in get_children():
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh == _drop_mm:
			(n as MultiMeshInstance3D).material_override = mat


## Public emitter for level effects (spray fans, foam).
func drop(at: Vector3, v: Vector3, size: float, col: Color, life: float) -> void:
	_drop(at, v, size, col, life)


func _chunk_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled;\nvoid fragment(){ ALBEDO = COLOR.rgb; ROUGHNESS = 0.55; SPECULAR = 0.35; }"
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _drop_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode blend_mix, unshaded, depth_draw_never, cull_disabled;\nvoid fragment(){ ALBEDO = COLOR.rgb; ALPHA = COLOR.a; }"
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _multimesh(mesh: Mesh, mat: Material, cap: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))
	add_child(mi)
	return mm


func attach_grime(art: Node3D) -> void:
	_grime_mats.clear()
	for node in art.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_aabb().size.length() < 0.25:
			continue
		var m := ShaderMaterial.new()
		m.shader = GRIME
		m.set_shader_parameter("height", car.tune.body_size.y + 0.6)
		mi.material_overlay = m
		_grime_mats.append(m)


static func leaves(_n: Node, at: Vector3, count: int) -> void:
	if main: main._burst(at, count, Color("#6fa23c"), 0.07, 2.2, true)


static func glints(_n: Node, at: Vector3, count: int) -> void:
	if main: main._burst(at, count, Color(0.85, 0.95, 1.0), 0.05, 3.5, false, true)


static func paper(_n: Node, at: Vector3, count: int) -> void:
	if main: main._burst(at, count, Color("#f2efe6"), 0.12, 2.5, true)


static func chips(_n: Node, at: Vector3, col: Color, count: int) -> void:
	if main: main._burst(at, count, col, 0.06, 3.2, false)


func _burst(at: Vector3, count: int, col: Color, size: float, speed: float, flutter: bool, drop := false) -> void:
	for i in count:
		var v := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.4, 1.4), _rng.randf_range(-1, 1)) * speed
		if drop:
			_drop(at, v, size, col, 1.0)
		else:
			_chunk(at + Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3)), v, size * _rng.randf_range(0.6, 1.4), col.darkened(_rng.randf() * 0.25), 2.5 if flutter else 1.6, flutter)


func _chunk(at: Vector3, v: Vector3, size: float, col: Color, life: float, flutter := false, stick := false) -> void:
	var p := _chunks[_ci]
	_ci = (_ci + 1) % CAP_CHUNK
	p.pos = at
	p.vel = v
	p.life = life
	p.age = 0.0
	p.size = size
	p.col = col
	p.drag = 2.6 if flutter else 0.25
	p.flutter = flutter
	p.stick = stick
	p.resting = false
	p.spin = Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9))
	emitted += 1
	_dirty = true


func _drop(at: Vector3, v: Vector3, size: float, col: Color, life: float) -> void:
	var p := _drops[_di]
	_di = (_di + 1) % CAP_DROP
	p.pos = at
	p.vel = v
	p.life = life
	p.age = 0.0
	p.size = size
	p.col = col
	p.drag = 0.4
	p.resting = false
	emitted += 1
	_dirty = true


func _physics_process(dt: float) -> void:
	if car == null:
		return
	var off := car.offroad
	var speed := car.speed
	var basis := car.global_basis
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		if not w.grounded:
			continue
		var tread := -basis.z
		var slip_speed := absf(w.roll * car.tune.wheel_radius - car.forward_speed)
		var water := off.wheel_water[i]
		var mud := off.wheel_mud[i] > 0.0
		var side := signf(car.mounts[i].x)
		# Mud: clods flung backwards off the tread, more with wheel spin.
		if mud:
			var rate := (slip_speed * 9.0 + speed * 2.2) * (0.4 + w.spin)
			_credit[i] += rate * dt
			while _credit[i] >= 1.0:
				_credit[i] -= 1.0
				var back := -tread * signf(car.forward_speed + w.spin * signf(car.accelerating + 0.01) + 0.01)
				var up := _rng.randf_range(1.5, 4.0 + slip_speed * 0.4)
				var v := back * _rng.randf_range(1.5, 3.0 + slip_speed * 0.8) + Vector3.UP * up \
					+ basis.x * side * _rng.randf_range(0.0, 1.8) + car.linear_velocity * 0.4
				var col := Color("#4a3423").lerp(Color("#6b4e33"), _rng.randf())
				_chunk(w.point + Vector3.UP * 0.1 - tread * car.tune.wheel_radius * 0.6, v, _rng.randf_range(0.04, 0.12), col, 3.5, false, true)
			grime = minf(1.0, grime + dt * (0.006 * speed + 0.05 * w.spin) * 0.25)
			grime_wet = minf(1.0, grime_wet + dt * 0.8)
			_washed = -10.0
		# Water: droplets and side sheets, scaled by depth and speed.
		elif water > 0.03:
			var energy := speed * minf(water, 0.8) + slip_speed * 0.3
			_credit[i] += energy * 14.0 * dt
			while _credit[i] >= 1.0:
				_credit[i] -= 1.0
				var v := Vector3.UP * _rng.randf_range(1.0, 2.0 + speed * 0.28) + basis.x * side * _rng.randf_range(0.5, 1.5 + speed * 0.2) \
					- tread * _rng.randf_range(0.0, 1.5) + car.linear_velocity * 0.55
				var col := Color(0.82, 0.92, 0.95, 0.75)
				_drop(w.point + Vector3.UP * water + basis.x * side * 0.2, v, _rng.randf_range(0.04, 0.09), col, 1.4)
		else:
			_credit[i] = 0.0
		# Crops: chaff kicked up by the tyres.
		if off.wheel_crop[i] > 0.3 and speed > 2.0 and _rng.randf() < dt * speed * 2.0:
			_chunk(w.point + Vector3.UP * 0.4, Vector3(_rng.randf_range(-1, 1), _rng.randf_range(1, 2.5), _rng.randf_range(-1, 1)) + car.linear_velocity * 0.3,
				0.05, Color("#d8bf6a"), 2.0, true)
	# Bow wave and wake rings.
	_ring_t -= dt
	if off.submerged > 0.02 or (off.wheel_water[0] + off.wheel_water[1]) > 0.08:
		grime = maxf(0.0, grime - dt * (0.03 + off.submerged * 0.35 + speed * 0.01))
		grime_wet = 1.0
		if _ring_t <= 0.0 and speed > 0.6:
			_ring_t = clampf(0.6 / maxf(speed, 1.0), 0.07, 0.25)
			var nose := car.global_position - basis.z * car.tune.body_size.z * 0.45
			if ground: ground.ring(nose, clampf(speed * 0.18, 0.2, 1.6))
	else:
		grime_wet = maxf(0.0, grime_wet - dt * 0.05)
	if off.splash_event > 2.0:
		_splash(car.global_position, off.splash_event)
		off.splash_event = 0.0


## Big entry splash: a crown of droplets and a ring.
func _splash(at: Vector3, speed: float) -> void:
	var n := int(clampf(speed * 14.0, 30.0, 260.0))
	var level := course.water_level(at.x, at.z)
	var base := Vector3(at.x, level, at.z)
	for i in n:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.6, 1.6)
		var v := Vector3(cos(a) * r * speed * 0.25, _rng.randf_range(2.0, 3.0 + speed * 0.45), sin(a) * r * speed * 0.25) + car.linear_velocity * 0.3
		_drop(base + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.5, 1.6), v, _rng.randf_range(0.05, 0.14), Color(0.88, 0.95, 0.97, 0.8), 2.0)
	if ground: ground.ring(base, clampf(speed * 0.25, 0.6, 2.0))
	ProvingAudioBus.play_hit("SPLASH", base, speed)


func _simulate(dt: float) -> void:
	var g := Vector3(0, -9.81, 0)
	var any := false
	for p in _chunks:
		if p.life <= 0.0:
			continue
		any = true
		p.age += dt
		p.life -= dt
		if p.resting:
			continue
		if p.flutter:
			p.vel += (g * 0.25 - p.vel * p.drag + Vector3(sin(p.age * 7.0), 0, cos(p.age * 5.0)) * 1.2) * dt
		else:
			p.vel += (g - p.vel * p.drag) * dt
		p.pos += p.vel * dt
		var floor_y := course.height_at(p.pos.x, p.pos.z) + (course.ruts.sample(p.pos.x, p.pos.z) if course.ruts else 0.0)
		var level := course.water_level(p.pos.x, p.pos.z)
		if level > floor_y and p.pos.y < level:
			p.life = minf(p.life, 0.1)
		elif p.pos.y < floor_y + p.size * 0.3:
			p.pos.y = floor_y + p.size * 0.3
			if p.stick or p.flutter:
				p.resting = true
				p.life = minf(p.life, 2.5 if p.stick else 1.5)
			else:
				p.vel = Vector3(p.vel.x * 0.4, -p.vel.y * 0.25, p.vel.z * 0.4)
	for p in _drops:
		if p.life <= 0.0:
			continue
		any = true
		p.age += dt
		p.life -= dt
		p.vel += (g - p.vel * p.drag) * dt
		p.pos += p.vel * dt
		var level := course.water_level(p.pos.x, p.pos.z)
		var floor_y := course.height_at(p.pos.x, p.pos.z)
		if (level != -INF and p.pos.y < level and p.vel.y < 0.0) or p.pos.y < floor_y:
			if level != -INF and p.size > 0.1 and _rng.randf() < 0.05:
				if ground: ground.ring(p.pos, 0.15)
			p.life = 0.0
	if any or _dirty:
		_upload()
		_dirty = any


func _upload() -> void:
	var n := 0
	for p in _chunks:
		if p.life <= 0.0:
			continue
		var fade := clampf(p.life / 0.5, 0.0, 1.0)
		var s := p.size * fade
		var b := Basis.from_euler(p.spin * p.age if not p.resting else p.spin * 0.3).scaled(Vector3(s, s * (0.2 if p.flutter else 0.75), s))
		_chunk_mm.set_instance_transform(n, Transform3D(b, p.pos))
		_chunk_mm.set_instance_color(n, p.col)
		n += 1
	_chunk_mm.visible_instance_count = n
	n = 0
	for p in _drops:
		if p.life <= 0.0:
			continue
		var stretch := clampf(p.vel.length() * drop_stretch, 1.0, 3.0)
		var dir := p.vel.normalized() if p.vel.length() > 0.1 else Vector3.UP
		var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.FORWARD).normalized()
		var sz := p.size * drop_scale
		var b := Basis(side * sz, dir * sz * stretch, side.cross(dir) * sz)
		_drop_mm.set_instance_transform(n, Transform3D(b, p.pos))
		var c := p.col
		c.a *= clampf(p.life / 0.4, 0.0, 1.0)
		_drop_mm.set_instance_color(n, c)
		n += 1
	_drop_mm.visible_instance_count = n


func _process(dt: float) -> void:
	if car == null:
		return
	_simulate(minf(dt, 0.05))
	var to_car := car.global_transform.affine_inverse()
	var level := course.water_level(car.global_position.x, car.global_position.z)
	if level != -INF:
		var line: float = (to_car * Vector3(car.global_position.x, level, car.global_position.z)).y
		if line > -car.tune.body_size.y:
			_washed = maxf(_washed, line)
	var wash := _washed
	for m in _grime_mats:
		m.set_shader_parameter("to_car", Projection(to_car))
		m.set_shader_parameter("amount", grime)
		m.set_shader_parameter("wet", grime_wet)
		m.set_shader_parameter("wash_line", wash)
