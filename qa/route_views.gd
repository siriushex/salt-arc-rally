extends SceneTree
## Frames along the long delivery road (autoplay, game camera): village, forest,
## ford, field, cows, arrival. Prints arrival time and frame-time percentiles
## per stretch. Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""
const AT := [[60.,"1-village"],[116.,"1b-sheep"],[125.,"1c-sheep-run"],[200.,"2-lake"],[270.,"3-forest"],[289.,"3b-fork"],[330.,"3c-deep"],[372.,"4-ford-in"],[388.,"5-ford"],[450.,"6-field"],[459.,"6b-sheep-run"],[467.,"6c-sheep-pass"],[500.,"7-cows"],[600.,"8-end"]]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("rv-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.automatic=true
	while r.phase!=AlpineRun.Phase.ROAD: await process_frame
	for l in g.find_children("*","MestiaLook",true,false):
		if l._herd:
			l._herd.debug=true
			l._herd.calm="calm" in OS.get_cmdline_user_args()
	var t0:=Time.get_ticks_msec()
	var spans:={}
	var last:=Time.get_ticks_usec()
	for a in AT:
		while r.station<a[0] and r.phase==AlpineRun.Phase.ROAD:
			await process_frame
			if Engine.get_process_frames()%300==0: print("T st=%.0f v=%.1f fps=%d pick=%d pip=%d rec=%.1f" % [r.station,r.car.speed*3.6,Engine.get_frames_per_second(),r.pick_mode,r.pip,r.recovery])
			var now:=Time.get_ticks_usec()
			var k:=int(r.station/100.)
			if not k in spans: spans[k]=[]
			spans[k].append((now-last)/1000.)
			last=now
		if r.phase!=AlpineRun.Phase.ROAD: break
		if r.car.speed<1.: print("STALL at ",a[0]," pick=",r.pick_mode," count=",r.stack.count()," keys=",r.stack.keys," att=",r.stack.attached," gone=",r.stack.gone)
		for j in 2: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(prefix+a[1]+".png"))
		print("shot ",a[1]," v=%.1f draws=%d prims=%dk" % [r.car.speed*3.6,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)/1000])
		last=Time.get_ticks_usec()
	while r.phase==AlpineRun.Phase.ROAD: await process_frame
	print("END phase=",r.phase," station=%.0f" % r.station," outcome=",r.outcome)
	print("ARRIVE %.1f s  stars=%d" % [(Time.get_ticks_msec()-t0)/1000.,int(r.stars_best.values().max() if r.stars_best.size() else 0)])
	for k in spans:
		var a: Array=spans[k]
		a.sort()
		print("SPAN %d00 m: p50=%.1f p95=%.1f" % [k,a[a.size()/2],a[int(a.size()*.95)]])
	var look := g.find_children("*","MestiaLook",true,false)
	if look.size() and look[0].get("_herd"):
		var h=look[0]._herd
		print("HERD knocks=%d ran=%.1f m tick avg=%d us max=%d us" % [h.knocks,h.ran,h.cost_sum/maxi(h.cost_n,1),h.cost_max])
	quit()
