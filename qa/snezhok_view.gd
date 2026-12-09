extends SceneTree
## «Снежок» from the angles of concept_v3/car_v5/A.png: front 3/4, profile,
## rear 3/4 (empty, «Покатушки»), then loaded with Pippo in the yard.
## Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	var rec:=folder.path_join("sn-%d.cfg" % OS.get_process_id())
	var save:=ConfigFile.new()
	save.set_value("move","intro_seen",true)
	save.save(rec.get_basename()+"-move.cfg")
	g=load("res://main.tscn").instantiate()
	g.record_path=rec
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.ride()
	await create_timer(1.5).timeout
	g.alpine_ui.hide_hud=true
	g.camera.set_process(false)
	var car:=r.car
	for view in [["a-front",Vector3(-4.6,1.25,-5.2),Vector3(0,.55,-.4),34.],
			["b-side",Vector3(-8.6,.95,0),Vector3(0,.6,0),30.],
			["c-rear",Vector3(-4.4,1.9,5.6),Vector3(0,.7,.3),34.]]:
		var eye:=car.to_global(view[1])
		var look:=car.to_global(view[2])
		g.camera.global_transform=Transform3D(Basis.looking_at(look-eye),eye)
		g.camera.fov=view[3]
		await shot(view[0])
	g.alpine_ui.hide_hud=false
	r.to_order()
	var t0:=Time.get_ticks_msec()
	while r.loaded<3 and Time.get_ticks_msec()-t0<15000:
		if r.asking: r.more()
		await process_frame
	await create_timer(1.2).timeout
	g.alpine_ui.hide_hud=true
	await shot("d-loaded")
	quit()


func shot(label: String) -> void:
	for j in 6: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
