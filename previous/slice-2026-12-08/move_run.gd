class_name MoveRun
extends AlpineRun
## Level 1 core loop «Первый заказ»: movers stack items on the roof until the
## player presses Стоп, then the car drives 240 m to the client.
## Payout = order base + delivered value × floor bonus − fines for lost items.
## Floor bonus: +15 % of the delivered value for every delivered item above the fourth.
## Pickup: stop near fallen items and Pippo runs out, grabs them one by one and
## throws them back on top (the fine is refunded). Gas leaves without him.

const ORDERS := [
	{"client":"Сыровар Урс","line":"Урс переезжает к сыроварне","base":40,"special":"cheese",
		"happy":"Урс: «Сыр цел — с меня фондю!»","sad":"Урс: «Где мои вещи?..»",
		"items":["box","books","cheese","china","chair","kettle","dishes","tv","lamp","chest"]},
	{"client":"Учительница Ида","line":"Ида везёт класс к сестре","base":50,"special":"china",
		"happy":"Ида: «Пять с плюсом!»","sad":"Ида: «Двойка за аккуратность»",
		"items":["books","box","linen","rug","china","kettle","dishes","tv","lamp","chest"]},
	{"client":"Фотограф Лео","line":"Лео открывает ателье","base":60,"special":"tv",
		"happy":"Лео: «Отличный кадр!»","sad":"Лео: «Это кадр для рубрики „Ой“»",
		"items":["box","chair","china","dishes","kettle","tv","cheese","lamp","sofa","chest"]},
]
const HEAVY := ["lamp","chest","sofa"]
const UPGRADES := [
	{"key":"straps","label":"Ремни","line":"риск −15 %"},
	{"key":"springs","label":"Подвеска","line":"меньше качки"},
	{"key":"crew","label":"Грузчики","line":"ровнее, быстрее"},
]
const PRICES := [[60,120,200],[80,140,220],[50,100,160]]
const FLOOR_BONUS := .15
const STAR_ITEMS := 6
const PIPPO_STOP := ["Пиппо: «Поехали, шеф!»","Пиппо: «Держится — значит едем»","Пиппо: «Только без кочек!»"]
const FLIGHT_AFTER := 3
const PICK_RADIUS := 11.
const RUN_SPEED := 4.8
const PIPPO_PICK := ["Пиппо: «Ничего не упало!»","Пиппо: «Поймал! Почти»","Пиппо: «Бруно, держи крепче!»"]
const PIPPO_WOBBLE := ["Пиппо: «Держи-и-и!»","Пиппо: «Стоит! Стоит!»","Пиппо: «Мама миа…»"]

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
var auto_risk := .72
var outcome := {}
var intro := true
var streak_fail := 0
var queue: Array = []
var departed := 0
var ghost: MeshInstance3D
var hint_stop := false
var _slow := 0
var partner: Node3D
var pick_queue: Array[RigidBody3D] = []
var pick_body: RigidBody3D
## 0 idle, 1 runs out, 2 grabs, 3 runs back, 4 throws, 5 climbs in.
var pick_mode := 0
var pick_t := 0.
var pick_from := Vector3.ZERO
var still := 0.
var picked := 0
var _wobble_say := 0.
## Camera preset for the drive (RallyDriveCamera.VIEWS), -1 = old chase.
var camera_view := 4
var _prev_speed := 0.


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
	automatic=auto
	upstream=0
	start(0,[])


func _store() -> void:
	save.set_value("move","money",money)
	save.set_value("move","levels",levels)
	save.set_value("move","order",order)
	save.set_value("move","done",orders_done)
	save.set_value("move","hotel",hotel)
	save.set_value("move","stars",stars_best)
	save.set_value("move","camera",camera_view)
	if save.save(save_path)!=OK: say("Прогресс остался в этой сессии")


func start(number: int,ids: Array) -> void:
	_slow=0
	Engine.time_scale=1.
	super.start(number,ids)
	loaded=0
	departed=0
	gap=0.
	house_fall=false
	outcome={}
	_shuffle()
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
	partner=AlpineCrew.person(g._stage,false)
	partner.hide()
	pick_mode=0
	pick_queue=[]
	pick_body=null
	still=0.
	picked=0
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
	if not intro:
		# Repeat orders skip the fly-in: the car waits at the client's door.
		_skip_to_door()


func _skip_to_door() -> void:
	g._place_car(c.pose(0.))
	station=0.
	last_s=0.
	_begin_loading()


## Tap during the fly-in jumps straight to loading.
func skip_intro() -> void:
	if phase==Phase.FLY: _skip_to_door()


## Same order, new sequence each attempt; heavy items stay in the second half.
func _shuffle() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash("%d/%d/%d" % [order,attempt,orders_done])
	var light: Array=[]
	var heavy: Array=[]
	for k in ORDERS[order].items:
		if k in HEAVY: heavy.append(k)
		else: light.append(k)
	_mix(light,rng)
	queue=light.slice(0,5)
	var tail:=light.slice(5)+heavy
	_mix(tail,rng)
	queue+=tail


func _mix(list: Array,rng: RandomNumberGenerator) -> void:
	for i in range(list.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var t=list[i]
		list[i]=list[j]
		list[j]=t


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
	stack.parked=true
	hint_stop=orders_done==0
	if crew!=null:
		# Movers stand at the car's right door, facing it.
		var b:=car.global_basis
		var right:=Vector3(b.x.x,0,b.x.z).normalized()
		var back:=Vector3(b.z.x,0,b.z.z).normalized()
		var spot:=car.global_position-back*2.1-right*.25
		crew.global_transform=Transform3D(Basis(right,Vector3.UP,right.cross(Vector3.UP)),Vector3(spot.x,c.height_at(spot.x,spot.z),spot.z))
	g.camera.set_process(false)
	_load_camera(1.)


func items() -> Array:
	return queue


func next_key() -> String:
	return queue[loaded] if loaded<queue.size() else ""


func is_special(key: String) -> bool:
	return key==ORDERS[order].special


func price_of(key: String) -> int:
	var p: int=RoofStack.CATALOG[key].price
	return p*2 if is_special(key) else p


func interval() -> float:
	return 1.15-.13*levels[2]


func upgrade_price(index: int) -> int:
	return -1 if levels[index]>=PRICES[index].size() else int(PRICES[index][levels[index]])


## Multiplier on delivered value for a tower of n items.
func bonus(n: int) -> float:
	return 1.+FLOOR_BONUS*maxi(0,n-4)


## The one number the player watches: what the client pays right now.
func payout() -> int:
	var n:=stack.count()
	if stack.count()==0: return maxi(0,-stack.fines)
	return maxi(0,int(ORDERS[order].base)+roundi(stack.value()*bonus(n))-stack.fines)


func _on_lost(i: int,price: int) -> void:
	var label: String=RoofStack.CATALOG[stack.keys[i]].label
	say("%s   −$%d" % [label,price])
	g._audio.impact(6.)
	g.camera.kick=.03
	g.camera.kick_life=.26
	if phase==Phase.ROAD:
		# Hit-stop, then a short slow motion so the fall reads.
		_slow=Time.get_ticks_msec()+520
		Engine.time_scale=.08
	if price>loss:
		loss=price
		loss_at=time


func _slowmo() -> void:
	if _slow==0: return
	var left:=_slow-Time.get_ticks_msec()
	if left<=0:
		_slow=0
		Engine.time_scale=1.
	elif left<420: Engine.time_scale=.4


func depart() -> void:
	if phase!=Phase.PACK or stack.count()==0: return
	if crew!=null and crew.parcel!=null: crew.parcel.hide()
	if ghost!=null: ghost.hide()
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


func rescue() -> void:
	_cancel_pick(false)
	var before:=recovery
	super.rescue()
	# The car teleports on its next physics step; re-seat the tower after it.
	if stack!=null and recovery>before: stack.pending_snap=true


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


## Three-quarter side view: car, tower, both movers and the client's door.
func _load_camera(blend: float) -> void:
	var h:=stack.height()
	var far:=1.75 if g.get_viewport().get_visible_rect().size.aspect()<.85 else 1.
	var eye:=car.to_global(Vector3((-5.4-h*.55)*far,2.2+h*.45*far,(-3.2-h*.4)*far))
	var look:=car.to_global(stack.base+Vector3(.9,h*.55+.2,.6))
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
	if automatic and stack.risk(key)>auto_risk:
		depart()
		return
	gap-=dt
	var t:=clampf(1.-gap/interval(),0.,1.)
	if crew!=null:
		var top:=car.to_global(stack.base+Vector3.UP*(stack.height()+stack.size_of(key).y*.5))
		var id: int=RoofStack.CATALOG[key].id
		crew.lift(id if id>=0 else 2,t,crew.to_local(top))
	if gap<=0.:
		gap=interval()
		var will:=stack.risk(key)
		stack.add(key,price_of(key))
		loaded+=1
		_pop("+$%d" % price_of(key),Color("#7ef0c9") if is_special(key) else Color("#ffd04a"))
		g._audio.checkpoint(false)
		if will>=1.:
			house_fall=true
			stack.overload()
			say("Башня не выдержала")


func _pop(line: String,col: Color) -> void:
	var label:=Label3D.new()
	label.text=line
	label.font_size=56
	label.outline_size=16
	label.pixel_size=.009
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate=col
	label.no_depth_test=true
	g._stage.add_child(label)
	label.global_position=car.to_global(stack.base+Vector3(-.5,stack.height()+.3,-.4))
	var tw:=label.create_tween()
	tw.tween_property(label,"position:y",label.position.y+.8,.7)
	tw.tween_callback(label.queue_free)


func tick(dt: float) -> void:
	_slowmo()
	if phase==Phase.LIFT:
		_begin_loading()
		return
	if phase==Phase.FLY:
		# The fly-in is a short cinematic: autopilot lands at the client's door.
		var keep:=automatic
		automatic=true
		super.tick(dt)
		automatic=keep
		return
	if phase==Phase.PACK:
		msg_left=maxf(0.,msg_left-dt)
		phase_time+=dt
		_load_step(dt)
		return
	if phase==Phase.ROAD:
		_pick_step(dt)
		# Strain and hard braking swing the smart camera toward the profile.
		var decel:=(_prev_speed-car.speed)/maxf(dt,1e-4)
		_prev_speed=car.speed
		# Pippo outside: show him and the tower side-on.
		var pick:=.85 if pick_mode!=0 else 0.
		g.camera.tension=maxf(pick,maxf(smoothstep(.35,.8,stack.strain),smoothstep(3.,8.,decel)))
	super.tick(dt)


func _drive() -> void:
	if pick_mode!=0:
		var gas:=maxf(Input.get_action_strength(&"throttle"),throttle)
		if gas>.3 and not automatic: _cancel_pick(true)
		else:
			car.drive(0.,0.,1.,true,false,false)
			return
	super._drive()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x,c.height_at(p.x,p.z),p.z)


func _door() -> Vector3:
	return _ground(car.to_global(Vector3(1.3,0,.2)))


func _on_wobble(_i: int) -> void:
	if phase!=Phase.ROAD or _wobble_say>0.: return
	_wobble_say=5.
	say(PIPPO_WOBBLE[stack.near_misses%PIPPO_WOBBLE.size()])


func _on_restored(_i: int,price: int) -> void:
	_pop("+$%d" % price,Color("#7ef0c9"))
	g._audio.checkpoint(false)


func _cancel_pick(spoken: bool) -> void:
	if pick_mode==0: return
	if pick_body!=null and stack!=null: stack.drop(pick_body)
	pick_body=null
	pick_queue=[]
	pick_mode=0
	still=0.
	if is_instance_valid(partner): partner.hide()
	if spoken: say("Пиппо запрыгнул на ходу")


func _next_pick() -> void:
	pick_t=0.
	pick_body=null
	while not pick_queue.is_empty():
		var b: RigidBody3D=pick_queue.pop_front()
		if is_instance_valid(b) and stack.bodies.has(b) and not stack.retired[stack.bodies.find(b)]:
			pick_body=b
			pick_mode=1
			return
	pick_mode=5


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
	var swing:=sin(pick_t*15.)*run
	partner.get_node("Chest").rotation.x=.18*run+.7*crouch
	partner.get_node("Chest/Head").rotation.y=.25*sin(pick_t*9.)*run
	for k in [-1,1]:
		partner.get_node("Leg"+str(k)).rotation.x=.75*k*swing
		var arm:Node3D=partner.get_node("Chest/Arm"+str(k))
		arm.rotation.x=lerpf(-.7*k*swing,-2.95,carry)-1.1*crouch
		partner.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=lerpf(-.5,-.35,carry)


func _pick_step(dt: float) -> void:
	_wobble_say=maxf(0.,_wobble_say-dt)
	if stack==null or not is_instance_valid(partner): return
	if pick_mode==0:
		if automatic or recovery>0. or car.speed>.7 or car.impact.wrecked:
			still=0.
			return
		still+=dt
		if still<.35: return
		pick_queue=stack.pickable(car.global_position,PICK_RADIUS)
		if pick_queue.is_empty(): return
		partner.global_position=_door()
		partner.show()
		_next_pick()
		say(PIPPO_PICK[picked%PIPPO_PICK.size()])
		return
	pick_t+=dt
	if pick_mode in [1,2,3,4] and (pick_body==null or not is_instance_valid(pick_body)):
		_next_pick()
		return
	match pick_mode:
		1:
			_pose(1.,0.,0.)
			if _run_to(_ground(pick_body.global_position),dt) or pick_t>7.:
				pick_mode=2
				pick_t=0.
		2:
			_pose(0.,0.,smoothstep(0.,.14,pick_t))
			if pick_t>=.28:
				stack.carry(pick_body)
				pick_mode=3
				pick_t=0.
		3:
			_pose(1.,1.,0.)
			var arrived:=_run_to(_door(),dt)
			var half:=_item_half(pick_body)
			# Held overhead, wobbling: he can barely see where he runs.
			var over:=partner.global_position+Vector3.UP*(1.55+half)+partner.global_basis.x*sin(pick_t*11.)*.12
			pick_body.global_transform=Transform3D(partner.global_basis.rotated(partner.global_basis.z,sin(pick_t*11.)*.18),over)
			if arrived or pick_t>7.:
				pick_mode=4
				pick_t=0.
				pick_from=pick_body.global_position
		4:
			var k:=clampf(pick_t/.42,0.,1.)
			_pose(0.,1.-k,0.)
			partner.global_position=_door()+Vector3.UP*sin(k*PI)*.3
			var top:=car.to_global(stack.base+Vector3.UP*(stack.height()+_item_half(pick_body)))
			pick_body.global_transform=Transform3D(car.global_basis.rotated(car.global_basis.x,(1.-k)*TAU),pick_from.lerp(top,k)+Vector3.UP*sin(k*PI)*1.1)
			if k>=1.:
				stack.restore(pick_body)
				picked+=1
				pick_queue=stack.pickable(car.global_position,PICK_RADIUS)
				_next_pick()
		5:
			_pose(1.,0.,0.)
			if _run_to(_door(),dt) or pick_t>3.:
				partner.hide()
				pick_mode=0
				still=-.6


func _arrive() -> void:
	if phase!=Phase.STOP: return
	_slow=0
	Engine.time_scale=1.
	stack.settle()
	var got:=stack.delivered()
	var earned:=stack.value()
	var base_fee: int=ORDERS[order].base
	var lost_count:=stack.bodies.size()-got.size()
	var mult:=bonus(got.size())
	var extra:=roundi(earned*mult)-earned
	# The order fee is paid only for a real delivery.
	if got.is_empty(): base_fee=0
	fee=maxi(0,base_fee+earned+extra-stack.fines)
	var stars:=0 if got.is_empty() else 1
	if lost_count<=1 and got.size()>=3: stars=2
	if lost_count==0 and got.size()>=STAR_ITEMS: stars=3
	var key:=str(order)
	var first_three:=stars==3 and int(stars_best.get(key,0))<3
	stars_best[key]=maxi(int(stars_best.get(key,0)),stars)
	money+=fee
	orders_done+=1
	hotel+=got.size()
	streak_fail=streak_fail+1 if lost_count>=3 else 0
	outcome={"base":base_fee,"earned":earned,"extra":extra,"mult":mult,"fines":stack.fines,"fee":fee,
		"stars":stars,"delivered":got,"lost":lost_count,"first_three":first_three,"seconds":time,
		"flight":orders_done>=FLIGHT_AFTER,"line":ORDERS[order].happy if stars>=2 else ORDERS[order].sad}
	var id:="%s/move/%d" % [series,attempt]
	if not ledger.has_section_key("receipts",id):
		ledger.set_value("receipts",id,{"amount":fee,"order":order,"items":got.size(),"lost":lost_count,"seconds":time})
		ledger.save(path)
	_store()
	phase=Phase.RESULT
	phase_time=0.


func height_line() -> String:
	return "Башня %.1f м   ·   арка %.1f м" % [stack.clearance_need(),MoveTrack.CLEARANCE]


func objective() -> String:
	if phase==Phase.FLY: return "Летим к клиенту   ·   коснись — пропустить"
	if phase==Phase.PACK:
		if house_fall: return "Упало у дома   ·   едем с тем, что есть"
		var key:=next_key()
		if key=="": return "Всё погружено   ·   в путь"
		var star:="★ " if is_special(key) else ""
		return "Несут: %s%s   +$%d" % [star,RoofStack.CATALOG[key].label,price_of(key)]
	if phase==Phase.STOP: return "Сдаём груз"
	if phase==Phase.RESULT: return "Доставлено"
	if phase==Phase.ROAD and pick_mode!=0: return "Пиппо собирает вещи   ·   газ — уехать без него"
	if phase==Phase.ROAD and car.speed>.7 and not stack.pickable(car.global_position,18.).is_empty():
		return "Упало! Остановись — Пиппо подберёт"
	if msg_left>0.: return message
	if station>MoveTrack.GATE-30. and station<MoveTrack.GATE and stack.clearance_need()>MoveTrack.CLEARANCE:
		return "Арка %.1f м — верх не пройдёт!" % MoveTrack.CLEARANCE
	var at: float=c.CHECKS[leg][gate]
	if station>at+8.: return "↶   Назад к дороге  ·  R"
	return "%s   ·   %d м" % [ORDERS[order].client,ceili(maxf(0.,c.length-station))]
