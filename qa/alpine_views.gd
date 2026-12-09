extends SceneTree

var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""
var snaps := [ [-35.,113.],[0.,69.,298.],[64.,178.,349.,566.,733.]]
var number:=0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("views-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g.alpine_ui.show_menu("chapter")
	await shot("chapter")
	for leg in 3:
		g.play_alpine(leg,false)
		var r:=g.chapter
		for s in snaps[leg]:
			number+=1
			if number==2:
				r.fridge=AlpineCrew.fridge(r.car)
				r.fridge.position=Vector3(0,1.23,1.32)
				r.car.set_payload(72.)
				r.phase=AlpineRun.Phase.ROAD
			if number==3:
				await create_timer(5.19).timeout
			else:
				if number==4:
					r.bed.load_ids(AlpineRun.FULL,r.car.global_transform)
					r.depart()
				var pose:=r.c.pose(s)
				if number==5: pose.origin.x+=1.
				if number==1: pose.origin.y+=3.3
				g._place_car(pose)
				if number==1:
					r.car.flying=true
					r.car._target_height=3.45
				if r.bed!=null: r.bed.repack(pose,false)
				r.gate=0
				for gate in r.c.CHECKS[leg]:
					if gate<s: r.gate+=1
				await create_timer(.43).timeout
				g.camera.snap_on_next_frame()
			await shot("alpine-%02d" % number)
			if number in [6,7,10] and "bench" in prefix:
				r.automatic=true
				var times: Array[float]=[]
				var last:=Time.get_ticks_usec()
				for i in 150:
					await RenderingServer.frame_post_draw
					var now:=Time.get_ticks_usec()
					if i>=30: times.append((now-last)*.001)
					last=now
				times.sort()
				print("BENCH ",number," frames=120 p50=",times[59]," p95=",times[113])
				r.automatic=false
		if leg==2:
			r.phase=AlpineRun.Phase.STOP
			r._arrive()
			r.replay=.001
			r._replay_tick(.01)
			await create_timer(1.6).timeout
			await shot("hotel")
	quit()


func shot(label: String) -> void:
	for j in 5: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
