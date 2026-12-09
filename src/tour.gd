class_name RallyTour
extends RefCounted
## A run observes real interactions, gate crossings and ground contacts. Only a
## change of discipline creates a new stage. The eight moves use one vehicle.
const BEACH := 8
const WOODS := 9
const FARM := 10
const MUD := 11
const COAST := 12
const DOCK := 13
const FLIGHT := 14
const COUNT := 15
const SPECIAL := ["Пляж Майами", "Лесной серпантин", "Кукурузное поле", "Грязевая колея",
	"Солёный берег", "Ночной терминал", "Полёт над пляжем"]
const DESCRIPTIONS := [
	"Дюны и рыхлый песок", "Повороты между соснами", "Через высокие стебли",
	"Ямы и мокрый грунт", "10 ворот на песке", "9 ворот на мокром асфальте",
	"Взлёт, проход над песком и посадка"
]
# Street centre lines, with corners approached from the previous delivery.
const ROADS := [
	[Vector2(-120,-16),Vector2(-80,-16),Vector2(-80,48),Vector2(40,48)],
	[Vector2(40,48),Vector2(80,48),Vector2(80,112),Vector2(120,112)],
	[Vector2(120,112),Vector2(160,112),Vector2(160,240),Vector2(80,240)],
	[Vector2(80,240),Vector2(0,240),Vector2(0,176),Vector2(-80,176)],
	[Vector2(-80,176),Vector2(-160,176),Vector2(-160,48),Vector2(-120,48)],
	[Vector2(-120,48),Vector2(0,48),Vector2(0,-16),Vector2(120,-16)],
	[Vector2(120,-16),Vector2(160,-16),Vector2(160,112),Vector2(-40,112)],
	[Vector2(-40,112),Vector2(-160,112),Vector2(-160,-16),Vector2(-120,-16)]
]

var active := false
var automatic := false
var whole := false
var first := 0
var index := 0
var done := false
var failure := ""
var results: Array[Dictionary] = []
var seconds := 0.0
var distance := 0.0
var cash := 0
var summit := 0.0
var points := PackedVector2Array()
var waypoint := 0
var objective := ""
var marker: Node3D
var controls := Vector3.ZERO
var hold := false
var _previous := Vector2.ZERO
var stage_time := 0.0
var _metres := 0.0
var _wait := 0.0
var _complete := false
var _last_recovery := 0
var _air_pass := false
var _stopped := 0.0
var _piloting_time := 0.0
var _cargo_loaded := false


static func title(i: int) -> String:
	return Miami.STREETS[i] if i < BEACH else SPECIAL[i-BEACH]


static func description(i: int) -> String:
	if i < BEACH:
		return "%s  →  %s" % [MovingJobs.NAMES[i],Miami.STREETS[(i+1)%BEACH]]
	return DESCRIPTIONS[i-BEACH]


static func route(i: int) -> PackedVector2Array:
	var path := PackedVector2Array()
	if i < BEACH:
		return PackedVector2Array(ROADS[i])
	match i:
		BEACH:
			path = PackedVector2Array([Vector2(-122,-41),Vector2(-95,-42),Vector2(-65,-40),Vector2(-37,-43)])
		WOODS:
			for z in range(112,175,6):
				path.append(Vector2(-80.+18.*sin((z-112.)*.076),z))
		FARM:
			path = PackedVector2Array([Vector2(9,148),Vector2(37,147),Vector2(65,152),Vector2(97,150),Vector2(128,147),Vector2(150,148)])
		MUD:
			path = PackedVector2Array([Vector2(-160,239),Vector2(-160,211),Vector2(-160,176),Vector2(-160,143),Vector2(-160,119)])
		COAST:
			path = PackedVector2Array(RallyCourse.COAST_GATES)
		DOCK:
			path = PackedVector2Array(RallyCourse.DOCK_GATES)
		FLIGHT:
			path = PackedVector2Array([Vector2(0,-42),Vector2(42,-42),Vector2(73,-42)])
	return path


func begin(game: SaltArcRally, start: int, all: bool, demo: bool) -> void:
	active = true
	whole = all
	automatic = demo
	first = 0 if whole else start
	index = first
	_enter(game,true)


func _enter(game: SaltArcRally, fresh: bool) -> void:
	stage_time = 0.
	_metres = 0.
	_piloting_time = 0.
	_stopped = 0.
	_complete = false
	_wait = .85
	_cargo_loaded = false
	waypoint = 1
	points = route(index)
	objective = title(index)
	if fresh or index >= BEACH:
		game.vehicle_index = 1 if index == FLIGHT else (0 if index in [COAST,DOCK] else 2)
		game._load_course(index == DOCK, index not in [COAST,DOCK])
		if index < BEACH:
			game.moving.order_offset = index
			game.moving.refresh()
		elif index not in [COAST,DOCK]:
			game.moving.hide()
			game.moving.set_process(false)
			game.moving.set_physics_process(false)
			_make_marker(game)
	_previous = _pos(game.car)
	_last_recovery = game.recoveries
	game._notice("Этап %02d   /   %s" % [index+1,title(index)] if whole else title(index))


func pose(course: RallyCourse, p: Vector2, dir: Vector2) -> Transform3D:
	var at := Vector3(p.x,course.height_at(p.x,p.y)+.84,p.y)
	return Transform3D(Basis.looking_at(Vector3(dir.x,0,dir.y).normalized()),at)


func _make_marker(game: SaltArcRally) -> void:
	marker = Node3D.new()
	game._stage.add_child(marker)
	var paint := RallyArt.luminous(Color("#59ffcb"),1.65)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.35
	ring.outer_radius = 3.63
	RallyArt.mesh(marker,Vector3(0,.19,0),ring,paint)
	RallyArt.cylinder(marker,Vector3(0,2.8,0),.075,5.6,paint)
	_move_marker(game)


func _move_marker(game: SaltArcRally) -> void:
	var point := points[waypoint]
	marker.position = Vector3(point.x,game.course.height_at(point.x,point.y),point.y)


func _pos(car: RallyVehicle) -> Vector2:
	return Vector2(car.position.x,car.position.z)


func tick(game: SaltArcRally,dt: float) -> void:
	controls = Vector3.ZERO
	hold = false
	if done:
		return
	if _complete:
		hold = true
		_wait -= dt
		if _wait <= 0.:
			if not whole or index == FLIGHT:
				done = true
			else:
				index += 1
				_enter(game,false)
		return
	var pos := _pos(game.car)
	if _last_recovery == game.recoveries:
		var step := pos.distance_to(_previous)
		_metres += step
		distance += step
	else:
		_last_recovery = game.recoveries
		if automatic:
			fail("Автопилоту потребовался возврат на дорогу")
			return
	_previous = pos
	stage_time += dt
	seconds += dt
	_wait = maxf(0.,_wait-dt)
	if automatic:
		_piloting_time += dt
		if _piloting_time > 105.:
			fail("Превышено время этапа")
			return
		if _wait > 0. and not (index < BEACH and game.moving.jobs > results.size()):
			hold = true
			return
	if index < BEACH:
		_delivery(game,pos)
	elif index in [COAST,DOCK]:
		_race(game,pos)
	elif index == FLIGHT:
		_flight(game,pos,dt)
	else:
		_trail(game,pos)


func _delivery(game: SaltArcRally,pos: Vector2) -> void:
	var job := game.moving
	if job.jobs > results.size():
		var fee := job.earnings-cash
		cash = job.earnings
		_finish(game,fee)
		return
	if job.loaded:
		_cargo_loaded = true
	if not automatic:
		return
	if job.can_handle() and (not job.loaded or _metres > 30.):
		job.interact()
		_wait = .78
		hold = true
		return
	if not job.loaded:
		hold = true
		return
	var dist := pos.distance_to(points[waypoint])
	if waypoint < points.size()-1 and dist < 6.1:
		waypoint += 1
		dist = pos.distance_to(points[waypoint])
	var target := minf(11.7,4.65+dist*.23)
	if waypoint == points.size()-1:
		target = clampf((dist-.95)*.62,0.,11.7)
	_drive(game.car,points[waypoint]-pos,target)


func _trail(game: SaltArcRally,pos: Vector2) -> void:
	if pos.distance_to(points[waypoint]) < (3.9 if index == WOODS else 4.5):
		if waypoint == points.size()-1:
			_finish(game)
			return
		waypoint += 1
		_move_marker(game)
	objective = "К зелёной метке   ·   %d / %d" % [waypoint,points.size()-1]
	if automatic:
		var target := 5.3 if index == WOODS else (8.8 if index == FARM else 11.5)
		_drive(game.car,points[waypoint]-pos,target)


func _flight(game: SaltArcRally,pos: Vector2,dt: float) -> void:
	var car := game.car
	if car.flying:
		summit = maxf(summit,car.altitude)
	if not _air_pass and car.flying and car.altitude >= 2.0 and pos.distance_to(points[1]) < 7.0:
		_air_pass = true
		waypoint = 2
		_move_marker(game)
	var dist := pos.distance_to(points[waypoint])
	if not _air_pass:
		objective = "F  ·  Взлетите и пройдите над меткой выше 2 м"
	else:
		objective = "F  ·  Сядьте и остановитесь в радиусе 8 м"
	if _air_pass and not car.flying and car.grounded_wheels >= 3 and dist <= 8. and car.speed < 1.:
		_stopped += dt
		if _stopped >= .5:
			_finish(game)
		return
	_stopped = 0.
	if not automatic:
		return
	if not car.flying and not _air_pass:
		car.toggle_flight()
	if car.flying and not _air_pass and car.altitude < 2.:
		return
	if _air_pass and dist < 8. and car.flying and not car.landing:
		car.toggle_flight()
	var target := minf(10.,maxf(0.,(dist-2.)*.65)) if _air_pass else 10.
	if _air_pass and dist < 4. and not car.flying:
		hold = true
	else:
		_drive(car,points[waypoint]-pos,target)


func _drive(car: RallyVehicle,to: Vector2,cruise: float) -> void:
	var face := Vector2(-car.basis.z.x,-car.basis.z.z)
	var aim := face.angle_to(to)
	var target := lerpf(cruise,minf(4.8,cruise),smoothstep(.10,.80,absf(aim)))
	controls = Vector3(clampf(aim*2.+car.angular_velocity.y*.11,-1,1),
		clampf((target-car.speed)*.55,0,1),clampf((car.speed-target)*.66,0,1))


func _race(game: SaltArcRally,pos: Vector2) -> void:
	if game.finished:
		_finish(game)
		return
	if not automatic:
		return
	var gate := game.course.gates[game.next_gate]
	var forward := game.course.gate_direction(game.next_gate)
	var look := gate + forward * (-8. if (pos-gate).dot(forward) > .02 else 2.8)
	var car := game.car
	var face := Vector2(-car.basis.z.x,-car.basis.z.z)
	var aim := face.angle_to(look-pos)
	var target := lerpf(10.6 if game.course.night else 12.5,4.5,smoothstep(.10,.85,absf(aim)))
	controls = Vector3(clampf(aim*2.8+car.angular_velocity.y*.035,-1.,1.),
		clampf((target-car.speed)*.50,0,1),clampf((car.speed-target-.45)*.48,0,1))


func _finish(game: SaltArcRally,fee := 0) -> void:
	_complete = true
	_wait = 1.45
	hold = true
	results.append({"id":index,"seconds":stage_time,"metres":_metres,"fee":fee,
		"race":game.elapsed,"loaded":_cargo_loaded,"recoveries":game.recoveries})
	game._notice("Готово   ·   " + ("+$%d" % fee if fee else title(index)))


func fail(reason: String) -> void:
	done = true
	failure = reason+"   ·   "+title(index)
