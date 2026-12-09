class_name RallyAdmin
extends RefCounted
## Dev-menu switches the lab binds like any other target. Setters act on the game at once;
## car and map are actions (never stored in lab profiles), the rest are plain flags.

const CARS := ["Раллийная","Roadster","Cybertruck"]
const MAPS := ["Местиа · переезд","Альпы · глава","Побережье · день","Побережье · ночь","Майами · город","Полигон бездорожья","Гараж"]

var game: SaltArcRally
var _syncing := false

var car := 0.0:
	set(v):
		var i := clampi(int(roundf(v)),0,CARS.size()-1)
		car = i
		if game==null or _syncing: return
		if game.chapter!=null: AlpineRun.car_override = i
		if i!=game.vehicle_index: game.admin_car.call_deferred(i)

var map := 0.0:
	set(v):
		var i := clampi(int(roundf(v)),0,MAPS.size()-1)
		map = i
		if game!=null and not _syncing and i!=game.admin_map_index(): game.admin_map.call_deferred(i)

var story_car := true:
	set(v):
		story_car = v
		AlpineRun.car_override = -1 if v else int(car)

var fly_any := false:
	set(v): fly_any = v; RallyVehicle.dev_fly_any = v

var fly_loaded := false:
	set(v): fly_loaded = v; RallyVehicle.dev_fly_loaded = v

var cargo_lock := false:
	set(v): cargo_lock = v; RoofStack.dev_lock = v

## Cargo (move run only): upgrade levels and cash, applied to the live stack at once.
var straps := 0.0:
	set(v): straps = v; _level(0,v)
var springs := 0.0:
	set(v): springs = v; _level(1,v)
var crew := 0.0:
	set(v): crew = v; _level(2,v)
var money := 0.0:
	set(v):
		money = maxf(0.,roundf(v))
		var r := _move()
		if r!=null and not _syncing: r.money = int(money)

## Colour lookup (Environment 1D LUT per channel). Survives course reloads via the lab profile.
const LUTS := ["Нет","Тёплый закат","Холодное утро","Выцветшая плёнка","Горный полдень"]
var lut := 0.0:
	set(v):
		lut = clampf(roundf(v),0.,LUTS.size()-1.)
		_apply_lut()

## Debug: physics rate, frame cap, vsync.
var physics_hz := 60.0:
	set(v):
		physics_hz = clampf(roundf(v),30.,240.)
		if not _syncing: Engine.physics_ticks_per_second = int(physics_hz)
var max_fps := 0.0:
	set(v):
		max_fps = clampf(roundf(v),0.,240.)
		if not _syncing: Engine.max_fps = int(max_fps)
var vsync := true:
	set(v):
		vsync = v
		if not _syncing and DisplayServer.get_name()!="headless":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)

var time_scale := 1.0:
	set(v):
		time_scale = clampf(v,.1,2.)
		Engine.time_scale = time_scale


func sync(g: SaltArcRally) -> void:
	game = g
	_syncing = true
	car = float(g.vehicle_index)
	map = float(g.admin_map_index())
	story_car = AlpineRun.car_override<0
	fly_any = RallyVehicle.dev_fly_any
	fly_loaded = RallyVehicle.dev_fly_loaded
	cargo_lock = RoofStack.dev_lock
	time_scale = Engine.time_scale
	var r := _move()
	if r!=null:
		straps = r.levels[0]; springs = r.levels[1]; crew = r.levels[2]; money = r.money
	physics_hz = Engine.physics_ticks_per_second
	max_fps = Engine.max_fps
	vsync = DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED
	_syncing = false


func _move() -> MoveRun:
	return game.chapter as MoveRun if game!=null and game.chapter is MoveRun else null


func _level(i: int,v: float) -> void:
	var r := _move()
	if r==null or _syncing: return
	r.levels[i] = clampi(int(roundf(v)),0,MoveRun.PRICES[i].size())
	if r.stack!=null:
		r.stack.strap_level = r.levels[0]
		r.stack.spring_level = r.levels[1]
		r.stack.crew_level = r.levels[2]


func _apply_lut() -> void:
	if game==null or game._world==null: return
	var env: Environment = game._world.environment
	if env==null: return
	if lut<=0.:
		env.adjustment_color_correction = null
		return
	var g := Gradient.new()
	match int(lut):
		1: g.colors = PackedColorArray([Color(.06,.02,.05),Color(.56,.45,.36),Color(1.,.93,.80)])
		2: g.colors = PackedColorArray([Color(.02,.05,.09),Color(.42,.50,.56),Color(.88,.96,1.)])
		3: g.colors = PackedColorArray([Color(.12,.11,.13),Color(.50,.48,.43),Color(.92,.89,.80)])
		4: g.colors = PackedColorArray([Color(.0,.03,.04),Color(.52,.52,.46),Color(1.,1.,.94)])
	g.offsets = PackedFloat32Array([0.,.5,1.])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	env.adjustment_enabled = true
	env.adjustment_color_correction = t


## One-tap commands shown at the top of a lab page.
func actions(page: int) -> Array:
	var r := _move()
	match page:
		14:
			if r==null: return [["Груз есть только в рейсе Местии",Callable()]]
			return [["Снять верхнюю вещь",func() -> void: r.take_off()],
				["Обрушить верх (тест крена)",func() -> void: if r.stack!=null: r.stack.overload()]]
		15:
			var out := [["Машину на дорогу",func() -> void: if game.chapter!=null: game.chapter.rescue()]]
			if game.chapter!=null:
				out.append(["Этап заново",func() -> void: game.chapter.again()])
			if r!=null:
				out.append(["+100 монет",func() -> void: r.money += 100; money = r.money])
			return out
	return []
