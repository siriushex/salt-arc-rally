extends SceneTree
## Close frames of Pippo holding the laid-flat load and of his ragdoll:
## 1 parked side view, 2 in a turn, 3 ragdoll mid-air after the arch,
## 4 landed, 5 back on his feet. Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""
var cam: Camera3D


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("pv-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.automatic=true
	while r.phase!=AlpineRun.Phase.ROAD: await process_frame
	cam=Camera3D.new()
	g._stage.add_child(cam)
	cam.fov=42.
	# 1: three-quarter rear view while rolling slowly.
	await create_timer(1.2).timeout
	await _look(r,Vector3(-4.6,2.9,4.8),"1-hold")
	# 2: in the first bend, from the side and above.
	while r.station<40.: await process_frame
	await _look(r,Vector3(-5.2,3.4,1.2),"2-turn")
	# 3-5: force the arch bonk now and follow the ragdoll.
	r.automatic=false
	r.brake=1.
	await create_timer(1.5).timeout
	r._bonk()
	await create_timer(.25).timeout
	await _look_at(r.rag.centre(),Vector3(-3.2,1.8,3.),"3-ragdoll")
	await create_timer(.6).timeout
	if is_instance_valid(r.rag): await _look_at(r.rag.centre(),Vector3(-3.,1.6,2.6),"4-landed")
	while is_instance_valid(r.rag): await process_frame
	await create_timer(.2).timeout
	await _look_at(r.partner.global_position+Vector3.UP*.8,Vector3(-3.,1.6,3.),"5-up")
	quit()


func _look(r: MoveRun,offset: Vector3,label: String) -> void:
	var c:=r.car
	var target:=c.to_global(r.stack.base+Vector3.UP*.5)
	cam.global_position=c.to_global(offset)
	cam.look_at(target)
	cam.make_current()
	await _shot(label)


func _look_at(target: Vector3,offset: Vector3,label: String) -> void:
	cam.global_position=target+offset
	cam.look_at(target)
	cam.make_current()
	await _shot(label)


func _shot(label: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
