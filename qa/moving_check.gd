extends SceneTree
var game: SaltArcRally
var failures := 0
var checked := 0
var tmp := OS.get_environment("RALLY_TEST_DIR")
const INPUTS := [&"throttle",&"brake",&"steer_right",&"steer_left",&"handbrake",&"boost"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("moving-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(85)
	var job := game.moving
	var district := game._world.district
	_check("home address, buildings and field",game.course.city and job.can_handle() and district.homes>=45 and district.stalks>3000,[district.homes,district.stalks,district.trees.multimesh.instance_count])
	_check("surface checks",game.course.surface_at(Vector3(0,0,-63))==RallyCourse.Surface.WET_SAND and game.course.surface_at(Vector3(-120,0,-12))==RallyCourse.Surface.ASPHALT and game.course.surface_at(Vector3(28,0,140))==RallyCourse.Surface.CORN and game.course.surface_at(Vector3(-51,0,-48))==RallyCourse.Surface.SAND,game.course.title)
	await _press(KEY_B)
	_check("pickup via B adds payload and shifts balance",job.loaded and job.cargo.get_parent()==game.car and is_equal_approx(game.car.mass,3170.0) and game.car.center_of_mass.z>.055,[job.item(),game.car.mass,game.car.center_of_mass])
	await _press(KEY_B)
	_check("unloading blocked away from target",job.loaded and job.earnings==0,job.distance())
	await _drive_delivery()
	_check("street delivery without teleport",job.can_handle() and game.recoveries==0 and job.loaded,[game.car.position,game.car.speed,job.distance(),job.condition])
	if job.can_handle():
		var amount := job.fee()
		await _press(KEY_B)
		_check("payout and mass restored",not job.loaded and job.jobs==1 and job.earnings==amount and game.car.mass==3050.,[job.earnings,game.car.mass])
		await _press(KEY_ENTER)
		await _ticks(90)
		job = game.moving
		_check("completed job and balance persisted",job.jobs==1 and job.earnings==amount and job.can_handle(),[job.jobs,job.earnings,job.address()])
		await _press(KEY_B)
		await _ticks(95)
		var estimate := job.fee()
		job.damage(16)
		_check("damaged furniture lowers fee",job.condition<100.0 and job.fee()<estimate,[estimate,job.fee()])
		for index in range(1,8):
			if not job.loaded:
				job.interact()
			await _place(job.target)
			job.interact()
			_check("address %d unload and next pickup" % (index+1),job.jobs==index+1 and not job.loaded and job.can_handle(),[job.jobs,job.address()])
	await _profiles()
	await _surfaces()
	print("MIAMI CHECKS ",checked," failures=",failures)
	quit(1 if failures else 0)


func _profiles() -> void:
	var lab := game.lab
	var vehicle_key := "vehicle/Tesla Cybertruck/"
	await _press(KEY_K)
	_check("live panel visible",lab.visible and lab.entries.size()>70,lab.entries.size())
	lab.show_section(0)
	var slider := lab._rows.get_child(1) as HSlider
	slider.value = 3.4
	await _ticks(4)
	_check("slider changes emitter",is_equal_approx(game.tyres.dust_rate,3.4),game.tyres.dust_rate)
	var red := Color("#be3523")
	lab.change(vehicle_key+"albedo_color",red)
	lab.change(vehicle_key+"mass_kg",2760.)
	lab.change("world/miami/foam_amount",1.75)
	lab.change("world/miami/adjustment_saturation",.64)
	lab.change("world/miami/sun_altitude",57.0)
	lab.change("camera/chase_distance",10.0)
	lab.change("world/miami/lawn",Color("#6a9912"))
	var ok := game.camera.art.body_paint.albedo_color.is_equal_approx(red) and is_equal_approx(game.car.mass,2760.)
	ok = ok and is_equal_approx(game._world.water_material.get_shader_parameter("foam_amount"),1.75) and is_equal_approx(game._world.sun.rotation_degrees.x,-57.)
	_check("live physics paint sunlight shader",ok,[game.car.mass,game._world.sun.rotation_degrees.x])
	lab.save_profile()
	lab.reset_all()
	_check("reset to model defaults",game.car.mass==3050.0 and is_equal_approx(game.tyres.dust_rate,2.2),[game.car.mass,game.tyres.dust_rate])
	lab.slot=1
	lab.save_profile()
	lab.slot=0
	lab.load_profile()
	_check("slot A survives independent B",game.car.mass==2760.0 and is_equal_approx(game.tyres.dust_rate,3.4) and game.camera.art.body_paint.albedo_color.is_equal_approx(red),[game.car.mass,game.tyres.dust_rate,game.camera.art.body_paint.albedo_color])
	await _press(KEY_K)
	await _press(KEY_2)
	await _ticks(58)
	_check("independent Roadster tuning and flight page",game.car.mass==1760.0 and lab._section_exists(9) and game.car.tune.flight_capable,game.car.mass)
	await _press(KEY_3)
	await _ticks(60)
	_check("truck values restored",game.car.mass==2760. and is_equal_approx(game.camera.chase_distance,10.),[game.car.mass,game.camera.chase_distance])
	lab.reset_all()
	await _press(KEY_TAB)
	_check("city to coast",game.course.key=="coast",game.course.key)
	await _press(KEY_TAB)
	_check("terminal panel has no water settings",game.course.night and not game.lab._section_exists(7),game.course.key)
	await _press(KEY_TAB)
	await _ticks(50)
	_check("full course cycle",game.course.city and game.moving!=null,game.course.key)


func _drive_delivery() -> void:
	var points := PackedVector2Array([Vector2(-90,-15),Vector2(-81,-14),Vector2(-80,-4),Vector2(-80,39),Vector2(-79,47),Vector2(-68,48),Vector2(30,48),Vector2(40,44)])
	var i := 0
	for k in 120*55:
		var pos := Vector2(game.car.position.x,game.car.position.z)
		var dist := pos.distance_to(points[i])
		if i<points.size()-1 and dist<5.3:
			i+=1
			print("turn ",i," ",pos)
		if game.moving.can_handle():
			break
		var face := Vector2(-game.car.basis.z.x,-game.car.basis.z.z)
		var angle := face.angle_to(points[i]-pos)
		var steer := clampf(angle*2.0+game.car.angular_velocity.y*.11,-1,1)
		var target := 10.5
		if i in [1,2,4,5]:
			target = 5.45
		if i in [0,3,6]:
			target = minf(11.,4.9+dist*.31)
		if i==7:
			target = clampf((dist-1.15)*.71,0.,5.5)
		var speed := game.car.speed
		Input.action_press(&"steer_left",maxf(-steer,0))
		Input.action_press(&"steer_right",maxf(steer,0))
		Input.action_press(&"throttle",clampf((target-speed)*.55,0,1))
		Input.action_press(&"brake",clampf((speed-target)*.66,0,1))
		await physics_frame
	_release()


func _surfaces() -> void:
	var speeds: Array[float] = []
	for location in [Vector2(-136,-16),Vector2(23,151),Vector2(-121,-48)]:
		await _place(location)
		var before := game.tyres.puffs_emitted
		Input.action_press(&"throttle")
		await _ticks(310)
		var sink := game.car.wheels[2].sink
		var count := game.tyres.puffs_emitted-before
		speeds.append(game.car.speed)
		if location.y==-48:
			_check("sand sinks and emits a thick trail",sink>.002 and count>145,[sink,count,game.car.speed])
		_release()
	_check("corn slows the same truck",speeds[1]<speeds[0]*.8,speeds)
	_check("sand memory contains contacted cells",game.course._packed.size()>40,game.course._packed.size())
	var tracks := game.course._packed.duplicate()
	game.lab.change("fx/dust_rate",0.0)
	await _place(Vector2(-121,-48))
	var n := game.tyres.puffs_emitted
	Input.action_press(&"throttle")
	await _ticks(310)
	_release()
	_check("dust slider reaches zero",game.tyres.puffs_emitted==n,game.tyres.puffs_emitted-n)
	var deeper := 0
	for cell: Vector2i in tracks:
		if game.course._packed.get(cell,0.0)>tracks[cell]:
			deeper += 1
	_check("second pass packs the same tracks",deeper>25,deeper)
	var forest := Vector2(-80.+18.*sin(31.*.076),143.)
	var ground := game.course.surface_at(Vector3(forest.x,0,forest.y))
	_check("forest cut-through has its own ground",ground in [RallyCourse.Surface.DIRT,RallyCourse.Surface.MUD],ground)
	game.lab.change("vehicle/Tesla Cybertruck/steering_geometry",1.0)
	await _place(Vector2(-135,-16))
	Input.action_press(&"steer_left")
	await _ticks(40)
	_check("Ackermann inner angle greater",absf(game.car.wheels[0].steer)>absf(game.car.wheels[1].steer),[game.car.wheels[0].steer,game.car.wheels[1].steer])
	_release()


func _place(point: Vector2) -> void:
	_release()
	var p := Vector3(point.x,game.course.height_at(point.x,point.y)+1.0,point.y)
	game.car.reset_to(Transform3D(Basis.looking_at(Vector3.RIGHT),p),true)
	game.tyres.break_tracks()
	await _ticks(115)


func _release() -> void:
	for action in INPUTS:
		Input.action_release(action)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=key
	event.pressed=true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)


func _ticks(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _check(title: String,passed: bool,detail: Variant) -> void:
	checked += 1
	if not passed:
		failures += 1
	print("PASS " if passed else "FAIL ",title," ",detail)
