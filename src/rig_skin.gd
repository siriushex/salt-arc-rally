class_name RigSkin
extends Node3D
# Скин-модель (Tripo, кости mixamo) повторяет коробочный риг AlpineCrew.person.
# Риг остаётся источником поз и регдолла; его коробки прячутся, кости модели
# каждый кадр поворачиваются вслед за суставами рига.

const MAP := {
	"Hips": "Chest", "Spine": "Chest", "Spine1": "Chest", "Spine2": "Chest",
	"Neck": "Chest/Head", "Head": "Chest/Head",
	"LeftArm": "Chest/Arm1", "LeftForeArm": "Chest/Arm1/Elbow",
	"RightArm": "Chest/Arm-1", "RightForeArm": "Chest/Arm-1/Elbow",
	"LeftUpLeg": "Leg1", "LeftLeg": "Leg1/Knee", "LeftFoot": ".",
	"RightUpLeg": "Leg-1", "RightLeg": "Leg-1/Knee", "RightFoot": ".",
}
# Ось кости рига в покое: руки и ноги вниз, корпус и голова вверх.
const DOWN := ["Arm", "Elbow", "Leg", "Knee"]

var rig: Node3D
var skel: Skeleton3D
var links: Array = []   # [bone, joint, offset Basis]
## Feet stay level with the character's root (on the roof, on the road);
## the ragdoll turns this off so they tumble with the shins.
var flat_feet := true
var hips := -1
var hips_off := Vector3.ZERO   # начало кости Hips в осях сустава Chest


static func dress(person: Node3D, scene: PackedScene, height := -1.0, sign_x := 1.0) -> RigSkin:
	if height <= 0.: height = _rig_height(person)
	var s := RigSkin.new()
	s.name = "Skin"
	person.add_child(s)
	var m := scene.instantiate() as Node3D
	s.add_child(m)
	s.rig = person
	s.skel = m.find_child("*", true, false) as Skeleton3D
	if s.skel == null:
		for n in m.find_children("*", "Skeleton3D", true, false):
			s.skel = n
			break
	repaint(m)
	s._fit(m, height)
	s._bind(sign_x)
	s._hide_boxes()
	return s


const SKIN_SHADER := preload("res://shaders/painterly_skin.gdshader")


## Swap imported StandardMaterial3D for the painterly skin shader (keeps the texture).
static func repaint(root: Node, stroke := .07) -> void:
	var cache := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null: continue
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i)
			if src in cache:
				m.set_surface_override_material(i, cache[src]); continue
			var sm := ShaderMaterial.new()
			sm.shader = SKIN_SHADER
			if src is BaseMaterial3D:
				sm.set_shader_parameter("albedo_tex", (src as BaseMaterial3D).albedo_texture)
				sm.set_shader_parameter("tint", (src as BaseMaterial3D).albedo_color)
			sm.set_shader_parameter("stroke_amt", stroke)
			cache[src] = sm
			m.set_surface_override_material(i, sm)


static func _rig_height(person: Node3D) -> float:
	var top := 0.
	var low := 1e9
	for mi in person.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		top = maxf(top, a.end.y - person.global_position.y)
		low = minf(low, a.position.y - person.global_position.y)
	return top - minf(low, 0.)


func _fit(m: Node3D, height: float) -> void:
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).get_aabb()
		a = (mi as MeshInstance3D).global_transform * a if mi.is_inside_tree() else a
		box = a if first else box.merge(a)
		first = false
	var k := height / maxf(box.size.y, .01)
	m.scale = Vector3.ONE * k
	m.position.y = -box.position.y * k


func _bone(name_tail: String) -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n == name_tail or n.ends_with(":" + name_tail) or n.ends_with("_" + name_tail):
			return i
	return -1


func _rest_dir(path: String) -> Vector3:
	for d in DOWN:
		if path.get_file().begins_with(d): return Vector3.DOWN
	return Vector3.UP


func _bind(sign_x: float) -> void:
	if skel == null: return
	skel.reset_bone_poses()
	var sk := skel.global_transform.basis.orthonormalized()
	for tail in MAP:
		var b := _bone(tail)
		if b < 0: continue
		var j := rig.get_node_or_null(MAP[tail]) as Node3D
		if j == null: continue
		# Направление кости в покое → направление сегмента рига в покое.
		var g: Transform3D = skel.get_bone_global_rest(b)
		var dir := Vector3.UP
		var kids := skel.get_bone_children(b)
		if kids.size() > 0:
			# Trunk bones aim along the spine, not at a leg or a shoulder
			# (child order in the file is not guaranteed).
			var kid: int = kids[0]
			for c in kids:
				var cn := skel.get_bone_name(c)
				if "Spine" in cn or "Neck" in cn or "Head" in cn: kid = c
			var d: Vector3 = skel.get_bone_global_rest(kid).origin - g.origin
			if d.length() > .0001: dir = (sk * d).normalized()
		var want := (j.global_transform.basis.orthonormalized() * _rest_dir(MAP[tail])).normalized()
		var bone_g := sk * g.basis.orthonormalized()
		var fix := Basis(Quaternion(dir, want)) if dir.dot(want) > -.999 else Basis(Vector3.FORWARD, PI)
		if MAP[tail] == ".": fix = Basis()
		var off := j.global_transform.basis.orthonormalized().inverse() * fix * bone_g
		links.append([b, j, off])
	hips = _bone("Hips")
	var chest := rig.get_node_or_null("Chest") as Node3D
	if hips >= 0 and chest:
		var o: Vector3 = skel.global_transform * skel.get_bone_global_rest(hips).origin
		hips_off = chest.global_transform.affine_inverse() * o
	links.sort_custom(func(a, c): return _depth(a[0]) < _depth(c[0]))
	_apply()


func _depth(b: int) -> int:
	var d := 0
	while skel.get_bone_parent(b) >= 0:
		b = skel.get_bone_parent(b)
		d += 1
	return d


func _hide_boxes() -> void:
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		if not is_ancestor_of(mi): (mi as MeshInstance3D).visible = false


func _process(_dt: float) -> void:
	_apply()


func _apply() -> void:
	if skel == null: return
	var sk_inv := skel.global_transform.basis.orthonormalized().inverse()
	var chest := rig.get_node_or_null("Chest") as Node3D
	if hips >= 0 and chest:
		var pos := skel.global_transform.affine_inverse() * (chest.global_transform * hips_off)
		var hp := skel.get_bone_parent(hips)
		if hp >= 0: pos = skel.get_bone_global_pose(hp).affine_inverse() * pos
		skel.set_bone_pose_position(hips, pos)
	for l in links:
		var b: int = l[0]
		var j: Node3D = l[1]
		if not is_instance_valid(j): continue
		if j == rig and not flat_feet:
			skel.set_bone_pose_rotation(b, skel.get_bone_rest(b).basis.get_rotation_quaternion())
			continue
		var want: Basis = sk_inv * (j.global_transform.basis.orthonormalized() * (l[2] as Basis))
		var p := skel.get_bone_parent(b)
		var parent_g := skel.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis()
		skel.set_bone_pose_rotation(b, (parent_g.inverse() * want).get_rotation_quaternion())
