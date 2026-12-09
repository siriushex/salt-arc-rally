extends "res://qa/moving_check.gd"


func struck(a: RallyImpact,s: float,zone := 1,key := 1) -> void:
	a.hit(key,zone,Vector3(0,.06,-2.2),Vector3.BACK,s/3.6,0.,1.,.38,.008,18.)


func _model() -> void:
	var limits := [[4.99,0],[5.,8],[11.99,8],[12.,25],[24.99,25],[25.,50],[44.99,50],[45.,80],[69.99,80],[70.,100]]
	for pair in limits:
		var d := RallyImpact.new()
		struck(d,pair[0])
		_check("severity %s" % pair[0],d.damage[1]==pair[1],d.damage[1])
	var a := RallyImpact.new()
	for v in [14.,16.,19.,19.,28.]: struck(a,v,0)
	_check("one peak per episode",a.damage[0]==50 and a.damage[2]==0,a.damage)
	a.advance(.2)
	struck(a,16.,0)
	_check("distinct impact",a.damage[0]==75,a.damage)
	for i in 10: struck(a,8.,3,200+i)
	_check("scuff saturation",a.damage[3]==24,a.damage)
	struck(a,60.,1)
	struck(a,30.,9)
	struck(a,60.,11)
	_check("nonmultiplying penalties",a.power==.7 and a.steering==.9 and a.rear==.85 and a.limit==.75,[a.power,a.steering,a.rear,a.limit])
	for j in 600:
		a.advance(1./120.)
		struck(a,0.,1)
	_check("resting contact never compounds",a.damage[1]==80,a.damage)
	a.repair(false)
	_check("roadside repair",a.damage[1]==49 and a.power==1. and a.lost.is_empty(),a.damage)
	var b := RallyImpact.new()
	for step in 20:
		b.advance(.01)
		b.hit(7,4,Vector3.RIGHT,Vector3.LEFT,0.,4.,1.,.38,.01,4.)
	_check("persistent side rub",b.damage[4]==8 and b.damage[3]==0,b.damage)


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	_model()
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("impact-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(110)
	await _press(KEY_G)
	_check("garage pauses",game.garage.visible and paused,game.garage.selected)
	for i in 3:
		game.garage.cards[i].pressed.emit()
		_check("preview model",game.garage._car.tune.model_name==game.PROFILES[i].model_name,game.garage._car.tune.model_name)
	game.garage.choose(1)
	game.garage.confirm.pressed.emit()
	await _ticks(100)
	_check("vehicle swap",game.vehicle_index==1 and not paused,game.car.tune.model_name)
	await _press(KEY_Z)
	_check("shader panel",game.lab.visible and game.lab.section==11,game.lab.entries.size())
	for i in range(1,7):
		game.lab.set_style(i)
		_check("style %d" % i,game.looks.visible and int(game.looks.mode)==i and game.looks.fx.get_shader_parameter("contour")!=null,RallyLooks.NAMES[i])
	game.lab.set_style(1)
	game.lab.change("filter/bands",11.)
	game.lab.change("filter/ink",Color("#662211"))
	game.lab.set_style(2)
	game.lab.set_style(1)
	game.lab.save_profile()
	game.lab.reset_all()
	game.lab.load_profile()
	_check("saved artwork",game.looks.mode==1. and game.looks.fx.get_shader_parameter("bands")==11. and game.lab.values["filter/ink"].is_equal_approx(Color("#662211")),game.looks.mode)
	game._toggle_lab()
	for trial in [[1,0,60.,90.,80],[1,0,60.,10.,8],[1,1,48.,90.,80],[2,1,48.,90.,50],[2,3,60.,90.,25],[1,2,60.,90.,80],[2,0,100.,90.,100]]:
		game.start_range(trial[0],trial[1],trial[2],trial[3])
		await _ticks(255)
		var a := game.car.impact
		print("TRIAL ",trial," ",a.damage," S=",a.last_score," at ",game.car.position)
		_check("real collision",a.damage[a.last_zone]==trial[4] and a.last_zone>=0,[trial,a.last_zone])
		if trial[1]==1:
			_check("isolated tree strike",a.damage[1]>0 and a.damage[0]==0 and a.damage[2]==0,a.damage)
		if trial[1]==3:
			_check("wood releases",not is_instance_valid(game.range_test.obstacle) and game.car.position.x < -80.,game.car.position)
		if trial[4]==100:
			_check("loss of power",a.wrecked and game.car._motor_force()*a.power==0.,a.power)
	game.garage.cargo.button_pressed = true
	game.start_range(2,0,62.,90.)
	await _ticks(106)
	_check("stand launch before crash",game.range_test.cargo.value==180 and game.car.impact.last_zone<0,game.range_test.cargo.value)
	await _ticks(310)
	_check("unrestrained cargo on impact",game.range_test.cargo.value<180 and game.car.impact.damage[1]>=50,[game.range_test.cargo.lost,game.car.impact.damage,game.car.impact.last_score])
	game.exit_range(2)
	await _ticks(110)
	_check("range exit isolated",not game.sandbox and not FileAccess.file_exists(game.record_path) and game.moving.can_handle(),game.moving.jobs)
	await _press(KEY_U)
	await _ticks(250)
	var f := game.moving.freight
	_check("load stable",f.value==180 and f.kilograms==156. and f.lost.is_empty() and game.car.mass==3050.,[f.value,f.lost,game.car.position])
	for i in 8:
		if not f.lost.has(i): print("ITEM ",i," ",game.car.to_local(f.bodies[i].global_position)," ",f.bodies[i].get_colliding_bodies().size())
	f.seconds = 30.
	_check("bonus inclusive",f.fee()==216,f.fee())
	f.seconds = 30.001
	_check("bonus cutoff",f.fee()==180,f.fee())
	if not f.lost.has(6):
		f.bodies[6].sleeping = false
		f.bodies[6].apply_central_impulse(game.car.global_basis*Vector3(85.,23.,0.))
		await _ticks(36)
		_check("airborne item still insured",f.value==180 and not f.lost.has(6),f.value)
		await _ticks(107)
	_check("TV falls to ground",f.value==150 and f.lost.has(6),[f.lost,f.value])
	f.seconds = 27.
	game.recover()
	await _ticks(105)
	_check("repack survivors and add penalty",f.value==150 and f.seconds>=32. and f.fee()==150,[f.lost,f.value,f.seconds])
	struck(game.car.impact,60.,6)
	await _ticks(55)
	_check("gate and cargo collider",game.car.impact.tailgate and f._gate.rotation.x>1.4,f._gate.rotation.x)
	struck(game.car.impact,90.,1,23)
	await _ticks(170)
	_check("recovery prompt",game.garage.visible and paused and game.car.impact.wrecked,game.garage.recovery)
	game.garage._rescue.pressed.emit()
	await _ticks(100)
	_check("recovery keeps losses",not paused and not game.car.impact.wrecked and game.car.impact.damage[1]==49 and game.moving.freight.lost.has(6),game.car.impact.damage)
	game.restart_run()
	await _ticks(110)
	_check("fresh order",not game.moving.loaded and game.car.impact.damage.count(0)==13,game.car.impact.damage)
	await _press(KEY_U)
	await _ticks(130)
	var pack := game.moving.freight
	await _drive_delivery()
	print("ARRIVED ",game.car.position," ",pack.lost," value ",pack.value)
	await _press(KEY_B)
	await _ticks(155)
	_check("real delivery pays once",game.moving.jobs==1 and game.moving.earnings>0 and not game.moving.loaded,[game.moving.earnings,game.moving.jobs])
	print("IMPACT CHECKS ",checked," failures ",failures)
	quit(1 if failures else 0)
