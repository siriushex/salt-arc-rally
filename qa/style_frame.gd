extends SceneTree
## Style frames of the level 1 road with the smart camera: loading, approach to
## the arch, under the arch, tracks after it, plus a frame-time bench.
## Args: prefix [--look=mestia]. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	var args:=OS.get_cmdline_user_args()
	if args.size() and not args[0].begins_with("--"): prefix=args[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("sf-%s-%d.cfg" % [prefix,OS.get_process_id()])
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.skip_intro()
	while r.phase!=AlpineRun.Phase.PACK: await process_frame
	r.auto_risk=.9
	while r.loaded<6 and not r.house_fall: await process_frame
	await create_timer(1.2).timeout
	await shot("0-loaded")
	r.depart()
	r.automatic=true
	var marks:=[[48.,"1-approach"],[78.,"2-arch"],[118.,"3-after"]]
	var times: Array[float]=[]
	var last:=Time.get_ticks_usec()
	var t0:=Time.get_ticks_msec()
	for m in marks:
		while r.station<m[0] and r.phase==AlpineRun.Phase.ROAD and Time.get_ticks_msec()-t0<60000:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-last)*.001)
			last=now
		await shot(m[1])
		last=Time.get_ticks_usec()
	times.sort()
	if times.size()>20:
		print("BENCH n=",times.size()," p50=",times[times.size()/2]," p95=",times[int(times.size()*.95)])
	print("STACK left=",r.stack.count()," station=",r.station)
	quit()


func shot(label: String) -> void:
	for j in 3: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
