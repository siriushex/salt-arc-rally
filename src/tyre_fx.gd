class_name RallyTyreFx
extends Node3D

const MARK_CAPACITY: int = 4800
const PUFF_CAPACITY: int = 1050
const MARK: Shader = preload("res://shaders/track.gdshader")
const DUST: Shader = preload("res://shaders/dust.gdshader")

class Puff:
	var position: Vector3
	var velocity: Vector3
	var color: Color
	var duration: float
	var time: float
	var size: float
	var spread: float

var vehicle: RallyVehicle
var marks_written: int = 0
var puffs_emitted: int = 0

var dust_rate := 2.2
var dust_size := 1.28
var dust_life := 1.39
var dust_opacity := 0.66
var dust_height := 1.15
var drift_wind := 0.69
var dust_color := Color(0.94,0.754,0.51)
var spray := 1.0
var mark_width := 1.0
var mark_intensity := 1.0
var dust_shader: ShaderMaterial
var track_shader: ShaderMaterial
var _marks: MultiMesh
var _dust: MultiMesh
var _puffs: Array[Puff] = []
var _last_contact: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _emission_credit: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _jet_time := 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_marks = _make_multimesh(PlaneMesh.new(), MARK, MARK_CAPACITY)
	_dust = _make_multimesh(QuadMesh.new(), DUST, PUFF_CAPACITY)
	for _index in PUFF_CAPACITY:
		_puffs.append(Puff.new())


func _physics_process(dt: float) -> void:
	if vehicle.flying:
		_jet_time += dt
		if _jet_time >= 0.016:
			_jet_time -= 0.016
			_exhaust()
	for index in vehicle.wheels.size():
		var wheel: RallyVehicle.WheelContact = vehicle.wheels[index]
		if not wheel.grounded or (vehicle.speed < 1.35 and wheel.spin < 0.16):
			_last_contact[index] = Vector3.INF
			_emission_credit[index] = 0.0
			continue
		var sand: bool = wheel.surface in [RallyCourse.Surface.SAND,RallyCourse.Surface.DIRT,RallyCourse.Surface.SNOW]
		var mud := wheel.surface == RallyCourse.Surface.MUD
		var road: bool = wheel.surface == RallyCourse.Surface.ASPHALT
		var water: bool = wheel.surface == RallyCourse.Surface.WATER
		var markable: bool = not water and (not road or wheel.slide > 0.27)
		if markable:
			_make_mark(index, wheel)
		else:
			_last_contact[index] = Vector3.INF
		var speed_factor: float = smoothstep(2.6, 16.0, vehicle.speed)
		var rate := 0.0
		if sand:
			var loose := 0.46 if wheel.surface == RallyCourse.Surface.DIRT else 0.80 + 0.37 * wheel.softness
			var normal_load := clampf(wheel.load_n/(vehicle.mass*2.45),0.25,1.55)
			rate = dust_rate * loose * sqrt(normal_load) * ((21.0+39.0*wheel.slide)*speed_factor + 24.0*wheel.spin)
		elif mud:
			rate = 29.0*speed_factor + 24.0*wheel.spin
		if water:
			rate = 22.0 * speed_factor * spray * (1.+minf(wheel.depth*4.,1.5))
		elif not sand and not mud:
			rate = wheel.slide * wheel.slide * 14.0 * speed_factor
		_emission_credit[index] += rate * dt
		while _emission_credit[index] >= 1.0:
			_emission_credit[index] -= 1.0
			_emit(wheel, sand, water)


func _process(dt: float) -> void:
	var visible_count: int = 0
	for puff in _puffs:
		if puff.time <= 0.0:
			continue
		puff.time = maxf(0.0, puff.time - dt)
		puff.position += puff.velocity * dt
		var life: float = 1.0 - puff.time / puff.duration
		var diameter: float = puff.size + puff.spread * life
		var basis := Basis.from_scale(Vector3(diameter, diameter * 0.81, diameter))
		_dust.set_instance_transform(visible_count, Transform3D(basis, puff.position))
		var tint: Color = puff.color
		tint.a *= smoothstep(0.0, 0.105, life) * pow(1.0 - life, 1.51)
		_dust.set_instance_color(visible_count, tint)
		visible_count += 1
	_dust.visible_instance_count = visible_count


func break_tracks() -> void:
	for index in _last_contact.size():
		_last_contact[index] = Vector3.INF


func _make_mark(index: int, wheel: RallyVehicle.WheelContact) -> void:
	var contact: Vector3 = wheel.point
	var previous: Vector3 = _last_contact[index]
	if previous != Vector3.INF:
		var drag: Vector3 = contact - previous
		var length: float = drag.length()
		if length < 0.27:
			return
		if length < 1.6:
			var z: Vector3 = drag.normalized()
			var x: Vector3 = wheel.normal.cross(z).normalized()
			var y: Vector3 = z.cross(x).normalized()
			var width: float = (0.207 + 0.12 * wheel.slide) * mark_width
			var origin: Vector3 = (previous + contact) * 0.5 + y * 0.028
			var basis := Basis(x * width, y, z * (length + 0.035))
			var slot: int = marks_written % MARK_CAPACITY
			_marks.set_instance_transform(slot, Transform3D(basis, origin))
			var color := Color(0.22, 0.133, 0.067, 0.44 + 0.33 * wheel.slide)
			if wheel.surface == RallyCourse.Surface.ASPHALT:
				color = Color(0.023, 0.029, 0.036, 0.45 * wheel.slide)
			elif wheel.surface == RallyCourse.Surface.WET_SAND:
				color = Color(0.26, 0.175, 0.106, 0.44 + 0.33 * wheel.slide)
			color.a = clampf(color.a * mark_intensity,0,1)
			_marks.set_instance_color(slot, color)
			marks_written += 1
			_marks.visible_instance_count = mini(marks_written, MARK_CAPACITY)
	_last_contact[index] = contact


func _emit(wheel: RallyVehicle.WheelContact, sand: bool, water: bool) -> void:
	var puff: Puff = _puffs[puffs_emitted % PUFF_CAPACITY]
	puffs_emitted += 1
	puff.position = wheel.point + wheel.normal * 0.17
	var wind := Vector3(0.40, 0.67 + wheel.slide * 0.82, 0.18)
	var lateral := Vector3(_random.randf_range(-0.49, 0.49), 0, _random.randf_range(-0.4, 0.4))
	puff.velocity = vehicle.linear_velocity * 0.065 + wind + lateral
	puff.duration = _random.randf_range(1.35, 2.35) if sand else _random.randf_range(0.48, 0.83)
	puff.time = puff.duration
	puff.size = _random.randf_range(0.53, 0.93)
	puff.spread = _random.randf_range(3.45, 5.2) if sand else 1.09
	puff.color = Color(0.91, 0.73, 0.49, 0.42 + 0.30 * wheel.slide)
	if sand:
		var excavation := clampf(wheel.spin + wheel.slide + wheel.sink*5.0,0,1)
		var side := signf((wheel.point-vehicle.global_position).dot(vehicle.global_basis.x))
		puff.velocity += vehicle.global_basis.x * side * _random.randf_range(0.13,1.18+excavation*1.85)
		puff.velocity -= vehicle.linear_velocity * (0.105 + excavation*0.068)
		puff.velocity.y = _random.randf_range(0.43,1.18+excavation*1.12)*dust_height
		puff.velocity.x += drift_wind
		puff.duration *= dust_life
		puff.time = puff.duration
		puff.spread *= dust_size * (1.0 + 0.33 * excavation)
		puff.size *= dust_size
		puff.color = Color("#deecff") if wheel.surface==RallyCourse.Surface.SNOW else dust_color
		if wheel.surface == RallyCourse.Surface.DIRT:
			puff.color = puff.color.darkened(0.3)
		puff.color.a = minf(1.0,dust_opacity*(0.83+0.52*excavation))
	elif wheel.surface == RallyCourse.Surface.MUD:
		puff.color = Color(0.17,0.095,0.038,0.75)
		puff.size = 0.19
		puff.spread = 0.55
	elif water:
		puff.color = Color(0.64, 0.82, 0.83, 0.29)
	elif not sand:
		puff.color = Color(0.59, 0.65, 0.65, 0.22)


func _make_multimesh(geometry: PrimitiveMesh, shader: Shader, count: int) -> MultiMesh:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	if shader == DUST:
		dust_shader = paint
	else:
		track_shader = paint
	paint.render_priority = 1 if shader == DUST else 0
	geometry.material = paint
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = geometry
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-290, -16, -150), Vector3(580, 90, 510))
	add_child(instance)
	return multimesh

func _exhaust() -> void:
	for side in [-1,1]:
		var puff: Puff = _puffs[puffs_emitted % PUFF_CAPACITY]
		puffs_emitted += 1
		var rear := puffs_emitted % 4 < 2
		var socket := Vector3(0.72 * side, -0.35, 1.54 if rear else -1.23)
		puff.position = vehicle.global_transform * socket
		var down := minf(1.0, vehicle.altitude / 1.1)
		var jet := Vector3(side * (3.1 - 2.4 * down), -7.4 * down, 1.25)
		puff.velocity = vehicle.linear_velocity * 0.51 + vehicle.basis * jet
		puff.duration = minf(0.72, 0.22 + vehicle.altitude * 0.092)
		puff.time = puff.duration
		puff.size = 0.31
		puff.spread = _random.randf_range(1.6, 2.8)
		puff.color = Color(0.88,0.93,1.0,0.85)
		if vehicle.altitude > 2.5:
			continue
		var wash: Puff = _puffs[puffs_emitted % PUFF_CAPACITY]
		puffs_emitted += 1
		wash.position = puff.position
		wash.position.y = maxf(0.0, vehicle.course.height_at(wash.position.x,wash.position.z)) + 0.17
		wash.velocity = vehicle.basis * Vector3(side * _random.randf_range(2.0,5.0), 0.83, _random.randf_range(-3.0,3.0))
		wash.duration = 1.2
		wash.time = wash.duration
		wash.size = 0.7
		wash.spread = 3.6
		wash.color = Color(0.76,0.84,0.9,0.37) if vehicle.course.night or wash.position.y < 0.3 else Color(0.93,0.79,0.60,0.47)
