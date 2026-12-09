class_name RallyAtlas
extends Control
## Paused itinerary and results. All coordinates use the same XZ data as the track.
const INK := Color("#0b2028")
const PANEL := Color("#112d35")
const SEA := Color("#16586e")
const MINT := Color("#84f1ca")
const TEXT := Color("#f3f8ef")
const LOW := Color("#a1bdbe")
const GOLD := Color("#ffbf81")
const BORDER := Color("#35535a")
const FRAME := Vector2(1160,648)
const CHART := Rect2(30,97,516,364)
var game: SaltArcRally
var selection := 0
var report := false
var choices: Array[Button] = []
var play: Button
var manual: Button
var demo: Button
var alpine: Button
var back: Button
var resume: Button
var again: Button
var browse: Button
var next: Button
var _root := Control.new()
var _bold := SystemFont.new()
var _normal: Font
var _rest := RallyHud._style(PANEL,BORDER,9)
var _hover := RallyHud._style(Color("#235259"),MINT,9)
var _active := RallyHud._style(MINT,MINT,9)
var _board := RallyHud._style(INK,BORDER,20)
var _origin := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_bold.font_names = PackedStringArray(["Avenir Next","Arial","Noto Sans"])
	_bold.font_weight = 700
	_normal = get_theme_default_font()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	for i in RallyTour.COUNT:
		var row := i/2
		var y := 121+row*42 if i<8 else (322+(row-4)*42 if i<12 else 438+(row-6)*42)
		var at := Vector2(573+282*(i%2),y)
		var button := _button("%02d    %s" % [i+1,RallyTour.title(i)],Rect2(at,Vector2(273 if i<14 else 555,36)),select.bind(i))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("h_separation",8)
		choices.append(button)
	play = _button("Начать здесь    ↵",Rect2(30,544,245,50),_launch.bind(false,false),true)
	alpine = _button("Альпы     I",Rect2(285,544,261,50),func(): game.alpine_ui.show_menu("chapter"))
	back = _button("В карьеру",Rect2(285,544,261,50),_exit)
	manual = _button("Проехать самому",Rect2(573,544,271,50),_launch.bind(true,false))
	demo = _button("Автопоказ    Y",Rect2(855,544,273,50),_launch.bind(true,true),true)
	resume = _button("За руль    Esc",Rect2(962,27,166,43),close)
	again = _button("Повторить    ↵",Rect2(573,544,271,50),_repeat,true)
	browse = _button("Локации    N",Rect2(855,544,273,50),open)
	next = _button("",Rect2(573,411,555,50),_next,true)
	resized.connect(_layout)
	_layout()


func _button(caption: String,frame: Rect2,action: Callable,accent := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = frame.position
	b.size = frame.size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",_bold)
	b.add_theme_font_size_override("font_size",16 if frame.size.y>39 else 15)
	b.add_theme_stylebox_override("normal",_active if accent else _rest)
	b.add_theme_stylebox_override("hover",_hover)
	b.add_theme_stylebox_override("pressed",_active)
	b.add_theme_color_override("font_color",INK if accent else TEXT)
	b.add_theme_color_override("font_hover_color",TEXT)
	b.add_theme_color_override("font_pressed_color",INK)
	b.pressed.connect(action)
	_root.add_child(b)
	return b


func _layout() -> void:
	_origin = ((size-FRAME)*.5).floor()
	_root.position = _origin
	queue_redraw()


func open() -> void:
	if game.garage.visible or game.sandbox: return
	if game.lab.visible:
		game._toggle_lab()
	if game.hud.help_open:
		game.hud.toggle_help()
	game.hud.clear_touch()
	report = false
	_show()
	select(game.tour.index if game.tour.active else (game.moving.index() if game.course.city else (13 if game.course.night else 12)))


func show_report() -> void:
	report = true
	_show()


func _show() -> void:
	get_tree().paused = true
	show()
	for b in choices:
		b.visible = not report
	manual.visible = not report
	demo.visible = not report
	play.visible = not report
	resume.visible = not report
	resume.text = "К итогам    Esc" if game.tour.done else "За руль    Esc"
	again.visible = report
	browse.visible = report
	next.visible = report and not game.tour.whole and game.tour.failure.is_empty()
	if next.visible:
		selection = game.tour.index
		next.text = "Дальше    /    " + RallyTour.title((selection+1)%RallyTour.COUNT)
	alpine.visible=not report and not game.tour.active
	back.visible = game.tour.active
	back.text = "Вернуться в карьеру"
	queue_redraw()


func close() -> void:
	if report:
		_exit()
	elif game.tour.done:
		show_report()
	else:
		hide()
		get_tree().paused = false


func _exit() -> void:
	hide()
	game.leave_tour()


func _launch(all: bool,auto: bool) -> void:
	hide()
	game.start_tour(selection,all,auto)


func _next() -> void:
	hide()
	game.start_tour((game.tour.index+1)%RallyTour.COUNT,false,false)


func _repeat() -> void:
	hide()
	game.start_tour(game.tour.first,game.tour.whole,game.tour.automatic)


func select(i: int) -> void:
	selection = wrapi(i,0,RallyTour.COUNT)
	for j in choices.size():
		var b := choices[j]
		b.add_theme_stylebox_override("normal",_active if j==selection else _rest)
		b.add_theme_color_override("font_color",INK if j==selection else TEXT)
		b.text = "   %02d    %s" % [j+1,RallyTour.title(j)]
	queue_redraw()


func _input(event: InputEvent) -> void:
	if game.chapter!=null or game.alpine_ui.menu!="": return
	if event is not InputEventKey or not event.pressed or event.echo or game._credits.visible or game.garage.visible or game.sandbox:
		return
	if event.is_action_pressed(&"atlas"):
		if not visible or report:
			open()
		else:
			close()
	elif not visible:
		return
	elif event.physical_keycode == KEY_ESCAPE or event.is_action_pressed(&"ui_cancel"):
		close()
	elif event.is_action_pressed(&"restart") or event.is_action_pressed(&"ui_accept"):
		if report:
			_repeat()
		else:
			_launch(false,false)
	elif report:
		return
	elif event.physical_keycode == KEY_Y:
		_launch(true,true)
	elif event.physical_keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		select(selection+int({KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-2,KEY_DOWN:2}[event.physical_keycode]))
	else:
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if report or selection in [12,13]:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in RallyTour.COUNT:
			if i not in [12,13] and (event.position-_origin).distance_to(_pin(i))<=15:
				select(i)
				accept_event()
				return


func _text(x: float,y: float,s: String,px: int,col: Color = TEXT,strong := true) -> void:
	draw_string(_bold if strong else _normal,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(.003,.026,.04,.76))
	draw_set_transform(_origin)
	draw_style_box(_board,Rect2(Vector2.ZERO,FRAME))
	draw_line(Vector2(30,82),Vector2(1128,82),BORDER)
	if report:
		_results()
		return
	_text(30,35,"SALT ARC    /    ФЛОРИДА",13,MINT)
	_text(30,67,"Карта локаций",28)
	_text(573,58,"15 этапов    /    3 машины    /    3 карты",16,LOW)
	_text(573,112,"01    ПЕРЕЕЗДЫ     /     CYBERTRUCK",13,MINT)
	_text(573,313,"02    БЕЗДОРОЖЬЕ     /     CYBERTRUCK",13,MINT)
	_text(573,429,"03    ГОНКИ И ПОЛЁТ     /     RALLY  +  ROADSTER",13,MINT)
	_text(30,495,"%02d   %s" % [selection+1,RallyTour.title(selection)],22)
	_text(30,521,RallyTour.description(selection),16,LOW,false)
	_text(573,535,"ПОЛНЫЙ ЦИКЛ    /    15 ЭТАПОВ",13,GOLD)
	_text(30,625,"Деньги и рекорды теста хранятся отдельно. При возвращении в карьеру незавершённый заказ начнётся с погрузки.",14,LOW,false)
	if selection in [12,13]:
		_circuit()
	else:
		_city()


func _project(p: Vector2) -> Vector2:
	return CHART.position+(p-Vector2(-232,-89))*CHART.size/Vector2(464,369)


func _pin(i: int) -> Vector2:
	return _project(Miami.STOPS[i] if i<8 else RallyTour.route(i)[0])


func _city() -> void:
	draw_rect(CHART,Color("#244439"))
	draw_rect(Rect2(CHART.position,Vector2(CHART.size.x,52)),Color("#c8ac78"))
	var ocean := PackedVector2Array([CHART.position,Vector2(CHART.end.x,CHART.position.y)])
	for x in range(232,-233,-4):
		ocean.append(_project(Vector2(x,RallyCourse.shore_z(x))))
	draw_colored_polygon(ocean,SEA)
	for x in range(-194,192,20):
		for z in [-3,21,61,85]:
			if absf(fposmod(float(x)+40.,80.)-40.) < 9.:
				continue
			draw_rect(Rect2(_project(Vector2(x,z)),Vector2(13,14)),Color("#43635a"))
	for z in range(124,265,12):
		for x in range(-146,-9,12):
			draw_circle(_project(Vector2(x+4*sin(z),z+3*cos(x))),6,Color("#19382f"))
	for x in range(14,148,5):
		draw_line(_project(Vector2(x,128)),_project(Vector2(x,227)),Color("#8a8748"),3.)
	for z in Miami.STREETS_Z:
		var edge := 176. if z>112. else 208.
		draw_line(_project(Vector2(-edge,z)),_project(Vector2(edge,z)),Color("#7c978f") if z<=112. else Color("#988668"),4.)
	for x in Miami.AVENUES:
		draw_line(_project(Vector2(x,-16)),_project(Vector2(x,112 if absf(x)==80 else 240)),Color("#7c978f"),4.)
	var forest := PackedVector2Array()
	for z in range(112,241,2):
		forest.append(_project(Vector2(-80.+18.*sin((z-112.)*.076),z)))
	draw_polyline(forest,Color("#ad9870"),3.,true)
	_text(42,111,"АТЛАНТИКА",10,Color("#ccedef"))
	_text(227,454,"МАЙАМИ",12,LOW)
	var line := PackedVector2Array()
	for point in RallyTour.route(selection):
		line.append(_project(point))
	draw_polyline(line,INK,8.,true)
	draw_polyline(line,MINT,4.,true)
	draw_circle(line[-1],8,GOLD,false,3.,true)
	for i in RallyTour.COUNT:
		if i in [12,13]:
			continue
		var p := _pin(i)
		var on := i == selection
		draw_circle(p,15. if on else 12.,MINT if on else INK,true,-1,true)
		draw_circle(p,15. if on else 12.,MINT if i<8 else GOLD,false,1.5,true)
		draw_string(_bold,p+Vector2(-13,4.5),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,26,13,INK if on else TEXT)


func _circuit() -> void:
	var course := RallyCourse.new(selection == 13)
	var points := PackedVector2Array()
	draw_rect(CHART,Color("#18333e") if course.night else Color("#85765b"))
	for i in range(1,10):
		var x := CHART.position.x+CHART.size.x*i*.1
		draw_line(Vector2(x,CHART.position.y),Vector2(x,CHART.end.y),Color(1,1,1,.08))
	for p in course.gates:
		points.append(RallyHud._plot(p,CHART,course.bounds))
	draw_polyline(points,INK,11,true)
	draw_polyline(points,MINT,5,true)
	for i in points.size():
		draw_circle(points[i],13.,INK,true,-1,true)
		draw_string(_bold,points[i]+Vector2(-13,5),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,26,14,GOLD if i==0 else TEXT)
	_text(47,126,course.title,18)


func _results() -> void:
	var t := game.tour
	var success := t.failure.is_empty()
	_text(30,35,"SALT ARC    /    РЕЗУЛЬТАТЫ",13,MINT)
	_text(30,67,("Цикл пройден" if t.whole else "Этап пройден") if success else "Заезд остановлен",28)
	_text(809,53,"АВТОПОКАЗ" if t.automatic else "ЗА РУЛЁМ",15,GOLD)
	_text(995,55,"%02d  /  %02d" % [t.results.size(),15 if t.whole else 1],23,MINT)
	if not t.whole and success:
		_single_result(t)
		return
	for i in t.results.size():
		var r: Dictionary = t.results[i]
		var x := 30 if i<8 else 573
		var y := 125+(i%8)*45
		draw_line(Vector2(x,y+13),Vector2(x+518,y+13),BORDER)
		_text(x,y,"%02d" % (r.id+1),15,LOW)
		_text(x+39,y,RallyTour.title(r.id),17)
		_text(x+258,y,"%d м" % roundi(r.metres),15,LOW)
		_text(x+343,y,RallyHud.format_time(r.race if r.race>0 else r.seconds),15,TEXT)
		if r.fee:
			_text(x+448,y,"+$%d" % r.fee,15,MINT)
		elif r.id == RallyTour.FLIGHT:
			_text(x+448,y,"%.1f м" % t.summit,15,MINT)
	_text(30,505,"%.2f км     /     %s     /     $%d" % [t.distance/1000.,RallyHud.format_time(t.seconds),t.cash],23,MINT)
	if not success:
		_text(573,505,t.failure,15,GOLD)
	_text(30,625,"Время гонок указано от старта до финиша. Итоговое время не включает паузы между этапами. Карьера сохранена.",14,LOW,false)


func _single_result(t: RallyTour) -> void:
	var r: Dictionary = t.results[0]
	if selection in [12,13]:
		_circuit()
	else:
		_city()
	_text(30,499,"%02d    %s" % [selection+1,RallyTour.title(selection)],23)
	_text(30,524,RallyTour.description(selection),15,LOW,false)
	_text(573,127,game.car.tune.model_name,25)
	var labels := ["Время гонки" if r.race > 0 else "Время в пути","Расстояние","Возвраты на трассу"]
	var data := [RallyHud.format_time(r.race if r.race>0 else r.seconds),"%d м" % roundi(r.metres),str(r.recoveries)]
	if r.fee:
		labels.append("Оплата за переезд")
		data.append("+$%d" % r.fee)
	elif selection==RallyTour.FLIGHT:
		labels.append("Высота полёта")
		data.append("%.1f м" % t.summit)
	for i in labels.size():
		var y := 186+i*55
		_text(573,y,labels[i],18,LOW,false)
		_text(908,y,data[i],21,MINT)
		draw_line(Vector2(573,y+15),Vector2(1128,y+15),BORDER)
	_text(30,625,"Следующий этап стартует в ручном режиме. В меню локаций можно запустить весь цикл.",14,LOW,false)
