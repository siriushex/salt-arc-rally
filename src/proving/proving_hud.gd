class_name ProvingHud
extends Control
## Proving-ground HUD: speed and gear mode, per-wheel surface/sink/spin
## strip, water depth and engine state, winch tension, cargo, damage, toasts,
## stuck hint, key help, F3 telemetry and touch controls.

var main: ProvingMain
var touch := false
var touch_steer := 0.0
var touch_gas := 0.0
var touch_brake := 0.0
var _toast := ""
var _toast_t := 0.0
var _telemetry := false
var _font: Font
var _touches := {}

const SURF_NAMES := ["Песок", "Мокрый песок", "Вода", "Асфальт", "Трава", "Грунт", "Грязь", "Посевы", "Снег"]
const SURF_COLORS := [Color("#e6c58c"), Color("#b79b74"), Color("#4fa3c7"), Color("#6c7177"), Color("#6fb24a"), Color("#a98f6a"), Color("#6b4a2e"), Color("#d8bf5a"), Color("#eef6ff")]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	touch = DisplayServer.is_touchscreen_available() and OS.has_feature("mobile")


func toast(text: String, sec := 2.6) -> void:
	_toast = text
	_toast_t = sec


func toggle_telemetry() -> void:
	_telemetry = not _telemetry


func _process(dt: float) -> void:
	size = get_viewport_rect().size
	_toast_t = maxf(0.0, _toast_t - dt)
	queue_redraw()


func _text(p: Vector2, s: String, size := 18, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, p, s, align, width, size, 5, Color(0, 0, 0, 0.55))
	draw_string(_font, p, s, align, width, size, col)


func _panel(r: Rect2) -> void:
	draw_rect(r, Color(0.07, 0.08, 0.09, 0.55))


func _draw() -> void:
	if main == null or main.car == null:
		return
	var car := main.car
	var off := car.offroad
	var vp := size
	var k := clampf(vp.y / 720.0, 0.7, 1.6)
	var fs := int(18 * k)
	# Speed + mode, bottom right.
	var br := Vector2(vp.x - 230 * k, vp.y - 120 * k)
	_panel(Rect2(br, Vector2(215 * k, 105 * k)))
	_text(br + Vector2(14, 52) * k, "%d" % roundi(car.speed * 3.6), int(46 * k), Color("#fff4d6"))
	_text(br + Vector2(110, 52) * k, "км/ч", fs, Color("#c9c2b0"))
	var mode := "БЛОК + ПОНИЖ." if off.diff_lock else "Открытый дифф."
	_text(br + Vector2(14, 78) * k, mode, int(15 * k), Color("#ffd36b") if off.diff_lock else Color("#b9c4c9"))
	_text(br + Vector2(14, 97) * k, "%d об/мин · %d перед." % [int(main.audio.rpm), main.audio.gear], int(14 * k), Color("#b9c4c9"))
	# Wheel strip, bottom left: surface colour, sink bar, spin dot.
	var bl := Vector2(16 * k, vp.y - 150 * k)
	_panel(Rect2(bl, Vector2(300 * k, 135 * k)))
	_text(bl + Vector2(12, 24) * k, main.zone_name(), fs, Color("#fff4d6"))
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		var cx := bl.x + (18 + (i % 2) * 70 + (i / 2) * 150) * k
		var cy := bl.y + 40 * k
		var col: Color = SURF_COLORS[w.surface] if w.grounded else Color(0.3, 0.3, 0.3)
		draw_rect(Rect2(cx, cy, 58 * k, 22 * k), col)
		_text(Vector2(cx + 4 * k, cy + 17 * k), (["ЛП", "ПП", "ЛЗ", "ПЗ"][i]), int(13 * k), Color.BLACK if w.grounded else Color.WHITE)
		var sink := clampf(w.sink / 0.5, 0.0, 1.0)
		draw_rect(Rect2(cx, cy + 26 * k, 58 * k, 7 * k), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(cx, cy + 26 * k, 58 * k * sink, 7 * k), Color("#c58a4a"))
		draw_rect(Rect2(cx, cy + 36 * k, 58 * k * clampf(w.spin, 0, 1), 5 * k), Color("#ff6d4a"))
	var surf: int = car.wheels[0].surface
	var line: String = SURF_NAMES[surf]
	if off.water_at_car > 0.05:
		line = "Вода %.2f м%s" % [off.water_at_car, (" · течение %.1f м/с" % off.flow_here.length()) if off.flow_here.length() > 0.2 else ""]
	_text(bl + Vector2(12, 108) * k, line, int(15 * k), Color("#d7e7ee"))
	var dmg := 0
	for d in car.impact.damage:
		dmg = maxi(dmg, d)
	_text(bl + Vector2(12, 127) * k, "Урон %d%%   Груз %s" % [dmg, main.cargo_text()], int(15 * k), Color("#ffb38a") if dmg > 50 else Color("#d7e7ee"))
	# Winch.
	if main.winch.attached():
		var wr := Rect2(vp.x * 0.5 - 150 * k, vp.y - 70 * k, 300 * k, 46 * k)
		_panel(wr)
		var load := clampf(main.winch.tension / main.winch.max_force, 0.0, 1.0)
		draw_rect(Rect2(wr.position + Vector2(10, 26) * k, Vector2(280 * k * load, 10 * k)), Color("#ffcc4a") if load < 0.9 else Color("#ff5a3c"))
		_text(wr.position + Vector2(10, 20) * k, "Лебёдка %.1f м · %.1f кН%s" % [main.winch.length, main.winch.tension / 1000.0, "  · СТОП" if main.winch.stalled else ""], int(14 * k))
	# Engine / stuck warnings.
	var warn := ""
	if off.engine_dead:
		warn = "Двигатель захлебнулся! Выберись из воды (лебёдка R)"
	elif off.stuck > 1.6:
		warn = "Застряли: раскачивай W/S, X — блокировка, R — лебёдка"
	elif off.leak > 0.3:
		warn = "Салон заливает водой"
	if warn != "":
		_text(Vector2(0, 90 * k), warn, int(22 * k), Color("#ffcf6b"), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	if _toast_t > 0.0:
		var a := clampf(_toast_t / 0.4, 0.0, 1.0)
		_text(Vector2(0, 130 * k), _toast, int(24 * k), Color(1, 0.96, 0.85, a), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	# Air time.
	if off.airborne > 0.4:
		_text(Vector2(0, 170 * k), "В воздухе %.1f с · %.1f м" % [off.airborne, off.air_peak], int(20 * k), Color("#bfe8ff"), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	# Help.
	if not touch:
		_text(Vector2(16 * k, 26 * k), "WASD — езда · Пробел — ручник · X — блокировка · R — лебёдка (F тянуть, G отпустить)", int(14 * k), Color(1, 1, 1, 0.8))
		_text(Vector2(16 * k, 46 * k), "1–9 — зоны · Tab — машина · K — груз · V — вид · Backspace — сброс · F3 — телеметрия · M — звук", int(14 * k), Color(1, 1, 1, 0.8))
	_text(Vector2(vp.x - 90 * k, 26 * k), "%d FPS" % Engine.get_frames_per_second(), int(14 * k), Color(1, 1, 1, 0.7))
	if _telemetry:
		_draw_telemetry(car, k)
	if touch:
		_draw_touch(k)


func _draw_telemetry(car: RallyVehicle, k: float) -> void:
	var off := car.offroad
	var r := Rect2(16 * k, 60 * k, 420 * k, 250 * k)
	_panel(r)
	var y := r.position.y + 20 * k
	var lines := [
		"v %.2f м/с  fwd %.2f  slip %.1f°  колёс %d" % [car.speed, car.forward_speed, rad_to_deg(car.slip_angle), car.grounded_wheels],
		"масса %.0f  ЦМ %s" % [car.mass, str(car.center_of_mass.snapped(Vector3.ONE * 0.01))],
		"погружение %.2f  утечка %.2f  залив %.1f  сопр.воды %.0f Н" % [off.submerged, off.leak, off.flooded, off.drag_force],
		"застрял %.1f с  брюхо %d  камней %d  колей %d" % [off.stuck, int(off.belly), off.rock_kicks, main.course.ruts.presses],
		"полёт %.2f с  посадка %.1f м/с  примято %d" % [off.airborne, off.last_landing, main.course.crush.snapped],
	]
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		lines.append("%s N %5.0f  ход %.2f  осадка %.2f  спин %.2f  сцеп %.2f" % [["ЛП", "ПП", "ЛЗ", "ПЗ"][i], w.load_n, w.length, w.sink, w.spin, w.friction])
	lines.append("частиц %d  обломков %d  звуков %d" % [main.fx.emitted, Breakable.live_fragments.size(), ProvingAudioBus.main.played if ProvingAudioBus.main else 0])
	for l in lines:
		_text(Vector2(r.position.x + 10 * k, y), l, int(13 * k), Color("#d8f0e0"))
		y += 19 * k


# ---- touch: left half steers by drag, right bottom pedals.
func _draw_touch(k: float) -> void:
	var vp := size
	for b in _buttons(k):
		draw_rect(b[1], Color(1, 1, 1, 0.18 if not b[2] else 0.35))
		_text(b[1].position + Vector2(8, b[1].size.y * 0.6), b[0], int(18 * k))


func _buttons(k: float) -> Array:
	var vp := size
	var s := 86 * k
	return [
		["ГАЗ", Rect2(vp.x - s - 20 * k, vp.y - s * 2.6, s, s * 1.3), touch_gas > 0.0],
		["ТОРМ", Rect2(vp.x - s * 2.2 - 20 * k, vp.y - s * 1.7, s, s), touch_brake > 0.0],
		["ЛЕБ", Rect2(vp.x - s - 20 * k, vp.y - s * 3.9, s, s * 0.8), false],
		["БЛОК", Rect2(vp.x - s * 2.2 - 20 * k, vp.y - s * 3.0, s, s * 0.8), false],
		["◀", Rect2(20 * k, vp.y - s * 1.6, s, s), touch_steer < 0.0],
		["▶", Rect2(40 * k + s, vp.y - s * 1.6, s, s), touch_steer > 0.0],
	]


func _input(event: InputEvent) -> void:
	if not touch:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var idx: int = event.index
		if event is InputEventScreenTouch and not event.pressed:
			_touches.erase(idx)
		else:
			_touches[idx] = event.position
		var k := clampf(size.y / 720.0, 0.7, 1.6)
		touch_gas = 0.0
		touch_brake = 0.0
		touch_steer = 0.0
		for p: Vector2 in _touches.values():
			for b in _buttons(k):
				if (b[1] as Rect2).has_point(p):
					match b[0]:
						"ГАЗ": touch_gas = 1.0
						"ТОРМ": touch_brake = 1.0
						"◀": touch_steer = -1.0
						"▶": touch_steer = 1.0
		if event is InputEventScreenTouch and event.pressed:
			for b in _buttons(k):
				if (b[1] as Rect2).has_point(event.position):
					if b[0] == "ЛЕБ":
						main.winch.toggle()
					elif b[0] == "БЛОК":
						main.toggle_lock()
