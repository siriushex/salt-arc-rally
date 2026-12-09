class_name RallyLab
extends PanelContainer
## Live inspector. Each binding has a typed default, a scope and an optional numeric range.
signal closed

const P = preload("res://src/poster_ui.gd")
## «Плакат Местии» dev panel (docs/ui_v2/admin): ink sheet, paper tabs, rust = changed.
const MINT := Color("#EDE1C8")
const WHITE := Color("#EDE1C8")
const MUTED := Color("#A39A88")
const INK := Color("#26201B")
const INK2 := Color("#3A322B")
const RUST := Color("#C4552B")
const TABS := ["Пыль","Мотор","Подвеска","Сцепление","Кузов","Свет и цвет","Земля","Море","Камеры","Полёт","Майами","Стили","Аварии","Админ","Груз","Отладка"]
const SECTIONS := ["Пыль и следы","Мотор и тормоза","Шасси и подвеска","Сцепление и грунт","Кузов и оптика","Свет и цвет","Шейдеры земли","Море и волны","Камеры","Полёт","Майами","Стили и контуры","Аварии и ремонт","Админ · машина, карта, режим","Груз","Отладка"]
var looks: RallyLooks
var admin: RallyAdmin
var path := "user://records-lab.cfg"
var entries: Dictionary = {}
var values: Dictionary = {}
var slot := 0
var section := 0
var _car: RallyVehicle
var _world: RallyWorld
var _scope := ""
var _status := Label.new()
var _metrics := Label.new()
var _select := OptionButton.new()
var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var _slots := OptionButton.new()
var _loaded_once := false
var _time := 0.0
var _query := ""
var _search := LineEdit.new()
var _tabs := GridContainer.new()
var _tab_scroll := ScrollContainer.new()
var _phone := false


func _ready() -> void:
	hide()
	theme = _theme()
	_fit()
	get_viewport().size_changed.connect(_fit)
	var frame := _style(Color(INK,.95),4)
	frame.set_content_margin_all(16)
	frame.border_color = Color("#EDE1C8")
	frame.set_border_width_all(2)
	frame.shadow_color = Color("#151310")
	frame.shadow_offset = Vector2(5,5)
	add_theme_stylebox_override("panel",frame)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",10)
	add_child(list)
	var title := _line(list)
	var head := _text("Панель разработчика",22,WHITE,true)
	head.add_theme_font_override("font",P.font("disp"))
	title.add_child(head)
	var key := _text(" F1 ",12,MUTED,false)
	key.add_theme_stylebox_override("normal",_box(Color(0,0,0,0),MUTED,2))
	title.add_child(key)
	title.add_child(_button("✕",func() -> void: closed.emit()))
	_search.placeholder_text = "⌕  Поиск по параметрам"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(t: String) -> void: _query=t.strip_edges().to_lower(); rebuild())
	list.add_child(_search)
	_tabs.columns = 3
	_tabs.add_theme_constant_override("h_separation",6)
	_tabs.add_theme_constant_override("v_separation",6)
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.add_child(_tabs)
	list.add_child(_tab_scroll)
	_metrics.add_theme_color_override("font_color",MUTED)
	_metrics.add_theme_font_size_override("font_size",12)
	_metrics.add_theme_font_override("font",P.font("num"))
	list.add_child(_metrics)
	# Section list stays as the data source for the tab grid (and QA), hidden.
	_select.item_selected.connect(func(i: int) -> void: show_section(_select.get_item_id(i)))
	_select.visible = false
	list.add_child(_select)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(_scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation",7)
	_scroll.add_child(_rows)
	var rule := ColorRect.new()
	rule.color = Color(MUTED,.4)
	rule.custom_minimum_size.y = 1
	list.add_child(rule)
	var presets := _line(list)
	presets.add_child(_text("Профиль",13,MUTED,false))
	for s in ["A","B","C"]:
		_slots.add_item(s)
	_slots.item_selected.connect(func(i: int) -> void: slot=i)
	_slots.focus_mode = Control.FOCUS_NONE
	presets.add_child(_slots)
	for b in [_button("Сохранить",save_profile),_button("Загрузить",load_profile),_button("Сброс",reset_page),_button("Всё",reset_all)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size.x = 30
		b.add_theme_font_size_override("font_size",12)
		b.tooltip_text = b.text
		presets.add_child(b)
	var json := _button("Скопировать как JSON",copy_json)
	list.add_child(json)
	_status.add_theme_font_size_override("font_size",12)
	_status.add_theme_color_override("font_color",MUTED)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.text = "Изменения видны сразу  ·  ржавый = изменено"
	list.add_child(_status)


## Landscape: sheet on the right, game stays visible. Portrait: bottom sheet, 60 % height.
func _fit() -> void:
	var v := get_viewport_rect().size
	if v.y > v.x*1.15:
		# Phone: bottom sheet scaled to the width so tabs and sliders stay thumb-sized.
		_phone = true
		var k := clampf(v.x/420.,1.,3.)
		set_anchors_preset(Control.PRESET_TOP_LEFT)
		scale = Vector2(k,k)
		size = Vector2((v.x-16.)/k,v.y*.6/k)
		position = Vector2(8.,v.y-8.-size.y*k)
	else:
		_phone = false
		scale = Vector2.ONE
		set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		offset_left = -minf(500.,v.x*.42)
		offset_right = -12
		offset_top = 12
		offset_bottom = -12


func copy_json() -> void:
	var out := {}
	for key: String in values:
		if key.begins_with("admin/act"): continue
		var v: Variant = values[key]
		out[key] = v.to_html(false) if v is Color else v
	DisplayServer.clipboard_set(JSON.stringify(out,"  ",true))
	_status.text = "JSON скопирован · %d параметров" % out.size()


func _tabs_refresh() -> void:
	# Phone: one swipeable row of tabs keeps the sheet for parameters; desktop: 3-column grid.
	_tabs.columns = maxi(_select.item_count,1) if _phone else 3
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if _phone else ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.custom_minimum_size.y = 36 if _phone else 0
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for n in _select.item_count:
		var id := _select.get_item_id(n)
		var b := _button(TABS[id] if id<TABS.size() else SECTIONS[id],show_section.bind(id),id==section and _query=="")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = not _phone
		b.custom_minimum_size = Vector2(30,32)
		_tabs.add_child(b)
		if _phone and id==section:
			_tab_scroll.ensure_control_visible.call_deferred(b)


func _process(dt: float) -> void:
	if not visible or not is_instance_valid(_car):
		return
	_time += dt
	if _time < .12:
		return
	_time = 0.
	if section==12:
		var a := _car.impact
		var last := "Нет контактов" if a.history.is_empty() else "%s    S %.2f    D %d → %d" % [RallyImpact.LABELS[a.history[-1].zone],a.history[-1].score,a.history[-1].before,a.history[-1].after]
		_metrics.text = last+"\nТяга %d%%    Руль %d%%    Заднее сцепление %d%%" % [roundi(100*a.power),roundi(100*a.steering),roundi(100*a.rear)]
		return
	var forces: Array[String] = []
	var sink := 0.0
	var slip := 0.0
	for wheel in _car.wheels:
		forces.append("%.1f" % (wheel.load_n/1000.0))
		sink += wheel.sink*250.0
		slip = maxf(slip,wheel.spin)
	_metrics.text = "%s   ·   %d кг   ·   %d FPS\nКолёса, кН   %s     ·     Букс  %d%%     ·     %.0f мм" % [_car.tune.model_name,roundi(_car.mass),Engine.get_frames_per_second(),"   ".join(forces),roundi(slip*100),sink]


func bind_game(car: RallyVehicle,world: RallyWorld,fx: RallyTyreFx,camera: RallyDriveCamera,art: RallyCarArt) -> void:
	_car = car
	_world = world
	entries.clear()
	for k: String in values.keys():
		if k.begins_with("admin/act"): values.erase(k)
	if admin!=null:
		admin.sync(admin.game)
		_scope = "admin/act"
		_group(13,admin,[["map","Карта",0,RallyAdmin.MAPS.size()-1,1,float(admin.map),RallyAdmin.MAPS],
			["car","Машина",0,RallyAdmin.CARS.size()-1,1,float(admin.car),RallyAdmin.CARS],
			["story_car","Машина по сюжету рейса"],["fly_any","Полёт на любой машине"],
			["fly_loaded","Полёт с грузом (E в рейсе)"],
			["time_scale","Скорость времени",.1,2,.05,1.]])
		_group(14,admin,[["cargo_lock","Груз не падает"],["straps","Ремни, ур.",0,3,1,float(admin.straps)],
			["springs","Подвеска, ур.",0,3,1,float(admin.springs)],["crew","Грузчики, ур.",0,3,1,float(admin.crew)],
			["money","Касса, монет",0,9999,10,float(admin.money)]])
		_group(15,admin,[["physics_hz","Физика, тиков/с",30,240,10,float(admin.physics_hz)],
			["max_fps","Предел FPS · 0 без",0,240,10,float(admin.max_fps)],["vsync","Вертикальная синхронизация"]])
		_scope = "admin/look"
		_group(5,admin,[["lut","Цветовая таблица (LUT)",0,RallyAdmin.LUTS.size()-1,1,float(admin.lut),RallyAdmin.LUTS]])
	_scope = "fx"
	_group(0,fx,[
		["dust_rate","Количество пыли",0,5,.05],["dust_opacity","Плотность",0,1,.01],
		["dust_size","Размер облака",.25,3,.05],["dust_life","Время рассеивания",.15,3.5,.05],
		["dust_height","Высота выброса",.1,3,.05],["drift_wind","Боковой ветер, м/с",-5,5,.05],
		["dust_color","Цвет пыли"],["mark_width","Ширина следа",.1,3,.05],
		["mark_intensity","Глубина цвета колеи",0,2.5,.05],["spray","Брызги",0,3,.05]])
	_group(0,fx.dust_shader,[["turbulence","Завихрения",0,2.5,.05,1.0]])
	_group(0,fx.track_shader,[["tread_strength","Рисунок протектора",0,2,.05,1.0]])
	_scope = "vehicle/"+car.tune.model_name
	_group(1,car.tune,[
		["engine_force","Тяга, Н",1000,50000,100],["brake_force","Тормоза, Н",1000,60000,100],
		["brake_bias","Доля передних тормозов",.3,.85,.01],["front_drive_share","Доля переднего привода",0,1,.01],["top_speed","Ограничитель, м/с",5,75,.5],
		["reverse_speed","Задний ход, м/с",4.5,24,.25],["boost_force","Тяга нитро, Н",0,26000,100],
		["boost_speed","Скорость с нитро, м/с",8,92,.5],["boost_drain","Расход нитро / с",.03,1,.01],
		["recharge","Заряд нитро / с",.02,1,.01],["air_drag","Сопротивление воздуха",0,3,.02],
		["hop_speed","Импульс прыжка, м/с",0,10,.05]])
	_group(2,car.tune,[
		["mass_kg","Масса без груза, кг",650,4500,10],["com_y","Высота центра масс, м",-.35,.25,.005],
		["spring_rate","Пружины, Н/м",18000,105000,500],["damper_rate","Сжатие, Н·с/м",1200,16500,100],
		["rebound_ratio","Отбой / сжатие",.45,1.85,.01],["anti_roll","Стабилизатор, Н/м",0,20000,100],
		["suspension_rest","Длина подвески, м",.23,.74,.005],["suspension_travel","Ход отбоя, м",.045,.31,.005],
		["steering_low_speed","Поворот на малой скорости, °",10,55,.5],["steering_high_speed","Поворот на скорости, °",4,35,.5],
		["steering_geometry","Геометрия Аккермана",0,1,.01],["steering_rate","Скорость руля, рад/с",.5,9,.1],["yaw_assist","Помощь в заносе",0,2.5,.05]])
	_group(3,car.tune,[
		["sand_grip","Сухой песок",.12,1.6,.01],["wet_sand_grip","Мокрый песок",.12,1.6,.01],
		["water_grip","Мелководье",.05,1.2,.01],["asphalt_grip","Асфальт",.1,1.9,.01],
		["grass_grip","Трава",.1,1.5,.01],["dirt_grip","Грунтовка",.1,1.5,.01],
		["mud_grip","Грязь",.08,1.4,.01],["corn_grip","Кукуруза",.09,1.3,.01],
		["rear_grip","Задняя ось",.35,1.4,.01],["handbrake_grip","Ручник",.01,.89,.01],
		["sand_depth","Глубина песка, м",0,.12,.002],["sand_resistance","Сопротивление песка",0,.22,.002],
		["mud_resistance","Сопротивление грязи",0,.35,.005],["field_resistance","Сопротивление поля",0,.45,.005],
		["spin_response","Пробуксовка",0,2.5,.05],["compaction_gain","Уплотнение колеи",0,1.4,.01],
		["tyre_relaxation","Релаксация шин, м",.02,.6,.01]])
	_group(4,art.body_paint,[["albedo_color","Краска кузова"],["metallic","Металлик",0,1,.01],["roughness","Шероховатость лака",.01,1,.01]])
	_group(4,art,[["tail_strength","Задние фонари",0,5,.05]])
	_scope += "/glass"
	_group(4,art.window_paint,[["albedo_color","Тонировка"],["roughness","Шероховатость стекла",.01,1,.01]])
	if car.tune.flight_capable:
		_group(9,car.tune,[["flight_duration","Запас тяги, с",3,60,.5],["flight_acceleration","Ускорение, м/с²",2,25,.25],
			["flight_limit","Потолок, м",3.5,38,.5],["flight_rate","Набор высоты, м/с",1,10,.1]])
	_scope = "world/"+car.course.key
	_group(5,world.environment,[
		["tonemap_exposure","Экспозиция",.15,2.8,.01],["adjustment_brightness","Яркость",.45,1.7,.01],
		["adjustment_contrast","Контраст",.5,1.7,.01],["adjustment_saturation","Насыщенность",0,2.3,.01],
		["ambient_light_color","Цвет рассеянного света"],["ambient_light_energy","Рассеянный свет",0,1.8,.01],
		["fog_enabled","Туман"],["fog_density","Плотность тумана",0,.017,.0001],["fog_light_color","Цвет тумана"],
		["ssao_enabled","Контактные тени"],["ssao_intensity","Сила затенения",0,5,.05],
		["ssr_enabled","Экранные отражения"],["glow_enabled","Свечение"],["glow_intensity","Интенсивность свечения",0,2.5,.02],
		["glow_bloom","Ореол",0,.8,.01]])
	_group(5,world.sun,[["light_color","Цвет солнца"],["light_energy","Сила солнца",0,3,.01],
		["shadow_enabled","Тени солнца"],["directional_shadow_max_distance","Дальность теней, м",30,240,2],
		["sun_altitude","Высота солнца, °",5,88,1,-world.sun.rotation_degrees.x],["sun_bearing","Азимут, °",-180,180,1,-43.0]])
	_group(6,world.ground_material,[["surface_color","Тон песка / покрытия",0,0,0,Color.WHITE],
		["surface_normal","Рельеф материала",0,3,.02,1.0],["gloss","Шероховатость",.12,1.8,.01,1.0],
		["uv_scale","Масштаб текстур",.2,4,.05,1.0]])
	if world.water_material != null:
		_group(7,world.water_material,[["shallow","Мелкая вода",0,0,0,Color(.34,.7,.67)],["deep","Глубокая вода",0,0,0,Color(.08,.35,.49)],
			["wave_speed","Скорость волн",0,3,.05,1.0],["wave_scale","Рельеф волн",0,3,.05,1.0],["foam_amount","Пена прибоя",0,2.5,.05,1.0]])
	if car.course is AlpineCourse:
		_group(6,world.ground_material,[["dry","Сухой песок",0,0,0,Color("#d9af70")],["wet_earth","Грязь",0,0,0,Color("#604532")],
			["shadow_snow","Тени на снегу",0,0,0,Color("#a8c3df")],["wetness","Влажность",0,1,.02,1.]])
		_group(7,car.course,[["drag","Сопротивление воды",.1,3.,.05],["wet_width","Ширина влажной полосы",3.5,5.,.05],
			["flow","Течение",0.,3.,.05],["snowline","Снег выше, м",15.,52.,.5]])
	if world.district != null:
		_group(10,world.ground_material,[["lawn","Газоны",0,0,0,Color(.69,.88,.57)],["tarmac","Асфальт",0,0,0,Color(.61,.65,.70)],["road_paint","Разметка",0,1,.02,1.0]])
		_group(10,world.district.facades,[["albedo_color","Оттенок застройки"]])
		_group(10,world.district.crop_material,[["foliage","Цвет кукурузы",0,0,0,Color(.83,.92,.65)],
			["wind","Ветер в поле",0,3,.05,.8],["deflection","Наклон стеблей",0,1.6,.05,1.]])
		_scope += "/forest"
		_group(10,world.district.trees.multimesh.mesh.surface_get_material(0),[["albedo_color","Оттенок леса"]])
		_scope += "/palms"
		_group(10,world.district.palms.multimesh.mesh.surface_get_material(0),[["albedo_color","Оттенок пальм"]])
	_scope = "camera/"+car.course.key if car.course is AlpineCourse else "camera"
	_group(8,camera,[["zoom","Общий план",.5,2,.02],["chase_distance","Дистанция сзади, м",4,20,.1],
		["chase_height","Высота сзади, м",1.1,8,.1],["chase_fov","Поле зрения сзади, °",35,94,1],
		["cabin_fov","Поле зрения в кабине, °",42,100,1],["prediction","Упреждение, с",0,.68,.01],
		["follow_speed","Скорость слежения",1,16,.1]])
	_scope = "impact"
	_group(12,car.impact,[
		["strength","Множитель урона",0,2.5,.01],["impact_depth","Глубина складок",.05,1.6,.01],
		["shake","Толчок камеры",0,1.5,.05],["rebound_time","Разрыв контакта, с",.075,.5,.005],
		["ground","Грунт",0,1.5,.01],["steel","Отбойник",0,1.5,.01],["timber","Доски",0,1.5,.01],
		["pickup","Защита пикапа · множитель",.4,1.3,.01],
		["scratch","Потёртость, км/ч",1,8,.5],["dent","Вмятина, км/ч",9,18,.5],
		["fold","Залом, км/ч",19,32,.5],["crush","Смятие, км/ч",33,55,.5],
		["total","Потеря хода, км/ч",56,110,.5]])
	_scope = "filter"
	_group(11,looks,[["mode","Стиль",0,RallyLooks.NAMES.size()-1,1,0.]])
	_group(11,looks.fx,RallyLooks.SCHEMA)
	if not _loaded_once:
		_loaded_once = true
		var cfg := ConfigFile.new()
		if cfg.load(path)==OK:
			slot = clampi(int(cfg.get_value("ui","active",0)),0,2)
			_slots.select(slot)
			_read(cfg)
	_apply_all()
	_select.clear()
	for i: int in [13]+range(13)+[14,15]:
		if _section_exists(i):
			_select.add_item(SECTIONS[i],i)
	show_section(section if _section_exists(section) else 0)


func _group(page: int,target: Object,schema: Array) -> void:
	if target==null:
		return
	for row: Array in schema:
		var key := _scope+"/"+str(row[0])
		var initial: Variant = row[5] if row.size()>5 else target.get(row[0])
		entries[key] = {"target":target,"name":row[0],"label":row[1],"default":initial,"page":page,"schema":row}


func _section_exists(index: int) -> bool:
	for entry: Dictionary in entries.values():
		if entry.page==index:
			return true
	return false


func _apply_all() -> void:
	for key: String in entries:
		if key.begins_with("admin/act"):
			values[key] = entries[key].default
			continue
		change(key,values.get(key,entries[key].default))
	_car.set_payload(_car.payload_kg)


func change(key: String,raw: Variant) -> void:
	if not entries.has(key):
		return
	var e: Dictionary = entries[key]
	var v: Variant = e.default
	if v is float:
		if (raw is float or raw is int) and is_finite(float(raw)):
			v = clampf(float(raw),e.schema[2],e.schema[3])
	elif typeof(raw)==typeof(v):
		v = raw
	values[key] = v
	if e.name=="sun_altitude":
		_world.sun.rotation_degrees.x = -v
	elif e.name=="sun_bearing":
		_world.sun.rotation_degrees.y = v
	elif e.target is ShaderMaterial:
		e.target.set_shader_parameter(e.name,v)
	else:
		e.target.set(e.name,v)
	if e.target is AlpineCourse:
		if e.name=="wet_width": _world.ground_material.set_shader_parameter("belt",v)
		if e.name=="snowline": _world.ground_material.set_shader_parameter("snowline",v)
		if e.name=="flow" and e.target.leg==2: _world.water_material.set_shader_parameter("current",v)
	if e.name in ["com_y","mass_kg"]:
		_car.set_payload(_car.payload_kg)


func _turn(direction: int) -> void:
	var next := posmod(_select.selected+direction,_select.item_count)
	show_section(_select.get_item_id(next))


func show_section(index: int) -> void:
	if _query!="":
		_query = ""
		_search.text = ""
	section = index
	_select.select(_select.get_item_index(index))
	_scroll.scroll_vertical = 0
	rebuild()


func rebuild() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_tabs_refresh()
	if _query=="" and admin!=null:
		for a: Array in admin.actions(section):
			if not (a[1] as Callable).is_valid():
				_rows.add_child(_text(a[0],13,MUTED,false))
				continue
			var cmd := _button(a[0],func() -> void: (a[1] as Callable).call(); rebuild())
			cmd.custom_minimum_size.y = 34
			_rows.add_child(cmd)
	var shown_page := -1
	for key: String in entries:
		var e: Dictionary = entries[key]
		if _query=="":
			if e.page != section:
				continue
		elif not (_query in String(e.label).to_lower() or _query in String(SECTIONS[e.page]).to_lower()):
			continue
		if _query!="" and e.page!=shown_page:
			shown_page = e.page
			var cap := _text(String(SECTIONS[e.page]).to_upper(),12,RUST,false)
			cap.add_theme_font_override("font",P.font("head"))
			_rows.add_child(cap)
		var value: Variant = values.get(key,e.default)
		var changed: bool = typeof(value)==typeof(e.default) and value!=e.default
		if value is float and e.default is float: changed = absf(value-e.default)>1e-4
		var row := _line(_rows)
		var name_label := _text(e.label,14,RUST if changed else WHITE,true)
		row.add_child(name_label)
		if e.schema.size()>6 and e.schema[6] is Array:
			var pick := OptionButton.new()
			for label: String in e.schema[6]: pick.add_item(label)
			pick.select(int(value))
			pick.focus_mode = Control.FOCUS_NONE
			pick.item_selected.connect(func(n: int) -> void: change(key,float(n)))
			row.add_child(pick)
			continue
		if key=="filter/mode":
			var menu := OptionButton.new()
			for label in RallyLooks.NAMES: menu.add_item(label)
			menu.select(int(looks.mode))
			menu.focus_mode = Control.FOCUS_NONE
			menu.item_selected.connect(set_style)
			row.add_child(menu)
			continue
		if value is Color:
			var swatch := ColorPickerButton.new()
			swatch.color = value
			swatch.edit_alpha = false
			swatch.custom_minimum_size = Vector2(112,29)
			swatch.color_changed.connect(func(c: Color) -> void: change(key,c))
			row.add_child(swatch)
		elif value is bool:
			var check := CheckButton.new()
			check.button_pressed = value
			check.focus_mode = Control.FOCUS_NONE
			check.toggled.connect(func(on: bool) -> void: change(key,on))
			row.add_child(check)
		else:
			var number := SpinBox.new()
			number.min_value = e.schema[2]
			number.max_value = e.schema[3]
			number.step = e.schema[4]
			number.value = value
			number.custom_minimum_size = Vector2(100,29)
			number.add_theme_font_size_override("font_size",15)
			number.get_line_edit().add_theme_font_size_override("font_size",15)
			number.get_line_edit().add_theme_font_override("font",P.font("num"))
			number.get_line_edit().add_theme_color_override("font_color",RUST if changed else WHITE)
			row.add_child(number)
			var slider := HSlider.new()
			slider.min_value = number.min_value
			slider.max_value = number.max_value
			slider.step = number.step
			slider.value = number.value
			slider.focus_mode = Control.FOCUS_NONE
			slider.custom_minimum_size.y = 13
			slider.add_theme_stylebox_override("grabber_area",_style(RUST if changed else Color("#8C8270"),2))
			slider.add_theme_stylebox_override("grabber_area_highlight",_style(RUST,2))
			number.share(slider)
			number.value_changed.connect(func(n: float) -> void:
				change(key,n)
				var on: bool = absf(n-float(e.default))>1e-4
				name_label.add_theme_color_override("font_color",RUST if on else WHITE)
				number.get_line_edit().add_theme_color_override("font_color",RUST if on else WHITE))
			_rows.add_child(slider)
		row.add_child(_button("↺",func() -> void: change(key,e.default); rebuild()))


func _read(cfg: ConfigFile) -> void:
	values.clear()
	var group := "preset"+str(slot)
	if cfg.has_section(group):
		for key in cfg.get_section_keys(group):
			values[key] = cfg.get_value(group,key)


func save_profile() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err!=OK and err!=ERR_FILE_NOT_FOUND:
		_status.text = "Ошибка чтения профилей"
		return
	var group := "preset"+str(slot)
	if cfg.has_section(group):
		cfg.erase_section(group)
	for key: String in values:
		if not key.begins_with("admin/act"): cfg.set_value(group,key,values[key])
	cfg.set_value("ui","active",slot)
	_status.text = "Профиль сохранён" if cfg.save(path)==OK else "Ошибка записи"


func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path)!=OK or not cfg.has_section("preset"+str(slot)):
		_status.text = "Профиль пока пуст"
		return
	_read(cfg)
	_apply_all()
	rebuild()
	_status.text = "Профиль загружен"


func set_style(index: int) -> void:
	var old := int(looks.mode)
	for row in RallyLooks.SCHEMA:
		var name_key: String = row[0]
		if name_key!="compare":
			values["style%d/" % old+name_key] = values["filter/"+name_key]
	change("filter/mode",float(index))
	_style_defaults(index,true)
	if visible: rebuild()


func _style_defaults(index: int,remember: bool) -> void:
	for row in RallyLooks.SCHEMA:
		var setting: String = row[0]
		var value: Variant = RallyLooks.STYLE[index].get(setting,row[5])
		if remember:
			value = values.get("style%d/" % index+setting,value)
		change("filter/"+setting,value)


func reset_page() -> void:
	if section==11:
		_style_defaults(int(looks.mode),false)
		rebuild()
		_status.text = "Стиль сброшен"
		return
	for key: String in entries:
		if entries[key].page==section:
			change(key,entries[key].default)
	rebuild()
	_status.text = "Раздел сброшен"


func reset_all() -> void:
	values.clear()
	_apply_all()
	rebuild()
	_status.text = "Сброшено. Сохраните профиль"


func _line(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",7)
	parent.add_child(line)
	return line


func _text(caption: String,px: int,color: Color,expand: bool) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_size_override("font_size",px)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button(caption: String,callback: Callable,active := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size",13)
	button.add_theme_font_override("font",P.font("head"))
	var fill := RUST if active else Color("#EFE0BE")
	var ink := Color("#FFF6E3") if active else INK
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		button.add_theme_color_override(state,ink)
	button.add_theme_stylebox_override("normal",_box(fill,Color("#151310"),2,3))
	button.add_theme_stylebox_override("hover",_box(fill.lightened(.08),Color("#151310"),2,3))
	button.add_theme_stylebox_override("pressed",_box(fill.darkened(.1),Color("#151310"),2,0))
	button.custom_minimum_size = Vector2(34,30)
	button.pressed.connect(callback)
	return button


## Flat poster box: fill, hard border, hard offset shadow (no blur).
func _box(fill: Color,border: Color,width := 2,shadow := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(3)
	b.set_content_margin_all(5)
	if shadow>0:
		b.shadow_color = Color("#151310")
		b.shadow_offset = Vector2(shadow,shadow)
	return b


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = P.font("body")
	t.default_font_size = 14
	var field := _box(INK2,Color("#5A5046"),1)
	for type in ["LineEdit","SpinBox"]:
		t.set_stylebox("normal",type,field)
		t.set_stylebox("focus",type,_box(INK2,RUST,2))
		t.set_color("font_color",type,WHITE)
		t.set_color("font_placeholder_color",type,MUTED)
	t.set_stylebox("normal","OptionButton",_box(INK2,Color("#5A5046"),1))
	t.set_stylebox("hover","OptionButton",_box(INK2.lightened(.08),RUST,1))
	t.set_stylebox("pressed","OptionButton",_box(INK2,RUST,2))
	t.set_color("font_color","OptionButton",WHITE)
	t.set_color("font_hover_color","OptionButton",WHITE)
	t.set_stylebox("slider","HSlider",_box(Color("#4A4239"),Color(0,0,0,0),0))
	t.set_stylebox("panel","PopupMenu",_box(INK,Color("#EDE1C8"),2))
	t.set_color("font_color","PopupMenu",WHITE)
	t.set_color("font_hover_color","PopupMenu",Color("#FFF6E3"))
	t.set_stylebox("hover","PopupMenu",_box(RUST,Color(0,0,0,0),0))
	t.set_color("font_color","CheckButton",WHITE)
	t.set_color("font_color","Label",WHITE)
	return t


func _style(color: Color,radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(5)
	return style
