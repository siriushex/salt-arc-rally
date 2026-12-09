extends Node3D
## Живые стада «как Truckful» (references/screens/2026-12-08_18-sheep-on-road,
## шаг 4+). Овцы и коровы из tools/animal_kit.py, по одному MultiMesh на модель
## (4 вызова отрисовки на всё стадо). Пасутся (кивают и переступают), бродят у
## своего места, держат дистанцию друг с другом, от машины разбегаются в сторону
## от её пути вприпрыжку, потом не спеша возвращаются. Машина, въехавшая в овцу,
## отбрасывает её с облачком шерсти. Без физики и без урона.
## Нет class_name намеренно: новые классы ломают кэш у параллельных сессий.

var c: AlpineCourse
var _mm := {}            # kit name -> MultiMesh
var _count := {}         # kit name -> instances so far
var _beasts: Array=[]    # dictionaries, see add()
var _rng := RandomNumberGenerator.new()
var _t := 0.
## QA: how many times the car hit an animal, and the furthest anyone ran.
var knocks := 0
## QA only: animals ignore the car so the knock-back can be tested.
var calm := false
## QA: print animals that stray more than 20 m.
var debug := false
## QA: tick cost in microseconds.
var cost_sum := 0
var cost_n := 0
var cost_max := 0
var ran := 0.

const WAKE := 95.        # metres from the car beyond which nobody moves


## kind: "sheep" or "cow". lo/hi: allowed lateral offset from the road centre
## (keeps the flock behind its wall or fence).
func add(model: String,p: Vector3,yaw: float,size: float,kind: String,lo: float,hi: float) -> void:
	_count[model]=_count.get(model,0)+1
	var sheep := kind=="sheep"
	_beasts.append({"model":model,"i":_count[model]-1,"home":p,"pos":p,"yaw":yaw,"vel":Vector3.ZERO,
		"size":size,"sheep":sheep,"lo":lo,"hi":hi,"goal":p,"wait":_rng.randf_range(.5,5.),
		"phase":_rng.randf_range(0.,TAU),"fear":0.,"air":0.,"vy":0.,"spin":0.,"graze":_rng.randf()<.6,"cool":0.})


func finish(mesh_for: Callable,mat: Material) -> void:
	_rng.seed=1209
	for model in _count:
		var mesh: Mesh=mesh_for.call(model)
		if mesh==null: continue
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=_count[model]
		var node := MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=mat
		add_child(node)
		_mm[model]=mm
	for b in _beasts: _place(b,0.)


func _place(b: Dictionary,bob: float) -> void:
	var mm: MultiMesh=_mm.get(b.model)
	if mm==null: return
	var p: Vector3=b.pos
	var speed := Vector2(b.vel.x,b.vel.z).length()
	# Waddle while walking, nod while grazing, tumble when knocked.
	var roll := sin(b.phase*2.)*minf(speed*.06,.14)
	var pitch := -bob
	if b.air>0.: roll+=b.spin*.25; pitch+=b.spin*.15
	var basis := Basis(Vector3.UP,b.yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.FORWARD,roll)
	mm.set_instance_transform(b.i,Transform3D(basis.scaled(Vector3.ONE*b.size),p))


## The car to react to; MestiaLook sets it every frame.
var car: Node3D


## Moves in the physics tick so MultiMesh interpolation stays smooth.
func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	tick(dt,car)
	var us := Time.get_ticks_usec()-t0
	cost_sum+=us; cost_n+=1; cost_max=maxi(cost_max,us)


func tick(dt: float,car: Node3D) -> void:
	if _mm.is_empty(): return
	_t+=dt
	dt=minf(dt,.05)
	var cp := car.global_position if car else Vector3(0,-1000,0)
	var cv := Vector3.ZERO
	if car is RigidBody3D: cv=(car as RigidBody3D).linear_velocity
	cv.y=0.
	var cspeed := cv.length()
	var cdir := cv/cspeed if cspeed>.5 else -car.global_basis.z if car else Vector3.FORWARD
	for b in _beasts:
		var p: Vector3=b.pos
		var to := Vector3(p.x-cp.x,0,p.z-cp.z)
		var d := to.length()
		if d>WAKE and b.air<=0.: continue
		var sheep: bool=b.sheep
		var run := 3.4 if sheep else 1.7
		var walk := .45 if sheep else .3
		# --- fear: radius grows with the car's speed, strongest ahead of it
		var ahead := to.dot(cdir)
		var radius := (6.5 if sheep else 4.5)+cspeed*(.45 if sheep else .25)
		var scare := 0.
		if d<radius and (cspeed>1. or d<3.5): scare=1.-d/radius
		if ahead<-2.: scare*=.35
		if calm: scare=0.
		# Once the car is past, the scare fades fast.
		b.fear=maxf(b.fear-dt*(1.5 if ahead<-2. else .35),scare)
		var want := Vector3.ZERO
		if b.fear>.05:
			# Clear the car's path: sideways from its line plus straight away.
			var side := cdir.cross(Vector3.UP)
			if side.dot(to)<0.: side=-side
			want=(side*1.6+to.normalized()*.4).normalized()*run*clampf(b.fear*1.8,.4,1.)
			b.wait=_rng.randf_range(2.,4.)
			b.graze=false
		else:
			b.wait-=dt
			var g: Vector3=b.goal-p
			g.y=0.
			if b.wait<=0.:
				# New spot near home: wanderers drift back to the flock.
				var home: Vector3=b.home
				var r := 2.6 if sheep else 1.6
				b.goal=home+Vector3(_rng.randf_range(-r,r),0,_rng.randf_range(-r,r))
				b.wait=_rng.randf_range(3.,9.)
				b.graze=_rng.randf()<.55
			var home_d := Vector2(p.x-b.home.x,p.z-b.home.z).length()
			if home_d>6.:
				# Strayed: trot straight back to the flock.
				b.goal=b.home
				b.graze=false
				want=Vector3(b.home.x-p.x,0,b.home.z-p.z).normalized()*minf(walk*3.,run*.6)
			elif g.length()>.3 and not b.graze:
				want=g.normalized()*walk*clampf(g.length(),.3,1.)
		# --- keep a little room between neighbours
		for o in _beasts:
			if o==b: continue
			var q: Vector3=o.pos
			var sep := Vector3(p.x-q.x,0,p.z-q.z)
			var need := .95 if sheep else 1.9
			var l := sep.length()
			if l<need and l>.001: want+=sep/l*(need-l)*2.
		# --- knocked by the car: a cartoon toss with a puff of fleece
		b.cool=maxf(b.cool-dt,0.)
		if d<(1.5 if sheep else 1.9) and cspeed>2.5 and b.air<=0. and b.cool<=0.:
			b.air=.01
			knocks+=1
			b.vy=2.6 if sheep else 1.3
			# Thrown aside, off the car's line, so it is not bulldozed along.
			var aside := cdir.cross(Vector3.UP)
			if aside.dot(to)<0.: aside=-aside
			var push := aside*(3.5+cspeed*(.3 if sheep else .12))+cv*(.25 if sheep else .1)
			b.vel=Vector3(push.x,0,push.z)
			b.cool=1.5
			b.spin=_rng.randf_range(-1.,1.)*6.
			b.fear=.7
			MestiaLook.burst(get_parent(),p+Vector3.UP*.7,Color("#f4fbf7") if sheep else Color("#a5774f"),14,.09)
		if b.air>0.:
			b.air+=dt
			b.vy-=9.8*dt
			b.vel*=exp(-dt*1.2)
			b.spin*=exp(-dt*2.)
		else:
			b.vel=b.vel.lerp(want,1.-exp(-dt*(5. if b.fear>.05 else 2.)))
		p+=b.vel*dt
		# --- stay inside the flock's strip (behind walls and fences)
		var q2 := c.locate(Vector2(p.x,p.z))
		var lo: float=b.lo
		var hi: float=b.hi
		if q2.x<lo or q2.x>hi:
			# locate() measures the offset along world x, so push back along x
			# only (road() offsets differently and made animals creep on bends).
			p.x+=clampf(q2.x,lo,hi)-q2.x
			b.vel*=.3
		var ground := c.height_at(p.x,p.z)
		var hop := 0.
		if b.air>0.:
			var y: float=p.y+b.vy*dt
			if y<=ground and b.vy<0.:
				b.air=0.; b.vy=0.; b.spin=0.; y=ground
			p.y=y
		else:
			var sp := Vector2(b.vel.x,b.vel.z).length()
			b.phase+=dt*(2.+sp*(4.5 if sheep else 3.))
			# Sheep bounce when they run (Truckful), cows only sway.
			if sheep and sp>1.2: hop=absf(sin(b.phase*1.6))*.22*minf(sp/run,1.)
			p.y=ground-.04+hop
		if Vector2(b.vel.x,b.vel.z).length()>.15 and b.air<=0.:
			var face := atan2(-b.vel.x,-b.vel.z)
			b.yaw=lerp_angle(b.yaw,face,1.-exp(-dt*(8. if b.fear>.05 else 2.5)))
		b.pos=p
		var far := Vector2(p.x-b.home.x,p.z-b.home.z).length()
		if debug and far>20. and ran<=20.: print("HERD_FAR ",b.model," home ",b.home," pos ",p," vel ",b.vel," fear ",b.fear," air ",b.air," q ",c.locate(Vector2(p.x,p.z))," car ",car.global_position if car else Vector3.ZERO)
		if far>40. and b.air<=0.:
			# Safety net: a lost animal quietly rejoins its flock.
			b.pos=b.home
			b.vel=Vector3.ZERO
			b.fear=0.
		ran=maxf(ran,far)
		var nod := 0.
		if b.graze and b.air<=0.: nod=(.5+.5*sin(_t*1.7+b.phase))*(.1 if sheep else .07)
		_place(b,nod)
