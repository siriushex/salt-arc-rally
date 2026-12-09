extends SceneTree
## Real frames of the playtest slice «Сервант Нино»: fly-in, «Ещё?», the lamp
## offer, drive, the arch with Pippo inside, pickup, result with the photo.
## Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("mv-%s-%d.cfg" % [prefix,OS.get_process_id()])
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	await create_timer(2.4).timeout
	await shot("0-flyin")
	while r.phase!=AlpineRun.Phase.PACK: await process_frame
	while not (r.loaded==1 and r.asking): await process_frame
	await create_timer(.6).timeout
	await shot("1-ask")
	r.more()
	while not (r.loaded==2 and r.asking): await process_frame
	await create_timer(.6).timeout
	await shot("2-lamp")
	r.more()
	while r.loaded<3: await process_frame
	# Arg 2 "ALL": take every extra (comic load: cow and piano too).
	if OS.get_cmdline_user_args().has("ALL"):
		while r.next_key()!="" and not r.house_fall:
			while not r.asking: await process_frame
			await create_timer(.5).timeout
			await shot("2-ask-"+r.next_key())
			var was:=r.loaded
			r.more()
			while r.loaded==was and not r.house_fall: await process_frame
		await create_timer(1.).timeout
		await shot("2-all")
	await create_timer(.3).timeout
	r.depart()
	r.automatic=true
	await create_timer(4.).timeout
	await shot("3-drive")
	g.alpine_ui.show_menu("pause")
	await create_timer(.3).timeout
	await shot("3b-pause")
	g.alpine_ui._action("lab")
	await create_timer(.5).timeout
	await shot("3c-lab")
	g._toggle_lab()
	var times: Array[float]=[]
	var last:=Time.get_ticks_usec()
	for i in 150:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=30: times.append((now-last)*.001)
		last=now
	times.sort()
	print("BENCH drive p50=",times[59]," p95=",times[113])
	while r.station<MoveTrack.GATE-4. and r.phase==AlpineRun.Phase.ROAD: await process_frame
	await shot("4-arch")
	while r.station<MoveTrack.GATE+20. and r.phase==AlpineRun.Phase.ROAD: await process_frame
	# Pickup: drop the top item, stop, Pippo runs out and throws it back.
	if r.phase==AlpineRun.Phase.ROAD and r.stack.count()>0:
		r.automatic=false
		r.brake=1.
		var top:=r.stack.bodies.size()-1
		r.stack.tear(top)
		r.stack.bodies[top].linear_velocity+=r.car.global_basis.x*3.+Vector3.UP*1.5
		var t0:=Time.get_ticks_msec()
		while r.pick_mode!=3 and Time.get_ticks_msec()-t0<12000: await process_frame
		await create_timer(.2).timeout
		await shot("5-pickup")
		while r.pick_mode!=0 and Time.get_ticks_msec()-t0<25000: await process_frame
		r.brake=0.
		r.automatic=true
	while r.phase!=AlpineRun.Phase.RESULT: await process_frame
	r.automatic=false
	await create_timer(3.2).timeout
	await shot("6-result")
	print("OUTCOME ",r.outcome)
	# «Покатушки» from the result card: same road HUD layout, no order.
	r.ride()
	await create_timer(2.5).timeout
	await shot("7-free")
	quit()


func shot(label: String) -> void:
	var clean:=OS.get_environment("RALLY_CLEAN")=="1"
	if clean: _hud(false,root)
	for j in 4: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
	if clean: _hud(true,root)


## RALLY_CLEAN=1 hides HUD layers for UI concept plates.
func _hud(on: bool, n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer: c.visible=on
		_hud(on,c)
