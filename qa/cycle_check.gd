extends SceneTree
var game: SaltArcRally
var failures := 0
var checked := 0
var tmp := OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, context: Variant = "") -> void:
	checked += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label," ",context)


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("trial-%d.cfg" % OS.get_process_id())
	var saved := ConfigFile.new()
	saved.set_value("moving","jobs",5)
	saved.set_value("moving","earnings",843)
	saved.set_value("coast","best",41.55)
	saved.save(game.record_path)
	var before := FileAccess.get_sha256(game.record_path)
	root.add_child(game)
	await create_timer(.7).timeout
	var profile := game.lab.values.duplicate()
	_key(KEY_N)
	await process_frame
	await process_frame
	_check("map opened with N",paused and game.atlas.visible)
	_key(KEY_Y)
	await process_frame
	await process_frame
	_check("demo via keyboard",not paused and game.tour.active and game.tour.automatic)
	var run := game.tour
	var truck := game.car
	var seen := 0
	var loads := 0
	var loaded := false
	var surfaces := {}
	var gates := [0,0]
	var last_report := 0.
	var continuous := true
	for frame in 120*700:
		await physics_frame
		if run.done:
			break
		var pos := game.car.position
		if run.index<8:
			continuous = continuous and game.car == truck
			if game.moving.loaded and not loaded:
				loads += 1
			loaded = game.moving.loaded
		if run.index in [12,13]:
			var m := run.index-12
			gates[m] = maxi(gates[m],game.next_gate+1)
		if game.car.grounded_wheels>0:
			surfaces[game.course.surface_at(pos)] = true
		if run.seconds-last_report>12.:
			last_report = run.seconds
			print("AT ",run.index," t=",roundi(run.seconds)," wp=",run.waypoint," gate=",game.next_gate," xz=",Vector2(pos.x,pos.z).snapped(Vector2.ONE*.1)," speed=",snappedf(game.car.speed,.1)," alt=",snappedf(game.car.altitude,.1))
		if seen < run.results.size():
			var r: Dictionary = run.results[seen]
			print("LEG ",seen," ",r)
			_check("route %02d" % seen, r.id == seen and r.metres > 45. and (seen not in [8,9,10,11,14] or r.metres < 150.) and r.recoveries == 0 and (seen >= 8 or (r.loaded and r.fee > 0)))
			seen += 1
	_check("complete loop",run.done and run.failure.is_empty() and seen == 15,[seen,run.failure,run.seconds,run.distance])
	_check("eight orders same truck",continuous and loads==8 and run.cash>0,[loads,run.cash])
	_check("both races",gates == [10,9],gates)
	_check("airborne then landed",run.summit>=2. and not game.car.flying and game.car.grounded_wheels>=3 and game.car.speed<1.,run.summit)
	_check("sand, asphalt, corn, mud and trail",surfaces.has_all([0,3,5,6,7]),surfaces.keys())
	_check("results on screen",paused and game.atlas.visible and game.atlas.report)
	_key(KEY_ENTER)
	await create_timer(.4).timeout
	_check("replay",game.tour.results.is_empty() and game.tour.cash == 0 and game.moving.jobs==0)
	_key(KEY_O)
	await create_timer(.13).timeout
	_check("driver takes control",game.tour.active and not game.tour.automatic)
	_key(KEY_N)
	await process_frame
	await process_frame
	game.atlas.back.pressed.emit()
	await create_timer(.7).timeout
	_check("career preserved",game.moving.jobs == 5 and game.moving.earnings == 843 and FileAccess.get_sha256(game.record_path)==before and profile == game.lab.values)
	for i in RallyTour.COUNT:
		game.atlas.open()
		game.atlas.choices[i].pressed.emit()
		game.atlas.play.pressed.emit()
		await create_timer(.72).timeout
		var ok := game.tour.active and not game.tour.automatic and not game.tour.whole and game.tour.index == i and not paused
		var at := Vector2(game.car.position.x,game.car.position.z)
		if i<8:
			ok = ok and game.moving.index()==i and game.moving.can_handle()
			_key(KEY_B)
			await create_timer(.08).timeout
			ok = ok and game.moving.loaded and game.car.payload_kg>0
		elif i in [12,13]:
			ok = ok and game.course.night == (i==13) and game.next_gate==0 and game.vehicle_index==0
		else:
			ok = ok and at.distance_to(game.tour.points[0]) < 1. and game.car.grounded_wheels>=3
		_check("start %02d" % (i+1),ok,at)
	game.atlas.open()
	game.atlas.manual.pressed.emit()
	await create_timer(.87).timeout
	_check("manual shift",game.tour.whole and not game.tour.automatic and game.tour.index==0 and not game.moving.loaded)
	_key(KEY_B)
	await create_timer(.2).timeout
	_key(KEY_N)
	await process_frame
	await process_frame
	var frozen := game.tour.seconds
	await create_timer(.2).timeout
	_check("map pauses driving",paused and frozen == game.tour.seconds)
	_key(KEY_ESCAPE)
	await create_timer(.2).timeout
	_check("resume retains cargo",not paused and game.moving.loaded and game.tour.seconds > frozen)
	game.leave_tour()
	_check("no personal or lab writes",FileAccess.get_sha256(game.record_path)==before and not FileAccess.file_exists(game.lab.path))
	print("CYCLE CHECKS ",checked," failures ",failures)
	quit(1 if failures else 0)



func _key(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)

