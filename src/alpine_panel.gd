class_name AlpinePanel
extends Control

const INK:=Color("#142634")
const SMOKE:=Color("#122432eb")
const GOLD:=Color("#ff982f")
const MILK:=Color("#fff8ed")
const MIST:=Color("#b1cbd1")
const SEA:=Color("#86ead1")
const TILE:=Color("#274253")
const SUB:=["75 м полёта  /  240 м по виноградникам","480 м вдоль озера  /  объезд +65 м","760 м до гостиницы  /  объезд +90 м"]
const CARS:=["Белая Roadster  ·  Холодильник","Cybertruck  ·  Мебель","Cybertruck  ·  Мебель и сыр"]
var g: SaltArcRally
var menu:=""
var zones:={}
var touches:={}
var bold:=SystemFont.new()
var touch:=false
## The photo «Довезли!» is taken without the HUD.
var hide_hud:=false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	process_mode=PROCESS_MODE_ALWAYS
	bold.font_names=PackedStringArray(["Avenir Next","Arial","Noto Sans"])
	bold.font_weight=700
	touch=DisplayServer.is_touchscreen_available()


func _process(_dt: float) -> void:
	if g.chapter!=null or menu!="" or not zones.is_empty(): queue_redraw()


func show_menu(kind: String) -> void:
	if g.sandbox or g.tour.active or g.garage.visible: return
	if g.lab.visible: g._toggle_lab()
	if g.hud.help_open: g.hud.toggle_help()
	g.atlas.hide()
	clear_pedals()
	menu=kind
	g.get_tree().paused=kind!=""
	queue_redraw()


func clear_pedals() -> void:
	touches.clear()
	if g.chapter!=null:
		g.chapter.steering=0.
		g.chapter.throttle=0.
		g.chapter.brake=0.


func _label(x: float,y: float,line: String,px:=21,col:=MILK,heavy:=false) -> void:
	draw_string(bold if heavy else get_theme_default_font(),Vector2(x,y),line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)


func _box(r: Rect2,col: Color) -> void:
	draw_style_box(RallyHud._style(col,col,13),r)


func _button(id: String,r: Rect2,line: String,primary:=false,px:=20) -> void:
	zones[id]=r
	var active:=r.has_point(get_local_mouse_position()) or id in touches.values()
	_box(r,(MILK if active else GOLD) if primary else (Color("#3c5f6a") if active else TILE))
	draw_string(bold,r.position+Vector2(0,r.size.y*.5+px*.34),line,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,px,INK if primary else MILK)


func _draw() -> void:
	zones.clear()
	var x:=size.x*.5
	var y:=size.y*.5
	if menu!="" and g.chapter is MoveRun:
		MoveHud.menu(self,g.chapter)
		return
	if menu!="":
		draw_rect(Rect2(Vector2.ZERO,size),Color("#0d1926ac"))
		var a:=x-493.
		var b:=y-292.
		_box(Rect2(a,b,986,584),SMOKE)
		_label(a+42,b+54,"M O V E R     /     А Л Ь П Ы                                  01    •    02    •    03",18,GOLD,true)
		_label(a+40,b+111,"К открытию гостиницы" if menu=="chapter" else "Перерыв в пути",43,MILK,true)
		if menu=="chapter":
			for i in 3:
				var top:=b+142.+i*94.
				_box(Rect2(a+39,top,908,84),TILE)
				_label(a+58,top+54,"0%d" % (i+1),32,SEA,true)
				_label(a+132,top+35,AlpineCourse.NAMES[i],24,MILK,true)
				_label(a+132,top+64,CARS[i],17,MIST)
				_label(a+521,top+49,SUB[i],16,MIST)
				_button(str(i),Rect2(a+856,top+12,76,60),"→",true,28)
				zones[str(i)]=Rect2(a+39,top,908,84)
			_label(a+42,b+454,"Начните с площади, чтобы привезти в отель именно свой груз.",19,MIST)
			_button("0",Rect2(a+40,b+487,327,62),"Начать главу     ↵",true)
			zones["first"]=Rect2(a+39,b+142,908,84)
			_button("auto",Rect2(a+380,b+487,293,62),"Автопоказ     Y")
			_button("exit",Rect2(a+686,b+487,260,62),"В карьеру     Esc")
		else:
			_label(a+42,b+176,"WASD  /  стрелки     ·     Газ, тормоз и руль                  R     ·     К воротам",22)
			_label(a+42,b+224,"C    Камера       K    Настройки       Z    Шейдеры       X    Сменить стиль",22)
			_label(a+42,b+272,"O    Автопилот       B    Ветка автопилота       F    Кнопки на экране",22)
			_button("resume",Rect2(a+40,b+337,430,76),"Продолжить    Esc",true)
			_button("retry",Rect2(a+493,b+337,450,76),"Заново    T")
			_button("chapter",Rect2(a+40,b+438,430,76),"Выбрать уровень    I")
			_button("exit",Rect2(a+493,b+438,450,76),"В карьеру")
		return
	var r:=g.chapter
	if r==null or g.lab.visible: return
	if r is MoveRun:
		MoveHud.draw(self,r)
		_result_ticks(r)
		return
	var value:=100+int(r.duck)*20 if r.leg==0 else (r.bed.value if r.leg==1 else 80+10*r.bed.manifest().size())
	var meta:="Утёнок  +$20" if r.leg==0 and r.duck else ("Холодильник" if r.leg==0 else "%d шт.   ·   %d кг" % [r.bed.manifest().size(),roundi(r.bed.kilograms)+(12 if r.leg==2 else 0)])
	if r.phase==AlpineRun.Phase.RESULT:
		if r.replay>0.:
			_button("skip",Rect2(32,30,282,57),"▶   Повтор     ·     Пропустить")
			return
		_box(Rect2(x-527,size.y-199,1054,173),SMOKE)
		_label(x-498,size.y-151,"0%d    /    %s      +$%d" % [r.leg+1,r.c.title,r.fee],30,MILK,true)
		var outcome:="Теперь заберите нашу гостиную"
		if r.leg==1: outcome="На склад принято %d шт.%s" % [r.delivered.size(),"   ·   Премия 20%" if r.time<=30. else ""]
		if r.leg==2: outcome=("ТВ на месте" if 6 in r.delivered else "Пульт ищет телевизор")+("   ·   Горит торшер" if 7 in r.delivered else "   ·   Включили верхний свет")
		_label(x-497,size.y-112,outcome+"      /      %.1f с      /      Всего $%d" % [r.time,r.paid],19,SEA)
		_button("next",Rect2(x-498,size.y-90,295,48),"К уровням    ↵" if r.leg==2 else "Дальше    ↵",true)
		_button("retry",Rect2(x-190,size.y-90,216,48),"Заново    T")
		_button("replay",Rect2(x+38,size.y-90,214,48),"Повтор    V")
		_button("exit",Rect2(x+265,size.y-90,225,48),"В карьеру")
		return
	if size.aspect()<.85:
		_button("pause",Rect2(38,46,145,145),"Ⅱ",false,58)
		_box(Rect2(x-211,46,422,148),SMOKE)
		draw_string(bold,Vector2(x-211,119),"%02d:%05.2f" % [int(r.time/60.),fmod(r.time,60.)],HORIZONTAL_ALIGNMENT_CENTER,422,66,MILK)
		draw_string(bold,Vector2(x-211,173),"КП   %d / %d" % [r.gate,r.c.gates.size()],HORIZONTAL_ALIGNMENT_CENTER,422,34,MIST)
		_box(Rect2(size.x-352,46,318,145),SMOKE)
		_label(size.x-317,113,"$%d" % value,57,GOLD,true)
		_label(size.x-317,163,meta,30,MILK)
		_box(Rect2(x-425,215,850,102),SMOKE)
		draw_string(bold,Vector2(x-425,279),r.objective(),HORIZONTAL_ALIGNMENT_CENTER,850,38,MILK)
		draw_rect(Rect2(x-405,304,810.*clampf(r.station/r.c.length,0.,1.),7),GOLD)
		if r.phase==AlpineRun.Phase.PACK:
			_button("start",Rect2(x-318,size.y-324,636,194),"Старт",true,76)
		else:
			for i in 4:
				var left:=44.+i*257. if i<2 else size.x-540.+(i-2)*257.
				_button(["left","right","brake","gas"][i],Rect2(left,size.y-299,236,231),["◀","▶","Тормоз","Газ"][i],i==3,49)
			_box(Rect2(size.x-339,size.y-480,295,133),SMOKE)
			_label(size.x-306,size.y-391,"%d км/ч" % roundi(r.car.speed*3.6),47,MILK,true)
			_button("pilot",Rect2(44,size.y-469,354,112),"За руль" if r.automatic else "Автопилот",false,43)
		if r.automatic and r.leg>0 and r.station<r.c.fork+5.:
			_button("branch",Rect2(x-259,340,518,107),"Объезд" if r.bypass else "Короткий путь",false,43)
		return
	_button("pause",Rect2(26,23,68,66),"Ⅱ",false,26)
	_box(Rect2(106,23,287,66),SMOKE)
	_label(125,50,"0%d    /    КП   %d из %d" % [r.leg+1,r.gate,r.c.gates.size()],17,MIST,true)
	_label(125,78,"%02d:%05.2f" % [int(r.time/60.),fmod(r.time,60.)],24,MILK,true)
	_label(260,77,"%d км/ч" % roundi(r.car.speed*3.6),18,MILK)
	_box(Rect2(x-230,23,460,66),SMOKE)
	draw_rect(Rect2(x-213,79,426.*clampf(r.station/r.c.length,0.,1.),4),GOLD)
	draw_string(bold,Vector2(x-230,63),r.objective(),HORIZONTAL_ALIGNMENT_CENTER,460,21,MILK)
	_box(Rect2(size.x-301,23,274,66),SMOKE)
	_label(size.x-282,63,"$%d" % value,27,GOLD,true)
	_label(size.x-188,62,meta,17,MILK)
	if r.phase==AlpineRun.Phase.PACK:
		_button("start",Rect2(x-155,size.y-127,310,81),"Старт     ↵",true,30)
		_label(x-131,size.y-18,"Берём то, что уже в кузове",17,MILK,true)
	elif touch:
		for i in 4:
			var left:=32.+i*148. if i<2 else size.x-310.+(i-2)*148.
			_button(["left","right","brake","gas"][i],Rect2(left,size.y-172,134,141),["◀","▶","Тормоз","Газ"][i],i==3,25)
	else:
		_button("pilot",Rect2(26,size.y-69,233,46),"Взять руль    O" if r.automatic else "Автопилот    O")
		_box(Rect2(size.x-345,size.y-69,318,46),SMOKE)
		_label(size.x-325,size.y-39,"WASD    Руль и газ      R    К КП",17,MILK,true)
	if r.automatic and r.leg>0 and r.station<r.c.fork+5.:
		_button("branch",Rect2(26,103,258,47),"B   Через объезд" if r.bypass else "B   Короткий путь")


func _action(key: String) -> void:
	var r:=g.chapter
	match key:
		"first","0","1","2","auto": g.play_alpine(0 if key in ["auto","first"] else int(key),key=="auto")
		"pause","chapter": show_menu(key)
		"exit": g.leave_alpine()
		"resume": show_menu("")
		"lab":
			show_menu("")
			g._toggle_lab()
		"pilot": r.automatic=not r.automatic
		"branch": r.bypass=not r.bypass
		"start": r.depart()
		"retry":
			if menu!="": show_menu("")
			r.again()
		"next": r.advance()
		"replay": r.play_replay()
		"up0","up1","up2":
			if r is MoveRun: (r as MoveRun).buy(int(key.substr(2)))
		"skipfly":
			if r is MoveRun: (r as MoveRun).skip_intro()
		"wait": pass
		"more": (r as MoveRun).more()
		"skip": (r as MoveRun).skip()
		"takeoff": (r as MoveRun).take_off()
		"pippo": (r as MoveRun).toggle_pippo()
		"flight": (r as MoveRun).toggle_ride_flight()
		"ride":
			show_menu("")
			(r as MoveRun).ride()
		"order":
			show_menu("")
			(r as MoveRun).to_order()
		"camera": (r as MoveRun).cycle_view()
		"skip":
			r.replay=.001
			r._replay_tick(.02)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if g==null or g.sandbox or g.tour.active or g.garage.visible: return
	var r:=g.chapter
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key=event.physical_keycode if event.physical_keycode!=0 else event.keycode
		if k==KEY_I and not g.lab.visible and not r is MoveRun: show_menu("chapter")
		elif menu!="":
			if k==KEY_ESCAPE: _action("resume" if menu=="pause" else "exit")
			elif k==KEY_ENTER: _action("resume" if menu=="pause" else "0")
			elif k==KEY_Y and menu=="chapter": _action("auto")
			elif k==KEY_T and menu=="pause": _action("retry")
			elif k in [KEY_1,KEY_2,KEY_3] and menu=="chapter": _action(str(k-KEY_1))
		elif r==null: return
		elif k==KEY_K or (k==KEY_ESCAPE and g.lab.visible): g._toggle_lab()
		elif g.lab.visible: return
		elif k==KEY_ESCAPE: show_menu("pause")
		elif k==KEY_O: _action("pilot")
		elif k==KEY_B: _action("branch")
		elif k==KEY_F: touch=not touch
		elif k==KEY_V and not r is MoveRun: r.play_replay()
		elif k==KEY_X: g.lab.set_style((int(g.looks.mode)+1)%RallyLooks.NAMES.size())
		elif k==KEY_Z and not (r is MoveRun and r.free_ride and r.car.flying): g._styles()
		elif k==KEY_C and r is MoveRun: r.cycle_view()
		elif k==KEY_C and r.phase!=AlpineRun.Phase.RESULT: g._toggle_camera()
		elif k==KEY_R: r.rescue()
		elif k==KEY_T: _action("retry")
		elif r is MoveRun and k==KEY_E: _action("flight")
		elif r is MoveRun and k==KEY_Q and not r.free_ride: _action("pippo")
		elif r is MoveRun and k in [KEY_W,KEY_UP] and r.phase==AlpineRun.Phase.PACK and (r as MoveRun).asking: _action("more")
		elif r is MoveRun and k in [KEY_S,KEY_DOWN] and r.phase==AlpineRun.Phase.PACK and (r as MoveRun).asking: _action("skip")
		elif r is MoveRun and k==KEY_BACKSPACE and r.phase==AlpineRun.Phase.PACK: _action("takeoff")
		elif r is MoveRun and k in [KEY_ENTER,KEY_SPACE] and (r as MoveRun).free_ride and r.phase in [AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP]: _action("order")
		elif k in [KEY_ENTER,KEY_SPACE]:
			if r.replay>0.: _action("skip")
			elif r.phase==AlpineRun.Phase.RESULT: _action("next")
			elif r.phase==AlpineRun.Phase.PACK: _action("start")
			elif r is MoveRun and r.phase==AlpineRun.Phase.FLY: _action("skipfly")
			else: return
		else: return
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and (menu!="" or r!=null) and not g.lab.visible:
		var index: int=event.index if event is InputEventScreenTouch else -1
		if event.pressed:
			for key: String in zones:
				if zones[key].has_point(event.position):
					if key in ["left","right","brake","gas"]: touches[index]=key
					else: _action(key)
					get_viewport().set_input_as_handled()
					break
		else: touches.erase(index)
		if g.chapter!=null:
			g.chapter.steering=float("right" in touches.values())-float("left" in touches.values())
			g.chapter.brake=float("brake" in touches.values())
			g.chapter.throttle=float("gas" in touches.values())


var _shown := -1


## Result rows tick in one by one (sound), same timing as MoveHud._result.
func _result_ticks(r: MoveRun) -> void:
	if r.phase!=AlpineRun.Phase.RESULT:
		_shown=-1
		return
	var shown:=0
	for i in r.stack.bodies.size():
		if r.phase_time>=.5+i*.14: shown+=1
	if shown!=_shown:
		if shown>_shown and shown>0 and _shown>=0: g._audio.checkpoint(false)
		_shown=shown


func _risk_color(v: float) -> Color:
	if v<.55: return Color("#5fd38a")
	if v<.85: return Color("#ffc23d")
	return Color("#ff5a3c")


func _card(r: Rect2,col:=SMOKE) -> void:
	_box(r,col)



## Pause in a move: the controls and where to go next.
func _draw_move_menu(r: MoveRun) -> void:
	var u:=clampf(minf(size.x,size.y)/720.,.6,2.2)
	draw_rect(Rect2(Vector2.ZERO,size),Color("#0d1926ac"))
	var w:=minf(size.x-40*u,820*u)
	var h:=470*u
	var a:=size.x*.5-w*.5
	var b:=size.y*.5-h*.5
	_box(Rect2(a,b,w,h),SMOKE)
	_label(a+32*u,b+46*u,"Б Р У Н О   И   П И П П О   ·   Д О С Т А В К А",int(15*u),GOLD,true)
	_label(a+30*u,b+98*u,"Перерыв",int(40*u),MILK,true)
	var help:=["WASD / стрелки   ·   руль, газ, тормоз","Q   Пиппо внутрь / наверх при доставке","E   взлёт / посадка в покатушках","C   камера     R   на дорогу"]
	for i in help.size(): _label(a+32*u,b+(146+i*34)*u,help[i],int(19*u),MIST)
	var bw:=(w-76*u)*.5
	_button("resume",Rect2(a+30*u,b+h-160*u,bw,64*u),"Продолжить"+("" if touch else "   Esc"),true,int(22*u))
	_button("retry",Rect2(a+46*u+bw,b+h-160*u,bw,64*u),"Заново"+("" if touch else "   T"),false,int(22*u))
	_button("order" if r.free_ride else "ride",Rect2(a+30*u,b+h-84*u,bw,64*u),"К заказу" if r.free_ride else "Покатушки с полётом",false,int(22*u))
	_button("camera",Rect2(a+46*u+bw,b+h-84*u,bw,64*u),"Камера   ·   %s" % RallyDriveCamera.VIEWS[r.camera_view].name,false,int(19*u))


func _draw_move(r: MoveRun) -> void:
	if hide_hud: return
	var u:=clampf(minf(size.x,size.y)/720.,.6,2.2)
	var portrait:=size.aspect()<.85
	var x:=size.x*.5
	var pad:=22.*u
	var top:=pad
	if r.phase!=AlpineRun.Phase.RESULT:
		_shown=-1
		_button("pause",Rect2(pad,top,66*u,66*u),"Ⅱ",false,int(26*u))
		var w:=size.x-2*pad-66*u-14*u if portrait else minf(size.x*.46,620*u)
		var obj:=Rect2(pad+80*u,top,w,66*u) if portrait else Rect2(x-w*.5,top,w,66*u)
		_card(obj)
		draw_string(bold,obj.position+Vector2(8*u,43*u),r.objective(),HORIZONTAL_ALIGNMENT_CENTER,obj.size.x-16*u,int(21*u),MILK)
		if r.phase in [AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP]:
			draw_rect(Rect2(obj.position.x+14*u,obj.end.y-9*u,(obj.size.x-28*u)*clampf(r.station/r.c.length,0.,1.),5*u),GOLD)
		if r.phase!=AlpineRun.Phase.FLY and r.free_ride:
			_button("order",Rect2(size.x-pad-230*u,top+(80*u if portrait else 0.),230*u,66*u),"К заказу"+("" if touch else "   ↵"),true,int(21*u))
		elif r.phase!=AlpineRun.Phase.FLY:
			# One number to watch: what the client pays now, and the khachapuri.
			var money:=Rect2(size.x-pad-250*u,top+(80*u if portrait else 0.),250*u,66*u)
			_card(money)
			_label(money.position.x+16*u,money.position.y+25*u,"К оплате",int(16*u),MIST,true)
			_label(money.position.x+16*u,money.position.y+56*u,"$%d" % r.payout(),int(30*u),GOLD,true)
			var heat:=1.
			if r.phase in [AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP]:
				heat=clampf(1.-r.time/float(MoveRun.ORDERS[r.order].hot),0.,1.)
			_khachapuri(money.position+Vector2(money.size.x-56*u,money.size.y*.56),u,heat)
	match r.phase:
		AlpineRun.Phase.FLY:
			var card:=Rect2(x-minf(260*u,size.x*.5-16*u),size.y-150*u,minf(520*u,size.x-32*u),96*u)
			_card(card)
			draw_string(bold,card.position+Vector2(0,42*u),"Бруно и Пиппо · доставка",HORIZONTAL_ALIGNMENT_CENTER,card.size.x,int(26*u),MILK)
			draw_string(get_theme_default_font(),card.position+Vector2(0,76*u),"Не влезает? Довезём сверху",HORIZONTAL_ALIGNMENT_CENTER,card.size.x,int(19*u),MIST)
			# Tap anywhere else skips the fly-in (added last: the pause button wins).
			zones["skipfly"]=Rect2(Vector2.ZERO,size)
		AlpineRun.Phase.PACK:
			_draw_loading(r,u,portrait)
		AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP:
			_draw_road(r,u,portrait)
		AlpineRun.Phase.RESULT:
			_draw_result(r,u,portrait)


## Khachapuri boat: golden and steaming while hot, grey when cold.
func _khachapuri(c: Vector2,u: float,heat: float) -> void:
	var dough:=Color("#d9a04a").lerp(Color("#8a8478"),1.-heat)
	var cheese:=Color("#ffd75e").lerp(Color("#b9b29f"),1.-heat)
	var pts:=PackedVector2Array()
	for k in 18:
		var a:=TAU*k/18.
		pts.append(c+Vector2(cos(a)*24*u,sin(a)*11*u*(1.+.25*absf(cos(a)))))
	draw_colored_polygon(pts,dough)
	draw_circle(c,7*u,cheese)
	draw_circle(c,3*u,Color("#ff9a3c").lerp(cheese,1.-heat))
	if heat>.05:
		var t:=Time.get_ticks_msec()*.004
		for k in 3:
			var sx:=c.x+(k-1)*9*u
			var steam:=PackedVector2Array()
			for n in 5: steam.append(Vector2(sx+sin(t+n*.9+k)*3*u,c.y-14*u-n*5*u))
			draw_polyline(steam,Color(1,1,1,.55*heat),2*u)


## Pippo's portrait: tap to send him into the cabin or back on top. Gloves left.
func _portrait(r: MoveRun,c: Vector2,u: float) -> void:
	var rad:=50*u
	var state:="наверху"
	var col:=Color("#c96a36")
	match r.pip:
		MoveRun.Pip.INSIDE: state="внутри"
		MoveRun.Pip.DOWN: state="ныряет"
		MoveRun.Pip.UP: state="лезет"
		MoveRun.Pip.OUT: state="на дороге"
	if r.pick_mode in [1,2,3,4,5]: state="собирает"
	if r.pip in [MoveRun.Pip.INSIDE,MoveRun.Pip.DOWN]: col=Color("#5e4a3d")
	zones["pippo"]=Rect2(c-Vector2(rad,rad),Vector2(rad,rad)*2)
	var active: bool="pippo" in touches.values() or (zones["pippo"] as Rect2).has_point(get_local_mouse_position())
	var urgent:=MoveTrack.ARCH and r.phase==AlpineRun.Phase.ROAD and r.pippo_high() and r.station>MoveTrack.GATE-30. and r.station<MoveTrack.GATE and r.fits()>0
	var ring:=MILK if active else (GOLD if urgent and fmod(Time.get_ticks_msec()*.004,1.)<.5 else SMOKE)
	draw_circle(c,rad+5*u,ring)
	draw_circle(c,rad,col)
	# Face: skin, curls, flat cap.
	draw_circle(c+Vector2(0,6*u),24*u,Color("#f1b27b"))
	for k in [-1,1]: draw_circle(c+Vector2(k*22*u,4*u),9*u,Color("#be5020"))
	draw_rect(Rect2(c+Vector2(-30*u,-26*u),Vector2(60*u,13*u)),Color("#5b5249"))
	draw_rect(Rect2(c+Vector2(-20*u,-36*u),Vector2(40*u,12*u)),Color("#6b6156"))
	for k in [-1,1]: draw_circle(c+Vector2(k*8*u,4*u),2.6*u,INK)
	draw_line(c+Vector2(-10*u,16*u),c+Vector2(10*u,16*u),INK,3*u)
	draw_string(bold,c+Vector2(-rad*1.4,rad+24*u),state,HORIZONTAL_ALIGNMENT_CENTER,rad*2.8,int(17*u),MILK)
	if not touch:
		draw_string(bold,c+Vector2(-rad,-rad-6*u),"Q",HORIZONTAL_ALIGNMENT_LEFT,-1,int(18*u),GOLD)
	for k in MoveRun.GLOVES:
		var g0:=c+Vector2(rad+18*u,-14*u+k*26*u)
		var gc:=GOLD if k<r.gloves else Color("#3c4d57")
		draw_circle(g0,10*u,gc)
		draw_rect(Rect2(g0+Vector2(-9*u,6*u),Vector2(18*u,6*u)),gc)


func _draw_loading(r: MoveRun,u: float,portrait: bool) -> void:
	var x:=size.x*.5
	var key:=r.next_key()
	var offer:=r.asking and key!=""
	var go:=Rect2(x-minf(250*u,size.x*.5-16*u),size.y-170*u,minf(500*u,size.x-32*u),120*u)
	if not portrait: go=Rect2(size.x-22*u-340*u,size.y-22*u-110*u,340*u,110*u)
	# Clearance strip: tower now, the offered extra and Pippo on top, against the arch.
	var w:=minf(size.x-60*u,560*u)
	var bar:=Rect2(x-w*.5,go.position.y-344*u,w,30*u) if portrait else Rect2(x-w*.5,150*u,w,30*u)
	_card(Rect2(bar.position-Vector2(16,48)*u,bar.size+Vector2(32,104)*u))
	if not MoveTrack.ARCH:
		_draw_risk(r,bar,key,offer,u)
	else:
		_draw_clearance(r,bar,key,offer,u)
	var top_y:=go.position.y
	if offer:
		var label: String=RoofStack.CATALOG[key].label
		var ask:=Rect2(go.position.x,go.position.y-150*u,go.size.x,136*u)
		_card(ask)
		draw_string(bold,ask.position+Vector2(0,36*u),"Ещё %s?" % label.to_lower(),HORIZONTAL_ALIGNMENT_CENTER,ask.size.x,int(24*u),MILK)
		var pulse:=.5+.5*sin(Time.get_ticks_msec()*.008)
		var row:=Rect2(ask.position.x+16*u,ask.position.y+52*u,ask.size.x-32*u,ask.size.y-66*u)
		var gap:=10*u
		var more:=Rect2(row.position,Vector2(row.size.x*.58-gap*.5,row.size.y)).grow(pulse*3*u)
		var nope:=Rect2(row.position+Vector2(row.size.x*.58+gap*.5,0),Vector2(row.size.x*.42-gap*.5,row.size.y))
		_button("more",more,"Ещё +$%d%s" % [r.price_of(key),"" if touch else "  W"],false,int(24*u))
		_button("skip",nope,"Не надо"+("" if touch else "  S"),false,int(22*u))
		top_y=ask.position.y
	# «Снять»: take the last extra back off (the main item stays).
	var off:=r.removable()
	if off!="":
		var lab: String=RoofStack.CATALOG[off].label
		var rm:=Rect2(go.position.x,top_y-62*u,go.size.x,52*u)
		_button("takeoff",rm,"Снять: %s  −$%d%s" % [lab.to_lower(),r.price_of(off),"" if touch else "  Backspace"],false,int(21*u))
	var can_go:=r.stack.count()>0 and r.unloading=="" and (offer or key=="" or r.house_fall)
	var go_line:="Хватит, поехали" if offer else "Поехали"
	if r.unloading!="": go_line="Снимаем…"
	elif not can_go: go_line="Грузим…"
	_button("start" if can_go else "wait",go,go_line+("" if touch or not can_go else "   ↵"),can_go,int((32 if offer else (34 if portrait else 30))*u))
	if portrait: _portrait(r,Vector2(22*u+56*u,bar.position.y-130*u),u)
	else: _portrait(r,Vector2(22*u+60*u,size.y-110*u),u)


func _draw_road(r: MoveRun,u: float,portrait: bool) -> void:
	if r.free_ride:
		var flight_label:="Посадка…" if r.car.landing else ("Посадка" if r.car.flying else "Взлёт")
		var text:="%s%s   %d%%" % [flight_label,"" if touch or portrait else "  E",roundi(r.car.reserve*100.)]
		_button("flight",Rect2(size.x-252*u,(178 if portrait else 100)*u,230*u,58*u),text,true,int(21*u))
	else:
		var tower:=Rect2(size.x-22*u-250*u,(180 if portrait else 100)*u,250*u,86*u)
		_card(tower)
		_label(tower.position.x+16*u,tower.position.y+32*u,"На крыше  %d / %d" % [r.stack.count(),r.stack.bodies.size()],int(20*u),MILK,true)
		# Strain: how close the tower is to tearing right now.
		var s:=clampf(r.stack.strain,0.,1.)
		var bar:=Rect2(tower.position.x+16*u,tower.position.y+50*u,tower.size.x-32*u,18*u)
		if s>.8: bar.position.x+=sin(Time.get_ticks_msec()*.07)*3*u
		draw_rect(bar,Color("#0d1b26"))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*s,bar.size.y)),_risk_color(s))
		draw_string(bold,bar.position+Vector2(0,14*u),"тряска",HORIZONTAL_ALIGNMENT_RIGHT,bar.size.x-6*u,int(13*u),MILK)
	if r.pick_mode in [1,2,3,4]:
		var got:=r.carried.size()
		var all:=got+r.pick_queue.size()+(1 if r.pick_mode==1 and r.pick_body!=null else 0)
		var card:=Rect2(size.x*.5-180*u,size.y*.36,360*u,64*u)
		_card(card)
		draw_string(bold,card.position+Vector2(0,42*u),"Пиппо собирает   %d / %d" % [got,maxi(all,got)],HORIZONTAL_ALIGNMENT_CENTER,card.size.x,int(22*u),GOLD)
	var b:=(150 if portrait else 120)*u
	if touch or portrait:
		var gapx:=16*u
		for i in 4:
			var left:=22*u+i*(b+gapx) if i<2 else size.x-22*u-(4-i)*(b+gapx)+gapx
			_button(["left","right","brake","gas"][i],Rect2(left,size.y-b-26*u,b,b),["◀","▶","Тормоз","Газ"][i],i==3,int(26*u))
		if not r.free_ride: _portrait(r,Vector2(22*u+56*u,size.y-b-26*u-92*u),u)
	else:
		var hint:=Rect2(size.x-22*u-440*u,size.y-66*u,440*u,46*u)
		_card(hint)
		var controls:="WASD  руль и газ   ·   Q / Z  высота" if r.free_ride else "Q  Пиппо   ·   E  полёт в покатушках"
		draw_string(bold,hint.position+Vector2(0,31*u),controls,HORIZONTAL_ALIGNMENT_CENTER,hint.size.x,int(16*u),MILK)
		if not r.free_ride: _portrait(r,Vector2(22*u+60*u,size.y-100*u),u)


## Next orders as dark silhouettes: what the bureau will carry soon.
func _silhouette(kind: String,c: Vector2,u: float) -> void:
	var ink:=Color("#56707e")
	match kind:
		"aquarium":
			draw_rect(Rect2(c-Vector2(40,26)*u,Vector2(80,52)*u),ink)
			draw_rect(Rect2(c+Vector2(-44,26)*u,Vector2(88,8)*u),ink)
			var wave:=PackedVector2Array()
			for n in 9: wave.append(c+Vector2(-36*u+n*9*u,-12*u+sin(n*1.3)*3*u))
			draw_polyline(wave,Color("#9db8c4"),3*u)
		"hive":
			# Stacked hive boxes with a gabled lid and a few bees around.
			for k in 3: draw_rect(Rect2(c+Vector2(-30,-14+k*16)*u,Vector2(60,14)*u),ink)
			draw_colored_polygon(PackedVector2Array([c+Vector2(-36,-14)*u,c+Vector2(36,-14)*u,c+Vector2(0,-34)*u]),ink)
			draw_rect(Rect2(c+Vector2(-8,24)*u,Vector2(16,4)*u),Color("#9db8c4"))
			var t:=Time.get_ticks_msec()*.004
			for k in 4:
				var a:=t+k*1.6
				draw_circle(c+Vector2(cos(a)*44,sin(a*1.3)*26-6)*u,3.2*u,Color("#e8b230"))
		"qvevri":
			var pts:=PackedVector2Array()
			for k in 20:
				var a:=TAU*k/20.
				var rr:=Vector2(26,32)*u*(1.+.22*sin(a))
				pts.append(c+Vector2(cos(a)*rr.x,sin(a)*rr.y+2*u))
			draw_colored_polygon(pts,ink)
			draw_rect(Rect2(c+Vector2(-10,-40)*u,Vector2(20,12)*u),ink)


func _draw_result(r: MoveRun,u: float,portrait: bool) -> void:
	var o:=r.outcome
	if o.is_empty(): return
	var x:=size.x*.5
	draw_rect(Rect2(Vector2.ZERO,size),Color("#0d1926a0"))
	var w:=minf(size.x-30*u,780*u)
	var inner:=w-56*u
	var rows:=r.stack.bodies.size()
	var photo:=Vector2(inner,inner*.56) if portrait else Vector2(inner*.46,inner*.46*.64)
	var body:=photo.y+(128+(rows+1)*30)*u if portrait else maxf(photo.y,(68+(rows+1)*30)*u)
	var h:=94*u+body+30*u+128*u+62*u+24*u
	var card:=Rect2(x-w*.5,maxf(10*u,size.y*.5-h*.5),w,h)
	_card(card)
	var t:=r.phase_time
	var left:=card.position.x+28*u
	var y:=card.position.y+48*u
	_label(left,y,"Довезли!" if o.main_ok else "Сервант не доехал",int(34*u),MILK,true)
	var stars:=""
	for i in 3: stars+=("★" if i<int(o.stars) and t>.5+rows*.14+.3*i else "☆")+" "
	draw_string(bold,Vector2(card.position.x,y),stars,HORIZONTAL_ALIGNMENT_RIGHT,card.size.x-28*u,int(36*u),GOLD)
	y+=30*u
	_label(left,y,"%s   ·   %s" % [MoveRun.ORDERS[r.order].client,MoveRun.ORDERS[r.order].line],int(18*u),MIST)
	y+=16*u
	# Photo «Довезли!»: a polaroid of the yard at the client's door.
	var pr:=Rect2(Vector2(left,y),photo)
	var col_x:=left
	var col_w:=inner
	if not portrait:
		col_x=left+inner*.5
		col_w=inner*.5
	draw_rect(pr.grow(7*u),Color("#f3ead6"))
	if r.photo!=null:
		var ts:=r.photo.get_size()
		var crop:=Rect2(Vector2.ZERO,ts)
		var aim:=pr.size.x/pr.size.y
		if ts.x/ts.y>aim: crop=Rect2((ts.x-ts.y*aim)*.5,0,ts.y*aim,ts.y)
		else: crop=Rect2(0,(ts.y-ts.x/aim)*.45,ts.x,ts.x/aim)
		draw_texture_rect_region(r.photo,pr,crop)
	else: draw_rect(pr,Color("#2c3e48"))
	var ly:=(pr.end.y+40*u) if portrait else y+16*u
	if t>.5+rows*.14+.9:
		draw_string(bold,Vector2(col_x,ly),str(o.get("line","")),HORIZONTAL_ALIGNMENT_LEFT,col_w,int(19*u),SEA if int(o.stars)>=2 else Color("#ffb39e"))
	ly+=10*u
	var shown:=0
	for i in rows:
		if t<.5+i*.14: break
		shown+=1
		var key:String=r.stack.keys[i]
		var ok: bool=i in o.delivered
		var cy:=ly+(i+1)*30*u
		_label(col_x,cy,("★ " if r.is_special(key) else "")+RoofStack.CATALOG[key].label,int(19*u),MILK if ok else MIST)
		draw_string(bold,Vector2(col_x,cy),("+$%d" % r.stack.prices[i]) if ok else "упал",HORIZONTAL_ALIGNMENT_RIGHT,col_w,int(19*u),SEA if ok else Color("#ff7b5c"))
	if shown!=_shown:
		if shown>_shown and shown>0 and _shown>=0: g._audio.checkpoint(false)
		_shown=shown
	ly+=(rows+1)*30*u+8*u
	_khachapuri(Vector2(col_x+20*u,ly-7*u),u*.75,1. if o.hot else 0.)
	var tip_line:="Хачапури горячий   +$%d" % int(o.tip)
	if int(o.tip)==0: tip_line="Хачапури остыл   ·   %.0f с из %.0f" % [o.seconds,o.hot_limit] if not o.hot else "Горячий · чаевые, когда всё цело"
	draw_string(bold,Vector2(col_x+50*u,ly),tip_line,HORIZONTAL_ALIGNMENT_LEFT,col_w-50*u,int(18*u),GOLD if int(o.tip)>0 else MIST)
	ly+=40*u
	var total:=int(float(o.fee)*clampf((t-.5-rows*.14)/.6,0.,1.))
	_label(col_x,ly,"В кассе бюро  $%d" % r.money,int(18*u),MIST,true)
	draw_string(bold,Vector2(col_x,ly+4*u),"+$%d" % total,HORIZONTAL_ALIGNMENT_RIGHT,col_w,int(38*u),GOLD)
	y=card.position.y+94*u+body+30*u
	# Teasers: next orders as silhouettes.
	draw_rect(Rect2(left,y-12*u,inner,2*u),TILE)
	_label(left,y+22*u,"Скоро позвонят:",int(17*u),MIST,true)
	for k in MoveRun.NEXT.size():
		var nx:=left+inner*(.46+.3*k)
		_silhouette(MoveRun.NEXT[k][2],Vector2(nx,y+54*u),u*.8)
		draw_string(get_theme_default_font(),Vector2(nx-100*u,y+108*u),"%s · %s" % [MoveRun.NEXT[k][0],MoveRun.NEXT[k][1]],HORIZONTAL_ALIGNMENT_CENTER,200*u,int(15*u),MIST)
	y+=128*u
	var half:=(inner-12*u)*.5
	_button("next",Rect2(left,y,half*1.2,62*u),"Ещё рейс"+("" if touch else "   ↵"),true,int(22*u))
	_button("ride",Rect2(left+half*1.2+12*u,y,half*.8,62*u),"Покатушки",false,int(20*u))

## Loading card without the arch: how much the load will shake, now and with
## the offered extra (RoofStack.risk: 0 safe .. 1 gives way at the house).
func _draw_risk(r: MoveRun,bar: Rect2,key: String,offer: bool,u: float) -> void:
	_label(bar.position.x,bar.position.y-14*u,"Устойчивость",int(19*u),MIST,true)
	var now:=r.stack.risk()
	var next:=r.stack.risk(key) if offer else now
	draw_rect(bar,Color("#0d1b26"))
	var state:=0 if next<.45 else (1 if next<.75 else 2)
	var col: Color=[Color("#5fd38a"),Color("#ffc23d"),Color("#ff5a3c")][state]
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(now,0.,1.),bar.size.y)),col)
	if offer and next>now:
		draw_rect(Rect2(bar.position+Vector2(bar.size.x*now,0),Vector2(bar.size.x*clampf(next-now,0.,1.-now),bar.size.y)),Color(col,.45))
	var lines:=["Лежит крепко","Будет шатать — Пиппо удержит","Рискованно: может упасть"]
	draw_string(bold,Vector2(bar.position.x,bar.end.y+28*u),lines[state],HORIZONTAL_ALIGNMENT_CENTER,bar.size.x,int(19*u),col)
	draw_string(get_theme_default_font(),Vector2(bar.position.x,bar.end.y+50*u),"Груз %.1f м  ·  вещей %d" % [r.stack.clearance_need(),r.stack.count()],HORIZONTAL_ALIGNMENT_CENTER,bar.size.x,int(15*u),MIST)


func _draw_clearance(r: MoveRun,bar: Rect2,key: String,offer: bool,u: float) -> void:
	_label(bar.position.x,bar.position.y-14*u,"Высота",int(19*u),MIST,true)
	draw_string(bold,Vector2(bar.position.x,bar.position.y-14*u),"арка %.1f м" % MoveTrack.CLEARANCE,HORIZONTAL_ALIGNMENT_RIGHT,bar.size.x,int(17*u),Color("#ff9a80"))
	var per_m:=bar.size.x/(MoveTrack.CLEARANCE*1.22)
	var now:=r.stack.clearance_need()
	var next:=r.stack.clearance_need(key) if offer else now
	var pip_h:=r.pippo_over(key if offer else "") if r.pippo_high() else 0.
	draw_rect(bar,Color("#0d1b26"))
	var state:=r.fits(key if offer else "")
	var col: Color=[Color("#5fd38a"),Color("#ffc23d"),Color("#ff5a3c")][state]
	draw_rect(Rect2(bar.position,Vector2(minf(per_m*now,bar.size.x),bar.size.y)),col)
	if offer and next>now:
		draw_rect(Rect2(bar.position+Vector2(per_m*now,0),Vector2(minf(per_m*(next-now),bar.size.x-per_m*now),bar.size.y)),Color(col,.45))
	if pip_h>0. and per_m*next<bar.size.x:
		var p0:=bar.position+Vector2(per_m*next,0)
		var pw:=minf(per_m*pip_h,bar.end.x-p0.x)
		draw_rect(Rect2(p0,Vector2(pw,bar.size.y)),Color("#c96a36",.8))
		draw_string(bold,p0+Vector2(0,21*u),"П",HORIZONTAL_ALIGNMENT_CENTER,pw,int(16*u),MILK)
	var arch:=bar.position.x+per_m*MoveTrack.CLEARANCE
	draw_rect(Rect2(arch-2*u,bar.position.y-6*u,4*u,bar.size.y+12*u),Color("#ff5a3c"))
	var lines:=["С Пиппо наверху — проходит","Пройдёт, только если Пиппо внутри","Заденет арку"]
	draw_string(bold,Vector2(bar.position.x,bar.end.y+28*u),lines[state],HORIZONTAL_ALIGNMENT_CENTER,bar.size.x,int(19*u),col)
	draw_string(get_theme_default_font(),Vector2(bar.position.x,bar.end.y+50*u),r.height_line(),HORIZONTAL_ALIGNMENT_CENTER,bar.size.x,int(15*u),MIST)
