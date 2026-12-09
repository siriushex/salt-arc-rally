extends SceneTree
## Frames of offroad step 6: breakables along the long road and the rocky
## climb to the Svan tower. `-- before` takes only the still views with the
## step switched off (--offroad-before=6 is read by AlpineCourse/MestiaWild).
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1600x900 -s qa/props_shots.gd [-- before]
var g: SaltArcRally
var c: AlpineCourse
var w: MestiaWild
var cam: Camera3D
var folder := OS.get_environment("RALLY_TEST_DIR")
var before := "before" in OS.get_cmdline_user_args()


func _initialize() -> void:
	call_deferred("run")


func _wait(n: int) -> void:
	for i in n: await physics_frame


func _q(s: float, lat: float, up := 0.) -> Vector3:
	var p := c.point(s) + Vector2(lat, 0.)
	return Vector3(p.x, c.height_at(p.x, p.y) + up, p.y)


func _shot(name: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(("b-" if before else "") + name + ".png"))
	print("shot ", name)


func _view(from: Vector3, at: Vector3, fov := 55.) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at)
	cam.make_current()


func _park() -> void:
	# Car out of the way of the still views.
	var p := _q(150., 0., g.car.tune.ride_height() + .25)
	var d := c.direction(150.)
	g.car.reset_to(Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), p), true)
	await _wait(30)


func _shoot(s: float, lat: float, speed: float) -> void:
	var d := c.direction(s)
	g.car.reset_to(Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), _q(s, lat, g.car.tune.ride_height() + .25)), true)
	g.car.offroad.reset()
	await _wait(2)
	g.camera.snap_on_next_frame()
	await _wait(30)
	g.car.linear_velocity = Vector3(d.x, 0, d.y) * speed


func _climb_pt(along: float) -> Vector3:
	var p: Array = w.props._climb_pt(along)
	return _q(p[0].y, p[0].x)


func run() -> void:
	if folder.is_empty(): quit(2); return
	g = load("res://main.tscn").instantiate()
	g.record_path = folder.path_join("ps-%d.cfg" % OS.get_process_id())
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
	cam = Camera3D.new()
	root.add_child(cam)
	await _park()
	# Still views (before and after).
	_view(_q(-15., 1.5, 2.), _q(-3., 6., .4))
	await _shot("p1-market")
	_view(_q(30., -.5, 1.8), _q(40., -5.6, .4))
	await _shot("p2-dairy")
	_view(_q(74., -10., 7.), _q(104., 18., 5.), 60.)
	await _shot("p3-spur")
	var pad := c.TOWER_PAD
	_view(_q(pad.y - 12., pad.x - 6., 4.), _q(118., 30., 6.), 60.)
	await _shot("p4-pad")
	_view(_q(492., c.field_x(492.) - 3., 1.8), _q(500., c.CROP_X.x + 4., 1.), 55.)
	await _shot("p5-field")
	if before:
		quit()
		return
	g.camera.make_current()
	# Crate stack at speed (drive camera).
	var crates := []
	for b in w.props.props:
		if String(b.name).begins_with("crate") and c.locate(Vector2(b.global_position.x, b.global_position.z)).y < 0.: crates.append(b)
	await _shoot(-8.6, 5.5, 9.)
	for i in 300:
		var hit := false
		for b in crates:
			if not is_instance_valid(b) or (b as Node).is_queued_for_deletion(): hit = true
		if hit:
			await _wait(16)
			break
		await _wait(1)
	await _shot("a1-crates")
	# Wine barrel bursts, from the side.
	await _shoot(52., 5.7, 10.)
	_view(_q(63.5, 11., 2.2), _q(60., 4., .6), 55.)
	for i in 240:
		var left := 0
		for b in w.props.props:
			if is_instance_valid(b) and String(b.name).begins_with("barrel") and absf(c.locate(Vector2(b.global_position.x, b.global_position.z)).y - 60.6) < 3.: left += 1
		if left < 3: break
		await _wait(1)
	await _wait(8)
	await _shot("a2-barrel")
	# Climb: drive the crest; a side view on the crossfall, the drive camera on the ledges.
	var L := w.props.climb_length()
	var start := _climb_pt(2.)
	var to := _climb_pt(5.) - start
	to.y = 0.
	g.car.reset_to(Transform3D(Basis.looking_at(to.normalized()), start + Vector3.UP * (g.car.tune.ride_height() + .25)), true)
	g.car.offroad.reset()
	await _wait(2)
	g.camera.make_current()
	g.camera.snap_on_next_frame()
	await _wait(40)
	Input.action_press(&"throttle", 1.)
	var took := 0
	for i in 2400:
		var car := g.car
		var k := c.climb_at(c.locate(Vector2(car.global_position.x, car.global_position.z)))
		var aim := _climb_pt(minf(k.y + 5., L))
		var lx := (aim - car.global_position).dot(car.global_transform.basis.x)
		Input.action_release(&"steer_left")
		Input.action_release(&"steer_right")
		if absf(lx) > .2: Input.action_press(&"steer_left" if lx < 0. else &"steer_right", clampf(absf(lx) * .5, 0., 1.))
		var u := k.y / k.z
		if took == 0 and u > .44:
			var side := car.global_basis.x
			_view(car.global_position - side * 10. + Vector3.UP * 3.5 + car.global_basis.z * 5., car.global_position + Vector3.DOWN * .5, 50.)
			await _shot("a3-crossfall")
			g.camera.make_current()
			took = 1
		elif took == 1 and u > .74:
			await _shot("a4-ledges")
			took = 2
		elif took == 2 and u > .99:
			break
		await _wait(1)
	Input.action_release(&"steer_left")
	Input.action_release(&"steer_right")
	Input.action_press(&"brake", 1.)
	await _wait(90)
	Input.action_release(&"throttle")
	await _shot("a5-top")
	Input.action_release(&"brake")
	quit()
