class_name SaltArcRally
extends Node3D

const RECOVERY_PENALTY: float = 2.0
const COAST: bool = false

const PROFILES: Array[RallyTuning] = [
	preload("res://src/rally_setup.tres"), preload("res://src/roadster.tres"), preload("res://src/cybertruck.tres")
]
var start_city := true
var vehicle_index := 2
var moving: MovingJobs
var lab: RallyLab
var course: RallyCourse
var car: RallyVehicle
var camera: RallyDriveCamera
var hud: RallyHud
var tyres: RallyTyreFx
var next_gate: int = 0
var elapsed: float = 0.0
var running: bool = false
var finished: bool = false
var recoveries: int = 0
var record_path: String = "user://records.cfg"

var _stage: Node3D
var _world: RallyWorld
var _audio: RallyDriveAudio
var _rival: RallyVehicle
var _rival_gate: int = 0
var _rival_fx: RallyTyreFx
var _rival_wait: float = 0.0
var _previous_position: Vector3
var _skip_gate_ticks: int = 0
var _danger_time: float = 0.0
var _toast_time: float = 0.0
var _muted: bool = false
var _credits: AcceptDialog
var _records := ConfigFile.new()
var garage: RallyGarage
var sandbox := false
var range_test: ImpactRange
var _previous_map := Vector3i.ZERO
var _last_sound := -10.
var _on_side := 0.
var _stranded := 0.
var _stall_point := Vector3.ZERO
var _destroyed := 0.
var _repair_wait := 0.
var looks: RallyLooks
var atlas: RallyAtlas
var tour := RallyTour.new()
var _career: Dictionary = {}
var chapter: AlpineRun
var alpine_ui: AlpinePanel


func _ready() -> void:
	# Browsers have no system fonts to borrow arrows and stars from.
	if OS.has_feature("web"):
		ThemeDB.fallback_font.fallbacks=[load("res://assets/fonts/NotoSansSymbols-VariableFont_wght.woff2"),
			load("res://assets/fonts/NotoSansSymbols2-Regular.woff2")]
	_records.load(record_path)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	looks = RallyLooks.new()
	overlay.add_child(looks)
	hud = RallyHud.new()
	overlay.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.vehicle_requested.connect(_open_garage)
	hud.flight_requested.connect(_flight)
	hud.cargo_requested.connect(_handle_cargo)
	hud.freight_requested.connect(_freight)
	hud.city_requested.connect(_toggle_city)
	lab = RallyLab.new()
	lab.looks = looks
	lab.path = record_path.get_basename()+"-lab.cfg"
	lab.admin = RallyAdmin.new()
	lab.admin.game = self
	overlay.add_child(lab)
	hud.lab_requested.connect(_toggle_lab)
	lab.closed.connect(_toggle_lab)
	hud.course_requested.connect(change_course)
	hud.camera_requested.connect(_toggle_camera)
	hud.recover_requested.connect(recover)
	hud.restart_requested.connect(restart_run)
	_credits = AcceptDialog.new()
	_credits.title = "Salt Arc Rally   /   Авторы и лицензии"
	var attribution := RichTextLabel.new()
	attribution.text = FileAccess.get_file_as_string("res://CREDITS.txt")
	attribution.custom_minimum_size = Vector2(536, 312)
	attribution.selection_enabled = true
	_credits.add_child(attribution)
	add_child(_credits)
	atlas = RallyAtlas.new()
	atlas.game = self
	overlay.add_child(atlas)
	garage = RallyGarage.new()
	garage.game = self
	overlay.add_child(garage)
	hud.atlas_requested.connect(atlas.open)
	hud.style_requested.connect(_styles)
	hud.takeover_requested.connect(take_wheel)
	hud.tour = tour
	alpine_ui=AlpinePanel.new()
	alpine_ui.g=self
	overlay.add_child(alpine_ui)
	hud.alpine_requested.connect(alpine_ui.show_menu.bind("chapter"))
	_load_course(COAST,start_city)
	var flags:=OS.get_cmdline_user_args()
	# The playtest slice opens straight into the delivery. The older modes stay
	# behind flags, and QA scripts (-s) drive the game themselves.
	var qa:="-s" in OS.get_cmdline_args() or "--script" in OS.get_cmdline_args()
	var legacy:=["--coast","--legacy","--alpine","--garage","--atlas"].any(func(f: String) -> bool: return f in flags)
	if "--proving" in flags:
		get_tree().change_scene_to_file.call_deferred("res://proving.tscn")
	elif "--move" in flags or (not qa and not legacy):
		play_move.call_deferred(false)
	elif "--alpine" in OS.get_cmdline_user_args():
		alpine_ui.show_menu.call_deferred("chapter")
	elif "--garage" in OS.get_cmdline_user_args():
		garage.open.call_deferred()
	elif "--atlas" in OS.get_cmdline_user_args():
		atlas.open.call_deferred()


func _styles() -> void:
	if not tour.active:
		if looks.mode==0.: lab.set_style(1)
		if not lab.visible: _toggle_lab()
		lab.show_section(11)


func _open_garage() -> void:
	if not tour.active:
		garage.open()


func _toggle_lab() -> void:
	if tour.active:
		return
	lab.visible = not lab.visible
	hud.lab_open = lab.visible
	hud.clear_touch()
	if lab.visible:
		lab.rebuild()


func _physics_process(dt: float) -> void:
	if chapter!=null:
		chapter.tick(dt)
		return
	if _assess_damage(dt):
		return
	var steering: float = Input.get_axis(&"steer_left", &"steer_right") + hud.touch_steer
	var gas: float = maxf(Input.get_action_strength(&"throttle"), hud.touch_throttle())
	var brake: float = maxf(Input.get_action_strength(&"brake"), hud.touch_brake())
	var handbrake: bool = Input.is_action_pressed(&"handbrake") or hud.touch_handbrake()
	var boost: bool = Input.is_action_pressed(&"boost") or hud.touch_boost()
	var hop: bool = hud.consume_touch_hop() or Input.is_action_just_pressed(&"hop")
	car.climb = Input.get_axis(&"descend", &"hop")
	if car.flying and hud.touch_enabled:
		car.climb += hud.touch_climb()
	if tour.active:
		tour.tick(self,dt)
		if tour.done:
			_show_report()
			return
		if tour.automatic or tour.hold:
			steering = tour.controls.x
			gas = tour.controls.y
			brake = tour.controls.z
			car.climb = 0.
			handbrake = tour.hold
			boost = false
			hop = false
	if sandbox and range_test.tick(dt):
		car.drive(0.,0.,0.,false,false,false)
	elif car.impact.wrecked or _repair_wait>0.:
		car.drive(0.,0.,brake,true,false,false)
	else:
		car.drive(steering, gas, brake, handbrake, boost, hop)
	if _rival != null:
		_drive_rival(dt)
	if course.city:
		var axis := -car.global_basis.z
		_world.district.crop_material.set_shader_parameter("vehicle_pos",car.position)
		_world.district.crop_material.set_shader_parameter("heading",Vector2(axis.x,axis.z).normalized())

	var danger: bool = course.should_recover(car.position)
	_danger_time = _danger_time + dt if danger else 0.0
	if _danger_time > 0.47:
		recover()

	if running:
		elapsed += dt
	if _skip_gate_ticks > 0:
		_skip_gate_ticks -= 1
	elif not car.impact.wrecked and next_gate >= 0 and course.crosses_gate(next_gate, _previous_position, car.position):
		_pass_gate()
	_previous_position = car.position
	_toast_time = maxf(0.0, _toast_time - dt)
	if _toast_time == 0.0:
		hud.toast = ""
	hud.elapsed = elapsed


var _fingers := {}

## Dev panel on phones: three fingers down at once toggle it (any mode).
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed: _fingers[event.index] = true
		else: _fingers.erase(event.index)
		if event.pressed and _fingers.size()==3 and not tour.active:
			_fingers.clear()
			_toggle_lab()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if chapter!=null or event.is_echo():
		return
	if sandbox and event.is_action_pressed(&"ui_cancel") and not lab.visible:
		exit_range(vehicle_index)
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_X:
		lab.set_style((int(looks.mode)+1)%RallyLooks.NAMES.size())
		_notice(RallyLooks.NAMES[int(looks.mode)])
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_Z:
		_styles()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_O:
		take_wheel()
	elif event.is_action_pressed(&"lab") or (lab.visible and event.is_action_pressed(&"ui_cancel")):
		_toggle_lab()
	elif event is InputEventKey and event.pressed and event.physical_keycode==KEY_U:
		_freight()
	elif event.is_action_pressed(&"moving"):
		_handle_cargo()
	elif event.is_action_pressed(&"miami"):
		_toggle_city()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_L:
		_credits.popup_centered()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_P:
		hud.visible = not hud.visible
		hud.clear_touch()
		_world.set_labels(hud.visible)
	elif event is InputEventKey and event.pressed and event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
		select_vehicle(event.physical_keycode - KEY_1)
	elif event.is_action_pressed(&"garage"):
		_open_garage()
	elif event.is_action_pressed(&"flight"):
		_flight()
	elif event.is_action_pressed(&"camera"):
		_toggle_camera()
	elif event.is_action_pressed(&"course"):
		change_course()
	elif event.is_action_pressed(&"recover"):
		recover()
	elif event.is_action_pressed(&"restart"):
		restart_run()
	elif event.is_action_pressed(&"help"):
		hud.toggle_help()
	elif event.is_action_pressed(&"touch"):
		hud.toggle_touch()
		_notice("Сенсорное управление включено" if hud.touch_enabled else "Сенсорное управление скрыто")
	elif event.is_action_pressed(&"rival"):
		_toggle_rival()
	elif event.is_action_pressed(&"sound"):
		_muted = not _muted
		_audio.muted = _muted
		_notice("Звук выключен" if _muted else "Звук включён")


func select_vehicle(index: int) -> void:
	if sandbox:
		exit_range(index)
		return
	if tour.active:
		return
	if vehicle_index == index:
		return
	vehicle_index = index
	_load_course(course.night,course.city)


func _flight() -> void:
	if car.payload_kg>0. and car.can_fly() and not RallyVehicle.dev_fly_loaded:
		_notice("Для полёта сначала выгрузите вещи")
		return
	if tour.active and tour.automatic:
		return
	if not car.can_fly():
		_notice("Полёт доступен на Roadster  ·  2")
		return
	car.toggle_flight()
	if not car.flying:
		_notice("Для взлёта нужно 20% заряда" if car.reserve < 0.2 else "Поставьте машину на колёса")


## Admin (dev menu): swap the car in place. In a story run the current leg restarts on it.
func admin_car(i: int) -> void:
	if chapter is AlpineRun:
		AlpineRun.car_override=i
		var run: AlpineRun=chapter
		run.start(run.leg,run.stage_in)
	else:
		select_vehicle(i)


func admin_map_index() -> int:
	if chapter is MoveRun: return 0
	if chapter!=null: return 1
	if course!=null and course.city: return 4
	if course!=null and course.night: return 3
	return 2


func admin_map(i: int) -> void:
	if lab.visible: _toggle_lab()
	if i!=0 and chapter!=null: leave_alpine()
	match i:
		0: play_move(false)
		1: alpine_ui.show_menu("chapter")
		2,3,4: _load_course(i==3,i==4)
		5: get_tree().change_scene_to_file("res://proving.tscn")
		6: garage.open()


func _record_key() -> String:
	return course.key if vehicle_index == 0 else course.key + "_" + str(vehicle_index)


func change_course() -> void:
	if sandbox: return
	if tour.active:
		return
	if course.city:
		_load_course(false)
	elif course.night:
		_load_course(false, true)
	else:
		_load_course(true)


func _toggle_city() -> void:
	if sandbox: return
	if tour.active:
		return
	_load_course(false, not course.city)


func _freight() -> void:
	if moving!=null and not sandbox and not tour.active:
		moving.load_freight()


func _handle_cargo() -> void:
	if sandbox: return
	if tour.active and (tour.automatic or tour.index >= RallyTour.BEACH or tour.hold or moving.jobs > tour.results.size()):
		return
	if moving != null:
		moving.interact()


func _pay_job(_fee: int) -> void:
	car.impact.repair(true)
	_records.set_value("moving","jobs",moving.jobs)
	_records.set_value("moving","earnings",moving.earnings)
	if not tour.active and _records.save(record_path)!=OK:
		_notice("Не удалось записать результат переезда")
	_audio.checkpoint(true)


func restart_run() -> void:
	if sandbox:
		start_range(vehicle_index,range_test.kind,range_test.speed,range_test.angle)
		return
	if tour.active:
		if not tour.automatic:
			start_tour(tour.first,tour.whole,false)
		return
	_load_course(course.night,course.city)


func recover() -> void:
	if sandbox:
		restart_run()
		return
	if tour.active and tour.automatic and _danger_time == 0.:
		return
	if not tour.automatic:
		car.impact.repair(false)
		_destroyed = 0.
		_on_side = 0.
		_stranded = 0.
		_repair_wait = .5
	if tour.active and tour.index >= RallyTour.BEACH and course.city:
		if tour.automatic:
			tour.fail("Автопилоту потребовался возврат на дорогу")
			return
		var i := tour.waypoint
		_place_car(tour.pose(course,tour.points[i-1],tour.points[i]-tour.points[i-1]))
		recoveries += 1
		return
	if moving != null:
		var road := Miami.nearest_road(Vector2(car.position.x,car.position.z))
		var near := Vector3(road.x,course.height_at(road.x,road.y)+.84,road.y)
		_place_car(Transform3D(Basis.looking_at(Vector3.RIGHT),near))
		moving.settle()
		if moving.freight!=null:
			moving.freight.repack(Transform3D(Basis.looking_at(Vector3.RIGHT),near))
		recoveries += 1
		_notice("Возврат на дорогу   +5 с" if moving.freight!=null else "Возврат на дорогу")
		return
	var checkpoint: int = 0 if next_gate <= 0 else next_gate - 1
	var distance: float = -10.0 if checkpoint == 0 and next_gate == 0 else 3.2
	var pose: Transform3D = course.gate_transform(checkpoint, distance)
	_place_car(pose)
	recoveries += 1
	if running:
		elapsed += RECOVERY_PENALTY
	_notice("Эвакуация  +2 с" if running else "Машина возвращена на трассу")


func _load_course(night: bool, city: bool = false) -> void:
	var mode: int = camera.mode if camera != null else 0
	if _stage != null:
		remove_child(_stage)
		_stage.queue_free()
	_rival = null
	_rival_fx = null
	moving = null
	_stage = Node3D.new()
	_stage.name = "Miami" if city else ("Terminal" if night else "Coast")
	add_child(_stage)
	course = AlpineCourse.new(chapter.leg) if chapter!=null else RallyCourse.new(night,city)
	_world = RallyWorld.new()
	_world.course = course
	_stage.add_child(_world)
	var spawn: Transform3D = course.pose(-75. if chapter.leg==0 else 0.) if chapter!=null else course.gate_transform(0,-11.)
	if city:
		var count := maxi(0,int(_records.get_value("moving","jobs",0)))
		var start := Miami.STOPS[count%Miami.STOPS.size()]
		spawn = Transform3D(Basis.looking_at(Vector3.RIGHT),Vector3(start.x,course.height_at(start.x,start.y)+.84,start.y))
		if tour.active:
			var point := Miami.STOPS[tour.index] if tour.index < RallyTour.BEACH else tour.points[0]
			spawn = tour.pose(course,point,tour.points[1]-tour.points[0])
	car = _spawn_vehicle(spawn, false)
	var art: RallyCarArt = car.get_node("CarArt") as RallyCarArt
	tyres = RallyTyreFx.new()
	tyres.vehicle = car
	if chapter != null and MestiaLook.on():
		# Dust in the sunlit road tone, a little lighter than the gravel.
		tyres.dust_color = Color("#c2b195")
		tyres.dust_opacity = 0.42
	_stage.add_child(tyres)
	camera = RallyDriveCamera.new()
	camera.vehicle = car
	camera.art = art
	_stage.add_child(camera)
	camera.set_mode(mode)
	_audio = RallyDriveAudio.new()
	_audio.vehicle = car
	_audio.muted = _muted
	_stage.add_child(_audio)
	_on_side = 0.
	_stranded = 0.
	_destroyed = 0.
	_last_sound = -10.
	_repair_wait = 0.
	hud.range_test = null
	hud.flash = 0.
	if city:
		moving = MovingJobs.new()
		moving.vehicle = car
		moving.jobs = maxi(0,int(_records.get_value("moving","jobs",0)))
		moving.earnings = maxi(0,int(_records.get_value("moving","earnings",0)))
		moving.notice.connect(_notice)
		moving.completed.connect(_pay_job)
		_stage.add_child(moving)
	hud.moving = moving
	next_gate = -1 if city or chapter!=null else 0
	elapsed = 0.0
	running = false
	finished = false
	recoveries = 0
	_previous_position = spawn.origin
	_skip_gate_ticks = 2
	_danger_time = 0.0
	_toast_time = 0.0
	_world.set_labels(hud.visible)
	hud.course = course
	hud.vehicle = car
	hud.next_gate = next_gate
	hud.elapsed = elapsed
	hud.finished = false
	hud.new_record = false
	hud.camera_mode = mode
	hud.best = _best_time()
	if chapter!=null:
		camera.chase_distance=8.35 if chapter.leg>0 else 7.38
		camera.chase_height=3.15 if chapter.leg>0 else 2.73
		camera.chase_fov=51.
	lab.bind_game(car,_world,tyres,camera,art)
	hud.toast = ""
	hud.clear_touch()


func _spawn_vehicle(where: Transform3D, rival: bool) -> RallyVehicle:
	var vehicle := RallyVehicle.new()
	vehicle.name = "Rival" if rival else "Player"
	vehicle.course = course
	if not rival:
		vehicle.tune = PROFILES[vehicle_index].duplicate() as RallyTuning
	where.origin.y += vehicle.tune.ride_height() - 0.67
	vehicle.transform = where
	_stage.add_child(vehicle)
	# Long road (Mestia): full off-road physics — mud, water, current, ruts.
	if not rival and course is AlpineCourse and (course as AlpineCourse).route == 1:
		vehicle.offroad = OffroadPhysics.new(vehicle, course)
	var art := RallyCarArt.new()
	art.name = "CarArt"
	art.vehicle = vehicle
	art.night = course.night
	art.rival = rival
	vehicle.add_child(art)
	return vehicle


func _pass_gate() -> void:
	if next_gate == 0:
		running = true
		elapsed = 0.0
	next_gate += 1
	if next_gate >= course.gates.size():
		running = false
		finished = true
		next_gate = -1
		var current_best: float = _best_time()
		if current_best == 0.0 or elapsed < current_best:
			_records.set_value(_record_key(), "best", elapsed)
			var error: Error = OK if tour.active else _records.save(record_path)
			if error != OK:
				push_warning("Could not save the rally record (%s)." % error_string(error))
			hud.new_record = true
			hud.best = elapsed
		hud.finished = true
	_world.set_target(next_gate)
	_world.set_labels(hud.visible)
	hud.next_gate = next_gate
	_audio.checkpoint(finished)


func _place_car(pose: Transform3D) -> void:
	pose.origin.y += car.tune.ride_height() - 0.67
	car.reset_to(pose)
	car.reset_physics_interpolation()
	tyres.break_tracks()
	camera.snap_on_next_frame()
	_skip_gate_ticks = 5
	_previous_position = pose.origin
	_danger_time = 0.0


func _toggle_camera() -> void:
	camera.set_mode((camera.mode + 1) % 3)
	hud.camera_mode = camera.mode
	_notice(["Вид сверху", "Вид из кабины", "Погоня"][camera.mode])


func _best_time() -> float:
	var stored: Variant = _records.get_value(_record_key(), "best", 0.0)
	if typeof(stored) != TYPE_FLOAT and typeof(stored) != TYPE_INT:
		return 0.0
	var seconds: float = float(stored)
	return seconds if is_finite(seconds) and seconds > 0.0 else 0.0


func _notice(message: String) -> void:
	hud.toast = message
	_toast_time = 2.1


func _assess_damage(dt: float) -> bool:
	var a := car.impact
	_repair_wait = maxf(0.,_repair_wait-dt)
	if not a.pending.is_empty():
		var event := a.pending
		a.pending = {}
		hud.flash = 3.8
		if a.clock-_last_sound>=.1:
			_last_sound = a.clock
			_audio.impact(maxf(event.vn,event.vt*.28))
			camera.kick = deg_to_rad([0.,0.,.25,.5,.9,1.2][event.grade])*a.shake
			camera.kick_life = .05*event.grade
		if moving!=null and moving.loaded:
			moving.on_crash(event)
		if not sandbox:
			_notice(RallyImpact.LABELS[event.zone]+"   ·   "+RallyImpact.LEVELS[event.grade])
	if sandbox: return false
	_destroyed = _destroyed+dt if a.wrecked else 0.
	_on_side = _on_side+dt if car.global_basis.y.y<=.25882 and car.linear_velocity.length()<1. else 0.
	if car.accelerating>.6 and car.speed<.5:
		if _stranded==0. or _stall_point.distance_to(car.position)>1.:
			_stall_point = car.position
			_stranded = 0.
		_stranded += dt
	else: _stranded = 0.
	var reason := ""
	if _destroyed>=1.2: reason = "Машина разбита"
	elif _on_side>=2.: reason = "Машина перевернулась"
	elif _stranded>=3.: reason = "Машина застряла"
	if reason.is_empty(): return false
	if tour.active and tour.automatic:
		tour.fail(reason)
		_show_report()
	else:
		garage.open(reason)
	return true


func start_range(index: int,kind: int,kmh: float,degrees: float) -> void:
	if not sandbox:
		_previous_map = Vector3i(int(course.night),int(course.city),camera.mode)
	sandbox = true
	vehicle_index = index
	_load_course(false,true)
	moving.hide()
	moving.set_process(false)
	moving.set_physics_process(false)
	range_test = ImpactRange.new()
	_stage.add_child(range_test)
	range_test.side = garage.side.selected
	range_test.setup(car,kind,kmh,degrees)
	camera.inspection = range_test
	if index==2 and garage.cargo.button_pressed:
		range_test.cargo = FreightBed.new()
		range_test.add_child(range_test.cargo)
		range_test.cargo.mount(car,range_test.start)
	hud.range_test = range_test
	camera.set_mode(0)
	camera.snap_on_next_frame()
	hud.camera_mode = 0
	hud.visible = true
	_notice("Краш-тест   ·   Enter  повтор   ·   Esc  выход")


func exit_range(index: int) -> void:
	if not sandbox:
		select_vehicle(index)
		return
	sandbox = false
	range_test = null
	vehicle_index = index
	camera.set_mode(_previous_map.z)
	_load_course(bool(_previous_map.x),bool(_previous_map.y))


func _toggle_rival() -> void:
	if tour.active:
		return
	if course.city:
		_notice("Соперник доступен на гоночных трассах")
		return
	if _rival != null:
		_rival_fx.queue_free()
		_rival.queue_free()
		_rival_fx = null
		_rival = null
		_notice("Соперник убран")
		return
	var spawn: Transform3D = course.gate_transform(0, -18.0)
	spawn.origin += spawn.basis.x * 2.2
	spawn.origin.y = course.height_at(spawn.origin.x, spawn.origin.z) + 0.79
	_rival = _spawn_vehicle(spawn, true)
	_rival_fx = RallyTyreFx.new()
	_rival_fx.vehicle = _rival
	_stage.add_child(_rival_fx)
	_rival_gate = 0
	_rival_wait = 0.0
	_notice("Соперник выехал на трассу")


func _drive_rival(dt: float) -> void:
	var before := Vector2(_rival.position.x, _rival.position.z)
	var waypoint: Vector2 = course.gates[_rival_gate]
	var headed: Vector2 = course.gate_direction(_rival_gate)
	if before.distance_to(waypoint) < 3.3 or (
		(before - waypoint).dot(headed) > 0.5 and before.distance_to(waypoint) < 11.0
	):
		if _rival_gate < course.gates.size() - 1:
			_rival_gate += 1
			waypoint = course.gates[_rival_gate]
		else:
			_rival_gate = 0
			_rival.reset_to(course.gate_transform(0, -17.5))
			_rival_fx.break_tracks()
			return
	var goal := Vector3(waypoint.x - before.x, 0, waypoint.y - before.y).normalized()
	var look: Vector3 = (-_rival.basis.z).slide(Vector3.UP).normalized()
	var angle: float = look.signed_angle_to(goal, Vector3.UP)
	var steer: float = clampf(-angle * 2.1, -1.0, 1.0)
	var target: float = lerpf(19.0 if not course.night else 15.0, 6.0, smoothstep(0.10, 0.78, absf(angle)))
	var brake: float = clampf((_rival.speed - target) * 0.30, 0.0, 1.0)
	var gas: float = clampf((target - _rival.speed) * 0.36, 0.0, 1.0)
	_rival.drive(steer, gas, brake, false, false, false)
	_rival_wait = _rival_wait + dt if _rival.speed < 0.8 else 0.0
	if course.should_recover(_rival.position) or _rival_wait > 2.5:
		_rival_wait = 0.0
		_rival.reset_to(course.gate_transform(_rival_gate, -5.0))
		_rival_fx.break_tracks()


func start_tour(index: int, whole: bool, automatic: bool) -> void:
	if index < 0 or index >= RallyTour.COUNT:
		return
	if not tour.active:
		_career = {"records":_records,"profile":lab.values,"car":vehicle_index,
			"city":course.city,"night":course.night,"mode":camera.mode,"visible":hud.visible}
	_records = ConfigFile.new()
	var picture := {}
	for key: String in lab.values:
		if key.begins_with("filter/") or key.begins_with("style"):
			picture[key] = lab.values[key]
	lab.values = picture
	hud.visible = true
	tour = RallyTour.new()
	hud.tour = tour
	atlas.hide()
	tour.begin(self,index,whole,automatic)
	get_tree().paused = false


func leave_tour() -> void:
	if not tour.active:
		return
	tour = RallyTour.new()
	atlas.hide()
	hud.tour = tour
	_records = _career.records
	lab.values = _career.profile
	vehicle_index = _career.car
	hud.visible = _career.visible
	camera.set_mode(_career.mode)
	_load_course(_career.night,_career.city)
	_career.clear()
	get_tree().paused = false


func take_wheel() -> void:
	if tour.active and tour.automatic and not tour.done:
		tour.automatic = false
		hud.clear_touch()
		_notice("Вы за рулём   ·   N   карта")


func _show_report() -> void:
	atlas.show_report()


func play_alpine(number: int,automatic: bool) -> void:
	if tour.active or sandbox: return
	if chapter==null:
		_career={"profile":lab.values,"car":vehicle_index,"visible":hud.visible,"mode":camera.mode,
			"city":course.city,"night":course.night,"path":lab.path}
		lab.values=lab.values.duplicate(true)
		lab.path=record_path.get_basename()+"-alpine-lab.cfg"
	atlas.hide()
	hud.hide()
	if lab.visible: _toggle_lab()
	chapter=AlpineRun.new()
	chapter.begin(self,number,automatic)


func play_move(automatic: bool) -> void:
	if tour.active or sandbox: return
	if chapter==null:
		_career={"profile":lab.values,"car":vehicle_index,"visible":hud.visible,"mode":camera.mode,
			"city":course.city,"night":course.night,"path":lab.path}
		lab.values=lab.values.duplicate(true)
		lab.path=record_path.get_basename()+"-alpine-lab.cfg"
	atlas.hide()
	hud.hide()
	if lab.visible: _toggle_lab()
	alpine_ui.menu=""
	get_tree().paused=false
	var run:=MoveRun.new()
	chapter=run
	run.begin_move(self,automatic)


func leave_alpine() -> void:
	get_tree().paused=false
	MestiaLook.force=false
	alpine_ui.menu=""
	alpine_ui.clear_pedals()
	if chapter==null: return
	chapter=null
	vehicle_index=_career.car
	lab.values=_career.profile
	lab.path=_career.path
	hud.visible=_career.visible
	camera.mode=_career.mode
	_load_course(_career.night,_career.city)
	_career.clear()
