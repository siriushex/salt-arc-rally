class_name Winch
extends Node3D
## Front winch. R hooks the nearest anchor in reach (trees, big rocks, posts,
## another vehicle); hold F to reel in, G to pay out; R again unhooks.
## Rope: one-sided spring-damper (no push), force capped by the motor; when
## the load exceeds the motor the drum stalls. A violent jerk snaps the rope.
## Visual: 28 segments, sag from slack and weight, tension straightens it;
## a tree anchor leans towards the pull.

signal message(text: String)

const REACH := 34.0
const SEGMENTS := 28

var car: RallyVehicle
var anchor: Node3D
var anchor_local := Vector3.ZERO
var length := 0.0
var tension := 0.0
var reel := 0.0          # -1 pay out, +1 reel in
var max_force := 40000.0
var stiffness := 90000.0
var damping := 9000.0
var reel_speed := 1.15
var stalled := false
var snapped := false
var _prev_d := 0.0
var _overload := 0.0
var _rope: MultiMesh
var _rope_mi: MultiMeshInstance3D
var _hook_mi: MeshInstance3D
var _lean := 0.0


func _ready() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.018
	cyl.bottom_radius = 0.018
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	_rope = MultiMesh.new()
	_rope.transform_format = MultiMesh.TRANSFORM_3D
	_rope.mesh = cyl
	_rope.instance_count = SEGMENTS
	_rope_mi = MultiMeshInstance3D.new()
	_rope_mi.multimesh = _rope
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#2b2b2b")
	m.metallic = 0.7
	m.roughness = 0.45
	_rope_mi.material_override = m
	_rope_mi.visible = false
	_rope_mi.custom_aabb = AABB(Vector3(-300, -50, -300), Vector3(600, 100, 600))
	add_child(_rope_mi)
	_hook_mi = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.06
	tm.outer_radius = 0.11
	_hook_mi.mesh = tm
	_hook_mi.material_override = Breakable._mat(Color("#d33a2c"))
	_hook_mi.visible = false
	add_child(_hook_mi)
	max_force = clampf(car.mass * 9.81 * 2.6, 26000.0, 70000.0)


func hook_point() -> Vector3:
	return car.global_transform * Vector3(0.0, -0.05, -car.tune.body_size.z * 0.5 - 0.08)


func anchor_point() -> Vector3:
	if anchor is RigidBody3D:
		return anchor.global_transform * anchor_local
	return anchor.get_meta("anchor_point", anchor.global_position)


func attached() -> bool:
	return anchor != null and is_instance_valid(anchor)


func toggle() -> void:
	if attached():
		detach("Трос отцеплен")
		return
	var best: Node3D = null
	var best_score := INF
	var h := hook_point()
	var fwd := -car.global_basis.z
	for node in get_tree().get_nodes_in_group("winch_anchor"):
		var n := node as Node3D
		if n == car or not is_instance_valid(n):
			continue
		var p: Vector3 = n.get_meta("anchor_point", n.global_position) if not n is RigidBody3D else n.global_position
		var d := h.distance_to(p)
		if d > REACH or d < 1.5:
			continue
		var facing := (p - h).normalized().dot(fwd)
		# `hook_bias` (m): a stuck vehicle you came for beats a tree beside it.
		var score := d - facing * 10.0 - float(n.get_meta("hook_bias", 0.0))
		if score < best_score:
			best_score = score
			best = n
	if best == null:
		message.emit("Не за что зацепиться (до %d м)" % int(REACH))
		return
	hook(best)


## Hook a given anchor (nearest-best from `toggle`, or picked by the caller).
func hook(best: Node3D) -> void:
	var h := hook_point()
	anchor = best
	if best is RigidBody3D:
		var front := best.global_transform * Vector3(0.0, 0.0, (best as RallyVehicle).tune.body_size.z * 0.5) if best is RallyVehicle else best.global_position
		anchor_local = best.global_transform.affine_inverse() * front
	length = h.distance_to(anchor_point()) + 0.4
	_prev_d = length
	snapped = false
	_rope_mi.visible = true
	_hook_mi.visible = true
	message.emit("Трос зацеплен · %.0f м · F — тянуть, G — отпустить" % length)
	ProvingAudioBus.play_hit("HOOK", anchor_point(), 3.0)


func detach(text := "") -> void:
	if attached() and anchor.has_meta("crown"):
		(anchor.get_meta("crown") as Node3D).rotation.x = 0.0
		(anchor.get_meta("crown") as Node3D).rotation.z = 0.0
	anchor = null
	tension = 0.0
	stalled = false
	_rope_mi.visible = false
	_hook_mi.visible = false
	if text != "":
		message.emit(text)


func _physics_process(dt: float) -> void:
	if not attached():
		tension = 0.0
		return
	var h := hook_point()
	var a := anchor_point()
	var d := h.distance_to(a)
	var dd := (d - _prev_d) / dt
	_prev_d = d
	stalled = false
	if reel > 0.0:
		if tension < max_force * 0.97:
			length = maxf(1.2, length - reel_speed * reel * dt)
		else:
			stalled = true
	elif reel < 0.0:
		length = minf(REACH + 8.0, length + 1.6 * dt)
	var stretch := d - length
	tension = 0.0
	if stretch > 0.0:
		tension = stiffness * stretch + damping * maxf(dd, 0.0)
	# The drum slips above its rating: the rope pays out instead of pulling harder.
	if tension > max_force:
		var excess := (tension - max_force) / stiffness
		length += minf(excess, 0.6 * dt * 10.0)
		_overload += dt if tension > max_force * 2.6 else -dt
		_overload = maxf(_overload, 0.0)
		tension = max_force
	if _overload > 0.12:
		snapped = true
		detach("Трос лопнул! (рывок)")
		ProvingAudioBus.play_hit("SNAP", h, 12.0)
		return
	if tension > 0.0:
		var dir := (a - h) / maxf(d, 0.01)
		car.apply_force(dir * tension, h - car.global_position)
		if anchor is RigidBody3D:
			var rb := anchor as RigidBody3D
			rb.apply_force(-dir * tension, a - rb.global_position)
	if d > REACH + 12.0:
		detach("Трос отцеплен: слишком далеко")


func _process(_dt: float) -> void:
	if not attached():
		return
	var h := hook_point()
	var a := anchor_point()
	var d := h.distance_to(a)
	var slack := maxf(0.0, length - d)
	var load := clampf(tension / max_force, 0.0, 1.0)
	# Parabolic sag: slack dominates, weight sag shrinks with tension.
	var sag := sqrt(maxf(0.0, 0.375 * d * slack)) + 0.03 * d * (1.0 - load)
	var prev := h
	for i in SEGMENTS:
		var t1 := float(i + 1) / SEGMENTS
		var p := h.lerp(a, t1) + Vector3.DOWN * sag * 4.0 * t1 * (1.0 - t1)
		var mid := (prev + p) * 0.5
		var seg := p - prev
		var y := seg.normalized() if seg.length() > 0.001 else Vector3.UP
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		_rope.set_instance_transform(i, Transform3D(Basis(x, y * seg.length(), z), mid))
		prev = p
	_hook_mi.global_position = a
	# Trees bend towards the pull.
	if anchor.has_meta("crown"):
		var crown := anchor.get_meta("crown") as Node3D
		var pull := (h - a)
		pull.y = 0.0
		pull = pull.normalized()
		_lean = lerpf(_lean, load * 0.07, 0.1)
		crown.rotation.x = pull.z * _lean
		crown.rotation.z = -pull.x * _lean
