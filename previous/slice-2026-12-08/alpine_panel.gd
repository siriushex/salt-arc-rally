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
		_draw_move(r)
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
		"pilot": r.automatic=not r.automatic
		"branch": r.bypass=not r.bypass
		"start": r.depart()
		"retry": r.again()
		"next": r.advance()
		"replay": r.play_replay()
		"up0","up1","up2":
			if r is MoveRun: (r as MoveRun).buy(int(key.substr(2)))
		"skipfly":
			if r is MoveRun: (r as MoveRun).skip_intro()
		"wait": pass
		"skip":
			r.replay=.001
			r._replay_tick(.02)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if g==null or g.sandbox or g.tour.active or g.garage.visible: return
	var r:=g.chapter
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key=event.physical_keycode if event.physical_keycode!=0 else event.keycode
		if k==KEY_I and not g.lab.visible: show_menu("chapter")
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
		elif k==KEY_Z: g._styles()
		elif k==KEY_C and r is MoveRun: r.cycle_view()
		elif k==KEY_C and r.phase!=AlpineRun.Phase.RESULT: g._toggle_camera()
		elif k==KEY_R: r.rescue()
		elif k==KEY_T: _action("retry")
		elif r is MoveRun and r.phase==AlpineRun.Phase.RESULT and k in [KEY_1,KEY_2,KEY_3]: _action("up"+str(k-KEY_1))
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


func _risk_color(v: float) -> Color:
	if v<.55: return Color("#5fd38a")
	if v<.85: return Color("#ffc23d")
	return Color("#ff5a3c")


func _card(r: Rect2,col:=SMOKE) -> void:
	_box(r,col)



func _draw_move(r: MoveRun) -> void:
	var u:=clampf(minf(size.x,size.y)/720.,.6,2.2)
	var portrait:=size.aspect()<.85
	var x:=size.x*.5
	var pad:=22.*u
	var top:=pad
	if r.phase!=AlpineRun.Phase.RESULT: _shown=-1
	if r.phase!=AlpineRun.Phase.RESULT:
		_button("pause",Rect2(pad,top,66*u,66*u),"Ⅱ",false,int(26*u))
		var w:=(size.x-2*pad-66*u-24*u)*(1. if portrait else .5)
		var obj:=Rect2(pad+80*u,top,w,66*u)
		if not portrait: obj=Rect2(x-w*.5,top,w,66*u)
		_card(obj)
		draw_string(bold,obj.position+Vector2(0,43*u),r.objective(),HORIZONTAL_ALIGNMENT_CENTER,obj.size.x,int(23*u),MILK)
		if r.phase in [AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP]:
			draw_rect(Rect2(obj.position.x+14*u,obj.end.y-9*u,(obj.size.x-28*u)*clampf(r.station/r.c.length,0.,1.),5*u),GOLD)
		if r.phase!=AlpineRun.Phase.FLY:
			# One number to watch: what the client pays right now.
			var money:=Rect2(size.x-pad-250*u,top+(80*u if portrait else 0.),250*u,66*u)
			_card(money)
			_label(money.position.x+16*u,money.position.y+25*u,"К оплате",int(16*u),MIST,true)
			_label(money.position.x+16*u,money.position.y+56*u,"$%d" % r.payout(),int(30*u),GOLD,true)
			if r.stack.fines>0:
				draw_string(bold,money.position+Vector2(0,56*u),"−$%d" % r.stack.fines,HORIZONTAL_ALIGNMENT_RIGHT,money.size.x-16*u,int(21*u),Color("#ff7b5c"))
			elif r.stack.count()>4:
				draw_string(bold,money.position+Vector2(0,56*u),"×%.2f" % r.bonus(r.stack.count()),HORIZONTAL_ALIGNMENT_RIGHT,money.size.x-16*u,int(21*u),SEA)
	match r.phase:
		AlpineRun.Phase.FLY:
			var card:=Rect2(x-260*u,size.y-150*u,520*u,90*u)
			_card(card)
			draw_string(bold,card.position+Vector2(0,40*u),MoveRun.ORDERS[r.order].client,HORIZONTAL_ALIGNMENT_CENTER,card.size.x,int(26*u),MILK)
			draw_string(get_theme_default_font(),card.position+Vector2(0,72*u),MoveRun.ORDERS[r.order].line,HORIZONTAL_ALIGNMENT_CENTER,card.size.x,int(19*u),MIST)
		AlpineRun.Phase.PACK:
			_draw_loading(r,u,portrait)
		AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP:
			_draw_road(r,u,portrait)
		AlpineRun.Phase.RESULT:
			_draw_result(r,u,portrait)
	# Tap anywhere else during the fly-in skips it (added last: buttons win).
	if r.phase==AlpineRun.Phase.FLY: zones["skipfly"]=Rect2(Vector2.ZERO,size)


func _draw_loading(r: MoveRun,u: float,portrait: bool) -> void:
	var x:=size.x*.5
	var risk:=r.stack.risk()
	var key:=r.next_key()
	var next:=r.stack.risk(key) if key!="" and not r.house_fall else risk
	var stop:=Rect2(x-250*u,size.y-200*u,500*u,140*u)
	if not portrait: stop=Rect2(size.x-22*u-340*u,size.y-22*u-120*u,340*u,120*u)
	# Risk meter: current fill plus a ghost of the next item. In portrait it
	# sits right above the thumb, next to STOP.
	var w:=minf(size.x-60*u,560*u)
	var bar:=Rect2(x-w*.5,stop.position.y-210*u if portrait else 150*u,w,34*u)
	var shake:=Vector2(sin(Time.get_ticks_msec()*.06)*4*u,0) if next>=.85 else Vector2.ZERO
	bar.position+=shake
	_card(Rect2(bar.position-Vector2(14,46)*u,bar.size+Vector2(28,94)*u))
	_label(bar.position.x,bar.position.y-14*u,"Шатко",int(20*u),MIST,true)
	draw_string(bold,Vector2(bar.position.x,bar.position.y-14*u),"★★★ = %d вещей без потерь" % MoveRun.STAR_ITEMS,HORIZONTAL_ALIGNMENT_RIGHT,bar.size.x,int(17*u),GOLD if r.stack.count()>=MoveRun.STAR_ITEMS else MIST)
	draw_rect(bar,Color("#0d1b26"))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(next,0.,1.),bar.size.y)),_risk_color(next)*Color(1,1,1,.35))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(risk,0.,1.),bar.size.y)),_risk_color(risk))
	draw_rect(Rect2(bar.position.x+bar.size.x*.85-1.5*u,bar.position.y-4*u,3*u,bar.size.y+8*u),Color("#ff5a3c"))
	if next>risk+.01:
		draw_string(bold,Vector2(bar.position.x+bar.size.x*clampf(next,0.,1.)-80*u,bar.position.y+25*u),"+1 вещь",HORIZONTAL_ALIGNMENT_RIGHT,72*u,int(15*u),MILK)
	var tall:=r.stack.clearance_need()>MoveTrack.CLEARANCE
	draw_string(bold,Vector2(bar.position.x,bar.end.y+30*u),r.height_line(),HORIZONTAL_ALIGNMENT_CENTER,bar.size.x,int(19*u),Color("#ff7b5c") if tall else MIST)
	var pulse:=1.+.04*sin(Time.get_ticks_msec()*.012)*float(next>=.55 or r.hint_stop)
	stop=stop.grow_individual((pulse-1.)*stop.size.x*.5,(pulse-1.)*stop.size.y*.5,(pulse-1.)*stop.size.x*.5,(pulse-1.)*stop.size.y*.5)
	var ready:=r.stack.count()>0
	_button("start" if ready else "wait",stop,"СТОП  ·  В путь" if ready else "Ждём вещи",ready,int((40 if portrait else 34)*u))
	if r.hint_stop and ready and r.stack.count()>=2:
		# First order only: a finger points at STOP once there is something to lose.
		var bob:=sin(Time.get_ticks_msec()*.008)*8*u
		var tag:=Rect2(stop.get_center().x-130*u,stop.position.y-70*u+bob,260*u,54*u)
		var arrow:="👇"
		if not portrait:
			tag=Rect2(stop.position.x-270*u+bob,stop.get_center().y-27*u,250*u,54*u)
			arrow="👉"
		_card(tag)
		draw_string(bold,tag.position+Vector2(0,37*u),"Хватит? Жми  "+arrow,HORIZONTAL_ALIGNMENT_CENTER,tag.size.x,int(22*u),GOLD)


func _draw_road(r: MoveRun,u: float,portrait: bool) -> void:
	var tower:=Rect2(size.x-22*u-250*u,(170 if portrait else 80)*u,250*u,86*u)
	_card(tower)
	_label(tower.position.x+16*u,tower.position.y+32*u,"На крыше  %d / %d" % [r.stack.count(),r.stack.bodies.size()],int(20*u),MILK,true)
	# Strain: how close the tower is to tearing right now.
	var s:=clampf(r.stack.strain,0.,1.)
	var bar:=Rect2(tower.position.x+16*u,tower.position.y+50*u,tower.size.x-32*u,18*u)
	var jitter:=Vector2(sin(Time.get_ticks_msec()*.07)*3*u,0) if s>.8 else Vector2.ZERO
	bar.position+=jitter
	draw_rect(bar,Color("#0d1b26"))
	draw_rect(Rect2(bar.position,Vector2(bar.size.x*s,bar.size.y)),_risk_color(s))
	draw_string(bold,bar.position+Vector2(0,14*u),"тряска",HORIZONTAL_ALIGNMENT_RIGHT,bar.size.x-6*u,int(13*u),MILK)
	if touch or portrait:
		var b:=(150 if portrait else 120)*u
		var gapx:=16*u
		for i in 4:
			var left:=22*u+i*(b+gapx) if i<2 else size.x-22*u-(4-i)*(b+gapx)+gapx
			_button(["left","right","brake","gas"][i],Rect2(left,size.y-b-26*u,b,b),["◀","▶","Тормоз","Газ"][i],i==3,int(26*u))
	else:
		var hint:=Rect2(size.x-22*u-360*u,size.y-66*u,360*u,46*u)
		_card(hint)
		draw_string(bold,hint.position+Vector2(0,31*u),"WASD  руль и газ    ·    R  на дорогу",HORIZONTAL_ALIGNMENT_CENTER,hint.size.x,int(17*u),MILK)


func _draw_result(r: MoveRun,u: float,portrait: bool) -> void:
	var o:=r.outcome
	if o.is_empty(): return
	var x:=size.x*.5
	draw_rect(Rect2(Vector2.ZERO,size),Color("#0d1926a0"))
	var w:=minf(size.x-40*u,760*u)
	var rows:=r.stack.bodies.size()
	# Two columns of items keep the card inside a 720 px landscape screen.
	var cols:=2 if rows>4 else 1
	var lines:=ceili(rows/float(cols))
	var step:=30*u
	var h:=(140+lines*30+26+70+150+86)*u
	var card:=Rect2(x-w*.5,maxf(12*u,size.y*.5-h*.5),w,h)
	_card(card)
	var t:=r.phase_time
	var left:=card.position.x+28*u
	var inner:=card.size.x-56*u
	var y:=card.position.y+50*u
	_label(left,y,MoveRun.ORDERS[r.order].client,int(32*u),MILK,true)
	var stars:=""
	for i in 3: stars+=("★" if i<o.stars and t>.4+rows*.14+.3*i else "☆")+" "
	draw_string(bold,Vector2(card.position.x,y),stars,HORIZONTAL_ALIGNMENT_RIGHT,card.size.x-28*u,int(36*u),GOLD)
	y+=34*u
	if t>.4+rows*.14+.9:
		_label(left,y,str(o.get("line","")),int(19*u),SEA if o.stars>=2 else Color("#ffb39e"))
	y+=14*u
	var shown:=0
	var colw:=(inner-24*u)/cols
	for i in rows:
		if t<.4+i*.14: break
		shown+=1
		var key:String=r.stack.keys[i]
		var ok: bool=i in o.delivered
		var price: int=r.stack.prices[i]
		var cx:=left+(i/lines)*(colw+24*u)
		var cy:=y+(i%lines+1)*step
		var star:="★ " if r.is_special(key) else ""
		_label(cx,cy,star+RoofStack.CATALOG[key].label,int(19*u),MILK if ok else MIST)
		draw_string(bold,Vector2(cx,cy),("+$%d" if ok else "−$%d") % price,HORIZONTAL_ALIGNMENT_RIGHT,colw,int(19*u),SEA if ok else Color("#ff7b5c"))
	if shown!=_shown:
		if shown>_shown and shown>0 and _shown>=0: g._audio.checkpoint(false)
		_shown=shown
	y+=(lines+1)*step
	draw_rect(Rect2(left,y-16*u,inner,2*u),TILE)
	var parts:="Ставка $%d" % o.base
	if o.extra>0: parts+="   ·   бонус ×%.2f +$%d" % [o.mult,o.extra]
	_label(left,y+14*u,parts,int(18*u),MIST)
	var total: int=int(o.fee*clampf((t-.4-rows*.14)/.6,0.,1.))
	draw_string(bold,Vector2(card.position.x,y+20*u),"+$%d" % total,HORIZONTAL_ALIGNMENT_RIGHT,card.size.x-28*u,int(40*u),GOLD)
	y+=54*u
	_label(left,y,"В кассе $%d" % r.money,int(21*u),MILK,true)
	var goal:=""
	var cheap:=-1
	for i in 3:
		var p:=r.upgrade_price(i)
		if p>0 and (cheap<0 or p<r.upgrade_price(cheap)): cheap=i
	if cheap>=0 and r.money<r.upgrade_price(cheap):
		goal="ещё $%d до «%s»" % [r.upgrade_price(cheap)-r.money,MoveRun.UPGRADES[cheap].label]
	draw_string(get_theme_default_font(),Vector2(card.position.x,y),goal,HORIZONTAL_ALIGNMENT_RIGHT,card.size.x-28*u,int(17*u),MIST)
	y+=16*u
	var cw:=(inner-24*u)/3.
	for i in 3:
		var lvl:int=r.levels[i]
		var cell:=Rect2(left+i*(cw+12*u),y,cw,124*u)
		var price:=r.upgrade_price(i)
		var maxed:=price<0
		var can: bool=not maxed and r.money>=price
		zones["up"+str(i)]=cell
		_box(cell,Color("#3b6a55") if can else TILE)
		draw_string(bold,cell.position+Vector2(0,28*u),MoveRun.UPGRADES[i].label,HORIZONTAL_ALIGNMENT_CENTER,cell.size.x,int(20*u),MILK)
		draw_string(get_theme_default_font(),cell.position+Vector2(0,52*u),MoveRun.UPGRADES[i].line,HORIZONTAL_ALIGNMENT_CENTER,cell.size.x,int(16*u),MIST)
		var pips:=""
		for k in 3: pips+="●" if k<lvl else "○"
		draw_string(bold,cell.position+Vector2(0,82*u),pips,HORIZONTAL_ALIGNMENT_CENTER,cell.size.x,int(22*u),MILK)
		draw_string(bold,cell.position+Vector2(0,110*u),"макс." if maxed else "$%d" % price,HORIZONTAL_ALIGNMENT_CENTER,cell.size.x,int(19*u),GOLD if can else MIST)
	y+=138*u
	var nxt: String=MoveRun.ORDERS[(r.order+1)%MoveRun.ORDERS.size()].client
	var half:=(inner-12*u)*.5
	if o.stars>=3:
		_button("next",Rect2(left,y,inner,62*u),"Дальше: %s   ↵" % nxt,true,int(22*u))
		zones.erase("retry")
	else:
		_button("next",Rect2(left,y,half*1.25,62*u),"Дальше: %s   ↵" % nxt,true,int(21*u))
		_button("retry",Rect2(left+half*1.25+12*u,y,half*.75,62*u),"За ★★★   T",false,int(20*u))
