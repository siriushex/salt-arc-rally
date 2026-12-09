extends SceneTree

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var dir:=OS.get_environment("RALLY_TEST_DIR")
	if dir.is_empty(): quit(2); return
	var game: SaltArcRally=load("res://main.tscn").instantiate()
	game.record_path=dir.path_join("alps-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	var args:=OS.get_cmdline_user_args()
	var n:=0
	if "arch" in args or "few" in args or "bypass" in args: n=1
	if "quarry" in args or "empty" in args: n=2
	game.play_alpine(n,true)
	var r:=game.chapter
	if "arch" in args or "few" in args: r.bypass=false
	if "quarry" in args: r.bypass=true
	if "empty" in args: r.start(2,[])
	var last:=-1
	var last_phase:=-1
	var next:=0.
	var seen:=0
	var elapsed:=0.
	var dropped:=false
	for i in 40000:
		await physics_frame
		elapsed+=1./120.
		if last!=r.leg or last_phase!=r.phase or elapsed>next:
			last=r.leg
			last_phase=r.phase
			next=elapsed+4.
			print("%.1f  L%d P%d  s %.1f  d %.2f  v %.2f  gate %d  y %.2f  hits %s  freight %s  reset %d" % [elapsed,r.leg,r.phase,r.station,r.lateral,r.car.speed,r.gate,r.car.position.y,Array(r.car.impact.damage).max(),r.bed.manifest() if r.bed else [],game.recoveries])
		if r.leg==1 and r.phase==AlpineRun.Phase.PACK:
			if "few" in args or ("bypass" in args and "four" in args): r.depart()
		if "debug" in args and r.leg>0 and r.phase==AlpineRun.Phase.ROAD and i%25==0:
			for id in [6,7]:
				if id in r.bed.lost: continue
				var b:=r.bed.bodies[id]
				var diff:=r.car.to_local(b.global_position)-r.bed._places[id]-Vector3.UP*(r.bed._floor+r.bed.extent(id).y*.5)
				print("DBG %d %.2f d%s dot%.3f w%s torn%s" % [id,r.station,diff.snapped(Vector3.ONE*.01),b.basis.y.dot(r.car.basis.y),b.angular_velocity.snapped(Vector3.ONE*.1),r.bed.torn])
		if r.leg==1 and r.phase==AlpineRun.Phase.ROAD:
			if r.station>80. and seen==0:
				seen=1
				for j in r.bed.manifest():
					print("top ",j," ",r.bed.bodies[j].position.y+r.bed.extent(j).y*.5-r.c.base_height(90.))
			if "tv" in args and r.station>=427. and not dropped:
				dropped=true
				r.bed.lose(6)
		if r.phase==AlpineRun.Phase.RESULT and r.phase_time>=3.4:
			print("RESULT ",r.leg," lintel ",r.bed.arch_hits if r.bed else []," ids ",r.delivered," fee ",r.fee," total ",r.paid," time ",r.time," resets ",game.recoveries)
			if r.leg==2 or (not args.is_empty() and not "tv" in args):
				print("FINISH")
				quit(0)
				return
			r.advance()
		if game.recoveries>3: break
	print("FAIL incomplete")
	quit(1)
