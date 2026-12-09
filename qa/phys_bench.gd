extends SceneTree
## Physics engine bench on the real moving game: three automatic orders with a
## greedy tower, then 300 crates dropped next to the car (destruction headroom).
## Prints the engine, physics frame time (TIME_PHYSICS_PROCESS: physics step +
## scripts), outcome per run. Engine comes from project settings / override.cfg.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")


func _initialize() -> void:
	call_deferred("run")


func _stats(samples: Array[float]) -> String:
	samples.sort()
	var sum:=0.
	for v in samples: sum+=v
	return "avg=%.3f p50=%.3f p95=%.3f max=%.3f ms" % [sum/samples.size(),samples[samples.size()/2],samples[int(samples.size()*.95)],samples[-1]]


func run() -> void:
	if folder.is_empty(): quit(2); return
	print("ENGINE ",ProjectSettings.get_setting("physics/3d/physics_engine"))
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("pb-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(true)
	var r:=g.chapter as MoveRun
	var all: Array[float]=[]
	for risk in [.6,.8,.95]:
		r.auto_risk=risk
		r.again()
		r.automatic=true
		var t: Array[float]=[]
		var n:=0
		var last:=Time.get_ticks_usec()
		while r.phase!=AlpineRun.Phase.RESULT and n<120*90:
			await physics_frame
			var now:=Time.get_ticks_usec()
			# Headless + fixed fps: wall time between physics frames = step + scripts.
			if r.phase==AlpineRun.Phase.ROAD and r.phase_time>.5: t.append((now-last)*.001)
			last=now
			n+=1
		all.append_array(t)
		print("RUN risk=%.2f loaded=%d lost=%d near=%d fee=%d time=%.1f  %s" % [risk,r.loaded,r.outcome.get("lost",-1),r.stack.near_misses,r.outcome.get("fee",-1),r.outcome.get("seconds",0.),_stats(t)])
	print("DRIVE ",_stats(all))
	# Destruction headroom: 300 crates on the road beside the car.
	var at:=r.car.global_position+r.car.global_basis.x*6.
	var mat:=PhysicsMaterial.new()
	for i in 300:
		var b:=RigidBody3D.new()
		var s:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(.5,.4,.5)
		s.shape=box
		b.add_child(s)
		b.mass=6.
		b.physics_material_override=mat
		b.collision_layer=4
		b.collision_mask=1|4|2
		g._stage.add_child(b)
		b.global_position=at+Vector3((i%6)*.55-1.4,2.+(i/36)*.45,((i/6)%6)*.55-1.4)
	var crates: Array[float]=[]
	var last:=Time.get_ticks_usec()
	for k in 360:
		await physics_frame
		var now:=Time.get_ticks_usec()
		if k>2: crates.append((now-last)*.001)
		last=now
	print("CRATES300 ",_stats(crates))
	quit()
