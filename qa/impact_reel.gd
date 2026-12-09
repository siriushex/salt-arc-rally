extends SceneTree
var game: SaltArcRally
var folder := OS.get_environment("RALLY_TEST_DIR")
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if folder.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder.path_join("clips"))
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = folder.path_join("reel-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await create_timer(.72).timeout
	game.garage.open()
	for i in [0,1,2]:
		game.garage.choose(i)
		game.garage.cargo.button_pressed = i==2
		await _clip("showroom-%d" % i,32)
	game.garage.close()
	game.start_range(2,0,62.,90.)
	game.camera.set_process(false)
	game.camera.look_at_from_position(Vector3(-73,5.2,54.8),Vector3(-77.4,2.6,48.))
	game.camera.fov = 45.
	await _clip("cargo",111)
	print("CRASH ",game.car.impact.damage," lost=",game.range_test.cargo.lost)
	game.start_range(1,0,65.,90.)
	await _clip("crash",120)
	print("ROADSTER ",game.car.impact.damage)
	game.exit_range(1)
	game.camera.set_mode(2)
	game.hud.camera_mode = 2
	game.hud.hide()
	game.moving.hide()
	game._world.set_labels(false)
	await create_timer(.45).timeout
	Input.action_press(&"throttle",.39)
	for i in [0,1,2,3,4,5,6]:
		game.lab.set_style(i)
		if i==1: game.lab.change("filter/compare",true)
		print("STYLE ",RallyLooks.NAMES[i])
		await _clip("style-%d" % i,34)
	Input.action_release(&"throttle")
	game.hud.show()
	game.lab.set_style(1)
	game._styles()
	await _clip("compare",51)
	print("FRAMES ",count)
	quit()


func _clip(label: String,n: int) -> void:
	await process_frame
	for i in n:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if i==n-8: img.save_png(folder.path_join(label+".png"))
		img.save_jpg(folder.path_join("clips/%05d.jpg" % count),.94)
		count += 1
	print("RECORDED ",label," ",count)
