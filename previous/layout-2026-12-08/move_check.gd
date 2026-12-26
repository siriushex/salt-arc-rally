extends "res://qa/moving_check.gd"
## Playtest slice «Сервант Нино» (GDD_CORE §5): QA start, short fly-in,
## «Ещё?» with the clearance strip, Pippo inside/on top, catch, drawer, arch,
## payout without fines, ★★★ and tip, batch pickup, free ride, persistence.

const TOL := .15


func _wait(r: MoveRun,phase: int,limit: int) -> int:
	var n:=0
	while r.phase!=phase and n<limit:
		await physics_frame
		n+=1
	return n


func _until(test: Callable,limit: int) -> int:
	var n:=0
	while not test.call() and n<limit:
		await physics_frame
		n+=1
	return n


func _zones_inside(panel: AlpinePanel) -> bool:
	var view:=Rect2(Vector2.ZERO,panel.size).grow(1.)
	for key: String in panel.zones:
		if key=="skipfly": continue
		if not view.encloses(panel.zones[key]): return false
	return not panel.zones.is_empty()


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
	_check("QA run does not auto-start the move",game.chapter==null,game.chapter)
	game.play_move(false)
	var r:=game.chapter as MoveRun
	var ui:=game.alpine_ui
	_check("first launch starts with the fly-in",r!=null and r.phase==AlpineRun.Phase.FLY and r.money==0 and MestiaLook.force,r.phase if r else null)
	var n:=await _wait(r,AlpineRun.Phase.PACK,120*10)
	_check("fly-in lands in the bureau yard ≤ 6 s",r.phase==AlpineRun.Phase.PACK and n<=120*6 and r.car.global_position.distance_to(r.c.pose(0.).origin)<6.,[n/120.,r.station])
	# Loading: the sideboard goes up by itself, then «Ещё?».
	n=await _until(func(): return r.loaded==1 and r.asking,120*4)
	var h1:=r.stack.clearance_need()
	_check("sideboard alone ≈ 3.2 m, extra offered",r.stack.keys.size()==1 and r.stack.keys[0]=="sideboard" and absf(h1-3.2)<=TOL and r.next_key()=="dishcrate",[h1,r.stack.keys])
	var h2:=r.stack.clearance_need("dishcrate")
	_check("with dishes ≈ 3.5 m, fits with Pippo",absf(h2-3.5)<=TOL and r.fits("dishcrate")==0,[h2,r.fits("dishcrate")])
	await _press(KEY_W)
	r.depart()
	_check("«Поехали» waits while an item is lifted",r.phase==AlpineRun.Phase.PACK and not r.asking,r.phase)
	n=await _until(func(): return r.loaded==2 and r.asking,120*4)
	var h3:=r.stack.clearance_need("floorlamp")
	_check("with the lamp ≈ 4.1 m, only without Pippo",absf(h3-4.1)<=TOL and h3+MoveRun.PIPPO_H>MoveTrack.CLEARANCE and r.fits("floorlamp")==1,[h3,h3+MoveRun.PIPPO_H])
	await _press(KEY_W)
	n=await _until(func(): return r.loaded==3,120*4)
	_check("three items, payout 30+12+18 = 60",r.stack.count()==3 and r.payout()==60 and r.next_key()=="" and not r.house_fall,[r.stack.count(),r.payout(),r.stack.risk()])
	print("HEIGHTS sideboard=%.2f +dishes=%.2f +lamp=%.2f with Pippo=%.2f arch=%.1f risk=%.2f" % [h1,h2,h3,h3+MoveRun.PIPPO_H,MoveTrack.CLEARANCE,r.stack.risk()])
	await _ticks(10)
	_check("loading HUD fits the screen",_zones_inside(ui) and ui.zones.has("start") and ui.zones.has("pippo"),ui.zones.keys())
	await _press(KEY_ENTER)
	_check("Enter departs with the tower",r.phase==AlpineRun.Phase.ROAD and r.stack.count()==3,[r.phase,r.stack.count()])
	await _ticks(120)
	_check("tower holds at rest, Pippo on top",r.stack.count()==3 and r.pip==MoveRun.Pip.TOP and r.partner.visible,[r.stack.count(),r.pip])
	_check("road HUD fits the screen",_zones_inside(ui) and ui.zones.has("pippo"),ui.zones.keys())
	# Pippo inside and back.
	await _press(KEY_E)
	await _ticks(84)
	_check("E: Pippo inside, tower −0.6 m",r.pip==MoveRun.Pip.INSIDE and not r.partner.visible and is_equal_approx(r.tower_top(),r.stack.clearance_need()),[r.pip,r.tower_top()])
	await _press(KEY_E)
	await _ticks(190)
	_check("E again: Pippo back on top ≤ 1.6 s",r.pip==MoveRun.Pip.TOP and r.partner.visible,r.pip)
	# Catch: a strap pull Pippo can hold.
	r.stack._cause="strain"
	r.stack._severity=1.
	r.stack.tear(2)
	await _ticks(10)
	_check("Pippo catches a slipping item, a glove spent",r.stack.count()==3 and r.catches==1 and r.gloves==MoveRun.GLOVES-1,[r.stack.count(),r.catches,r.gloves])
	r.stack._cause="hit"
	r.stack._severity=1.
	r.gloves=MoveRun.GLOVES
	var caught:=r.catches
	# A blow is not caught: check without dropping anything (no tear call).
	_check("a blow is not catchable",not r._can_catch(2,"hit",1.) and not r._can_catch(2,"strain",MoveRun.CATCH_LIMIT+.5) and r.catches==caught,r.catches)
	r.stack._cause=""
	# Drawer: hard braking at speed slides it out, Pippo kicks it back.
	r.automatic=true
	n=await _until(func(): return r.station>22. and r.car.speed>3.,120*20)
	var slot:=r.stack.slots[0].z
	r._drawer_step(MoveRun.DRAWER_DECEL+2.,1./120.)
	_check("hard braking slides the drawer out",r.drawers==1 and r.drawer>0. and r.stack.slots[0].z<slot,[r.drawers,r.drawer,r.car.speed])
	await _ticks(150)
	_check("Pippo kicks the drawer back",r.drawer==0. and is_equal_approx(r.stack.slots[0].z,slot),[r.drawer,r.stack.slots[0].z,slot])
	# The arch: autoplay hides Pippo with the lamp on top.
	n=await _until(func(): return r.station>MoveTrack.GATE+10. or r.phase!=AlpineRun.Phase.ROAD,120*40)
	_check("autoplay: Pippo inside under the arch, no bonk",r.bonks==0 and r.stack.count()==3,[r.bonks,r.pip,r.station])
	n=await _until(func(): return r.pip==MoveRun.Pip.TOP or r.phase!=AlpineRun.Phase.ROAD,120*6)
	_check("Pippo back on top after the arch",r.pip==MoveRun.Pip.TOP,r.pip)
	n=await _wait(r,AlpineRun.Phase.RESULT,120*90)
	var o:=r.outcome
	_check("delivery reaches Nino",r.phase==AlpineRun.Phase.RESULT and not o.is_empty(),[n/120.,r.station])
	if o.is_empty(): print("MOVE CHECKS ",checked," failures=",failures+1); quit(1); return
	print("RUN1 ",o)
	_check("pay = items + tip, no fines",o.fee==o.items+o.tip and r.money==o.fee and not o.has("fines"),o)
	_check("all delivered: ★★ at least, items $60",o.lost==0 and o.items==60 and o.stars>=2,o)
	_check("★★★ and tip only with hot khachapuri",(o.stars==3)==(o.hot and o.lost==0 and o.main_ok) and (o.tip>0)==(o.stars==3),[o.stars,o.hot,o.tip,o.seconds])
	_check("autoplay keeps the khachapuri hot",o.hot,[o.seconds,o.hot_limit])
	_check("sideboard stays at Nino's door",r.client_art!=null and r.client_art.is_inside_tree(),r.client_art)
	await _ticks(60)
	_check("photo step ends with the HUD back",not ui.hide_hud and r._photo_wait==0,[ui.hide_hud,r._photo_wait])
	_check("result HUD fits: «Ещё рейс», «Покатушки»",_zones_inside(ui) and ui.zones.has("next") and ui.zones.has("ride"),ui.zones.keys())
	var check:=ConfigFile.new()
	check.load(rec.get_basename()+"-alpine.cfg")
	_check("Alpine ledger keeps its records",int(check.get_value("best","keep",0))==7,check.get_sections())
	await _press(KEY_ENTER)
	await _ticks(10)
	_check("«Ещё рейс» skips the fly-in",r.phase==AlpineRun.Phase.PACK and r.order==0 and r.stack.count()<=1,[r.phase,r.order])
	# Arch bonk: Pippo stays on top under a tall tower.
	r.automatic=true
	n=await _wait(r,AlpineRun.Phase.ROAD,120*20)
	r.automatic=false
	await _ticks(90)
	var kept:=r.stack.count()
	r._s_prev=MoveTrack.GATE-.5
	r.station=MoveTrack.GATE+.1
	r._arch_check()
	_check("tall tower + Pippo on top: bonk, he falls off",r.bonks==1 and r.pip==MoveRun.Pip.OUT and r.stack.count()==kept,[r.bonks,r.pip,r.stack.clearance_need()])
	n=await _until(func(): return r.pip==MoveRun.Pip.TOP,120*6)
	_check("stopped: Pippo climbs back",r.pip==MoveRun.Pip.TOP and r.pick_mode==0,[r.pip,r.pick_mode,n/120.])
	# Batch pickup: the whole tower falls, Pippo throws it back in one go.
	await _ticks(60)
	r.stack.tear(0)
	for i in r.stack.bodies.size(): r.stack.bodies[i].linear_velocity+=r.car.global_basis.x*(2.4+i*.6)+Vector3.UP*1.2
	n=await _until(func(): return r.stack.count()==0,120*3)
	n=await _until(func(): return r.picked>=kept and r.pick_mode==0,120*12)
	_check("batch pickup of %d items ≤ 2.5 s" % kept,r.picked>=kept and r.stack.count()==kept and r.pick_last<=2.5,[r.picked,r.stack.count(),r.pick_last])
	print("PICKUP items=%d seconds=%.2f" % [kept,r.pick_last])
	await _ticks(90)
	var top:=r.stack.bodies.size()-1
	r.stack.tear(top)
	r.stack.bodies[top].linear_velocity+=r.car.global_basis.x*3.2+Vector3.UP*1.5
	n=await _until(func(): return r.pick_mode!=0,120*6)
	await _ticks(30)
	r.throttle=1.
	await _ticks(3)
	r.throttle=0.
	_check("gas cancels the pickup",r.pick_mode in [0,6] and r.carried.is_empty() and r.stack.count()==kept-1,[r.pick_mode,r.stack.count()])
	# Free ride: no order, no pay; Enter returns to the order.
	var money:=r.money
	r.ride()
	await _ticks(10)
	_check("«Покатушки»: road without a tower or pay",r.free_ride and r.phase==AlpineRun.Phase.ROAD and r.stack.count()==0 and r.objective().begins_with("Покатушки"),[r.phase,r.stack.count(),r.objective()])
	await _press(KEY_ENTER)
	await _ticks(10)
	_check("Enter in free ride goes to the order",not r.free_ride and r.phase==AlpineRun.Phase.PACK and r.money==money,[r.free_ride,r.phase])
	# Persistence: the second launch skips the fly-in.
	game.leave_alpine()
	_check("leaving the move drops the forced look",not MestiaLook.force,MestiaLook.force)
	game.queue_free()
	await _ticks(5)
	game=load("res://main.tscn").instantiate()
	game.record_path=rec
	root.add_child(game)
	await _ticks(20)
	game.play_move(false)
	r=game.chapter as MoveRun
	await _ticks(4)
	_check("second launch: no fly-in, money kept",r.phase==AlpineRun.Phase.PACK and r.money==money,[r.phase,r.money,money])
	r.intro=true
	r.start(0,[])
	_check("forced intro plays the fly-in",r.phase==AlpineRun.Phase.FLY,r.phase)
	await _ticks(30)
	await _press(KEY_ENTER)
	_check("Enter skips the fly-in",r.phase==AlpineRun.Phase.PACK,r.phase)
	print("MOVE CHECKS ",checked," failures=",failures)
	quit(1 if failures else 0)
