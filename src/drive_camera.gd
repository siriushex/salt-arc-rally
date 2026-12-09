class_name RallyDriveCamera
extends Camera3D

var inspection: ImpactRange
var kick := 0.
var kick_life := 0.
var zoom := 1.0
var chase_height := 2.4
var chase_distance := 7.15
## Sideways shift of the Alpine chase view, metres (moves: 3/4 view of the tower).
var chase_side := .63
var chase_fov := 53.0
var cabin_fov := 66.0
var follow_speed := 5.8
var prediction := 0.27
var vehicle: RallyVehicle
var art: RallyCarArt
var mode := 0
var cockpit: bool = false
var _wide := 0.0
var _turn := 0.0
var _racing := false
var _back := Vector3.BACK
var _focus: Vector3
var _snap: bool = true
## Moving-game camera presets (-1 = the Alpine chase). See docs/CAMERA_VIEWS.md.
## back/side/up: eye offset from the car, m (side > 0 = car's right);
## ahead/lift: look point ahead of the car and above the road, m;
## road: framing follows the road direction, not the car's yaw.
const VIEWS := [
	{"name":"Сзади","back":8.6,"side":0.,"up":4.6,"ahead":6.,"lift":1.3,"fov":58.,"road":false},
	{"name":"3/4 сзади-сбоку","back":8.4,"side":3.6,"up":4.,"ahead":3.5,"lift":1.5,"fov":55.,"road":false},
	{"name":"Профиль","back":.8,"side":11.5,"up":3.1,"ahead":3.2,"lift":1.6,"fov":45.,"road":true},
	{"name":"Диорама","back":12.5,"side":12.5,"up":15.5,"ahead":4.,"lift":1.,"fov":27.,"road":true},
	{"name":"Умная","back":8.4,"side":3.6,"up":4.,"ahead":3.5,"lift":1.5,"fov":55.,"road":false},
]
var view := -1
## 0 calm .. 1 the tower is about to go. Set by the moving game every frame.
var tension := 0.
var _tension := 0.
var _road := Vector3.FORWARD
var _eye := Vector3.ZERO
var _look := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.047
	far = 550.0
	make_current()
	_update_pose(0.0)


func _process(dt: float) -> void:
	_update_pose(dt)
	if inspection!=null: inspection.display()
	if kick_life>0.:
		kick_life = maxf(0.,kick_life-dt)
		rotate_object_local(Vector3.RIGHT,kick*sin(kick_life*88.)*minf(1.,kick_life*10.))
		rotate_object_local(Vector3.FORWARD,kick*.6*cos(kick_life*63.)*minf(1.,kick_life*10.))


func set_mode(value: int) -> void:
	mode = value
	cockpit = value == 1
	art.set_cockpit(cockpit)
	_snap = true
	_update_pose(0.0)


func snap_on_next_frame() -> void:
	_snap = true


func _update_pose(dt: float) -> void:
	var car_pose: Transform3D = vehicle.get_global_transform_interpolated()
	if cockpit:
		var aim := Basis(Vector3.RIGHT, deg_to_rad(-7.3))
		global_transform = car_pose * Transform3D(aim, art.eye())
		fov = lerpf(fov, cabin_fov + (5.0 if vehicle.boosting else 0.0), 1.0 - exp(-dt * 5.5))
		if _snap:
			fov = cabin_fov
	else:
		var velocity := Vector3(vehicle.linear_velocity.x, 0.0, vehicle.linear_velocity.z)
		var aim_at: Vector3 = car_pose.origin + velocity * prediction
		var back := car_pose.basis.z.slide(Vector3.UP).normalized()
		if _snap or _back.dot(back) < -0.98:
			_back = back
		_back = _back.slerp(back, 1.0 - exp(-dt * 5.6)).normalized()
		if mode == 2 and view>=0 and vehicle.course is AlpineCourse:
			_preset_pose(car_pose,dt)
			_snap=false
			return
		if mode == 2:
			var h := chase_height + minf(2.7, vehicle.altitude * 0.5) + (0.72 if vehicle.tune.mass_kg > 2500 else 0.0)
			var anchor := car_pose.origin + _back * (chase_distance + vehicle.speed * 0.046) + Vector3.UP * h
			if vehicle.course is AlpineCourse:
				var track:=vehicle.course as AlpineCourse
				var q:=track.locate(Vector2(car_pose.origin.x,car_pose.origin.z))
				var portrait:=get_viewport().get_visible_rect().size.aspect()<.9
				var corner:=track.direction(q.y).angle_to(track.direction(q.y+24.))
				_turn=lerpf(_turn,clampf(corner*1.9,-1.,1.),1.-exp(-dt*8.6))
				var lift:=0.
				if track.leg>0:
					lift=smoothstep(track.fork-45.,track.fork-12.,q.y)*(1.-smoothstep(track.fork,track.fork+20.,q.y))
				var side:=Vector3.UP.cross(_back)
				anchor=car_pose.origin+_back*(chase_distance+(3.66 if portrait else .19)+vehicle.speed*.024)
				anchor+=Vector3.UP*(h-.98+lift*2.+(1.85 if portrait else 0.))+side*(chase_side-_turn*.83)
				var focus:=car_pose.origin-_back*3.2+Vector3.UP*(1.15+lift*.46+(1.1 if portrait else 0.))+side*_turn*.82
				look_at_from_position(_clear_view(car_pose.origin,anchor),focus)
				fov=(chase_fov+11. if portrait else chase_fov)+minf(4.,vehicle.speed*.16)
				_snap=false
				return
			look_at_from_position(_clear_view(car_pose.origin,anchor), car_pose.origin - _back * 2.65 + Vector3.UP * 0.18)
			fov = chase_fov + minf(10.0, vehicle.speed * 0.3)
			_snap = false
			return
		if vehicle.course.night:
			aim_at.x += clampf(-car_pose.origin.x * 0.16, -6.0, 6.0)
			aim_at.z += clampf(-car_pose.origin.z * 0.13, -4.0, 4.0)
		_focus = aim_at if _snap else _focus.lerp(aim_at, 1.0 - exp(-dt * follow_speed))
		var camera_offset := Vector3(-11.0, 28.5, 20.0) if vehicle.course.night else Vector3(13.5, 28.5, 20.0)
		if vehicle.speed >= 8.8:
			_racing = true
		var moving := 1.0 if _racing else smoothstep(0.4, 9.0, vehicle.speed)
		if vehicle.flying or vehicle.altitude > 0.5:
			moving = maxf(0.34, moving)
		if not vehicle.tune.electric:
			moving = 1.0
		_wide = moving if _snap else lerpf(_wide, moving, 1.0-exp(-dt*2.2))
		var orbit := Vector3(5.28, 2.04, 5.58) * (1.24 if vehicle.tune.mass_kg > 2500 else 1.0)
		orbit = Basis.looking_at(-_back) * orbit
		var target := car_pose.origin.lerp(_focus, _wide)
		# Spherical interpolation avoids crossing through the car on opposite headings.
		var offset := orbit.slerp(camera_offset * 0.88 * zoom, _wide)
		look_at_from_position(_clear_view(car_pose.origin,target + offset), target)
		fov = lerpf(37.0, 51.0, _wide)
	_snap = false

## Smart view = 3/4 at speed, swings toward the profile when the tower is in
## trouble (strain, hard braking), so the save or the fall reads side-on.
func _preset_pose(car_pose: Transform3D,dt: float) -> void:
	var v: Dictionary=VIEWS[view]
	if view==4:
		_tension=lerpf(_tension,clampf(tension,0.,1.),1.-exp(-dt*(4. if tension>_tension else 1.2)))
		var p: Dictionary=VIEWS[2]
		var blend := {}
		for k in ["back","side","up","ahead","lift","fov"]: blend[k]=lerpf(float(v[k]),float(p[k])*.82,_tension)
		blend["road"]=_tension>.5
		v=blend
	var track:=vehicle.course as AlpineCourse
	var fwd := -_back
	if v.road:
		var q:=track.locate(Vector2(car_pose.origin.x,car_pose.origin.z))
		var d:=track.direction(q.y+4.)
		var want:=Vector3(d.x,0,d.y).normalized()
		_road=want if _snap else _road.slerp(want,1.-exp(-dt*2.4)).normalized()
		fwd=_road
	var right := fwd.cross(Vector3.UP).normalized()
	var portrait:=get_viewport().get_visible_rect().size.aspect()<.9
	# Narrow portrait frame: side-on views centre the car and step back.
	var side_on:=smoothstep(4.,10.,float(v.side)) if portrait else 0.
	var far:=lerpf(1.32,1.5,side_on) if portrait else 1.
	var ahead:=float(v.ahead)*lerpf(1.,.1,side_on)
	var o:=car_pose.origin
	var eye:=o-fwd*float(v.back)*far+right*float(v.side)*far+Vector3.UP*float(v.up)*(1.18 if portrait else 1.)
	var look:=o+fwd*ahead+Vector3.UP*(float(v.lift)+(.7 if portrait else 0.))
	var k:=1. if _snap else 1.-exp(-dt*7.)
	_eye=_eye.lerp(eye,k)
	_look=_look.lerp(look,k)
	look_at_from_position(_clear_view(o,_eye),_look)
	fov=float(v.fov)+(8. if portrait else 0.)+minf(3.,vehicle.speed*.12)


func _clear_view(car: Vector3, eye: Vector3) -> Vector3:
	if not (vehicle.course.city or vehicle.course is AlpineCourse) or not is_inside_tree():
		return eye
	var start := car + Vector3.UP * 0.85
	var ray := PhysicsRayQueryParameters3D.create(start,eye,4)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return eye
	var blocked_at: Vector3 = hit.position
	var distance := start.distance_to(blocked_at)
	if distance < 4.4:
		return car + Vector3(0.0,9.0,0.2)
	return blocked_at + (start-eye).normalized()*.39
