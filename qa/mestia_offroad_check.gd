extends "res://qa/moving_check.gd"
## Off-road on the real Mestia long road (route 1): the logging-track bog,
## the road ford, the deep old ford with current, free roaming in the valley.
## RALLY_TEST_DIR=<dir> godot --headless --fixed-fps 120 --path . -s qa/mestia_offroad_check.gd

var c: AlpineCourse
var wild: MestiaWild


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("offroad-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(30)
	game.play_move(false)
	await _ticks(60)
	(game.chapter as MoveRun).ride()
	await _ticks(120)
	c = game.course as AlpineCourse
	_check("long road with off-road physics", c != null and c.route == 1 and game.car.offroad != null, [c, game.car.offroad])
	var q := c.locate(c.road(300., c.logging_x(300.)))
	_check("logging track is mud, road is firm", c.surface_at(_at(300., c.logging_x(300.))) == RallyCourse.Surface.MUD and c.mud_depth(_at(300., 0.).x, _at(300., 0.).z) == 0.0, [q, c.mud_depth(_at(300., c.logging_x(300.)).x, _at(300., c.logging_x(300.)).z)])
	wild = game.find_child("MestiaWild", true, false) as MestiaWild
	if "--field" in OS.get_cmdline_user_args():  # quick loop: field checks only
		await _field()
		print("MESTIA OFFROAD %d checks, %d failed" % [checked, failures])
		quit(failures)
		return
	if "--props" in OS.get_cmdline_user_args():  # quick loop: breakables and tower climb
		await _props()
		print("MESTIA OFFROAD %d checks, %d failed" % [checked, failures])
		quit(failures)
		return
	if "--river" in OS.get_cmdline_user_args():  # quick loop: river checks only
		await _ford()
		await _deep_ford()
		print("MESTIA OFFROAD %d checks, %d failed" % [checked, failures])
		quit(failures)
		return
	_check("forest: mud patch cut into the ground, old lanes dug, Gela's UAZ", wild != null and wild.mud_cells > 300 and c.ruts != null and c.ruts.presses > 200 and wild.uaz != null and wild.anchors.size() >= 10,
		[wild.mud_cells if wild else -1, c.ruts.presses if c.ruts else -1, wild.anchors.size() if wild else -1])
	_clear_track()
	var presses := c.ruts.presses
	await _bog()
	_check("bog: tyres dig fresh ruts and fling clods", c.ruts.presses > presses + 100 and wild.fx.emitted > 50 and wild.fx.grime > 0.0, [c.ruts.presses - presses, wild.fx.emitted, wild.fx.grime])
	await _tow_gela()
	await _winch_out()
	await _ford()
	await _deep_ford()
	await _roam()
	await _field()
	await _props()
	print("MESTIA OFFROAD %d checks, %d failed" % [checked, failures])
	quit(failures)


func _at(s: float, off: float) -> Vector3:
	var p := c.road(s, off)
	return Vector3(p.x, c.height_at(p.x, p.y), p.y)


func _put(s: float, off: float, logging := false) -> void:
	var dir := c.direction(s)
	var pos := _at(s, off) + Vector3.UP * (game.car.tune.ride_height() + 0.25)
	if logging:
		var lp := c.logging_point(s)
		dir = (c.logging_point(s + 0.5) - c.logging_point(s - 0.5)).normalized()
		pos = Vector3(lp.x, c.height_at(lp.x, lp.y) + game.car.tune.ride_height() + 0.25, lp.y)
	game.car.reset_to(Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), pos), true)
	game.car.offroad.reset()
	_release()
	await _ticks(60)


func _release() -> void:
	for a in INPUTS:
		Input.action_release(a)


func _go(gas: float, seconds: float, probe: Callable = Callable()) -> void:
	_release()
	if gas > 0.0:
		Input.action_press(&"throttle", gas)
	for i in int(seconds * 120.0):
		await physics_frame
		if probe.is_valid():
			probe.call()
	_release()


func _bog() -> void:
	var s0 := 262.0
	await _put(s0, 0.0, true)
	var st := {"sink": 0.0, "mud": 0, "top": 0.0}
	await _go(1.0, 6.0, func() -> void:
		var n := 0
		for w in game.car.wheels:
			st.sink = maxf(st.sink, w.sink)
			if w.surface == RallyCourse.Surface.MUD: n += 1
		st.mud += n
		if n >= 3: st.top = maxf(st.top, game.car.speed))
	var q := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z))
	_check("logging mud: sinks, slow, leaves the road behind", st.sink > 0.06 and st.mud > 200 and st.top < 13.0 and game.recoveries == 0, [st, q, game.car.speed * 3.6])


func _ford() -> void:
	# The river is wide (RIVER_W): measure the wet span along the road first.
	var wet := 0.0
	var deepest := 0.0
	for k in 120:
		var p := c.point(c.RIVER - 30.0 + k * 0.5)
		if c.water_level(p.x, p.y) != -INF:
			wet += 0.5
			deepest = maxf(deepest, c.water_depth(p.x, p.y))
	_check("road ford: wide river, deeper channel mid-stream", wet >= 22.0 and deepest > 0.4 and deepest < 0.6, [wet, deepest])
	await _put(c.RIVER - c.RIVER_W - 8.0, 0.0)
	var fans0 := wild.fans_emitted
	var rings0 := wild.rings_made
	var drops0 := wild.fx.emitted
	var st := {"depth": 0.0, "wade": 0.0}
	await _go(0.75, 10.0, func() -> void:
		st.depth = maxf(st.depth, game.car.offroad.water_at_car)
		st.wade = maxf(st.wade, wild.wade_level))
	var q := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z))
	_check("road ford: wades through", q.y > c.RIVER + c.RIVER_W + 3.0 and st.depth > 0.15 and not game.car.offroad.engine_dead, [q, st])
	var sq := c.locate(Vector2(wild.ford_sign.x, wild.ford_sign.z))
	_check("old ford sign stands on dry bank", c.bank(sq) > 1.0 and c.water_level(wild.ford_sign.x, wild.ford_sign.z) == -INF, [sq, c.bank(sq)])
	_check("ford: Mestia spray fans and painted drops", wild.fans_emitted - fans0 > 40 and wild.fx.drop_scale > 1.0, [wild.fans_emitted - fans0])
	_check("ford: wading and river sound", st.wade > 0.2 and wild._loops.has("river") and wild._loops.has("wade"), [st.wade, wild._loops.keys()])
	_check("ford: river shader, bow-wave rings and spray", wild.water_mat != null and wild.water_mat.shader.resource_path.ends_with("mestia_water.gdshader") and wild.rings_made - rings0 > 5 and wild.fx.emitted - drops0 > 30,
		[wild.rings_made - rings0, wild.fx.emitted - drops0])


func _deep_ford() -> void:
	await _put(c.RIVER - c.RIVER_W - 8.0, c.DEEP_FORD)
	var x0 := game.car.global_position.x
	var st := {"depth": 0.0, "sub": 0.0, "drift": 0.0}
	# Drive like a player: aim at a point on the bar ahead, steering into the current.
	await _go(0.5, 16.0, func() -> void:
		var car := game.car
		var here := c.locate(Vector2(car.global_position.x, car.global_position.z))
		var aim := c.point(here.y + 7.0) + Vector2(c.DEEP_FORD, 0.0)
		var lx := (Vector3(aim.x, 0.0, aim.y) - car.global_position).dot(car.global_transform.basis.x)
		var k := clampf(absf(lx) * 0.35, 0.0, 1.0)
		Input.action_release(&"steer_left")
		Input.action_release(&"steer_right")
		if absf(lx) > 0.3: Input.action_press(&"steer_left" if lx < 0.0 else &"steer_right", k)
		var o := game.car.offroad
		st.n = int(st.get("n", 0)) + 1
		if "--trace" in OS.get_cmdline_user_args() and st.n % 60 == 0:
			print("  t=%.1f lat=%.1f s=%.1f bed=%.2f water=%.2f sub=%.2f v=%.1f lx=%.1f dead=%s" % [st.n / 120.0, here.x, here.y, c.elevation(here), o.water_at_car, o.submerged, car.speed, lx, o.engine_dead])
		st.depth = maxf(st.depth, o.water_at_car)
		st.sub = maxf(st.sub, o.submerged)
		st.hull = maxf(float(st.get("hull", 0.0)), wild.hull_wade)
		if o.water_at_car > 0.35: st.drift += game.car.linear_velocity.dot(o.flow_here.normalized()) / 120.0 if o.flow_here.length() > 0.1 else 0.0)
	var drift: float = st.drift
	var q := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z))
	_check("deep ford: door-deep, current pushes", st.depth > 0.5 and drift > 0.4, [q, st, drift, game.car.offroad.engine_dead])
	_check("deep ford: crosses the whole width", c.bank(q) > 0.5 and q.y > c.RIVER, [q, c.bank(q)])
	var ck: Vector4 = wild.water_mat.get_shader_parameter("car_k")
	_check("deep ford: foam round the hull, gone on the bank", st.hull > 0.8 and wild.hull_wade < 0.2 and ck.z < 0.2, [st.hull, wild.hull_wade, ck])


func _roam() -> void:
	var r0 := game.recoveries
	await _put(470.0, 55.0)
	await _go(0.6, 3.0)
	_check("valley: free roaming 55 m off the road", game.recoveries == r0, [game.recoveries, game.car.global_position])


## Bogged down at the bog, hook the nearest anchor ahead and pull out.
func _winch_out() -> void:
	await _put(c.BOG - 6.0, 0.0, true)
	await _go(0.7, 2.5)
	var stuck_v := game.car.speed
	var s0 := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z)).y
	# The fir ahead on the right of the bog.
	var tree: Node3D = null
	for a in wild.anchors:
		if a.name.begins_with("AnchorFir") and (tree == null or a.global_position.distance_to(game.car.global_position) < tree.global_position.distance_to(game.car.global_position)) \
				and (a.global_position - game.car.global_position).dot(-game.car.global_basis.z) > 3.0:
			tree = a
	wild.winch.hook(tree)
	var hooked := wild.winch.attached()
	var st := {"peak": 0.0}
	await _go(0.35, 7.0, func() -> void: st.peak = maxf(st.peak, wild.winch.tension))
	var s1 := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z)).y
	_check("winch: a fir pulls the bogged car on", hooked and s1 - s0 > 2.5 and st.peak > 3000.0 and not wild.winch.snapped,
		[tree.name if tree else "", stuck_v, s1 - s0, st.peak, game.car.global_position.distance_to(tree.global_position) if tree else -1.0])
	if wild.winch.attached(): wild.winch.toggle()


## Behind Gela's van: hook it, hold the handbrake, reel it back out of the bog.
func _tow_gela() -> void:
	var home := wild.uaz.global_position
	await _put(c.BOG - 9.0, 0.0, true)
	await _ticks(240)
	var settle := Vector2(wild.uaz.global_position.x - home.x, wild.uaz.global_position.z - home.z).length()
	wild.winch.toggle()
	var hooked := wild.winch.attached() and wild.winch.anchor == wild.uaz
	Input.action_press(&"handbrake")
	for i in 120 * 14:
		await physics_frame
		if wild.gela_freed: break
	_release()
	var moved := Vector2(wild.uaz.global_position.x - home.x, wild.uaz.global_position.z - home.z).length()
	_check("Gela's UAZ: stays put alone, the winch drags it out", settle < 0.6 and hooked and wild.gela_freed, [settle, hooked, moved, wild.winch.tension])
	if wild.winch.attached(): wild.winch.toggle()


## Nothing but the ground on the track lanes: a village tower or house moved
## onto it by the look pass would swallow the car (it happened at s≈256).
func _clear_track() -> void:
	var space := game.car.get_world_3d().direct_space_state
	var blocked := []
	var s := c.LOGGING.x + 2.0
	while s < c.LOGGING.w - 2.0:
		for side in [-1.6, 0.0, 1.6]:
			var p := c.logging_point(s, side)
			var h := c.height_at(p.x, p.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 30.0, p.y), Vector3(p.x, h - 2.0, p.y), 1))
			if hit.is_empty() or absf(hit.position.y - h) > 0.15:
				blocked.append([snappedf(s, 0.1), side, hit.get("collider")])
		s += 1.0
	_check("logging track lanes are clear of buildings and props", blocked.is_empty(), blocked.slice(0, 6))


## Field (offroad step 5): track with washboard and whoops, bale kicker, crops, cows.
func _fp(st: float, side := 0.0) -> Vector3:
	var p := c.point(st) + Vector2(c.field_x(st) + side, 0.0)
	return Vector3(p.x, c.height_at(p.x, p.y), p.y)


func _put_field(st: float, side := 0.0, aim := Vector3.INF) -> void:
	var at := _fp(st, side)
	var to := (aim if aim != Vector3.INF else _fp(st + 1.0, side)) - at
	to.y = 0.0
	game.car.reset_to(Transform3D(Basis.looking_at(to.normalized()), at + Vector3.UP * (game.car.tune.ride_height() + 0.25)), true)
	game.car.offroad.reset()
	_release()
	await _ticks(60)


## Steer toward the field track a few metres ahead.
func _follow(st: Dictionary) -> void:
	var car := game.car
	var here := c.locate(Vector2(car.global_position.x, car.global_position.z))
	var aim := _fp(here.y + 6.0)
	var lx := (aim - car.global_position).dot(car.global_transform.basis.x)
	Input.action_release(&"steer_left")
	Input.action_release(&"steer_right")
	if absf(lx) > 0.25: Input.action_press(&"steer_left" if lx < 0.0 else &"steer_right", clampf(absf(lx) * 0.4, 0.0, 1.0))
	st.s = here.y


func _field() -> void:
	var mid := (c.WASHBOARD.x + c.WASHBOARD.y) * 0.5
	var ys: Array[float] = []
	for k in 12: ys.append(_fp(mid + k * 0.5).y)
	var amp: float = ys.max() - ys.min()
	_check("field: dirt track off the road, washboard ripples", c.surface_at(_fp(500.0)) == RallyCourse.Surface.DIRT and c.road_dist(Vector2(c.field_x(500.0), 500.0)) > 30.0 and amp > 0.1 and wild.kicker != null,
		[c.surface_at(_fp(500.0)), amp])
	_check("field: wheat and corn planted, crush map on", wild.crop_count > 2500 and c.crush != null and wild.crop_mats.size() == 2, [wild.crop_count])
	# Washboard: the body shakes on the ripples, not on the smooth part before.
	var st := {"shake_wb": 0.0, "shake_flat": 0.0, "s": 0.0}
	await _put_field(c.FIELD_TRACK.y + 1.0)
	await _go(0.7, 6.0, func() -> void:
		_follow(st)
		var vy := absf(game.car.linear_velocity.y) + game.car.angular_velocity.length() * 0.3
		var key := "shake_wb" if st.s > c.WASHBOARD.x + 4.0 and st.s < c.WASHBOARD.y - 4.0 else ("shake_flat" if st.s < c.WASHBOARD.x - 1.0 else "")
		if key != "": st[key] = maxf(st[key], vy))
	_check("field: washboard rattles the car", st.shake_wb > st.shake_flat * 1.5 and st.shake_wb > 0.3, [st])
	# Kicker: full throttle from 30 m back, airborne, lands on its wheels.
	var r0 := game.recoveries
	var air := {"t": 0.0, "best": 0.0, "land": 0.0, "s": 0.0, "v": 0.0}
	await _put_field(c.KICKER - 32.0)
	await _go(1.0, 6.0, func() -> void:
		if air.best == 0.0 and air.t == 0.0: _follow(air)
		else:
			Input.action_release(&"steer_left")
			Input.action_release(&"steer_right")
		var down := 0
		for w in game.car.wheels: down += int(w.grounded)
		if down == 0 and game.car.global_position.distance_to(_fp(c.KICKER)) < 14.0:
			air.t += 1.0 / 120.0
			air.v = maxf(air.v, game.car.speed)
		elif air.t > 0.0:
			air.best = maxf(air.best, air.t)
			air.land = maxf(air.land, game.car.offroad.landing_event)
			air.t = 0.0)
	var up := game.car.global_basis.y.dot(Vector3.UP)
	_check("field: bale kicker throws the car, lands on its wheels", air.best > 0.35 and up > 0.7 and game.recoveries == r0, [air, up])
	# Crops: drive into the wheat, it stays flat behind and holds the car back.
	var snapped := c.crush.snapped
	var into := _qat(c.WHEAT.x + 8.0, c.CROP_X.x + 6.0)
	await _put_field(c.WHEAT.x + 8.0, 0.0, into)
	var crop := {"v_in": 0.0, "v": 0.0, "chaff": wild.chaff}
	await _go(0.8, 5.0, func() -> void:
		var o := game.car.offroad
		if o.wheel_crop[0] > 0.3 or o.wheel_crop[1] > 0.3:
			crop.v_in = maxf(crop.v_in, game.car.speed)
			crop.trail = game.car.global_position
		if "--trace" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 60 == 0:
			print("  crop v=%.1f wc=%.2f fxcar=%s em=%d" % [game.car.speed, o.wheel_crop[0], wild.fx.car, wild.fx.emitted])
		crop.v = maxf(crop.v, game.car.speed))
	var trail: Vector3 = crop.get("trail", Vector3.ZERO)
	var flat := c.crush.standing(trail.x, trail.z)
	_check("field: crops flatten under the car and stay down", c.crush.snapped - snapped > 150 and flat < 0.4 and wild.chaff - crop.chaff > 30,
		[c.crush.snapped - snapped, flat, wild.chaff - crop.chaff])
	_check("field: standing crop holds the car back", crop.v_in < 13.0, [crop])
	# Cow: a calm cow straight ahead, the car feels the shove.
	var herd: Node = wild._herd_node
	if herd == null:
		for n in wild.get_parent().get_children():
			if n != wild and n is MestiaLook and (n as MestiaLook)._herd: herd = (n as MestiaLook)._herd
	var cow: Dictionary = {}
	for b in herd._beasts:
		if not b.sheep:
			cow = b
			break
	herd.calm = true
	var cp: Vector3 = cow.pos
	var cd := c.direction(c.locate(Vector2(cp.x, cp.z)).y)
	var start := cp - Vector3(cd.x, 0.0, cd.y) * 12.0
	game.car.reset_to(Transform3D(Basis.looking_at(Vector3(cp.x - start.x, 0.0, cp.z - start.z).normalized()), Vector3(start.x, c.height_at(start.x, start.z) + game.car.tune.ride_height() + 0.25, start.z)), true)
	game.car.offroad.reset()
	await _ticks(60)
	var bumps := wild.cow_bumps
	var cv := {"peak": 0.0, "after": 99.0, "hit": false}
	await _go(0.7, 3.0, func() -> void:
		if wild.cow_bumps > bumps and not cv.hit:
			cv.hit = true
			cv.after = game.car.speed
		if not cv.hit: cv.peak = maxf(cv.peak, game.car.speed))
	herd.calm = false
	_check("field: a cow is a soft heavy shove", wild.cow_bumps > bumps and cv.after < cv.peak * 0.85, [cv, wild.cow_bumps - bumps])


func _qat(st: float, lat: float) -> Vector3:
	var p := c.point(st) + Vector2(lat, 0.0)
	return Vector3(p.x, c.height_at(p.x, p.y), p.y)


## ---- Step 6: breakables and the tower climb ---------------------------------

## Car on the road at (s, lat) heading down the road, already rolling.
func _shoot(st: float, lat: float, speed: float) -> void:
	var dir := c.direction(st)
	var at := _qat(st, lat) + Vector3.UP * (game.car.tune.ride_height() + 0.25)
	game.car.reset_to(Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), at), true)
	game.car.offroad.reset()
	_release()
	await _ticks(40)
	game.car.linear_velocity = Vector3(dir.x, 0, dir.y) * speed


func _alive(arts: String, near_s: float) -> Array:
	var out := []
	for b in wild.props.props:
		if is_instance_valid(b) and not b.is_queued_for_deletion() and String(b.name).begins_with(arts):
			if absf(c.locate(Vector2(b.global_position.x, b.global_position.z)).y - near_s) < 4.0:
				out.append(b)
	return out


func _climb_aim(along: float) -> Vector3:
	var pr := wild.props
	var p: Array = pr._climb_pt(along)
	return _qat(p[0].y, p[0].x)


func _props() -> void:
	var pr := wild.props
	var art := 0
	for b in pr.props:
		if b.model_mesh != null: art += 1
	_check("props: 30+ Mestia-kit breakables along the route", pr != null and pr.props.size() >= 30 and art == pr.props.size(), [pr.props.size() if pr else -1, art])
	var sq := Breakable.impact_of(Vector3(0, 0, -5), Vector3(0, 0, 1))
	var gl := Breakable.impact_of(Vector3(0, 0, -5), Vector3(1, 0, 0).rotated(Vector3.UP, 0.26))
	_check("props: a glancing blow counts for less than a square one", sq > gl * 1.6, [sq, gl])
	# Square hit at speed: the apple crate stack at the market stall goes.
	var before := pr.broken()
	await _shoot(-8.5, 5.5, 9.0)
	await _go(0.4, 2.5)
	_check("props: crates smashed by a square hit, apples roll", pr.broken() - before >= 2 and Breakable.live_fragments.size() > 10, [pr.broken() - before, Breakable.live_fragments.size()])
	# A slow knock only dents a mailbox and leans it away from the car.
	var boxes := _alive("mailbox", -43.8)
	await _shoot(-50.0, -5.3, 2.4)
	await _go(0.0, 2.5)
	var mb: Breakable = boxes[0] if boxes.size() else null
	_check("props: a slow knock leans the mailbox, it stays", mb != null and is_instance_valid(mb) and mb.health < 1.0 and mb._lean.length() > 0.03,
		[mb.health if mb and is_instance_valid(mb) else -1.0, mb._lean if mb and is_instance_valid(mb) else Vector3.ZERO, mb.last_impact if mb and is_instance_valid(mb) else -1.0])
	# Wine barrel bursts at speed; a milk churn only spills and rolls.
	var barrels := _alive("barrel", 60.7).size()
	await _shoot(52.0, 5.7, 10.0)
	await _go(0.3, 2.0)
	_check("props: a wine barrel bursts on a fast hit", _alive("barrel", 60.7).size() < barrels, [barrels, _alive("barrel", 60.7).size()])
	var churns := _alive("churn", 38.7)
	var c0: Vector3 = churns[0].global_position if churns.size() else Vector3.ZERO
	await _shoot(31.0, -5.4, 8.5)
	await _go(0.0, 2.0)
	var moved := 0.0
	for ch in churns:
		if is_instance_valid(ch): moved = maxf(moved, (ch as Breakable).global_position.distance_to(c0))
	var whole := 0
	for ch in churns:
		if is_instance_valid(ch) and not ch.is_queued_for_deletion(): whole += 1
	_check("props: churns are knocked flying but do not burst", whole == churns.size() and churns.size() == 4 and moved > 1.0, [churns.size(), whole, moved])
	# Tower climb: follow the crest from the road to the pad.
	var L := pr.climb_length()
	var start := _climb_aim(2.0)
	var to := _climb_aim(5.0) - start
	to.y = 0.0
	game.car.reset_to(Transform3D(Basis.looking_at(to.normalized()), start + Vector3.UP * (game.car.tune.ride_height() + 0.25)), true)
	game.car.offroad.reset()
	_release()
	await _ticks(60)
	var y0 := game.car.global_position.y
	var rec := game.recoveries
	var st := {"along": 0.0, "roll": 0.0, "top": -INF}
	await _go(1.0, 16.0, func() -> void:
		var car := game.car
		var k := c.climb_at(c.locate(Vector2(car.global_position.x, car.global_position.z)))
		st.along = maxf(st.along, k.y)
		var aim := _climb_aim(minf(k.y + 5.0, L))
		var lx := (aim - car.global_position).dot(car.global_transform.basis.x)
		Input.action_release(&"steer_left")
		Input.action_release(&"steer_right")
		if absf(lx) > 0.2: Input.action_press(&"steer_left" if lx < 0.0 else &"steer_right", clampf(absf(lx) * 0.5, 0.0, 1.0))
		if k.y / k.z > 0.3 and k.y / k.z < 0.58: st.roll = maxf(st.roll, absf(rad_to_deg(asin(clampf(car.global_transform.basis.x.y, -1.0, 1.0)))))
		st.top = maxf(st.top, car.global_position.y - y0))
	var pad_d := c.locate(Vector2(game.car.global_position.x, game.car.global_position.z)).distance_to(c.TOWER_PAD)
	_check("climb: up the rocky spur to the tower pad, a lean on the crossfall", st.top > 6.5 and (pad_d < 8.0 or st.along > L - 2.0) and st.roll > 5.0 and game.recoveries == rec,
		[st, pad_d, game.recoveries - rec, c.surface_at(game.car.global_position)])
