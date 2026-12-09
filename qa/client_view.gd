extends SceneTree
## All five items stand at Nino's door (no drive): the photo view and a high
## view of the yard. Args: prefix. Window size from --resolution.
var folder:=OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	var prefix:=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else ""
	var g: SaltArcRally=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("cv-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.skip_intro()
	while r.phase!=AlpineRun.Phase.PACK: await process_frame
	while r.next_key()!="" and not r.house_fall:
		while not r.asking: await process_frame
		var was:=r.loaded
		r.more()
		while r.loaded==was and not r.house_fall: await process_frame
	var all:=[]
	for i in r.stack.keys.size(): all.append(i)
	r._unload_to_client(all)
	g.camera.set_process(false)
	r.automatic=false
	r.phase=AlpineRun.Phase.RESULT
	g.alpine_ui.hide()
	for v in [["photo",r._photo_view()],["yard",_yard(r)]]:
		g.camera.global_transform=v[1]
		for j in 8: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(prefix+"client-"+v[0]+".png"))
		print("shot ",v[0])
	quit()


func _yard(r: MoveRun) -> Transform3D:
	var s:=r.c.length-4.
	var e2:=r.c.road(s+2.,3.5)
	var eye:=Vector3(e2.x,r.c.height_at(e2.x,e2.y)+6.,e2.y)
	var l2:=r.c.road(s,-5.8)
	var look:=Vector3(l2.x,r.c.height_at(l2.x,l2.y),l2.y)
	return Transform3D(Basis.looking_at(look-eye),eye)
