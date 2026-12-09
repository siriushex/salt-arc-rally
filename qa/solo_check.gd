extends "res://qa/moving_check.gd"
## Exercise the manual path through real input actions, outside the demo pilot.
func _run() -> void:
	if tmp.is_empty() or not DirAccess.dir_exists_absolute(tmp):
		quit(2)
		return
	game = (load("res://main.tscn") as PackedScene).instantiate() as SaltArcRally
	game.record_path = tmp.path_join("solo-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(95)
	# The map opens from the launch flag --atlas (default start is the drive).
	game.atlas.open()
	await _ticks(5)
	_check("map opens (--atlas)",game.atlas.visible and paused,game.atlas.selection)
	await _press(KEY_ENTER)
	await _ticks(90)
	_check("individual move",game.tour.active and not game.tour.whole and not game.tour.automatic,game.tour.index)
	if not game.tour.active:
		quit(1)
		return
	await _press(KEY_B)
	await _drive_delivery()
	_check("manual order reaches kerb",game.moving.can_handle() and game.moving.loaded,game.car.position)
	await _press(KEY_B)
	await _ticks(225)
	_check("individual receipt",game.atlas.report and game.atlas.next.visible and game.tour.cash>0,game.tour.cash)
	game.atlas.next.pressed.emit()
	await _ticks(100)
	_check("next address resets solo meter",not paused and game.tour.index == 1 and game.moving.can_handle() and game.tour.cash==0,game.moving.address())
	await _press(KEY_N)
	game.atlas.manual.pressed.emit()
	await _ticks(105)
	await _press(KEY_B)
	var car := game.car
	await _drive_delivery()
	await _press(KEY_B)
	await _ticks(230)
	_check("manual shift continues at second pickup",game.tour.index==1 and game.tour.cash>0 and game.car==car and not game.moving.loaded and not paused,game.tour.results)
	await _press(KEY_B)
	_check("next shipment",game.moving.loaded and game.moving.index()==1,game.car.payload_kg)
	game.atlas.open()
	game.atlas.back.pressed.emit()
	await _ticks(30)
	_check("career clean",not FileAccess.file_exists(game.record_path) and game.moving.jobs==0 and not game.tour.active,game.moving.earnings)
	print("SOLO CHECKS ",checked," failures ",failures)
	quit(1 if failures else 0)
