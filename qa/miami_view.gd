extends SceneTree
var game: SaltArcRally
var destination := OS.get_environment("RALLY_TEST_DIR")
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if destination.is_empty():
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = destination.path_join("render-tests.cfg")
	root.add_child(game)
	await create_timer(1.0).timeout
	await _shot("start")
	game.moving.interact()
	await create_timer(.7).timeout
	await _shot("load")
	game._toggle_lab()
	await create_timer(.5).timeout
	await _shot("lab")
	game.lab.show_section(4)
	game.lab.change("vehicle/Tesla Cybertruck/albedo_color",Color("#a13229"))
	game.lab.rebuild()
	await create_timer(.36).timeout
	await _shot("paint")
	game.lab.show_section(5)
	await create_timer(.25).timeout
	await _shot("light")
	game.lab.reset_all()
	game._toggle_lab()
	game.camera.set_mode(2)
	await create_timer(.45).timeout
	await _shot("street")
	game.hud.hide()
	game.camera.set_process(false)
	for view in [["district",Vector3(-115,39,25),Vector3(-97,1,-18)],["north",Vector3(23,52,153),Vector3(41,1,205)],["forest",Vector3(-132,9,176),Vector3(-52,1,177)],["field",Vector3(63,5,176),Vector3(111,1,181)]]:
		game.camera.look_at_from_position(view[1],view[2])
		game.camera.fov=58
		await create_timer(.23).timeout
		await _shot(view[0])
	game.camera.set_process(true)
	game.camera.set_mode(0)
	var p := Vector3(-101,0,-49)
	p.y = game.course.height_at(p.x,p.z)+1.0
	game.car.reset_to(Transform3D(Basis.looking_at(Vector3.RIGHT),p))
	await create_timer(.65).timeout
	Input.action_press(&"throttle")
	await create_timer(3.22).timeout
	Input.action_press(&"steer_left",.75)
	Input.action_press(&"handbrake")
	await create_timer(.52).timeout
	await _shot("sand")
	Input.action_release(&"handbrake")
	Input.action_release(&"throttle")
	Input.action_release(&"steer_left")
	quit()

func _shot(key: String) -> void:
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.resize(1024,576,Image.INTERPOLATE_LANCZOS)
	picture.save_png(destination.path_join(key+".png"))
	print(key," fps=",Engine.get_frames_per_second()," pos=",game.car.position," puffs=",game.tyres.puffs_emitted)
