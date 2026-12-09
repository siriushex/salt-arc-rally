class_name MovingJobs
extends Node3D
## One pickup and one delivery per job. Only the ledger of completed jobs persists.
signal notice(text: String)
signal completed(fee: int)

const NAMES := ["Диван", "Комод", "Коробки с книгами", "Кресло", "Пианино", "Стол", "Книжный шкаф", "Кресло"]
const COMPACT := ["Чемоданы", "Посуда", "Книги", "Светильники", "Инструменты", "Картины", "Игрушки", "Фотоальбомы"]
const WEIGHTS := [120,88,184,52,288,72,115,60]
const RADIUS := 6.4
var vehicle: RallyVehicle
var freight: FreightBed
var receiving := 0.
var order_offset := 0
var jobs := 0
var earnings := 0
var loaded := false
var condition := 100.0
var cargo_mass := 0.0
var cargo: Node3D
var target: Vector2
var marker := Node3D.new()
var _ring: MeshInstance3D
var _beam: MeshInstance3D
var _time := 0.0
var _last_speed := 0.0
var _cooldown := 0.0
var _prev_vertical := 0.0
var _bounce := 0.0
var _swing := Vector3.ZERO
var _swing_v := Vector3.ZERO
var _velocity := Vector3.ZERO
var _home := Vector3.ZERO
var _yaw := 0.0
var _strap := RallyArt.material(Color("#e77935"),.54)
var _timber := RallyArt.material(Color("#9b5836"),.64)
var _tape := RallyArt.material(Color("#e7c498"),.81)


func _ready() -> void:
	add_child(marker)
	var torus := TorusMesh.new()
	torus.inner_radius = 3.72
	torus.outer_radius = 3.94
	torus.rings = 56
	torus.ring_segments = 6
	_ring = RallyArt.mesh(marker,Vector3(0,.18,0),torus,null)
	_beam = RallyArt.box(marker,Vector3(0,2.1,0),Vector3(.07,3.7,.07),null)
	refresh()


func _process(dt: float) -> void:
	_time += dt
	_beam.position.y = 2.48+sin(_time*2.6)*.23
	_beam.visible = distance() > RADIUS
	if loaded and is_instance_valid(cargo):
		_bounce = lerpf(_bounce,clampf(-vehicle.linear_velocity.y*.05,-.065,.065),1.-exp(-dt*6.))
		_yaw = lerpf(_yaw,clampf(vehicle.angular_velocity.y*.035,-.08,.08),1.-exp(-dt*5.))
		cargo.rotation = Vector3(_bounce-_swing.z*.72,0,_yaw-_swing.x*.82)
		cargo.position = _home+_swing


func _physics_process(dt: float) -> void:
	if freight!=null:
		cargo_mass = freight.kilograms
		if receiving>0.:
			if not can_handle() or vehicle.impact.wrecked:
				receiving = 0.
				freight._parked = false
			else:
				receiving -= dt
				if receiving<=0.:
					freight.accept()
					var paid := freight.fee()
					freight.clear()
					freight = null
					_complete(paid)
					refresh()
		return
	_cooldown = maxf(0.,_cooldown-dt)
	if loaded:
		var d := vehicle.global_basis.inverse()*(vehicle.linear_velocity-_velocity)
		_swing_v -= d*.27
		_swing_v -= (_swing*73.+_swing_v*8.2)*dt
		_swing = (_swing+_swing_v*dt).clamp(Vector3(-.22,-.05,-.27),Vector3(.22,.19,.27))
	_velocity = vehicle.linear_velocity
	if loaded and _cooldown<=0.:
		var hit := maxf(_last_speed-vehicle.speed, -_prev_vertical if vehicle.grounded_wheels>0 else 0.0)
		if hit>3.4:
			damage(clampf((hit-2.6)*3.9,3.,42.))
	_last_speed = vehicle.speed
	_prev_vertical = vehicle.linear_velocity.y


func settle() -> void:
	_swing = Vector3.ZERO
	_swing_v = Vector3.ZERO
	_velocity = Vector3.ZERO
	_cooldown = .6


func on_crash(event: Dictionary) -> void:
	if freight==null and event.grade>=2:
		damage(clampf((event.vn-3.)*3.15,2.,56.))


func damage(amount: float) -> void:
	if loaded and _cooldown <= 0.0:
		condition = maxf(0.,condition-amount)
		_cooldown = .72
		notice.emit("Груз повреждён   ·   осталось %d%%" % roundi(condition))


func index() -> int:
	return (order_offset + jobs) % Miami.STOPS.size()


func bulky() -> bool:
	return vehicle.tune.model_name=="Tesla Cybertruck"


func item() -> String:
	if freight!=null: return "Вещей %d / 8" % (8-freight.lost.size())
	return NAMES[index()] if bulky() else COMPACT[index()]


func address() -> String:
	return Miami.STREETS[(index()+int(loaded))%Miami.STREETS.size()]


func distance() -> float:
	return Vector2(vehicle.position.x,vehicle.position.z).distance_to(target)


func fee() -> int:
	if freight!=null: return freight.fee()
	var length := Miami.STOPS[index()].distance_to(Miami.STOPS[(index()+1)%Miami.STOPS.size()])
	return roundi((65.0 + length*.62 + cargo_mass*.57) * (0.25+condition*.0075))


func can_handle() -> bool:
	return distance() <= RADIUS and vehicle.grounded_wheels>=3 and not vehicle.flying and vehicle.speed<0.86


func load_freight() -> void:
	if loaded or not bulky() or not can_handle() or vehicle.impact.wrecked: return
	loaded = true
	freight = FreightBed.new()
	add_child(freight)
	freight.dropped.connect(func(label: String,price: int) -> void: notice.emit("Потеряно   ·   %s   −$%d" % [label,price]))
	freight.mount(vehicle,vehicle.global_transform)
	refresh()
	notice.emit("8 вещей  ·  $180    +20% за первые 30 с")


func interact() -> void:
	if vehicle.impact.wrecked: return
	if not can_handle():
		notice.emit("Подъедьте к метке" if distance()>RADIUS else "Остановитесь на колёсах")
		return
	if not loaded:
		loaded = true
		vehicle.set_payload(cargo_mass)
		_cooldown = .65
		notice.emit("Погружено   ·   %s   ·   %d кг" % [item(),int(cargo_mass)])
	else:
		if freight!=null:
			if receiving<=0.:
				freight._parked = true
				receiving = 1.
				notice.emit("Приёмка груза   ·   не двигайтесь")
			return
		_complete(fee())
	refresh()


func _complete(payout: int) -> void:
	earnings += payout
	jobs += 1
	loaded = false
	receiving = 0.
	vehicle.set_payload(0.0)
	condition = 100.
	notice.emit("Переезд завершён   +$%d" % payout)
	completed.emit(payout)


func refresh() -> void:
	target = Miami.STOPS[(index()+int(loaded))%Miami.STOPS.size()]
	cargo_mass = float(WEIGHTS[index()]) if bulky() else 18.0+6.0*(index()%4)
	var ground := vehicle.course.height_at(target.x,target.y)
	marker.position = Vector3(target.x,ground+.04,target.y)
	var color := Color("#ffb43d") if loaded else Color("#0befb1")
	var lit := RallyArt.luminous(color,1.42)
	_ring.material_override = lit
	_beam.material_override = lit
	if is_instance_valid(cargo):
		cargo.queue_free()
	if freight!=null:
		cargo = null
		cargo_mass = freight.kilograms
		return
	cargo = Node3D.new()
	_furniture(cargo)
	if loaded:
		vehicle.add_child(cargo)
		if bulky():
			cargo.position = Vector3(0,1.42-vehicle.tune.ride_height(),2.01)
			for z in [-.53,.53]:
				RallyArt.box(cargo,Vector3(0,1.072,z),Vector3(1.31,.031,.062),_strap)
				for x in [-.65,.65]:
					RallyArt.box(cargo,Vector3(x,.516,z),Vector3(.024,1.105,.062),_strap)
		else:
			cargo.position = Vector3(0,.43,1.49)
			cargo.scale = Vector3.ONE*.57
		_home = cargo.position
		settle()
	else:
		add_child(cargo)
		var roadside := Miami.nearest_road(target)
		var curb := target + (target-roadside).normalized()*4.6
		cargo.position = Vector3(curb.x,vehicle.course.height_at(curb.x,curb.y)+.06,curb.y)


func _furniture(parent: Node3D) -> void:
	var cloth := RallyArt.material(Color("#1c7581"),.89)
	var ivory := RallyArt.material(Color("#eaddbe"),.79)
	if not bulky() or index()==2:
		for i in 4:
			var a := Vector3(-.294 if i%2==0 else .294,.266,.43 if i>=2 else -.43)
			RallyArt.box(parent,a,Vector3(.56,.52,.803),_timber)
			RallyArt.box(parent,a+Vector3(0,.267,0),Vector3(.095,.014,.80),_tape)
			RallyArt.box(parent,a+Vector3(0,0,.409),Vector3(.25,.15,.012),ivory)
		RallyArt.box(parent,Vector3(0,.786,0),Vector3(.91,.5,1.18),_tape)
	elif index() in [0,3,7]:
		var length := 1.86 if index()==0 else 1.30
		RallyArt.box(parent,Vector3(0,.26,0),Vector3(1.09,.39,length),cloth)
		RallyArt.box(parent,Vector3(-.49,.67,0),Vector3(.20,.77,length),cloth)
		for side in [-1,1]:
			RallyArt.box(parent,Vector3(.01,.6,side*(length*.5-.092)),Vector3(1.12,.42,.178),cloth)
			RallyArt.box(parent,Vector3(.064,.52,side*(length-.4)*.25),Vector3(.84,.17,(length-.44)*.5),ivory)
	elif index()==5:
		RallyArt.box(parent,Vector3(0,1,0),Vector3(1.24,.131,1.72),_timber)
		for x in [-.48,.48]:
			for z in [-.68,.68]:
				RallyArt.box(parent,Vector3(x,.49,z),Vector3(.12,.98,.12),_timber)
	else:
		var finish := RallyArt.material(Color("#332823")) if index()==4 else _timber
		RallyArt.box(parent,Vector3(0,.521,0),Vector3(1.121,1.04,1.61),finish)
		if index()==4:
			for k in 24:
				RallyArt.box(parent,Vector3(.59,.69,(k-11.5)*.061),Vector3(.18,.04,.054),ivory)
		else:
			for k in 4:
				RallyArt.box(parent,Vector3(.584,.14+k*.25,0),Vector3(.081,.23,1.55),_tape)
				RallyArt.box(parent,Vector3(.635,.14+k*.25,0),Vector3(.043,.04,.24),finish)
