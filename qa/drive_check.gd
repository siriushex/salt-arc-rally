extends SceneTree
## Integration checks using the normal game scene, physics engine and mapped controls.

const GAME: PackedScene = preload("res://main.tscn")
const FRAMES_PER_SECOND: int = 120
const PEDALS: Array[StringName] = [
	&"throttle", &"brake", &"steer_left", &"steer_right", &"handbrake", &"boost",
]

var game: SaltArcRally
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = GAME.instantiate() as SaltArcRally
	var test_dir: String = OS.get_environment("RALLY_TEST_DIR")
	if test_dir.is_empty() or not DirAccess.dir_exists_absolute(test_dir):
		push_error("Set RALLY_TEST_DIR to an existing scratch directory.")
		quit(2)
		return
	game.record_path = test_dir.path_join("check-records-%d.cfg" % OS.get_process_id())
	game.vehicle_index = 0
	game.start_city = false
	root.add_child(game)
	await _step(60)
	_check("start rests on four tyres", game.car.grounded_wheels == 4, game.car.grounded_wheels)

	await _speed_and_brakes()
	await _drift_and_jump()
	await _shore()
	await _touch_controls()
	await _complete_course()
	_key(KEY_C)
	await _step(4)
	_check("cockpit via C", game.camera.cockpit and game.camera.current, game.camera.fov)
	_key(KEY_TAB)
	await _step(60)
	_check("terminal via Tab preserves cockpit", game.course.night and game.camera.cockpit, game.course.title)
	await _collision()
	await _complete_course()
	_key(KEY_ENTER)
	await _step(45)
	_check("restart clears run and retains best", game.next_gate == 0 and not game.finished and game.hud.best > 0.0, game.hud.best)
	var records := ConfigFile.new()
	_check(
		"both personal bests persisted",
		records.load(game.record_path) == OK and records.has_section("coast") and records.has_section("dock"),
		records.get_sections()
	)
	await _teslas()
	print("RALLY QA  failures=", failures)
	quit(1 if failures > 0 else 0)


func _speed_and_brakes() -> void:
	await _place(Vector2(-121, -52), Vector3.RIGHT)
	Input.action_press(&"throttle")
	await _hold_lane(785, -51.0)
	var regular: float = game.car.speed * 3.6
	_check("sand top speed within reference range", regular >= 75.0 and regular <= 94.0, snappedf(regular, 0.1))
	_check("tyre marks and sand plume follow rolling wheels", game.tyres.marks_written > 110 and game.tyres.puffs_emitted > 25,
		[game.tyres.marks_written, game.tyres.puffs_emitted])
	Input.action_press(&"boost")
	await _hold_lane(210, -51.0)
	var nitro: float = game.car.speed * 3.6
	_check("boost adds speed and drains charge", nitro > regular + 12.0 and game.car.boost_charge < 0.60,
		[snappedf(nitro, 0.1), snappedf(game.car.boost_charge, 0.01)])
	_release()
	Input.action_press(&"brake")
	await _step(620)
	_check("brake transitions into reverse", game.car.forward_speed < -2.0, snappedf(game.car.forward_speed * 3.6, 0.1))
	_release()
	await _step(55)
	_check("nitro recharges after release", game.car.boost_charge > 0.83, snappedf(game.car.boost_charge, 0.01))


func _drift_and_jump() -> void:
	var turning: float = await _steer_sample(false)
	var drifting: float = await _steer_sample(true)
	_check("handbrake produces greater lateral slip", drifting > 17.0 and drifting > turning + 5.0,
		[snappedf(turning, 0.1), snappedf(drifting, 0.1)])
	Input.action_release(&"steer_right")
	Input.action_release(&"handbrake")
	Input.action_press(&"throttle", 0.35)
	for _sample in 230:
		var steer: float = clampf(game.car.slip_angle * 1.9, -0.84, 0.84)
		Input.action_press(&"steer_left", maxf(0.0, -steer))
		Input.action_press(&"steer_right", maxf(0.0, steer))
		await physics_frame
	_check("countersteering settles the slide after release", absf(game.car.slip_angle) < 0.23,
		snappedf(rad_to_deg(game.car.slip_angle), 0.1))
	await _place(Vector2(-60, -49), Vector3.RIGHT)
	_key(KEY_Q)
	var origin: float = game.car.position.y
	var height: float = 0.0
	var flying: int = 0
	for _sample in 174:
		await physics_frame
		height = maxf(height, game.car.position.y - origin)
		if game.car.grounded_wheels == 0:
			flying += 1
	_check("Q lifts the rigid body and it lands", height > 0.52 and flying > 16 and game.car.grounded_wheels >= 3,
		[snappedf(height, 0.01), flying, game.car.grounded_wheels])


func _shore() -> void:
	var x: float = -23.0
	var waterline: float = RallyCourse.shore_z(x)
	await _place(Vector2(x, waterline + 15.0), Vector3.FORWARD)
	var tows: int = game.recoveries
	var saw_water: bool = false
	var entry: float = 0.0
	var deep: float = 0.0
	Input.action_press(&"throttle")
	for _sample in 790:
		await physics_frame
		if not saw_water and game.course.surface_at(game.car.position) == RallyCourse.Surface.WATER:
			saw_water = true
			entry = game.car.speed
		if saw_water and game.car.position.z < waterline - 4.0 and deep == 0.0:
			deep = game.car.speed
		if game.recoveries > tows:
			break
	_release()
	await _step(90)
	_check("shallow water slows the vehicle", saw_water and deep > 0.0 and deep < entry * 0.84,
		[snappedf(entry * 3.6, 0.1), snappedf(deep * 3.6, 0.1)])
	_check("deeper water triggers recovery", game.recoveries == tows + 1 and game.car.grounded_wheels == 4,
		[game.recoveries - tows, game.car.grounded_wheels])


func _touch_controls() -> void:
	_key(KEY_T)
	await _step(3)
	var display: Vector2 = root.get_visible_rect().size
	_finger(0, Vector2(198, display.y - 63), true)
	_finger(1, Vector2(display.x - 71, display.y - 64), true)
	await _step(45)
	_check("multitouch steers and accelerates independently",
		game.hud.touch_throttle() == 1.0 and game.hud.touch_steer > 0.3 and game.car.speed > 0.85,
		[game.hud.touch_steer, game.hud.touch_throttle(), snappedf(game.car.speed, 0.01)])
	_finger(0, Vector2(198, display.y - 63), false)
	await _step(2)
	_check("touch steering centers while gas stays held", game.hud.touch_steer == 0.0 and game.hud.touch_throttle() == 1.0,
		[game.hud.touch_steer, game.hud.touch_throttle()])
	_finger(1, Vector2(display.x - 71, display.y - 64), false)
	_key(KEY_T)
	await _step(3)


func _collision() -> void:
	await _place(Vector2(-45, 4), Vector3.LEFT)
	var hits: Array[int] = [0]
	game.car.body_entered.connect(func(obstacle: Node) -> void:
		if obstacle is CollisionObject3D and obstacle.collision_layer == 4:
			hits[0] += 1
	)
	Input.action_press(&"throttle")
	await _step(440)
	_check("solid dock barrier arrests the chassis", hits[0] > 0 and game.car.position.x > -54.0 and game.car.speed < 2.0,
		[hits[0], snappedf(game.car.position.x, 0.1), snappedf(game.car.speed, 0.1)])
	_release()


func _complete_course() -> void:
	_key(KEY_ENTER)
	await _step(70)
	var seen: int = game.next_gate
	for step in FRAMES_PER_SECOND * 104:
		if game.finished:
			break
		var index: int = game.next_gate
		if index != seen:
			print("GATE ", game.course.key, " ", index, " at ", snappedf(game.elapsed, 0.1))
			seen = index
		if step % 4 == 0:
			_pilot(index)
		await physics_frame
	_release()
	_check("full ordered circuit " + game.course.key,
		game.finished and game.elapsed > 14.0 and game.recoveries == 0,
		[game.next_gate, snappedf(game.elapsed, 0.01), game.recoveries, game.car.position])


func _pilot(index: int) -> void:
	var at := Vector2(game.car.position.x, game.car.position.z)
	var gate: Vector2 = game.course.gates[index]
	var forward: Vector2 = game.course.gate_direction(index)
	var past: float = (at - gate).dot(forward)
	var look: Vector2 = gate + forward * 2.8
	if past > 0.02:
		look = gate - forward * 8.0
	var face := Vector2(-game.car.basis.z.x, -game.car.basis.z.z)
	var aim: float = face.angle_to(look - at)
	var steering: float = clampf(aim * 2.8 + game.car.angular_velocity.y * 0.035, -1.0, 1.0)
	var cruise: float = 12.5 if not game.course.night else 10.6
	var target: float = lerpf(cruise, 4.5, smoothstep(0.10, 0.85, absf(aim)))
	var gas: float = clampf((target - game.car.speed) * 0.50, 0.0, 1.0)
	var brake: float = clampf((game.car.speed - target - 0.45) * 0.48, 0.0, 1.0)
	Input.action_press(&"steer_left", maxf(0.0, -steering))
	Input.action_press(&"steer_right", maxf(0.0, steering))
	Input.action_press(&"throttle", gas)
	Input.action_press(&"brake", brake)


func _steer_sample(handbrake: bool) -> float:
	await _place(Vector2(-88, -48), Vector3.RIGHT)
	Input.action_press(&"throttle")
	await _step(370)
	Input.action_press(&"steer_right", 0.72)
	if handbrake:
		Input.action_press(&"handbrake")
	var maximum: float = 0.0
	for _sample in 82:
		await physics_frame
		maximum = maxf(maximum, absf(rad_to_deg(game.car.slip_angle)))
	return maximum


func _hold_lane(frames: int, lane: float) -> void:
	for index in frames:
		if index % 4 == 0:
			var heading := Vector2(-game.car.basis.z.x, -game.car.basis.z.z)
			var steering: float = clampf(heading.angle_to(Vector2(15.0, lane - game.car.position.z)) * 2.0, -0.35, 0.35)
			Input.action_press(&"steer_left", maxf(0.0, -steering))
			Input.action_press(&"steer_right", maxf(0.0, steering))
		await physics_frame


func _place(point: Vector2, direction: Vector3) -> void:
	_release()
	var origin := Vector3(point.x, game.course.height_at(point.x, point.y) + 0.79, point.y)
	game.car.reset_to(Transform3D(Basis.looking_at(direction), origin), true)
	game.tyres.break_tracks()
	await _step(75)


func _step(frames: int) -> void:
	for _index in frames:
		await physics_frame


func _release() -> void:
	for action in PEDALS:
		Input.action_release(action)


func _key(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _finger(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _check(label: String, passed: bool, result: Variant) -> void:
	if not passed:
		failures += 1
	print("PASS " if passed else "FAIL ", label, " / ", result)

func _teslas() -> void:
	_release()
	_key(KEY_2)
	await _step(115)
	_check("Rocket on four wheels with separate time", game.car.tune.flight_capable and game.car.grounded_wheels == 4 and game.hud.best == 0, game.car.position)
	_key(KEY_P)
	await _step(3)
	_check("hide HUD for clear camera", not game.hud.visible, game.hud.visible)
	_key(KEY_P)
	_key(KEY_F)
	await _step(190)
	_check("Rocket takeoff and hover", game.car.flying and game.car.altitude > 3.0 and game.car.grounded_wheels == 0, game.car.altitude)
	Input.action_press(&"hop")
	await _step(120)
	Input.action_release(&"hop")
	_check("climb under pilot control", game.car.altitude > 5.1, game.car.altitude)
	var climb_height := game.car.altitude
	Input.action_press(&"descend")
	Input.action_press(&"throttle")
	Input.action_press(&"steer_right", 0.55)
	await _step(95)
	_check("lift reverses into a downward velocity", game.car.linear_velocity.y < -2.0, game.car.linear_velocity.y)
	_release()
	# Allow for the upward momentum and the free-fall acceleration limit.
	await _step(69)
	Input.action_release(&"descend")
	await _step(45)
	_check("air yaw, thrust, descent", game.car.speed > 3.0 and game.car.altitude < climb_height - 1.75 and game.car.altitude < 5.3 and game.car.basis.z.x < -0.2, [game.car.speed, game.car.altitude, game.car.basis.z.x])
	_key(KEY_F)
	await _step(425)
	_check("manual landing", not game.car.flying and game.car.grounded_wheels == 4 and game.recoveries == 0, [game.car.altitude,game.car.grounded_wheels])
	_key(KEY_ENTER)
	await _step(100)
	_key(KEY_F)
	await _step(1550)
	_check("depletion triggers descent", game.car.landing and game.car.reserve <= 0.001, [game.car.altitude,game.car.reserve])
	await _step(360)
	_check("auto landing and recharge", not game.car.flying and game.car.grounded_wheels == 4 and game.car.reserve > 0.08, [game.car.grounded_wheels,game.car.reserve])
	_key(KEY_3)
	await _step(120)
	_key(KEY_F)
	await _step(20)
	_check("Cybertruck grounded, no flight", game.car.mass > 3000 and not game.car.flying and game.car.grounded_wheels == 4, game.car.mass)
	for model in [2, 1]:
		game.select_vehicle(model)
		await _step(5)
		for track in 2:
			if track > 0:
				game._load_course(not game.course.night)
				await _step(5)
			print("DRIVER ", game.car.tune.model_name)
			await _complete_course()
