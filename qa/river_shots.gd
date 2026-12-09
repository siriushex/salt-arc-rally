extends SceneTree
## Frames of the river (offroad step 4): the road ford with bow-wave rings and
## spray, the old deep ford with poles and current. Game camera + bank view.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1600x900 -s qa/river_shots.gd
var g: SaltArcRally
var c: AlpineCourse
var w: MestiaWild
var folder := OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	call_deferred("run")


func _wait(n: int) -> void:
	for i in n: await physics_frame


func _put(s: float, side := 0.) -> void:
	var p := c.point(s) + Vector2(side, 0.)
	var d := c.direction(s)
	var pos := Vector3(p.x, c.height_at(p.x, p.y) + g.car.tune.ride_height() + .25, p.y)
	g.car.reset_to(Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), pos), true)
	g.car.offroad.reset()
	await _wait(2)
	g.camera.snap_on_next_frame()
	await _wait(30)


func _shot(name: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("shot ", name)


func _drive(gas: float, sec: float) -> void:
	Input.action_press(&"throttle", gas)
	await _wait(int(sec * 120.))
	Input.action_release(&"throttle")


func run() -> void:
	if folder.is_empty(): quit(2); return
	g = load("res://main.tscn").instantiate()
	g.record_path = folder.path_join("rs-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await _wait(30)
	g.play_move(false)
	await _wait(60)
	(g.chapter as MoveRun).ride()
	var r := g.chapter as MoveRun
	while r.phase != AlpineRun.Phase.ROAD: await physics_frame
	await _wait(60)
	c = g.course as AlpineCourse
	w = g.find_child("MestiaWild", true, false) as MestiaWild
	for a in OS.get_cmdline_user_args():
		if a.begins_with("dbg="): w.water_mat.set_shader_parameter("dbg", int(a.substr(4)))
	if "deep" in OS.get_cmdline_user_args():
		await _put(c.RIVER - c.RIVER_W + 2., c.DEEP_FORD)
		await _drive(.45, 2.6)
		await _shot("r3-deep")
		var top := Camera3D.new()
		root.add_child(top)
		top.global_position = g.car.global_position + Vector3(0, 9, 3)
		top.look_at(g.car.global_position)
		top.make_current()
		await _shot("r3-top")
		quit()
		return
	await _put(c.RIVER - c.RIVER_W - 2.)
	await _drive(.45, 2.3)
	await _shot("r1-ford")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 50.
	await _put(c.RIVER - c.RIVER_W - 10.)
	Input.action_press(&"throttle", 1.)
	var t0 := 0
	while t0 < 400 and c.water_depth(g.car.global_position.x, g.car.global_position.z) < .3:
		await _wait(1)
		t0 += 1
	await _wait(25)
	var at := g.car.global_position
	var fw := -g.car.global_basis.z
	cam.global_position = at + fw * 6. + g.car.global_basis.x * 5. + Vector3.UP * 1.6
	cam.look_at(at)
	cam.make_current()
	await _shot("r2-ford-bank")
	Input.action_release(&"throttle")
	g.camera.make_current()
	await _put(c.RIVER - c.RIVER_W + 2., c.DEEP_FORD)
	await _drive(.45, 2.6)
	await _shot("r3-deep")
	var d := c.point(c.RIVER) + Vector2(c.DEEP_FORD + 12., 0.)
	cam.global_position = Vector3(d.x, 3.5, d.y + 9.)
	cam.look_at(Vector3(d.x - 12., 0., d.y))
	cam.make_current()
	await _shot("r4-deep-bank")
	quit()
