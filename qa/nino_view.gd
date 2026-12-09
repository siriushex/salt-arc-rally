extends SceneTree
## Close frames of Nino at the client's house after the delivery:
## front and three-quarter. Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("nv-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.automatic=true
	while r.phase!=AlpineRun.Phase.RESULT: await process_frame
	await create_timer(.5).timeout
	var nino: Node3D
	for s in g.find_children("Skin","",true,false):
		if s.get_parent()!=r.partner and String(s.get_parent().get_parent().name)!="AlpineCrew":
			var p:=s.get_parent() as Node3D
			if p.global_position.distance_to(r.car.global_position)>3.: nino=p
	if nino==null: print("NO NINO"); quit(1); return
	for c in root.find_children("*","CanvasLayer",true,false): (c as CanvasLayer).visible=false
	var cam:=Camera3D.new()
	g._stage.add_child(cam)
	cam.fov=35.
	var f:=nino.global_basis.z
	var side:=nino.global_basis.x
	for v in [["front",f*3.2],["three",f*2.4-side*2.]]:
		var target:=nino.global_position+Vector3.UP*.85
		cam.global_position=target+v[1]+Vector3.UP*.3
		cam.look_at(target)
		cam.make_current()
		for j in 3: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(prefix+"nino-"+v[0]+".png"))
		print("shot ",v[0])
	quit()
