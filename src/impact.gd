class_name RallyImpact
extends RefCounted
## Local coordinates: +X is right, -Z is the nose. Rates use seconds, not ticks.
const LABELS := ["Нос слева","Нос по центру","Нос справа","Левый борт","Правый борт",
	"Корма слева","Задний борт","Корма справа","Крыша","Переднее левое","Переднее правое","Заднее левое","Заднее правое"]
const ADD := [0,8,25,50,80,100]
const LIMIT := [0,24,79,99,100,100]
const LEVELS := ["Касание","Потёртость","Вмятина","Залом","Сильное смятие","Машина разбита"]
var strength := 1.0
var ground := .70
var steel := .85
var timber := .45
var pickup := .90
var shake := 1.0
var rebound_time := .15
var scratch := 5.
var dent := 12.
var fold := 25.
var crush := 45.
var total := 70.
var impact_depth := 1.
var damage := PackedInt32Array()
var spots := PackedVector4Array()
var normals := PackedVector4Array()
var lost := {}
var episodes := {}
var history: Array[Dictionary] = []
var pending: Dictionary = {}
var revision := 0
var clock := 0.
var protection := 0.
var power := 1.
var steering := 1.
var rear := 1.
var limit := 1.
var wrecked := false
var tailgate := false
var rub := 0.
var last_zone := -1
var last_score := 0.
var last_grade := 0
var _before_v := Vector3.ZERO
var _before_w := Vector3.ZERO
var _have_velocity := false
var _air := [0.,0.,0.,0.]
var _landing := [0.,0.,0.,0.]
var _fall := [0.,0.,0.,0.]
var _serial := 0
var _truck := false


func _init() -> void:
	damage.resize(13)
	spots.resize(13)
	normals.resize(13)


func reset_contacts(grace := 0.) -> void:
	episodes.clear()
	pending.clear()
	_air.fill(0.)
	_landing.fill(0.)
	_fall.fill(0.)
	_have_velocity = false
	rub = 0.
	protection = grace


func repair(full: bool) -> void:
	reset_contacts(.5)
	for i in 13:
		damage[i] = 0 if full else mini(49,damage[i])
		if damage[i]==0:
			spots[i] = Vector4.ZERO
			normals[i] = Vector4.ZERO
	lost.clear()
	if full:
		history.clear()
		last_zone = -1
		last_score = 0.
		last_grade = 0
	_recalculate()
	revision += 1


func grade(s: float) -> int:
	if s>=total: return 5
	if s>=crush: return 4
	if s>=fold: return 3
	if s>=dent: return 2
	return 1 if s>=scratch else 0


func _recalculate() -> void:
	var nose := maxi(damage[0],maxi(damage[1],damage[2]))
	var front := maxi(damage[9],damage[10])
	var back := maxi(damage[11],damage[12])
	power = .70 if nose>=80 else (.90 if nose>=50 else 1.)
	steering = .75 if front>=80 else (.90 if front>=50 else 1.)
	rear = .85 if back>=80 else (.95 if back>=50 else 1.)
	limit = .8 if nose>=80 else (.95 if nose>=50 else 1.)
	if front>=80: limit = minf(limit,.70)
	if back>=80: limit = minf(limit,.75)
	tailgate = _truck and damage[6]>=80
	wrecked = damage.has(100)
	if wrecked: power = 0.


func region(car: RallyVehicle,p: Vector3,normal: Vector3) -> int:
	var t := car.tune
	var half := t.body_size*.5
	for i in 4:
		var delta := p-car.mounts[i]
		if absf(delta.x)<.34 and absf(delta.z)<t.wheel_radius*1.16 and p.y<.08 and absf(normal.x)>.38:
			return 9+i
	if p.y>half.y+.075 and (normal.y<-.28 or absf(p.z-t.roof_center.z)<t.roof_size.z*.56):
		return 8
	if absf(p.z-.04)>half.z*.77 and (absf(normal.z)>.36 or absf(p.z-.04)>half.z*.96):
		var column := 1 if absf(p.x)<half.x/3. else (0 if p.x<0 else 2)
		return column + (0 if p.z<0 else 5)
	return 3 if p.x<0 else 4


func advance(dt: float) -> void:
	clock += dt
	protection = maxf(0.,protection-dt)
	rub = maxf(0.,rub-dt*4.)
	if not episodes.is_empty():
		for key: int in episodes.keys():
			if clock-float(episodes[key].at)>=rebound_time:
				episodes.erase(key)


func hit(id: int,zone: int,p: Vector3,n: Vector3,vn: float,vt: float,k: float,radius: float,dt: float,speed: float) -> void:
	if protection>0. or k<=0.:
		return
	if not episodes.has(id):
		_serial += 1
		episodes[id] = {"at":clock,"zones":{},"serial":_serial,"slide":0.,"tick":-1.,"rubbed":false}
	var ep: Dictionary = episodes[id]
	ep.at = clock
	var s := 3.6*maxf(0.,vn)*k*strength*(pickup if _truck else 1.)
	var level := grade(s)
	if vt>=3. and ep.tick!=clock:
		ep.tick = clock
		ep.slide += vt*dt
		rub = maxf(rub,minf(1.,vt/16.))
		if ep.slide>=.4 and not ep.rubbed:
			level = maxi(1,level)
			ep.rubbed = true
	if level==0: return
	if not ep.zones.has(zone):
		ep.zones[zone] = {"start":damage[zone],"paid":0,"level":0,"peak":0.}
	var part: Dictionary = ep.zones[zone]
	if part.level>=level:
		if s>float(part.peak):
			part.peak = s
			if not pending.is_empty() and pending.zone==zone and pending.serial==ep.serial:
				pending.score = s
				pending.vn = vn
				last_score = s
		return
	var old := damage[zone]
	var desired := maxi(part.start,mini(LIMIT[level],part.start+ADD[level]))
	var after := maxi(old,mini(LIMIT[level],old+maxi(0,desired-part.start-part.paid)))
	part.paid += after-old
	part.level = level
	part.peak = s
	damage[zone] = after
	var detach := false
	if after>old:
		spots[zone] = Vector4(p.x,p.y,p.z,radius)
		normals[zone] = Vector4(n.x,n.y,n.z,minf(1.,vt/14.))
		if after>=80 and zone<8 and not lost.has(zone) and not (_truck and zone==6):
			lost[zone] = true
			detach = true
		_recalculate()
		revision += 1
	var row := {"serial":ep.serial,"step":Engine.get_physics_frames(),"id":id,"zone":zone,"p":p,"n":n,"vn":vn,"vt":vt,
		"score":s,"grade":level,"before":old,"after":after,"detached":detach,"speed":speed}
	if history.size()>=48: history.pop_front()
	history.append(row)
	if pending.is_empty() or s>pending.score or (after==100 and pending.after<100):
		pending = row
		last_score = s
		last_grade = level
		last_zone = zone


func contacts(car: RallyVehicle,state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	advance(dt)
	_truck = car.tune.electric and not car.tune.flight_capable
	var transform := state.transform
	var inv := transform.affine_inverse()
	var centre := transform * car.center_of_mass
	var v := _before_v if _have_velocity else state.linear_velocity
	var spin := _before_w if _have_velocity else state.angular_velocity
	_before_v = state.linear_velocity
	_before_w = state.angular_velocity
	_have_velocity = true
	if protection>0.: return
	var spans := {}
	var broken := false
	for j in state.get_contact_count():
		var body := state.get_contact_collider_object(j) as CollisionObject3D
		if not is_instance_valid(body) or (body.collision_layer & 7)==0: continue
		var terrain := (body.collision_layer&1)!=0
		var mat := str(body.get_meta("impact_surface","ground" if terrain else "stone"))
		var k := ground if terrain else (steel if mat=="rail" else (timber if mat=="wood" else (.22 if mat=="prop" else 1.)))
		if mat=="soft": continue
		var world := state.get_contact_local_position(j)
		var normal := state.get_contact_local_normal(j).normalized()
		var other := state.get_contact_collider_velocity_at_position(j)
		if body is RallyVehicle:
			var r := body as RallyVehicle
			other = r.impact._before_v + r.impact._before_w.cross(world-r.global_transform*r.center_of_mass)
		var rel := v+spin.cross(world-centre)-other
		var vn := maxf(0.,-rel.dot(normal))
		var vt := rel.slide(normal).length()
		var p := inv*world
		var n := inv.basis*normal
		if terrain and n.y>.68 and p.y<0. and vn<6.: continue
		var shape := state.get_contact_local_shape(j)
		if terrain and shape in [2,3,4,5] and n.y>.6: continue
		var zone := 9+shape-2 if shape in [2,3,4,5] else region(car,p,n)
		var id := int(body.get_meta("impact_id",body.get_instance_id()))
		var width := .22 if mat=="tree" else (.70 if mat=="wall" else .38)
		hit(id,zone,p,n,vn,vt,k,width,dt,v.length())
		# A box against a flat plane normally reports only its outer corners.
		if absf(n.z)>.8 and (zone<3 or zone in [5,6,7]) and mat!="tree":
			if spans.has(id) and float(spans[id])*p.x<0. and absf(float(spans[id])-p.x)>car.tune.body_size.x*.55:
				hit(id,1 if p.z<0 else 6,Vector3(0,p.y,p.z),n,vn,vt,k,.70,dt,v.length())
			else:
				spans[id] = p.x
		if mat=="wood" and vn>=4. and not body.has_meta("snapped"):
			broken = true
			body.set_meta("snapped",true)
			body.set_deferred("collision_layer",0)
			body.call_deferred("queue_free")
		if car.flying and grade(vn*3.6*k*strength)>=2:
			car.landing = true
	if broken:
		# Replace only the blocked component of the breakaway fence response.
		state.linear_velocity = v*.78
		state.angular_velocity = spin*.8
		_before_v = state.linear_velocity
		_before_w = state.angular_velocity


func wheel(car: RallyVehicle,index: int,w: RallyVehicle.WheelContact,vertical: float,dt: float) -> void:
	if not w.grounded:
		_air[index] += dt
		return
	if _air[index]>=.12:
		_landing[index] = .16
		_fall[index] = -vertical
	_air[index] = 0.
	if _landing[index]<=0.: return
	_landing[index] -= dt
	var travel := (car.tune.suspension_rest-w.length)/maxf(.01,car.tune.suspension_travel)
	if travel>=.95 and _fall[index]>=6.:
		_landing[index] = 0.
		hit(-1-index,9+index,car.mounts[index]-Vector3.UP*w.length,Vector3.UP,_fall[index],0.,ground,.38,dt,car.speed)
