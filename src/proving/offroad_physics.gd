class_name OffroadPhysics
extends RefCounted
## Off-road layer for RallyVehicle on the proving ground. The car calls it
## instead of its own wheel solver when `vehicle.offroad` is set, so the main
## game keeps its tuned behaviour.
##
## Model (per 120 Hz tick):
## - Wheel shape: three rays per wheel (centre, ±0.62 R along the tread). The
##   highest circle contact wins and its normal points from the contact to the
##   hub, so rock edges and steps push the wheel up and back instead of the
##   single ray dropping into gaps.
## - Soft ground: sinkage = rut + live sink. Live sink grows with tyre pressure,
##   wheel spin and slip and is capped by the soft layer. The rut map keeps the
##   deepest point reached, so spinning digs in and repeated passes deepen the
##   track. Rut walls tilt the contact normal and steer the tyre into the rut.
##   Rolling resistance grows with (sink / R)² (bulldozing) — that is what gets
##   the car stuck; low range, diff lock, rocking and the winch get it out.
## - Driveline: open differential per axle sends at most twice the weaker
##   wheel's traction (plus a 25 % limited slip); the weak wheel spins. Diff
##   lock drives each wheel on its own traction and adds low-range torque.
## - Water: buoyancy from 6 hull points (leaking over time), quadratic drag
##   against the current, flow push, engine flooding at the intake.
## - Air: wheel reaction — throttle lifts the nose, brake drops it; steer rolls.

const RHO := 1000.0
const HULL_POINTS := [Vector2(-0.42, -0.4), Vector2(0.42, -0.4), Vector2(-0.42, 0.0), Vector2(0.42, 0.0), Vector2(-0.42, 0.4), Vector2(0.42, 0.4)]
const DEBRIS_LAYER := 16

var car: RallyVehicle
var course: RallyCourse
var diff_lock := false
var air_control := 1.0
var water_drag := 0.62
var buoyancy := 0.42
var bulldoze := 1.05
var dig_rate := 1.0
## Towed car: no parking hold, rolls freely.
var neutral := false

# Telemetry (read by HUD, FX, audio, QA).
var submerged := 0.0
var water_at_car := 0.0
var flow_here := Vector3.ZERO
var leak := 0.0
var flooded := 0.0
var engine_dead := false
var stuck := 0.0
var belly := 0.0
var airborne := 0.0
var air_peak := 0.0
var last_landing := 0.0
var landing_event := 0.0
var splash_event := 0.0
var entry_speed := 0.0
var rock_kicks := 0
var drag_force := 0.0
var wheel_water := PackedFloat32Array([0, 0, 0, 0])
var wheel_mud := PackedFloat32Array([0, 0, 0, 0])
var wheel_crop := PackedFloat32Array([0, 0, 0, 0])
var wheel_drive := PackedFloat32Array([0, 0, 0, 0])
var wheel_live := PackedFloat32Array([0, 0, 0, 0])
var crop_fresh := 0.0
var hits: Array[Dictionary] = []

var _scale := PackedFloat32Array([1, 1, 1, 1])
var _cap := PackedFloat32Array([0, 0, 0, 0])
var _rays: Array[PhysicsRayQueryParameters3D] = []
var _kick_query := PhysicsShapeQueryParameters3D.new()
var _kick_tick := 0
var _was_wet := false
var _prev_vy := 0.0
## Last tick's velocity: a prop that stops the car dead reports its contact
## after the solver, so the blow is measured with the approach speed.
var _prev_v := Vector3.ZERO


func _init(vehicle: RallyVehicle, ground: RallyCourse) -> void:
	car = vehicle
	course = ground
	for i in 3:
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = 1
		ray.exclude = [car.get_rid()]
		_rays.append(ray)
	var ball := SphereShape3D.new()
	ball.radius = car.tune.wheel_radius * 0.9
	_kick_query.shape = ball
	_kick_query.collision_mask = DEBRIS_LAYER
	_kick_query.collide_with_areas = false


func reset() -> void:
	leak = 0.0
	flooded = 0.0
	engine_dead = false
	stuck = 0.0
	airborne = 0.0
	for i in 4:
		wheel_live[i] = 0.0


## Called once per tick before the wheels.
func pre_step(state: PhysicsDirectBodyState3D, motor: float) -> float:
	# Open differential: an axle can only push with twice its weaker tyre.
	for axle in [0, 2]:
		var weak := minf(_cap[axle], _cap[axle + 1])
		var need := absf(motor) * 0.5 * _share(axle == 0)
		var limit := 2.0 * weak * 1.25 + 120.0
		var s := 1.0 if diff_lock or need < 1.0 else clampf(limit / need, 0.0, 1.0)
		_scale[axle] = s
		_scale[axle + 1] = s
	if diff_lock:
		# Low range: more pull at crawling speed, lower top speed.
		var crawl := 1.0 - smoothstep(4.0, 11.0, absf(car.forward_speed))
		motor *= 1.0 + 0.55 * crawl
		if car.forward_speed > 12.5 and motor > 0.0:
			motor *= clampf(1.0 - (car.forward_speed - 12.5) * 0.4, 0.0, 1.0)
	if engine_dead:
		motor = 0.0
	return motor


func _share(front: bool) -> float:
	return car.tune.front_drive_share if front else 1.0 - car.tune.front_drive_share


## Three-ray wheel probe. Returns {} when the wheel hangs free.
func probe(state: PhysicsDirectBodyState3D, index: int) -> Dictionary:
	var basis := state.transform.basis
	var up := basis.y
	var fwd := -basis.z
	if index < 2:
		fwd = fwd.rotated(up, car.steer_angle)
	var mount := state.transform * car.mounts[index]
	var r := car.tune.wheel_radius
	var reach := car.tune.suspension_rest + car.tune.suspension_travel + r
	var best := -INF
	var best_hit := {}
	var best_normal := up
	var space := state.get_space_state()
	for k in 3:
		var dx := (k - 1) * r * 0.62
		var origin := mount + fwd * dx
		var ray := _rays[k]
		ray.from = origin + up * 0.12
		ray.to = origin - up * reach
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var p: Vector3 = hit["position"]
		var centre_up := (p - origin).dot(up) + sqrt(r * r - dx * dx)
		if centre_up > best + 0.002:
			best = centre_up
			best_hit = hit
			if k == 1:
				best_normal = hit["normal"]
			else:
				var centre := mount + up * centre_up
				var geo := (centre - p).normalized()
				best_normal = (geo * 0.75 + (hit["normal"] as Vector3) * 0.25).normalized()
	if best_hit.is_empty():
		return {}
	var centre := mount + up * best
	return {"position": centre - up * r, "normal": best_normal, "collider": best_hit.get("collider")}


func solve_wheel(state: PhysicsDirectBodyState3D, index: int, motor: float) -> bool:
	var wheel: RallyVehicle.WheelContact = car.wheels[index]
	var tune := car.tune
	var basis: Basis = state.transform.basis
	var mount: Vector3 = state.transform * car.mounts[index]
	var hit := probe(state, index)
	wheel.grounded = not hit.is_empty()
	var dt := state.step
	if not wheel.grounded:
		car.impact.wheel(car, index, wheel, 0.0, dt)
		wheel.length = tune.suspension_rest + tune.suspension_travel
		wheel.slide = 0.0
		wheel.load_n = 0.0
		wheel.lateral_force = 0.0
		wheel.spin = lerpf(wheel.spin, clampf(car.accelerating * 1.2, 0, 1), 1.0 - exp(-dt * 3.0))
		wheel.roll = lerpf(wheel.roll, car.accelerating * 40.0 * signf(motor + 0.001), 1.0 - exp(-dt * 2.0))
		wheel.sink = move_toward(wheel.sink, 0.0, dt * 0.45)
		wheel_live[index] = 0.0
		wheel_water[index] = 0.0
		_cap[index] = 0.0
		return false

	wheel.point = hit["position"]
	wheel.normal = hit["normal"]
	var x := wheel.point.x
	var z := wheel.point.z
	var on_pad := course.pad_surface(wheel.point) >= 0
	wheel.surface = course.surface_at(wheel.point)
	var water := 0.0 if on_pad else course.water_depth(x, z)
	wheel_water[index] = water
	wheel.depth = water
	var soft := 0.0 if on_pad else course.mud_depth(x, z)
	var rut := course.ruts.sample(x, z) if soft > 0.0 and course.ruts else 0.0
	var pressure := clampf(wheel.load_n / (tune.mass_kg * 2.45), 0.0, 2.1)

	# Sinkage. Rolling presses the soil at once to a depth set by tyre
	# pressure and slip; a spinning tyre digs on, a few cm per second, down
	# to the hard bottom. The rut map keeps the depth, so the tyre sits in
	# the rut it made and the next pass follows it.
	var cur := -minf(rut, 0.0)
	var depth := cur
	if soft > 0.0:
		var press := soft * clampf(0.34 * pressure + 0.3 * wheel.slide, 0.0, 1.0) / (1.0 + car.speed * 0.04)
		depth = maxf(cur, minf(press, soft))
		if wheel.spin > 0.15:
			depth = minf(soft, depth + (0.05 + 0.28 * wheel.spin) * dt * dig_rate)
		if depth > cur + 0.002:
			if course.ruts: course.ruts.press(x, z, 0.19 + tune.wheel_radius * 0.25, depth, soft)
		var g := course.ruts.gradient(x, z) if course.ruts else Vector2.ZERO
		wheel.normal = (wheel.normal + Vector3(-g.x, 0.0, -g.y) * 0.85).normalized()
	wheel_live[index] = depth - cur
	var total_sink := depth - maxf(rut, 0.0)
	wheel.sink = total_sink
	# The tyre actually sits at the bottom of its rut.
	wheel.point -= basis.y * total_sink
	wheel_mud[index] = soft
	wheel.softness = clampf(soft * 3.0, 0.0, 1.0)

	wheel.length = maxf(0.055, (mount - wheel.point).dot(basis.y) - tune.wheel_radius)
	var offset: Vector3 = wheel.point - state.transform.origin
	var at_patch: Vector3 = state.linear_velocity + state.angular_velocity.cross(offset - basis * car.center_of_mass)
	var compression: float = tune.suspension_rest - wheel.length
	var vertical := at_patch.dot(wheel.normal)
	car.impact.wheel(car, index, wheel, vertical, dt)
	var damping := tune.damper_rate * (tune.rebound_ratio if vertical > 0.0 else 1.0)
	var bump_stop := maxf(0.0, compression - tune.suspension_rest * 0.65)
	var load: float = clampf((compression + bump_stop * 2.6) * tune.spring_rate - vertical * damping, 0.0, car.mass * 10.0)
	# Water carries part of the weight: less load, less grip.
	if water > 0.0:
		load *= 1.0 - clampf(submerged * 0.55, 0.0, 0.6)
	wheel.load_n = load

	var front := index < 2
	var tread_forward: Vector3 = -basis.z
	if front:
		wheel.steer = car.steer_angle
		if absf(car.steer_angle) > 0.001:
			var radius := tune.wheelbase / tan(absf(car.steer_angle))
			var ackermann := signf(car.steer_angle) * atan2(tune.wheelbase, radius + signf(car.steer_angle) * car.mounts[index].x)
			wheel.steer = lerpf(car.steer_angle, ackermann, tune.steering_geometry)
		tread_forward = tread_forward.rotated(basis.y, wheel.steer)
	tread_forward = tread_forward.slide(wheel.normal).normalized()
	var tread_right: Vector3 = tread_forward.cross(wheel.normal)
	var flow := course.flow_at(x, z) * clampf(water * 1.5, 0.0, 1.0)
	var along: float = (at_patch - flow).dot(tread_forward)
	var across: float = (at_patch - flow).dot(tread_right)

	var grip := _grip(wheel, water, soft)
	if diff_lock and soft > 0.0:
		grip *= 1.08
	grip *= clampf(1.0 - 0.048 * (pressure - 1.0), 0.87, 1.06)
	if wheel.friction < 0.0:
		wheel.friction = grip
	wheel.friction = lerpf(wheel.friction, grip, 1.0 - exp(-dt * 14.0))
	grip = wheel.friction
	var locked: bool = car.handbrake_on and not front
	var brake_strength: float = 0.0 if car._reversing else car._brake_input
	var slip: float = atan2(absf(across), maxf(2.5, absf(along)))
	var sliding_grip: float = 0.66 if wheel.surface == RallyCourse.Surface.ASPHALT else 0.78
	var corner_grip: float = grip * lerpf(1.0, sliding_grip, smoothstep(0.14, 0.60, slip))
	corner_grip *= 1.0 if front else tune.rear_grip * car.impact.rear
	if locked:
		corner_grip *= tune.handbrake_grip
	var side_force: float = -tanh(across / (0.74 + absf(along) * 0.12)) * corner_grip * load
	var response := 1.0 - exp(-maxf(4.0, absf(along)) * dt / tune.tyre_relaxation)
	wheel.lateral_force = lerpf(wheel.lateral_force, side_force, response)
	side_force = wheel.lateral_force

	var nominal: float = motor * 0.5 * _share(front)
	var drive_force := nominal * _scale[index]
	if locked:
		drive_force = 0.0
	elif not front:
		drive_force *= lerpf(1.0, 0.43, smoothstep(0.14, 0.54, slip))
	wheel_drive[index] = drive_force
	var brake_force: float = tune.brake_force * brake_strength * 0.5 * (tune.brake_bias if front else 1.0 - tune.brake_bias)
	if locked:
		brake_force = maxf(brake_force, load * grip * 0.47)
	if not neutral and car._throttle_input < 0.01 and car._brake_input < 0.01 and car.speed < 0.75:
		brake_force += load * 0.69

	var resistance := _resistance(wheel, soft, total_sink, water, index)
	var roll_resistance := load * resistance
	var end_force: float = drive_force - tanh(along * 2.1) * (brake_force + roll_resistance)
	var tyre: Vector2 = Vector2(end_force, side_force).limit_length(grip * load)
	state.apply_force(wheel.normal * load + tread_forward * tyre.x + tread_right * tyre.y, offset)
	_cap[index] = grip * load

	# Spin: the tyre that cannot take its share (weak side of an open diff,
	# too much throttle on loose ground) runs away.
	var demand := absf(nominal if _scale[index] < 0.999 and _cap[index] <= _cap[index ^ 1] else drive_force) / maxf(100.0, grip * load)
	var loose := clampf(soft * 2.4 + (0.25 if wheel.surface == RallyCourse.Surface.GRASS else 0.0), 0.0, 1.0)
	var spinning := clampf((demand - 0.72) * 0.85 + loose * 0.22 * car.accelerating, 0.0, 1.0)
	if diff_lock:
		# Low range: slower, steadier wheel speed — less digging.
		spinning *= 0.6
	wheel.spin = lerpf(wheel.spin, spinning, 1.0 - exp(-dt * 10.0))
	var belt_speed := along + signf(nominal) * wheel.spin * 11.0 * tune.spin_response
	wheel.roll = 0.0 if locked else belt_speed / tune.wheel_radius
	wheel.slide = clampf(absf(across) / 7.0 + (0.65 if locked and absf(along) > 2.0 else 0.0), 0.0, 1.0)
	return true


func _grip(wheel: RallyVehicle.WheelContact, water: float, soft: float) -> float:
	var tune := car.tune
	match wheel.surface:
		RallyCourse.Surface.ASPHALT:
			return tune.asphalt_grip
		RallyCourse.Surface.GRASS:
			return tune.grass_grip
		RallyCourse.Surface.DIRT:
			return tune.dirt_grip
		RallyCourse.Surface.MUD:
			# Deep mud: little shear strength, but a sunk tyre paddles a bit.
			if soft <= 0.0:
				# Wet clay film on a hard base: nothing to dig into, the tread glazes.
				return lerpf(tune.mud_grip * 0.62, tune.mud_grip * 0.5, wheel.spin)
			return lerpf(tune.mud_grip, tune.mud_grip * 0.82, wheel.spin) + clampf(wheel.sink * 0.35, 0.0, 0.08)
		RallyCourse.Surface.CORN:
			return tune.corn_grip
		RallyCourse.Surface.WET_SAND:
			return tune.wet_sand_grip * 0.86
		RallyCourse.Surface.WATER:
			# Gravel river bed under water: slippery stones.
			return lerpf(0.66, 0.5, clampf(water, 0.0, 1.0))
		RallyCourse.Surface.SNOW:
			return 0.54
		_:
			return tune.sand_grip


func _resistance(wheel: RallyVehicle.WheelContact, soft: float, sink: float, water: float, index: int) -> float:
	var tune := car.tune
	var r := tune.wheel_radius
	var res := 0.019
	match wheel.surface:
		RallyCourse.Surface.GRASS:
			res = 0.06
		RallyCourse.Surface.DIRT:
			res = 0.045
		RallyCourse.Surface.WET_SAND:
			res = 0.055
		RallyCourse.Surface.CORN:
			var standing := course.crush.standing(wheel.point.x, wheel.point.z) if course.crush else 0.0
			res = 0.06 + tune.field_resistance * standing
			wheel_crop[index] = standing
		RallyCourse.Surface.WATER:
			res = 0.05
	if wheel.surface != RallyCourse.Surface.CORN:
		wheel_crop[index] = 0.0
	if soft > 0.0:
		# Bulldozing grows with sinkage; a speed term keeps mud a slog.
		var depth := clampf(sink / r, 0.0, 1.4)
		res = 0.08 + bulldoze * depth * depth * 0.62 + car.speed * 0.045
	if water > 0.0:
		res += clampf(water / (r * 2.0), 0.0, 1.0) * 0.09 * (1.0 + car.speed * 0.08)
	return res


## Hull forces: buoyancy, water drag and flow, air lean, debris kicks.
func body(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var xf := state.transform
	var basis := xf.basis
	var size := car.tune.body_size
	var com := xf * car.center_of_mass
	var v := state.linear_velocity
	var centre := xf.origin
	water_at_car = course.water_depth(centre.x, centre.z)
	var level := course.water_level(centre.x, centre.z)
	var sub_total := 0.0
	drag_force = 0.0
	flow_here = Vector3.ZERO
	if level != -INF:
		flow_here = course.flow_at(centre.x, centre.z)
		var area := size.x * size.z / HULL_POINTS.size()
		var hull_h := size.y + 0.35
		for q: Vector2 in HULL_POINTS:
			var local := Vector3(q.x * size.x, -size.y * 0.5 - 0.12, q.y * size.z)
			var p := xf * local
			var depth := level - p.y
			if depth <= 0.0:
				continue
			var h := minf(depth, hull_h)
			var frac := h / hull_h
			sub_total += frac
			var lift := RHO * 9.81 * area * h * buoyancy * (1.0 - 0.72 * leak)
			var pv := v + state.angular_velocity.cross(p - com) - flow_here
			var horiz := Vector3(pv.x, 0.0, pv.z)
			# Frontal area of this strip ≈ width share × submerged height.
			var frontal := (size.x * 0.5) * h * 0.5
			var drag := -horiz * horiz.length() * 0.5 * RHO * water_drag * frontal
			var vertical := -Vector3.UP * pv.y * absf(pv.y) * 0.5 * RHO * 0.9 * area * 0.35
			drag_force += drag.length()
			state.apply_force(Vector3.UP * lift + drag + vertical, p - centre)
		submerged = sub_total / HULL_POINTS.size()
	else:
		submerged = 0.0
	# Cabin slowly fills while the hull is under water; drains on land.
	if submerged > 0.45:
		leak = minf(1.0, leak + dt / 12.0)
	else:
		leak = maxf(0.0, leak - dt / 14.0)
	# Engine intake sits high in the engine bay.
	var intake := xf * Vector3(0.0, size.y * 0.35, -size.z * 0.36)
	if level != -INF and intake.y < level:
		flooded += dt
		if flooded > 1.3:
			engine_dead = true
	else:
		flooded = maxf(0.0, flooded - dt * 0.5)
		if engine_dead and flooded <= 0.0 and level == -INF or (engine_dead and water_at_car < 0.25 and flooded < 0.2):
			engine_dead = false

	# Splash on entry: vertical speed into the water.
	var wet := submerged > 0.02 or wheel_water[0] + wheel_water[1] > 0.1
	if wet and not _was_wet:
		splash_event = maxf(splash_event, v.length())
		entry_speed = v.length()
	_was_wet = wet
	splash_event = maxf(0.0, splash_event - dt * 30.0)

	# Air time, lean control and landing strength.
	if car.grounded_wheels == 0 and not car.flying:
		airborne += dt
		air_peak = maxf(air_peak, centre.y - course.height_at(centre.x, centre.z))
		# Wheel reaction: spinning the wheels up lifts the nose, braking them
		# drops it (as in a real car). Light damping keeps rotations readable.
		var lean := (car._throttle_input * 0.55 - car._brake_input) * air_control
		var inertia := state.inverse_inertia_tensor.inverse()
		var spin := state.angular_velocity
		var pitch_rate := spin.dot(basis.x)
		var torque := basis.x * (lean * 1.8 - pitch_rate * 0.35)
		torque += basis.z * (car._steer_input * 0.9 * air_control - spin.dot(basis.z) * 0.4)
		state.apply_torque(inertia * torque)
	else:
		if airborne > 0.35:
			last_landing = absf(_prev_vy)
			landing_event = last_landing
		airborne = 0.0
		air_peak = 0.0
	landing_event = maxf(0.0, landing_event - dt * 20.0)
	_prev_vy = v.y

	# Belly on the ground: the hull scrapes the mud top.
	belly = 0.0
	for i in state.get_contact_count():
		var obj := state.get_contact_collider_object(i)
		if obj is CollisionObject3D and ((obj as CollisionObject3D).collision_layer & 1) != 0:
			belly += 1.0
		if obj != null and obj.has_method("vehicle_hit"):
			var n := state.get_contact_local_normal(i)
			var p := state.get_contact_local_position(i)
			var other := state.get_contact_collider_velocity_at_position(i)
			var vin := _prev_v if _prev_v.length_squared() > v.length_squared() else v
			var rel := vin + state.angular_velocity.cross(p - com) - other
			obj.vehicle_hit(car, p, n, rel)

	# Stuck: pushing hard, barely moving, wheels spinning.
	var spinning := 0.0
	for w in car.wheels:
		spinning += w.spin
	if car.accelerating > 0.5 and car.speed < 0.7 and spinning > 1.2:
		stuck += dt
	else:
		stuck = maxf(0.0, stuck - dt * 2.0)

	_prev_v = v
	_kick_tick += 1
	if _kick_tick % 3 == 0:
		_kick_debris(state)
	_press_crops(state)


## Small loose stones and debris near a rolling tyre get shoved aside; the car
## feels a little jolt.
func _kick_debris(state: PhysicsDirectBodyState3D) -> void:
	var space := state.get_space_state()
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		if not w.grounded:
			continue
		_kick_query.transform = Transform3D(Basis.IDENTITY, w.point + w.normal * car.tune.wheel_radius * 0.7)
		var found := space.intersect_shape(_kick_query, 4)
		for f in found:
			var rb := f["collider"] as RigidBody3D
			if rb == null or rb.freeze:
				continue
			var away := (rb.global_position - w.point)
			away.y = 0.0
			var vel := car.linear_velocity
			var push := (away.normalized() * 0.6 + vel.normalized() * 0.5 + Vector3.UP * 0.35) * minf(vel.length() + w.spin * 6.0, 14.0)
			rb.apply_central_impulse(push * rb.mass * 0.35)
			rb.apply_torque_impulse(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * rb.mass * 0.4)
			state.apply_impulse(w.normal * minf(rb.mass, 30.0) * 0.6, w.point - state.transform.origin)
			rock_kicks += 1


func _press_crops(state: PhysicsDirectBodyState3D) -> void:
	var xf := state.transform
	if course.crush == null or not course.crush.rect.grow(4.0).has_point(Vector2(xf.origin.x, xf.origin.z)):
		crop_fresh = 0.0
		return
	var v := state.linear_velocity
	var push := Vector2(v.x, v.z)
	var fresh := 0.0
	var size := car.tune.body_size
	# Bumper sweeps a band in front, wheels flatten their tracks.
	for sx in [-0.42, 0.0, 0.42]:
		var p := xf * Vector3(sx * size.x, 0.0, -size.z * 0.5)
		fresh += course.crush.press(p.x, p.z, 0.9, clampf(car.speed * 0.25, 0.0, 0.75), push)
	for w in car.wheels:
		if w.grounded:
			fresh += course.crush.press(w.point.x, w.point.z, 0.55, 1.0, push)
	crop_fresh = fresh
