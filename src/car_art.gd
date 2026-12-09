class_name RallyCarArt
extends Node3D

var vehicle: RallyVehicle
var night: bool
var rival: bool

var _wheels: Array[Node3D] = []
var _axles: Array[Node3D] = []
var _glass := Node3D.new()
var _cockpit := Node3D.new()
var body_paint: StandardMaterial3D
var window_paint: StandardMaterial3D
var tail_strength := 1.0
var _tail_lamps: StandardMaterial3D
var _wheel := Node3D.new()
var _speed_needle := Node3D.new()
var _display: Label3D
var _aero: Node3D
var _rev_needle := Node3D.new()


func _ready() -> void:
	if vehicle.tune.electric:
		_build_ev()
	else:
		_build_body()
		_build_wheels()
	_build_lamps()
	if not rival:
		if vehicle.tune.electric:
			_build_ev_cabin()
		else:
			_build_cockpit()
	else:
		add_child(_cockpit)
		add_child(_wheel)
		add_child(_speed_needle)
		add_child(_rev_needle)
	_cockpit.visible = false
	var crumple := CrashArt.new()
	crumple.art = self
	crumple.name = "Crumple"
	add_child(crumple)


func _process(delta: float) -> void:
	for index in _wheels.size():
		var contact: RallyVehicle.WheelContact = vehicle.wheels[index]
		_wheels[index].position.y = vehicle.mounts[index].y - contact.length
		_axles[index].rotation.x = fposmod(_axles[index].rotation.x - contact.roll * delta, TAU)
		if index < 2:
			_wheels[index].rotation.y = contact.steer if contact.grounded else vehicle.steer_angle

	_tail_lamps.emission_energy_multiplier = tail_strength * (3.2 if vehicle.braking else (1.5 if night else 0.54))
	if _aero != null:
		var braking := vehicle.braking and vehicle.speed > 6.0
		_aero.rotation.x = lerpf(_aero.rotation.x, -0.66 if braking else 0.0, 1.0-exp(-delta*7.0))
	if _cockpit.visible and _display != null:
		_display.text = "%03d  km/h    %s" % [roundi(vehicle.speed * 3.6), ("%.1f m" % vehicle.altitude) if vehicle.flying else ("R" if vehicle.forward_speed < -0.3 else "D")]
		_wheel.rotation.z = vehicle.steer_angle * 1.3
	elif _cockpit.visible:
		_wheel.rotation.z = vehicle.steer_angle * 3.2
		_speed_needle.rotation.z = lerpf(2.15, -2.15, clampf(vehicle.speed * 3.6 / 125.0, 0, 1))
		var revs: float = clampf(0.13 + vehicle.speed * 0.023 + vehicle.accelerating * 0.18, 0, 0.98)
		_rev_needle.rotation.z = lerpf(2.15, -2.15, revs)


func set_cockpit(enabled: bool) -> void:
	_glass.visible = not enabled
	_cockpit.visible = enabled


func _build_body() -> void:
	var teal: Color = Color("#136d72") if not rival else Color("#a53830")
	var paint: StandardMaterial3D = RallyArt.material(teal, 0.27, 0.48)
	body_paint = paint
	var ivory: StandardMaterial3D = RallyArt.material(Color("#e4e6d3"), 0.32, 0.2)
	var stripe: StandardMaterial3D = RallyArt.material(Color("#ef9760") if not rival else Color("#ffcf70"), 0.39)
	var black: StandardMaterial3D = RallyArt.material(Color("#23292a"), 0.52, 0.1)
	var silver: StandardMaterial3D = RallyArt.material(Color("#829195"), 0.30, 0.75)
	var windows: StandardMaterial3D = RallyArt.material(Color("#142f38"), 0.17, 0.29)
	window_paint = windows
	windows.cull_mode = BaseMaterial3D.CULL_DISABLED

	RallyArt.box(self, Vector3(0, -0.105, 0.02), Vector3(1.81, 0.33, 3.96), black)
	RallyArt.box(self, Vector3(0, 0.064, 0.02), Vector3(1.78, 0.34, 3.87), paint)
	RallyArt.box(self, Vector3(0, 0.248, -1.33), Vector3(1.73, 0.104, 1.28), ivory)
	RallyArt.box(self, Vector3(0, 0.249, 1.42), Vector3(1.72, 0.10, 0.97), ivory)
	RallyArt.box(self, Vector3(0, -0.075, -1.988), Vector3(1.72, 0.20, 0.14), black)
	RallyArt.box(self, Vector3(0, -0.065, 2.011), Vector3(1.76, 0.16, 0.13), black)
	RallyArt.box(self, Vector3(0, 0.33, -1.25), Vector3(0.51, 0.10, 0.42), black)
	RallyArt.box(self, Vector3(0, 0.317, -1.75), Vector3(0.22, 0.014, 0.42), stripe)
	RallyArt.box(self, Vector3(0, 0.077, -1.999), Vector3(0.65, 0.145, 0.06), black)
	for row in 3:
		RallyArt.box(self, Vector3(0, 0.029 + row * 0.041, -2.037), Vector3(0.54, 0.013, 0.01), silver)
	RallyArt.box(self, Vector3(0.54, -0.13, 2.09), Vector3(0.19, 0.076, 0.13), silver)
	RallyArt.box(self, Vector3(0, 0.496, 1.73), Vector3(1.78, 0.063, 0.311), paint)
	RallyArt.box(self, Vector3(0, 0.867, 0.22), Vector3(1.33, 0.102, 1.40), ivory)
	RallyArt.box(self, Vector3(-0.25, 0.925, 0.23), Vector3(0.13, 0.014, 1.22), stripe)
	RallyArt.box(self, Vector3(-0.12, 0.925, 0.23), Vector3(0.059, 0.014, 1.22), paint)
	RallyArt.beam(self, Vector3(0.46, 0.91, 0.64), Vector3(0.47, 1.17, 0.94), 0.018, black)

	add_child(_glass)
	var wind_left := Vector3(-0.77, 0.295, -0.73)
	var wind_right := Vector3(0.77, 0.295, -0.73)
	var roof_left := Vector3(-0.65, 0.84, -0.47)
	var roof_right := Vector3(0.65, 0.84, -0.47)
	RallyArt.panel(_glass, PackedVector3Array([wind_left, roof_left, roof_right, wind_right]), windows)
	RallyArt.panel(_glass, PackedVector3Array([
		Vector3(0.76, 0.295, 1.19), Vector3(0.65, 0.84, 0.92),
		Vector3(-0.65, 0.84, 0.92), Vector3(-0.76, 0.295, 1.19),
	]), windows)
	for side in [-1.0, 1.0]:
		RallyArt.box(self, Vector3(side * 0.892, 0.012, -0.015), Vector3(0.035, 0.097, 1.63), stripe)
		RallyArt.box(self, Vector3(side * 0.89, 0.169, 0.39), Vector3(0.024, 0.034, 0.19), black)
		RallyArt.box(self, Vector3(side * 0.51, 0.37, 1.72), Vector3(0.13, 0.26, 0.12), black)
		for z in [-1.22, 1.26]:
			RallyArt.box(self, Vector3(side * 0.897, 0.156, z), Vector3(0.16, 0.165, 0.94), black)
			RallyArt.box(self, Vector3(side * 0.923, 0.236, z), Vector3(0.105, 0.075, 0.825), paint)
		var lower_front := Vector3(side * 0.77, 0.295, -0.73)
		var lower_back := Vector3(side * 0.76, 0.295, 1.19)
		var upper_front := Vector3(side * 0.65, 0.84, -0.47)
		var upper_back := Vector3(side * 0.65, 0.84, 0.92)
		RallyArt.panel(_glass, PackedVector3Array([lower_front, upper_front, upper_back, lower_back]), windows)
		RallyArt.beam(self, lower_front, upper_front, 0.075, black)
		RallyArt.beam(self, lower_back, upper_back, 0.10, ivory)
		RallyArt.beam(self, Vector3(side * 0.75, 0.302, 0.41), Vector3(side * 0.65, 0.84, 0.37), 0.06, black)
		RallyArt.box(self, Vector3(side * 0.92, 0.45, -0.52), Vector3(0.24, 0.115, 0.18), black)
		RallyArt.box(self, Vector3(side * 0.94, 0.45, -0.424), Vector3(0.17, 0.067, 0.014), silver)


func _build_wheels() -> void:
	var rubber: StandardMaterial3D = RallyArt.material(Color("#1a2021"), 0.94)
	var sidewall: StandardMaterial3D = RallyArt.material(Color("#293233"), 0.88)
	var hub: StandardMaterial3D = RallyArt.material(Color("#b1b8aa"), 0.43, 0.5)
	for index in vehicle.mounts.size():
		var pivot := Node3D.new()
		pivot.position = vehicle.mounts[index]
		add_child(pivot)
		var axle := Node3D.new()
		pivot.add_child(axle)
		RallyArt.cylinder(axle, Vector3.ZERO, vehicle.tune.wheel_radius, 0.275, rubber, 20).rotation.z = PI / 2.0
		RallyArt.cylinder(axle, Vector3.ZERO, 0.307, 0.302, sidewall, 20).rotation.z = PI / 2.0
		RallyArt.cylinder(axle, Vector3.ZERO, 0.199, 0.323, hub, 12).rotation.z = PI / 2.0
		var side: float = signf(pivot.position.x)
		RallyArt.cylinder(axle, Vector3(side * 0.17, 0, 0), 0.147, 0.014, rubber, 12).rotation.z = PI / 2.0
		for spoke_index in 5:
			var angle: float = TAU * spoke_index / 5.0
			var spoke: MeshInstance3D = RallyArt.box(axle, Vector3(
				side * 0.178, cos(angle) * 0.069, sin(angle) * 0.069
			), Vector3(0.014, 0.164, 0.029), hub)
			spoke.rotation.x = angle
		_wheels.append(pivot)
		_axles.append(axle)


func _build_lamps() -> void:
	var front: StandardMaterial3D = RallyArt.luminous(Color("#fff0bb"), 2.2 if night else 0.45)
	if _tail_lamps == null:
		_tail_lamps = RallyArt.luminous(Color("#ee2834"), 1.0)
	for side in [-1.0, 1.0]:
		if not vehicle.tune.electric:
			RallyArt.box(self, Vector3(side * 0.62, 0.132, -2.016), Vector3(0.38, 0.15, 0.09), front)
			RallyArt.box(self, Vector3(side * 0.65, 0.141, 2.00), Vector3(0.39, 0.126, 0.082), _tail_lamps)
		if not night:
			continue
		var head := SpotLight3D.new()
		head.position = Vector3(side * 0.57, 0.19, -vehicle.tune.body_size.z * 0.5 - 0.30)
		head.rotation_degrees = Vector3(-8.6, side * -4.5, 0.0)
		head.light_color = Color("#dcefff") if vehicle.tune.electric else Color("#fff1c8")
		head.light_energy = 7.2 if not rival else 4.1
		head.spot_range = 36.0
		head.spot_angle = 30.0
		head.spot_angle_attenuation = 0.82
		head.spot_attenuation = 0.75
		head.shadow_enabled = side > 0.0 and not rival
		add_child(head)
		var tail := OmniLight3D.new()
		tail.position = Vector3(side * 0.65, -0.07, vehicle.tune.body_size.z * 0.5 + 0.62)
		tail.light_color = Color("#ff3040")
		tail.light_energy = 0.39
		tail.light_specular = 0.03
		tail.omni_range = 3.0
		add_child(tail)


func _build_cockpit() -> void:
	add_child(_cockpit)
	var dash: StandardMaterial3D = RallyArt.material(Color("#232e31"), 0.91)
	var gauge: StandardMaterial3D = RallyArt.luminous(Color("#104d4b"), 0.45)
	var ticks: StandardMaterial3D = RallyArt.luminous(Color("#8fe5cb"), 0.8)
	var needle: StandardMaterial3D = RallyArt.luminous(Color("#ff915d"), 1.25)
	RallyArt.box(_cockpit, Vector3(0, 0.809, 0.22), Vector3(1.325, 0.013, 1.395), dash)
	RallyArt.box(_cockpit, Vector3(0, 0.31, -0.548), Vector3(1.47, 0.26, 0.38), dash)
	RallyArt.box(_cockpit, Vector3(-0.32, 0.451, -0.47), Vector3(0.63, 0.19, 0.21), dash)
	_make_dial(Vector3(-0.43, 0.469, -0.345), 0.096, _speed_needle, gauge, ticks, needle)
	_make_dial(Vector3(-0.205, 0.462, -0.345), 0.077, _rev_needle, gauge, ticks, needle)
	var vents: StandardMaterial3D = RallyArt.material(Color("#47565a"), 0.55, 0.2)
	for row in 4:
		RallyArt.box(_cockpit, Vector3(0.35, 0.334 + row * 0.025, -0.352), Vector3(0.40, 0.011, 0.02), vents)
	_wheel.position = Vector3(-0.342, 0.357, -0.152)
	_cockpit.add_child(_wheel)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.145
	rim.outer_radius = 0.183
	rim.rings = 24
	rim.ring_segments = 8
	RallyArt.mesh(_wheel, Vector3.ZERO, rim, dash).rotation.x = PI / 2.0
	for index in 3:
		var angle: float = index * TAU / 3.0
		var spoke: MeshInstance3D = RallyArt.box(_wheel, Vector3(
			sin(angle) * 0.075, cos(angle) * 0.075, -0.005
		), Vector3(0.035, 0.158, 0.027), vents)
		spoke.rotation.z = -angle
	RallyArt.cylinder(_wheel, Vector3(0, 0, 0.012), 0.047, 0.044, dash).rotation.x = PI / 2.0


func _make_dial(
	where: Vector3, radius: float, indicator: Node3D, face: Material, ticks: Material, needle: Material
) -> void:
	RallyArt.cylinder(_cockpit, where, radius, 0.024, face).rotation.x = PI / 2.0
	for index in 11:
		var angle: float = -2.16 + 4.32 * index / 10.0
		var tick: MeshInstance3D = RallyArt.box(_cockpit, where + Vector3(
			sin(angle) * radius * 0.78, cos(angle) * radius * 0.78, 0.016
		), Vector3(0.007, radius * 0.19, 0.005), ticks)
		tick.rotation.z = -angle
	indicator.position = where + Vector3(0, 0, 0.019)
	_cockpit.add_child(indicator)
	RallyArt.box(indicator, Vector3(0, radius * 0.34, 0), Vector3(0.009, radius * 0.78, 0.008), needle)


func _build_ev() -> void:
	var rocket := vehicle.tune.flight_capable
	# «Снежок» (tools/snezhok.py): the delivery bureau's car in the Mestia look.
	var snow := rocket and MestiaLook.on()
	var scene := preload("res://assets/cybertruck.glb")
	if rocket: scene = preload("res://assets/snezhok.glb") if snow else preload("res://assets/roadster.glb")
	var model := scene.instantiate() as Node3D
	add_child(model)
	_glass.free()
	_glass = model.get_node("Shell") as Node3D
	_glass.position.y = -vehicle.tune.ride_height()
	_tail_lamps = RallyArt.luminous(Color("#ff1426"), 1.3)
	var panel := _glass.get_node("Pearl" if rocket else "Panel0") as MeshInstance3D
	body_paint = panel.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	panel.material_override = body_paint
	if snow:
		# Milky matte enamel, not plastic: soft half-tones on the facets (review #4).
		body_paint.albedo_color = Color("#ebe5da")
		body_paint.metallic = 0.0
		body_paint.roughness = 0.6
		body_paint.metallic_specular = 0.25
		body_paint.clearcoat_enabled = false
	var glass_parts := _glass.find_children("Solarglass*" if rocket else "Glass*", "MeshInstance3D", true, false)
	for piece in glass_parts:
		var tint := RallyArt.material(Color("#152737"), 0.127, 0.13)
		tint.cull_mode = BaseMaterial3D.CULL_DISABLED
		tint.metallic_specular = 0.81
		tint.clearcoat_enabled = true
		tint.clearcoat = 0.72
		if snow:
			tint.albedo_color = Color("#22303f")
			tint.metallic_specular = 0.45
			tint.clearcoat = 0.25
		if window_paint == null:
			window_paint = tint
		(piece as MeshInstance3D).material_override = window_paint
	for lamp in _glass.find_children("Tail*", "MeshInstance3D", true, false):
		(lamp as MeshInstance3D).material_override = _tail_lamps
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = vehicle.mounts[i]
		add_child(pivot)
		var tyre := model.get_node("Wheel%d" % i) as Node3D
		tyre.reparent(pivot, false)
		_wheels.append(pivot)
		_axles.append(tyre)
	if rocket and not snow:
		_aero = Node3D.new()
		_glass.add_child(_aero)
		_aero.position = Vector3(0, 0.94, 2.035)
		RallyArt.box(_aero, Vector3(0, 0, 0.136), Vector3(1.946, 0.018, 0.277), body_paint)
		for side in [-1, 1]:
			RallyArt.box(_aero, Vector3(side * 0.91, -0.04, 0.15), Vector3(0.018, 0.088, 0.229), RallyArt.material(Color("#272c30")))



func eye() -> Vector3:
	if not vehicle.tune.electric:
		return Vector3(-0.327, 0.705, 0.17)
	return Vector3(0, 0.535, 0.155) if vehicle.tune.flight_capable else Vector3(-0.399, 0.708, -0.13)


func _build_ev_cabin() -> void:
	add_child(_cockpit)
	_cockpit.position = eye()
	_cockpit.add_child(_speed_needle)
	_cockpit.add_child(_rev_needle)
	var trim := RallyArt.material(Color("#22262a"), 0.7)
	var metallic := RallyArt.material(Color("#687481"), 0.31, 0.75)
	var white := RallyArt.material(Color("#ebedf1"), 0.29, 0.22)
	var black := RallyArt.material(Color("#0b0e12"), 0.32)
	var edge := RallyArt.luminous(Color("#80e2e9"), 1.15)
	var rocket := vehicle.tune.flight_capable
	var offset := -eye().x
	RallyArt.box(_cockpit, Vector3(offset,-0.455,-0.89), Vector3(2.32,0.29,0.67), trim)
	RallyArt.box(_cockpit, Vector3(offset,-0.33,-0.55), Vector3(2.17,0.042,0.015), metallic)
	RallyArt.box(_cockpit, Vector3(offset,-0.306,-0.549), Vector3(2.16,0.004,0.014), edge)
	RallyArt.box(_cockpit, Vector3(offset,-0.46,-1.55), Vector3(1.91,0.13,1.44), white if rocket else metallic).rotation.x = -0.115
	RallyArt.box(_cockpit, Vector3(offset,0.22,0), Vector3(1.81,0.059,0.7), trim)
	for side in [-1,1]:
		RallyArt.beam(_cockpit, Vector3(offset+0.93*side,-0.26,-0.97), Vector3(offset+0.71*side,0.24,-0.15), 0.083, trim)
		RallyArt.box(_cockpit, Vector3(offset+0.92*side,-0.42,-0.25), Vector3(0.23,0.40,1.61), trim)
	RallyArt.box(_cockpit, Vector3(0,-0.232,-0.586), Vector3(0.363,0.118,0.033), black)
	_display = Label3D.new()
	_display.font_size = 58
	_display.pixel_size = 0.00059
	_display.position = Vector3(0,-0.211,-0.566)
	_display.outline_size = 0
	_display.modulate = Color("#cbffff")
	_cockpit.add_child(_display)
	_cockpit.add_child(_wheel)
	_wheel.position = Vector3(0,-0.263,-0.426)
	RallyArt.box(_wheel, Vector3.ZERO, Vector3(0.148,0.094,0.057), black)
	RallyArt.box(_wheel, Vector3(0,0.012,0.031), Vector3(0.037,0.004,0.004), metallic)
	RallyArt.box(_wheel, Vector3(0,0.001,0.031), Vector3(0.004,0.022,0.004), metallic)
	for side in [-1,1]:
		RallyArt.beam(_wheel, Vector3(0.049*side,0,0),Vector3(0.153*side,-0.031,0),0.029,trim)
		RallyArt.beam(_wheel, Vector3(0.163*side,-0.068,0),Vector3(0.171*side,0.099,0),0.034,white if rocket else trim)
		RallyArt.beam(_wheel, Vector3(0.172*side,0.1,0),Vector3(0.118*side,0.109,0),0.028,trim)
		RallyArt.beam(_wheel, Vector3(0.165*side,-0.073,0),Vector3(0.036*side,-0.054,0),0.023,metallic)
