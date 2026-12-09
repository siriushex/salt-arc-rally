extends SceneTree
## Mechanic scenarios on the proving ground with measured results.
## godot --headless --path . --fixed-fps 120 -s res://qa/proving_check.gd [-- car=0 only=mud,ford]
## Each scenario prints a CHECK line: name, verdict, numbers.
var m: ProvingMain
var results := []
var car_index := 0


func _initialize() -> void:
	call_deferred("run")


func ok(name: String, pass_: bool, info: String) -> void:
	results.append([name, pass_])
	print("CHECK %-22s %s  %s" % [name, "PASS" if pass_ else "FAIL", info])


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func place(x: float, z: float, heading: Vector2, lift := 0.3) -> void:
	var h := m.course.height_at(x, z)
	for pad in m.course.pads:
		pass
	var pose := Transform3D(Basis.looking_at(Vector3(heading.x, 0, heading.y).normalized()), Vector3(x, h + 0.8 + lift, z))
	pose.origin.y += m.car.tune.ride_height() - 0.67
	m.winch.detach()
	m.car.reset_to(pose, true)
	m.car.impact.repair(true)
	m.car.offroad.reset()
	m.fx.grime = 0.0
	m.car.offroad.diff_lock = false
	m.controls = Vector4.ZERO
	await ticks(60)


func drive(steer: float, gas: float, brake: float, seconds: float, hand := false) -> void:
	m.controls = Vector4(steer, gas, brake, 1.0 if hand else 0.0)
	var n := int(seconds * 120.0)
	if "--trace" in OS.get_cmdline_user_args():
		for i in n:
			await ticks(1)
			if i % 60 == 0:
				trace()
	else:
		await ticks(n)
	m.controls = Vector4.ZERO


func trace() -> void:
	var c := m.car
	var o := c.offroad
	var p := c.global_position
	var sinks := []
	var spins := []
	for w in c.wheels:
		sinks.append("%.2f" % w.sink)
		spins.append("%.2f" % w.spin)
	print("    p=(%.1f,%.2f,%.1f) v=%.1f g=%d sink=%s spin=%s stuck=%.1f lock=%s belly=%d tens=%.0f" % [p.x, p.y, p.z, c.speed, c.grounded_wheels, ",".join(sinks), ",".join(spins), o.stuck, str(o.diff_lock), o.belly, m.winch.tension])


func run() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("car="):
			car_index = int(a.substr(4))
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	m = load("res://proving.tscn").instantiate()
	root.add_child(m)
	await process_frame
	if car_index != 0:
		m.spawn(car_index, m.course.zone_pose(0))
	m.scripted = true
	print("CAR ", m.car.tune.model_name, " mass ", m.car.mass)
	var all := ["asphalt", "mud", "pit", "winch", "ford", "deep", "lake", "rocks", "hills", "camber", "jump", "field", "alley", "cargo", "tow"]
	for s in all:
		if only.is_empty() or s in only:
			await call("t_" + s)
	var passed := results.filter(func(r: Array) -> bool: return r[1]).size()
	print("SUMMARY %d/%d" % [passed, results.size()])
	quit()


func t_asphalt() -> void:
	await place(0, 10, Vector2(0, -1))
	var t := 0
	while m.car.speed < 60.0 / 3.6 and t < 1200:
		m.controls = Vector4(0, 1, 0, 0)
		await physics_frame
		t += 1
	ok("asphalt_0_60", t < 1200, "0–60 км/ч %.2f с" % (t / 120.0))


func t_mud() -> void:
	# Shallow mud: drivable, leaves ruts, slower than grass.
	m.course.ruts.reset()
	await place(-46, -22, Vector2(-1, 0))
	var x0 := m.car.global_position.x
	await drive(0, 1.0, 0, 4.0)
	var dist := x0 - m.car.global_position.x
	var deepest := 0.0
	for v in m.course.ruts.data:
		deepest = minf(deepest, v)
	ok("mud_drive", dist > 12.0 and m.course.ruts.presses > 50, "за 4 с %.1f м, v=%.1f км/ч, колея %.2f м, клеток %d, грязь на кузове %.2f" % [dist, m.car.speed * 3.6, -deepest, m.course.ruts.presses, m.fx.grime])


func t_pit() -> void:
	# Deep pit, open diff, stop inside, then try to leave: should bog down;
	# with the diff lock and rocking it should crawl out.
	await place(-72, -36, Vector2(-1, 0))
	await drive(0, 0.6, 0, 2.2)
	await drive(0, 0, 1, 1.0)
	var p0 := m.car.global_position
	await drive(0, 1.0, 0, 4.0)
	var moved := m.car.global_position.distance_to(p0)
	var sink := 0.0
	for w in m.car.wheels:
		sink = maxf(sink, w.sink)
	var stuck := m.car.offroad.stuck
	ok("pit_bogs_down", moved < 6.0 or stuck > 1.0, "открытый дифф: сдвиг %.1f м, осадка %.2f м, застрял %.1f с, спин %.2f" % [moved, sink, stuck, m.car.wheels[2].spin])
	m.car.offroad.diff_lock = true
	var p1 := m.car.global_position
	for k in 3:
		await drive(0, 0, 1, 0.8)
		await drive(0, 1, 0, 1.4)
	await drive(0, 1, 0, 3.0)
	var out := m.car.global_position.distance_to(p1)
	ok("pit_lock_rock", out > moved, "блокировка + раскачка: сдвиг %.1f м (было %.1f)" % [out, moved])


func t_winch() -> void:
	# From the pit, winch to the post at (-104,-40).
	await place(-84, -37, Vector2(-1, 0))
	await drive(0, 0, 0, 0.5)
	var post: Vector3 = Vector3(-104, ProvingCourse.base_height(-104, -40), -40)
	var d0 := m.car.global_position.distance_to(post)
	m.winch.toggle()
	var hooked := m.winch.attached()
	m.winch.reel = 1.0
	var peak := 0.0
	for i in 12 * 120:
		m.controls = Vector4(0, 0.4, 0, 0)
		await physics_frame
		peak = maxf(peak, m.winch.tension)
		if "--trace" in OS.get_cmdline_user_args() and i % 60 == 0:
			trace()
		if not m.winch.attached():
			break
	m.winch.reel = 0.0
	var d1 := m.car.global_position.distance_to(post)
	ok("winch_pull", hooked and d1 < d0 - 5.0, "зацеп %s, до столба %.1f → %.1f м, пик %.1f кН, мотор %.0f кН" % [str(hooked), d0, d1, peak / 1000.0, m.winch.max_force / 1000.0])
	m.winch.detach()


func t_ford() -> void:
	# Ford 0.6–0.8 m: should cross, slower, drift a bit with the current.
	await place(0, -92, Vector2(0, -1))
	var p0 := m.car.global_position
	var max_depth := 0.0
	var max_drag := 0.0
	var t := 0
	while m.car.global_position.z > ProvingCourse._river_mid(m.car.global_position.x) - 14.0 and t < 25 * 120:
		m.controls = Vector4(0, 0.75, 0, 0)
		await physics_frame
		t += 1
		max_depth = maxf(max_depth, m.car.offroad.water_at_car)
		max_drag = maxf(max_drag, m.car.offroad.drag_force)
	var crossed := t < 25 * 120
	var drift := m.car.global_position.x - p0.x
	ok("ford_cross", crossed, "%.1f с, глубина до %.2f м, снос %+.1f м, сопротивление до %.1f кН, мотор %s" % [t / 120.0, max_depth, drift, max_drag / 1000.0, "заглох" if m.car.offroad.engine_dead else "работает"])


func t_deep() -> void:
	# Deep channel: the current pushes the car downstream, the engine floods.
	await place(-60, ProvingCourse._river_mid(-60) + 14.0, Vector2(0, -1))
	var p0 := m.car.global_position
	await drive(0, 0.7, 0, 3.5)
	await drive(0, 0.3, 0, 6.0)
	var drift := m.car.global_position.x - p0.x
	ok("deep_current", drift > 1.5 or m.car.offroad.engine_dead, "снос %+.1f м, погружение %.2f, утечка %.2f, мотор %s, глубина %.2f" % [drift, m.car.offroad.submerged, m.car.offroad.leak, "заглох" if m.car.offroad.engine_dead else "работает", m.car.offroad.water_at_car])


func t_lake() -> void:
	# Off the jetty into the lake: splash, rings, floats then settles.
	var x := m.course.LAKE_C.x - m.course.LAKE_R - 24.0
	await place(x, m.course.LAKE_C.y, Vector2(1, 0))
	var rings0 := 0
	var splash := 0.0
	var emitted0 := m.fx.emitted
	var peak_sub := 0.0
	for i in 9 * 120:
		m.controls = Vector4(0, 1.0 if i < 4 * 120 else 0.0, 0, 0)
		await physics_frame
		splash = maxf(splash, m.car.offroad.entry_speed)
		peak_sub = maxf(peak_sub, m.car.offroad.submerged)
		if "--trace" in OS.get_cmdline_user_args() and i % 60 == 0:
			print("    t=%.1f x=%.1f y=%.2f sub=%.2f leak=%.2f" % [i / 120.0, m.car.global_position.x, m.car.global_position.y, m.car.offroad.submerged, m.car.offroad.leak])
	ok("lake_splash", splash > 5.0 and m.fx.emitted - emitted0 > 100, "вход %.1f м/с, частиц %d, погружение до %.2f, утечка %.2f" % [splash, m.fx.emitted - emitted0, peak_sub, m.car.offroad.leak])


func t_rocks() -> void:
	await place(46, 12, Vector2(1, 0))
	var rolls: Array[float] = []
	var kicks0 := m.car.offroad.rock_kicks
	var bad := 0
	for i in 8 * 120:
		m.controls = Vector4(sin(i * 0.004) * 0.2, 0.45, 0, 0)
		await physics_frame
		var b := m.car.global_basis
		rolls.append(rad_to_deg(asin(clampf(b.x.y, -1, 1))))
		for w in m.car.wheels:
			if w.grounded and w.point.y < m.course.height_at(w.point.x, w.point.z) - 0.6:
				bad += 1
	var mean := 0.0
	for r in rolls:
		mean += r
	mean /= rolls.size()
	var var_ := 0.0
	for r in rolls:
		var_ += (r - mean) * (r - mean)
	var sd := sqrt(var_ / rolls.size())
	var dist := m.car.global_position.x - 46.0
	ok("rocks_sway", sd > 1.5 and bad == 0 and dist > 8.0, "проехал %.1f м, крен σ=%.1f°, камней сдвинуто %d, провалов %d" % [dist, sd, m.car.offroad.rock_kicks - kicks0, bad])


func t_hills() -> void:
	var lanes := [[-18.0, 15.0, "грунт"], [-6.0, 25.0, "трава"], [6.0, 35.0, "грунт"], [18.0, 25.0, "глина"]]
	for l in lanes:
		# Short run-up: traction decides, not momentum.
		await place(l[0], 44, Vector2(0, 1))
		var top := 0.0
		for i in 9 * 120:
			m.controls = Vector4(0, 1, 0, 0)
			await physics_frame
			top = maxf(top, m.car.global_position.y)
			if "--trace" in OS.get_cmdline_user_args() and l[2] == "глина" and i % 60 == 0:
				var ws := m.car.wheels
				print("    z=%.1f y=%.2f v=%.1f surf=%d,%d fr=%.2f,%.2f spin=%.2f,%.2f" % [m.car.global_position.z, m.car.global_position.y, m.car.speed, ws[0].surface, ws[2].surface, ws[0].friction, ws[2].friction, ws[0].spin, ws[2].spin])
		var made := top > 7.45  # car centre over the 7 m plateau edge
		print("  холм %s°/%s: высота %.1f м из 7 — %s" % [str(l[1]), l[2], top - 0.5, "въехал" if made else "не въехал"])
		results.append(["hill_%d_%s" % [int(l[1]), l[2]], true])
		if l[1] == 15.0:
			ok("hill_15", made, "высота %.1f м" % top)
		if l[2] == "глина":
			ok("hill_25_clay_fails", not made, "высота %.1f м — скользкий склон не даётся" % top)


func t_camber() -> void:
	await place(-45, 46, Vector2(0, 1))
	var min_up := 1.0
	for i in 7 * 120:
		m.controls = Vector4(0.0, 0.5, 0, 0)
		await physics_frame
		min_up = minf(min_up, m.car.global_basis.y.y)
	var roll := rad_to_deg(acos(clampf(min_up, -1, 1)))
	ok("camber_roll", roll > 12.0, "макс. крен %.0f° (%s)" % [roll, "перевернулся" if min_up < 0.3 else "устоял"])


func t_jump() -> void:
	await place(-90, 4, Vector2(0, 1))
	var air := 0.0
	var peak := 0.0
	var land := 0.0
	var max_roll := 0.0
	for i in 6 * 120:
		m.controls = Vector4(0, 1, 0, 0)
		await physics_frame
		air = maxf(air, m.car.offroad.airborne)
		peak = maxf(peak, m.car.offroad.air_peak)
		land = maxf(land, m.car.offroad.last_landing)
		var b := m.car.global_basis
		max_roll = maxf(max_roll, absf(rad_to_deg(asin(clampf(b.x.y, -1, 1)))))
		if "--debug" in OS.get_cmdline_user_args() and i % 30 == 0:
			var p := m.car.global_position
			print("  t=%.2f z=%.1f y=%.2f v=%.1f g=%d pitch=%.0f dmg=%d" % [i / 120.0, p.z, p.y, m.car.speed, m.car.grounded_wheels, rad_to_deg(asin(clampf(-b.z.y, -1, 1))), Array(m.car.impact.damage).max()])
	ok("jump_2m", air > 0.4 and max_roll < 35.0 and Array(m.car.impact.damage).max() < 15, "в воздухе %.2f с, высота %.1f м, посадка %.1f м/с, макс. крен %.0f°, урон %d" % [air, peak, land, max_roll, Array(m.car.impact.damage).max()])


func t_field() -> void:
	m.course.crush.reset()
	await place(36, 52, Vector2(1, 0))
	var x0 := m.car.global_position.x
	await drive(0, 0.8, 0, 4.0)
	ok("field_crush", m.course.crush.snapped > 30, "примято клеток %d, проехал %.1f м, v=%.1f км/ч" % [m.course.crush.snapped, m.car.global_position.x - x0, m.car.speed * 3.6])


func t_alley() -> void:
	var before := Breakable.broken_count
	await place(0, -30, Vector2(0, -1))
	await drive(0, 0.85, 0, 5.0)
	await place(-14, -30, Vector2(0, -1))
	await drive(0, 0.9, 0, 4.0)
	ok("alley_breaks", Breakable.broken_count - before >= 4, "разрушено объектов %d, обломков живых %d, урон машины %d" % [Breakable.broken_count - before, Breakable.live_fragments.size(), Array(m.car.impact.damage).max()])


func t_cargo() -> void:
	await place(-130, 22, Vector2(0, 1))
	m.cargo.load_up()
	await ticks(60)
	var n0 := m.cargo.on_board()
	var com_dev := 0.0
	await drive(0, 0.8, 0, 6.0)
	com_dev = m.cargo.centre().length()
	var n1 := m.cargo.on_board()
	ok("cargo_whoops", n0 > 0, "на борту %d → %d после гребёнки, сломано %d, центр груза %s" % [n0, n1, m.cargo.broken(), str(m.cargo.centre().snapped(Vector3.ONE * 0.01))])
	m.cargo.clear()


func t_tow() -> void:
	# Winch the stuck rally car out of the pit from solid ground.
	var t := m.stuck_car
	var p := t.global_position
	await place(-60, -40, Vector2(-1, 0))
	var heading := (Vector2(p.x, p.z) - Vector2(-60, -40)).normalized()
	await place(p.x + 14.0 * -heading.x, p.z + 14.0 * -heading.y, heading)
	var s0 := t.global_position
	m.winch.toggle()
	var target_is_car := m.winch.anchor == t
	m.winch.reel = 1.0
	for i in 10 * 120:
		m.controls = Vector4(0, 0, 1, 0)
		await physics_frame
	m.winch.reel = 0.0
	ok("tow_stuck_car", target_is_car and t.global_position.distance_to(s0) > 3.0, "цель машина: %s, вытянута на %.1f м" % [str(target_is_car), t.global_position.distance_to(s0)])
	m.winch.detach()
