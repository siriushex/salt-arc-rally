class_name CargoBay
extends Node3D
## Loose cargo on the car: a pickup bed (Cybertruck) or a roof rack (others).
## Items are real rigid bodies (crates, barrels, a TV box). Their weight and
## inertia reach the chassis only through contacts with the bed and rails, so
## the centre of mass shifts as they slide, they bounce on jumps, fall out in
## rollovers and burst on hard knocks (Breakable). Never add their mass to the
## car a second time.

var car: RallyVehicle
var items: Array[Breakable] = []
var floor_y := 0.0
var area := Rect2()
var loaded := 0
var _walls: Array[CollisionShape3D] = []
var _rails: Array[MeshInstance3D] = []


func setup(vehicle: RallyVehicle) -> void:
	car = vehicle
	var t := car.tune
	var truck := t.electric and not t.flight_capable
	if truck:
		floor_y = 1.42 - t.ride_height()
		area = Rect2(-0.86, 0.98, 1.72, 1.94)
		_wall(Vector3(0, floor_y - 0.05, 1.95), Vector3(1.84, 0.1, 1.98))
		_wall(Vector3(0, floor_y + 0.205, 0.975), Vector3(1.84, 0.42, 0.06))
		for x in [-0.878, 0.878]:
			_wall(Vector3(x, floor_y + 0.118, 1.95), Vector3(0.06, 0.245, 1.98))
		_wall(Vector3(0, floor_y + 0.155, 2.93), Vector3(1.79, 0.32, 0.06))
	else:
		floor_y = t.roof_center.y + t.roof_size.y * 0.5 + 0.03
		var hx := t.roof_size.x * 0.5
		var hz := t.roof_size.z * 0.5 + 0.1
		var cz := t.roof_center.z
		area = Rect2(-hx, cz - hz, hx * 2.0, hz * 2.0)
		_wall(Vector3(0, floor_y - 0.03, cz), Vector3(hx * 2.0, 0.06, hz * 2.0), true)
		for x in [-hx, hx]:
			_wall(Vector3(x, floor_y + 0.07, cz), Vector3(0.04, 0.14, hz * 2.0), true)
		for z in [cz - hz, cz + hz]:
			_wall(Vector3(0, floor_y + 0.07, z), Vector3(hx * 2.0, 0.14, 0.04), true)


func _wall(p: Vector3, s: Vector3, visible_rail := false) -> void:
	var box := BoxShape3D.new()
	box.size = s
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position = p
	cs.disabled = true
	car.add_child(cs)
	_walls.append(cs)
	if visible_rail:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = s
		mi.mesh = bm
		mi.position = p
		mi.material_override = Breakable._mat(Color("#2d3135"))
		mi.visible = false
		car.add_child(mi)
		_rails.append(mi)


func load_up() -> void:
	clear()
	for w in _walls:
		w.disabled = false
	for r in _rails:
		r.visible = true
	var layout := []
	var cols := 2
	var rows := 2 if area.size.y < 2.0 else 3
	for r in rows:
		for c in cols:
			layout.append(Vector3(area.position.x + (c + 0.5) * area.size.x / cols, 0, area.position.y + (r + 0.5) * area.size.y / rows))
	for i in layout.size():
		var kind := Breakable.Kind.BARREL if i == layout.size() - 1 else Breakable.Kind.CRATE
		var p: Vector3 = layout[i]
		var b := Breakable.make(kind, Transform3D(car.global_basis, car.global_transform * Vector3(p.x, floor_y + 0.02, p.z)))
		b.name = "Cargo%d" % i
		b.unit = 0.62 if area.size.x < 1.6 else 0.8
		get_parent().add_child(b)
		b.collision_layer = 8
		b.collision_mask = 1 | 2 | 4 | 8 | 16
		b.strength = 7.5 if kind == Breakable.Kind.CRATE else 20.0
		b.mass = 35.0 if kind == Breakable.Kind.CRATE else 60.0
		b.sleeping = false
		b.can_sleep = false
		b.linear_velocity = car.linear_velocity
		items.append(b)
	loaded = items.size()


func clear() -> void:
	for b in items:
		if is_instance_valid(b):
			b.queue_free()
	items.clear()
	loaded = 0
	for w in _walls:
		w.disabled = true
	for r in _rails:
		r.visible = false


## Items still on board / total.
func on_board() -> int:
	var n := 0
	for b in items:
		if not is_instance_valid(b):
			continue
		var local := car.to_local(b.global_position)
		if local.y > floor_y - 0.4 and area.grow(0.3).has_point(Vector2(local.x, local.z)):
			n += 1
	return n


func broken() -> int:
	var n := 0
	for b in items:
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			n += 1
	return n


## Mass-weighted centre of the cargo in car space (for the HUD).
func centre() -> Vector3:
	var m := 0.0
	var c := Vector3.ZERO
	for b in items:
		if is_instance_valid(b):
			c += car.to_local(b.global_position) * b.mass
			m += b.mass
	return c / m if m > 0.0 else Vector3.ZERO
