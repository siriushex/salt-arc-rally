class_name RallyVehicle
extends RigidBody3D

## Admin overrides (dev menu): flight on any car, flight with cargo on the roof.
static var dev_fly_any := false
static var dev_fly_loaded := false
var tune: RallyTuning = preload("res://src/rally_setup.tres")
var impact := RallyImpact.new()
var payload_kg := 0.0
var mounts: Array[Vector3] = []
var flying := false
var landing := false
var reserve := 1.0
var altitude := 0.0
var climb := 0.0
var _target_height := 0.0
var _vertical_command := 0.0
## Proving-ground layer (src/proving/offroad_physics.gd). Null in the main game.
var offroad: OffroadPhysics

class WheelContact:
	var grounded: bool = false
	var point: Vector3
	var normal: Vector3 = Vector3.UP
	var length: float = 0.0
	var roll: float = 0.0
	var slide: float = 0.0
	var load_n := 0.0
	var spin := 0.0
	var sink := 0.0
	var softness := 0.0
	var packed_sand := 0.0
	var lateral_force := 0.0
	var steer := 0.0
	var depth := 0.
	var friction := -1.
	var surface: RallyCourse.Surface = RallyCourse.Surface.SAND

var course: RallyCourse
var wheels: Array[WheelContact] = []
var speed: float = 0.0
var forward_speed: float = 0.0
var slip_angle: float = 0.0
var steer_angle: float = 0.0
var grounded_wheels: int = 0
var boost_charge: float = 1.0
var boosting: bool = false
var braking: bool = false
var accelerating: float = 0.0
var handbrake_on: bool = false

var _steer_input: float = 0.0
var _throttle_input: float = 0.0
var _brake_input: float = 0.0
var _boost_input: bool = false
var _hop_window: float = 0.0
var _hop_cooldown: float = 0.0
var _reverse_wait: float = 0.0
var _reversing: bool = false
var _boost_locked: bool = false
var _reset_pending: bool = false
var _reset_transform: Transform3D
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	mass = tune.mass_kg
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.10, 0.03)
	linear_damp = 0.03
	angular_damp = 0.65
	can_sleep = false
	continuous_cd = true
	collision_layer = 2
	collision_mask = 7
	contact_monitor = true
	max_contacts_reported = 48
	var material := PhysicsMaterial.new()
	material.friction = 0.28
	material.bounce = 0.12
	physics_material_override = material
	_add_shell(tune.body_size, Vector3(0.0, 0.025, 0.04))
	_add_shell(tune.roof_size, tune.roof_center)
	_ray.collision_mask = 1
	_ray.exclude = [get_rid()]
	for axle in [-0.5, 0.5]:
		for side in [-0.5, 0.5]:
			mounts.append(Vector3(side * tune.track_width, 0.045, axle * tune.wheelbase - (0.0 if tune.electric else 0.005)))
			# Narrow shoulder colliders expose the hub to side impacts. Suspension
			# and tyre forces still use the four road probes.
			var hub := mounts[-1]
			_add_shell(Vector3(.29,tune.wheel_radius*.78,tune.wheel_radius*1.46),Vector3(hub.x,-.145,hub.z))
			var wheel := WheelContact.new()
			wheel.length = tune.suspension_rest
			wheels.append(wheel)


func set_payload(kg: float) -> void:
	payload_kg = maxf(0.0,kg)
	mass = tune.mass_kg + payload_kg
	var ratio := payload_kg / mass
	center_of_mass = Vector3(0,tune.com_y+ratio*0.67,0.03+ratio*1.24)


func _stabilizer(state: PhysicsDirectBodyState3D) -> void:
	for axle in [0,2]:
		var left := wheels[axle]
		var right := wheels[axle+1]
		if left.grounded and right.grounded:
			var force := clampf((right.length-left.length)*tune.anti_roll,-0.35*right.load_n,0.35*left.load_n)
			var frame := state.transform.basis
			state.apply_force(frame.y*force,frame*mounts[axle])
			state.apply_force(-frame.y*force,frame*mounts[axle+1])


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		state.transform = _reset_transform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_reset_pending = false
		speed = 0.0
		forward_speed = 0.0
		slip_angle = 0.0
		grounded_wheels = 0
		for wheel in wheels:
			wheel.grounded = false
			wheel.lateral_force = 0.0
			wheel.spin = 0.0
			wheel.sink = 0.0
			wheel.slide = 0.0
			wheel.load_n = 0.0
		return

	impact.contacts(self,state)
	var dt: float = state.step
	var basis: Basis = state.transform.basis
	var flat_velocity := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
	speed = flat_velocity.length()
	forward_speed = state.linear_velocity.dot(-basis.z)
	slip_angle = atan2(state.linear_velocity.dot(basis.x), maxf(2.0, absf(forward_speed)))
	var steer_limit: float = lerpf(
		tune.steering_low_speed, tune.steering_high_speed, smoothstep(3.0, 24.0, speed)
	)
	steer_angle = move_toward(
		steer_angle, -_steer_input * deg_to_rad(steer_limit)*impact.steering, dt * tune.steering_rate
	)
	_update_pedals(dt)
	var motor: float = _motor_force()*impact.power
	var contacts: int = 0
	if offroad != null:
		motor = offroad.pre_step(state, motor)
		for index in mounts.size():
			if offroad.solve_wheel(state, index, motor):
				contacts += 1
	else:
		for index in mounts.size():
			if _solve_wheel(state, index, motor):
				contacts += 1
	grounded_wheels = contacts
	_stabilizer(state)
	if offroad != null:
		offroad.body(state)
	if can_fly():
		var p := state.transform.origin
		var terrain := course.height_at(p.x, p.z)
		altitude = maxf(0.0, p.y - maxf(0.0, terrain) - tune.ride_height())
		if flying:
			_fly(state, flat_velocity)
		elif contacts >= 2:
			reserve = minf(1.0, reserve + dt / 9.0)
	if tune.electric and contacts >= 3 and not flying and speed < 0.22 and _throttle_input == 0.0 and _brake_input == 0.0:
		# Auto hold on an incline. Keep vertical suspension motion and contact response.
		if basis.y.y > 0.90 and not handbrake_on:
			state.linear_velocity -= flat_velocity
		else:
			state.apply_central_force(-flat_velocity * mass * 17.0)
	_assist_countersteer(state)

	state.apply_central_force(-flat_velocity * (13.5 + tune.air_drag * speed))
	if offroad == null and not course is AlpineCourse and course.surface_at(state.transform.origin) == RallyCourse.Surface.WATER and contacts > 0:
		var depth: float = RallyCourse.shore_z(state.transform.origin.x) - state.transform.origin.z
		state.apply_central_force(-flat_velocity * lerpf(330.0, 2030.0, smoothstep(0.0, 5.1, depth)))

	_hop_cooldown = maxf(0.0, _hop_cooldown - dt)
	if _hop_window > 0.0 and _hop_cooldown == 0.0 and contacts >= 2 and basis.y.y > 0.58:
		var launch: Vector3 = (Vector3.UP + basis.y * 0.35).normalized()
		state.apply_central_impulse(launch * mass * tune.hop_speed)
		_hop_cooldown = 0.95
		_hop_window = 0.0
	_hop_window = maxf(0.0, _hop_window - dt)
	if contacts == 0 and not flying:
		state.apply_torque(Vector3.UP * _steer_input * -310.0)


func drive(
	steering: float, throttle: float, brake: float, handbrake: bool, boost: bool, hop: bool
) -> void:
	_steer_input = clampf(steering, -1.0, 1.0)
	_throttle_input = clampf(throttle, 0.0, 1.0)
	_brake_input = clampf(brake, 0.0, 1.0)
	handbrake_on = handbrake
	_boost_input = boost
	if hop and not flying:
		_hop_window = 0.15


func reset_to(location: Transform3D, refill: bool = false) -> void:
	flying = false
	landing = false
	altitude = 0.0
	impact.reset_contacts(.5)
	_reset_transform = location
	_reset_pending = true
	steer_angle = 0.0
	_reversing = false
	_reverse_wait = 0.0
	_hop_window = 0.0
	_hop_cooldown = 0.4
	if refill:
		reserve = 1.0
		boost_charge = 1.0
		_boost_locked = false


func _add_shell(size: Vector3, offset: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shell := CollisionShape3D.new()
	shell.shape = box
	shell.position = offset
	add_child(shell)


func _assist_countersteer(state: PhysicsDirectBodyState3D) -> void:
	# Keep the slide under driver control. Only assist while the front wheels
	# are being steered toward the actual direction of travel.
	var counter: float = _steer_input * slip_angle
	if handbrake_on or grounded_wheels < 2 or forward_speed < 3.0 or counter < 0.02:
		return
	var up: Vector3 = state.transform.basis.y
	var goal: float = clampf(-slip_angle * 2.2, -1.4, 1.4)
	var spin: float = state.angular_velocity.dot(up)
	var strength: float = smoothstep(0.02, 0.21, counter)
	var torque: float = clampf((goal - spin) * 2250.0, -3150.0, 3150.0)
	state.apply_torque(up * (torque * strength * tune.yaw_assist * mass / 1120.0))


func _update_pedals(dt: float) -> void:
	if _brake_input > 0.05 and _throttle_input < 0.05 and forward_speed < 0.8:
		_reverse_wait += dt
		_reversing = _reverse_wait > 0.16
	else:
		_reverse_wait = 0.0
		_reversing = false
	braking = (_brake_input > 0.05 and not _reversing) or handbrake_on
	accelerating = _brake_input * 0.65 if _reversing else _throttle_input
	boosting = (
		_boost_input and _throttle_input > 0.1 and _brake_input < 0.1
		and not flying and not _boost_locked and boost_charge > 0.0 and grounded_wheels >= 2
	)
	if boosting:
		boost_charge = maxf(0.0, boost_charge - dt * tune.boost_drain)
		_boost_locked = boost_charge == 0.0
	elif not _boost_input:
		boost_charge = minf(1.0, boost_charge + dt * tune.recharge)
		if boost_charge >= 0.23:
			_boost_locked = false


func _motor_force() -> float:
	if _reversing:
		var taper: float = 1.0 - smoothstep(4.0, tune.reverse_speed, -forward_speed)
		return -tune.engine_force * 0.55 * _brake_input * taper
	var cap: float = (tune.boost_speed if boosting else tune.top_speed)*impact.limit
	var acceleration: float = tune.engine_force + (tune.boost_force if boosting else 0.0)
	return _throttle_input * acceleration * (1.0 - smoothstep(cap * 0.64, cap, forward_speed))


func _solve_wheel(state: PhysicsDirectBodyState3D, index: int, motor: float) -> bool:
	var wheel: WheelContact = wheels[index]
	var basis: Basis = state.transform.basis
	var mount: Vector3 = state.transform * mounts[index]
	var reach: float = tune.suspension_rest + tune.suspension_travel + tune.wheel_radius
	_ray.from = mount + basis.y * 0.12
	_ray.to = mount - basis.y * reach
	var hit: Dictionary = state.get_space_state().intersect_ray(_ray)
	wheel.grounded = not hit.is_empty()
	if not wheel.grounded:
		impact.wheel(self,index,wheel,0.,state.step)
		wheel.length = tune.suspension_rest + tune.suspension_travel
		wheel.slide = 0.0
		wheel.load_n = 0.0
		wheel.lateral_force = 0.0
		wheel.spin *= 0.97
		wheel.sink = move_toward(wheel.sink,0.0,state.step*0.45)
		wheel.roll *= 0.995
		return false

	wheel.point = hit["position"]
	wheel.normal = hit["normal"]
	wheel.surface = course.surface_at(wheel.point)
	if course is AlpineCourse:
		var valley := course as AlpineCourse
		var bank := valley.locate(Vector2(wheel.point.x,wheel.point.z))
		var immersion := valley.depth_at(bank)
		wheel.depth = immersion if immersion>(.015 if wheel.depth>0. else .03) else 0.
		if wheel.surface==RallyCourse.Surface.WATER and wheel.depth==0.:
			wheel.surface=RallyCourse.Surface.WET_SAND
	wheel.length = maxf(0.055, (mount - wheel.point).dot(basis.y) - tune.wheel_radius)
	var offset: Vector3 = wheel.point - state.transform.origin
	var at_patch: Vector3 = state.linear_velocity + state.angular_velocity.cross(
		offset - basis * center_of_mass
	)
	var sand := wheel.surface == RallyCourse.Surface.SAND
	var mud := wheel.surface == RallyCourse.Surface.MUD
	var pressure := clampf(wheel.load_n / (tune.mass_kg*2.45),0.0,2.1)
	var loose := 0.64+0.21*sin(wheel.point.x*0.5+wheel.point.z*0.27)+0.15*cos(wheel.point.z*1.4)
	wheel.packed_sand = 0.0
	if sand:
		var cell := Vector2i(floori(wheel.point.x*2.5),floori(wheel.point.z*2.5))
		var work := minf(.55,speed*state.step*tune.compaction_gain*pressure)
		wheel.packed_sand = course.compaction(cell,work)
		loose *= (1.0-0.56*wheel.packed_sand)
	wheel.softness = loose if sand else (1.0 if mud else 0.0)
	var depth := wheel.softness * tune.sand_depth * (1.42 if mud else 1.0)
	depth *= (0.36*pressure + 0.65*wheel.spin + 0.26*wheel.slide) / (1.0+speed*0.032)
	wheel.sink = lerpf(wheel.sink,depth,1.0-exp(-state.step*7.0))
	wheel.length += wheel.sink
	var compression: float = tune.suspension_rest - wheel.length
	var vertical := at_patch.dot(wheel.normal)
	impact.wheel(self,index,wheel,vertical,state.step)
	var damping := tune.damper_rate * (tune.rebound_ratio if vertical > 0.0 else 1.0)
	var bump_stop := maxf(0,compression-tune.suspension_rest*0.65)
	var load: float = clampf(
		(compression + bump_stop * 2.1) * tune.spring_rate - vertical * damping,
		0.0, mass * 10.0
	)
	wheel.load_n = load
	var front_wheel: bool = index < 2
	var tread_forward: Vector3 = -basis.z
	if front_wheel:
		wheel.steer = steer_angle
		if absf(steer_angle)>.001:
			var radius := tune.wheelbase / tan(absf(steer_angle))
			var ackermann := signf(steer_angle) * atan2(tune.wheelbase,radius+signf(steer_angle)*mounts[index].x)
			wheel.steer = lerpf(steer_angle,ackermann,tune.steering_geometry)
		tread_forward = tread_forward.rotated(basis.y, wheel.steer)
	tread_forward = tread_forward.slide(wheel.normal).normalized()
	var tread_right: Vector3 = tread_forward.cross(wheel.normal)
	var along: float = at_patch.dot(tread_forward)
	var across: float = at_patch.dot(tread_right)
	var grip: float = _grip(wheel.surface)
	if course is AlpineCourse:
		wheel.friction = grip if wheel.friction<0. else lerpf(wheel.friction,grip,1.-exp(-state.step*14.))
		grip=wheel.friction
		if wheel.depth>0.:
			var valley := course as AlpineCourse
			var flow := Vector3.RIGHT*valley.flow*1.85 if valley.leg==2 else Vector3.ZERO
			var rel := (at_patch-flow).slide(Vector3.UP)
			state.apply_force(-rel*rel.length()*minf(wheel.depth,.85)*valley.drag*26.,offset)
	grip *= clampf(1.0-0.048*(pressure-1.0),0.87,1.06)
	grip *= 1.0+wheel.packed_sand*.061-wheel.softness*wheel.spin*0.115*tune.spin_response
	var locked: bool = handbrake_on and not front_wheel
	var brake_strength: float = 0.0 if _reversing else _brake_input
	var slip: float = atan2(absf(across), maxf(2.5, absf(along)))
	var sliding_grip: float = 0.66 if wheel.surface == RallyCourse.Surface.ASPHALT else 0.76
	var corner_grip: float = grip * lerpf(1.0, sliding_grip, smoothstep(0.14, 0.60, slip))
	corner_grip *= 1.0 if front_wheel else tune.rear_grip*impact.rear
	if locked:
		corner_grip *= tune.handbrake_grip
	var side_force: float = -tanh(across / (0.74 + absf(along) * 0.12)) * corner_grip * load
	var response := 1.0-exp(-maxf(4.0,absf(along))*state.step/tune.tyre_relaxation)
	wheel.lateral_force = lerpf(wheel.lateral_force,side_force,response)
	side_force = wheel.lateral_force
	var drive_force: float = motor * 0.5 * (tune.front_drive_share if front_wheel else 1.0 - tune.front_drive_share)
	if locked:
		drive_force = 0.0
	elif not front_wheel:
		# As the rear tyres slide, leave more of their traction for cornering.
		drive_force *= lerpf(1.0, 0.43, smoothstep(0.14, 0.54, slip))
	var brake_force: float = tune.brake_force * brake_strength * 0.5 * (tune.brake_bias if front_wheel else 1.0-tune.brake_bias)
	if locked:
		brake_force = maxf(brake_force, load * grip * 0.47)
	if _throttle_input < 0.01 and _brake_input < 0.01 and speed < 0.75:
		brake_force += load * 0.69
	var resistance := 0.019
	match wheel.surface:
		RallyCourse.Surface.SAND:
			resistance = tune.sand_resistance*(0.68+0.49*loose) + wheel.sink*0.79
		RallyCourse.Surface.GRASS:
			resistance = 0.071
		RallyCourse.Surface.CORN:
			resistance = tune.field_resistance + speed*0.015
		RallyCourse.Surface.DIRT:
			resistance = 0.052
		RallyCourse.Surface.MUD:
			resistance = tune.mud_resistance + wheel.sink*1.6 + speed*0.009
		RallyCourse.Surface.WET_SAND:
			resistance = 0.031
		RallyCourse.Surface.SNOW:
			resistance = .062
	var roll_resistance := load * resistance
	var end_force: float = drive_force - tanh(along * 2.1) * (brake_force + roll_resistance)
	var tyre: Vector2 = Vector2(end_force, side_force).limit_length(grip * load)
	state.apply_force(
		wheel.normal * load + tread_forward * tyre.x + tread_right * tyre.y, offset
	)
	var demand := absf(drive_force) / maxf(100.0,grip*load)
	var spinning := clampf((demand-0.72)*0.78 + wheel.softness*0.13*accelerating,0,1)
	wheel.spin = lerpf(wheel.spin,spinning,1.0-exp(-state.step*12.0))
	var belt_speed := along + signf(drive_force)*wheel.spin*9.0*tune.spin_response
	wheel.roll = 0.0 if locked else belt_speed / tune.wheel_radius
	wheel.slide = clampf(absf(across) / 7.0 + (0.65 if locked and absf(along) > 2.0 else 0.0), 0.0, 1.0)
	return true


func _grip(surface: RallyCourse.Surface) -> float:
	match surface:
		RallyCourse.Surface.SNOW:
			return .54
		RallyCourse.Surface.GRASS:
			return tune.grass_grip
		RallyCourse.Surface.DIRT:
			return tune.dirt_grip
		RallyCourse.Surface.MUD:
			return tune.mud_grip
		RallyCourse.Surface.CORN:
			return tune.corn_grip
		RallyCourse.Surface.WET_SAND:
			return tune.wet_sand_grip
		RallyCourse.Surface.WATER:
			return tune.water_grip
		RallyCourse.Surface.ASPHALT:
			return tune.asphalt_grip
		_:
			return tune.sand_grip


func can_fly() -> bool:
	return tune.flight_capable or dev_fly_any


func toggle_flight() -> void:
	if not can_fly() or global_basis.y.y < 0.55 or (payload_kg>0. and not dev_fly_loaded) or impact.wrecked:
		return
	if flying:
		landing = true
	elif reserve >= 0.2:
		flying = true
		landing = false
		_hop_window = 0.0
		_vertical_command = 0.0
		_target_height = maxf(altitude, 3.5)


func _fly(state: PhysicsDirectBodyState3D, horizontal: Vector3) -> void:
	var dt := state.step
	var frame := state.transform.basis
	var vertical_speed := state.linear_velocity.y
	reserve = maxf(0.0, reserve - dt * (1.0 + 0.22 * absf(climb) + 0.12 * accelerating) / tune.flight_duration)
	landing = landing or reserve <= 0.0
	if landing:
		_target_height = move_toward(minf(_target_height, altitude), -0.55, dt * 2.9)
		if grounded_wheels >= 2 or altitude < 0.09:
			flying = false
			landing = false
			return
	else:
		if not is_zero_approx(climb) or not is_zero_approx(_vertical_command):
			_target_height = clampf(altitude + vertical_speed * 0.14, 0.75, tune.flight_limit)
		_vertical_command = clampf(climb, -1.0, 1.0)
	# Pilot commands set vertical speed directly. Releasing the control catches
	# the current height with a small allowance for momentum.
	var target_v := clampf((_target_height - altitude) * 2.7, -3.5, 5.4)
	if not landing and not is_zero_approx(_vertical_command):
		target_v = clampf(_vertical_command * tune.flight_rate, (0.75 - altitude) * 3.2, (tune.flight_limit - altitude) * 3.2)
	var lift := clampf((target_v - vertical_speed) * 5.6 + 9.81, 0.0, 24.0)
	var forward := (-frame.z).slide(Vector3.UP).normalized()
	var right := forward.cross(Vector3.UP)
	var thrust := _throttle_input * tune.flight_acceleration * impact.power - _brake_input * 9.0
	var drag := 0.075 + horizontal.length() * 0.0065
	var impulse := Vector3.UP * lift + forward * thrust - horizontal * drag
	impulse -= right * horizontal.dot(right) * 1.55
	state.apply_central_force(impulse * mass)
	var up := (Vector3.UP + forward * thrust * 0.010 + right * _steer_input * 0.21).normalized()
	var spin := state.angular_velocity
	var tilt := frame.y.cross(up) * 29.0 - spin.slide(Vector3.UP) * 8.0
	var yaw := Vector3.UP * (-_steer_input * 1.65 - spin.y) * 6.0
	state.apply_torque(state.inverse_inertia_tensor.inverse() * (tilt + yaw))
