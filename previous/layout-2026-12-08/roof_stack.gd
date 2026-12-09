class_name RoofStack
extends Node3D
## Tower of household items on the roof of the car.
## Attached item: own rigid body without gravity, held at its slot by a damped
## spring with a force cap (AE-0122 bounded damped spring). Its weight goes to
## the car at the slot point. The cap and the tear distance fall with height,
## so the top goes first (AE-0071). When an item tears, the items above lose
## support one by one, 0.12 s apart (AE-0592 ordered collapse).
## Comic balance: the items rock on their base (underdamped spring driven by the
## car's acceleration, art only) and lean far before they tear, so most wobbles
## are near misses. A fallen item stays on the road and can be put back (restore).
signal torn(index: int)
signal lost(index: int,price: int)
signal wobbled(index: int)
signal restored(index: int,price: int)
## Pippo caught item i before it fell (it stays in its slot).
signal caught(index: int)

const LAYER := 16
## Items read larger than life on the small car roof.
const SCALE := 1.3
const WORLD := 1|4
## id: FreightBed alpine model, -2 = cheese crate.
const CATALOG := {
	"box":{"label":"Коробка","id":2,"mass":8.,"price":20},
	"books":{"label":"Книги","id":8,"mass":9.,"price":15},
	"cheese":{"label":"Сыр","id":-2,"mass":14.,"price":35},
	"china":{"label":"Сервиз","id":11,"mass":8.,"price":40},
	"chair":{"label":"Стул","id":5,"mass":6.,"price":15},
	"kettle":{"label":"Чайник","id":10,"mass":6.,"price":15},
	"dishes":{"label":"Посуда","id":3,"mass":14.,"price":30},
	"lamp":{"label":"Торшер","id":7,"mass":4.,"price":20},
	"tv":{"label":"Телевизор","id":6,"mass":18.,"price":45},
	"chest":{"label":"Комод","id":0,"mass":50.,"price":60},
	"sofa":{"label":"Диван","id":4,"mass":44.,"price":55},
	"rug":{"label":"Ковёр","id":1,"mass":12.,"price":15},
	"linen":{"label":"Бельё","id":9,"mass":5.,"price":10},
	# Slice «Сервант Нино»: own art, size before SCALE, model the movers carry.
	"sideboard":{"label":"Сервант","id":-3,"mass":38.,"price":30,"size":Vector3(1.1,1.52,.52),"lift":0},
	"dishcrate":{"label":"Ящик посуды","id":-4,"mass":11.,"price":12,"size":Vector3(.78,.24,.52),"lift":2},
	"floorlamp":{"label":"Торшер","id":-5,"mass":5.,"price":18,"size":Vector3(1.25,.46,.4),"lift":7},
}

## Above this the strap cap is at its floor: the tower cannot hold.
const MAX_TOWER := 4.4
var vehicle: RallyVehicle
var keys: Array[String] = []
var prices: Array[int] = []
## Max of (slot error / tear distance) over attached items, 0..1+. HUD strain.
var strain := 0.
var bodies: Array[RigidBody3D] = []
var slots: Array[Vector3] = []
var sizes: Array[Vector3] = []
var attached: Array[bool] = []
var gone: Array[bool] = []
var tear_at: Array[float] = []
var arts: Array[Node3D] = []
var jig: Array[Vector3] = []
var jig_v: Array[Vector3] = []
var retired: Array[bool] = []
## Fallen items stay on the road for a pickup instead of vanishing after 4 s.
var keep_lost := false
## Near misses this run: an item leaned past 60 % of its tear limit and held.
var near_misses := 0
var _near_cool := 0.
var _prev_v := Vector3.ZERO
var fines := 0
var strap_level := 0
var spring_level := 0
var crew_level := 0
var wobble := 0.
var clock := 0.
var base := Vector3(0,.66,.18)
var models := FreightBed.new()
var parked := true
## Pippo on top: 0 = no help, 1 = he balances (wider limits, calmer rocking).
var assist := 0.
## Asked before an item tears: (index, cause, severity) -> true if Pippo caught it.
var catcher: Callable
var _cause := ""
var _severity := 0.
## Set by rescue: re-seat the tower once the car's teleport has been applied.
var pending_snap := false


func _ready() -> void:
	models.alpine=true


func _exit_tree() -> void:
	models.free()


func size_of(key: String) -> Vector3:
	if CATALOG[key].has("size"): return CATALOG[key].size*SCALE
	var id: int=CATALOG[key].id
	return (Vector3(.69,.34,.48) if id==-2 else models.extent(id))*SCALE


func height() -> float:
	var h := 0.
	for i in bodies.size():
		if attached[i]: h+=sizes[i].y
	return h


## Height of the tower top above the road under the car, metres.
func clearance_need(extra := "") -> float:
	var h := height()+(size_of(extra).y if extra!="" else 0.)
	var top := vehicle.to_global(base+Vector3.UP*h)
	return top.y-vehicle.course.height_at(top.x,top.z)


func value() -> int:
	var v := 0
	for i in bodies.size():
		if attached[i]: v+=prices[i]
	return v


func count() -> int:
	return attached.count(true)


## 0 = safe, 1 = the tower gives way at the house. Uses the same quantities as
## the physical caps: centre-of-mass height and the load above each strap.
func risk(extra := "") -> float:
	var m := 0.
	var moment := 0.
	var h := 0.
	var list: Array[String] = []
	for i in bodies.size():
		if attached[i]: list.append(keys[i])
	if extra!="": list.append(extra)
	for k in list:
		var s := size_of(k)
		var w: float=CATALOG[k].mass
		moment+=w*(h+s.y*.5)
		m+=w
		h+=s.y
	if m==0.: return 0.
	if h>MAX_TOWER: return 1.
	var com := moment/m
	var r := h/(3.4*SCALE)*.55+com/(1.35*SCALE)*.45
	return r/(1.+.17*strap_level+.08*spring_level)


func add(key: String,price := -1) -> int:
	var s := size_of(key)
	var b := RigidBody3D.new()
	b.name="Item"+str(bodies.size())
	b.mass=CATALOG[key].mass
	b.gravity_scale=0.
	b.can_sleep=false
	b.contact_monitor=true
	b.max_contacts_reported=6
	b.collision_layer=LAYER
	b.collision_mask=WORLD
	var mat := PhysicsMaterial.new()
	mat.friction=.6
	mat.bounce=.15
	b.physics_material_override=mat
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=s*.96
	shape.shape=box
	b.add_child(shape)
	var id: int=CATALOG[key].id
	var art:=Node3D.new()
	b.add_child(art)
	if not _custom(art,key,s/SCALE):
		if id==-2: AlpineCrew.cheese(art)
		else: models._model(art,id)
	add_child(b)
	var h := 0.
	for i in bodies.size():
		if attached[i]: h+=sizes[i].y
	# Movers place items a little off centre. Better crew, straighter tower.
	var sloppy := (.07-.02*crew_level)*(1. if bodies.size()%2==0 else -1.)
	var slot := base+Vector3(sloppy,h+s.y*.5+.01,sloppy*.6)
	keys.append(key)
	prices.append(price if price>=0 else int(CATALOG[key].price))
	bodies.append(b)
	slots.append(slot)
	sizes.append(s)
	attached.append(true)
	gone.append(false)
	tear_at.append(-1.)
	arts.append(art)
	jig.append(Vector3.ZERO)
	jig_v.append(Vector3.ZERO)
	retired.append(false)
	b.global_transform=vehicle.global_transform*Transform3D(Basis.IDENTITY,slot)
	b.linear_velocity=vehicle.linear_velocity
	b.reset_physics_interpolation()
	# Squash on landing.
	art.scale=Vector3(1.18,.78,1.18)*SCALE
	art.create_tween().tween_property(art,"scale",Vector3.ONE*SCALE,.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return bodies.size()-1


## Distinct silhouettes and colours so each item reads at a glance.
func _custom(art: Node3D,key: String,s: Vector3) -> bool:
	var M := func(c: String,rough := .7) -> StandardMaterial3D: return RallyArt.material(Color(c),rough)
	match key:
		"books":
			var cols := ["#2f6fb5","#d9472b","#f1c232","#3c9a5b"]
			var y := -s.y*.5
			for k in 4:
				var th := s.y/4.
				RallyArt.box(art,Vector3((k%2)*.03-.015,y+th*.5,0),Vector3(s.x*(.94-k*.05),th*.92,s.z*.9),M.call(cols[k]))
				y+=th
		"kettle":
			RallyArt.box(art,Vector3.ZERO,s,M.call("#c9a06a"))
			RallyArt.cylinder(art,Vector3(0,s.y*.5+.1,0),.11,.2,M.call("#e0412f",.3),16)
			RallyArt.box(art,Vector3(.14,s.y*.5+.12,0),Vector3(.12,.04,.04),M.call("#e0412f",.3))
		"china":
			RallyArt.box(art,Vector3.ZERO,s,M.call("#f4efe6"))
			for k in 3:
				RallyArt.cylinder(art,Vector3(-.12+k*.12,s.y*.5+.02,0),.07,.03,M.call("#2c5fa8",.25),14)
			RallyArt.box(art,Vector3(0,0,s.z*.5+.003),Vector3(s.x*.8,.04,.01),M.call("#2c5fa8",.25))
		"dishes":
			for k in 5:
				RallyArt.cylinder(art,Vector3(0,-s.y*.5+.05+k*s.y*.19,0),s.x*.46,s.y*.12,M.call("#ffffff" if k%2 else "#9fc9e8",.25),20)
		"sideboard":
			# Teal sideboard, knife-cut chamfers, one rosette; the drawer faces the
			# car's nose (-Z) so hard braking slides it out.
			var teal: StandardMaterial3D=M.call("#295a58",.85)
			var deep: StandardMaterial3D=M.call("#1d4241",.85)
			var light: StandardMaterial3D=M.call("#3b7671",.8)
			var wood: StandardMaterial3D=M.call("#3a2a22")
			var front := -s.z*.5
			for k in 4:
				RallyArt.box(art,Vector3((s.x*.5-.08)*(1 if k%2 else -1),-s.y*.5+.06,(s.z*.5-.07)*(1 if k<2 else -1)),Vector3(.08,.12,.08),wood)
			RallyArt.box(art,Vector3(0,.01,0),Vector3(s.x-.06,1.3,s.z-.06),teal)
			RallyArt.box(art,Vector3(0,s.y*.5-.05,0),Vector3(s.x,.1,s.z),deep)
			RallyArt.box(art,Vector3(0,-.62,0),Vector3(s.x-.02,.06,s.z-.02),deep)
			for k in 4:
				var edge := RallyArt.box(art,Vector3((s.x*.5-.03)*(1 if k%2 else -1),.01,(s.z*.5-.03)*(1 if k<2 else -1)),Vector3(.07,1.3,.07),deep)
				edge.rotation.y=PI*.25
			for k in [-1,1]:
				RallyArt.box(art,Vector3(k*s.x*.235,-.14,front-.004),Vector3(s.x*.44,.86,.03),light)
			RallyArt.cylinder(art,Vector3(-s.x*.235,-.1,front-.03),.13,.03,M.call("#f5f0e3",.6),10).rotation.x=PI*.5
			RallyArt.cylinder(art,Vector3(-s.x*.235,-.1,front-.05),.05,.03,M.call("#c96a36",.6),8).rotation.x=PI*.5
			var drawer := Node3D.new()
			drawer.name="Drawer"
			drawer.position=Vector3(0,.47,front)
			art.add_child(drawer)
			RallyArt.box(drawer,Vector3(0,0,-.02),Vector3(s.x-.16,.22,.05),light)
			RallyArt.box(drawer,Vector3(0,0,.2),Vector3(s.x-.22,.18,.4),deep)
			RallyArt.box(drawer,Vector3(0,0,-.06),Vector3(.14,.05,.04),M.call("#f5f0e3",.5))
		"dishcrate":
			var crate: StandardMaterial3D=M.call("#b98a52")
			for k in 3:
				RallyArt.box(art,Vector3(0,-s.y*.5+.04+k*.08,s.z*.5-.01),Vector3(s.x,.06,.02),crate)
				RallyArt.box(art,Vector3(0,-s.y*.5+.04+k*.08,-s.z*.5+.01),Vector3(s.x,.06,.02),crate)
			RallyArt.box(art,Vector3(0,-s.y*.5+.02,0),Vector3(s.x,.04,s.z),crate)
			for k in [-1,1]: RallyArt.box(art,Vector3(k*(s.x*.5-.02),0,0),Vector3(.04,s.y,s.z),crate)
			for k in 4:
				RallyArt.cylinder(art,Vector3(-s.x*.3+k*s.x*.2,s.y*.5-.02,0),.12,.12,M.call("#ffffff" if k%2 else "#dfe9ef",.3),14).rotation.x=PI*.5
		"floorlamp":
			# A floor lamp lying on its side: base, brass pole, cream shade.
			var brass: StandardMaterial3D=M.call("#b08a3e",.45)
			RallyArt.cylinder(art,Vector3(-s.x*.5+.04,-s.y*.5+.15,0),.15,.05,brass,12).rotation.z=PI*.5
			RallyArt.box(art,Vector3(-.05,-s.y*.5+.15,0),Vector3(s.x*.8,.04,.04),brass)
			var shade := RallyArt.cylinder(art,Vector3(s.x*.5-.2,-s.y*.5+.23,0),.22,.38,M.call("#efe2c4",.9),10)
			shade.rotation.z=-PI*.5
		"box":
			RallyArt.box(art,Vector3.ZERO,s,M.call("#c48a4a"))
			RallyArt.box(art,Vector3(0,s.y*.5+.003,0),Vector3(.09,.01,s.z+.01),M.call("#f3e3a0"))
			RallyArt.box(art,Vector3(0,0,s.z*.5+.003),Vector3(.14,.14,.01),M.call("#dd3e30"))
		_: return false
	return true


## Bottom-up index of the slot height for item i (0..1 of the tower).
func _level(i: int) -> float:
	return clampf((slots[i].y-base.y)/maxf(1.2,height()),0.,1.)


func _cap(i: int) -> float:
	# Max acceleration the strap holds, m/s². Bottom ≈ 1.5 g, top of a 3 m tower ≈ 0.55 g.
	var h := slots[i].y-base.y
	# Pippo on top holds the load: +30 % before the strap gives way.
	return 9.81*maxf(.35,1.55-h*.34)*(1.+.18*strap_level)*(1.+.3*assist)


func _reach(i: int) -> float:
	var h := slots[i].y-base.y
	return maxf(.08,.38-h*.05)*(1.+.18*strap_level)*(1.+.12*assist)


## Lean the strap still forgives, radians.
func _lean_limit() -> float:
	return deg_to_rad(26.+5.*strap_level)*(1.+.12*assist)


func tear(i: int,delay := 0.) -> void:
	if not attached[i]: return
	if delay>0.:
		if tear_at[i]<0. or clock+delay<tear_at[i]: tear_at[i]=clock+delay
		return
	var cause := _cause
	_cause=""
	if cause!="" and catcher.is_valid() and catcher.call(i,cause,_severity):
		_catch(i)
		return
	attached[i]=false
	var b := bodies[i]
	b.gravity_scale=1.
	b.collision_mask=WORLD|2|LAYER
	torn.emit(i)
	for j in range(i+1,bodies.size()):
		if attached[j]: tear(j,.12*(j-i))


## Pippo grabbed it: back into its slot with a squash, nothing above falls.
func _catch(i: int) -> void:
	var b := bodies[i]
	b.global_transform=vehicle.global_transform*Transform3D(Basis.IDENTITY,slots[i])
	b.linear_velocity=vehicle.linear_velocity
	b.angular_velocity=vehicle.angular_velocity
	b.reset_physics_interpolation()
	jig_v[i]=-jig_v[i]*.4
	var art := arts[i]
	art.scale=Vector3(.86,1.16,.86)*SCALE
	art.create_tween().tween_property(art,"scale",Vector3.ONE*SCALE,.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	caught.emit(i)


func overload() -> void:
	# The house collapse: top items lean over the tipping angle (~18°) and fall.
	var n := bodies.size()
	for k in [n-1,n-2]:
		if k>=0 and attached[k]:
			bodies[k].angular_velocity=vehicle.global_basis.z*2.4
			bodies[k].linear_velocity+=vehicle.global_basis.x*1.7+Vector3.UP*.8
			tear(k)


func snap() -> void:
	for i in bodies.size():
		if not attached[i]: continue
		bodies[i].global_transform=vehicle.global_transform*Transform3D(Basis.IDENTITY,slots[i])
		bodies[i].linear_velocity=vehicle.linear_velocity
		bodies[i].angular_velocity=Vector3.ZERO
		bodies[i].reset_physics_interpolation()


func _lose(i: int) -> void:
	if gone[i]: return
	gone[i]=true
	var price: int=prices[i]
	fines+=price
	lost.emit(i,price)
	var b := bodies[i]
	var label := Label3D.new()
	label.text=str(CATALOG[keys[i]].label)+"!"
	label.font_size=64
	label.outline_size=18
	label.pixel_size=.009
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate=Color("#ff5a3c")
	label.no_depth_test=true
	add_child(label)
	label.global_position=b.global_position+Vector3.UP*.7
	var fade := label.create_tween()
	fade.tween_property(label,"position:y",label.position.y+1.4,1.1)
	fade.tween_callback(label.queue_free)
	if not keep_lost: b.create_tween().tween_callback(func(): _retire(bodies.find(b))).set_delay(4.)


## Fallen items within reach of the car, nearest first.
func pickable(at: Vector3,radius: float) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for i in bodies.size():
		if gone[i] and not retired[i] and not attached[i] and not bodies[i].freeze and bodies[i].global_position.distance_to(at)<radius:
			out.append(bodies[i])
	out.sort_custom(func(a,b): return a.global_position.distance_squared_to(at)<b.global_position.distance_squared_to(at))
	return out


## The partner picks the item up: it follows his hands until restore or drop.
func carry(b: RigidBody3D) -> void:
	b.freeze_mode=RigidBody3D.FREEZE_MODE_KINEMATIC
	b.freeze=true
	b.collision_layer=0
	b.collision_mask=0


func drop(b: RigidBody3D) -> void:
	if not is_instance_valid(b) or not b.freeze: return
	b.freeze=false
	b.collision_layer=LAYER
	b.collision_mask=WORLD|2|LAYER
	b.gravity_scale=1.


## Thrown back on top of the tower: the fine is refunded.
func restore(b: RigidBody3D) -> void:
	var i := bodies.find(b)
	if i<0 or attached[i] or retired[i]: return
	for list in [keys,prices,bodies,slots,sizes,attached,gone,tear_at,arts,jig,jig_v,retired]:
		var v=list[i]
		list.remove_at(i)
		list.append(v)
	i=bodies.size()-1
	var s := sizes[i]
	slots[i]=base+Vector3(0,height()+s.y*.5+.01,0)
	attached[i]=true
	tear_at[i]=-1.
	if gone[i]: fines=maxi(0,fines-prices[i])
	gone[i]=false
	b.freeze=false
	b.gravity_scale=0.
	b.collision_layer=LAYER
	b.collision_mask=WORLD
	b.global_transform=vehicle.global_transform*Transform3D(Basis.IDENTITY,slots[i])
	b.linear_velocity=vehicle.linear_velocity
	b.angular_velocity=Vector3.ZERO
	b.reset_physics_interpolation()
	jig_v[i]=Vector3(-1.6,0,1.1)
	var art := arts[i]
	art.scale=Vector3(1.2,.75,1.2)*SCALE
	art.create_tween().tween_property(art,"scale",Vector3.ONE*SCALE,.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	restored.emit(i,prices[i])


func _physics_process(dt: float) -> void:
	if not is_instance_valid(vehicle): return
	if pending_snap:
		if vehicle._reset_pending: return
		pending_snap=false
		snap()
	clock+=dt
	var car_t := vehicle.global_transform
	var damping := 1.-.15*spring_level
	var peak := 0.
	_near_cool=maxf(0.,_near_cool-dt)
	# Car acceleration in car space drives the comic rocking of the art.
	var acc := (vehicle.linear_velocity-_prev_v)/maxf(dt,1e-4)
	_prev_v=vehicle.linear_velocity
	var acc_local := (car_t.basis.transposed()*acc).limit_length(30.)
	for i in bodies.size():
		var b := bodies[i]
		if not attached[i]:
			if gone[i] and keep_lost and not retired[i] and not b.freeze and b.global_position.distance_to(car_t.origin)>60.:
				_retire(i)
			if not gone[i]:
				var far := b.global_position.distance_to(car_t*slots[i])>1.6
				var ground := false
				for hit in b.get_colliding_bodies():
					if hit is CollisionObject3D and (hit.collision_layer&WORLD)!=0: ground=true
				if far or ground: _lose(i)
			continue
		if tear_at[i]>=0. and clock>=tear_at[i]:
			tear_at[i]=-1.
			tear(i)
			continue
		var lvl := _level(i)
		var sway := Vector3.ZERO
		if parked:
			# Telegraph the risk while loading: higher and riskier sways more.
			sway=Vector3(sin(clock*2.3+i*.7),0,sin(clock*1.7+i*.4)*.6)*wobble*lvl*.09*damping
		var target := car_t*(slots[i]+sway)
		var error := target-b.global_position
		var arm := car_t.basis*(slots[i])
		var rel := vehicle.linear_velocity+vehicle.angular_velocity.cross(arm)-b.linear_velocity
		var k := (150.-75.*lvl)/damping
		var c := 2.*sqrt(k)*(.42+.2*spring_level)
		var pull := (error*k+rel*c).limit_length(_cap(i))
		b.apply_central_impulse(pull*b.mass*dt)
		# The strap passes the weight and the reaction into the roof.
		vehicle.apply_impulse((-pull+Vector3.DOWN*9.81)*b.mass*dt,b.global_position-vehicle.global_position)
		var tilt := b.global_basis.y.cross(car_t.basis.y)
		# Softer and underdamped: the item rocks back after a lean (comic balance).
		var spin := tilt*(62.-26.*lvl)-(b.angular_velocity-vehicle.angular_velocity)*4.6
		b.angular_velocity+=spin*dt
		var lean := acos(clampf(b.global_basis.y.dot(car_t.basis.y),-1.,1.))
		var ratio := maxf(error.length()/_reach(i),lean/_lean_limit())
		_rock(i,acc_local,lvl,dt)
		if not parked:
			peak=maxf(peak,ratio)
			if (ratio>.6 or jig[i].length()>.24) and _near_cool<=0.:
				_near_cool=1.2
				near_misses+=1
				wobbled.emit(i)
		var hit_world := false
		for hit in b.get_colliding_bodies():
			if hit is CollisionObject3D and (hit.collision_layer&WORLD)!=0: hit_world=true
		if hit_world or error.length()>_reach(i) or lean>_lean_limit():
			# A strap that just gave way can be caught; a blow cannot.
			_cause="hit" if hit_world else "strain"
			_severity=ratio
			tear(i)
	strain=lerpf(strain,peak,minf(1.,dt*12.)) if peak>strain else move_toward(strain,peak,dt*.9)


## Art-only rocking on the item's base: inertia leans it against the
## acceleration, an underdamped spring (≈1.3 Hz, ζ≈0.25) brings it back.
func _rock(i: int,acc_local: Vector3,lvl: float,dt: float) -> void:
	var gain := .02*(.45+lvl)*(1.-.12*spring_level)*(1.-.3*assist)
	var want := Vector3(-acc_local.z*gain,0,acc_local.x*gain).limit_length(.36)
	jig_v[i]+=((want-jig[i])*70.-jig_v[i]*(4.2+2.4*assist))*dt
	jig[i]+=jig_v[i]*dt
	jig[i]=jig[i].limit_length(.45)
	var art := arts[i]
	var half := sizes[i].y*.5
	art.rotation=Vector3(jig[i].x,0,jig[i].z)
	art.position=Vector3.DOWN*half+Basis.from_euler(art.rotation)*(Vector3.UP*half)


## At the client: whatever is no longer strapped counts as lost.
func settle() -> void:
	for i in bodies.size():
		if attached[i] and tear_at[i]>=0.: tear(i)
		if not attached[i]: _lose(i)
		tear_at[i]=-1.


func delivered() -> Array[int]:
	var out: Array[int] = []
	for i in bodies.size():
		if attached[i]: out.append(i)
	return out


func clear() -> void:
	queue_free()


func _retire(i: int) -> void:
	if i<0 or retired[i]: return
	retired[i]=true
	var b := bodies[i]
	b.hide()
	b.collision_layer=0
	b.collision_mask=0
	b.freeze=true
