extends SceneTree
## Handling bench. Each car × surface on a flat 600 m plate with the real
## RallyVehicle. Prints one TSV row per run for docs/physics/HANDLING.md.
## godot --headless --path . --fixed-fps 120 -s res://qa/handling_bench.gd [-- car=0,1,2 surf=ASPHALT,MUD]

const CARS := [preload("res://src/rally_setup.tres"), preload("res://src/roadster.tres"), preload("res://src/cybertruck.tres")]
const CAR_NAMES := ["rally", "roadster", "cybertruck"]


class BenchCourse extends RallyCourse:
	var surface := RallyCourse.Surface.ASPHALT
	func surface_at(_p: Vector3) -> RallyCourse.Surface:
		return surface
	func height_at(_x: float, _z: float) -> float:
		return 0.0


var course := BenchCourse.new()
var car: RallyVehicle
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200, 2, 1200)
	shape.shape = box
	shape.position = Vector3(0, -1, 0)
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var cars := [0, 1, 2]
	var surfaces: Array = RallyCourse.Surface.keys().filter(func(k): return k != "WATER")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("car="):
			cars = Array(a.trim_prefix("car=").split(",")).map(func(v): return int(v))
		if a.begins_with("surf="):
			surfaces = Array(a.trim_prefix("surf=").split(","))
	print("car\tsurface\tt0_60\tv12s\tbrake15\tlat_g\tyaw_resp\tslip_max\tspin\thb_slip\thb_recover")
	for c in cars:
		for s in surfaces:
			course.surface = RallyCourse.Surface[s]
			print("%s\t%s\t%s" % [CAR_NAMES[c], s, "\t".join(await _measure(c))])
	quit(0)


func _spawn(index: int, heading := Vector3.FORWARD, slope_deg := 0.0) -> void:
	if car != null:
		car.free()
	car = RallyVehicle.new()
	car.tune = CARS[index]
	car.course = course
	var basis := Basis.looking_at(heading, Vector3.UP)
	basis = Basis(basis.x, deg_to_rad(slope_deg)) * basis
	car.transform = Transform3D(basis, Vector3(0, CARS[index].ride_height() + 0.08, 0))
	root.add_child(car)
	steer = 0.0; throttle = 0.0; brake = 0.0; handbrake = false
	await _ticks(90)


func _ticks(n: int) -> void:
	for i in n:
		car.drive(steer, throttle, brake, handbrake, false, false)
		await physics_frame


func _hold(target: float) -> void:
	var e := target - car.forward_speed
	throttle = clampf(e * 0.6 + 0.25, 0.0, 1.0)
	brake = clampf(-e * 0.4, 0.0, 1.0) if e < -0.6 else 0.0


func _measure(index: int) -> Array:
	var out := []
	# 1. 0 → 60 km/h and speed after 12 s full throttle.
	await _spawn(index)
	throttle = 1.0
	var t := 0.0
	var t60 := -1.0
	while t < 12.0:
		await _ticks(1)
		t += 1.0 / 120.0
		if t60 < 0 and car.forward_speed >= 16.67:
			t60 = t
	out.append("%.2f" % t60 if t60 > 0 else ">12")
	out.append("%.1f" % (car.forward_speed * 3.6))
	# 2. Braking distance from 15 m/s.
	await _spawn(index)
	while car.forward_speed < 15.0 and t < 40.0:
		throttle = 1.0
		await _ticks(1)
		t += 1.0 / 120.0
	if car.forward_speed < 15.0:
		out.append("n/a")
	else:
		throttle = 0.0
		brake = 1.0
		var start := car.global_position
		while car.forward_speed > 0.3:
			await _ticks(1)
		out.append("%.1f" % start.distance_to(car.global_position))
	# 3. Step steer at 12 m/s: peak lateral g, time to 63% yaw rate, peak slip, spin.
	await _spawn(index)
	var guard := 0
	while car.forward_speed < 12.0 and guard < 2400:
		_hold(12.5)
		await _ticks(1)
		guard += 1
	var lat := 0.0
	var yaw_peak := 0.0
	var slip_max := 0.0
	var yaw_curve := []
	steer = 1.0
	for i in 360:
		_hold(12.0)
		await _ticks(1)
		var v := car.linear_velocity
		var w := car.angular_velocity.y
		lat = maxf(lat, absf(v.length() * w) / 9.81)
		yaw_peak = maxf(yaw_peak, absf(w))
		slip_max = maxf(slip_max, absf(rad_to_deg(car.slip_angle)))
		yaw_curve.append(absf(w))
	var resp := -1.0
	for i in yaw_curve.size():
		if yaw_curve[i] >= yaw_peak * 0.63:
			resp = i / 120.0
			break
	out.append("%.2f" % lat)
	out.append("%.2f" % resp)
	out.append("%.0f" % slip_max)
	out.append("yes" if slip_max > 70.0 else "no")
	# 4. Handbrake flick at 14 m/s, then counter-steer: peak slip and recovery time.
	await _spawn(index)
	guard = 0
	while car.forward_speed < 14.0 and guard < 2400:
		_hold(14.5)
		await _ticks(1)
		guard += 1
	steer = 0.6
	handbrake = true
	throttle = 0.0
	brake = 0.0
	await _ticks(60)
	handbrake = false
	var hb := 0.0
	var recover := -1.0
	for i in 480:
		var slip := rad_to_deg(car.slip_angle)
		hb = maxf(hb, absf(slip))
		steer = clampf(slip / 25.0, -1.0, 1.0)
		throttle = 0.4
		await _ticks(1)
		if recover < 0.0 and i > 30 and absf(rad_to_deg(car.slip_angle)) < 5.0 and absf(car.angular_velocity.y) < 0.15:
			recover = i / 120.0
	out.append("%.0f" % hb)
	out.append("%.2f" % recover if recover >= 0 else ">4")
	return out
