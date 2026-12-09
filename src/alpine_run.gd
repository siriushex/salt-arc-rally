class_name AlpineRun
extends RefCounted

enum Phase { FLY, LIFT, PACK, ROAD, STOP, RESULT }
const FULL := [0,1,2,3,4,5,6,7]
const TITLES := [
	["Посадка у фонтана","Старая площадь","Виноградники","Гребень","Сыроварня"],
	["Двор сыроварни","Арка или объезд","За воротами","Пляж","Мокрый песок","Склад у причала"],
	["Причал","Брод","Лесная колея","Карьер","Шпилька","Отель Bellevue"]]
## Admin: force a car for every leg (-1 = story default).
static var car_override := -1
var g: SaltArcRally
var c: AlpineCourse
var car: RallyVehicle
var bed: FreightBed
var crew: AlpineCrew
var fridge: Node3D
var phase := Phase.FLY
var leg := 0
var automatic := false
var bypass := false
var stage_in := []
var delivered := []
var last_load := 4
var load_clock := 0.
var time := 0.
var phase_time := 0.
var gate := 0
var station := -75.
var lateral := 0.
var duck := true
var fee := 0
var paid := 0
var recovery := 0.
var danger := 0.
var message := ""
var msg_left := 0.
var attempt := 0
var series := ""
var ledger:=ConfigFile.new()
var path := ""
var last_s := 0.
var upstream := 0
var loss := -1
var loss_at := 0.
var frames := []
var frame_time := 0.
var replay := 0.
var reel_index := 0
var ghosts := {}
var room: AlpineRoom
var throttle := 0.
var steering := 0.
var brake := 0.


func begin(game: SaltArcRally,number: int,auto: bool) -> void:
	g=game
	series=str(Time.get_unix_time_from_system())+"-"+str(Time.get_ticks_usec())
	path=g.record_path.get_basename()+"-alpine.cfg"
	ledger.load(path)
	automatic=auto
	upstream=0
	start(number,FULL if number==2 else [])


func start(number: int,ids: Array) -> void:
	g.get_tree().paused=false
	g.alpine_ui.menu=""
	g.alpine_ui.clear_pedals()
	leg=number
	stage_in=ids.duplicate()
	delivered=[]
	attempt+=1
	g.vehicle_index=car_override if car_override>=0 else (1 if leg==0 else 2)
	phase=[Phase.FLY,Phase.PACK,Phase.ROAD][leg]
	AlpineCourse.long_road=(self as Object) is MoveRun
	g._load_course(false,false)
	c=g.course
	car=g.car
	g.camera.set_mode(2)
	g.camera.chase_side=.63
	g.camera.view=-1
	g.camera.far=865.
	bed=null
	crew=null
	fridge=null
	room=null
	station=-75. if leg==0 else 0.
	last_s=station
	lateral=0.
	phase_time=0.
	gate=0
	time=0.
	fee=0
	paid=upstream
	duck=true
	load_clock=0.
	last_load=4
	danger=0.
	recovery=0.
	msg_left=0.
	frames=[]
	ghosts.clear()
	frame_time=0.
	replay=0.
	loss=-1
	loss_at=0.
	bypass=leg==1
	if leg==0:
		car.toggle_flight()
	else:
		bed=FreightBed.new()
		bed.alpine=true
		bed.packing=leg==1
		bed.strapped=leg==2
		g._stage.add_child(bed)
		bed.mount(car,car.global_transform)
		bed.load_ids([0,1,2,3] if leg==1 else stage_in,car.global_transform)
		bed.dropped.connect(_dropped)
		if leg==1:
			var mint:=AlpineCrew.fridge(g._stage)
			mint.position=Vector3(-6.31,2.31,0)
		else:
			var box:=AlpineCrew.cheese(car)
			box.position=Vector3(0,car.tune.roof_center.y+car.tune.roof_size.y*.5+.155,-.09)
			car.set_payload(12.)
	if leg<2:
		crew=AlpineCrew.new()
		g._stage.add_child(crew)
		crew.position=Vector3.UP*c.base_height(0.)
		if leg==0:
			crew.lift(-1,0.,Vector3.ZERO)
			crew.boss.position.x=-2.68
		else: _load_pose()


func _load_pose() -> void:
	if last_load>=FreightBed.SIZE.size():
		if crew.parcel!=null: crew.parcel.hide()
		return
	var seat: Vector3=FreightBed.SEAT[last_load]
	crew.lift(last_load,load_clock/1.5,seat+Vector3.UP*(1.42+bed.extent(last_load).y*.5))


func depart() -> void:
	if phase!=Phase.PACK: return
	bed.packing=false
	bed.repack(car.global_transform,false)
	phase=Phase.ROAD
	phase_time=0.
	time=0.
	g.camera.snap_on_next_frame()


func again() -> void:
	start(leg,stage_in)


func advance() -> void:
	if phase!=Phase.RESULT: return
	if leg==2:
		g.alpine_ui.show_menu("chapter")
		return
	upstream=paid
	start(leg+1,delivered)


func say(line: String) -> void:
	message=line
	msg_left=2.35


func _dropped(label: String,price: int) -> void:
	say("%s   −$%d" % [label,10 if leg==2 else price])
	if price>loss:
		loss=price
		loss_at=time


func _lose_duck() -> void:
	if not duck or fridge==null: return
	duck=false
	g._audio.quack=.29
	var toy:=fridge.get_node("Duck") as Node3D
	toy.reparent(g._stage,true)
	var tw:=toy.create_tween()
	tw.tween_property(toy,"position",toy.position+Vector3(1.3,-2.,.71),.58)
	tw.tween_callback(toy.queue_free)
	say("Утёнок слетел   −$20")


func rescue() -> void:
	if phase not in [Phase.FLY,Phase.ROAD] or recovery>0.: return
	var s:=float(c.checks[gate-1]) if gate>0 else 0.
	if phase==Phase.FLY: s=-75.
	if leg==2 and gate==0 and station>=48.: s=53.
	var pose:=c.pose(s)
	car.impact.repair(false)
	g._place_car(pose)
	if bed!=null: bed.repack(pose,false)
	if leg>0: time+=5.
	g.recoveries+=1
	danger=0.
	recovery=.53
	station=s
	last_s=s
	say("Возврат к воротам"+("   +5 с" if leg>0 else ""))


func _aim(far: float) -> float:
	var pos:=Vector2(car.position.x,car.position.z)
	var nose:=Vector2(-car.basis.z.x,-car.basis.z.z)
	var delta:=c.point(station+far,bypass)-pos
	return clampf(nose.angle_to(delta)*2.34+car.angular_velocity.y*.14,-1.,1.)


func _drive() -> void:
	var steer:=clampf(Input.get_axis(&"steer_left",&"steer_right")+steering,-1.,1.)
	var gas:=maxf(Input.get_action_strength(&"throttle"),throttle)
	var slow:=maxf(Input.get_action_strength(&"brake"),brake)
	var park:=Input.is_action_pressed(&"handbrake")
	var target:=14.
	if leg==1 and not bypass: target=20.8
	if leg>0 and bypass and station>c.fork-18. and station<c.merge+6.:
		target=6.2
		if leg==2 and station>c.fork+13. and station<c.merge-13.:
			target=8. if absf(station-(c.fork+c.merge)*.5)<11. else 12.8
	if leg==0 and station>118. and station<158.: target=6.2
	if leg==2 and station>=47. and station<110.: target=8.
	if leg==2 and station>530. and station<660.: target=8.3
	if station>=c.length-32.: target=minf(target,maxf(3.8,sqrt(maxf(0.,(c.length-station)*6.1))))
	var aim:=_aim(clampf(car.speed*.49+2.7,4.,10.2))
	if phase==Phase.FLY:
		target=minf(15.,sqrt(maxf(.55,(-station)*8.)))
		steer=clampf(steer*.52+aim*.85,-1.,1.)
		if station> -21. and car.flying and not car.landing: car.toggle_flight()
		if station> -19.:
			gas=minf(gas,clampf((target-car.speed)*.45,0.,1.))
			slow=maxf(slow,clampf((car.speed-target)*.43,0.,1.))
	if automatic:
		steer=aim
		gas=clampf((target-car.speed)*.57,0.,1.)
		slow=clampf((car.speed-target)*.38,0.,1.)
		park=false
	if car.impact.wrecked or recovery>0.:
		car.drive(0.,0.,0.,true,false,false)
	else:
		car.drive(steer,gas,slow,park,not automatic and Input.is_action_pressed(&"boost"),false)


func _arrive() -> void:
	if phase!=Phase.STOP: return
	if bed!=null:
		bed.accept()
		delivered=bed.manifest()
		bed._parked=true
	fee=100+(20 if duck else 0)
	if leg==1:
		bed.seconds=time
		fee=bed.fee()
	elif leg==2: fee=80+10*delivered.size()
	var id:="%s/%d/%d" % [series,leg,attempt]
	if not ledger.has_section_key("receipts",id):
		ledger.set_value("receipts",id,{"amount":fee,"ids":delivered,"seconds":time,"input":stage_in})
		var best:=float(ledger.get_value(c.key,"best",INF))
		if time<best: ledger.set_value(c.key,"best",time)
		paid=upstream+fee
		if ledger.save(path)!=OK: say("Результат остался в этой сессии")
	phase=Phase.RESULT
	phase_time=0.
	if leg==2:
		room=AlpineRoom.new()
		g._stage.add_child(room)
		room.build(delivered,bed,g.camera)
	if leg>0: play_replay()


func play_replay() -> void:
	if phase!=Phase.RESULT or frames.is_empty() or replay>0.: return
	var moment:=loss_at if loss>=0 else time*.78
	if room!=null and room.screen_view!=null: room.screen_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if bed!=null:
		for id in bed.ordered:
			if not id in delivered and not id in ghosts:
				var item:=Node3D.new()
				g._stage.add_child(item)
				bed._model(item,id)
				ghosts[id]=item
	reel_index=clampi(roundi((moment-1.35)*12.),0,maxi(0,frames.size()-36))
	replay=3.
	g.camera.set_process(false)
	if room!=null: room.active=false
	car.freeze=true
	if bed!=null:
		for b in bed.bodies:
			if is_instance_valid(b): b.freeze=true


func _replay_tick(dt: float) -> void:
	replay=maxf(0.,replay-dt)
	var idx:=mini(frames.size()-1,reel_index+int((3.-replay)*12.))
	var sample: Array=frames[idx]
	var marker: Transform3D=frames[mini(frames.size()-1,reel_index+18)][0]
	car.global_transform=sample[0]
	if bed!=null:
		for i in bed.bodies.size():
			var b: Node3D=ghosts[i] if i in ghosts else bed.bodies[i]
			if not is_instance_valid(b): continue
			b.visible=sample[i+1]!=null
			if b.visible: b.global_transform=sample[i+1]
	var eye:=marker*Vector3(7.,2.17,-3.)
	eye.y=maxf(c.height_at(eye.x,eye.z)+1.35,eye.y)
	g.camera.look_at_from_position(eye,car.position+Vector3.UP*.7)
	if replay==0.:
		for prop: Node3D in ghosts.values(): prop.hide()
		if room!=null: room.show_room(g.camera)
		else:
			car.global_transform=frames.back()[0]
			if bed!=null:
				for i in bed.bodies.size():
					if not is_instance_valid(bed.bodies[i]): continue
					bed.bodies[i].visible=i in delivered
					if i in delivered: bed.bodies[i].global_transform=frames.back()[i+1]
			g.camera.set_process(true)
			g.camera.snap_on_next_frame()


func tick(dt: float) -> void:
	msg_left=maxf(0.,msg_left-dt)
	phase_time+=dt
	if phase==Phase.RESULT:
		if replay>0.: _replay_tick(dt)
		elif automatic and leg<2 and phase_time>4.5: advance()
		elif room!=null and room.roadcam!=null and not frames.is_empty():
			# Loop a short stretch of the recorded ascent in the hotel's viewport.
			var idx:=clampi(reel_index+(int(room.t*12.)%36),0,frames.size()-1)
			var sample: Array=frames[idx]
			car.global_transform=sample[0]
			for id in delivered:
				if sample[id+1]!=null: bed.bodies[id].global_transform=sample[id+1]
			room.roadcam.look_at_from_position(car.global_transform*Vector3(-3.,3.94,8.94),car.position+Vector3.UP*.74)
		return
	if phase==Phase.STOP:
		car.drive(0.,0.,1. if car.speed>1.4 else 0.,true,false,false)
		if (car.speed<.42 and phase_time>.65) or phase_time>5.: _arrive()
		return
	if phase==Phase.PACK:
		car.drive(0.,0.,0.,true,false,false)
		load_clock+=dt
		if load_clock>=1.5-1e-6 and last_load<FreightBed.SIZE.size():
			load_clock-=1.5
			last_load+=1
			bed.load_ids(range(last_load),car.global_transform)
			if automatic and last_load>=8:
				crew.parcel.hide()
				depart()
				return
		_load_pose()
		return
	if phase==Phase.LIFT:
		car.drive(0.,0.,0.,true,false,false)
		var to:=car.to_global(Vector3(0,1.23,1.32))
		crew.lift(-1,phase_time/1.93,crew.to_local(to))
		if phase_time>=1.93:
			crew.parcel.hide()
			fridge=AlpineCrew.fridge(car)
			fridge.position=Vector3(0,1.23,1.32)
			car.set_payload(72.)
			phase=Phase.ROAD
			phase_time=0.
			say("До сыроварни 240 м   ·   Сохраните утёнка")
		return
	recovery=maxf(0.,recovery-dt)
	var q:=c.locate(Vector2(car.position.x,car.position.z))
	last_s=station
	station=q.y
	lateral=q.x
	var away:=c.should_recover(car.position) or (phase==Phase.FLY and station>8.)
	var tipped:=car.basis.y.y<.24 and car.speed<1.
	if car.impact.wrecked or away or tipped: danger+=dt
	else: danger=0.
	if danger>(.55 if away else 1.35): rescue()
	if not car.impact.pending.is_empty():
		var event:=car.impact.pending
		car.impact.pending={}
		g._audio.impact(maxf(event.vn,event.vt*.28))
		g.camera.kick=.005*event.grade*car.impact.shake
		g.camera.kick_life=.052*event.grade
		if event.grade>=2 and car.flying: car.landing=true
		if event.grade>=3: _lose_duck()
	if phase==Phase.FLY:
		if recovery>0. and recovery<.29 and not car.flying: car.toggle_flight()
		if absf(station)<3.3 and absf(lateral)<3.6 and car.grounded_wheels>=2 and not car.flying and car.speed<5.7:
			phase=Phase.LIFT
			phase_time=0.
			return
	else:
		if recovery<=0.: time+=dt
		frame_time-=dt
		if frame_time<=0. and frames.size()<7200:
			frame_time+=1./12.
			var sample: Array=[car.global_transform]
			if bed!=null:
				for i in bed.bodies.size():
					sample.append(bed.bodies[i].global_transform if i in bed.ordered and is_instance_valid(bed.bodies[i]) else null)
			frames.append(sample)
		if leg==0 and last_s<150. and station>=150. and car.speed*3.6>30.: _lose_duck()
		var at: float=c.checks[gate]
		if station>=at and station<at+8. and absf(lateral)<6.5 and recovery<=0. and not car.impact.wrecked:
			gate+=1
			g._audio.checkpoint(gate==c.gates.size())
			if gate==c.gates.size():
				phase=Phase.STOP
				phase_time=0.
				return
	_drive()


func objective() -> String:
	if phase==Phase.FLY: return "Газ до площади   ·   Посадка с автопомощью"
	if phase==Phase.LIFT: return "Закрепляем холодильник"
	if phase==Phase.PACK:
		if last_load==FreightBed.SIZE.size(): return "Кузов полон   ·   Пора ехать"
		return "Дальше   %s  +$%d" % [FreightBed.LABELS[last_load],FreightBed.PRICE[last_load]]
	if phase==Phase.STOP: return "Разгрузка"
	if phase==Phase.RESULT: return "Доставлено"
	if msg_left>0.: return message
	if leg==0 and station>=125. and station<150. and car.speed*3.6>30.: return "Отпусти газ"
	if leg>0 and station>c.fork-37. and station<c.fork+9.:
		return "↑  Арка    ↗  Объезд +65 м" if leg==1 else "↑  Песок    ↗  Гравий +90 м"
	var at: float=c.checks[gate]
	if station>at+8.: return "↶   Вернитесь к КП %d  ·  R" % (gate+1)
	var target: String=TITLES[leg][gate+(2 if leg==0 else 1)]
	return "%s   ·   %d м" % [target,ceili(maxf(0.,at-station))]
