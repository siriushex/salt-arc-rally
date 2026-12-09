extends SceneTree
var game: SaltArcRally
var folder := OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if folder.is_empty():
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = folder.path_join("looks-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await create_timer(1.).timeout
	game.garage.open()
	for i in [2,0,1]:
		game.garage.choose(i)
		await capture("garage-%d" % i)
	game.garage.confirm.pressed.emit()
	game.camera.set_mode(2)
	game.hud.camera_mode = 2
	await create_timer(.6).timeout
	for i in 7:
		game.lab.set_style(i)
		await capture("look-%d" % i)
	game.lab.set_style(1)
	game._styles()
	game.lab.change("filter/compare",true)
	game.lab.rebuild()
	await capture("fine")
	game._toggle_lab()
	game.lab.set_style(0)
	game.start_range(1,0,61.,90.)
	await create_timer(1.75).timeout
	print("DAYLIGHT ",game.car.impact.damage," S=",game.car.impact.last_score)
	await capture("range")
	game.camera.set_process(false)
	var car := game.car
	var point := car.position
	var shift := car.global_basis*Vector3(3.,1.35,-4.7)
	if is_instance_valid(game.range_test.obstacle):
		game.range_test.obstacle.hide()
	game.camera.look_at_from_position(point+shift,point-car.global_basis.z*.7)
	game.camera.fov = 40.
	game.hud.hide()
	await capture("fold")
	game.hud.show()
	game.start_range(2,1,52.,90.)
	await create_timer(1.8).timeout
	print("TRUNK ",game.car.impact.damage," S=",game.car.impact.last_score)
	await capture("trunk")
	game.exit_range(2)
	game.car.impact.hit(866,1,Vector3(0,.1,-2.79),Vector3.BACK,27.,0.,1.,.7,.01,27.)
	await create_timer(1.8).timeout
	await capture("rescue")
	quit()


func capture(label: String) -> void:
	await create_timer(.42).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(folder.path_join(label+".png"))
	print("VIEW ",label)
