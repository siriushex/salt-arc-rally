extends "res://qa/moving_check.gd"
## Level 1 core loop: fly-in, loading until Стоп, drive, fines, payout,
## upgrades, repeat order, overload at the house, persistence, greed balance.

func _wait(r: MoveRun,phase: int,limit: int) -> int:
	var n:=0
	while r.phase!=phase and n<limit:
		await physics_frame
		n+=1
	return n


func _run() -> void:
	if tmp.is_empty(): quit(2); return
	var rec:=tmp.path_join("move-%d.cfg" % OS.get_process_id())
	game=load("res://main.tscn").instantiate()
	game.record_path=rec
	var alp:=ConfigFile.new()
	alp.set_value("best","keep",7)
	alp.save(rec.get_basename()+"-alpine.cfg")
	root.add_child(game)
	await _ticks(30)
	game.play_move(false)
	var r:=game.chapter as MoveRun
	_check("move mode starts with fly-in",r!=null and r.phase==AlpineRun.Phase.FLY and r.money==0,r.phase if r else null)
	var n:=await _wait(r,AlpineRun.Phase.PACK,120*20)
	_check("fly-in lands at the door ≤ 12 s",r.phase==AlpineRun.Phase.PACK and n<=120*12,n/120.)
	await _ticks(int(120*(.6+r.interval()*2.6)))
	_check("movers stack 3 items",r.stack.count()==3 and r.stack.value()>0,[r.stack.count(),r.stack.value(),r.stack.risk()])
	var held:=r.stack.count()
	await _press(KEY_ENTER)
	_check("Стоп departs with the stack",r.phase==AlpineRun.Phase.ROAD and r.stack.count()==held and r.loaded==held,[r.phase,r.stack.count()])
	await _ticks(120)
	_check("tower holds at rest",r.stack.count()==held and r.stack.fines==0,[r.stack.count(),r.stack.fines])
	r.automatic=true
	n=await _wait(r,AlpineRun.Phase.RESULT,120*80)
	var o:=r.outcome
	_check("delivery reaches client",r.phase==AlpineRun.Phase.RESULT,[n/120.,r.station])
	if o.is_empty(): print("MOVE CHECKS ",checked," failures=",failures+1); quit(1); return
	_check("payout = base + delivered + bonus − fines ≥ 0",o.fee==maxi(0,o.base+o.earned+o.extra-o.fines) and r.money==o.fee,o)
	print("RUN1 ",o)
	var check:=ConfigFile.new()
	check.load(rec.get_basename()+"-alpine.cfg")
	_check("Alpine ledger keeps its records",int(check.get_value("best","keep",0))==7,check.get_sections())
	var fines:=r.stack.fines
	await _press(KEY_V)
	await _ticks(60)
	_check("V in result leaves the delivered tower alone",r.stack.fines==fines,[fines,r.stack.fines])
	var before:=r.money
	r.money=maxi(r.money,60)
	await _press(KEY_1)
	_check("upgrade straps",r.levels[0]==1 and r.money==maxi(before,60)-60,[r.levels,r.money])
	await _press(KEY_ENTER)
	await _ticks(10)
	_check("next order starts at the door",r.phase==AlpineRun.Phase.PACK and r.order==1 and r.stack.strap_level==1,[r.phase,r.order])
	r.auto_risk=9.
	r.automatic=true
	n=0
	while not r.house_fall and r.next_key()!="" and n<120*20:
		await physics_frame
		n+=1
	await _ticks(240)
	_check("greed collapses the tower at the house",r.house_fall and r.stack.fines>0,[r.loaded,r.stack.fines,r.stack.risk()])
	n=await _wait(r,AlpineRun.Phase.RESULT,120*90)
	_check("overloaded run still finishes with stars ≤ 2",r.phase==AlpineRun.Phase.RESULT and r.outcome.stars<=2,r.outcome)
	print("RUN2 ",r.outcome)
	var money:=r.money
	game.leave_alpine()
	game.queue_free()
	await _ticks(5)
	game=load("res://main.tscn").instantiate()
	game.record_path=rec
	root.add_child(game)
	await _ticks(20)
	game.play_move(true)
	r=game.chapter as MoveRun
	_check("money, upgrades and order persist",r.money==money and r.levels[0]==1 and r.order==1,[r.money,r.levels,r.order])
	# Empty Стоп is not allowed.
	r.auto_risk=9.
	r.automatic=false
	r.again()
	await _ticks(2)
	r.depart()
	_check("empty Стоп does nothing",r.phase==AlpineRun.Phase.PACK,r.phase)
	# R on the road keeps the tower.
	n=0
	while r.loaded<3 and n<120*10:
		await physics_frame
		n+=1
	r.depart()
	r.automatic=true
	n=0
	while r.station<70. and n<120*30:
		await physics_frame
		n+=1
	r.automatic=false
	var kept:=r.stack.count()
	var fine0:=r.stack.fines
	r.rescue()
	await _ticks(120)
	_check("R keeps the tower on the roof",r.stack.count()==kept and r.stack.fines==fine0,[kept,r.stack.count(),r.stack.fines])
	# Pickup: an item falls, the car stands, Pippo throws it back, the fine is refunded.
	await _ticks(60)
	var top:=r.stack.bodies.size()-1
	r.stack.tear(top)
	r.stack.bodies[top].linear_velocity+=r.car.global_basis.x*3.2+Vector3.UP*1.5
	n=0
	while not r.stack.gone[r.stack.bodies.size()-1] and n<120*4:
		await physics_frame
		n+=1
	var fell:=r.stack.fines
	n=0
	while (r.picked<1 or r.pick_mode!=0) and n<120*14:
		await physics_frame
		n+=1
	_check("Pippo picks the fallen item back",fell>fine0 and r.picked==1 and r.stack.count()==kept and r.stack.fines==fine0,[fell,r.picked,r.stack.count(),kept,r.stack.fines,n/120.])
	top=r.stack.bodies.size()-1
	r.stack.tear(top)
	r.stack.bodies[top].linear_velocity+=r.car.global_basis.x*3.2+Vector3.UP*1.5
	n=0
	while r.pick_mode==0 and n<120*6:
		await physics_frame
		n+=1
	await _ticks(30)
	r.throttle=1.
	await _ticks(3)
	r.throttle=0.
	_check("gas leaves without Pippo",r.pick_mode==0 and not r.partner.visible and r.stack.count()==kept-1,[r.pick_mode,r.stack.count()])
	await _ticks(60)
	# Fully upgraded: a tower the meter calls safe must not tear at the house.
	var keep_levels:=r.levels.duplicate()
	r.levels=[3,3,3]
	r.auto_risk=.84
	r.again()
	r.automatic=true
	n=await _wait(r,AlpineRun.Phase.ROAD,120*25)
	_check("max upgrades: safe meter holds at the house",r.stack.fines==0 and not r.house_fall,[r.loaded,r.stack.fines,r.stack.risk(),r.stack.height()])
	n=await _wait(r,AlpineRun.Phase.RESULT,120*90)
	print("MAXED ",r.outcome)
	r.levels=keep_levels
	# Greed balance: the same order at three stop points.
	for target in [.4,.7,.95]:
		r.auto_risk=target
		r.again()
		r.automatic=true
		n=await _wait(r,AlpineRun.Phase.RESULT,120*90)
		print("GREED risk<=%.2f loaded=%d lost=%d near=%d fee=%d time=%.1f" % [target,r.loaded,r.outcome.get("lost",-1),r.stack.near_misses,r.outcome.get("fee",-1),r.outcome.get("seconds",0.)])
	_check("greed curve recorded",r.phase==AlpineRun.Phase.RESULT,r.outcome)
	print("MOVE CHECKS ",checked," failures=",failures)
	quit(1 if failures else 0)
