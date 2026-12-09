extends "res://qa/moving_check.gd"
## Gomis Mta past the Mestia fields (docs/plans/2026-12-09-gomis-track.md):
## seam without a step, collision under the painted ground, surfaces, and an
## autopilot drive from the Mestia fields to the summit warehouse in «Покатушки».
## RALLY_TEST_DIR=<dir> godot --headless --fixed-fps 120 --path . -s qa/gomis_check.gd [-- --quick]
## Frame time per 100 m: godot --windowed --resolution 1600x900 --path . -s qa/gomis_check.gd -- --perf
## (phone: add --rendering-method gl_compatibility --resolution 540x1170)

var c: AlpineCourse
var g: GomisRoute
var run: MoveRun


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("gomis-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(30)
	game.play_move(false)
	await _ticks(60)
	run = game.chapter as MoveRun
	run.ride()
	await _ticks(120)
	c = game.course as AlpineCourse
	g = c.gomis
	_check("Gomis loaded on the long road", c.route == 1 and g != null and game.find_child("GomisLand", true, false) != null, [c.route, g])
	if g == null:
		quit(1)
		return
	_check("free ride finishes at the summit warehouse", absf(float(c.checks[-1]) - g.finish_station()) < .01 and c.checks[-1] > 2000., c.checks)
	# Seam: no step between the Mestia terrain and the Gomis field.
	var worst := 0.
	for x in range(-300, 320, 20):
		var w0 := g.to_world(Vector2(x, -.4))
		var w1 := g.to_world(Vector2(x, .4))
		worst = maxf(worst, absf(c.height_at(w0.x, w0.y) - c.height_at(w1.x, w1.y)))
	_check("seam: no step across the whole width", worst < .35, worst)
	var climb := 0.
	var bridge: float = _mark("О2").s
	for s in range(0, int(g.total), 4):
		if absf(s - bridge) < 10.: continue  # the deck spans the gully
		climb = maxf(climb, absf(c.elevation(Vector2(0., g.seam + s + 4.)) - c.elevation(Vector2(0., g.seam + s))) / 4.)
	_check("road grade stays drivable (< 16 %)", climb < .16, climb)
	# Collision matches the painted ground (heightmap orientation and scale).
	var space := game.get_world_3d().direct_space_state
	var off := 0.
	var probes := 0
	for s in [30., 200., 420., 600., 760., 1000., 1120., 1300., 1500.]:
		for lat in [0., 2.5, -9., 25.]:
			var w := g.station_to_world(Vector2(lat, g.seam + s))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(w.x, 400., w.y), Vector3(w.x, -200., w.y), 1))
			if hit.is_empty():
				off = 99.
				continue
			probes += 1
			var e := absf(hit.position.y - c.height_at(w.x, w.y))
			if e > .12: print("  probe s=", s, " lat=", lat, " err=", e)
			off = maxf(off, e)
	_check("ground collision under the painted ground", off < .12 and probes >= 30, [off, probes])
	var S := RallyCourse.Surface
	var puddle: float = _mark("О1").s
	_check("surfaces: asphalt at the seam, dirt road, mud puddle, grass slope",
		_surf(10., 0.) == S.ASPHALT and _surf(400., 0.) == S.DIRT and _surf(puddle, 1.4) == S.MUD and _surf(150., 14.) == S.GRASS,
		[_surf(10., 0.), _surf(400., 0.), _surf(puddle, 1.4), _surf(150., 14.)])
	var ls := c.locate(g.station_to_world(Vector2(1.5, g.seam + 777.)))
	_check("locate round-trips on the mountain road", absf(ls.x - 1.5) < .3 and absf(ls.y - g.seam - 777.) < .5, ls)
	if "--quick" in OS.get_cmdline_user_args():
		print("GOMIS %d checks, %d failed" % [checked, failures])
		quit(failures)
		return
	await _drive_up()
	print("GOMIS %d checks, %d failed" % [checked, failures])
	quit(failures)


func _mark(prefix: String) -> Dictionary:
	for m in g.marks:
		if String(m.label).begins_with(prefix): return m
	return {}


func _surf(s: float, lat: float) -> int:
	var w := g.station_to_world(Vector2(lat, g.seam + s))
	return c.surface_at(Vector3(w.x, 0, w.y))


func _yard(a: float, lat: float) -> Vector2:
	var Y: Dictionary = g.yard
	var h := deg_to_rad(float(Y.h))
	return g.to_world(Vector2(Y.x, Y.y) + Vector2(cos(h), sin(h)) * a + Vector2(sin(h), -cos(h)) * lat)


## Autopilot from the end of the Mestia fields to the unloading zone.
func _drive_up() -> void:
	var s0 := 600.
	var p := c.pose(s0)
	p.origin += Vector3.UP * (game.car.tune.ride_height() + .25)
	game.car.reset_to(p, true)
	run.station = s0
	run.last_s = s0
	run.gate = c.checks.size() - 1
	_release()
	await _ticks(30)
	var rescues: int = game.recoveries
	var best := s0
	var t := 0
	var finish: float = c.checks[-1]
	var done := false
	var maxlat := 0.
	var maxat := 0.
	var marks := {}
	var perf := "--perf" in OS.get_cmdline_user_args()
	var spans := {}
	var frame := Engine.get_process_frames()
	var last := Time.get_ticks_usec()
	while t < 120 * 420:
		t += 1
		var st: float = run.station
		if perf and Engine.get_process_frames() != frame:
			frame = Engine.get_process_frames()
			var now := Time.get_ticks_usec()
			var k := int(floorf((st - g.seam) / 100.))
			if not k in spans: spans[k] = [[], 0, 0]
			spans[k][0].append((now - last) / 1000.)
			if now - last > 150000: print("HITCH %.0f ms at local s %.1f" % [(now - last) / 1000., st - g.seam])
			spans[k][1] = maxi(spans[k][1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			spans[k][2] = maxi(spans[k][2], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000)
			last = now
		best = maxf(best, st)
		if run.gate == 0 and best > finish - 20. or run.phase == AlpineRun.Phase.STOP:
			done = best > finish - 20.
			if not done: print("  run stopped at station ", snappedf(best, .1), " phase ", run.phase)
			break
		if st > g.seam + 20. and st < g.seam + g.total:
			if absf(run.lateral) > maxlat: maxat = st - g.seam
			if absf(run.lateral) > 6. and t % 60 == 0: print("  OFF lateral %.1f at local s %.1f v=%.1f" % [run.lateral, st - g.seam, game.car.speed])
			maxlat = maxf(maxlat, absf(run.lateral))
		for k in [500., 900., 1200., 1500., 1800., 2100.]:
			if st > k and not k in marks:
				marks[k] = t / 120.
				print("  s=", k, " t=", snappedf(t / 120., .1), " v=", snappedf(game.car.speed, .1), " rescues=", game.recoveries - rescues)
		var speed: float = game.car.speed
		var look := clampf(speed * .8, 5., 13.)
		var aim := c.point(st + look)
		# In the yard: keep right of the roundabout island, then into the zone.
		var yard_s: float = g.seam + g.total + 27.
		if st > yard_s - 22.:
			aim = _yard(10., 5.5) if st < yard_s + 4. else _yard(13., 0.)
		var pos := Vector2(game.car.position.x, game.car.position.z)
		var face := Vector2(-game.car.basis.z.x, -game.car.basis.z.z)
		var angle := face.angle_to(aim - pos)
		# Speed from the turn ahead: hairpins ~5 m/s, open road 15 m/s.
		var turn := 0.
		for d in [6., 12., 20., 28.]:
			turn = maxf(turn, absf(c.direction(st).angle_to(c.direction(st + d))) / d * 10.)
		var target := clampf(15. - turn * 9., 4.6, 15.)
		if st > finish - 45.: target = 5.
		var steer := clampf(angle * 2.2 + game.car.angular_velocity.y * .1, -1, 1)
		Input.action_press(&"steer_left", maxf(-steer, 0))
		Input.action_press(&"steer_right", maxf(steer, 0))
		Input.action_press(&"throttle", clampf((target - speed) * .5, 0, 1))
		Input.action_press(&"brake", clampf((speed - target) * .6, 0, 1))
		await physics_frame
	_release()
	var keys := spans.keys()
	keys.sort()
	for k in keys:
		var a: Array = spans[k][0]
		a.sort()
		print("SPAN local %d00 m: p50=%.1f p95=%.1f max=%.1f draws=%d prims=%dk" % [k, a[a.size() / 2], a[int(a.size() * .95)], a[-1], spans[k][1], spans[k][2]])
	print("  drive: best station ", snappedf(best, .1), " of ", snappedf(finish, .1), " in ", snappedf(t / 120., .1), " s; max lateral ", snappedf(maxlat, .01), " at local s ", snappedf(maxat, .1))
	_check("autopilot reaches the warehouse from the Mestia fields", done, [best, finish, t / 120.])
	_check("no recoveries on the way up", game.recoveries - rescues == 0, game.recoveries - rescues)
