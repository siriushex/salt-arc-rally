class_name RallyGarage
extends Control
const INK := Color("#091b24")
const TEXT := Color("#f1f5f1")
const COOL := Color("#8eeecb")
const LOW := Color("#a8bfc0")
const WARM := Color("#ffc389")
const TITLES := ["Salt Arc Rally","Roadster Rocket","Cybertruck"]
const TYPES := ["Ралли   /   компактный кузов","Tesla   /   полёт и посадка","Tesla   /   тяжёлый груз"]
const SURFACES := ["Бетонная стена","Ствол дерева","Отбойник","Деревянная секция"]
var game: SaltArcRally
var selected := 0
var recovery := ""
var surfaces := OptionButton.new()
var side := OptionButton.new()
var speed := HSlider.new()
var angle := HSlider.new()
var cargo := CheckButton.new()
var cards: Array[Button] = []
var confirm: Button
var test: Button
var _back: Button
var _rescue: Button
var _retry: Button
var _board := Control.new()
var _preview := SubViewportContainer.new()
var _view := SubViewport.new()
var _cam := Camera3D.new()
var _car: RallyVehicle
var _yaw := -.87
var _moving := true
var _bold := SystemFont.new()
var _rest := RallyHud._style(Color("#15343d"),Color("#35525b"),9)
var _hot := RallyHud._style(COOL,COOL,9)
var _hover := RallyHud._style(Color("#28545d"),COOL,9)
var _frame := RallyHud._style(INK,Color("#426069"),20)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_bold.font_names = PackedStringArray(["Avenir Next","Arial","Noto Sans"])
	_bold.font_weight = 700
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	_preview.position = Vector2(31,94)
	_preview.size = Vector2(680,358)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_preview)
	_view.size = Vector2i(680,358)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_preview.add_child(_view)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_studio()
	for i in 3:
		cards.append(_button("%d   %s" % [i+1,TITLES[i]],Rect2(31+i*230,473,220,46),choose.bind(i)))
	_back = _button("Закрыть    Esc",Rect2(944,26,174,42),close)
	confirm = _button("Выбрать машину    ↵",Rect2(31,544,680,53),_drive,true)
	for option in ["Нос по центру","Левый угол","Правый угол","Левое колесо","Корма"]:
		side.add_item(option)
	side.focus_mode = Control.FOCUS_NONE
	side.add_theme_stylebox_override("normal",_rest)
	side.add_theme_font_size_override("font_size",16)
	side.item_selected.connect(func(i: int) -> void:
		if i in [1,2,3]:
			surfaces.select(1)
			angle.value = 90.)
	_place(side,Vector2(713,26),Vector2(210,42))
	for item in SURFACES: surfaces.add_item(item)
	surfaces.focus_mode = Control.FOCUS_NONE
	surfaces.add_theme_stylebox_override("normal",_rest)
	surfaces.add_theme_font_size_override("font_size",17)
	_place(surfaces,Vector2(754,312),Vector2(364,42))
	for slider in [speed,angle]:
		slider.min_value = 10
		slider.max_value = 120 if slider==speed else 90
		slider.step = 5
		slider.value = 60 if slider==speed else 90
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(_v: float) -> void: queue_redraw())
		_place(slider,Vector2(754,400 if slider==speed else 475),Vector2(364,28))
	cargo.text = "8 вещей в кузове"
	cargo.focus_mode = Control.FOCUS_NONE
	_place(cargo,Vector2(754,503),Vector2(364,33))
	test = _button("Провести краш-тест",Rect2(754,544,364,53),_trial)
	_rescue = _button("Вернуть на дорогу    R",Rect2(292,380,272,50),_continue_run,true)
	_retry = _button("Повторить    ↵",Rect2(580,380,272,50),_restart)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	_board.position = ((size-Vector2(1150,654))*.5).floor()
	queue_redraw()


func _place(c: Control,p: Vector2,extent: Vector2) -> void:
	_board.add_child(c)
	c.position = p
	c.size = extent


func _button(label: String,rect: Rect2,action: Callable,accent := false) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",_bold)
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",_hot if accent else _rest)
	b.add_theme_stylebox_override("pressed",_hot)
	b.add_theme_stylebox_override("hover",_hover)
	b.add_theme_color_override("font_color",INK if accent else TEXT)
	b.add_theme_color_override("font_hover_color",TEXT)
	b.add_theme_color_override("font_pressed_color",INK)
	b.pressed.connect(action)
	_place(b,rect.position,rect.size)
	return b


func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#18323b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b7d3ec")
	env.ambient_light_energy = .47
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_horizon_color = Color("#c4e1f2")
	mat.sky_top_color = Color("#6987ba")
	mat.ground_bottom_color = Color("#0f1621")
	sky.sky_material = mat
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_cam.environment = env
	_view.add_child(_cam)
	_cam.fov = 28.
	var root := Node3D.new()
	_view.add_child(root)
	var stage := RallyArt.material(Color("#152632"),.69,.21)
	RallyArt.cylinder(root,Vector3(0,-.15,0),22.,.29,stage,96)
	var ring := TorusMesh.new()
	ring.inner_radius = 3.45
	ring.outer_radius = 3.49
	ring.rings = 128
	RallyArt.mesh(root,Vector3(0,.001,0),ring,RallyArt.luminous(Color("#56d6b4"),1.2))
	for i in 60:
		var axis := Basis(Vector3.UP,TAU*i/60.)
		var piece := RallyArt.box(root,axis*Vector3(0,0,3.67),Vector3(.024,.008,.20 if i%5==0 else .076),RallyArt.material(Color("#97b6b3")))
		piece.basis = axis
	for i in 3:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = [Vector3(-42,142,0),Vector3(-22,-30,0),Vector3(-35,63,0)][i]
		light.light_color = [Color("#fff2dd"),Color("#a0daff"),Color("#9fffed")][i]
		light.light_energy = [1.42,.83,.45][i]
		light.shadow_enabled = i==0
		root.add_child(light)


func choose(i: int) -> void:
	selected = wrapi(i,0,3)
	cargo.visible = selected==2
	for k in 3:
		cards[k].add_theme_stylebox_override("normal",_hot if k==selected else _rest)
		cards[k].add_theme_color_override("font_color",INK if k==selected else TEXT)
	if is_instance_valid(_car):
		_view.remove_child(_car)
		_car.queue_free()
	_car = RallyVehicle.new()
	_car.freeze = true
	_car.tune = game.PROFILES[selected].duplicate() as RallyTuning
	_car.course = game.course
	_view.add_child(_car)
	_car.position.y = _car.tune.ride_height()
	var art := RallyCarArt.new()
	art.vehicle = _car
	_car.add_child(art)
	var key := "vehicle/"+_car.tune.model_name+"/albedo_color"
	art.body_paint.albedo_color = game.lab.values.get(key,art.body_paint.albedo_color)
	for i_w in 4:
		_car.wheels[i_w].length = _car.position.y+_car.mounts[i_w].y-_car.tune.wheel_radius
	_yaw = -.87
	_moving = true
	_process(0.)
	queue_redraw()


func _process(dt: float) -> void:
	if not visible or not recovery.is_empty() or not is_instance_valid(_car): return
	if _moving: _yaw += dt*.155
	var d := [7.75,8.55,10.9][selected] as float
	var height := _car.tune.ride_height()
	_cam.look_at_from_position(Vector3(sin(_yaw)*d,d*.305,-cos(_yaw)*d),Vector3.UP*(height+.1))


func open(reason := "") -> void:
	if game.tour.active and reason.is_empty(): return
	if game.lab.visible: game._toggle_lab()
	if game.hud.help_open: game.hud.toggle_help()
	game.hud.clear_touch()
	recovery = reason
	for c in _board.get_children():
		c.visible = (c==_rescue or c==_retry) == (not recovery.is_empty())
	show()
	get_tree().paused = true
	if recovery.is_empty():
		choose(game.vehicle_index)
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		confirm.text = "Вернуться к игре    ↵" if game.sandbox else "Выбрать машину    ↵"
		_back.text = "К заезду    Esc" if game.sandbox else "Закрыть    Esc"
	queue_redraw()


func close() -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	get_tree().paused = false
	hide()


func _drive() -> void:
	close()
	game.exit_range(selected)


func _trial() -> void:
	close()
	game.start_range(selected,surfaces.selected,speed.value,angle.value)


func _continue_run() -> void:
	close()
	game.recover()


func _restart() -> void:
	close()
	game.restart_run()


func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT)!=0 and recovery.is_empty():
		if Rect2(_preview.position,_preview.size).has_point(event.position-_board.position):
			_moving = false
			_yaw -= event.relative.x*.012
	if event is not InputEventKey or not event.pressed or event.echo: return
	if not recovery.is_empty():
		if event.is_action_pressed(&"recover"): _continue_run()
		elif event.is_action_pressed(&"restart"): _restart()
	elif event.physical_keycode==KEY_Z:
		close()
		game._styles()
	elif event.physical_keycode==KEY_X:
		close()
		game.lab.set_style((int(game.looks.mode)+1)%RallyLooks.NAMES.size())
		game._notice(RallyLooks.NAMES[int(game.looks.mode)])
	elif event.physical_keycode in [KEY_ESCAPE,KEY_G]:
		close()
	elif event.physical_keycode in [KEY_1,KEY_2,KEY_3]:
		choose(event.physical_keycode-KEY_1)
	elif event.physical_keycode in [KEY_LEFT,KEY_RIGHT]:
		choose(selected+(-1 if event.physical_keycode==KEY_LEFT else 1))
	elif event.is_action_pressed(&"restart"):
		_drive()
	get_viewport().set_input_as_handled()


func _text(x: int,y: int,s: String,px: int,col: Color = TEXT) -> void:
	draw_string(_bold,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(.005,.018,.028,.77))
	draw_set_transform(_board.position)
	if not recovery.is_empty():
		draw_style_box(_frame,Rect2(263,205,624,251))
		_text(293,249,"АВАРИЙНОЕ ВОССТАНОВЛЕНИЕ",14,WARM)
		_text(293,294,recovery,29)
		var detail := "Уцелевший груз останется на машине." if game.moving!=null and game.moving.loaded else "Управление и тяга восстановятся."
		_text(293,330,detail,16,LOW)
		_text(293,355,"Ремонт бесплатный. На панелях останутся вмятины.",15,LOW)
		return
	draw_style_box(_frame,Rect2(0,0,1150,654))
	_text(31,35,"SALT ARC    /    ФЛОРИДА",13,COOL)
	_text(31,70,"Гараж",30)
	_text(177,59,"Потяните машину мышью для обзора",14,LOW)
	_text(590,54,"Точка удара",15,COOL)
	_text(754,117,"%02d   /   03" % (selected+1),14,COOL)
	_text(754,159,TITLES[selected],29)
	_text(754,188,TYPES[selected],16,LOW)
	var t := _car.tune
	_text(754,222,"%d кг     ·     база %.2f м" % [roundi(t.mass_kg),t.wheelbase],20)
	draw_line(Vector2(754,251),Vector2(1118,251),Color("#426069"))
	_text(754,288,"КРАШ-ТЕСТ    /    БЕЗ ЗАПИСИ В КАРЬЕРУ",14,WARM)
	_text(754,391,"Скорость разгона       %d км/ч" % roundi(speed.value),16)
	_text(754,465,"Угол к преграде           %d°" % roundi(angle.value),16)
	_text(31,631,"Смена машины начнёт текущий заказ заново.    X   сменить стиль графики      Z   настроить шейдеры",15,LOW)
