class_name CrashArt
extends Node3D
const FOLD := preload("res://shaders/crease.gdshader")
var art: RallyCarArt
var car: RallyVehicle
var _seen := 0
var _panels: Array[Dictionary] = []
var _trim := {}
var _debris: Array[RigidBody3D] = []
var _shown := PackedFloat32Array()
var _angle := 0.
var _truck := false
var _scale := 1.


func _ready() -> void:
	car = art.vehicle
	_truck = car.tune.electric and not car.tune.flight_capable
	_shown.resize(13)
	var width := car.tune.body_size.x/3.
	var depth := (2.72 if _truck else 2.295) if car.tune.electric else 2.02
	var trim := RallyArt.material(Color("#22292f"),.53,.48)
	for i in [0,1,2,3,4,5,6,7]:
		if i==3 or i==4:
			var side := -1. if i==3 else 1.
			_trim[i] = RallyArt.box(self,Vector3(side*(car.tune.body_size.x*.5-.006),-.205,.02),Vector3(.048,.055,1.48),trim)
		else:
			var z := -depth if i<3 else (2.94 if _truck else depth)
			_trim[i] = RallyArt.box(self,Vector3((i-(1 if i<3 else 6))*width,-.20 if not _truck else -.195,z),Vector3(width-.012,.081,.16),trim)
	for p: MeshInstance3D in _trim.values():
		p.set_meta("home",p.position)


func _fit() -> void:
	if not _panels.is_empty(): return
	var shell: Node3D = art._glass if car.tune.electric else art
	for obj in shell.find_children("*","MeshInstance3D",true,false):
		var m := obj as MeshInstance3D
		if is_ancestor_of(m) or art._cockpit.is_ancestor_of(m) or not m.mesh: continue
		var wheel := false
		for pivot in art._wheels:
			if pivot.is_ancestor_of(m): wheel = true
		if wheel: continue
		var mat := m.get_active_material(0) as StandardMaterial3D
		if mat==null: continue
		var src := m.mesh
		var dense: Mesh = src
		if car.tune.electric:
			var path := "res://assets/panels/"+("roadster" if car.tune.flight_capable else "cybertruck")+"-"+str(m.name)+".res"
			if ResourceLoader.exists(path):
				dense = load(path)
		elif src is BoxMesh and src.size.length()>.65:
			var block := src.duplicate() as BoxMesh
			block.subdivide_width = int(block.size.x*9)
			block.subdivide_height = int(block.size.y*9)
			block.subdivide_depth = int(block.size.z*9)
			dense = block
		var shader := ShaderMaterial.new()
		shader.shader = FOLD
		var pose := car.global_transform.affine_inverse()*m.global_transform
		shader.set_shader_parameter("to_body",pose)
		shader.set_shader_parameter("glazing",mat==art.window_paint or str(m.name).contains("glass"))
		shader.set_shader_parameter("lamp",mat.emission_enabled)
		shader.set_shader_parameter("pickup",_truck)
		_panels.append({"part":m,"mesh":src,"base":mat,"old":m.material_override,"shader":shader})
		m.mesh = dense
		m.material_override = shader


func _restore() -> void:
	for item in _panels:
		item.part.mesh = item.mesh
		item.part.material_override = item.old
	_panels.clear()


func _process(dt: float) -> void:
	var state := car.impact
	visible = not art._cockpit.visible
	if _seen==0 and state.revision==0: return
	var update := _seen!=state.revision or not is_equal_approx(state.impact_depth,_scale)
	_scale = state.impact_depth
	_seen = state.revision
	var goal := 1.47 if state.tailgate else 0.
	if not is_equal_approx(_angle,goal):
		_angle = move_toward(_angle,goal,dt*4.9)
		update = true
	var points := state.spots.duplicate()
	var bends := state.normals.duplicate()
	var active := false
	for i in 13:
		var d := state.damage[i]
		active = active or d>0
		if not is_equal_approx(_shown[i],d):
			_shown[i] = move_toward(_shown[i],d,dt*700.)
			update = true
		var n := bends[i]
		var t := _shown[i]/maxf(1.,d)
		bends[i] = Vector4(n.x*t,n.y*t,n.z*t,d)
		if i>=9:
			var w := art._wheels[i-9]
			var home := car.mounts[i-9]
			w.position.x = home.x-signf(home.x)*(.113 if d>=80 else 0.)
			w.rotation.z = signf(home.x)*deg_to_rad(7. if d>=80 else (3. if d>=50 else 0.))
			w.scale.y = .82 if d>=80 else 1.
		elif _trim.has(i):
			var piece: MeshInstance3D = _trim[i]
			if state.lost.has(i) and piece.visible:
				_drop(piece,i)
			piece.visible = not state.lost.has(i)
			var home: Vector3 = piece.get_meta("home")
			piece.position = home + Vector3.DOWN*(.068 if d>=50 else 0.)
			piece.rotation.z = -.09 if d>=50 else 0.
	if not active:
		if not _panels.is_empty(): _restore()
		if update:
			for b in _debris:
				if is_instance_valid(b): b.queue_free()
			_debris.clear()
		if not update: return
	else:
		_fit()
	for item in _panels:
		var shader: ShaderMaterial = item.shader
		var mat: StandardMaterial3D = item.base
		if update:
			shader.set_shader_parameter("sites",points)
			shader.set_shader_parameter("response",bends)
			shader.set_shader_parameter("door_angle",_angle)
			shader.set_shader_parameter("depth_scale",state.impact_depth)
		if update or mat==art.body_paint or mat==art.window_paint or mat==art._tail_lamps:
			shader.set_shader_parameter("paint",mat.albedo_color)
			shader.set_shader_parameter("gloss",mat.roughness)
			shader.set_shader_parameter("metal",mat.metallic)
			shader.set_shader_parameter("light_color",mat.emission)
			shader.set_shader_parameter("light_energy",mat.emission_energy_multiplier if mat.emission_enabled else 0.)
	if update:
		for node in art.get_children():
			if node is Light3D:
				var z := (0 if node is SpotLight3D else 5)+(0 if node.position.x<0 else 2)
				node.visible = state.damage[z]<50


func _drop(piece: MeshInstance3D,index: int) -> void:
	while _debris.size()>=6:
		var oldest: RigidBody3D = _debris.pop_front()
		if is_instance_valid(oldest): oldest.queue_free()
	var body := RigidBody3D.new()
	body.mass = 1.7
	body.collision_layer = 0
	body.collision_mask = 1 | 4
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = piece.mesh.get_aabb().size
	shape.shape = box
	body.add_child(shape)
	RallyArt.mesh(body,Vector3.ZERO,piece.mesh,piece.material_override)
	car.get_parent().add_child(body)
	body.global_transform = piece.global_transform
	body.linear_velocity = car.linear_velocity*.56+car.global_basis*Vector3(signf(piece.position.x)*1.8,1.65,signf(piece.position.z)*1.45)
	body.angular_velocity = Vector3(2.1,1.7,float(index)-2.3)
	_debris.append(body)
	body.create_tween().tween_callback(body.queue_free).set_delay(3.)
