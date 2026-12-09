class_name Breakable
extends RigidBody3D
## Small destructible prop. Light ones are free rigid bodies; posts, saplings,
## glass and mailboxes stand frozen until a hit is strong enough. A hit (from
## the car via vehicle_hit, or a hard knock measured as a velocity jump) above
## `strength` m/s replaces the prop with pooled fragments thrown along the
## impact. Fragments fade after a few seconds; a live cap keeps the cost flat.

signal broke(kind: String, at: Vector3, speed: float)

enum Kind { CRATE, BARREL, CONE, FENCE, SAPLING, GLASS, MAILBOX, BALE, TYRES, CAN, STRAW, SCARECROW }

const LIVE_CAP := 90
static var live_fragments: Array[RigidBody3D] = []
static var broken_count := 0

var kind: Kind = Kind.CRATE
## Uniform size factor applied to visuals and shape (bodies must not be scaled).
var unit := 1.0
var strength := 4.0
var size := Vector3.ONE
var color := Color.WHITE
var mesh_node: Node3D
var _last_v := Vector3.ZERO
var _broken := false
var _shake := 0.0
## Optional art (Mestia kit): replaces the primitive visual, keeps the physics.
var model_mesh: Mesh
var model_mat: Material
## Damage: hits below `strength` wear it down (1 → 0) and lean posts away
## from the blow; only the part of the hit along the contact normal counts
## fully, so a glancing scrape does less than a square hit.
var health := 1.0
var last_impact := 0.0
var _touch_gap := 1.0
var _lean := Vector3.ZERO


static func make(k: Kind, at: Transform3D) -> Breakable:
	var b := Breakable.new()
	b.kind = k
	b.transform = at
	return b


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	set_meta("impact_surface", "prop")
	contact_monitor = false
	var mat := PhysicsMaterial.new()
	mat.friction = 0.7
	mat.bounce = 0.1
	physics_material_override = mat
	match kind:
		Kind.CRATE:
			size = Vector3(0.9, 0.9, 0.9)
			mass = 22.0
			strength = 3.2
			color = Color("#b98a52")
			_box_visual(size, color, true)
		Kind.BARREL:
			size = Vector3(0.62, 0.92, 0.62)
			mass = 45.0
			strength = 9.5
			color = [Color("#c23b2b"), Color("#2b6fb3"), Color("#e2a72e")][randi() % 3]
			_cyl_visual(0.31, 0.92, color)
		Kind.CONE:
			size = Vector3(0.4, 0.75, 0.4)
			mass = 3.0
			strength = 99.0
			color = Color("#ff6a1a")
			_cone_visual()
		Kind.FENCE:
			size = Vector3(3.0, 1.1, 0.12)
			mass = 35.0
			strength = 3.0
			color = Color("#a8875e")
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			_fence_visual()
		Kind.SAPLING:
			size = Vector3(0.22, 4.2, 0.22)
			mass = 60.0
			strength = 4.5
			color = Color("#e8e1d2")
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			_sapling_visual()
		Kind.GLASS:
			size = Vector3(2.4, 2.0, 0.08)
			mass = 40.0
			strength = 2.2
			color = Color(0.7, 0.88, 0.95, 0.35)
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			_glass_visual()
		Kind.MAILBOX:
			size = Vector3(0.45, 1.3, 0.45)
			mass = 18.0
			strength = 3.5
			color = Color("#2f6db5")
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			_mailbox_visual()
		Kind.BALE:
			size = Vector3(1.4, 1.2, 1.2)
			mass = 180.0
			strength = 12.0
			color = Color("#e3c46a")
			_cyl_visual(0.6, 1.4, color, true)
		Kind.TYRES:
			size = Vector3(0.75, 1.2, 0.75)
			mass = 40.0
			strength = 99.0
			color = Color("#1d1f21")
			_tyre_stack_visual()
		Kind.CAN:
			size = Vector3(0.36, 0.62, 0.36)
			mass = 14.0
			strength = 7.0
			color = Color("#f4f1e8")
		Kind.STRAW:
			size = Vector3(1.0, 0.45, 0.5)
			mass = 25.0
			strength = 6.5
			color = Color("#e3c46a")
		Kind.SCARECROW:
			size = Vector3(0.5, 1.9, 0.3)
			mass = 12.0
			strength = 2.6
			color = Color("#4f7a9e")
			freeze = true
			freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	if model_mesh != null:
		if mesh_node != null:
			mesh_node.queue_free()
			mesh_node = null
		mesh_node = Node3D.new()
		add_child(mesh_node)
		var art := MeshInstance3D.new()
		art.mesh = model_mesh
		art.material_override = model_mat
		mesh_node.add_child(art)
		if kind == Kind.BARREL:
			strength = 8.0  # a wooden wine barrel bursts
		elif kind == Kind.CRATE:
			size = Vector3(0.8, 0.5, 0.55)
		elif kind == Kind.MAILBOX:
			size = Vector3(0.42, 1.25, 0.3)
	var cs := CollisionShape3D.new()
	if kind in [Kind.BARREL, Kind.BALE, Kind.CAN]:
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5 if kind != Kind.BALE else 0.6
		c.height = size.y if kind != Kind.BALE else 1.4
		cs.shape = c
		if kind == Kind.BALE:
			cs.rotation = Vector3(0, 0, PI * 0.5)
			cs.position.y = 0.6
		else:
			cs.position.y = size.y * 0.5
	else:
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
	if unit != 1.0:
		if mesh_node != null:
			mesh_node.scale = Vector3.ONE * unit
		cs.position *= unit
		if cs.shape is BoxShape3D:
			(cs.shape as BoxShape3D).size *= unit
		elif cs.shape is CylinderShape3D:
			(cs.shape as CylinderShape3D).radius *= unit
			(cs.shape as CylinderShape3D).height *= unit
		size *= unit
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, size.y * (0.3 if kind == Kind.CONE else 0.5), 0)
	can_sleep = true
	sleeping = true


func _physics_process(dt: float) -> void:
	if _broken:
		return
	# A hard knock from anything (falling, cargo, another prop).
	if not freeze:
		var dv := (linear_velocity - _last_v).length()
		if dv > strength * 1.6 and dv < 60.0:
			shatter(global_position, linear_velocity, dv)
		_last_v = linear_velocity
	_touch_gap += dt
	if _shake > 0.0 and mesh_node != null:
		_shake = maxf(0.0, _shake - dt * 2.5)
		mesh_node.rotation = _lean + Vector3(sin(_shake * 40.0) * _shake * 0.08, 0, cos(_shake * 33.0) * _shake * 0.06)


## Called by OffroadPhysics.body for every car contact.
func vehicle_hit(car: RallyVehicle, p: Vector3, n: Vector3, rel: Vector3) -> void:
	if _broken:
		return
	var hit := impact_of(rel, n)
	var fresh := _touch_gap > 0.25
	_touch_gap = 0.0
	if hit >= strength:
		last_impact = hit
		shatter(p, rel, hit)
		return
	if not fresh:
		return
	# A new blow below the break speed: wear it down, lean posts away.
	last_impact = hit
	if hit > strength * 0.4:
		health -= hit / strength * 0.6
		if freeze:
			var push := Vector3(rel.x, 0, rel.z)
			if push.length() > 0.1:
				var axis := global_basis.inverse() * Vector3.UP.cross(push.normalized())
				_lean += axis * (hit / strength) * 0.22
				_lean = _lean.limit_length(0.45)
		if health <= 0.0:
			shatter(p, rel, hit)
			return
	if freeze and hit > 0.8:
		_shake = minf(1.0, _shake + hit * 0.3)


## Effective blow speed: full along the contact normal, a third of the slide.
static func impact_of(rel: Vector3, n: Vector3) -> float:
	if n.length_squared() < 0.01:
		return rel.length()
	var square := absf(rel.dot(n.normalized()))
	var slide := sqrt(maxf(0.0, rel.length_squared() - square * square))
	return square + slide * 0.35


func shatter(at: Vector3, push: Vector3, speed: float) -> void:
	if _broken:
		return
	_broken = true
	broken_count += 1
	broke.emit(Kind.keys()[kind], at, speed)
	var base := global_transform
	var v := push.limit_length(22.0)
	match kind:
		Kind.CRATE:
			var k := 0.6 if model_mesh != null else 1.0
			for i in 7:
				var plank := Vector3(0.88, 0.12, 0.2) * k if i % 2 == 0 else Vector3(0.12, 0.85, 0.2) * k
				_fragment(base * Vector3(randf_range(-0.3, 0.3), randf_range(0.1, 0.8), randf_range(-0.3, 0.3)) * k, plank, color.darkened(randf() * 0.2), 2.5, v)
			if model_mesh != null:
				# Apples scatter and roll.
				for i in 9:
					_fragment(base * Vector3(randf_range(-0.3, 0.3), 0.45, randf_range(-0.2, 0.2)), Vector3.ONE * 0.11, [Color("#c8352b"), Color("#e8b23a"), Color("#9fbf3e")][i % 3], 0.2, v * 0.8, 6.0, null, true)
		Kind.FENCE when model_mesh != null:
			# Wattle: woven rods spring loose, stakes snap.
			for i in 7:
				_fragment(base * Vector3(randf_range(-0.8, 0.8), 0.15 + i * 0.13, 0), Vector3(randf_range(1.0, 1.6), 0.05, 0.05), Color("#7a5a3a").darkened(randf() * 0.2), 2.0, v * randf_range(0.5, 0.9))
			for i in 3:
				_fragment(base * Vector3(-1.45 + i * 1.45, 0.55, 0), Vector3(0.08, 1.1, 0.08), Color("#8f8579"), 3.0, v * 0.6)
		Kind.FENCE:
			for i in 2:
				_fragment(base * Vector3(0, 0.4 + i * 0.45, 0), Vector3(3.0, 0.14, 0.05), color, 9.0, v * 0.8)
			for i in 3:
				_fragment(base * Vector3(-1.4 + i * 1.4, 0.55, 0), Vector3(0.12, 1.1, 0.12), color.darkened(0.15), 6.0, v * 0.6)
		Kind.SAPLING:
			# The trunk snaps and the whole crown topples away from the car.
			var trunk := _fragment(base * Vector3(0, 2.2, 0), Vector3(0.2, 3.6, 0.2), color, 45.0, v * 0.5, 9.0)
			var crown := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.9
			sphere.height = 1.7
			crown.mesh = sphere
			crown.material_override = _mat(Color("#5f9c3a"))
			crown.position.y = 1.6
			trunk.add_child(crown)
			trunk.angular_velocity = base.basis.y.cross(v.normalized()) * 1.2
			ProvingFx.leaves(self, base.origin + Vector3.UP * 3.0, 26)
		Kind.GLASS:
			for i in 14:
				var s := Vector3(randf_range(0.2, 0.55), randf_range(0.2, 0.5), 0.04)
				_fragment(base * Vector3(randf_range(-1.1, 1.1), randf_range(0.2, 1.9), 0), s, Color(0.8, 0.93, 1.0, 0.55), 1.0, v * randf_range(0.5, 1.1), 3.0)
			ProvingFx.glints(self, at, 30)
		Kind.MAILBOX:
			_fragment(base * Vector3(0, 1.1, 0), Vector3(0.45, 0.35, 0.6), color, 8.0, v * 0.9)
			_fragment(base * Vector3(0, 0.5, 0), Vector3(0.08, 1.0, 0.08), Color("#565656"), 6.0, v * 0.6)
			ProvingFx.paper(self, base.origin + Vector3.UP * 1.1, 14)
		Kind.STRAW:
			# The twine snaps: flakes tumble off and loose straw bursts out.
			for i in 5:
				_fragment(base * Vector3(-0.4 + i * 0.2, 0.25, 0), Vector3(0.18, 0.42, 0.48), color.darkened(randf() * 0.15), 4.0, v * 0.7)
			ProvingFx.chips(self, at + Vector3.UP * 0.3, color, 40)
		Kind.SCARECROW:
			# Snaps at the foot and cartwheels away with the hat.
			var body := _fragment(base * Vector3(0, 1.1, 0), Vector3(0.5, 1.6, 0.3), color, 10.0, v * 0.8, 8.0, model_mesh)
			body.angular_velocity += base.basis.y.cross(v.normalized()) * 3.0
			ProvingFx.chips(self, at + Vector3.UP * 1.2, Color("#e3c46a"), 18)
		Kind.BARREL when model_mesh != null:
			# Wooden wine barrel: staves burst outwards, hoops roll off.
			for i in 8:
				var a := TAU * i / 8.0
				_fragment(base * Vector3(cos(a) * 0.27, 0.46, sin(a) * 0.27), Vector3(0.1, 0.9, 0.04), Color("#a8754a").darkened(randf() * 0.2), 3.0, v * 0.7 + Vector3(cos(a), 0.3, sin(a)) * 3.0)
			ProvingFx.chips(self, at + Vector3.UP * 0.5, Color("#6e1a24"), 40)
		Kind.BARREL, Kind.BALE, Kind.CAN:
			# Too tough to burst — they just keep rolling (a churn spills milk).
			_broken = false
			if kind == Kind.CAN:
				# Spills once, then it is just a dented churn.
				ProvingFx.chips(self, at, Color("#f6f3ea"), 18)
				ProvingAudioBus.play_hit("CAN", at, speed)
				broken_count -= 1
				strength = 999.0
			return
	if kind == Kind.CRATE:
		ProvingFx.chips(self, at, color, 22)
	ProvingAudioBus.play_hit("CRATE" if kind == Kind.BARREL else Kind.keys()[kind], at, speed)
	queue_free()


func _fragment(at: Vector3, s: Vector3, col: Color, m: float, v: Vector3, life := 7.0, art: Mesh = null, round := false) -> RigidBody3D:
	if live_fragments.size() >= LIVE_CAP:
		var old: RigidBody3D = live_fragments.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var f := RigidBody3D.new()
	f.mass = m
	f.collision_layer = 16
	f.collision_mask = 1 | 4 | 16
	var cs := CollisionShape3D.new()
	if round:
		var ball := SphereShape3D.new()
		ball.radius = s.x * 0.5
		cs.shape = ball
	else:
		var box := BoxShape3D.new()
		box.size = s
		cs.shape = box
	f.add_child(cs)
	var mi := MeshInstance3D.new()
	if art != null:
		# The whole prop flies as one piece (its art is based at the foot).
		mi.mesh = art
		mi.material_override = model_mat
		mi.position.y = -s.y * 0.5 - 0.3
	elif round:
		var sm := SphereMesh.new()
		sm.radius = s.x * 0.5
		sm.height = s.x
		sm.radial_segments = 8
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = _mat(col)
	else:
		var bm := BoxMesh.new()
		bm.size = s
		mi.mesh = bm
		mi.material_override = _mat(col)
	f.add_child(mi)
	get_parent().add_child(f)
	f.global_transform = Transform3D(global_basis.rotated(Vector3(randf(), randf(), randf()).normalized(), randf() * 0.6), at)
	f.linear_velocity = v * randf_range(0.55, 1.0) + Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 3.5), randf_range(-1.5, 1.5))
	f.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	live_fragments.append(f)
	var t := f.create_tween()
	t.tween_interval(life)
	t.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.6)
	t.tween_callback(func() -> void:
		live_fragments.erase(f)
		f.queue_free())
	return f


static var _mats := {}


static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.75
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic_specular = 0.9
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


func _add(mesh: Mesh, at: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	if mesh_node == null:
		mesh_node = Node3D.new()
		add_child(mesh_node)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	mi.material_override = _mat(col)
	mesh_node.add_child(mi)
	return mi


func _box_visual(s: Vector3, c: Color, slats := false) -> void:
	var bm := BoxMesh.new()
	bm.size = s
	_add(bm, Vector3(0, s.y * 0.5, 0), c)
	if slats:
		for y in [0.15, 0.45, 0.75]:
			for side in [-1, 1]:
				var b := BoxMesh.new()
				b.size = Vector3(s.x + 0.02, 0.06, 0.02)
				_add(b, Vector3(0, y * s.y, side * (s.z * 0.5 + 0.005)), c.darkened(0.3))
				var b2 := BoxMesh.new()
				b2.size = Vector3(0.02, 0.06, s.z + 0.02)
				_add(b2, Vector3(side * (s.x * 0.5 + 0.005), y * s.y, 0), c.darkened(0.3))


func _cyl_visual(r: float, h: float, c: Color, lying := false) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	if lying:
		_add(cm, Vector3(0, r, 0), c, Vector3(0, 0, PI * 0.5))
		var band := CylinderMesh.new()
		band.top_radius = r + 0.01
		band.bottom_radius = r + 0.01
		band.height = 0.06
		for x in [-0.35, 0.35]:
			_add(band, Vector3(x, r, 0), c.darkened(0.35), Vector3(0, 0, PI * 0.5))
	else:
		_add(cm, Vector3(0, h * 0.5, 0), c)
		for y in [0.25, 0.75]:
			var ring := CylinderMesh.new()
			ring.top_radius = r + 0.012
			ring.bottom_radius = r + 0.012
			ring.height = 0.04
			_add(ring, Vector3(0, h * y, 0), c.darkened(0.3))


func _cone_visual() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.17
	cm.height = 0.7
	_add(cm, Vector3(0, 0.38, 0), color)
	var stripe := CylinderMesh.new()
	stripe.top_radius = 0.1
	stripe.bottom_radius = 0.12
	stripe.height = 0.12
	_add(stripe, Vector3(0, 0.42, 0), Color.WHITE)
	var base := BoxMesh.new()
	base.size = Vector3(0.4, 0.04, 0.4)
	_add(base, Vector3(0, 0.02, 0), Color("#222"))


func _fence_visual() -> void:
	for x in [-1.4, 0.0, 1.4]:
		var post := BoxMesh.new()
		post.size = Vector3(0.12, 1.15, 0.12)
		_add(post, Vector3(x, 0.57, 0), color.darkened(0.15))
	for y in [0.42, 0.88]:
		var rail := BoxMesh.new()
		rail.size = Vector3(3.0, 0.14, 0.05)
		_add(rail, Vector3(0, y, 0.06), color)


func _sapling_visual() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.06
	trunk.bottom_radius = 0.11
	trunk.height = 4.0
	_add(trunk, Vector3(0, 2.0, 0), color)
	for i in 3:
		var s := SphereMesh.new()
		s.radius = 0.75 - i * 0.12
		s.height = s.radius * 1.8
		_add(s, Vector3(randf_range(-0.2, 0.2), 3.2 + i * 0.55, randf_range(-0.2, 0.2)), Color("#6aa83f").darkened(i * 0.08))


func _glass_visual() -> void:
	var g := BoxMesh.new()
	g.size = Vector3(2.4, 2.0, 0.04)
	_add(g, Vector3(0, 1.0, 0), color)
	for x in [-1.22, 1.22]:
		var frame := BoxMesh.new()
		frame.size = Vector3(0.06, 2.1, 0.08)
		_add(frame, Vector3(x, 1.05, 0), Color("#4a5257"))
	var top := BoxMesh.new()
	top.size = Vector3(2.5, 0.06, 0.08)
	_add(top, Vector3(0, 2.05, 0), Color("#4a5257"))


func _mailbox_visual() -> void:
	var post := BoxMesh.new()
	post.size = Vector3(0.08, 1.0, 0.08)
	_add(post, Vector3(0, 0.5, 0), Color("#565656"))
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.34, 0.58)
	_add(box, Vector3(0, 1.12, 0), color)
	var flag := BoxMesh.new()
	flag.size = Vector3(0.02, 0.2, 0.08)
	_add(flag, Vector3(0.22, 1.25, 0.15), Color("#d8342a"))


func _tyre_stack_visual() -> void:
	for i in 4:
		var t := TorusMesh.new()
		t.inner_radius = 0.18
		t.outer_radius = 0.37
		_add(t, Vector3(0, 0.15 + i * 0.29, 0), color)
