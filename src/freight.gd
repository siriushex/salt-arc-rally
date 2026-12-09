class_name FreightBed
extends Node3D
## Each item is a separate rigid body. The truck receives its weight through
## contacts with the bed. Never add these masses to the chassis a second time.
signal dropped(label: String,price: int)
const LABELS := ["Комод","Ковёр","Коробка","Посуда","Диван","Стул","Телевизор","Торшер","Книги","Бельё","Чайник","Сервиз"]
const MASS := [50.,12.,8.,14.,44.,6.,18.,4.,9.,5.,6.,8.]
const PRICE := [25,15,20,40,30,10,30,10,15,15,15,15]
const PAINT := ["#a76943","#b55335","#be975f","#d2af78","#287c83","#e5c28e","#172131","#efd599","#c58143","#d8ab73","#9e5340","#b99964"]
const SIZE := [Vector3(.75,.51,.72),Vector3(.73,.28,.29),Vector3(.71,.44,.55),Vector3(.72,.51,.72),
	Vector3(1.43,.43,.61),Vector3(.57,.59,.47),Vector3(.83,.49,.14),Vector3(.233,.93,.233),
	Vector3(.52,.31,.39),Vector3(.51,.28,.39),Vector3(.51,.29,.39),Vector3(.51,.28,.39)]
const SEAT := [Vector3(-.40,0,1.46),Vector3(-.4,0,2.67),Vector3(-.4,0,2.205),Vector3(.40,0,1.46),
	Vector3(0,.526,1.46),Vector3(.42,0,2.15),Vector3(0,.98,1.50),Vector3(.45,0,2.66),
	Vector3(-.40,.46,2.2),Vector3(.42,.61,2.15),Vector3(-.40,.78,2.2),Vector3(.42,.91,2.15)]
var alpine := false
var packing := false
var ordered := []
var strapped := false
var torn := {}
var arch_hits := []

func manifest() -> Array:
	var result := []
	for i in bodies.size():
		if not lost.has(i): result.append(i)
	return result


func load_ids(ids: Array,at: Transform3D) -> void:
	ordered=ids.duplicate()
	value=0
	kilograms=0.
	lost.clear()
	for i in bodies.size():
		var b := bodies[i]
		b.visible=i in ids
		b.freeze=true
		b.collision_layer=8 if b.visible else 0
		b.collision_mask=15 if b.visible else 0
		if b.visible:
			value+=PRICE[i]
			kilograms+=MASS[i]
		else: lost[i]=true
	repack(at,false)


func extent(i: int) -> Vector3:
	return Vector3(.235,1.58,.235) if alpine and i==7 else SIZE[i]


func _secure(i: int,dt: float) -> void:
	# Soft transport webbing resists normal cornering but gives way in a crash.
	var b := bodies[i]
	var offset := _places[i]+Vector3.UP*(_floor+extent(i).y*.5)
	if i in torn: return
	for hit in b.get_colliding_bodies():
		if hit.has_meta("lintel"):
			arch_hits.append(i)
			torn[i]=true
			return
	var error := vehicle.global_transform*offset-b.global_position
	if error.length()>.39 or b.global_basis.y.dot(vehicle.global_basis.y)<.62:
		torn[i]=true
		return
	var rel := vehicle.linear_velocity+vehicle.angular_velocity.cross(vehicle.global_basis*offset)-b.linear_velocity
	var pull := (error*332.+rel*21.).limit_length(16. if strapped else 12.)
	# The strap only pulls towards the bed. Gravity seats the TV on the sofa.
	pull-=vehicle.global_basis.y*maxf(0.,pull.dot(vehicle.global_basis.y))
	b.apply_central_impulse(pull*b.mass*dt)
	vehicle.apply_impulse(-pull*b.mass*dt,b.global_position-vehicle.global_position)
	var tilt := b.global_basis.y.cross(vehicle.global_basis.y)
	var spin := tilt*286.-(b.angular_velocity-vehicle.angular_velocity)*29.
	var inv := b.get_inverse_inertia_tensor()
	if absf(inv.determinant())>1e-8: b.apply_torque_impulse(inv.inverse()*spin.limit_length(96.)*dt)

var vehicle: RallyVehicle
var bodies: Array[RigidBody3D] = []
var rails: Array[CollisionShape3D] = []
var lost := {}
var value := 180
var kilograms := 156.
var seconds := 0.
var _floor := 0.
var _gate: CollisionShape3D
var _board: MeshInstance3D
var _open := 0.
var _wait := .22
var _base: Transform3D
var _places: Array[Vector3] = []
var _parked := false


func mount(car: RallyVehicle,at: Transform3D) -> void:
	vehicle = car
	_floor = 1.42-car.tune.ride_height()
	_wall(Vector3(0,_floor-.05,1.95),Vector3(1.84,.1,1.98))
	_wall(Vector3(0,_floor+.205,.975),Vector3(1.84,.42,.06))
	for x in [-.878,.878]:
		_wall(Vector3(x,_floor+.118,1.95),Vector3(.06,.245,1.98))
	_gate = _wall(Vector3(0,_floor+.155,2.93),Vector3(1.79,.32,.06))
	_board = RallyArt.box(vehicle,_gate.position,Vector3(1.79,.32,.06),RallyArt.material(Color("#727d86"),.31,.79))
	for i in (SIZE.size() if alpine else 8):
		var b := RigidBody3D.new()
		b.name = "Freight"+str(i)
		b.mass = MASS[i]
		b.freeze = true
		b.contact_monitor = true
		b.max_contacts_reported = 12
		b.continuous_cd = not alpine
		if alpine: b.can_sleep=false
		b.collision_layer = 8
		b.collision_mask = 15
		var material := PhysicsMaterial.new()
		material.friction = .75 if i in [1,4] else (.35 if i in [6,7] else .55)
		material.bounce = .08
		b.physics_material_override = material
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = extent(i)
		shape.shape = box
		b.add_child(shape)
		_model(b,i)
		add_child(b)
		bodies.append(b)
		_places.append(SEAT[i])
	repack(at,false)


func _wall(p: Vector3,extent: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = extent
	c.shape = box
	c.position = p
	vehicle.add_child(c)
	rails.append(c)
	return c


func _model(b: Node3D,i: int) -> void:
	var paint := RallyArt.material(Color(PAINT[i]),.66)
	var tape := RallyArt.material(Color("#f3d598"))
	var dark := RallyArt.material(Color("#27232a"))
	var s: Vector3 = extent(i)
	if alpine:
		var colors := {1:"#9e4032",4:"#d99b29",6:"#24578c",7:"#f08932"}
		if i in colors: paint.albedo_color=Color(colors[i])
	match i:
		1:
			RallyArt.cylinder(b,Vector3.ZERO,.14,.73,paint,24).rotation.z = PI*.5
			for x in [-.22,.22]: RallyArt.cylinder(b,Vector3(x,0,0),.146,.035,tape).rotation.z = PI*.5
		4:
			RallyArt.box(b,Vector3(0,-.09,0),Vector3(1.43,.25,.61),paint)
			RallyArt.box(b,Vector3(0,.076,-.231),Vector3(1.43,.27,.148),paint)
			for x in [-.653,.653]: RallyArt.box(b,Vector3(x,.103,.063),Vector3(.12,.204,.48),paint)
		5:
			RallyArt.box(b,Vector3.ZERO,Vector3(.56,.083,.47),paint)
			RallyArt.box(b,Vector3(0,.17,-.20),Vector3(.56,.24,.06),paint)
			for x in [-.23,.23]:
				for z in [-.19,.19]: RallyArt.box(b,Vector3(x,-.155,z),Vector3(.05,.28,.05),paint)
		6:
			RallyArt.box(b,Vector3.ZERO,s,paint)
			RallyArt.box(b,Vector3(0,0,.073),Vector3(.76,.424,.016),RallyArt.luminous(Color("#256ad4"),.48))
		7:
			RallyArt.cylinder(b,Vector3.UP*(s.y*.5-.11),.116,.218,paint)
			RallyArt.cylinder(b,Vector3.ZERO,.019,s.y-.01,dark)
			RallyArt.cylinder(b,Vector3.DOWN*(s.y*.5-.03),.116,.05,dark)
		_:
			RallyArt.box(b,Vector3.ZERO,s,paint)
			if i==0:
				for h in [-.15,0.,.15]:
					RallyArt.box(b,Vector3(0,h,s.z*.5),Vector3(.17,.022,.03),dark)
			else:
				RallyArt.box(b,Vector3.ZERO,Vector3(.081,s.y+.006,s.z+.009),tape)


func launch(v: Vector3) -> void:
	for i in bodies.size():
		if not lost.has(i): bodies[i].linear_velocity = v


func repack(at: Transform3D,penalty := true) -> void:
	_base = at
	torn.clear()
	_wait = .24
	_open = 0.
	_parked = false
	if penalty: seconds += 5.
	for i in bodies.size():
		if lost.has(i): continue
		var b := bodies[i]
		var seat: Vector3 = SEAT[i]
		if i in [4,6] and (lost.has(0) or lost.has(3)):
			if i==4:
				seat.y = 0. if lost.has(0) and lost.has(3) else .526
			else:
				seat.y = .48 if not lost.has(4) and lost.has(0) and lost.has(3) else (.545 if lost.has(4) else .98)
		elif i==6 and lost.has(4):
			seat.y = .54
		if alpine:
			if i in [0,3] and lost.has(3-i): seat.x=0.
			if i==6:
				var floor_y:=0. if lost.has(0) and lost.has(3) else .52
				seat.y=floor_y+(.441 if not lost.has(4) else 0.)
			if i in [8,10]: seat.y=(.46 if not lost.has(2) else 0.)+(.32 if i==10 and not lost.has(8) else 0.)
			if i in [9,11]: seat.y=(.61 if not lost.has(5) else 0.)+(.30 if i==11 and not lost.has(9) else 0.)
		_places[i] = seat
		b.freeze = true
		b.global_transform = at*Transform3D(Basis.IDENTITY,seat+Vector3.UP*(_floor+extent(i).y*.5+.008))
		b.reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if not is_instance_valid(vehicle) or (alpine and _parked): return
	_open = move_toward(_open,1.49 if vehicle.impact.tailgate else 0.,dt*4.97)
	_gate.rotation.x = _open
	_gate.position = Vector3(0,_floor,2.93)+_gate.basis.y*.155
	_board.transform = _gate.transform
	if _wait>0.:
		if not packing: _wait -= dt
		for i in bodies.size():
			if lost.has(i): continue
			var b := bodies[i]
			b.global_transform = vehicle.global_transform*Transform3D(Basis.IDENTITY,_places[i]+Vector3.UP*(_floor+extent(i).y*.5+.009))
			if _wait<=0.:
				b.freeze = false
				b.linear_velocity = vehicle.linear_velocity
				b.angular_velocity = Vector3.ZERO
		return
	if not _parked: seconds += dt
	for i in bodies.size():
		if lost.has(i): continue
		var b := bodies[i]
		if alpine: _secure(i,dt)
		var local := vehicle.to_local(b.global_position)
		var near := local.clamp(Vector3(-.91,_floor,1.),Vector3(.91,_floor+1.8,2.95))
		if local.distance_to(near)>=5. or vehicle.course.should_recover(b.global_position):
			lose(i)
			continue
		for body in b.get_colliding_bodies():
			if body is CollisionObject3D and (body.collision_layer&1)!=0:
				lose(i)
				break


func lose(i: int) -> void:
	if lost.has(i): return
	lost[i] = true
	value -= PRICE[i]
	kilograms -= MASS[i]
	dropped.emit(LABELS[i],PRICE[i])
	var b := bodies[i]
	var label := Label3D.new()
	label.text = "−$%d" % (10 if strapped else PRICE[i])
	label.font_size = 64
	label.pixel_size = .008
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("#ff8456")
	label.no_depth_test = true
	add_child(label)
	label.global_position = b.global_position+Vector3.UP*.56
	var fade := create_tween()
	fade.tween_property(label,"position:y",label.position.y+1.2,.95)
	fade.tween_callback(label.queue_free)
	b.set_deferred("collision_layer",0)
	b.set_deferred("collision_mask",5)
	b.create_tween().tween_callback(b.queue_free).set_delay(3.)


func accept() -> void:
	# Follow support through the stack. A falling item cannot be delivered.
	var supported := {vehicle:true}
	for step in bodies.size():
		var changed := false
		for i in bodies.size():
			if lost.has(i) or supported.has(bodies[i]): continue
			var b := bodies[i]
			for other in b.get_colliding_bodies():
				if supported.has(other) and (other==vehicle or vehicle.to_local(other.global_position).y<vehicle.to_local(b.global_position).y):
					supported[b] = true
					changed = true
					break
		if not changed: break
	for i in bodies.size():
		if not lost.has(i) and not supported.has(bodies[i]): lose(i)


func fee() -> int:
	return value+floori(value*.2) if seconds<=30.0000001 else value


func clear() -> void:
	for c in rails:
		if is_instance_valid(c): c.queue_free()
	if is_instance_valid(_board): _board.queue_free()
	queue_free()
