class_name ImpactRange
extends Node3D
var speed := 60.
var angle := 90.
var kind := 0
var side := 0
var delay := 1.
var vehicle: RallyVehicle
var obstacle: StaticBody3D
var direction: Vector3
var start: Transform3D
var actual := 0.
var fired := false
var inspecting := false
var view_age := 0.
var cargo: FreightBed


func setup(car: RallyVehicle,index: int,velocity: float,degrees: float) -> void:
	vehicle = car
	speed = velocity
	angle = degrees
	kind = index
	var course := car.course
	var h := course.height_at(-80.,48.)
	var at := Vector3(-80.,h,48.)
	var dim := Vector3(.5,2.25,11.)
	var paint := RallyArt.material(Color("#b4b7af"))
	if kind==1:
		dim = Vector3(.45,4.,.45)
		paint = RallyArt.material(Color("#694530"))
	elif kind==2:
		dim = Vector3(.27,.94,11.)
		paint = RallyArt.material(Color("#84939b"),.34,.61)
	elif kind==3:
		dim = Vector3(.16,1.24,10.)
		paint = RallyArt.material(Color("#bf8350"))
	obstacle = RallyArt.solid_box(self,at+Vector3(-dim.x*.5,dim.y*.5,0),dim)
	obstacle.set_meta("impact_surface",["wall","tree","rail","wood"][kind])
	if kind==1:
		RallyArt.cylinder(obstacle,Vector3.ZERO,.238,4.,paint,14)
		RallyArt.cylinder(obstacle,Vector3(0,-1.,0),.247,.17,RallyArt.material(Color("#fff1ce")),14)
	elif kind==3:
		for i in 23:
			RallyArt.box(obstacle,Vector3(0,0,(i-11)*.43),Vector3(.16,1.24,.399),paint)
		for y in [-.37,.37]: RallyArt.box(obstacle,Vector3(-.12,y,0),Vector3(.1,.12,9.84),paint)
	else:
		RallyArt.box(obstacle,Vector3.ZERO,dim,paint)
		var yellow := RallyArt.material(Color("#ffb332"))
		var black := RallyArt.material(Color("#253136"))
		for i in 21:
			RallyArt.box(obstacle,Vector3(dim.x*.5+.01,.18,(i-10)*.5),Vector3(.025,.28,.497),yellow if i%2 else black)
	var rad := deg_to_rad(angle)
	direction = Vector3(-sin(rad),0.,-cos(rad))
	var heading := direction
	if side==4: heading = -direction
	if side==3: heading = direction.rotated(Vector3.UP,-PI*.5)
	var axes := Basis.looking_at(heading)
	var d := car.tune.body_size.z*.5+(.04 if side==4 else -.04)
	if side==3: d = car.tune.body_size.x*.5
	var lead := d+1.3
	var point := at-direction*lead
	if kind!=1:
		point.x += cos(rad)*(car.tune.body_size.z if side==3 else car.tune.body_size.x)*.5
	elif side in [1,2]:
		point -= axes.x*car.tune.body_size.x*(.355 if side==2 else -.355)
	elif side==3:
		point -= heading*car.tune.wheelbase*.5
	point.y = course.height_at(point.x,point.z)+.85
	start = Transform3D(axes,point)
	car.reset_to(start)
	car.impact.repair(true)


func tick(dt: float) -> bool:
	if not fired:
		delay -= dt
		if delay<=0.:
			fired = true
			vehicle.linear_velocity = direction*speed/3.6
			if cargo!=null: cargo.launch(vehicle.linear_velocity)
		return true
	if vehicle.impact.last_zone>=0:
		actual = vehicle.impact.last_score
		view_age += dt
		if view_age>.62 and vehicle.speed<4.:
			if is_instance_valid(obstacle):
				obstacle.hide()
				obstacle.collision_layer = 0
			inspecting = true
		if vehicle.speed>4.: inspecting = false
	return false


func display() -> void:
	if not inspecting: return
	var camera := (get_parent().get_parent() as SaltArcRally).camera
	if camera.mode!=0: return
	var pivot := vehicle.global_transform
	var factor := 1.24 if vehicle.tune.mass_kg>2500 else 1.
	var bearing := sin((view_age-.62)*.41)*.8+.55
	if side in [1,3]: bearing = -bearing
	if side==4: bearing += PI
	if side==3: bearing -= .58
	var eye := Vector3(5.35*sin(bearing),1.6,-5.35*cos(bearing))*factor
	camera.look_at_from_position(pivot*eye,pivot*Vector3(0,.14,.58 if side==4 else -.58))
	camera.fov = 43.
