class_name RallyHud
extends Control

signal style_requested
signal alpine_requested
signal atlas_requested
signal takeover_requested
signal city_requested
signal freight_requested
signal cargo_requested
signal lab_requested
signal flight_requested
signal vehicle_requested
signal course_requested
signal camera_requested
signal recover_requested
signal restart_requested

const INK := Color("#071a22")
const TEXT := Color("#eaf3ea")
const QUIET := Color("#afc3be")
const MINT := Color("#79e7c2")
const GOLD := Color("#ffbc7b")
const TOUCH_STEER: StringName = &"steer"
const TOUCH_BRAKE: StringName = &"brake"
const TOUCH_ACCEL: StringName = &"accel"
const TOUCH_HANDBRAKE: StringName = &"handbrake"
const TOUCH_BOOST: StringName = &"boost"
const TOUCH_HOP: StringName = &"hop"

var flash := 0.
var range_test: ImpactRange
var _style_button: Button
var tour: RallyTour
var _atlas: Button
var _takeover: Button
var lab_open := false
var moving: MovingJobs
var _load_set: Button
var _job: Button
var _city: Button
var _lab: Button
var course: RallyCourse
var vehicle: RallyVehicle
var next_gate: int = 0
var elapsed: float = 0.0
var best: float = 0.0
var finished: bool = false
var new_record: bool = false
var camera_mode := 0
var _flight: Button
var _garage: Button
var toast: String
var touch_enabled: bool = false
var touch_steer: float = 0.0
var help_open: bool = false

var _panel: StyleBoxFlat
var _solid_panel: StyleBoxFlat
var _subtle: StyleBoxFlat
var _active: StyleBoxFlat
var _text_font: Font
var _strong: Font
var _mono: Font
var _course_button: Button
var _camera_button: Button
var _help_button: Button
var _restart_button: Button
var _recover_button: Button
var _close_button: Button
var _touch_zones: Dictionary[StringName, Rect2] = {}
var _fingers: Dictionary[int, StringName] = {}
var _hop_queued: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_font = get_theme_default_font()
	var strong := SystemFont.new()
	strong.font_names = PackedStringArray(["Avenir Next", "Arial", "Noto Sans"])
	strong.font_weight = 700
	_strong = strong
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Menlo", "DejaVu Sans Mono", "monospace"])
	mono.font_weight = 600
	_mono = mono
	_panel = _style(Color(0.026, 0.075, 0.097, 0.89), Color(0.52, 0.75, 0.70, 0.28), 12)
	_solid_panel = _style(INK, Color("#47665f"), 16)
	_subtle = _style(Color(0.13, 0.24, 0.255, 0.96), Color(0.44, 0.64, 0.60, 0.49), 9)
	_active = _style(Color(0.14, 0.36, 0.31, 0.98), Color("#80d1b3"), 9)
	_load_set = _make_button("8 вещей   U",func() -> void: freight_requested.emit())
	_job = _make_button("Загрузить   B",func() -> void: cargo_requested.emit())
	_city = _make_button("",func() -> void: city_requested.emit())
	_lab = _make_button("Настройки   K",func() -> void: lab_requested.emit())
	_style_button = _make_button("Шейдеры   Z",func() -> void: style_requested.emit())
	_atlas = _make_button("Локации и полный цикл   N", func() -> void: atlas_requested.emit())
	_takeover = _make_button("Взять руль   O", func() -> void: takeover_requested.emit())
	_garage = _make_button("", func() -> void: vehicle_requested.emit())
	_flight = _make_button("", func() -> void: flight_requested.emit())
	_course_button = _make_button("Трасса  ⇥", func() -> void: course_requested.emit())
	_camera_button = _make_button("Кабина C", func() -> void: camera_requested.emit())
	_help_button = _make_button("?", toggle_help)
	_restart_button = _make_button("Новый заезд  ↵", func() -> void: restart_requested.emit())
	_recover_button = _make_button("На трассу  R", func() -> void: recover_requested.emit())
	_close_button = _make_button("За руль", toggle_help)
	touch_enabled = DisplayServer.is_touchscreen_available()
	resized.connect(_layout)
	_layout()


func _process(_dt: float) -> void:
	flash = maxf(0.,flash-_dt)
	var test := tour != null and tour.active
	_style_button.visible = not test and not help_open and not lab_open
	_atlas.visible = not help_open and not lab_open
	_takeover.visible = test and tour.automatic and not help_open
	_restart_button.visible = finished and not help_open and not test
	_recover_button.visible = not help_open and not lab_open
	_course_button.visible = not help_open and not lab_open
	_camera_button.visible = not help_open and not lab_open
	_help_button.visible = not help_open and not lab_open
	_camera_button.text = ["Кабина C", "Сзади C", "Сверху C"][camera_mode]
	_garage.visible = not help_open
	_city.visible = not help_open
	_lab.text = "Закрыть   K" if lab_open else "Настройки   K"
	_city.text = "Гонки   J" if moving != null else "Майами   J"
	_lab.visible = not help_open
	_job.visible = moving != null and not help_open and moving.distance() < 9.0 and not lab_open
	_load_set.visible = _job.visible and not test and range_test==null and moving.bulky() and not moving.loaded
	if moving != null:
		_job.text = ("Разгрузить   B" if moving.loaded else "Загрузить   B") if moving.can_handle() else ("Остановитесь" if moving.distance()<=MovingJobs.RADIUS else "К дому   %d м" % roundi(moving.distance()))
		_job.disabled = not moving.can_handle()
		_job.position = Vector2(size.x*.5-(160 if _load_set.visible else 88),116)
		_load_set.position = Vector2(size.x*.5+23,116)
		_load_set.size = Vector2(137,38)
		_load_set.disabled = not moving.can_handle()
		_job.size = Vector2(176,38)
	if vehicle != null:
		_garage.text = ("Гараж  ·  " + ["Ралли","Roadster","Cybertruck"][1 if vehicle.tune.flight_capable else (2 if vehicle.tune.electric else 0)]) + "    G"
		_flight.visible = vehicle.tune.flight_capable and not help_open
		_flight.text = ("Посадка" if vehicle.landing else ("Сесть  F" if vehicle.flying else "Взлететь  F")) + "   %d%%" % roundi(vehicle.reserve * 100.0)
	if test:
		_garage.visible = false
		_city.visible = false
		_lab.visible = false
		_course_button.visible = false
		_recover_button.visible = not help_open and not tour.automatic
		_flight.visible = _flight.visible and not tour.automatic
		_job.visible = _job.visible and tour.index < RallyTour.BEACH and not tour.automatic
		_flight.position.y = 294
	else:
		_flight.position.y = 122
	if range_test!=null:
		_job.visible = false
		_city.visible = false
		_atlas.visible = false
		_course_button.visible = false
		_recover_button.text = "Повторить  R"
	else:
		_recover_button.text = "На трассу  R"
	queue_redraw()


func _input(event: InputEvent) -> void:
	if visible and not lab_open and not help_open and range_test==null and not tour.active and (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		if Rect2(281,24,126,46).has_point(event.position):
			alpine_requested.emit()
			get_viewport().set_input_as_handled()
			return
	if not visible or lab_open or not touch_enabled or help_open:
		return
	if event is InputEventScreenTouch:
		if _pointer(event.index, event.position, event.pressed):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _motion(event.index, event.position):
			get_viewport().set_input_as_handled()
	elif event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if _pointer(-10, event.position, event.pressed):
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _motion(-10, event.position):
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		clear_touch()


func _draw() -> void:
	if course == null or vehicle == null or _panel == null:
		return
	_draw_course()
	if range_test!=null or flash>0. or vehicle.impact.wrecked:
		_draw_hit()
	if tour.active:
		_draw_progress()
	if lab_open:
		_draw_speed()
		return
	if range_test!=null:
		_draw_trial()
	elif moving != null:
		if tour.active and tour.index>=RallyTour.BEACH:
			_draw_trail()
		else:
			_draw_job()
		_draw_district_map()
	else:
		if next_gate != 0:
			_draw_time()
		_draw_map()
	_draw_speed()
	if touch_enabled:
		_draw_touch()
	elif next_gate == 0 or vehicle.flying or moving != null:
		var legend: String = "WASD  ехать     ПРОБЕЛ  ручник     SHIFT  нитро"
		if moving != null:
			legend = "WASD   ехать      B   груз      C   камера"
		if tour.active and tour.index>=RallyTour.BEACH:
			legend = "WASD   ехать      R   на трассу      C   камера"
		if vehicle.flying:
			legend = "WASD  полёт     Q  выше     E  ниже     F  посадка"
		if tour.active and tour.automatic:
			legend = "O   взять руль      C   камера      N   локации"
		if range_test!=null:
			legend = "Enter   повтор      G   стенд      Esc   выход"
		var width: float = _text_font.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var origin := Vector2(size.x - width - 49, size.y - 60)
		draw_style_box(_panel, Rect2(origin - Vector2(16, 24), Vector2(width + 32, 38)))
		_line(_text_font, origin, legend, 15, TEXT)
	if not toast.is_empty():
		_toast(toast, size.y - ((300. if touch_enabled else 173.) if flash>0. else (158.0 if touch_enabled else 91.0)))
	elif next_gate == 0 and not vehicle.flying and vehicle.speed < 0.3:
		_toast("Проедьте между бирюзовыми стойками", size.y - (158.0 if touch_enabled else 91.0))
	if help_open:
		_draw_help()


func toggle_help() -> void:
	help_open = not help_open
	clear_touch()
	_close_button.visible = help_open
	_course_button.visible = not help_open
	_camera_button.visible = not help_open
	_help_button.visible = not help_open


func toggle_touch() -> void:
	touch_enabled = not touch_enabled
	clear_touch()


func clear_touch() -> void:
	_fingers.clear()
	touch_steer = 0.0
	_hop_queued = false


func touch_throttle() -> float:
	return 1.0 if _fingers.find_key(TOUCH_ACCEL) != null else 0.0


func touch_brake() -> float:
	return 1.0 if _fingers.find_key(TOUCH_BRAKE) != null else 0.0


func touch_handbrake() -> bool:
	return _fingers.find_key(TOUCH_HANDBRAKE) != null


func touch_boost() -> bool:
	return _fingers.find_key(TOUCH_BOOST) != null


func touch_climb() -> float:
	return float(_fingers.find_key(TOUCH_HOP) != null) - float(touch_boost())


func consume_touch_hop() -> bool:
	var queued: bool = _hop_queued
	_hop_queued = false
	return queued


static func format_time(seconds: float) -> String:
	var hundredths: int = maxi(0, floori(seconds * 100.0))
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


func _draw_course() -> void:
	draw_style_box(_panel, Rect2(26, 24, 246, 46))
	draw_rect(Rect2(39, 36, 3, 22), MINT)
	_line(_strong, Vector2(53, 54), course.title, 21, TEXT)
	if not tour.active and range_test==null and not help_open:
		draw_style_box(_panel,Rect2(281,24,126,46))
		_line(_strong,Vector2(296,54),"I   Альпы",19,GOLD)


func _draw_time() -> void:
	var middle: float = size.x * 0.5
	draw_style_box(_panel, Rect2(middle - 147, 24, 294, 101))
	var status: String = "ВОРОТА   %02d / %02d" % [maxi(1, next_gate), course.gates.size() - 1]
	if next_gate == 0:
		status = "НА СТАРТ"
	elif finished:
		status = "НОВЫЙ РЕКОРД" if new_record else "ФИНИШ"
	_center(_strong, Vector2(middle, 49), status, 15, MINT, 265)
	_center(_mono, Vector2(middle, 85), format_time(elapsed), 33, TEXT, 275)
	if best > 0.0:
		_center(_text_font, Vector2(middle, 109), "Лучшее  " + format_time(best), 14, QUIET, 275)
	elif not finished:
		_center(_text_font, Vector2(middle, 109), "Заезд на время", 14, QUIET, 275)


func _draw_map() -> void:
	var origin := Vector2(size.x - 247, 24)
	draw_style_box(_panel, Rect2(origin, Vector2(221, 163)))
	_line(_strong, origin + Vector2(14, 25), "МАРШРУТ", 13, MINT)
	var chart := Rect2(origin + Vector2(13, 38), Vector2(195, 91))
	draw_rect(chart, Color("#132f36"))
	var bounds := Rect2(-133, -68, 266, 151)
	if course.night:
		bounds = Rect2(-56, -38, 112, 78)
		for row in [-12.0, 9.0]:
			var top_left: Vector2 = _plot(Vector2(-28, row), chart, bounds)
			var bottom_right: Vector2 = _plot(Vector2(28, row + 5), chart, bounds)
			draw_rect(Rect2(top_left, bottom_right - top_left), Color("#3d535a"))
	else:
		var shore := PackedVector2Array([chart.position, Vector2(chart.end.x, chart.position.y)])
		for index in range(32, -1, -1):
			var x: float = bounds.position.x + bounds.size.x * index / 32.0
			shore.append(_plot(Vector2(x, RallyCourse.shore_z(x) + 10), chart, bounds))
		draw_colored_polygon(shore, Color("#246674"))
	var path := PackedVector2Array()
	for gate in course.gates:
		path.append(_plot(gate, chart, bounds))
	draw_polyline(path, Color("#648b83"), 1.5, true)
	for index in path.size():
		draw_circle(path[index], 4.1 if index == next_gate else 2.15, MINT if index == next_gate else QUIET, true, -1.0, true)
	var pos := Vector2(vehicle.position.x, vehicle.position.z)
	var at: Vector2 = _plot(pos, chart, bounds)
	var heading := Vector2(-vehicle.basis.z.x, -vehicle.basis.z.z).normalized()
	var side := Vector2(-heading.y, heading.x)
	draw_colored_polygon(PackedVector2Array([
		at + heading * 8.0, at - heading * 5.0 + side * 4.5,
		at - heading * 3.2, at - heading * 5.0 - side * 4.5,
	]), GOLD)
	var status: String = "Свободный заезд"
	if next_gate >= 0:
		var meters: int = roundi(pos.distance_to(course.gates[next_gate]))
		status = "%d м до %s" % [meters, "старта" if next_gate == 0 else "ворот"]
	_line(_text_font, origin + Vector2(14, 149), status, 14, TEXT)


func _draw_speed() -> void:
	var origin := Vector2(26, size.y - (269.0 if touch_enabled else 150.0))
	draw_style_box(_panel, Rect2(origin, Vector2(220, 124)))
	_line(_mono, origin + Vector2(15, 56), "%03d" % roundi(vehicle.speed * 3.6), 51, TEXT)
	_line(_strong, origin + Vector2(134, 54), "км/ч", 17, QUIET)
	var mode: String = "МОКРЫЙ АСФАЛЬТ" if course.night else "СУХОЙ ПЕСОК"
	var surface: RallyCourse.Surface = course.surface_at(vehicle.position)
	if surface == RallyCourse.Surface.WET_SAND:
		mode = "МОКРЫЙ ПЕСОК"
	elif surface == RallyCourse.Surface.WATER:
		mode = "МЕЛКОВОДЬЕ"
	if moving != null:
		mode = ["СУХОЙ ПЕСОК","МОКРЫЙ ПЕСОК","МЕЛКОВОДЬЕ","АСФАЛЬТ","ТРАВА","ГРУНТОВКА","ГРЯЗЬ","КУКУРУЗА"][surface]
	if vehicle.speed > 5.0 and absf(vehicle.slip_angle) > 0.235 and vehicle.grounded_wheels > 0:
		mode = "ЗАНОС  %02d°" % roundi(rad_to_deg(absf(vehicle.slip_angle)))
	if vehicle.flying:
		mode = ("ПОСАДКА" if vehicle.landing else "ВЫСОТА") + "   %.1f м" % vehicle.altitude
	_line(_strong, origin + Vector2(16, 82), mode, 14, GOLD)
	_line(_strong, origin + Vector2(16, 109), "НИТРО", 12, QUIET)
	var start := origin + Vector2(75, 99)
	draw_rect(Rect2(start, Vector2(127, 9)), Color("#2d454a"))
	draw_rect(Rect2(start, Vector2(127 * vehicle.boost_charge, 9)), GOLD if vehicle.boosting else MINT)


func _draw_touch() -> void:
	var steer: Rect2 = _touch_zones[TOUCH_STEER]
	draw_style_box(_panel, steer)
	var middle: Vector2 = steer.get_center()
	draw_line(middle - Vector2(86, 0), middle + Vector2(86, 0), QUIET, 2.0, true)
	draw_circle(middle + Vector2(touch_steer * 86, 0), 16, MINT, true, -1, true)
	_center(_strong, middle + Vector2(0, -21), "РУЛЬ", 12, TEXT, 200)
	_touch_pad(TOUCH_HANDBRAKE, "РУЧНИК")
	_touch_pad(TOUCH_BRAKE, "ТОРМОЗ")
	_touch_pad(TOUCH_ACCEL, "ГАЗ")
	_touch_pad(TOUCH_BOOST, "НИЖЕ" if vehicle.flying else "НИТРО")
	_touch_pad(TOUCH_HOP, "ВЫШЕ" if vehicle.flying else "ПРЫЖОК")


func _touch_pad(action: StringName, caption: String) -> void:
	var frame: Rect2 = _touch_zones[action]
	draw_style_box(_active if _fingers.find_key(action) != null else _panel, frame)
	_center(_strong, frame.get_center() + Vector2(0, 6), caption, 15, TEXT, frame.size.x - 4.0)


func _draw_help() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.048, 0.066, 0.67))
	var location: Vector2 = size * 0.5 - Vector2(267, 202)
	draw_style_box(_solid_panel, Rect2(location, Vector2(534, 404)))
	_line(_strong, location + Vector2(30, 49), "Управление", 32, TEXT)
	var keys: Array[String] = [
		"WASD / стрелки", "Пробел", "Shift / Q", "C / Tab", "R / Enter", "V / T / M", "1 / 2 / 3  ·  G", "F  ·  Q / E",
	]
	var verbs: Array[String] = [
		"Руль, газ, тормоз и задний ход", "Ручник для заноса", "Нитро и прыжок",
		"Камера и трасса", "Эвакуация и новый заезд", "Соперник, сенсор и звук",
		"Выбор машины  ·  гараж", "Взлёт и посадка, выше и ниже",
	]
	for index in keys.size():
		var y: float = 82.0 + index * 29.5
		_line(_strong, location + Vector2(32, y), keys[index], 16, MINT)
		_line(_text_font, location + Vector2(199, y), verbs[index], 17, TEXT)
	_line(_text_font, location + Vector2(32, 317), "B  груз    J  город    K  настройки    P  интерфейс    L  авторы", 15, QUIET)
	_line(_text_font, location + Vector2(32, 338), "N  локации    Y  автопоказ с карты    O  взять руль", 15, MINT)


func _toast(caption: String, y: float) -> void:
	var w: float = _text_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32.0
	draw_style_box(_panel, Rect2(size.x * 0.5 - w * 0.5, y - 25.0, w, 38.0))
	_center(_text_font, Vector2(size.x * 0.5, y), caption, 16, TEXT, w)


func _layout() -> void:
	_style_button.position = Vector2(26,263)
	_style_button.size = Vector2(247,36)
	_atlas.position = Vector2(26,217)
	_atlas.size = Vector2(247,39)
	_takeover.position = Vector2(26,263)
	_takeover.size = Vector2(247,36)
	_lab.position = Vector2(26,174)
	_lab.size = Vector2(143,36)
	_city.position = Vector2(175,174)
	_city.size = Vector2(98,36)
	_garage.position = Vector2(26, 77)
	_garage.size = Vector2(246, 38)
	_flight.position = Vector2(26, 122)
	_flight.size = Vector2(178, 38)
	_course_button.position = Vector2(size.x - 247, 196)
	_camera_button.position = Vector2(size.x - 152, 196)
	_help_button.position = Vector2(size.x - 64, 196)
	_course_button.size = Vector2(88, 39)
	_camera_button.size = Vector2(81, 39)
	_help_button.size = Vector2(38, 39)
	_restart_button.position = Vector2(size.x * 0.5 - 97, 134)
	_restart_button.size = Vector2(194, 41)
	_recover_button.position = Vector2(size.x - 159, 244)
	_recover_button.size = Vector2(133, 34)
	_close_button.position = size * 0.5 + Vector2(-83, 145)
	_close_button.size = Vector2(166, 42)
	_close_button.visible = help_open
	_touch_zones[TOUCH_STEER] = Rect2(26, size.y - 100, 222, 74)
	_touch_zones[TOUCH_HANDBRAKE] = Rect2(size.x - 326, size.y - 100, 91, 74)
	_touch_zones[TOUCH_BRAKE] = Rect2(size.x - 227, size.y - 100, 91, 74)
	_touch_zones[TOUCH_ACCEL] = Rect2(size.x - 128, size.y - 100, 102, 74)
	_touch_zones[TOUCH_BOOST] = Rect2(size.x - 128, size.y - 154, 102, 46)
	_touch_zones[TOUCH_HOP] = Rect2(size.x - 227, size.y - 154, 91, 46)


func _pointer(id: int, point: Vector2, pressed: bool) -> bool:
	if not pressed:
		if not _fingers.has(id):
			return false
		if _fingers[id] == TOUCH_STEER:
			touch_steer = 0.0
		_fingers.erase(id)
		return true
	for action in _touch_zones:
		if _touch_zones[action].has_point(point):
			if _fingers.find_key(action) != null:
				return true
			_fingers[id] = action
			if action == TOUCH_STEER:
				_motion(id, point)
			elif action == TOUCH_HOP:
				_hop_queued = true
			return true
	return false


func _motion(id: int, point: Vector2) -> bool:
	if not _fingers.has(id):
		return false
	if _fingers[id] == TOUCH_STEER:
		var radius: float = 86.0
		touch_steer = clampf((point.x - _touch_zones[TOUCH_STEER].get_center().x) / radius, -1, 1)
	return true


func _make_button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _strong)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_stylebox_override("normal", _subtle)
	button.add_theme_stylebox_override("hover", _active)
	button.add_theme_stylebox_override("pressed", _active)
	button.pressed.connect(action)
	add_child(button)
	return button


func _line(font: Font, point: Vector2, caption: String, px: int, color: Color) -> void:
	draw_string(font, point, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _center(font: Font, point: Vector2, caption: String, px: int, color: Color, width: float) -> void:
	draw_string(font, point - Vector2(width * 0.5, 0), caption, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


static func _plot(p: Vector2, where: Rect2, bounds: Rect2) -> Vector2:
	var unit: Vector2 = ((p - bounds.position) / bounds.size).clamp(Vector2.ZERO, Vector2.ONE)
	return where.position + unit * where.size


static func _style(background: Color, border: Color, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner)
	return style

func _draw_job() -> void:
	var x := size.x*.5
	draw_style_box(_panel,Rect2(x-207,24,414,85))
	var task := "ДОСТАВИТЬ" if moving.loaded else "ЗАБРАТЬ"
	_line(_strong,Vector2(x-189,47),task+"   /   "+moving.address(),15,GOLD if moving.loaded else MINT)
	_line(_strong,Vector2(x-189,74),"%s  ·  %d кг" % [moving.item(),int(moving.cargo_mass)],21,TEXT)
	var info := "Сохранность %d%%     Оплата $%d" % [roundi(moving.condition),moving.fee()]
	if moving.freight!=null:
		info = "%.1f с   ·   $%d   ·   Итого $%d" % [moving.freight.seconds,moving.freight.value,moving.fee()]
	_line(_text_font,Vector2(x-189,96),info,14,QUIET)
	_line(_mono,Vector2(x+100,74),"$%d" % moving.earnings,18,MINT)
	_line(_text_font,Vector2(x+100,96),"Заказ %02d" % (moving.jobs+1),13,QUIET)


func _draw_district_map() -> void:
	var origin := Vector2(size.x-247,24)
	draw_style_box(_panel,Rect2(origin,Vector2(221,163)))
	var chart := Rect2(origin+Vector2(10,8),Vector2(201,132))
	var bounds := Rect2(-237,-83,474,377)
	draw_rect(chart,Color("#254a3c"))
	draw_rect(Rect2(chart.position,Vector2(201,19)),Color("#267d96"))
	draw_rect(Rect2(chart.position+Vector2(0,12),Vector2(201,8)),Color("#c4b48b"))
	for zone in [Rect2(-150,122,140,138),Rect2(13,127,133,102)]:
		var lo := _plot(zone.position,chart,bounds)
		draw_rect(Rect2(lo,_plot(zone.end,chart,bounds)-lo),Color("#173427") if zone.position.x<0 else Color("#847e3f"))
	for z in Miami.STREETS_Z:
		var edge := 176 if z>112 else 202
		draw_line(_plot(Vector2(-edge,z),chart,bounds),_plot(Vector2(edge,z),chart,bounds),Color("#8a9384"),1.8,true)
	for x in Miami.AVENUES:
		draw_line(_plot(Vector2(x,-16),chart,bounds),_plot(Vector2(x,112 if absf(x)==80 else 240),chart,bounds),Color("#8a9384"),1.8,true)
	var pos := Vector2(vehicle.position.x,vehicle.position.z)
	var trail := tour.active and tour.index>=RallyTour.BEACH
	var target := tour.points[tour.waypoint] if trail else moving.target
	var road := Miami.route(pos,target)
	if trail:
		road = tour.points.slice(tour.waypoint)
		road.insert(0,pos)
	elif tour.active and moving.loaded and tour.automatic:
		road = tour.points.slice(tour.waypoint)
		road.insert(0,pos)
	var path := PackedVector2Array()
	for p in road:
		path.append(_plot(p,chart,bounds))
	if pos.distance_to(target)>1.0:
		draw_polyline(path,MINT,2.8,true)
	for p in Miami.STOPS:
		draw_circle(_plot(p,chart,bounds),2.0,QUIET)
	var goal := _plot(target,chart,bounds)
	draw_circle(goal,6.1,GOLD,false,2.1,true)
	var at := _plot(pos,chart,bounds)
	var dir := Vector2(-vehicle.basis.z.x,-vehicle.basis.z.z).normalized()
	var side := Vector2(-dir.y,dir.x)
	draw_colored_polygon(PackedVector2Array([at+dir*7.,at-dir*4.+side*4.,at-dir*4.-side*4.]),Color.WHITE)
	_line(_strong,origin+Vector2(12,156),("МАЙАМИ   /   %d м до цели" if trail else "МАЙАМИ   /   %d м до дома") % roundi(pos.distance_to(target)),13,TEXT)


func _draw_progress() -> void:
	draw_style_box(_panel,Rect2(26,77,247,132))
	_line(_strong,Vector2(40,101),("АВТОПОКАЗ" if tour.automatic else "ЗА РУЛЁМ") + ("    %02d / 15" % (tour.index+1) if tour.whole else "    /    ТЕСТ"),14,MINT)
	_line(_strong,Vector2(40,128),RallyTour.title(tour.index),19,TEXT)
	_line(_text_font,Vector2(40,151),vehicle.tune.model_name,14,QUIET)
	_line(_mono,Vector2(40,175),"%.2f км   ·   $%d" % [tour.distance/1000.,tour.cash],15,GOLD)
	for i in 15:
		var passed := i < tour.results.size() if tour.whole else false
		draw_rect(Rect2(40+i*14.7,188,12,5),MINT if passed else (GOLD if i == tour.index else Color("#395055")))


func _draw_trail() -> void:
	var x := size.x*.5
	draw_style_box(_panel,Rect2(x-224,24,448,75))
	_center(_strong,Vector2(x,53),tour.objective,17,TEXT,436)
	_center(_text_font,Vector2(x,80),RallyHud.format_time(tour.stage_time),16,MINT,370)


func _draw_trial() -> void:
	var x := size.x*.5
	draw_style_box(_panel,Rect2(x-211,24,422,102))
	var a := vehicle.impact
	_center(_strong,Vector2(x,51),"КРАШ-ТЕСТ     /     "+RallyGarage.SURFACES[range_test.kind],17,MINT,410)
	_center(_mono,Vector2(x,80),"%d км/ч     %d°     S %.1f" % [roundi(range_test.speed),roundi(range_test.angle),a.last_score],19,TEXT,405)
	if range_test.cargo!=null:
		_toast("В кузове    %d / 8     ·     $%d" % [8-range_test.cargo.lost.size(),range_test.cargo.value],159)
	_center(_text_font,Vector2(x,108),"Тяга %d%%    Руль %d%%    Лимит %d%%" % [roundi(a.power*100),roundi(a.steering*100),roundi(a.limit*100)],15,QUIET,404)


func _draw_hit() -> void:
	var a := vehicle.impact
	var p := Vector2(260,size.y-(269 if touch_enabled else 150))
	draw_style_box(_panel,Rect2(p,Vector2(250,124)))
	var boxes := [Rect2(22,14,12,16),Rect2(36,14,14,16),Rect2(52,14,12,16),Rect2(22,32,9,58),Rect2(55,32,9,58),
		Rect2(22,92,12,16),Rect2(36,92,14,16),Rect2(52,92,12,16),Rect2(33,34,20,54),Rect2(12,24,8,21),Rect2(66,24,8,21),Rect2(12,78,8,21),Rect2(66,78,8,21)]
	for i in 13:
		var d := a.damage[i]
		var b: Rect2 = boxes[i]
		b.position += p
		draw_rect(b,Color("#fd5d48") if d>=80 else (GOLD if d>=50 else (Color("#ffe38c") if d>0 else Color("#497069"))))
		if i==a.last_zone and flash>2.95: draw_rect(b,Color.WHITE,false,1.8)
	_line(_strong,p+Vector2(85,30),"УЩЕРБ   /   13 ЗОН",13,MINT)
	_line(_strong,p+Vector2(85,55),RallyImpact.LABELS[a.last_zone] if a.last_zone>=0 else "Без повреждений",15,TEXT)
	_line(_mono,p+Vector2(85,80),"S %.1f   D %d" % [a.last_score,a.damage[a.last_zone] if a.last_zone>=0 else 0],14,GOLD)
	_line(_text_font,p+Vector2(85,104),"Нет хода" if a.wrecked else ("Борт открыт" if a.tailgate else RallyImpact.LEVELS[a.last_grade]),14,TEXT)
