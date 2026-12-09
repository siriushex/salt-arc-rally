extends "res://qa/moving_check.gd"


func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("zones-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(95)
	# The garage opens from the launch flag --garage (default start is the drive).
	game.garage.open()
	await _ticks(5)
	_check("garage opens (--garage)",game.garage.visible and paused,game.garage.selected)
	await _press(KEY_Z)
	_check("live style from garage",not paused and game.lab.visible and game.looks.mode==1. and game.lab.section==11,game.looks.mode)
	game._toggle_lab()
	for i in range(1,5):
		game.garage.open()
		game.garage.choose(2)
		game.garage.side.select(i)
		game.garage.surfaces.select(1)
		game.garage.speed.value = 65.
		game.garage.cargo.button_pressed = i==4
		game.garage.test.pressed.emit()
		await _ticks(239)
		var a := game.car.impact
		_check("target "+str(i),a.damage[[0,0,2,9,6][i]]>=50,a.damage)
		if i==3:
			_check("steering impairment",a.steering<1. and a.power==1.,[a.power,a.steering])
		if i==4:
			_check("tailgate opens with real impact",a.tailgate and game.range_test.cargo._gate.rotation.x>1.4,[a.tailgate,game.range_test.cargo.lost])
	game.garage.side.select(0)
	game.start_range(0,0,65.,90.)
	await _ticks(207)
	_check("rally body deformable",game.car.impact.damage[1]==80 and game.car.get_node("CarArt/Crumple")._panels.size()>0,game.car.impact.damage)
	game.exit_range(1)
	await _ticks(120)
	await _press(KEY_B)
	await _press(KEY_F)
	_check("cargo flight lock",game.car.payload_kg>0 and not game.car.flying,game.car.payload_kg)
	game.restart_run()
	await _ticks(100)
	await _press(KEY_F)
	await _ticks(150)
	_check("flight restored",game.car.flying and game.car.altitude>2.,game.car.altitude)
	game.car.impact.hit(314,0,Vector3(-.8,0,-2.2),Vector3.BACK,8.,0.,1.,.38,.008,8.)
	await _ticks(20)
	game.restart_run()
	await _ticks(100)
	var car := game.car
	car.reset_to(Transform3D(Basis(Vector3.FORWARD,PI),Vector3(-120,3.,-16)))
	await _ticks(510)
	_check("roof stops then prompts",game.garage.visible and paused and game.garage.recovery.contains("перевернулась"),[game.garage.recovery,car.global_basis.y.y])
	if paused: game.garage._rescue.pressed.emit()
	await _ticks(112)
	_check("upright after recovery",car.global_basis.y.y>.85 and car.grounded_wheels>=3,car.grounded_wheels)
	print("ZONE CHECKS ",checked," failures ",failures)
	quit(1 if failures else 0)
