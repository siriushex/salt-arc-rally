extends SceneTree
## Frames of the field (offroad step 5): the field track from the road, the
## bale kicker mid-air, the car ploughing the wheat, the trail it leaves, a cow.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1600x900 -s qa/field_shots.gd
var g: SaltArcRally
var c: AlpineCourse
var w: MestiaWild
var folder := OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	call_deferred("run")


func _wait(n: int) -> void:
	for i in n: await physics_frame


func _fp(s: float, side := 0.) -> Vector3:
	var p := c.point(s) + Vector2(c.field_x(s) + side, 0.)
	return Vector3(p.x, c.height_at(p.x, p.y), p.y)


func _place(at: Vector3, aim: Vector3) -> void:
	var to := aim - at
	to.y = 0.
	g.car.reset_to(Transform3D(Basis.looking_at(to.normalized()), at + Vector3.UP * (g.car.tune.ride_height() + .25)), true)
	g.car.offroad.reset()
	await _wait(2)
	g.camera.snap_on_next_frame()
	await _wait(40)


func _shot(name: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("shot ", name)


func _steer_to(aim: Vector3) -> void:
	var lx := (aim - g.car.global_position).dot(g.car.global_transform.basis.x)
	Input.action_release(&"steer_left")
	Input.action_release(&"steer_right")
	if absf(lx) > .25: Input.action_press(&"steer_left" if lx < 0. else &"steer_right", clampf(absf(lx) * .4, 0., 1.))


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
	# 1: from the road, where the field track turns off.
	var p0 := c.point(432.)
	await _place(Vector3(p0.x, c.height_at(p0.x, p0.y), p0.y), _fp(470.))
	await _shot("f1-turnoff")
	# 2: on the track, washboard ahead and the wheat on the right.
	await _place(_fp(474.), _fp(480.))
	Input.action_press(&"throttle", .5)
	for i in 120:
		_steer_to(_fp(c.locate(Vector2(g.car.global_position.x, g.car.global_position.z)).y + 6.))
		await _wait(1)
	await _shot("f2-washboard")
	Input.action_release(&"throttle")
	# 3: the kicker mid-air from the side.
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 50.
	await _place(_fp(c.KICKER - 32.), _fp(c.KICKER - 28.))
	Input.action_press(&"throttle", 1.)
	var flying := 0
	for i in 900:
		var down := 0
		for wh in g.car.wheels: down += int(wh.grounded)
		if down == 0 and g.car.global_position.distance_to(_fp(c.KICKER)) < 10.: flying += 1
		if flying > 22: break
		_steer_to(_fp(c.locate(Vector2(g.car.global_position.x, g.car.global_position.z)).y + 6.))
		await _wait(1)
	var k := _fp(c.KICKER)
	var side := g.car.global_basis.x
	cam.global_position = k + side * -9. + Vector3.UP * 1.4 + (-g.car.global_basis.z) * 2.
	cam.look_at(g.car.global_position + Vector3.DOWN * .4)
	cam.make_current()
	await _shot("f3-kicker")
	Input.action_release(&"throttle")
	Input.action_release(&"steer_left")
	Input.action_release(&"steer_right")
	g.camera.make_current()
	# 4: ploughing into the wheat, chaff flying.
	var into := c.point(c.WHEAT.x + 14.) + Vector2(c.CROP_X.x + 10., 0.)
	await _place(_fp(c.WHEAT.x + 8.), Vector3(into.x, 0., into.y))
	Input.action_press(&"throttle", .7)
	for i in 300: await _wait(1)
	await _shot("f4-wheat")
	for i in 200: await _wait(1)
	Input.action_release(&"throttle")
	for i in 120: await _wait(1)
	# 5: the trail it leaves, seen from above the track behind.
	var tp := _fp(c.WHEAT.x - 2.) + Vector3.UP * 7.
	cam.global_position = tp
	cam.look_at(Vector3(into.x, c.height_at(into.x, into.y), into.y))
	cam.make_current()
	await _shot("f5-trail")
	g.camera.make_current()
	# 6: a cow on the road, the car noses into it.
	var herd: Node = null
	for n in w.get_parent().get_children():
		if n != w and n is MestiaLook and (n as MestiaLook)._herd: herd = (n as MestiaLook)._herd
	var cow: Dictionary = {}
	for b in herd._beasts:
		if not b.sheep:
			cow = b
			break
	herd.calm = true
	var cp: Vector3 = cow.pos
	var cd := c.direction(c.locate(Vector2(cp.x, cp.z)).y)
	await _place(cp - Vector3(cd.x, 0., cd.y) * 12., cp)
	var bumps := w.cow_bumps
	Input.action_press(&"throttle", .6)
	for i in 480:
		if w.cow_bumps > bumps: break
		await _wait(1)
	await _wait(6)
	await _shot("f6-cow")
	Input.action_release(&"throttle")
	quit()
