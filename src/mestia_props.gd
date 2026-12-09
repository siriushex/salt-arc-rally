class_name MestiaProps
extends MestiaLook
## Offroad step 6 (docs/plans/2026-12-09-offroad-into-mestia.md): things on the
## long road that break, and the rocky climb to the Svan tower.
## Breakables use the Mestia kit art (tools/props_kit.py) on Breakable bodies:
## apple crates at the market stall, mailboxes by the houses, milk churns and a
## wine barrel at the dairy stand, a Svan wattle fence, square bales and a
## scarecrow on the field. A square hit breaks harder than a scrape; lighter
## blows wear a prop down and lean posts away (Breakable.vehicle_hit).
## Extends MestiaLook only for its painted primitives and kit loader.

var props: Array[Breakable] = []
var _art_mat: ShaderMaterial
var _phone := false


func build_props(track: AlpineCourse) -> void:
	c = track
	rng.seed = 20261210
	_phone = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_art_mat = paint()
	_world.begin(Mesh.PRIMITIVE_TRIANGLES)
	_climb_track()
	_commit(_world, true)
	_breakables()


## MestiaLook's per-frame work (focus, birds, dusk) belongs to the village node.
func _process(_dt: float) -> void:
	pass


func _qat(s: float, lateral: float) -> Vector3:
	var p := c.point(s) + Vector2(lateral, 0.)
	return Vector3(p.x, c.height_at(p.x, p.y), p.y)


## Upward-facing quad regardless of the corner order (Godot: clockwise front).
func _flat(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color) -> void:
	if (b - a).cross(d - a).y > 0.:
		_quad(_world, a, e, d, b, col, a + Vector3.DOWN)
	else:
		_quad(_world, a, b, d, e, col, a + Vector3.DOWN)


## ---- Tower climb -------------------------------------------------------------

## Locate-frame point on the climb `along` metres from the road and its heading.
func _climb_pt(along: float) -> Array:
	var ab := c.CLIMB_B - c.CLIMB_A
	if along <= ab.length():
		return [c.CLIMB_A + ab.normalized() * along, ab.normalized()]
	var bc := c.CLIMB_C - c.CLIMB_B
	return [c.CLIMB_B + bc.normalized() * minf(along - ab.length(), bc.length()), bc.normalized()]


func _lp(q: Vector2, lift := .07) -> Vector3:
	return _qat(q.y, q.x) + Vector3.UP * lift


func climb_length() -> float:
	return (c.CLIMB_B - c.CLIMB_A).length() + (c.CLIMB_C - c.CLIMB_B).length()


## Gravel track painted on the crest, darker wheel lanes, slate lips on the
## ledges; boulders line both edges; the pad by the tower gets a cairn.
func _climb_track() -> void:
	var L := climb_length()
	var gravel := Color("#9a8e7c")
	var lane := Color(ROAD).lightened(.06)
	var lip := Color(STONE_DARK).darkened(.08)
	var along := 3.
	while along < L:
		var a1 := minf(along + .7, L)
		var p0: Array = _climb_pt(along)
		var p1: Array = _climb_pt(a1)
		var n0 := Vector2(p0[1].y, -p0[1].x)
		var n1 := Vector2(p1[1].y, -p1[1].x)
		var ph := fposmod(along / 2.8, 1.)
		var ledge := along / L > .6 and along / L < .88 and ph > .68
		var bands := [[-2.3, -1.25, gravel], [-1.25, -.5, lane], [-.5, .5, gravel], [.5, 1.25, lane], [1.25, 2.3, gravel]]
		for b in bands:
			var col: Color = lip if ledge else b[2]
			col = col.lightened(.05 * sin(along * 2.1 + b[0] * 3.))
			_flat(_lp(p0[0] + n0 * b[0]), _lp(p0[0] + n0 * b[1]), _lp(p1[0] + n1 * b[1]), _lp(p1[0] + n1 * b[0]), col)
		along = a1
	# Edge boulders: a kerb of stones, bigger where the spur drops away.
	along = 5.
	while along < L - 1.:
		var p: Array = _climb_pt(along)
		var n := Vector2(p[1].y, -p[1].x)
		for side in [-1., 1.]:
			if rng.randf() < .3:
				continue
			var r := rng.randf_range(.35, .7)
			var q: Vector2 = p[0] + n * side * rng.randf_range(2.9, 3.4)
			var w := _lp(q, -r * .35)
			_boulder(_world, w, r, Color(STONE_DARK).lightened(rng.randf_range(-.08, .06)))
			var sph := SphereShape3D.new()
			sph.radius = r * .8
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			body.set_meta("impact_surface", "rock")
			var cs := CollisionShape3D.new()
			cs.shape = sph
			body.add_child(cs)
			body.position = w + Vector3.UP * r * .25
			add_child(body)
		along += rng.randf_range(1.8, 3.)
	# Pad: a flat gravel circle and a stone cairn with a red ribbon.
	var pad := c.TOWER_PAD
	for i in 16:
		var a0 := TAU * i / 16.
		var a1 := TAU * (i + 1) / 16.
		_flat(_lp(pad), _lp(pad + Vector2(cos(a0), sin(a0)) * 5.6), _lp(pad + Vector2(cos(a1), sin(a1)) * 5.6), _lp(pad), gravel.lightened(.03 * (i % 2)))
	var cairn := _lp(pad + Vector2(-3.4, 3.2), 0.)
	for k in 5:
		_boulder(_world, cairn + Vector3.UP * (k * .32), .5 - k * .08, Color(STONE).darkened(.05 * k))
	_box(_world, cairn + Vector3.UP * 1.65, Vector3(.05, .7, .05), Basis.IDENTITY, Color(WOOD_DARK))
	_box(_world, cairn + Vector3(.12, 1.85, 0), Vector3(.22, .1, .02), Basis.IDENTITY, Color("#c9483a"))


## ---- Breakables --------------------------------------------------------------

func _put(kind: Breakable.Kind, art: String, s: float, lat: float, yaw := 0., lift := 0.) -> Breakable:
	var p := _qat(s, lat)
	var b := Breakable.make(kind, Transform3D(_yaw(s) * Basis(Vector3.UP, yaw), p + Vector3.UP * (lift + .02)))
	b.model_mesh = _kit_mesh(art)
	b.model_mat = _art_mat
	b.name = "%s_%d" % [art, props.size()]
	add_child(b)
	props.append(b)
	return b


## Props already smashed to pieces (a spilled churn still stands).
func broken() -> int:
	var n := 0
	for b in props:
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			n += 1
	return n


## Same as _put but at a locate-frame point given directly (lateral, s).
func _put_q(kind: Breakable.Kind, art: String, q: Vector2, yaw := 0., lift := 0.) -> Breakable:
	return _put(kind, art, q.y, q.x, yaw, lift)


func _breakables() -> void:
	var K := Breakable.Kind
	# Market stall by the start yard: two stacks of apple crates.
	for st in [[-4., 5.4], [-1.6, 5.6]]:
		_put(K.CRATE, "crate", st[0], st[1], .1)
		_put(K.CRATE, "crate", st[0] + .85, st[1], -.05)
		_put(K.CRATE, "crate", st[0] + .42, st[1], .05, .52)
	# Mailboxes at the houses' gates, facing the road.
	for h in [[-46., -13.], [-36., 14.], [-22., -15.], [-12., 15.5], [10., -14.]]:
		_put(K.MAILBOX, "mailbox", h[0] + 2.2, signf(h[1]) * 5.3, PI * .5 if h[1] > 0. else -PI * .5)
	# Dairy stand (the first order is a fridge for the dairy): churns, wine barrels.
	for i in 4:
		_put(K.CAN, "churn", 38. + i * .45, -5.4 - (i % 2) * .35)
	for i in 2:
		_put(K.BARREL, "barrel", 40.4 + i * .7, -5.6, rng.randf_range(0., TAU))
	for i in 3:
		_put(K.BARREL, "barrel", 60. + i * .68, 5.7, rng.randf_range(0., TAU))
	# Svan wattle fence on the right, up to the foot of the tower climb.
	for i in 6:
		_put(K.FENCE, "wattle", 66. + i * 3.02, 6.8, PI * .5)
	# Picnic at the tower pad: crates and a barrel to knock off the edge.
	var pad := c.TOWER_PAD
	_put_q(K.CRATE, "crate", pad + Vector2(2.6, -2.2), .3)
	_put_q(K.CRATE, "crate", pad + Vector2(3.4, -1.5), -.2)
	_put_q(K.BARREL, "barrel", pad + Vector2(2.2, 1.8))
	# Field: square bales by the track, a scarecrow in the wheat.
	if not is_nan(c.field_x(470.)):
		for i in 3:
			_put_q(K.STRAW, "bale_sq", Vector2(c.field_x(470.) - 2.4, 470. + i * 1.05), PI * .5, 0.)
		_put_q(K.STRAW, "bale_sq", Vector2(c.field_x(470.) - 2.4, 470.5), PI * .5, .47)
		for i in 2:
			_put_q(K.STRAW, "bale_sq", Vector2(c.field_x(560.) + 2.5, 560. + i * 1.05), PI * .5)
	_put_q(K.SCARECROW, "scarecrow", Vector2(c.CROP_X.x + 4., 500.))
