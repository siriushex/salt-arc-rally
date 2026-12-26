extends Control
## Журнал-папка «как Truckful» (references/screens/2026-12-08_03-journal,
## 12-first-reward, 13-hotel-order; docs/plans/2026-12-08-truckful-look.md, шаг 5).
## ОБРАЗЕЦ: деревянный планшет с цветными закладками, тёмные страницы с
## пунктирной строчкой, список заказов, карточка заказа со штампами целей,
## сетка груза; сбоку цветок в держателе и карандаш, мир за ним размыт.
## Рисуется в _draw по данным MoveRun (или по ORDERS, если рейса нет).
## Нет class_name намеренно (кэш классов у параллельных сессий).

var run: MoveRun
var tab := 1

const WOOD := Color("#a0714a")
const WOOD_D := Color("#6f4a2f")
const WOOD_L := Color("#c08a5a")
const PAGE := Color("#2c201c")
const PAGE_L := Color("#3d2d27")
const STITCH := Color("#7a5644")
const CREAM := Color("#f1e6cc")
const INKC := Color("#2a1d17")
const GOLD := Color("#f0b43c")
const GREEN := Color("#6cc04a")
const DIM := Color("#a99a86")
const TABS := [["Перекур","#f2c14e"],["Заказы","#8fd0e8"],["Карта","#a8d86a"],["Альбом","#e79ab8"]]

var _serif: SystemFont
var _sans: SystemFont
var _u := 1.


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	_serif=SystemFont.new()
	_serif.font_names=PackedStringArray(["PT Serif","Rockwell","Georgia","Noto Serif"])
	_serif.font_weight=700
	_sans=SystemFont.new()
	_sans.font_names=PackedStringArray(["PT Sans","Avenir Next","Noto Sans"])
	_sans.font_weight=600
	# The world behind the folder: blurred and dimmed (Truckful 03/12/13).
	var blur := ColorRect.new()
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code="""shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
void fragment(){
	vec2 px = SCREEN_PIXEL_SIZE*3.;
	vec3 c = vec3(0.);
	for(int i=-2;i<=2;i++) for(int j=-2;j<=2;j++) c += textureLod(scr, SCREEN_UV+vec2(float(i),float(j))*px*2., 2.5).rgb;
	COLOR = vec4(c/25.*.62, 1.);
}"""
	var m := ShaderMaterial.new()
	m.shader=sh
	blur.material=m
	add_child(blur)
	blur.show_behind_parent=true
	resized.connect(queue_redraw)


func _text(s: String,at: Vector2,size: float,col: Color,font: Font=null,align:=HORIZONTAL_ALIGNMENT_LEFT,w:=-1.) -> void:
	draw_string(font if font else _sans,at,s,align,w,int(size*_u),col)


func _dashed(r: Rect2,col: Color,dash: float,gap: float,width: float) -> void:
	var pts := [r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y),r.position]
	for k in 4:
		var a: Vector2=pts[k]
		var b: Vector2=pts[k+1]
		var len := a.distance_to(b)
		var d := (b-a)/len
		var t := 0.
		while t<len:
			draw_line(a+d*t,a+d*minf(t+dash,len),col,width)
			t+=dash+gap


func _wood(r: Rect2) -> void:
	var u := _u
	draw_rect(Rect2(r.position+Vector2(0,6*u),r.size),Color(0,0,0,.35))
	draw_rect(r,WOOD)
	var rng := RandomNumberGenerator.new()
	rng.seed=7
	# Grain: long slightly wavy strokes, darker and lighter.
	for k in int(r.size.y/(9*u)):
		var y := r.position.y+(k+.5)*9*u+rng.randf_range(-2,2)*u
		var x0 := r.position.x+rng.randf_range(0,r.size.x*.3)
		var x1 := minf(x0+rng.randf_range(r.size.x*.3,r.size.x*.9),r.end.x)
		var col := WOOD_D if rng.randf()<.6 else WOOD_L
		col.a=.35
		draw_line(Vector2(x0,y),Vector2(x1,y+rng.randf_range(-3,3)*u),col,rng.randf_range(1.,2.5)*u)
	draw_rect(r,WOOD_D,false,3*u)


func _page(r: Rect2) -> void:
	var u := _u
	draw_rect(r,PAGE)
	# Faint woven texture like Truckful's pages.
	var step := 7*u
	var x := r.position.x
	var c := Color(1,1,1,.025)
	while x<r.end.x:
		draw_line(Vector2(x,r.position.y),Vector2(x,r.end.y),c,1.)
		x+=step
	_dashed(r.grow(-7*u),STITCH,7*u,5*u,1.6*u)


## A rubber stamp: jagged square, rotated, with a mark inside.
func _stamp(c: Vector2,s: float,col: Color,done: bool) -> void:
	var u := _u
	var tr := Transform2D(-.08,c)
	draw_set_transform_matrix(tr)
	var h := s*.5
	var pts := PackedVector2Array()
	var n := 28
	for k in n:
		var t := float(k)/n*4.
		var side := int(t)
		var f := t-side
		var p: Vector2
		match side:
			0: p=Vector2(-h+f*2*h,-h)
			1: p=Vector2(h,-h+f*2*h)
			2: p=Vector2(h-f*2*h,h)
			_: p=Vector2(-h,h-f*2*h)
		p*=1.+(.05 if k%2==0 else -.02)
		pts.append(p)
	pts.append(pts[0])
	draw_polyline(pts,col,2.5*u)
	draw_rect(Rect2(-h*.7,-h*.7,h*1.4,h*1.4),col,false,1.5*u)
	if done:
		draw_polyline(PackedVector2Array([Vector2(-h*.4,0),Vector2(-h*.08,h*.32),Vector2(h*.45,-h*.35)]),col,4*u)
	else:
		draw_arc(Vector2.ZERO,h*.38,0,TAU,16,col,2.5*u)
		for k in 8:
			var a := k*TAU/8
			draw_line(Vector2(cos(a),sin(a))*h*.38,Vector2(cos(a),sin(a))*h*.55,col,2.5*u)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _coin(c: Vector2,r: float) -> void:
	draw_circle(c,r,GOLD)
	draw_arc(c,r,0,TAU,20,Color("#a4701c"),1.5*_u)
	draw_arc(c,r*.6,0,TAU,16,Color("#c98a22"),1.2*_u)


func _head(path: String,r: Rect2) -> void:
	draw_rect(r,Color("#c9b48f"))
	var t: Texture2D=load(path) if ResourceLoader.exists(path) else null
	if t: draw_texture_rect(t,r.grow(-2*_u),false)
	draw_rect(r,INKC,false,1.5*_u)


func _flower(base: Vector2) -> void:
	var u := _u
	# Holder: a leather loop on the spine.
	draw_rect(Rect2(base+Vector2(-14,-10)*u,Vector2(28,150)*u),Color("#8b5a36"))
	draw_rect(Rect2(base+Vector2(-14,-10)*u,Vector2(28,150)*u),WOOD_D,false,2*u)
	draw_line(base+Vector2(0,-8)*u,base+Vector2(6,-120)*u,Color("#4f8a3a"),4*u)
	draw_line(base+Vector2(3,-60)*u,base+Vector2(-22,-80)*u,Color("#5e9a3c"),6*u)
	var c := base+Vector2(6,-128)*u
	for k in 12:
		var a := k*TAU/12
		draw_circle(c+Vector2(cos(a),sin(a))*15*u,8*u,Color("#f7f4ec"))
	draw_circle(c,8*u,Color("#f0c83c"))
	# Pencil.
	var p0 := base+Vector2(-6,330)*u
	var p1 := base+Vector2(-2,180)*u
	var d := (p1-p0).normalized()
	var nrm := Vector2(-d.y,d.x)*6*u
	draw_colored_polygon(PackedVector2Array([p0-nrm,p1-nrm,p1+nrm,p0+nrm]),Color("#f2c14e"))
	draw_colored_polygon(PackedVector2Array([p1-nrm,p1+nrm,p1+d*18*u]),Color("#e8c79a"))
	draw_circle(p1+d*16*u,2.5*u,INKC)
	draw_colored_polygon(PackedVector2Array([p0-nrm,p0+nrm,p0+nrm-d*12*u,p0-nrm-d*12*u]),Color("#e58fa0"))


func _order() -> Dictionary:
	return MoveRun.ORDERS[run.order if run else 0]


func _cargo() -> Array:
	var out: Array=[]
	if run and run.stack and run.stack.keys.size():
		for i in run.stack.keys.size():
			var k: String=run.stack.keys[i]
			var ok: bool=i<run.stack.attached.size() and run.stack.attached[i]
			out.append([k,ok])
	else:
		for k in (_order().queue as Array).slice(0,3): out.append([k,true])
	return out


func _draw() -> void:
	var sz := size
	var land := sz.x>=sz.y
	_u=minf(sz.x/1280.,sz.y/720.) if land else minf(sz.x/560.,sz.y/1200.)
	var u := _u
	var board := Rect2(Vector2(54,46)*u,Vector2(860,650)*u) if land else Rect2(Vector2(14,70)*u,Vector2(532,1100)*u)
	# Tabs behind the board top edge.
	var tx := board.position.x+34*u
	for i in TABS.size():
		var w := 128*u if land else 118*u
		var up := 8*u if i==tab else 0.
		var r := Rect2(tx,board.position.y-34*u-up,w,48*u+up)
		draw_rect(Rect2(r.position+Vector2(0,3*u),r.size),Color(0,0,0,.3))
		draw_rect(r,Color(TABS[i][1]))
		draw_rect(r,INKC.lerp(Color(TABS[i][1]),.5),false,2*u)
		_text(TABS[i][0],Vector2(r.position.x,r.position.y+30*u),(23 if i==tab else 19),INKC,_serif,HORIZONTAL_ALIGNMENT_CENTER,r.size.x)
		tx+=w+6*u
	_wood(board)
	# Metal clip on the spine side.
	var spine := Rect2(board.end.x-70*u,board.position.y+10*u,60*u,board.size.y-20*u) if land else Rect2()
	if land:
		for k in 2:
			var c := spine.position+Vector2(30,50+k*78)*u
			draw_circle(c,26*u,Color("#6f8f6a") if k==0 else Color("#c0473a"))
			draw_arc(c,26*u,0,TAU,24,Color("#e9e2d2"),3*u)
			draw_arc(c,18*u,0,TAU,24,Color(1,1,1,.4),1.5*u)
		_flower(spine.position+Vector2(30,330)*u)
	var inner := board.grow(-16*u)
	if land: inner.size.x-=70*u
	var left: Rect2
	var right: Rect2
	if land:
		left=Rect2(inner.position,Vector2(inner.size.x*.4,inner.size.y))
		right=Rect2(inner.position+Vector2(inner.size.x*.4+10*u,0),Vector2(inner.size.x*.6-10*u,inner.size.y))
	else:
		left=Rect2(inner.position,Vector2(inner.size.x,inner.size.y*.27))
		right=Rect2(inner.position+Vector2(0,inner.size.y*.27+10*u),Vector2(inner.size.x,inner.size.y*.73-10*u))
	_page(left)
	_page(right)
	_list(left)
	_card(right)
	# Money in the corner, like the HUD.
	var money := run.money if run else 75
	_coin(Vector2(sz.x-34*u,40*u),15*u)
	_text(str(money),Vector2(sz.x-56*u,50*u),30,CREAM,_serif,HORIZONTAL_ALIGNMENT_RIGHT,200*u)


func _list(r: Rect2) -> void:
	var u := _u
	var o := _order()
	var x := r.position.x+18*u
	var w := r.size.x-36*u
	var y := r.position.y+18*u
	draw_rect(Rect2(x,y,w,40*u),PAGE_L)
	_text("Мой груз",Vector2(x+10*u,y+29*u),24,CREAM,_serif)
	y+=52*u
	_text("Активные заказы",Vector2(x+4*u,y+22*u),21,CREAM,_serif)
	y+=32*u
	var row := Rect2(x,y,w,52*u)
	draw_rect(row,CREAM)
	_stamp(row.position+Vector2(26,26)*u,34*u,Color("#7a2f22"),false)
	_text(o.line,Vector2(x+52*u,y+33*u),18,INKC,_sans,HORIZONTAL_ALIGNMENT_LEFT,w-110*u)
	var pay := _pay(o)
	_text(str(pay),Vector2(x+w-34*u,y+24*u),18,Color("#8a5a10"),_serif,HORIZONTAL_ALIGNMENT_RIGHT,60*u)
	_coin(Vector2(x+w-16*u,y+18*u),8*u)
	_text(o.client,Vector2(x+w-60*u,y+45*u),13,INKC.lerp(CREAM,.4),_sans,HORIZONTAL_ALIGNMENT_RIGHT,58*u)
	y+=66*u
	_text("Завершённые",Vector2(x+4*u,y+22*u),21,CREAM,_serif)
	y+=34*u
	var done := run.orders_done if run else 0
	if done==0:
		_text("Пока пусто — первый рейс впереди",Vector2(x+6*u,y+18*u),15,DIM)
		y+=34*u
	else:
		draw_rect(Rect2(x,y,w,44*u),PAGE_L)
		_stamp(Vector2(x+22*u,y+22*u),30*u,GREEN,true)
		_text("Сервант Нино ×%d" % done,Vector2(x+46*u,y+28*u),17,CREAM)
		y+=56*u
	_text("Скоро",Vector2(x+4*u,y+22*u),21,DIM,_serif)
	y+=32*u
	for nx in MoveRun.NEXT:
		if y+40*u>r.end.y-14*u: break
		draw_rect(Rect2(x,y,w,40*u),Color(1,1,1,.04))
		_dashed(Rect2(x,y,w,40*u),STITCH,5*u,4*u,1.2*u)
		_text("%s — %s" % [nx[0],nx[1]],Vector2(x+12*u,y+26*u),16,DIM,_sans,HORIZONTAL_ALIGNMENT_LEFT,w-20*u)
		y+=48*u


func _pay(o: Dictionary) -> int:
	var sum := 0
	for k in _cargo(): sum+=int(RoofStack.CATALOG.get(k[0],{}).get("price",0))
	return sum+int(o.tip)


func _card(r: Rect2) -> void:
	var u := _u
	var o := _order()
	var x := r.position.x+18*u
	var w := r.size.x-36*u
	var y := r.position.y+18*u
	_text(o.line,Vector2(x+6*u,y+30*u),27,CREAM,_serif,HORIZONTAL_ALIGNMENT_LEFT,w-90*u)
	_text(str(_pay(o)),Vector2(x+w-40*u,y+30*u),26,GOLD,_serif,HORIZONTAL_ALIGNMENT_RIGHT,80*u)
	_coin(Vector2(x+w-14*u,y+21*u),12*u)
	y+=48*u
	# From → to, with portraits (Truckful 12/13).
	var half := (w-8*u)*.5
	for k in 2:
		var b := Rect2(x+k*(half+8*u),y,half,64*u)
		draw_rect(b,PAGE_L)
		_head("res://assets/ui/pippo_head.png" if k==0 else "res://assets/ui/nino_head.png",Rect2(b.position+Vector2(6,6)*u,Vector2(52,52)*u))
		_text("Отправитель" if k==0 else "Получатель",Vector2(b.position.x+66*u,b.position.y+18*u),12,DIM)
		_text("Бюро «Бруно и Пиппо», Местиа" if k==0 else "%s, новый дом у озера" % o.client,
			Vector2(b.position.x+66*u,b.position.y+38*u),14,CREAM,_sans,HORIZONTAL_ALIGNMENT_LEFT,half-72*u)
	y+=76*u
	# Goals with stamps: ★ main item, ★★ all cargo, ★★★ hot khachapuri.
	var main_ok := true
	var all_ok := true
	for k in _cargo():
		if not k[1]:
			all_ok=false
			if k[0]==o.main: main_ok=false
	var t: float=run.time if run else 0.
	var road := run!=null and run.phase==AlpineRun.Phase.ROAD
	var hot_left := maxf(float(o.hot)-t,0.)
	var goals := [
		["ОБЫЧНАЯ ДОСТАВКА",("В процессе…" if main_ok else "Сервант упал"),"Довези сервант целым до двери Нино.",main_ok and not road],
		["ВЕСЬ ГРУЗ ЦЕЛЫМ",("В процессе…" if all_ok else "Есть потери"),"Ни одна вещь с багажника не должна упасть.",false],
		["ГОРЯЧИЙ ХАЧАПУРИ","Осталось %d:%02d" % [int(hot_left)/60,int(hot_left)%60],"Успей за %d:%02d — Нино добавит чаевые." % [int(o.hot)/60,int(o.hot)%60],false],
	]
	var gh := 92*u if r.size.y>560*u else 78*u
	for i in goals.size():
		var g: Array=goals[i]
		var b := Rect2(x,y,w,gh-10*u)
		draw_rect(b,Color(1,1,1,.035))
		_dashed(b,STITCH,6*u,4*u,1.4*u)
		var bad: bool=g[1].begins_with("Серв") or g[1].begins_with("Есть")
		_stamp(b.position+Vector2(44*u,b.size.y*.5),54*u,(GREEN if g[3] else (Color("#c0473a") if bad else Color("#8a6a58"))),g[3])
		var cx := x+88*u
		var cw := w-96*u
		_text(g[0],Vector2(cx,b.position.y+24*u),17,CREAM,_serif,HORIZONTAL_ALIGNMENT_CENTER,cw)
		_text(g[1],Vector2(cx,b.position.y+46*u),16,(Color("#e4573e") if bad else GOLD),_sans,HORIZONTAL_ALIGNMENT_CENTER,cw)
		_text(g[2],Vector2(cx,b.position.y+68*u),14,DIM.lightened(.25),_sans,HORIZONTAL_ALIGNMENT_CENTER,cw)
		y+=gh
	# Cargo grid with size tags and health bars (Truckful 12/13).
	var cargo := _cargo()
	var lost := 0
	for k in cargo: if not k[1]: lost+=1
	draw_rect(Rect2(x,y,w,30*u),PAGE_L)
	_text("Груз: %d" % cargo.size(),Vector2(x+8*u,y+22*u),18,CREAM,_serif)
	_text("Потери: %d из %d" % [lost,cargo.size()],Vector2(x,y+21*u),14,DIM,_sans,HORIZONTAL_ALIGNMENT_RIGHT,w-8*u)
	y+=38*u
	var cols := 4
	var cell := minf((w-(cols-1)*8*u)/cols,(r.end.y-y-22*u)/2.)
	for i in cols*2:
		var c := Rect2(x+(i%cols)*(cell+8*u),y+(i/cols)*(cell+8*u),cell,cell)
		_dashed(c,STITCH,5*u,4*u,1.2*u)
		if i>=cargo.size(): continue
		var key: String=cargo[i][0]
		var ok: bool=cargo[i][1]
		draw_rect(c.grow(-3*u),Color(1,1,1,.06))
		var tex: Texture2D=load("res://assets/ui/items/%s.png" % key) if ResourceLoader.exists("res://assets/ui/items/%s.png" % key) else null
		if tex: draw_texture_rect(tex,c.grow(-10*u),false,Color(1,1,1,1. if ok else .35))
		var cat: Dictionary=RoofStack.CATALOG.get(key,{})
		var s3: Vector3=cat.get("size",Vector3.ONE*.5)
		var tag := "%d×%d" % [maxi(1,roundi(s3.x/.5)),maxi(1,roundi(s3.z/.5))]
		var tr := Rect2(c.end.x-46*u,c.position.y+3*u,43*u,18*u)
		draw_rect(tr,Color("#3f9a3a"))
		_text(tag,Vector2(tr.position.x,tr.position.y+14*u),13,CREAM,_sans,HORIZONTAL_ALIGNMENT_CENTER,tr.size.x)
		draw_rect(Rect2(c.position.x+4*u,c.end.y-8*u,(c.size.x-8*u)*(1. if ok else 0.),5*u),GREEN if ok else Color("#c0473a"))
		if not ok: _stamp(c.get_center(),cell*.55,Color("#c0473a"),false)
