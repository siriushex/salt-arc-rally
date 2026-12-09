extends "res://qa/moving_check.gd"
## Dev menu («Админ»): car swap, flight on any car / with cargo, cargo lock, map switch, grading style.


func _run() -> void:
	if tmp.is_empty(): quit(2); return
	game=load("res://main.tscn").instantiate()
	game.record_path=tmp.path_join("admin-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	await _ticks(30)
	var lab: RallyLab=game.lab
	_check("admin section exists and lists first",lab.entries.has("admin/act/car") and lab._select.get_item_id(0)==13,lab._select.get_item_id(0))
	# Coast: Cybertruck cannot fly until the override is on.
	game.admin_map(2)
	await _ticks(10)
	lab.change("admin/act/car",2.)
	await _ticks(20)
	_check("car swap via admin",game.vehicle_index==2 and not game.car.tune.flight_capable,game.vehicle_index)
	game.car.reserve=1.
	game.car.toggle_flight()
	_check("no flight on Cybertruck by default",not game.car.flying,game.car.flying)
	lab.change("admin/act/fly_any",true)
	game.car.reserve=1.
	game.car.toggle_flight()
	_check("fly_any lets Cybertruck fly",game.car.flying,game.car.flying)
	await _ticks(60)
	_check("it actually climbs",game.car.altitude>.3,game.car.altitude)
	game.car.toggle_flight()
	# Story run: car override restarts the leg on the chosen car.
	game.admin_map(0)
	await _ticks(30)
	var r:=game.chapter as MoveRun
	_check("map 0 starts the move",r!=null and game.admin_map_index()==0,game.admin_map_index())
	lab.change("admin/act/car",1.)
	await _ticks(30)
	r=game.chapter as MoveRun
	_check("car override in the move",game.vehicle_index==1 and AlpineRun.car_override==1,[game.vehicle_index,AlpineRun.car_override])
	lab.change("admin/act/cargo_lock",true)
	_check("cargo lock flag",RoofStack.dev_lock,RoofStack.dev_lock)
	lab.change("admin/act/fly_loaded",true)
	_check("flight with cargo flag",RallyVehicle.dev_fly_loaded,RallyVehicle.dev_fly_loaded)
	lab.change("admin/act/time_scale",.5)
	_check("time scale",is_equal_approx(Engine.time_scale,.5),Engine.time_scale)
	lab.change("admin/act/time_scale",1.)
	# Cargo page: upgrade levels and cash reach the live run; commands exist.
	lab.change("admin/act/straps",2.)
	lab.change("admin/act/money",500.)
	_check("cargo levels and cash",r.levels[0]==2 and r.money==500,[r.levels,r.money])
	_check("cargo and debug commands",game.lab.admin.actions(14).size()==2 and game.lab.admin.actions(15).size()==3,[game.lab.admin.actions(14).size(),game.lab.admin.actions(15).size()])
	# LUT goes to the environment and survives the lab re-bind.
	lab.change("admin/look/lut",1.)
	_check("LUT on environment",game._world.environment.adjustment_color_correction is GradientTexture1D,game._world.environment.adjustment_color_correction)
	lab.change("admin/look/lut",0.)
	# Three fingers toggle the panel.
	var was:=lab.visible
	for i in 3:
		var t:=InputEventScreenTouch.new(); t.index=i; t.pressed=true; t.position=Vector2(100+i*40,300)
		Input.parse_input_event(t)
	await _ticks(3)
	_check("three-finger gesture toggles the panel",lab.visible!=was,[was,lab.visible])
	for i in 3:
		var t:=InputEventScreenTouch.new(); t.index=i; t.pressed=false
		Input.parse_input_event(t)
	await _ticks(2)
	# Grading style exists and is the last style.
	lab.set_style(RallyLooks.NAMES.size()-1)
	lab.change("filter/temperature",.6)
	_check("grading style on with temperature",game.looks.visible and is_equal_approx(float(game.looks.fx.get_shader_parameter("temperature")),.6),game.looks.fx.get_shader_parameter("temperature"))
	# Admin actions are never written to profiles.
	lab.save_profile()
	var cfg:=ConfigFile.new(); cfg.load(lab.path)
	var leaked:=false
	for k in cfg.get_section_keys("preset"+str(lab.slot)): if String(k).begins_with("admin/act"): leaked=true
	_check("admin keys not saved in profiles",not leaked,leaked)
	print("ADMIN CHECKS %d failures=%d" % [checked,failures])
	quit(1 if failures>0 else 0)
