class_name MoveRun
extends AlpineRun
## Slice «Сервант Нино» (GDD_CORE §3–5): the bureau's first order.
## Loading: the movers put the main item on the rack, then «Ещё?» offers the
## extras one by one with their price and the arch clearance with and without
## Pippo. Road: Pippo rides on top of the tower, balances it (RoofStack.assist),
## catches up to GLOVES torn items, dives into the cabin on a tap (−PIPPO_H)
## and is knocked off by the arch when the tower plus Pippo is too tall.
## Pickup: stop near fallen items and Pippo gathers up to PICK_MAX in one run.
## Pay: delivered items at their price, no fines. ★ main item intact, ★★ all
## taken cargo intact, ★★★ and a tip while the khachapuri is hot (time ≤ hot).

const ORDERS := [
	{"client":"Нино","line":"Сервант в новый дом","main":"sideboard",
		"queue":["sideboard","dishcrate","floorlamp"],"hot":58.,"tip":10,
		"happy":"Нино: «Теперь это дом»","fine":"Нино: «Ничего, посуда — дело наживное»",
		"sad":"Нино: «Сервант?.. Главное, вы сами целы»"},
]
## Teasers on the result card: client, cargo, silhouette.
const NEXT := [["Гела","аквариум","aquarium"],["Этери","квеври","qvevri"]]
const UPGRADES := [
	{"key":"straps","label":"Ремни","line":"риск −15 %"},
	{"key":"springs","label":"Подвеска","line":"меньше качки"},
	{"key":"crew","label":"Грузчики","line":"ровнее, быстрее"},
]
const PRICES := [[60,120,200],[80,140,220],[50,100,160]]
const GLOVES := 2
## Pippo sitting on top adds this to the tower, metres.
const PIPPO_H := .6
const PICK_MAX := 3
const PICK_RADIUS := 11.
const RUN_SPEED := 9.
## Braking harder than this (m/s²) slides the sideboard drawer out.
const DRAWER_DECEL := 6.5
## Strain past the tear limit Pippo can still hold; beyond it nothing helps.
const CATCH_LIMIT := 1.6
const PIPPO_STOP := ["Пиппо: «Поехали, шеф!»","Пиппо: «Держу!»","Пиппо: «Только без кочек!»"]
const PIPPO_PICK := ["Пиппо: «Сейчас соберу!»","Пиппо: «Всё подниму!»","Пиппо: «Бруно, не газуй!»"]
const PIPPO_WOBBLE := ["Пиппо: «Держи-и-и!»","Пиппо: «Стоит! Стоит!»","Пиппо: «Вай ме…»"]
enum Pip { TOP, INSIDE, DOWN, UP, OUT }

var stack: RoofStack
var save := ConfigFile.new()
var save_path := ""
var money := 0
var levels := [0,0,0]
var order := 0
var orders_done := 0
var hotel := 0
var stars_best := {}
var loaded := 0
var gap := 0.
var house_fall := false
## Autoplay: how many extras to take after the main item.
var auto_take := 2
## Kept for the old checks; the slice queue is fixed.
var auto_risk := .72
var outcome := {}
var intro := true
var streak_fail := 0
var queue: Array = []
var departed := 0
var ghost: MeshInstance3D
var hint_stop := false
## «Ещё?»: movers wait with the next extra over the rack.
var asking := false
var _slow := 0
var partner: Node3D
var pip := Pip.TOP
var pip_t := 0.
## Where Pippo goes after a pickup.
var pip_home := Pip.TOP
var gloves := GLOVES
var catches := 0
var bonks := 0
var _catch_t := 0.
var drawer := 0.
var drawer_t := 0.
var drawers := 0
var pick_queue: Array[RigidBody3D] = []
var pick_body: RigidBody3D
var carried: Array[RigidBody3D] = []
## 0 idle, 1 runs to an item, 2 grabs, 3 runs back, 4 throws, 5 climbs, 6 waits on the road.
var pick_mode := 0
var pick_t := 0.
var pick_total := 0.
## Duration of the last finished pickup (first step to the last item thrown).
var pick_last := 0.
var pick_from := Vector3.ZERO
var still := 0.
var picked := 0
var _wobble_say := 0.
var _s_prev := 0.
## Camera preset for the drive (RallyDriveCamera.VIEWS), -1 = old chase.
var camera_view := 4
var _prev_speed := 0.
## Braking felt by the load, smoothed (~80 ms) so road bumps do not count.
var _decel := 0.
## Autoplay with a tower: gentle launch and early braking (m/s²).
const AUTO_ACCEL := 3.
## «Покатушки»: the same road without an order, timer or pay.
var free_ride := false
var photo: Texture2D
var _photo_wait := 0
var _shot: SubViewport
var client_art: Node3D


func begin_move(game: SaltArcRally,auto: bool) -> void:
	g=game
	series=str(Time.get_unix_time_from_system())+"-"+str(Time.get_ticks_usec())
	path=g.record_path.get_basename()+"-alpine.cfg"
	ledger.load(path)
	save_path=g.record_path.get_basename()+"-move.cfg"
	save.load(save_path)
	money=maxi(0,int(save.get_value("move","money",0)))
	var saved=save.get_value("move","levels",[0,0,0])
	levels=[0,0,0]
	if saved is Array:
		for i in mini(3,saved.size()): levels[i]=clampi(int(saved[i]),0,PRICES[i].size())
	order=posmod(int(save.get_value("move","order",0)),ORDERS.size())
	orders_done=maxi(0,int(save.get_value("move","done",0)))
	hotel=maxi(0,int(save.get_value("move","hotel",0)))
	camera_view=clampi(int(save.get_value("move","camera",4)),0,RallyDriveCamera.VIEWS.size()-1)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="): camera_view=clampi(int(arg.trim_prefix("--view=")),0,RallyDriveCamera.VIEWS.size()-1)
	var best=save.get_value("move","stars",{})
	stars_best=best.duplicate() if best is Dictionary else {}
	# The fly-in plays on the first launch only (`--intro` forces it).
	intro=not bool(save.get_value("move","intro_seen",false)) or "--intro" in OS.get_cmdline_user_args()
	automatic=auto
	upstream=0
	MestiaLook.force=true
	start(0,[])


func _store() -> void:
	save.set_value("move","money",money)
	save.set_value("move","levels",levels)
	save.set_value("move","order",order)
	save.set_value("move","done",orders_done)
	save.set_value("move","hotel",hotel)
	save.set_value("move","stars",stars_best)
	save.set_value("move","camera",camera_view)
	save.set_value("move","intro_seen",true)
	if save.save(save_path)!=OK: say("Прогресс остался в этой сессии")


func start(number: int,ids: Array) -> void:
	_slow=0
	Engine.time_scale=1.
	super.start(number,ids)
	loaded=0
	departed=0
	gap=0.
	house_fall=false
	asking=false
	outcome={}
	photo=null
	_photo_wait=0
	if _shot!=null:
		_shot.queue_free()
		_shot=null
	client_art=null
	queue=ORDERS[order].queue.duplicate()
	stack=RoofStack.new()
	stack.vehicle=car
	stack.strap_level=levels[0]
	stack.spring_level=levels[1]
	stack.crew_level=levels[2]
	g._stage.add_child(stack)
	stack.lost.connect(_on_lost)
	stack.keep_lost=true
	stack.wobbled.connect(_on_wobble)
	stack.restored.connect(_on_restored)
	stack.caught.connect(_on_caught)
	stack.catcher=_can_catch
	# Bruno (the tall mover) loads; Pippo rides on top, so the second mover goes.
	if crew!=null and crew.boss!=null: crew.boss.hide()
	partner=AlpineCrew.person(g._stage,false)
	pip=Pip.TOP
	pip_home=Pip.TOP
	pip_t=0.
	gloves=GLOVES
	catches=0
	bonks=0
	_catch_t=0.
	drawer=0.
	drawer_t=0.
	drawers=0
	pick_mode=0
	pick_queue=[]
	pick_body=null
	carried=[]
	still=0.
	picked=0
	pick_last=0.
	_s_prev=0.
	# The tall tower needs a higher, longer chase view.
	g.camera.chase_distance=9.4
	g.camera.chase_height=4.1
	# 3/4 view: the tower reads in profile, so its rocking is visible.
	g.camera.chase_side=2.6
	g.camera.view=camera_view
	var track:=MoveTrack.new()
	g._stage.add_child(track)
	track.build(c)
	_make_ghost()
	if crew!=null and crew.parcel!=null: crew.parcel.hide()
	if free_ride or not intro:
		# Repeat orders and rides skip the fly-in: the car waits in the yard.
		_skip_to_door()
	else:
		# A short fly-in: start closer to the yard so it lands within ~6 s.
		var pose:=c.pose(-34.)
		pose.origin+=Vector3.UP*7.
		g._place_car(pose)
		station=-34.
		last_s=station


func _skip_to_door() -> void:
	car.flying=false
	car.landing=false
	g._place_car(c.pose(0.))
	station=0.
	last_s=0.
	_s_prev=0.
	intro=false
	if free_ride: _begin_ride()
	else: _begin_loading()


## Tap during the fly-in jumps straight to loading.
func skip_intro() -> void:
	if phase==Phase.FLY: _skip_to_door()


func _make_ghost() -> void:
	# Translucent beam at the gate height over the car while loading.
	ghost=MeshInstance3D.new()
	var bm:=BoxMesh.new()
	bm.size=Vector3(3.2,.1,.1)
	ghost.mesh=bm
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(1,.36,.24,.6)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test=true
	ghost.material_override=mat
	ghost.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tag:=Label3D.new()
	tag.text="арка %.1f м" % MoveTrack.CLEARANCE
	tag.font_size=48
	tag.outline_size=14
	tag.pixel_size=.008
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test=true
	tag.modulate=Color("#ffb39e")
	tag.position=Vector3(0,.28,0)
	ghost.add_child(tag)
	g._stage.add_child(ghost)
	ghost.hide()


func _place_ghost() -> void:
	if ghost==null: return
	var p:=car.global_position
	var b:=car.global_basis
	var flat:=Basis.looking_at(Vector3(b.z.x,0,b.z.z).normalized()*-1.)
	ghost.global_transform=Transform3D(flat,Vector3(p.x,c.height_at(p.x,p.z)+MoveTrack.CLEARANCE,p.z))
	ghost.show()


func _begin_loading() -> void:
	phase=Phase.PACK
	phase_time=0.
	gap=.6
	asking=false
	stack.parked=true
	hint_stop=orders_done==0
	if crew!=null:
		# Bruno stands at the car's right door, facing it.
		var b:=car.global_basis
		var right:=Vector3(b.x.x,0,b.x.z).normalized()
		var back:=Vector3(b.z.x,0,b.z.z).normalized()
		var spot:=car.global_position-back*2.1-right*.25
		crew.global_transform=Transform3D(Basis(right,Vector3.UP,right.cross(Vector3.UP)),Vector3(spot.x,c.height_at(spot.x,spot.z),spot.z))
	g.camera.set_process(false)
	_load_camera(1.)
	_store()


## «Покатушки»: empty rack, no order, no timer and no pay.
func _begin_ride() -> void:
	if crew!=null: crew.hide()
	# Day off: Pippo rides in the cabin, the rack is empty.
	pip=Pip.INSIDE
	if is_instance_valid(partner): partner.hide()
	stack.parked=false
	phase=Phase.ROAD
	phase_time=0.
	time=0.
	g.camera.set_process(true)
	g.camera.snap_on_next_frame()
	say("Покатушки   ·   просто едем")


func ride() -> void:
	free_ride=true
	intro=false
	start(0,[])


func to_order() -> void:
	free_ride=false
	intro=false
	start(0,[])


func items() -> Array:
	return queue


func next_key() -> String:
	return queue[loaded] if loaded<queue.size() else ""


func main_key() -> String:
	return ORDERS[order].main


func is_special(key: String) -> bool:
	return key==main_key()


func price_of(key: String) -> int:
	return int(RoofStack.CATALOG[key].price)


func interval() -> float:
	return 1.15-.13*levels[2]


func upgrade_price(index: int) -> int:
	return -1 if levels[index]>=PRICES[index].size() else int(PRICES[index][levels[index]])


## What the client pays right now: the items still on the rack.
func payout() -> int:
	return stack.value()


## Pippo counts toward the clearance while he sits on top or climbs there.
func pippo_high() -> bool:
	return pip==Pip.TOP or pip==Pip.UP or (pip==Pip.DOWN and pip_t<.3)


## Tower top above the road with Pippo if he is up there.
func tower_top(extra := "") -> float:
	return stack.clearance_need(extra)+(PIPPO_H if pippo_high() else 0.)


## 0 passes with Pippo on top, 1 passes only with Pippo inside, 2 hits the arch.
func fits(extra := "") -> int:
	var h:=stack.clearance_need(extra)
	if h+PIPPO_H<=MoveTrack.CLEARANCE: return 0
	return 1 if h<=MoveTrack.CLEARANCE else 2


func _on_lost(i: int,_price: int) -> void:
	var label: String=RoofStack.CATALOG[stack.keys[i]].label
	if phase==Phase.ROAD: say("%s упал   ·   стой, Пиппо подберёт" % label)
	g._audio.impact(6.)
	if MestiaLook.on(): MestiaLook.burst(g,_top_anchor().origin,Color("#b08a5e"),16,.06)
	g.camera.kick=.03
	g.camera.kick_life=.26
	if i==_main_index(-1): drawer=0.
	if phase==Phase.ROAD:
		# Hit-stop, then a short slow motion so the fall reads.
		_slow=Time.get_ticks_msec()+520
		Engine.time_scale=.08
	if _price>loss:
		loss=_price
		loss_at=time


## RoofStack asks before a strap gives way: Pippo holds it if he is on top,
## has a glove left and the pull is not a blow.
func _can_catch(_i: int,cause: String,severity: float) -> bool:
	if phase!=Phase.ROAD or pip!=Pip.TOP or gloves<=0: return false
	if cause!="strain" or severity>CATCH_LIMIT: return false
	gloves-=1
	catches+=1
	return true


func _on_caught(i: int) -> void:
	_catch_t=.55
	g._audio.checkpoint(false)
	_pop("Поймал!",Color("#86ead1"),stack.bodies[i].global_position+Vector3.UP*.6)
	say("Пиппо поймал %s   ·   перчаток %d" % [String(RoofStack.CATALOG[stack.keys[i]].label).to_lower(),gloves])


func _slowmo() -> void:
	if _slow==0: return
	var left:=_slow-Time.get_ticks_msec()
	if left<=0:
		_slow=0
		Engine.time_scale=1.
	elif left<420: Engine.time_scale=.4


## «Ещё»: the movers put the offered extra on the rack.
func more() -> void:
	if phase!=Phase.PACK or not asking: return
	asking=false
	gap=interval()
	phase_time=0.


func depart() -> void:
	if phase!=Phase.PACK or stack.count()==0: return
	# Not while the movers are lifting an item.
	if not asking and next_key()!="" and not house_fall: return
	if crew!=null and crew.parcel!=null: crew.parcel.hide()
	if ghost!=null: ghost.hide()
	asking=false
	stack.parked=false
	stack.wobble=0.
	departed=stack.count()
	hint_stop=false
	g.camera.set_process(true)
	phase=Phase.ROAD
	phase_time=0.
	time=0.
	intro=false
	g.camera.snap_on_next_frame()
	say(PIPPO_STOP[attempt%PIPPO_STOP.size()])


## Tap on Pippo's portrait: into the cabin or back on top. Only with the gas released.
func toggle_pippo() -> bool:
	if phase not in [Phase.PACK,Phase.ROAD] or pick_mode!=0 or pip==Pip.OUT: return false
	var gas:=maxf(Input.get_action_strength(&"throttle"),throttle)
	if phase==Phase.ROAD and gas>.1 and not automatic:
		say("Отпусти газ   ·   Пиппо прыгнет")
		return false
	if pip in [Pip.TOP,Pip.UP]:
		pip=Pip.DOWN
		pip_t=0.
		say("Пиппо, внутрь!   ·   без страховки")
	else:
		pip=Pip.UP
		pip_t=0.
		partner.show()
		say("Пиппо, наверх!")
	return true


func rescue() -> void:
	_cancel_pick(false)
	var before:=recovery
	super.rescue()
	# The car teleports on its next physics step; re-seat the tower after it.
	if stack!=null and recovery>before: stack.pending_snap=true
	if pip==Pip.OUT:
		pip=Pip.INSIDE
		pick_mode=0
		partner.hide()


## The Alpine flight replay would drag the parked tower apart: off in moves.
func play_replay() -> void:
	pass


## C: next drive camera (Сзади, 3/4, Профиль, Диорама, Умная).
func cycle_view() -> void:
	camera_view=(camera_view+1)%RallyDriveCamera.VIEWS.size()
	g.camera.view=camera_view
	say("Камера %d/%d: %s" % [camera_view+1,RallyDriveCamera.VIEWS.size(),RallyDriveCamera.VIEWS[camera_view].name])
	_store()


func again() -> void:
	intro=false
	start(0,[])


func advance() -> void:
	if phase!=Phase.RESULT: return
	order=(order+1)%ORDERS.size()
	_store()
	intro=false
	start(0,[])


func buy(index: int) -> bool:
	if phase!=Phase.RESULT: return false
	var price:=upgrade_price(index)
	if price<0 or money<price: return false
	money-=price
	levels[index]+=1
	_store()
	g._audio.checkpoint(true)
	return true


## Three-quarter side view: car, tower, the mover and the yard.
func _load_camera(blend: float) -> void:
	var h:=stack.height()+PIPPO_H
	var eye:=car.to_global(Vector3(-5.4-h*.55,2.2+h*.45,-3.2-h*.4))
	var look:=car.to_global(stack.base+Vector3(.9,h*.55+.2,.6))
	if g.get_viewport().get_visible_rect().size.aspect()<.85:
		# Portrait: from the road ahead, high, so the tall tower fills the
		# narrow frame and the yard buildings stay out of the lens.
		eye=car.to_global(Vector3(-2.4-h*.35,2.+h*.75,-7.5-h*1.25))
		# Aim low: the HUD covers the lower half, so the tower rides up.
		look=car.to_global(stack.base+Vector3(.3,h*.5-1.6,0))
	var cam:=g.camera
	var want:=Transform3D(Basis.looking_at(look-eye),eye)
	cam.global_transform=cam.global_transform.interpolate_with(want,blend)
	cam.fov=lerpf(cam.fov,52.,blend)


func _load_step(dt: float) -> void:
	car.drive(0.,0.,0.,true,false,false)
	_load_camera(minf(1.,dt*3.))
	_place_ghost()
	var key:=next_key()
	stack.wobble=move_toward(stack.wobble,stack.risk(),dt*.8)
	if house_fall or key=="":
		if crew!=null and crew.parcel!=null: crew.parcel.hide()
		if automatic and phase_time>1.: depart()
		return
	var top:=car.to_global(stack.base+Vector3.UP*(stack.height()+stack.size_of(key).y*.5))
	var lift_id: int=RoofStack.CATALOG[key].get("lift",2)
	if asking:
		# «Ещё?»: Bruno holds the offered extra over the rack and waits.
		if crew!=null: crew.lift(lift_id,.88+.02*sin(phase_time*5.),crew.to_local(top+Vector3.UP*.45))
		if automatic and phase_time>.6:
			if loaded-1<auto_take: more()
			else: depart()
		return
	gap-=dt
	var t:=clampf(1.-gap/interval(),0.,1.)
	if crew!=null: crew.lift(lift_id,t,crew.to_local(top))
	if gap<=0.:
		var will:=stack.risk(key)
		stack.add(key,price_of(key))
		loaded+=1
		_pop("+$%d" % price_of(key),Color("#7ef0c9") if is_special(key) else Color("#ffd04a"))
		g._audio.checkpoint(false)
		asking=loaded<queue.size()
		phase_time=0.
		if will>=1.:
			house_fall=true
			stack.overload()
			say("Башня не выдержала")


func _pop(line: String,col: Color,at := Vector3.INF) -> void:
	var label:=Label3D.new()
	label.text=line
	label.font_size=56
	label.outline_size=16
	label.pixel_size=.009
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate=col
	label.no_depth_test=true
	g._stage.add_child(label)
	label.global_position=at if at!=Vector3.INF else car.to_global(stack.base+Vector3(-.5,stack.height()+.3,-.4))
	var tw:=label.create_tween()
	tw.tween_property(label,"position:y",label.position.y+.8,.7)
	tw.tween_callback(label.queue_free)


func tick(dt: float) -> void:
	_slowmo()
	_catch_t=maxf(0.,_catch_t-dt)
	if phase==Phase.LIFT:
		_begin_loading()
		_pippo_step(dt)
		return
	if phase==Phase.FLY:
		# The fly-in is a short cinematic: autopilot lands in the yard.
		var keep:=automatic
		automatic=true
		super.tick(dt)
		automatic=keep
		_pippo_step(dt)
		return
	if phase==Phase.PACK:
		msg_left=maxf(0.,msg_left-dt)
		phase_time+=dt
		_load_step(dt)
		_pippo_step(dt)
		return
	if phase==Phase.RESULT:
		_photo_step()
		_pippo_step(dt)
		super.tick(dt)
		return
	if phase==Phase.STOP and free_ride:
		# Покатушки loop: back to the yard, keep driving.
		g._place_car(c.pose(0.))
		stack.pending_snap=true
		gate=0
		station=0.
		last_s=0.
		_s_prev=0.
		phase=Phase.ROAD
		return
	if phase==Phase.STOP and not free_ride:
		msg_left=maxf(0.,msg_left-dt)
		phase_time+=dt
		# Ease to a stop at the client: a handbrake stop throws the top item off.
		car.drive(0.,0.,clampf(car.speed*.12,.05,.3),car.speed<.5,false,false)
		if (car.speed<.42 and phase_time>.65) or phase_time>6.: _arrive()
		if phase==Phase.STOP: _pippo_step(dt)
		return
	if phase==Phase.ROAD:
		_pick_step(dt)
		# Strain and hard braking swing the smart camera toward the profile.
		var raw:=(_prev_speed-car.speed)/maxf(dt,1e-4)
		_prev_speed=car.speed
		_decel=lerpf(_decel,clampf(raw,-30.,30.),minf(1.,dt*12.))
		var decel:=_decel
		_drawer_step(decel,dt)
		# Pippo outside: show him and the tower side-on.
		var pick:=.85 if pick_mode!=0 else 0.
		g.camera.tension=maxf(pick,maxf(smoothstep(.35,.8,stack.strain),smoothstep(3.,8.,decel)))
		if automatic: _auto_pippo()
	super.tick(dt)
	if phase==Phase.ROAD or phase==Phase.STOP:
		_arch_check()
		_pippo_step(dt)


## Autoplay hides Pippo before the arch when the tower needs it, then lets him up.
func _auto_pippo() -> void:
	if free_ride: return
	if pip==Pip.TOP and station>MoveTrack.GATE-26. and station<MoveTrack.GATE and stack.clearance_need()+PIPPO_H>MoveTrack.CLEARANCE:
		toggle_pippo()
	elif pip==Pip.INSIDE and station>MoveTrack.GATE+6.:
		toggle_pippo()


## The beam passes over the car at the gate: Pippo on a tower too tall hits it.
func _arch_check() -> void:
	var crossed:=_s_prev<MoveTrack.GATE and station>=MoveTrack.GATE
	_s_prev=station
	if not crossed or not pippo_high() or recovery>0.: return
	if stack.clearance_need()+PIPPO_H<=MoveTrack.CLEARANCE: return
	_bonk()


func _bonk() -> void:
	bonks+=1
	pip=Pip.OUT
	pick_mode=6
	pick_t=0.
	pip_home=Pip.TOP
	var from:=_top_anchor().origin
	var back:=car.global_basis.z
	var land:=_ground(from+back*3.2+car.global_basis.x*.8)
	partner.show()
	partner.global_position=from
	var tw:=partner.create_tween()
	tw.tween_method(func(k: float): partner.global_position=from.lerp(land,k)+Vector3.UP*sin(k*PI)*1.2,0.,1.,.6)
	partner.rotation=Vector3(-PI*.5,car.global_rotation.y,0)
	g._audio.impact(9.)
	g.camera.kick=.05
	g.camera.kick_life=.3
	_pop("БАМ!",Color("#ff7b5c"),from+Vector3.UP*.4)
	if MestiaLook.on(): MestiaLook.burst(g,from+Vector3.UP*.6,Color("#cbbfae"),24,.09)
	say("Пиппо слетел об арку   ·   стой, подберём")


func _drive() -> void:
	if pick_mode in [1,2,3,4,5]:
		var gas:=maxf(Input.get_action_strength(&"throttle"),throttle)
		if gas>.3 and not automatic: _cancel_pick(true)
		else:
			car.drive(0.,0.,1.,true,false,false)
			return
	if automatic and phase==Phase.ROAD and not free_ride:
		_auto_drive()
		return
	super._drive()


## Course speed for autoplay at a station: the slow bend, the arch without
## Pippo on top (GDD: ~15 km/h), the stop at the client.
func _auto_target(s: float) -> float:
	var t:=14.
	if s>118. and s<158.: t=6.2
	if (pip!=Pip.TOP or tower_top()>MoveTrack.CLEARANCE) and absf(s-MoveTrack.GATE)<12.: t=minf(t,4.6)
	if s>=c.length-32.: t=minf(t,maxf(3.8,sqrt(maxf(0.,(c.length-s)*6.1))))
	return t


## Autoplay carries the tower like a careful driver: looks 40 m ahead and
## brakes early, launches softly. Shows that ★★★ is reachable without tricks.
func _auto_drive() -> void:
	var target:=_auto_target(station)
	for d in range(2,42,2):
		target=minf(target,sqrt(pow(_auto_target(station+d),2.)+2.*AUTO_ACCEL*d))
	var gas:=clampf((target-car.speed)*.3,0.,.55 if stack.count()>0 else 1.)
	var slow:=clampf((car.speed-target)*.32,0.,1.)
	if car.impact.wrecked or recovery>0.:
		car.drive(0.,0.,0.,true,false,false)
	else:
		car.drive(_aim(clampf(car.speed*.49+2.7,4.,10.2)),gas,slow,false,false,false)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x,c.height_at(p.x,p.z),p.z)


func _door() -> Vector3:
	return _ground(car.to_global(Vector3(1.3,0,.2)))


func _main_index(_unused := 0) -> int:
	for i in stack.bodies.size():
		if stack.keys[i]==main_key(): return i
	return -1


## Hard braking slides the sideboard drawer toward the nose: its mass shifts
## forward and the tower nods. Pippo on top kicks it back in.
func _drawer_step(decel: float,dt: float) -> void:
	var i:=_main_index()
	if i<0 or not stack.attached[i]:
		drawer=0.
		return
	var node:=stack.arts[i].get_node_or_null("Drawer") as Node3D
	if drawer==0. and decel>DRAWER_DECEL and car.speed>2.:
		drawer=1.
		drawer_t=0.
		drawers+=1
		stack.slots[i].z-=.16
		stack.jig_v[i]+=Vector3(-1.4,0,0)
		if node!=null: node.create_tween().tween_property(node,"position:z",-.6,.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		say("Ящик выехал!")
		return
	if drawer>0.:
		drawer_t+=dt
		if pip==Pip.TOP and pick_mode==0 and drawer_t>.9:
			drawer=0.
			stack.slots[i].z+=.16
			_catch_t=.45
			if node!=null: node.create_tween().tween_property(node,"position:z",-stack.sizes[i].z/RoofStack.SCALE*.5,.16)
			say("Пиппо задвинул ящик ногой")


## Top surface of the highest strapped item, rocking with its art.
func _top_anchor() -> Transform3D:
	var best:=-1
	var y:=-INF
	if stack!=null:
		for i in stack.bodies.size():
			if stack.attached[i] and stack.slots[i].y>y:
				y=stack.slots[i].y
				best=i
	if best<0: return car.global_transform*Transform3D(Basis.IDENTITY,stack.base if stack!=null else Vector3.UP)
	var art:=stack.arts[best]
	var up:=art.global_basis.y.normalized()
	var basis:=car.global_basis.orthonormalized()
	basis=Basis(Quaternion(basis.y,up))*basis
	return Transform3D(basis,stack.bodies[best].global_position+up*stack.sizes[best].y*.5)


## Pippo rides the tower: sits facing forward, leans against the tilt with his
## arms out, grabs on a catch; dives into the cabin and climbs back.
func _pippo_step(dt: float) -> void:
	if not is_instance_valid(partner) or stack==null: return
	stack.assist=move_toward(stack.assist,1. if pip==Pip.TOP and phase==Phase.ROAD else 0.,dt*3.)
	if pip==Pip.OUT: return
	var anchor:=_top_anchor()
	var face:=anchor.basis*Basis(Vector3.UP,PI)
	match pip:
		Pip.INSIDE:
			partner.hide()
			return
		Pip.DOWN:
			pip_t+=dt
			var k:=clampf(pip_t/.6,0.,1.)
			partner.global_transform=Transform3D(face,anchor.origin.lerp(_door()+Vector3.UP*.6,k)+Vector3.UP*sin(k*PI)*.5)
			_seat_pose(0.,0.,0.,1.-k)
			if k>=1.:
				pip=Pip.INSIDE
				partner.hide()
			return
		Pip.UP:
			pip_t+=dt
			var k:=clampf(pip_t/1.5,0.,1.)
			partner.show()
			partner.global_transform=Transform3D(face,(_door()+Vector3.UP*.6).lerp(anchor.origin,k)+Vector3.UP*absf(sin(k*PI*3.))*.15)
			_seat_pose(0.,0.,.6,k)
			if k>=1.: pip=Pip.TOP
			return
	partner.show()
	partner.global_transform=Transform3D(face,anchor.origin)
	# Lean against the tower's tilt; arms wider the worse it gets.
	var tilt:=car.global_basis.inverse()*anchor.basis.y
	_seat_pose(tilt.x,tilt.z,clampf(stack.strain,0.,1.),1.)


func _seat_pose(lean_x: float,lean_z: float,alarm: float,sit: float) -> void:
	var t:=Time.get_ticks_msec()*.001
	var grab:=smoothstep(0.,.2,_catch_t)
	partner.get_node("Chest").rotation=Vector3(.25*sit+lean_z*2.4,0,lean_x*2.4)
	partner.get_node("Chest/Head").rotation=Vector3(-.15*alarm,.35*sin(t*2.1)*(1.-alarm),0)
	for k in [-1,1]:
		partner.get_node("Leg"+str(k)).rotation=Vector3(-1.35*sit,0,k*.18*sit)
		var arm: Node3D=partner.get_node("Chest/Arm"+str(k))
		var wide:=.5+.9*alarm+.12*sin(t*3.+k)
		arm.rotation=Vector3(-2.2*grab,0,-k*wide*(1.-grab))
		partner.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=-.4*(1.-grab)


func _on_wobble(_i: int) -> void:
	if phase!=Phase.ROAD or _wobble_say>0.: return
	_wobble_say=5.
	say(PIPPO_WOBBLE[stack.near_misses%PIPPO_WOBBLE.size()])


func _on_restored(i: int,_price: int) -> void:
	if stack.keys[i]==main_key(): drawer=0.
	_pop("Вернул!",Color("#7ef0c9"))
	g._audio.checkpoint(false)


func _cancel_pick(spoken: bool) -> void:
	if pick_mode==0: return
	for b in carried: if is_instance_valid(b): stack.drop(b)
	if pick_body!=null and is_instance_valid(pick_body) and pick_body.freeze: stack.drop(pick_body)
	carried=[]
	pick_body=null
	pick_queue=[]
	still=0.
	if partner.global_position.distance_to(_door())<5.:
		pick_mode=0
		pip=Pip.INSIDE
		partner.hide()
		partner.rotation=Vector3.ZERO
		if spoken: say("Пиппо запрыгнул на ходу")
	else:
		# Too far to jump in: he waits on the road for the next stop.
		pick_mode=6
		pick_t=0.
		if spoken: say("Пиппо отстал   ·   остановись")


func _next_pick() -> void:
	pick_t=0.
	pick_body=null
	while not pick_queue.is_empty() and carried.size()<PICK_MAX:
		var b: RigidBody3D=pick_queue.pop_front()
		if is_instance_valid(b) and stack.bodies.has(b) and not stack.retired[stack.bodies.find(b)] and not b.freeze:
			pick_body=b
			pick_mode=1
			return
	pick_mode=3 if not carried.is_empty() else 5


func _item_half(b: RigidBody3D) -> float:
	var i:=stack.bodies.find(b)
	return stack.sizes[i].y*.5 if i>=0 else .25


## Run toward a point; true when there.
func _run_to(to: Vector3,dt: float) -> bool:
	var flat:=Vector3(to.x-partner.global_position.x,0,to.z-partner.global_position.z)
	var d:=flat.length()
	if d<.55: return true
	var dir:=flat/d
	var p:=partner.global_position+dir*minf(d,RUN_SPEED*dt)
	partner.global_position=_ground(p)
	partner.global_basis=Basis.looking_at(-dir)
	return false


func _pose(run: float,carry: float,crouch: float) -> void:
	var swing:=sin(pick_t*18.)*run
	partner.get_node("Chest").rotation=Vector3(.18*run+.7*crouch,0,0)
	partner.get_node("Chest/Head").rotation=Vector3(0,.25*sin(pick_t*9.)*run,0)
	for k in [-1,1]:
		partner.get_node("Leg"+str(k)).rotation=Vector3(.75*k*swing,0,0)
		var arm:Node3D=partner.get_node("Chest/Arm"+str(k))
		arm.rotation=Vector3(lerpf(-.7*k*swing,-2.95,carry)-1.1*crouch,0,0)
		partner.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=lerpf(-.5,-.35,carry)


## Items Pippo carries ride overhead in a wobbly pile.
func _hold_carried() -> void:
	var h:=1.55
	for b in carried:
		if not is_instance_valid(b): continue
		var half:=_item_half(b)
		var at:=partner.global_position+Vector3.UP*(h+half)+partner.global_basis.x*sin(pick_t*11.+h)*.1
		b.global_transform=Transform3D(partner.global_basis.rotated(partner.global_basis.z,sin(pick_t*11.)*.12),at)
		h+=half*2.


func _pick_step(dt: float) -> void:
	_wobble_say=maxf(0.,_wobble_say-dt)
	if stack==null or not is_instance_valid(partner): return
	if pick_mode in [0,6]:
		if pick_mode==6:
			pick_t+=dt
			_pose(0.,0.,0.)
		var stopped:=not (automatic or recovery>0. or car.speed>.7 or car.impact.wrecked)
		if not stopped:
			still=0.
			return
		still+=dt
		if still<.35: return
		var near:=stack.pickable(car.global_position,PICK_RADIUS)
		var waiting:=pick_mode==6
		if near.is_empty() and not waiting: return
		if waiting and partner.global_position.distance_to(car.global_position)>30.:
			# Left far behind: he hitched a ride and runs up from behind the car.
			partner.global_position=_ground(car.global_position+car.global_basis.z*12.)
		if pick_mode==0:
			pip_home=Pip.INSIDE if pip in [Pip.INSIDE,Pip.DOWN] else Pip.TOP
			partner.global_position=_door()
		partner.rotation=Vector3.ZERO
		partner.show()
		pip=Pip.OUT
		pick_queue=near
		carried=[]
		pick_total=0.
		_next_pick()
		say(PIPPO_PICK[picked%PIPPO_PICK.size()])
		return
	pick_t+=dt
	pick_total+=dt
	if pick_mode==1 and (pick_body==null or not is_instance_valid(pick_body)):
		_next_pick()
		return
	_hold_carried()
	match pick_mode:
		1:
			_pose(1.,0. if carried.is_empty() else 1.,0.)
			if _run_to(_ground(pick_body.global_position),dt) or pick_t>4.:
				pick_mode=2
				pick_t=0.
		2:
			_pose(0.,0.,smoothstep(0.,.08,pick_t))
			if pick_t>=.14:
				stack.carry(pick_body)
				carried.append(pick_body)
				_next_pick()
		3:
			_pose(1.,1.,0.)
			if _run_to(_door(),dt) or pick_t>4.:
				pick_mode=4
				pick_t=0.
				pick_from=partner.global_position+Vector3.UP*1.6
		4:
			# Throw the pile up onto the rack, one item after another.
			var k:=clampf(pick_t/.3,0.,1.)
			_pose(0.,1.-k,0.)
			partner.global_position=_door()+Vector3.UP*sin(k*PI)*.3
			for n in carried.size():
				var b:=carried[n]
				if not is_instance_valid(b): continue
				var top:=car.to_global(stack.base+Vector3.UP*(stack.height()+_item_half(b)))
				b.global_transform=Transform3D(car.global_basis.rotated(car.global_basis.x,(1.-k)*TAU),pick_from.lerp(top,k)+Vector3.UP*(sin(k*PI)*1.1+n*.3*(1.-k)))
			if k>=1.:
				for b in carried:
					if is_instance_valid(b):
						stack.restore(b)
						picked+=1
				carried=[]
				pick_last=pick_total
				pick_queue=stack.pickable(car.global_position,PICK_RADIUS)
				_next_pick()
		5:
			# Run back to the car, then up on top (or into the cabin).
			if not _run_to(_door(),dt) and pick_t<4.:
				_pose(1.,0.,0.)
				return
			pick_mode=0
			still=-.6
			partner.rotation=Vector3.ZERO
			if pip_home==Pip.INSIDE:
				pip=Pip.INSIDE
				partner.hide()
			else:
				pip=Pip.UP
				pip_t=.9


func _arrive() -> void:
	if phase!=Phase.STOP: return
	_slow=0
	Engine.time_scale=1.
	stack.settle()
	var got:=stack.delivered()
	var o: Dictionary=ORDERS[order]
	var main_ok:=false
	var paid_items:=0
	for i in got:
		paid_items+=stack.prices[i]
		if stack.keys[i]==main_key(): main_ok=true
	var lost_count:=stack.bodies.size()-got.size()
	var hot:=time<=float(o.hot)
	var stars:=0
	if main_ok: stars=1
	if main_ok and lost_count==0: stars=2
	if stars==2 and hot: stars=3
	var tip:=int(o.tip) if stars==3 else 0
	fee=paid_items+tip
	var key:=str(order)
	stars_best[key]=maxi(int(stars_best.get(key,0)),stars)
	money+=fee
	orders_done+=1
	hotel+=got.size()
	streak_fail=streak_fail+1 if lost_count>=2 else 0
	var line:String=o.happy if stars>=2 else (o.fine if main_ok else o.sad)
	outcome={"fee":fee,"items":paid_items,"tip":tip,"hot":hot,"hot_limit":o.hot,"stars":stars,
		"delivered":got,"lost":lost_count,"main_ok":main_ok,"seconds":time,"catches":catches,
		"bonks":bonks,"drawers":drawers,"near":stack.near_misses,"picked":picked,"line":line}
	var id:="%s/move/%d" % [series,attempt]
	if not ledger.has_section_key("receipts",id):
		ledger.set_value("receipts",id,{"amount":fee,"order":order,"items":got.size(),"lost":lost_count,"seconds":time})
		ledger.save(path)
	_store()
	phase=Phase.RESULT
	phase_time=0.
	_unload_to_client(got)
	# Photo «Довезли!»: the client's door without the HUD, a few frames later.
	_photo_wait=4


## Delivered items leave the rack and stand at the client's door with Nino
## and Pippo: the world remembers the job, and the photo shows it.
func _unload_to_client(got: Array) -> void:
	var s:=c.length-4.
	var d:=c.direction(s)
	var yaw:=atan2(-d.x,-d.y)-PI*.5
	client_art=Node3D.new()
	g._stage.add_child(client_art)
	var spots:={"sideboard":Vector2(0.,-7.4),"dishcrate":Vector2(-1.15,-6.75),"floorlamp":Vector2(1.15,-7.25)}
	for i in got:
		var key: String=stack.keys[i]
		stack.bodies[i].hide()
		if not spots.has(key): continue
		var size: Vector3=RoofStack.CATALOG[key].size
		var art:=Node3D.new()
		client_art.add_child(art)
		stack._custom(art,key,size)
		art.scale=Vector3.ONE*RoofStack.SCALE
		var p2:=c.road(s+spots[key].x,spots[key].y)
		var ground:=Vector3(p2.x,c.height_at(p2.x,p2.y),p2.y)
		art.rotation.y=yaw
		if key=="floorlamp":
			# Stood upright: base on the ground, shade on top.
			art.rotate_object_local(Vector3.BACK,PI*.5)
			art.global_position=ground+Vector3.UP*size.x*RoofStack.SCALE*.5
		else:
			art.global_position=ground+Vector3.UP*size.y*RoofStack.SCALE*.5
	var look:=c.road(s,0.)
	# Nino beside her sideboard; Pippo cheering, arms up.
	var nino:=AlpineCrew.person(client_art,true,true)
	_stand(nino,c.road(s-1.9,-6.3),look)
	if is_instance_valid(partner):
		pip=Pip.OUT
		partner.show()
		_stand(partner,c.road(s+.9,-5.5),look)
		partner.get_node("Chest").rotation=Vector3.ZERO
		partner.get_node("Chest/Head").rotation=Vector3(-.2,0,0)
		for k in [-1,1]:
			partner.get_node("Leg"+str(k)).rotation=Vector3.ZERO
			partner.get_node("Chest/Arm"+str(k)).rotation=Vector3(-2.7,0,-k*.35)
			partner.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=-.2


## A person on the ground at a road point, facing another road point.
func _stand(who: Node3D,at: Vector2,face: Vector2) -> void:
	who.global_position=Vector3(at.x,c.height_at(at.x,at.y),at.y)
	who.rotation=Vector3(0,atan2(face.x-at.x,face.y-at.y),0)


## The photo «Довезли!»: low, from the road toward the client's door, so
## Nino, the sideboard, Pippo and the car share one 16:9 frame.
func _photo_view() -> Transform3D:
	var s:=c.length-4.
	var e2:=c.road(s-5.4,-.7)
	var eye:=Vector3(e2.x,c.height_at(e2.x,e2.y)+1.8,e2.y)
	var l2:=c.road(s+1.,-3.4)
	var look:=Vector3(l2.x,c.height_at(l2.x,l2.y)+1.,l2.y)
	return Transform3D(Basis.looking_at(look-eye),eye)


func _photo_camera(blend: float) -> void:
	var cam:=g.camera
	var want:=_photo_view()
	if g.get_viewport().get_visible_rect().size.aspect()<.85:
		# Portrait background: step back so the group fits the narrow view.
		want.origin+=want.basis.z*6.+Vector3.UP*1.2
	cam.global_transform=cam.global_transform.interpolate_with(want,blend)
	cam.fov=lerpf(cam.fov,50.,blend)


## A 16:9 shot from its own viewport: the same framing on any screen, no HUD.
func _photo_step() -> void:
	if _photo_wait<=0: return
	g.camera.set_process(false)
	_photo_camera(1.)
	if _photo_wait==4 and DisplayServer.get_name()!="headless":
		_shot=SubViewport.new()
		_shot.size=Vector2i(768,432)
		_shot.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		var cam:=Camera3D.new()
		cam.fov=50.
		cam.far=600.
		_shot.add_child(cam)
		g.add_child(_shot)
		cam.transform=_photo_view()
		cam.current=true
	_photo_wait-=1
	if _photo_wait>0: return
	if _shot!=null:
		var img:=_shot.get_texture().get_image()
		if img!=null and not img.is_empty(): photo=ImageTexture.create_from_image(img)
		_shot.queue_free()
		_shot=null


func height_line() -> String:
	var h:=stack.clearance_need()
	return "Башня %.1f м   ·   с Пиппо %.1f   ·   арка %.1f" % [h,h+PIPPO_H,MoveTrack.CLEARANCE]


func objective() -> String:
	if phase==Phase.FLY: return "Бюро «Бруно и Пиппо»   ·   коснись — пропустить"
	if phase==Phase.PACK:
		if house_fall: return "Упало у дома   ·   едем с тем, что есть"
		var key:=next_key()
		if key=="": return "Всё на крыше   ·   поехали"
		if asking: return "Ещё %s?   +$%d" % [String(RoofStack.CATALOG[key].label).to_lower(),price_of(key)]
		var star:="★ " if is_special(key) else ""
		return "Грузим: %s%s" % [star,RoofStack.CATALOG[key].label]
	if phase==Phase.STOP: return "Сдаём груз"
	if phase==Phase.RESULT: return "Довезли!"
	if free_ride: return "Покатушки   ·   свободная езда"
	if pick_mode in [1,2,3,4]: return "Пиппо собирает   ·   газ — уехать без него"
	if pick_mode==6: return "Пиппо на дороге   ·   остановись рядом"
	if phase==Phase.ROAD and car.speed>.7 and not stack.pickable(car.global_position,18.).is_empty():
		return "Упало! Остановись — Пиппо подберёт"
	if msg_left>0.: return message
	if station>MoveTrack.GATE-30. and station<MoveTrack.GATE:
		if stack.clearance_need()>MoveTrack.CLEARANCE: return "Арка %.1f м — верх не пройдёт!" % MoveTrack.CLEARANCE
		if pippo_high() and stack.clearance_need()+PIPPO_H>MoveTrack.CLEARANCE: return "Арка! Пиппо, внутрь — жми портрет"
	var at: float=c.CHECKS[leg][gate]
	if station>at+8.: return "↶   Назад к дороге  ·  R"
	return "%s   ·   %d м" % [ORDERS[order].client,ceili(maxf(0.,c.length-station))]
