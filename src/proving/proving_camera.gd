class_name ProvingCamera
extends Camera3D
## Chase camera with weight. Views: 0 chase, 1 high 3/4 (Truckful-like),
## 2 low bumper, 3 free orbit. Trauma shake from rough ground (suspension
## velocity), hits and landings; a damped dip on landing; FOV opens with speed;
## yaw follows the travel direction with lag; mouse/right-stick orbit that
## recentres after a pause; terrain clearance by ray.

var car: RallyVehicle
var view := 0
var trauma := 0.0
var shake_scale := 1.0
var _yaw := 0.0
var _orbit := Vector2.ZERO
var _orbit_idle := 0.0
var _focus := Vector3.ZERO
var _dip := 0.0
var _dip_v := 0.0
var _snap := true
var _t := 0.0
var _prev_len := PackedFloat32Array([0, 0, 0, 0])
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	near = 0.08
	far = 600.0
	_ray.collision_mask = 1


func snap() -> void:
	_snap = true


func add_trauma(a: float) -> void:
	trauma = minf(1.0, trauma + a)


func landing(speed: float) -> void:
	_dip_v -= speed * 0.12
	add_trauma(clampf(speed / 12.0, 0.0, 0.7))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_orbit += Vector2(-event.relative.x, -event.relative.y) * 0.005
		_orbit.y = clampf(_orbit.y, -0.5, 0.9)
		_orbit_idle = 0.0


func _process(dt: float) -> void:
	if car == null:
		return
	_t += dt
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		_orbit += Vector2(-stick.x, -stick.y) * dt * 2.2
		_orbit.y = clampf(_orbit.y, -0.5, 0.9)
		_orbit_idle = 0.0
	_orbit_idle += dt
	if _orbit_idle > 2.2 and view != 3:
		_orbit = _orbit.lerp(Vector2.ZERO, 1.0 - exp(-dt * 2.0))
	var pose := car.get_global_transform_interpolated()
	var vel := car.linear_velocity
	var flat := Vector3(vel.x, 0, vel.z)
	var heading := -pose.basis.z
	heading.y = 0.0
	heading = heading.normalized()
	# Follow the travel direction when moving forward fast, otherwise the nose.
	if flat.length() > 4.0 and flat.normalized().dot(heading) > 0.3:
		heading = heading.lerp(flat.normalized(), 0.35).normalized()
	var target_yaw := atan2(-heading.x, -heading.z)
	if _snap:
		_yaw = target_yaw
		_focus = pose.origin
	_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-dt * (3.2 if car.grounded_wheels > 0 else 1.2)))
	var size := car.tune.body_size
	var big := clampf(size.z / 4.0, 0.9, 1.5)
	var dist := 6.6 * big
	var height := 2.35 * big
	var base_fov := 62.0
	match view:
		1:
			dist = 11.5 * big
			height = 7.0 * big
			base_fov = 48.0
		2:
			dist = -size.z * 0.5 + 0.2
			height = 0.55
			base_fov = 74.0
	var yaw := _yaw + _orbit.x
	var pitch_add := _orbit.y
	var look_ahead := flat * (0.22 if view != 2 else 0.0)
	_focus = _focus.lerp(pose.origin + look_ahead, 1.0 - exp(-dt * 8.0)) if not _snap else pose.origin
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var eye: Vector3
	var look: Vector3
	if view == 2:
		eye = pose * Vector3(0, height, -size.z * 0.5 - 0.15)
		look = eye - pose.basis.z * 10.0 + pose.basis.y * 0.3
	else:
		var h := height + pitch_add * dist * 0.8
		eye = _focus + back * dist * (1.0 + car.speed * 0.008) + Vector3.UP * h
		look = _focus + Vector3.UP * (0.9 if view == 0 else 0.4) - back * 2.0
		# Keep above the ground and out of hills.
		var ground_y := car.course.height_at(eye.x, eye.z) + 0.6
		_ray.from = look
		_ray.to = eye
		_ray.exclude = [car.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		if not hit.is_empty():
			eye = (hit["position"] as Vector3).lerp(look, 0.08)
		eye.y = maxf(eye.y, ground_y)
		# Never under the water surface: a sunk car is seen from above.
		var wl := car.course.water_level(eye.x, eye.z)
		if wl != -INF:
			eye.y = maxf(eye.y, wl + 0.45)
	# Landing dip: damped spring.
	_dip_v += (-_dip * 60.0 - _dip_v * 9.0) * dt
	_dip += _dip_v * dt
	eye.y += _dip
	look.y += _dip * 0.5
	# Rough ground: suspension velocity feeds trauma.
	var rough := 0.0
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		rough += absf(w.length - _prev_len[i]) / maxf(dt, 0.001)
		_prev_len[i] = w.length
	trauma = minf(1.0, trauma + clampf((rough * 0.25 - 0.6) * 0.012, 0.0, 0.05))
	trauma = maxf(0.0, trauma - dt * 1.4)
	var s := trauma * trauma * shake_scale
	var n := Vector3(sin(_t * 37.0) + sin(_t * 23.1) * 0.5, sin(_t * 41.3 + 1.0) + sin(_t * 19.7) * 0.5, sin(_t * 29.3 + 2.0)) * s
	look_at_from_position(eye + n * 0.06, look + n * 0.12, Vector3.UP)
	rotate_object_local(Vector3.FORWARD, n.z * 0.03)
	var speed_fov := clampf(car.speed * 0.38, 0.0, 14.0)
	fov = lerpf(fov, base_fov + speed_fov, 1.0 - exp(-dt * 3.0)) if not _snap else base_fov
	_snap = false
