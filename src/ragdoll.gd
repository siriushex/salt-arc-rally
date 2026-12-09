class_name Ragdoll
extends Node3D
## Ragdoll for the block characters of AlpineCrew.person (no skeleton): every
## joint node (Chest, Head, Arm±1, Elbow, Leg±1) becomes a rigid body carrying
## its own boxes, linked by Jolt joints with human-ish limits (cone-twist at
## neck, shoulders and hips, a hinge at the elbow). The pelvis is the root
## person node itself, merged with the chest so the body has a spine.
## After it settles the boxes go back to the rig and the character gets up
## (game-creator: animation-physics — active ragdoll is out of budget on
## phones, so: full ragdoll on impact, then a short get-up blend).
##
## Usage: var r := Ragdoll.knock(person, velocity, spin); await r.settled.
signal settled(where: Transform3D)

const LAYER := 64
## World (1), car (2), props (4) and the roof load (16): he bounces off the
## load, the roof and the road.
const MASK := 1|2|4|16
const PARTS := ["Chest","Chest/Head","Chest/Arm-1","Chest/Arm1","Chest/Arm-1/Elbow","Chest/Arm1/Elbow","Leg-1","Leg1"]
## [parent part, child part, joint kind, swing deg, twist deg]
const LINKS := [
	["Chest","Chest/Head","cone",35.,30.],
	["Chest","Chest/Arm-1","cone",80.,40.],
	["Chest","Chest/Arm1","cone",80.,40.],
	["Chest/Arm-1","Chest/Arm-1/Elbow","hinge",0.,0.],
	["Chest/Arm1","Chest/Arm1/Elbow","hinge",0.,0.],
	["Chest","Leg-1","cone",55.,20.],
	["Chest","Leg1","cone",55.,20.],
]
## Mass split of a ~60 kg person.
const MASS := {"Chest":30.,"Chest/Head":5.,"Chest/Arm-1":3.,"Chest/Arm1":3.,"Chest/Arm-1/Elbow":2.,"Chest/Arm1/Elbow":2.,"Leg-1":7.5,"Leg1":7.5}

var person: Node3D
var bodies := {}
## Box meshes moved into the bodies: [mesh, old parent, old local transform].
var _moved: Array = []
var _rig_pose := {}
var _still := 0.
var _clock := 0.
var _done := false
## Settle when slower than this for 0.45 s, or give up after max_time.
var max_time := 3.2


static func knock(who: Node3D,velocity: Vector3,spin := Vector3.ZERO) -> Ragdoll:
	var r := Ragdoll.new()
	who.get_parent().add_child(r)
	r._build(who,velocity,spin)
	return r


func _build(who: Node3D,velocity: Vector3,spin: Vector3) -> void:
	person=who
	for path in PARTS:
		var node := person.get_node(path) as Node3D
		_rig_pose[path]=node.transform
	# The root (legs' parent) has no boxes of its own; the chest carries the hips.
	for path in PARTS:
		var node := person.get_node(path) as Node3D
		var b := RigidBody3D.new()
		b.name=path.replace("/","_")
		b.mass=MASS[path]
		b.collision_layer=LAYER
		b.collision_mask=MASK
		b.linear_damp=.05
		b.angular_damp=.8
		b.continuous_cd=true
		var pm := PhysicsMaterial.new()
		pm.friction=.9
		pm.bounce=.12
		b.physics_material_override=pm
		add_child(b)
		b.global_transform=node.global_transform
		var box := AABB()
		var first := true
		for child in node.get_children():
			if child is MeshInstance3D:
				var m := child as MeshInstance3D
				var aabb := m.transform*m.get_aabb()
				box=aabb if first else box.merge(aabb)
				first=false
				_moved.append([m,node,m.transform])
				var g := m.global_transform
				node.remove_child(m)
				b.add_child(m)
				m.global_transform=g
		if path=="Chest":
			# Hips: extend the trunk shape down to the leg sockets.
			box=box.merge(AABB(Vector3(-.2,-.12,-.18),Vector3(.4,.12,.36)))
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size=(box.size*.92).max(Vector3.ONE*.06)
		shape.shape=bs
		shape.position=box.get_center()
		b.add_child(shape)
		b.linear_velocity=velocity
		b.angular_velocity=spin
		bodies[path]=b
	for L in LINKS:
		var a: RigidBody3D=bodies[L[0]]
		var c: RigidBody3D=bodies[L[1]]
		var j: Joint3D
		if L[2]=="hinge":
			var h := HingeJoint3D.new()
			h.set_flag(HingeJoint3D.FLAG_USE_LIMIT,true)
			h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER,deg_to_rad(-110.))
			h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER,deg_to_rad(110.))
			j=h
		else:
			var ct := ConeTwistJoint3D.new()
			ct.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN,deg_to_rad(L[3]))
			ct.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN,deg_to_rad(L[4]))
			j=ct
		add_child(j)
		# Joint frame at the child's pivot. Cone-twist: X runs along the bone
		# (limbs hang down, the head points up). Hinge: Z = the elbow's X.
		var frame := Basis(Vector3.UP,PI*.5)
		if L[2]!="hinge": frame=Basis(Vector3.BACK,PI*.5 if L[1].ends_with("Head") else -PI*.5)
		j.global_transform=Transform3D(c.global_basis*frame,c.global_position)
		j.node_a=j.get_path_to(a)
		j.node_b=j.get_path_to(c)
		j.exclude_nodes_from_collision=true
	# Parts of one body never collide with each other.
	for x in bodies.values():
		for y in bodies.values():
			if x!=y: (x as RigidBody3D).add_collision_exception_with(y)
	# With a skinned model (RigSkin) the person stays visible and its joints
	# follow the bodies, so the skeleton plays the fall.
	var skin := person.get_node_or_null("Skin")
	if skin == null: person.hide()
	else: skin.set("flat_feet",false)


func _process(_dt: float) -> void:
	if _done or bodies.is_empty() or person.get_node_or_null("Skin") == null: return
	for path in PARTS:
		(person.get_node(path) as Node3D).global_transform=(bodies[path] as RigidBody3D).global_transform


func _physics_process(dt: float) -> void:
	if _done or bodies.is_empty(): return
	_clock+=dt
	var chest: RigidBody3D=bodies["Chest"]
	if chest.linear_velocity.length()<.35 and chest.angular_velocity.length()<1.2: _still+=dt
	else: _still=0.
	if (_still>.45 and _clock>.6) or _clock>max_time: _finish()


## Hand the boxes back, put the character where the chest came to rest,
## upright and facing the way the body was lying, then free the bodies.
func _finish() -> void:
	_done=true
	var chest: RigidBody3D=bodies["Chest"]
	var flat := chest.global_basis.y
	flat.y=0.
	if flat.length()<.05: flat=-chest.global_basis.z
	flat=flat.normalized()
	var where := Transform3D(Basis.looking_at(flat),chest.global_position)
	for item in _moved:
		var m: MeshInstance3D=item[0]
		var parent: Node3D=item[1]
		m.get_parent().remove_child(m)
		parent.add_child(m)
		m.transform=item[2]
	for path in PARTS:
		(person.get_node(path) as Node3D).transform=_rig_pose[path]
	person.show()
	if person.get_node_or_null("Skin"): person.get_node("Skin").set("flat_feet",true)
	settled.emit(where)
	queue_free()


## Where the chest is now (for the camera and the speech pop).
func centre() -> Vector3:
	if bodies.is_empty(): return global_position
	return (bodies["Chest"] as RigidBody3D).global_position
