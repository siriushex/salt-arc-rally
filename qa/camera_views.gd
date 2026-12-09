extends SceneTree
## The five drive cameras of the moving game frozen at the same moments:
## road at speed, before the arch, Pippo picking an item up.
## Args: prefix. Window size from --resolution. Frames: <prefix><moment>-v<view>.png
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("cam-%s-%d.cfg" % [prefix,OS.get_process_id()])
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.skip_intro()
	while r.phase!=AlpineRun.Phase.PACK: await process_frame
	r.auto_risk=.62
	r.automatic=true
	while r.phase!=AlpineRun.Phase.ROAD: await process_frame
	print("LOADED ",r.stack.count())
	while r.station<40.: await process_frame
	await freeze_all(r,"a-road")
	while r.station<84.: await process_frame
	await freeze_all(r,"b-arch")
	# Pickup: drop the top item and stop.
	r.automatic=false
	r.brake=1.
	var top:=-1
	for i in range(r.stack.bodies.size()-1,-1,-1):
		if r.stack.attached[i]:
			top=i
			break
	if top>=0:
		r.stack.tear(top)
		r.stack.bodies[top].linear_velocity+=r.car.global_basis.x*3.+Vector3.UP*1.5
		var t0:=Time.get_ticks_msec()
		while r.pick_mode!=3 and Time.get_ticks_msec()-t0<12000: await process_frame
		await create_timer(.3).timeout
		await freeze_all(r,"c-pickup")
	quit()


func freeze_all(r: MoveRun,moment: String) -> void:
	Engine.time_scale=0.
	var strain:=r.stack.strain
	for v in RallyDriveCamera.VIEWS.size():
		g.camera.view=v
		g.camera._tension=0.
		g.camera.snap_on_next_frame()
		await shot("%s-v%d" % [moment,v])
	# Smart camera when the tower is in trouble.
	g.camera.view=4
	g.camera._tension=1.
	g.camera.snap_on_next_frame()
	await shot("%s-v4t" % moment)
	print(moment," station=",r.station," strain=",strain," items=",r.stack.count())
	g.camera.view=r.camera_view
	Engine.time_scale=1.


func shot(label: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
