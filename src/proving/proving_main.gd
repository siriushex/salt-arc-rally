class_name ProvingMain
extends Node3D
## Off-road proving ground (res://proving.tscn, or main game with --proving).
## Free driving across all test zones with every interaction system on.
## QA scripts drive it through `scripted` + `controls` and the zone teleports.

const PROFILES: Array[RallyTuning] = [
	preload("res://src/proving/offroader.tres"), preload("res://src/roadster.tres"),
	preload("res://src/rally_setup.tres"), preload("res://src/cybertruck.tres")
]
const CAR_NAMES := ["Вездеход «Барс»", "«Снежок»", "Раллийка", "Пикап"]

var course: ProvingCourse
var ground: ProvingGround
var car: RallyVehicle
var art: RallyCarArt
var tyres: RallyTyreFx
var fx: ProvingFx
var audio: ProvingAudio
var bus: ProvingAudioBus
var winch: Winch
var camera: ProvingCamera
var hud: ProvingHud
var cargo: CargoBay
var stuck_car: RallyVehicle
var profile := 0
var zone := 0
var mobile := false
var scripted := false
## steer, throttle, brake, handbrake (QA / autopilot)
var controls := Vector4.ZERO
var _upside := 0.0
var _last_hit_step := -1


func _ready() -> void:
	mobile = RenderingServer.get_current_rendering_method() == "gl_compatibility" or "--mobile" in OS.get_cmdline_user_args()
	MestiaLook.force = true
	course = ProvingCourse.new()
	ground = ProvingGround.new()
	ground.course = course
	ground.mobile = mobile
	add_child(ground)
	bus = ProvingAudioBus.new()
	add_child(bus)
	fx = ProvingFx.new()
	fx.course = course
	fx.ground = ground
	add_child(fx)
	camera = ProvingCamera.new()
	add_child(camera)
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = ProvingHud.new()
	hud.main = self
	layer.add_child(hud)
	_spawn_stuck_car()
	spawn(profile, course.zone_pose(0))
	for b in ground.props.breakables:
		b.broke.connect(_on_broke)


func zone_name() -> String:
	var p := Vector2(car.global_position.x, car.global_position.z)
	var best := 0
	var best_d := INF
	for i in course.ZONES.size():
		var d := p.distance_to(course.ZONES[i][1])
		if d < best_d:
			best_d = d
			best = i
	return "%s · %s" % [CAR_NAMES[profile], course.ZONES[best][0]]


func cargo_text() -> String:
	if cargo == null or cargo.loaded == 0:
		return "нет (K)"
	return "%d/%d" % [cargo.on_board(), cargo.loaded]


func spawn(index: int, pose: Transform3D) -> void:
	if car != null:
		if winch != null:
			winch.detach()
		if cargo != null:
			cargo.clear()
		car.queue_free()
		tyres.queue_free()
		audio.queue_free()
		winch.queue_free()
		cargo.queue_free()
	profile = index
	car = RallyVehicle.new()
	car.name = "Player"
	car.course = course
	car.tune = PROFILES[index].duplicate() as RallyTuning
	pose.origin.y += car.tune.ride_height() - 0.67 + 0.4
	car.transform = pose
	add_child(car)
	car.offroad = OffroadPhysics.new(car, course)
	art = RallyCarArt.new()
	art.name = "CarArt"
	art.vehicle = car
	car.add_child(art)
	tyres = RallyTyreFx.new()
	tyres.vehicle = car
	tyres.dust_color = Color("#c9b593")
	tyres.dust_opacity = 0.5
	add_child(tyres)
	fx.car = car
	fx.attach_grime.call_deferred(art)
	audio = ProvingAudio.new()
	audio.car = car
	add_child(audio)
	winch = Winch.new()
	winch.car = car
	winch.message.connect(hud.toast)
	add_child(winch)
	audio.winch = winch
	cargo = CargoBay.new()
	add_child(cargo)
	cargo.setup(car)
	camera.car = car
	camera.snap()
	_last_hit_step = -1


func _spawn_stuck_car() -> void:
	# A rally car already bogged down in the deep pit: a winch / tow target.
	var t := RallyVehicle.new()
	t.name = "StuckCar"
	t.course = course
	t.tune = PROFILES[2].duplicate() as RallyTuning
	var p := course.PIT_C + Vector2(2.0, 4.5)
	var y := ProvingCourse.base_height(p.x, p.y)
	t.transform = Transform3D(Basis(Vector3.UP, 0.6), Vector3(p.x, y + t.tune.ride_height() - 0.25, p.y))
	add_child(t)
	t.offroad = OffroadPhysics.new(t, course)
	t.offroad.neutral = true
	var a := RallyCarArt.new()
	a.name = "CarArt"
	a.vehicle = t
	a.rival = true
	t.add_child(a)
	t.add_to_group("winch_anchor")
	stuck_car = t
	# Pre-dug ruts under it.
	for k in 30:
		for side in [-0.9, 0.9]:
			var q := p + Vector2(side, -6.0 + k * 0.4).rotated(-0.6)
			course.ruts.press(q.x, q.y, 0.3, 0.32, course.mud_depth(q.x, q.y))


func toggle_lock() -> void:
	car.offroad.diff_lock = not car.offroad.diff_lock
	hud.toast("Блокировка + понижающая" if car.offroad.diff_lock else "Открытый дифференциал")


func reset_here() -> void:
	var p := car.global_position
	var fwd := -car.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	var pose := Transform3D(Basis.looking_at(fwd.normalized()), Vector3(p.x, maxf(course.height_at(p.x, p.z), p.y - 0.5) + 1.2, p.z))
	pose.origin.y += car.tune.ride_height() - 0.67
	winch.detach()
	car.reset_to(pose)
	car.offroad.reset()
	car.reset_physics_interpolation()
	tyres.break_tracks()
	camera.snap()


func go_zone(i: int) -> void:
	zone = clampi(i, 0, course.ZONES.size() - 1)
	winch.detach()
	var pose := course.zone_pose(zone)
	pose.origin.y += car.tune.ride_height() - 0.67 + 0.3
	car.reset_to(pose, true)
	car.offroad.reset()
	car.reset_physics_interpolation()
	tyres.break_tracks()
	camera.snap()
	if cargo.loaded > 0:
		cargo.load_up.call_deferred()
	hud.toast(course.ZONES[zone][0])


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: Key = event.physical_keycode
	if k >= KEY_1 and k <= KEY_9:
		go_zone(k - KEY_1)
	match k:
		KEY_TAB:
			var pose := car.global_transform
			spawn((profile + 1) % PROFILES.size(), Transform3D(pose.basis.orthonormalized(), pose.origin + Vector3.UP * 0.5))
			hud.toast(CAR_NAMES[profile])
		KEY_X:
			toggle_lock()
		KEY_R:
			winch.toggle()
		KEY_K:
			if cargo.loaded > 0:
				cargo.clear()
				hud.toast("Груз снят")
			else:
				cargo.load_up()
				hud.toast("Груз загружен: %d мест" % cargo.loaded)
		KEY_V:
			camera.view = (camera.view + 1) % 4
			hud.toast(["Погоня", "Сверху 3/4", "С бампера", "Свободная (ПКМ)"][camera.view])
		KEY_BACKSPACE:
			reset_here()
		KEY_F3:
			hud.toggle_telemetry()
		KEY_M:
			audio.muted = not audio.muted
			ProvingAudioBus.muted = audio.muted
		KEY_L:
			course.ruts.reset()
			course.crush.reset()
			hud.toast("Колеи и поле сброшены")


func _physics_process(dt: float) -> void:
	if car == null:
		return
	var steer := Input.get_axis(&"steer_left", &"steer_right") + hud.touch_steer
	var gas := maxf(Input.get_action_strength(&"throttle"), hud.touch_gas)
	var brake := maxf(Input.get_action_strength(&"brake"), hud.touch_brake)
	var hand := Input.is_action_pressed(&"handbrake")
	if scripted:
		steer = controls.x
		gas = controls.y
		brake = controls.z
		hand = controls.w > 0.5
	else:
		winch.reel = (1.0 if Input.is_physical_key_pressed(KEY_F) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_G) else 0.0)
	car.drive(clampf(steer, -1, 1), gas, brake, hand, false, false)
	stuck_car.drive(0, 0, 0, false, false, false)
	# Shrubs and bushes drag the car.
	var drag := ground.props.field.shrub_drag(car, dt)
	if drag != Vector3.ZERO:
		car.apply_central_force(drag)
	var off := car.offroad
	if off.landing_event > 0.0:
		camera.landing(off.landing_event)
		if off.landing_event > 2.0:
			ProvingAudioBus.play("thud", car.global_position, clampf(off.landing_event / 8.0, 0.3, 1.0))
		if off.landing_event > 5.5:
			ProvingAudioBus.play("bump_stop", car.global_position, clampf(off.landing_event / 10.0, 0.3, 1.0))
		off.landing_event = 0.0
	for h: Dictionary in car.impact.history:
		var step := int(h.get("step", 0))
		if step > _last_hit_step:
			_last_hit_step = step
			camera.add_trauma(clampf(float(h.get("vn", 0.0)) / 10.0, 0.1, 0.9))
	# Upside down for a while → hint.
	if car.global_basis.y.y < 0.35 and car.speed < 1.5:
		_upside += dt
		if _upside > 2.0 and _upside - dt <= 2.0:
			hud.toast("Перевернулись — Backspace, чтобы поставить на колёса", 4.0)
	else:
		_upside = 0.0
	if course.should_recover(car.global_position):
		go_zone(0)


func _process(_dt: float) -> void:
	if car != null:
		ground.props.field.update_car(car, course.time)


func _on_broke(kind: String, at: Vector3, speed: float) -> void:
	camera.add_trauma(clampf(speed / 25.0, 0.05, 0.35))
