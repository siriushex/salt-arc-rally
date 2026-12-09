extends SceneTree
## Frames of the logging track (offroad step 3): entering the mud, ruts behind
## the car, Gela's UAZ in the bog, the winch on a fir. Game chase camera.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1600x900 -s qa/forest_shots.gd
var g: SaltArcRally
var c: AlpineCourse
var w: MestiaWild
var folder := OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	call_deferred("run")


func _wait(n: int) -> void:
	for i in n: await physics_frame


func _put(s: float, side := 0.) -> void:
	var p := c.logging_point(s, side)
	var d := (c.logging_point(s + .5) - c.logging_point(s - .5)).normalized()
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
	g.record_path = folder.path_join("fs-%d.cfg" % OS.get_process_id())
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
	await _put(272.)
	await _drive(.8, 2.2)
	await _shot("f1-track")
	await _drive(.8, 2.5)
	await _shot("f2-bog-uaz")
	await _put(c.BOG - 6.)
	await _drive(.7, 2.)
	var best: Node3D = null
	for a in w.anchors:
		if a.name.begins_with("AnchorFir") and (a.global_position - g.car.global_position).dot(-g.car.global_basis.z) > 3. \
				and (best == null or a.global_position.distance_to(g.car.global_position) < best.global_position.distance_to(g.car.global_position)):
			best = a
	w.winch.hook(best)
	await _drive(.35, 1.6)
	await _shot("f3-winch")
	w.winch.detach()
	# Look back at the ruts from a raised camera.
	var cam := Camera3D.new()
	root.add_child(cam)
	var p := c.logging_point(272., -3.)
	var t := c.logging_point(262., .5)
	cam.global_position = Vector3(p.x, c.height_at(p.x, p.y) + 3.2, p.y)
	cam.look_at(Vector3(t.x, c.height_at(t.x, t.y), t.y))
	cam.fov = 55.
	cam.make_current()
	await _shot("f4-ruts")
	var u := w.uaz.global_position
	cam.global_position = u + Vector3(-5.5, 3.4, -6.)
	cam.look_at(u + Vector3(0, .3, 0))
	await _shot("f5-uaz-close")
	quit()
