class_name ProvingCourse
extends RallyCourse
## Off-road proving ground, 300 × 300 m. Zones (x right, z towards the viewer):
## start pad (0,0), mud basin (-70,-30), river with a ford (z≈-108), lake (88,-78),
## rock garden (62,14), hills (0,60…120), jumps (-80,40…100), fields (70,40…120),
## destruction alley (0,-36…-80). Ramps and hills are separate convex bodies;
## this class owns the base terrain, its surfaces, water and soft mud.

const SIZE := 300.0
const HALF := 150.0
const MUD_C := Vector2(-70, -30)
const MUD_R := Vector2(30, 22)
const PIT_C := Vector2(-80, -36)
const RIVER_Z := -108.0
const LAKE_C := Vector2(88, -78)
const LAKE_R := 34.0
const RIVER_LEVEL := -0.35
const LAKE_LEVEL := -0.45
const ROCKS := Rect2(44, -6, 40, 38)
const FIELD := Rect2(36, 40, 76, 80)
const HILLS := Rect2(-34, 46, 68, 86)
const JUMPS := Rect2(-118, 30, 64, 84)
const ALLEY := Rect2(-24, -84, 48, 50)
const CAMBER := Rect2(-52, 44, 14, 80)

## Zone teleports: name, position, heading (direction of travel on the xz plane).
const ZONES := [
	["Старт", Vector2(0, 8), Vector2(0, -1)],
	["Грязь", Vector2(-40, -26), Vector2(-1, 0)],
	["Брод", Vector2(0, -88), Vector2(0, -1)],
	["Озеро", Vector2(54, -66), Vector2(1, -0.2)],
	["Камни", Vector2(40, 12), Vector2(1, 0)],
	["Подъёмы", Vector2(-6, 30), Vector2(0, 1)],
	["Трамплины", Vector2(-86, 22), Vector2(0, 1)],
	["Поле", Vector2(30, 52), Vector2(1, 0.25)],
	["Разрушения", Vector2(0, -26), Vector2(0, -1)],
]

## Extra solid surfaces placed by the ground builder (ramps, hill lanes).
## Each: [Rect2 footprint, yaw, Surface]. Checked before the base terrain.
var pads: Array = []
var time := 0.0


func _init() -> void:
	night = false
	city = false
	title = "Полигон"
	key = "proving"
	bounds = Rect2(-HALF + 2, -HALF + 2, SIZE - 4, SIZE - 4)
	gates = []
	gate_width = 10.0
	ruts = RutMap.new(Rect2(MUD_C.x - MUD_R.x - 4, MUD_C.y - MUD_R.y - 4, (MUD_R.x + 4) * 2, (MUD_R.y + 4) * 2), 0.25)
	crush = CrushMap.new(FIELD, 0.4)


static func _river_mid(x: float) -> float:
	return RIVER_Z + 5.0 * sin(x * 0.035) + 2.0 * sin(x * 0.11)


## Depth of the river bed below the bank. The ford in the middle is shallow.
static func _river_cut(x: float, z: float) -> float:
	var d := absf(z - _river_mid(x))
	var ford := 1.0 - smoothstep(10.0, 22.0, absf(x))
	var deep := lerpf(1.65, 0.78, ford)
	return deep * (1.0 - smoothstep(4.5, 11.0, d)) + 0.25 * (1.0 - smoothstep(11.0, 15.0, d))


static func _lake_cut(x: float, z: float) -> float:
	var q := Vector2(x, z) - LAKE_C
	# Gentle beach on the west side, steeper rocky bank to the east.
	var r := q.length() / (LAKE_R * (1.0 + 0.12 * sin(atan2(q.y, q.x) * 3.0)))
	var east := smoothstep(-0.2, 0.8, q.normalized().x) if q.length() > 0.1 else 0.0
	var shore := lerpf(0.55, 0.92, east)
	return 3.4 * (1.0 - smoothstep(0.15, 1.0, r)) * (0.4 + 0.6 * (1.0 - smoothstep(shore - 0.4, 1.0, r))) \
		+ 0.6 * (1.0 - smoothstep(0.85, 1.12, r))


static func _mud_bowl(x: float, z: float) -> float:
	var q := (Vector2(x, z) - MUD_C) / MUD_R
	return 1.0 - smoothstep(0.55, 1.0, q.length())


static func base_height(x: float, z: float) -> float:
	var h := 0.35 * sin(x * 0.031 + 0.4) * cos(z * 0.027) + 0.22 * sin(x * 0.071 + z * 0.05)
	h += 1.6 * smoothstep(110.0, 150.0, maxf(absf(x), absf(z)))
	# Start pad and the alley are flat.
	var pad := 1.0 - smoothstep(20.0, 30.0, maxf(absf(x), absf(z)))
	pad = maxf(pad, 1.0 - smoothstep(0.0, 6.0, _rect_distance(Vector2(x, z), ALLEY)))
	pad = maxf(pad, 1.0 - smoothstep(0.0, 6.0, _rect_distance(Vector2(x, z), HILLS)))
	pad = maxf(pad, 1.0 - smoothstep(0.0, 6.0, _rect_distance(Vector2(x, z), JUMPS)))
	pad = maxf(pad, 1.0 - smoothstep(0.0, 4.0, _rect_distance(Vector2(x, z), CAMBER)))
	h = lerpf(h, 0.0, pad)
	h -= 0.55 * _mud_bowl(x, z)
	h -= _river_cut(x, z)
	h -= _lake_cut(x, z)
	# Rock garden: lumpy ground between the boulders.
	var rocky := 1.0 - smoothstep(0.0, 6.0, _rect_distance(Vector2(x, z), ROCKS))
	h += rocky * (0.36 * sin(x * 0.9) * sin(z * 0.77) + 0.12 * sin(x * 1.3 + z * 1.1))
	# Whoops: a run of rhythmic bumps west of the jumps.
	if x > -140.0 and x < -124.0 and z > 20.0 and z < 110.0:
		h += 0.45 * (0.5 + 0.5 * sin(z * TAU / 6.0)) * smoothstep(-140.0, -137.0, x) * (1.0 - smoothstep(-127.0, -124.0, x))
	return h


func height_at(x: float, z: float) -> float:
	return base_height(x, z)


static func _rect_distance(p: Vector2, r: Rect2) -> float:
	var d := Vector2(maxf(r.position.x - p.x, p.x - r.end.x), maxf(r.position.y - p.y, p.y - r.end.y))
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


## Soft layer thickness (m). Wheels sink into it; ruts are dug inside it.
func mud_depth(x: float, z: float) -> float:
	var bowl := _mud_bowl(x, z)
	if bowl <= 0.0:
		return 0.0
	var pit := 1.0 - smoothstep(3.0, 10.0, Vector2(x, z).distance_to(PIT_C))
	var lumps := 0.06 * sin(x * 0.6) * cos(z * 0.45)
	return bowl * (0.22 + lumps) + pit * 0.66


func water_level(x: float, z: float) -> float:
	if Vector2(x, z).distance_to(LAKE_C) < LAKE_R * 1.35:
		return LAKE_LEVEL
	if absf(z - _river_mid(x)) < 18.0:
		return RIVER_LEVEL
	return -INF


## Water depth above the bed at (x, z); 0 on dry land.
func water_depth(x: float, z: float) -> float:
	var level := water_level(x, z)
	if level == -INF:
		return 0.0
	return maxf(0.0, level - base_height(x, z))


func flow_at(x: float, z: float) -> Vector3:
	if absf(z - _river_mid(x)) > 16.0 or Vector2(x, z).distance_to(LAKE_C) < LAKE_R * 1.3:
		return Vector3.ZERO
	var depth := water_depth(x, z)
	# Faster in the deep channel, slower over the ford.
	var along := Vector3(1.0, 0.0, 5.0 * 0.035 * cos(x * 0.035) + 2.0 * 0.11 * cos(x * 0.11)).normalized()
	return along * clampf(depth * 1.6, 0.0, 2.4)


func pad_surface(point: Vector3) -> int:
	for pad in pads:
		var local := Vector2(point.x, point.z) - (pad[0] as Rect2).get_center()
		local = local.rotated(-float(pad[1]))
		var half := (pad[0] as Rect2).size * 0.5
		if absf(local.x) <= half.x and absf(local.y) <= half.y and point.y > base_height(point.x, point.z) + 0.12:
			return int(pad[2])
	return -1


func surface_at(point: Vector3) -> Surface:
	var raised := pad_surface(point)
	if raised >= 0:
		return raised as Surface
	var x := point.x
	var z := point.z
	if water_depth(x, z) > 0.04:
		return Surface.WATER
	if mud_depth(x, z) > 0.05:
		return Surface.MUD
	var p := Vector2(x, z)
	var wet := water_level(x, z)
	if wet != -INF and base_height(x, z) < wet + 0.5:
		return Surface.WET_SAND
	if maxf(absf(x), absf(z)) < 24.0 or ALLEY.grow(2.0).has_point(p):
		return Surface.ASPHALT
	if ROCKS.has_point(p):
		return Surface.DIRT
	if FIELD.has_point(p):
		return Surface.CORN if crush.standing(x, z) > 0.35 else Surface.GRASS
	if JUMPS.has_point(p) or (x < -120.0 and z > 16.0 and z < 114.0):
		return Surface.DIRT
	return Surface.GRASS


func should_recover(point: Vector3) -> bool:
	return not bounds.has_point(Vector2(point.x, point.z)) or point.y < base_height(point.x, point.z) - 6.0


func zone_pose(index: int) -> Transform3D:
	var z: Array = ZONES[index]
	var p: Vector2 = z[1]
	var dir: Vector2 = (z[2] as Vector2).normalized()
	return Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y)), Vector3(p.x, base_height(p.x, p.y) + 0.8, p.y))
