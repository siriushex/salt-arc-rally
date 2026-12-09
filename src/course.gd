class_name RallyCourse
extends RefCounted

enum Surface { SAND, WET_SAND, WATER, ASPHALT, GRASS, DIRT, MUD, CORN, SNOW }

const COAST_GATES: Array[Vector2] = [
	Vector2(-76, 44), Vector2(-40, 35), Vector2(-8, 9), Vector2(30, -29),
	Vector2(76, -44), Vector2(107, -13), Vector2(76, 33), Vector2(38, 56),
	Vector2(-12, 64), Vector2(-62, 59),
]
const DOCK_GATES: Array[Vector2] = [
	Vector2(-42, 18), Vector2(-42, -13), Vector2(-25, -28), Vector2(18, -28),
	Vector2(43, -18), Vector2(43, 16), Vector2(16, 29), Vector2(-15, 29),
	Vector2(-32, 24),
]

# A bounded sand memory shared by both cars. A fresh pass packs grains in
# 40 cm cells. Repeated passes have less sink and less rolling resistance.
const TRACK_MEMORY := 8192
var _packed: Dictionary[Vector2i,float] = {}
var _history: Array[Vector2i] = []
var _cursor := 0
var city := false
var night: bool
var gates: Array[Vector2]
var gate_width: float
var title: String
var key: String
var bounds: Rect2


func _init(is_night: bool = false, in_city: bool = false) -> void:
	city = in_city
	if city:
		night = false
		title = "Майами  ·  Флорида"
		key = "miami"
		bounds = Miami.BOUNDS
		gates = [Vector2(-120,-12), Vector2(120,-12)]
		return
	night = is_night
	gates = DOCK_GATES if night else COAST_GATES
	gate_width = 10.0 if night else 13.0
	title = "Ночной терминал" if night else "Солёный берег"
	key = "dock" if night else "coast"
	bounds = Rect2(-57, -38, 114, 81) if night else Rect2(-153, -87, 306, 195)


static func shore_z(x: float) -> float:
	return -67.0 + 5.2 * sin(x * 0.045) + 2.4 * cos(x * 0.092)


func height_at(x: float, z: float) -> float:
	if night:
		return 0.038 * sin(x * 0.14) + 0.028 * cos(z * 0.16)

	if city:
		return Miami.height(x,z,shore_z(x))
	var inland: float = z - shore_z(x)
	var dunes: float = 1.52 + 0.43 * sin(x * 0.062 + z * 0.033)
	dunes += 0.51 * cos(z * 0.077 - x * 0.038)
	dunes += _dune(x, z, Vector2(4, -5), Vector2(23, 16), 2.9)
	dunes += _dune(x, z, Vector2(89, 15), Vector2(16, 23), 3.8)
	dunes += _dune(x, z, Vector2(-102, 5), Vector2(22, 38), 8.3)
	dunes += _dune(x, z, Vector2(-22, 94), Vector2(56, 23), 11.6)
	dunes += _dune(x, z, Vector2(119, 89), Vector2(36, 27), 10.4)
	dunes += _dune(x, z, Vector2(145, -23), Vector2(24, 38), 8.5)
	dunes += _dune(x, z, Vector2(34, 24), Vector2(18, 12), 2.3)
	return lerpf(inland * 0.094, dunes, smoothstep(3.0, 23.0, inland))


func surface_at(point: Vector3) -> Surface:
	if night:
		return Surface.ASPHALT
	if city and point.z >= -30.0:
		var p := Vector2(point.x,point.z)
		if Miami.urban_distance(p) <= 5.6:
			return Surface.ASPHALT
		if Miami.trail_distance(p) <= 4.1:
			return Surface.MUD if Miami.mud(p) > 0.39 else Surface.DIRT
		return Surface.CORN if Miami.is_corn(p) else Surface.GRASS
	var distance: float = point.z - shore_z(point.x)
	if distance < 0.0:
		return Surface.WATER
	return Surface.WET_SAND if distance < 5.2 else Surface.SAND


func gate_direction(index: int) -> Vector2:
	var before: Vector2 = gates[maxi(index - 1, 0)]
	var after: Vector2 = gates[mini(index + 1, gates.size() - 1)]
	return (after - before).normalized()


func gate_transform(index: int, offset: float = 0.0) -> Transform3D:
	var direction: Vector2 = gate_direction(index)
	var point: Vector2 = gates[index] + direction * offset
	var origin := Vector3(point.x, height_at(point.x, point.y) + 0.79, point.y)
	return Transform3D(Basis.looking_at(Vector3(direction.x, 0, direction.y)), origin)


func crosses_gate(index: int, from: Vector3, to: Vector3) -> bool:
	var direction: Vector2 = gate_direction(index)
	var a: Vector2 = Vector2(from.x, from.z) - gates[index]
	var b: Vector2 = Vector2(to.x, to.z) - gates[index]
	var behind: float = a.dot(direction)
	var ahead: float = b.dot(direction)
	if behind >= 0.0 or ahead < 0.0 or behind == ahead:
		return false
	var crossing: float = behind / (behind - ahead)
	var across: float = a.lerp(b, crossing).dot(Vector2(-direction.y, direction.x))
	var height: float = lerpf(from.y, to.y, crossing)
	var gate_height: float = height_at(gates[index].x, gates[index].y)
	return absf(across) <= gate_width * 0.5 and height < gate_height + 7.0


func should_recover(point: Vector3) -> bool:
	if not bounds.has_point(Vector2(point.x, point.z)) or point.y < -10.0:
		return true
	return not night and point.z < shore_z(point.x) - 7.0 and point.y < 0.7


static func _dune(
	x: float, z: float, center: Vector2, width: Vector2, height: float
) -> float:
	var offset: Vector2 = (Vector2(x, z) - center) / width
	return height * exp(-offset.length_squared())

func compaction(cell: Vector2i,work: float) -> float:
	var before := _packed.get(cell,0.0) as float
	if work>0.0:
		if not _packed.has(cell):
			if _history.size()>=TRACK_MEMORY:
				_packed.erase(_history[_cursor])
				_history[_cursor]=cell
				_cursor=(_cursor+1)%TRACK_MEMORY
			else:
				_history.append(cell)
		_packed[cell]=minf(1.0,before+work*(1.0-before))
	return before


# --- Off-road world hooks (OffroadPhysics). Defaults: firm, dry ground. ---
var ruts: RutMap
var crush: CrushMap


## Soft soil depth a tyre can sink into (m); 0 on firm ground.
func mud_depth(_x: float, _z: float) -> float:
	return 0.0


## Water surface height at (x, z), or -INF where there is no water.
func water_level(_x: float, _z: float) -> float:
	return -INF


func water_depth(x: float, z: float) -> float:
	var level := water_level(x, z)
	if level == -INF:
		return 0.0
	return maxf(0.0, level - height_at(x, z))


## Current velocity of the water (m/s).
func flow_at(_x: float, _z: float) -> Vector3:
	return Vector3.ZERO


## Surface of a raised solid (ramp, rock) under the point, or -1.
func pad_surface(_point: Vector3) -> int:
	return -1
