extends SceneTree
## Frames of Gomis Mta in the game (docs/plans/2026-12-09-gomis-track.md):
## chase-camera views at the sketch points B, C, D plus the seam, the bridge,
## the ridge and an overview. Location only: the car is hidden.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1600x900 -s qa/gomis_shots.gd
var g: SaltArcRally
var c: AlpineCourse
var r: GomisRoute
var folder := OS.get_environment("RALLY_TEST_DIR")
var cam: Camera3D


func _initialize() -> void:
	call_deferred("run")


func _wait(n: int) -> void:
	for i in n: await physics_frame


func _shot(name: String) -> void:
	await _wait(10)
	for j in 4: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("shot ", name)


## Chase-like view: 9.2 m behind and 3.3 m above the road at local station s.
func _chase(s: float, ahead := 12., back := 9.2, up := 3.3, side := 0.) -> void:
	var w0 := r.station_to_world(Vector2(side, r.seam + s - back))
	var w1 := r.station_to_world(Vector2(0., r.seam + s + ahead))
	cam.global_position = Vector3(w0.x, c.height_at(w0.x, w0.y) + up, w0.y)
	cam.look_at(Vector3(w1.x, c.height_at(w1.x, w1.y) + .9, w1.y))
	cam.fov = 62.


func _mark(prefix: String) -> Dictionary:
	for m in r.marks:
		if String(m.label).begins_with(prefix): return m
	return {}


func run() -> void:
	if folder.is_empty(): quit(2); return
	g = load("res://main.tscn").instantiate()
	g.record_path = folder.path_join("gs-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await _wait(30)
	g.play_move(false)
	await _wait(60)
	(g.chapter as MoveRun).ride()
	var run := g.chapter as MoveRun
	while run.phase != AlpineRun.Phase.ROAD: await physics_frame
	await _wait(60)
	c = g.course as AlpineCourse
	r = c.gomis
	g.car.freeze = true
	g.car.global_position += Vector3.DOWN * 500.
	g.car.visible = false
	cam = Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var sp: Dictionary = r.spans
	# The seam from the Mestia side: the asphalt runs out into the meadow road.
	var w0 := c.point(r.seam - 30.)
	var w1 := c.point(r.seam + 40.)
	cam.global_position = Vector3(w0.x, c.height_at(w0.x, w0.y) + 3.3, w0.y)
	cam.look_at(Vector3(w1.x, c.height_at(w1.x, w1.y) + .9, w1.y))
	cam.fov = 62.
	await _shot("g0-seam")
	_chase(float(sp["start straight"][0]) + 12.)
	await _shot("gB-climb-start")
	var h3: Dictionary = r.hairpins[2]
	_chase(float(h3.s_in) - 30., 20.)
	await _shot("gC-upper-hairpin")
	_chase(float(h3.s_in) + 12., 10., 7., 4.5)
	await _shot("gC2-in-hairpin")
	_chase(float(_mark("О2").s) - 14., 20.)
	await _shot("g5-bridge")
	_chase(float(_mark("О3").s) - 16., 20.)
	await _shot("g6-rockfall")
	_chase(float(sp["ridge crest"][0]) + 40., 25.)
	await _shot("g7-ridge")
	_chase(r.total - 10., 30.)
	await _shot("gD-village")
	# Overview from above the cloud sea, looking up the massif.
	var a := r.to_world(Vector2(r.x0 + 40., 120.))
	var t := r.to_world(Vector2(-150., 470.))
	cam.global_position = Vector3(a.x, r.base + 140., a.y)
	cam.look_at(Vector3(t.x, r.base + 40., t.y))
	cam.fov = 55.
	await _shot("gA-overview")
	quit(0)
