extends SceneTree
var game: SaltArcRally
var tmp := OS.get_environment("RALLY_TEST_DIR")
var n := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(tmp.path_join("frames"))
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("visual-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await create_timer(1.).timeout
	await _shot("start")
	game.atlas.open()
	await _shot("atlas",30)
	game.atlas.select(13)
	await _shot("night-map")
	game.atlas.demo.pressed.emit()
	var run := game.tour
	var prev := -1
	var clock := 0
	var taken := false
	while not run.done and run.seconds < 650.:
		await RenderingServer.frame_post_draw
		if run.index != prev:
			prev = run.index
			print("RENDER stage ",prev," at ",roundi(run.seconds))
			if prev in [0,3,7,8,10,12,14]:
				game.camera.set_mode(2)
			else:
				game.camera.set_mode(0)
			game.hud.camera_mode = game.camera.mode
			taken = false
		if clock % (11 if prev<8 else (4 if prev==14 else 7)) == 0:
			var img := root.get_texture().get_image()
			_frame(img)
			if not taken and run.stage_time>4.:
				img.save_png(tmp.path_join("stage-%02d.png" % prev))
				taken = true
		clock += 1
	await _shot("report",48)
	print("TOUR VIEW results=",run.results.size()," distance=",run.distance," frames=",n," failure=",run.failure)
	quit(0 if run.results.size()==15 and run.failure.is_empty() else 1)


func _shot(label: String,count := 0) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(tmp.path_join(label+".png"))
	for i in count:
		_frame(img)


func _frame(img: Image) -> void:
	img.save_jpg(tmp.path_join("frames/%05d.jpg" % n),.94)
	n += 1
