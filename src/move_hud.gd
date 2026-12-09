class_name MoveHud
extends RefCounted
## Delivery screens in the «Плакат Местии» style (docs/ui_v1/final/S1–S4):
## fly-in, loading «Ещё?», road HUD, pickup, result «Довезли!», pause «Перекур».
## Draws into AlpinePanel; taps go through panel.zones → AlpinePanel._action.

const P = preload("res://src/poster_ui.gd")
static var _lean_alarm := false
static var _lean_since := 0.
static var _lean := 0.


static func unit(p: Control) -> float:
	return clampf(minf(p.size.x,p.size.y)/420.,.6,3.)


static func button(p: AlpinePanel,id: String,r: Rect2,u: float,line: String,kind:="sec",px:=19.,ico:="") -> void:
	p.zones[id]=r
	var down: bool=id in p.touches.values() or (r.has_point(p.get_local_mouse_position()) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	var fill:=P.PAPER
	var col:=P.INK
	match kind:
		"pri": fill=P.RUST; col=P.PAPER
		"dark": fill=P.INK; col=P.PAPER
		"risk": fill=P.MUST
		"dis": fill=P.PAPER2; col=Color(P.INK,.45)
	var rr:=r
	if down: rr.position.y+=4*u
	if kind=="pri" and not down: P.hero(p,rr,u,fill,P.INK)
	else: P.plate(p,rr,u,fill,0. if down or kind=="dis" else 5.)
	if kind=="risk":
		for k in int(rr.size.x/(14*u))+2:
			var x0:=rr.position.x+k*14*u
			p.draw_line(Vector2(x0,rr.end.y-2*u),Vector2(x0+rr.size.y*.6,rr.position.y+2*u),Color("#e9bd5c"),5*u)
		p.draw_rect(rr,P.INK,false,2*u)
	var tw:=0.
	var up:=line.to_upper()
	var f:=P.font("head")
	for ch in up: tw+=f.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px*u)).x+px*u*.12
	var iw:=(px*1.2*u+8*u) if ico!="" else 0.
	var x0:=rr.position.x+(rr.size.x-tw-iw)*.5
	if ico!="":
		P.draw_icon(p,ico,Vector2(x0+px*.6*u,rr.get_center().y),px*1.2*u,col)
		x0+=iw
	P.label(p,Vector2(x0,rr.get_center().y+px*.36*u),line,px*u,col)


## Small square icon button (44u): lifts on hover, sinks on press, tip only on hover.
## spin = icon rotation (rad), ring = 0..1 charge arc around the icon (-1 = none).
static func icon_btn(p: AlpinePanel,id: String,r: Rect2,u: float,ico: String,tip:="",accent:=false,spin:=0.,ring:=-1.) -> void:
	p.zones[id]=r
	var hover:=r.has_point(p.get_local_mouse_position())
	var down: bool=id in p.touches.values() or (hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	var rr:=r
	if down: rr.position.y+=4*u
	elif hover: rr.position.y-=2*u
	P.plate(p,rr,u,P.RUST if accent else P.PAPER,0. if down else (6. if hover else 4.))
	var col:=P.PAPER if accent else P.INK
	var c:=rr.get_center()
	if ring>=0.:
		var rad:=rr.size.x*.36
		p.draw_arc(c,rad,0.,TAU,32,Color(col,.25),3*u,true)
		if ring>0.: p.draw_arc(c,rad,-PI*.5,-PI*.5+TAU*clampf(ring,0.,1.),32,col,3*u,true)
	var side:=rr.size.x*(.44 if ring>=0. else .5)*(1.08 if hover else 1.)
	p.draw_set_transform(c,spin,Vector2.ONE)
	P.draw_icon(p,ico,Vector2.ZERO,side,col)
	p.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	if hover and tip!="" and not p.touch:
		var tw:=P.width_of("head",tip,12*u)+16*u
		var tr:=Rect2(clampf(c.x-tw*.5,4*u,p.size.x-tw-4*u),rr.end.y+8*u,tw,24*u)
		p.draw_rect(tr,Color(P.INK,.9))
		P.text(p,"head",tr.position+Vector2(0,17*u),tip,12*u,P.PAPER,HORIZONTAL_ALIGNMENT_CENTER,tw)


## Gear left of the pause button: fine-tuning panel (K) right from the HUD.
static func gear(p: AlpinePanel,pb: Rect2,u: float,now: float) -> Rect2:
	var gr:=Rect2(pb.position.x-10*u-pb.size.x,pb.position.y,pb.size.x,pb.size.y)
	var hover:=gr.has_point(p.get_local_mouse_position())
	icon_btn(p,"lab",gr,u,"gear","Настройки · K",false,now*1.6 if hover else 0.)
	return gr


## ---------------------------------------------------------------- top row
static func top_row(p: AlpinePanel,r: MoveRun,u: float) -> float:
	# «Кромка»: pause top-right (same spot as on the road), coins next to it.
	var pad:=14*u
	var top:=14*u
	var pb:=Rect2(p.size.x-pad-44*u,top,44*u,44*u)
	button(p,"pause",pb,u,"","sec",19.,"")
	P.draw_icon(p,"pause",pb.get_center(),18*u)
	var cr:=P.coins(p,Vector2(pb.position.x-8*u,top),u,r.money if r.phase==AlpineRun.Phase.RESULT else r.payout())
	var mid:=Rect2(pad,top,cr.position.x-8*u-pad,48*u)
	if p.size.aspect()>1.:
		var w:=minf(mid.size.x,460*u)
		mid=Rect2(p.size.x*.5-w*.5,top,w,48*u)
	P.plate(p,mid,u)
	if r.phase==AlpineRun.Phase.PACK: _slots(p,r,mid,u)
	else: _route(p,r,mid,u)
	return top+48*u


static func _route(p: AlpinePanel,r: MoveRun,m: Rect2,u: float) -> void:
	var who:String=MoveRun.ORDERS[r.order].client
	P.label(p,m.position+Vector2(12*u,17*u),("покатушки" if r.free_ride else "к "+who.split(" ")[0].to_lower()),10*u)
	if r.free_ride: return
	var left:=maxf(r.c.length-r.station,0.)
	P.text(p,"num",Vector2(m.position.x,m.position.y+21*u),"%d м" % roundi(left),19*u,P.INK,HORIZONTAL_ALIGNMENT_RIGHT,m.size.x-12*u)
	var a:=m.position.x+14*u
	var b:=m.end.x-14*u
	var y:=m.position.y+32*u
	var k:=clampf(r.station/r.c.length,0.,1.)
	p.draw_rect(Rect2(a,y,b-a,4*u),P.INK)
	p.draw_rect(Rect2(a,y,(b-a)*k,4*u),P.RUST)
	for s in r.c.checks:
		var x:=a+(b-a)*clampf(float(s)/r.c.length,0.,1.)
		var end:=float(s)>=r.c.length-1.
		P.draw_icon(p,"shed" if end else "tower",Vector2(x,y-4*u),14*u,P.RUST if end else P.INK)
	var cx:=a+(b-a)*k
	var car:=PackedVector2Array([Vector2(cx-10*u,y+4*u),Vector2(cx-7*u,y-3*u),Vector2(cx+2*u,y-6*u),Vector2(cx+10*u,y),Vector2(cx+10*u,y+4*u)])
	p.draw_colored_polygon(car,P.RUST)
	p.draw_polyline(car+PackedVector2Array([car[0]]),P.INK,1.5*u)


static func _slots(p: AlpinePanel,r: MoveRun,m: Rect2,u: float) -> void:
	var n:=maxi(r.queue.size(),1)
	var gap:=4*u
	var w:=(m.size.x-12*u-gap*(n-1))/n
	for i in n:
		var s:=Rect2(m.position.x+6*u+i*(w+gap),m.position.y+6*u,w,36*u)
		var key:String=r.queue[i] if i<r.queue.size() else ""
		var on:=i<r.loaded
		var cur:=i==r.loaded and r.asking
		if on: p.draw_rect(s,P.SKY)
		if cur: p.draw_rect(s,Color(P.RUST,.15))
		p.draw_rect(s,P.RUST if cur else (P.INK if on else Color(P.INK,.25)),false,(3. if cur else 2.)*u)
		if key!="" and (on or cur): P.draw_image(p,P.item_icon(key),s.grow(-3*u))


## ---------------------------------------------------------------- signals
static func level(p: AlpinePanel,r: MoveRun,c: Vector2,u: float) -> void:
	var w:=150*u
	var h:=26*u
	var tube:=Rect2(c.x-w*.5,c.y,w,h)
	# Lean: strain with the side the tower leans to (sum of slot offsets).
	var side:=0.
	for j in r.stack.jig: side+=j.x
	var target:=clampf(r.stack.strain,0.,1.)*(1. if side>=0. else -1.)
	_lean=lerpf(_lean,target,.25)
	var now:=Time.get_ticks_msec()*.001
	var hot:=absf(_lean)>.76
	if hot and not _lean_alarm:
		if _lean_since<=0.: _lean_since=now
		if now-_lean_since>.25: _lean_alarm=true
	elif not hot: _lean_since=0.
	if _lean_alarm and absf(_lean)<.4: _lean_alarm=false
	P.pill(p,tube,u,P.PAPER,0.)
	var dz:=w*.24
	for side_k in [0,1]:
		var z:=Rect2(tube.position.x+(0. if side_k==0 else w-dz),tube.position.y,dz,h).grow(-2*u)
		for k in 6:
			var x0:=z.position.x+k*8*u
			p.draw_line(Vector2(x0,z.end.y),Vector2(minf(x0+h*.7,z.end.x),z.position.y),P.RUST,3*u)
	p.draw_style_box(_ring(tube,u,P.BRAKE if _lean_alarm else P.INK),tube)
	for k in [-1,1]: p.draw_line(Vector2(c.x+k*21*u,tube.position.y+5*u),Vector2(c.x+k*21*u,tube.end.y-5*u),P.INK,2*u)
	var bx:=c.x+_lean*(w*.5-20*u)
	var bub:=Rect2(bx-14*u,tube.position.y+5*u,28*u,16*u)
	var sb:=StyleBoxFlat.new()
	sb.bg_color=P.BRAKE if _lean_alarm else P.MUST
	sb.set_corner_radius_all(int(8*u))
	sb.border_color=P.INK
	sb.set_border_width_all(maxi(1,int(2*u)))
	p.draw_style_box(sb,bub)
	p.draw_rect(Rect2(bx-7*u,bub.position.y+3*u,9*u,3*u),Color(1,1,1,.55))
	if _lean_alarm:
		var wob:=sin(now*12.6)*.07
		var lr:=Rect2(c.x-62*u,tube.end.y+6*u,124*u,30*u)
		p.draw_set_transform(lr.get_center(),wob,Vector2.ONE)
		var lr0:=Rect2(-lr.size*.5,lr.size)
		P.plate(p,lr0,u,P.PAPER,0.)
		_triangle(p,lr0.position+Vector2(20*u,15*u),11*u,u)
		P.label(p,lr0.position+Vector2(38*u,21*u),"крен",15*u,P.BRAKE)
		p.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)


static func _ring(r: Rect2,u: float,col: Color) -> StyleBoxFlat:
	var sb:=StyleBoxFlat.new()
	sb.draw_center=false
	sb.set_corner_radius_all(int(r.size.y*.5))
	sb.border_color=col
	sb.set_border_width_all(maxi(1,int(2*u)))
	return sb


static func _triangle(p: CanvasItem,c: Vector2,s: float,u: float) -> void:
	var pts:=PackedVector2Array([c+Vector2(0,-s),c+Vector2(s*1.1,s*.8),c+Vector2(-s*1.1,s*.8)])
	p.draw_colored_polygon(pts,P.MUST)
	p.draw_polyline(pts+PackedVector2Array([pts[0]]),P.INK,2*u)
	p.draw_rect(Rect2(c.x-1.2*u,c.y-s*.45,2.4*u,s*.6),P.INK)
	p.draw_rect(Rect2(c.x-1.2*u,c.y+s*.3,2.4*u,2.4*u),P.INK)


static func khach(p: AlpinePanel,r: MoveRun,right_top: Vector2,u: float) -> void:
	var hot:float=MoveRun.ORDERS[r.order].hot
	var left:=hot-r.time
	var state:=0 if left>15. else (1 if left>0. else 2)
	var box:=Rect2(right_top-Vector2(96*u,0),Vector2(96*u,38*u))
	P.plate(p,box,u)
	var ic:=box.position+Vector2(20*u,box.size.y*.5)
	P.draw_icon(p,"khach",ic,28*u,Color.WHITE if state<2 else Color(.6,.6,.6))
	if state<2:
		var t:=Time.get_ticks_msec()*.004
		for k in 3:
			var sx:=ic.x+(k-1)*6*u
			var pts:=PackedVector2Array()
			for n in 4: pts.append(Vector2(sx+sin(t+n*.9+k)*1.6*u,ic.y-8*u-n*3*u))
			p.draw_polyline(pts,Color(P.INK2,.5 if state==0 else .25),1.4*u)
	P.label(p,box.position+Vector2(38*u,14*u),["горячий","остывает","остыл"][state],8.5*u,P.INK2)
	var num:="—" if state==2 else "%d:%02d" % [int(left)/60,int(left)%60]
	P.text(p,"num",box.position+Vector2(38*u,33*u),num,20*u,[P.INK,P.RUST,Color(P.INK,.4)][state])


## Pippo control: one pill, state + action; gloves are status pips.
static func pippo(p: AlpinePanel,r: MoveRun,r0: Rect2,u: float) -> void:
	var inside:=r.pip in [MoveRun.Pip.INSIDE,MoveRun.Pip.DOWN]
	var state:="На крыше"
	var act:="в салон"
	match r.pip:
		MoveRun.Pip.INSIDE: state="В салоне"; act="на крышу"
		MoveRun.Pip.DOWN: state="Ныряет"; act=""
		MoveRun.Pip.UP: state="Лезет"; act=""
		MoveRun.Pip.OUT: state="На дороге"; act="ждём"
	if r.pick_mode in [1,2,3,4,5]: state="Бегает"; act="собирает"
	if r.stack.strain>.8 and r.pip==MoveRun.Pip.TOP: state="Держит!"
	p.zones["pippo"]=r0
	var down: bool="pippo" in p.touches.values()
	var rr:=r0
	if down: rr.position.y+=3*u
	var shake:=Vector2(sin(Time.get_ticks_msec()*.06)*2*u,0) if state=="Держит!" else Vector2.ZERO
	rr.position+=shake
	P.pill(p,rr,u,P.TEAL if inside else P.PAPER,0. if down else 4.)
	var fc:=rr.position+Vector2(28*u,rr.size.y*.5)
	p.draw_circle(fc,22*u,P.TEAL_L if inside else P.PIPPO)
	var head:=P.image("res://assets/ui/pippo_head.png")
	if head!=null:
		var hs:=head.get_size()
		var side:=hs.x*.62
		p.draw_texture_rect_region(head,Rect2(fc-Vector2(20,20)*u,Vector2(40,40)*u),Rect2(hs.x*.19,hs.y*.02,side,side),Color(.8,.85,.85) if inside else Color.WHITE)
	p.draw_arc(fc,21*u,0.,TAU,40,P.INK,2*u,true)
	var tc:=P.PAPER if inside else P.INK
	P.text(p,"head",rr.position+Vector2(58*u,26*u),state,15*u,tc)
	var key_hint:="" if p.touch else "Q · "
	if act!="": P.label(p,rr.position+Vector2(58*u,42*u),(("" if p.touch else key_hint)+("тап · " if p.touch else ""))+act,9.5*u,P.MUST if inside else P.RUST)
	# Gloves capsule.
	var cap:=Rect2(rr.end.x-58*u,rr.position.y+rr.size.y*.5-13*u,48*u,26*u)
	var sb:=StyleBoxFlat.new()
	sb.bg_color=P.INK
	sb.set_corner_radius_all(int(13*u))
	p.draw_style_box(sb,cap)
	for k in MoveRun.GLOVES:
		P.draw_icon(p,"glove",cap.position+Vector2(13*u+k*22*u,13*u),18*u,P.MUST if k<r.gloves and not inside else Color(P.PAPER,.22))


## Touch controls: arrows left, round brake + tall gas right.
static func pedals(p: AlpinePanel,u: float) -> void:
	var b:=p.size.y-26*u
	for i in 2:
		var id: String=["left","right"][i]
		var r:=Rect2(14*u+i*90*u,b-84*u,80*u,84*u)
		p.zones[id]=r
		var down: bool=id in p.touches.values()
		var rr:=r
		if down: rr.position.y+=3*u
		P.plate(p,rr,u,P.PAPER2 if down else P.PAPER,0. if down else 3.)
		p.draw_set_transform(rr.get_center(),0.,Vector2(-1. if i==0 else 1.,1.))
		P.draw_icon(p,"go",Vector2.ZERO,32*u)
		p.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	var bc:=Vector2(p.size.x-14*u-84*u-10*u-42*u,b-42*u)
	var br:=Rect2(bc-Vector2(42,42)*u,Vector2(84,84)*u)
	p.zones["brake"]=br
	var bd: bool="brake" in p.touches.values()
	P.disc(p,bc+(Vector2(0,3*u) if bd else Vector2.ZERO),42*u,u,P.BRAKE,0. if bd else 5.)
	P.draw_icon(p,"brake",bc+Vector2(0,-6*u+(3*u if bd else 0.)),36*u,P.CREAM)
	P.label(p,Vector2(br.position.x,bc.y+26*u+(3*u if bd else 0.)),"тормоз",9*u,P.CREAM,HORIZONTAL_ALIGNMENT_CENTER,br.size.x)
	var gr:=Rect2(p.size.x-14*u-84*u,b-128*u,84*u,128*u)
	p.zones["gas"]=gr
	var gd: bool="gas" in p.touches.values()
	var g2:=gr
	if gd: g2.position.y+=4*u
	var sb:=StyleBoxFlat.new()
	sb.bg_color=P.GAS
	sb.set_corner_radius_all(int(14*u))
	sb.border_color=P.INK
	sb.set_border_width_all(maxi(1,int(2*u)))
	sb.shadow_color=P.INK
	sb.shadow_offset=Vector2(0,0. if gd else 5*u)
	p.draw_style_box(sb,g2)
	P.draw_icon(p,"gas",g2.get_center()+Vector2(0,-8*u),40*u,P.CREAM)
	P.label(p,Vector2(g2.position.x,g2.get_center().y+34*u),"газ",10*u,P.CREAM,HORIZONTAL_ALIGNMENT_CENTER,g2.size.x)


## ---------------------------------------------------------------- screens
static func draw(p: AlpinePanel,r: MoveRun) -> void:
	if p.hide_hud: return
	var u:=unit(p)
	var portrait:=p.size.aspect()<.85
	match r.phase:
		AlpineRun.Phase.FLY: _fly(p,r,u)
		AlpineRun.Phase.PACK: _loading(p,r,u,portrait)
		AlpineRun.Phase.ROAD,AlpineRun.Phase.STOP: _road(p,r,u,portrait)
		AlpineRun.Phase.RESULT: _result(p,r,u,portrait)


static func _fly(p: AlpinePanel,r: MoveRun,u: float) -> void:
	var w:=minf(p.size.x-40*u,380*u)
	var x:=p.size.x*.5-w*.5
	var y:=p.size.y-200*u
	var pr:=Rect2(x,y,w,120*u)
	P.hero(p,pr,u,P.PAPER,P.RUST)
	P.text(p,"disp",Vector2(x,y+56*u),"БРУНО И ПИППО",40*u,P.INK,HORIZONTAL_ALIGNMENT_CENTER,w)
	var tag:=Rect2(x+16*u,y+72*u,w-32*u,30*u)
	p.draw_rect(tag,P.INK)
	P.label(p,Vector2(tag.position.x,tag.position.y+20*u),"не влезает? довезём сверху",11*u,P.PAPER,HORIZONTAL_ALIGNMENT_CENTER,tag.size.x)
	var hw:=170*u
	p.draw_rect(Rect2(p.size.x*.5-hw*.5,p.size.y-62*u,hw,26*u),P.INK)
	P.label(p,Vector2(p.size.x*.5-hw*.5,p.size.y-44*u),"коснись — пропустить",10*u,P.PAPER,HORIZONTAL_ALIGNMENT_CENTER,hw)
	p.zones["skipfly"]=Rect2(Vector2.ZERO,p.size)


static func _loading(p: AlpinePanel,r: MoveRun,u: float,portrait: bool) -> void:
	var y0:=top_row(p,r,u)
	if portrait: u*=1.4
	var key:=r.next_key()
	var offer:=r.asking and key!=""
	var pad:=14*u
	var w:=p.size.x-2*pad if portrait else minf(420*u,p.size.x*.42)
	var x:=pad if portrait else p.size.x-pad-w
	var b:=p.size.y-24*u
	# Main row.
	var can_go:=r.stack.count()>0 and r.unloading=="" and (offer or key=="" or r.house_fall)
	var go_line:="Поехали"
	if r.unloading!="": go_line="Снимаем…"
	elif not can_go: go_line="Грузим…"
	var now:=r.stack.risk()
	var next:=r.stack.risk(key) if offer else now
	var state:=0 if next<.45 else (1 if next<.75 else 2)
	# Compact «Кромка» loading: one ink-edged card + one button row, ~120u tall.
	w=minf(w,360*u) if not portrait else w
	x=pad if portrait else p.size.x-pad-w
	var bh:=48*u
	var row:=Rect2(x,b-bh,w,bh)
	var off:=r.removable()
	if offer:
		var sk:=bh
		button(p,"skip",Rect2(row.position,Vector2(sk,bh)),u,"✕","sec",16.)
		var mw:=(w-sk-16*u)*.42
		button(p,"more",Rect2(row.position.x+sk+8*u,row.position.y,mw,bh),u,("Риск" if state==2 else "Ещё")+" +%d" % r.price_of(key),"risk" if state==2 else "sec",10.5 if portrait else 14.,"plus")
		var gx:=row.position.x+sk+mw+16*u
		button(p,"start" if can_go else "wait",Rect2(gx,row.position.y,row.end.x-gx,bh),u,go_line,"pri" if can_go else "dis",12. if portrait else 16.,"go" if can_go else "")
	else:
		button(p,"start" if can_go else "wait",row,u,go_line,"pri" if can_go else "dis",17.,"go" if can_go else "")
	var ch:=64*u
	var card:=Rect2(x,row.position.y-10*u-ch,w,ch)
	P.plate(p,card,u,P.PAPER,3.)
	var ic:=Rect2(card.position+Vector2(8*u,8*u),Vector2(48*u,48*u))
	p.draw_rect(ic,P.SKY)
	p.draw_rect(ic,P.INK,false,2*u)
	var show_key: String=key if key!="" else (String(r.queue[r.loaded-1]) if r.loaded>0 else "")
	if show_key!="": P.draw_image(p,P.item_icon(show_key),ic.grow(-4*u))
	var tx:=ic.end.x+10*u
	var rx:=card.end.x-10*u
	if off!="":
		var tb:=Rect2(card.end.x-44*u,card.position.y+8*u,36*u,22*u)
		button(p,"takeoff",tb,u,"↓","sec",12.)
		rx=tb.position.x-8*u
	var lab_top:="ещё одну?" if offer else ("всё на крыше" if key=="" else "грузим")
	if r.house_fall: lab_top="упало у дома"
	var name:=String(RoofStack.CATALOG[show_key].label) if show_key!="" else ""
	if show_key!="" and r.is_special(show_key): name="★ "+name
	P.label(p,Vector2(tx,card.position.y+18*u),lab_top,9*u,P.RUST)
	P.text(p,"head",Vector2(tx,card.position.y+38*u),name,17*u,P.INK,HORIZONTAL_ALIGNMENT_LEFT,rx-tx)
	var bar:=Rect2(tx,card.position.y+46*u,card.end.x-tx-10*u,8*u)
	p.draw_rect(bar,P.PAPER2)
	var cols:=[P.OK,P.MUST,P.BRAKE]
	var s_now:=0 if now<.45 else (1 if now<.75 else 2)
	p.draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(now,0.,1.),bar.size.y)),cols[s_now])
	if next>now:
		var hx:=bar.position.x+bar.size.x*now
		var hw:=bar.size.x*clampf(next-now,0.,1.-now)
		var k:=0.
		while k<hw:
			p.draw_line(Vector2(hx+k,bar.end.y),Vector2(minf(hx+k+bar.size.y,hx+hw),bar.position.y),cols[state],2*u)
			k+=5*u
	for t in [.45,.75]: p.draw_rect(Rect2(bar.position.x+bar.size.x*t-1*u,bar.position.y-2*u,2*u,bar.size.y+4*u),P.INK)
	p.draw_rect(bar,P.INK,false,1.5*u)
	if state==2:
		var pulse:=.5+.5*sin(Time.get_ticks_msec()*.008)
		p.draw_rect(card.grow(2*u),Color(P.BRAKE,.4+.5*pulse),false,3*u)
	var y:=card.position.y
	# Pippo pill above the card (portrait) or bottom-left (landscape, same «Крыша Q»
	# pill as on the road).
	if portrait:
		pippo(p,r,Rect2(pad,y0+12*u,190*u,48*u),u)
	else:
		_pip_pill(p,r,Rect2(18*u,p.size.y-18*u-52*u,0,52*u),u,Time.get_ticks_msec()*.001)


static func _road(p: AlpinePanel,r: MoveRun,u: float,portrait: bool) -> void:
	if r.free_ride:
		_road_free(p,r,u,portrait)
		return
	# Phones: thumbs and a glance from arm's length — the road HUD runs 1.3× larger.
	if portrait: u*=1.3
	# «Кромка + Пальцы» (docs/ui_v2/vF_final): thread route on top, lean on the screen edge,
	# Pippo pill + wheel bottom-left, pedals bottom-right; cash and khachapuri by event only.
	var now:=Time.get_ticks_msec()*.001
	_lean_step(r,now)
	_edge(p,u,now)
	var top:=_thread(p,r,u,portrait)
	var right_y:=top
	right_y=_cash(p,r,u,right_y,now)
	right_y=_hot(p,r,u,right_y)
	var touch:=p.touch or portrait
	var base:=p.size.y-(22 if portrait else 18)*u
	if touch:
		_wheel(p,u,Vector2(18*u+46*u,base-46*u))
		_pedals2(p,u,base,now)
	elif r.phase_time<10.:
		var hint:="WASD · руль и газ   Q · Пиппо   R · на дорогу"
		var hw:=P.width_of("head",hint,12*u)+28*u
		var hr:=Rect2(p.size.x-14*u-hw,base-34*u,hw,34*u)
		var fade:=clampf(10.-r.phase_time,0.,1.)
		p.draw_rect(hr,Color(P.INK,.85*fade))
		P.text(p,"head",Vector2(hr.position.x,hr.position.y+22*u),hint,12*u,Color(P.PAPER,fade),HORIZONTAL_ALIGNMENT_CENTER,hr.size.x)
	var pr:=Rect2(18*u,(base-92*u-14*u if touch else base)-52*u,0,52*u)
	_pip_pill(p,r,pr,u,now)
	# Pickup: arrow on the edge towards the lost thing, gas = leave without him.
	if r.pick_mode in [1,2,3,4]:
		var tag:="Вещь на обочине"
		var tw:=P.width_of("head",tag,15*u)+54*u
		var tr:=Rect2(p.size.x-tw-(6 if touch else 14)*u,p.size.y*.42,tw,40*u)
		var bob:=sin(now*6.)*3*u
		tr.position.x+=bob
		P.plate(p,tr,u,P.PAPER,4.)
		P.text(p,"head",tr.position+Vector2(14*u,26*u),tag,15*u)
		_arrow(p,tr.position+Vector2(tw-24*u,20*u),12*u,P.RUST)
		var gl:="Газ — уехать без него"
		var gw:=P.width_of("head",gl,14*u)+28*u
		var gy:=(pr.position.y-12*u if touch else base-44*u)
		var gr:=Rect2(p.size.x-14*u-gw,gy-40*u,gw,40*u)
		P.plate(p,gr,u,P.PAPER,4.)
		P.text(p,"head",gr.position+Vector2(14*u,26*u),gl,14*u)


static func _road_free(p: AlpinePanel,r: MoveRun,u: float,portrait: bool) -> void:
	# Same «Кромка + Пальцы» layout as the delivery road, buttons as small icons
	# next to pause: flight (fan spins in the air, ring = charge), order (pin), settings.
	if portrait: u*=1.3
	var now:=Time.get_ticks_msec()*.001
	var pad:=14*u
	var top:=14*u
	var pb:=Rect2(p.size.x-pad-44*u,top,44*u,44*u)
	icon_btn(p,"pause",pb,u,"pause","Пауза · Esc")
	var gr:=gear(p,pb,u,now)
	var fr:=Rect2(gr.position.x-10*u-44*u,top,44*u,44*u)
	var fl:="Посадка" if r.car.flying else "Взлёт"
	var spin:=now*(9. if r.car.flying else 0.)
	if r.car.landing: spin=now*4.
	icon_btn(p,"flight",fr,u,"fan","%s · E · %d%%" % [fl,roundi(r.car.reserve*100.)],r.car.flying,spin,r.car.reserve)
	var orr:=Rect2(fr.position.x-10*u-44*u,top,44*u,44*u)
	icon_btn(p,"order",orr,u,"pin","К заказу · Enter",false,sin(now*2.4)*.12)
	var touch:=p.touch or portrait
	var base:=p.size.y-(22 if portrait else 18)*u
	if touch:
		_wheel(p,u,Vector2(18*u+46*u,base-46*u))
		_pedals2(p,u,base,now)
	var pr:=Rect2(18*u,(base-92*u-14*u if touch else base)-52*u,0,52*u)
	_pip_pill(p,r,pr,u,now)


## Smoothed signed lean (-1 left … 1 right) with a 0.25 s hysteresis alarm.
static func _lean_step(r: MoveRun,now: float) -> void:
	var side:=0.
	for j in r.stack.jig: side+=j.x
	var target:=clampf(r.stack.strain,0.,1.)*(1. if side>=0. else -1.)
	_lean=lerpf(_lean,target,.25)
	var hot:=absf(_lean)>.6
	if hot and not _lean_alarm:
		if _lean_since<=0.: _lean_since=now
		if now-_lean_since>.25: _lean_alarm=true
	elif not hot: _lean_since=0.
	if _lean_alarm and absf(_lean)<.35: _lean_alarm=false


## Lean on the screen edge: a rust band grows on the side the load falls to.
static func _edge(p: AlpinePanel,u: float,now: float) -> void:
	var k:=clampf((absf(_lean)-.25)/.6,0.,1.)
	if k<=.01: return
	var pulse:=(.75+.25*sin(now*14.)) if _lean_alarm else 1.
	var w:=(14.+40.*k)*u*pulse
	var y0:=p.size.y*.16
	var y1:=p.size.y*.86
	var right:=_lean>0.
	var x0:=p.size.x-w if right else 0.
	var outer:=Color(P.BRAKE,.95*k)
	var inner:=Color(P.BRAKE,0.)
	var pts:=PackedVector2Array([Vector2(x0,y0),Vector2(x0+w,y0),Vector2(x0+w,y1),Vector2(x0,y1)])
	var cols:=PackedColorArray([inner,outer,outer,inner]) if right else PackedColorArray([outer,inner,inner,outer])
	p.draw_polygon(pts,cols)
	var ex:=p.size.x-6*u if right else 0.
	p.draw_rect(Rect2(ex,y0,6*u,y1-y0),Color(P.INK if _lean_alarm else P.BRAKE,.9*k))
	if _lean_alarm:
		var c:=Vector2(p.size.x-w-26*u if right else w+26*u,p.size.y*.5)
		_triangle(p,c,18*u,u)


## Route as a thin thread along the top: beads = checks, car = progress, tag at the next check.
static func _thread(p: AlpinePanel,r: MoveRun,u: float,portrait: bool) -> float:
	var pad:=14*u
	var top:=14*u
	var pb:=Rect2(p.size.x-pad-44*u,top,44*u,44*u)
	icon_btn(p,"pause",pb,u,"pause","Пауза · Esc")
	var gr:=gear(p,pb,u,Time.get_ticks_msec()*.001)
	var a:=pad+6*u
	var b:=gr.position.x-14*u
	var y:=top+14*u
	var L:=maxf(r.c.length,1.)
	var k:=clampf(r.station/L,0.,1.)
	p.draw_line(Vector2(a,y+1.5*u),Vector2(b,y+1.5*u),Color(P.INK,.35),3*u)
	p.draw_line(Vector2(a,y),Vector2(b,y),P.INK,2*u)
	var next:=L
	var next_i:=-1
	var i:=0
	for s in r.c.checks:
		var f:=float(s)
		if f>r.station and f<next:
			next=f
			next_i=i
		i+=1
	i=0
	for s in r.c.checks:
		var x:=a+(b-a)*clampf(float(s)/L,0.,1.)
		var passed:=float(s)<=r.station
		var is_next:=i==next_i
		p.draw_circle(Vector2(x,y),(6. if is_next else 4.5)*u,P.RUST if is_next else (P.TEAL if passed else P.PAPER))
		p.draw_arc(Vector2(x,y),(6. if is_next else 4.5)*u,0.,TAU,20,P.INK,1.6*u,true)
		i+=1
	var cx:=a+(b-a)*k
	var car:=PackedVector2Array([Vector2(cx-11*u,y+4*u),Vector2(cx-8*u,y-3*u),Vector2(cx+2*u,y-7*u),Vector2(cx+11*u,y-1*u),Vector2(cx+11*u,y+4*u)])
	p.draw_colored_polygon(car,P.PAPER)
	p.draw_polyline(car+PackedVector2Array([car[0]]),P.INK,1.6*u)
	var who:String=MoveRun.ORDERS[r.order].client
	var name:=who.split(" ")[0] if next_i<0 or next>=L-1. else "Башня"
	var left:=maxf(next-r.station,0.)
	var num:="%d м" % roundi(left)
	var px:=(26. if portrait else 20.)*u
	var w:=P.width_of("head",name,px*.7)+P.width_of("num",num,px)+30*u
	var nx:=a+(b-a)*clampf(next/L,0.,1.)
	var tag:=Rect2(clampf(nx-w*.5,pad,b-w),y+12*u,w,px*1.55)
	P.plate(p,tag,u,P.PAPER,4.)
	P.text(p,"head",tag.position+Vector2(10*u,tag.size.y*.66),name,px*.7)
	P.text(p,"num",tag.position+Vector2(0,tag.size.y*.72),num,px,P.INK,HORIZONTAL_ALIGNMENT_RIGHT,tag.size.x-10*u)
	return tag.end.y


static var _pay_seen := -1
static var _pay_at := -10.
static var _pay_add := 0

## Cash shows up only when money changes (2.2 s), under the pause button.
static func _cash(p: AlpinePanel,r: MoveRun,u: float,y: float,now: float) -> float:
	var pay:=r.payout()
	if _pay_seen<0: _pay_seen=pay
	if pay!=_pay_seen:
		_pay_add=pay-_pay_seen
		_pay_seen=pay
		_pay_at=now
	var t:=now-_pay_at
	if t>2.2: return y
	var a:=clampf(minf(t/.15,(2.2-t)/.3),0.,1.)
	var line:="%+d · %d" % [_pay_add,pay]
	var w:=P.width_of("num",line,18*u)+48*u
	var box:=Rect2(p.size.x-14*u-w,y+8*u-(1.-a)*10*u,w,36*u)
	P.plate(p,box,u,Color(P.PAPER,a),4.*a)
	p.draw_circle(box.position+Vector2(18*u,18*u),9*u,Color(P.MUST,a))
	p.draw_arc(box.position+Vector2(18*u,18*u),9*u,0.,TAU,20,Color(P.INK,a),1.6*u,true)
	P.text(p,"num",box.position+Vector2(34*u,26*u),line,18*u,Color(P.INK,a))
	return box.end.y


## Khachapuri: only in the last 30 s and after it went cold.
static func _hot(p: AlpinePanel,r: MoveRun,u: float,y: float) -> float:
	var hot:float=MoveRun.ORDERS[r.order].hot
	var left:=hot-r.time
	if left>30.: return y
	var cold:=left<=0.
	var line:="остыл" if cold else "%d:%02d" % [int(left)/60,int(left)%60]
	var w:=P.width_of("head","Хачапури",15*u)+P.width_of("num",line,18*u)+40*u
	var box:=Rect2(p.size.x-14*u-w,y+8*u,w,36*u)
	P.plate(p,box,u,P.PAPER,4.)
	P.text(p,"head",box.position+Vector2(12*u,24*u),"Хачапури",15*u)
	P.text(p,"num",box.position+Vector2(0,26*u),line,18*u,Color(P.INK,.45) if cold else P.RUST,HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-12*u)
	return box.end.y


static var _caught_at := -10.

## Pippo pill: portrait, one word, Q keycap; tap = Q. «ПОЙМАЛ!» stamps next to it.
static func _pip_pill(p: AlpinePanel,r: MoveRun,r0: Rect2,u: float,now: float) -> void:
	var state:="Крыша"
	match r.pip:
		MoveRun.Pip.INSIDE: state="Салон"
		MoveRun.Pip.DOWN: state="Ныряет"
		MoveRun.Pip.UP: state="Лезет"
		MoveRun.Pip.OUT: state="На дороге"
	if r.pick_mode in [1,2,3,4,5]: state="Бежит"
	if r.stack.strain>.8 and r.pip==MoveRun.Pip.TOP: state="Ловит"
	if r._catch_t>.45: _caught_at=now
	var inside:=r.pip in [MoveRun.Pip.INSIDE,MoveRun.Pip.DOWN]
	var px:=19*u
	var w:=62*u+P.width_of("head",state,px)+46*u
	var rr:=Rect2(r0.position,Vector2(w,r0.size.y))
	p.zones["pippo"]=rr
	var down: bool="pippo" in p.touches.values()
	if down: rr.position.y+=3*u
	if state=="Ловит": rr.position.x+=sin(now*40.)*2*u
	P.pill(p,rr,u,P.TEAL if inside else P.PAPER,0. if down else 4.)
	var fc:=rr.position+Vector2(rr.size.y*.5,rr.size.y*.5)
	var fr:=rr.size.y*.5-5*u
	p.draw_circle(fc,fr,P.TEAL_L if (inside or state=="Ловит") else P.PIPPO)
	var head:=P.image("res://assets/ui/pippo_head.png")
	if head!=null:
		var hs:=head.get_size()
		var side:=hs.x*.62
		p.draw_texture_rect_region(head,Rect2(fc-Vector2.ONE*(fr-1*u),Vector2.ONE*(fr-1*u)*2),Rect2(hs.x*.19,hs.y*.02,side,side),Color(.8,.85,.85) if inside else Color.WHITE)
	p.draw_arc(fc,fr,0.,TAU,40,P.INK,2*u,true)
	P.text(p,"head",rr.position+Vector2(rr.size.y+6*u,rr.size.y*.5+px*.36),state,px,P.PAPER if inside else P.INK)
	var kc:=Rect2(rr.end.x-38*u,rr.position.y+rr.size.y*.5-13*u,26*u,26*u)
	p.draw_rect(kc,P.PAPER2 if not inside else P.PAPER)
	p.draw_rect(kc,P.INK,false,1.6*u)
	P.text(p,"head",kc.position+Vector2(0,19*u),"Q",15*u,P.INK,HORIZONTAL_ALIGNMENT_CENTER,kc.size.x)
	var t:=now-_caught_at
	if t<1.3:
		var sc:=1.+.35*maxf(0.,1.-t/.18)
		var a:=clampf((1.3-t)/.3,0.,1.)
		var st:=Rect2(-62*u,-20*u,124*u,40*u)
		p.draw_set_transform(Vector2(rr.end.x+76*u,rr.position.y-10*u),-.08,Vector2.ONE*sc)
		p.draw_rect(st,Color(P.PAPER,a))
		p.draw_rect(st,Color(P.TEAL,a),false,3*u)
		P.text(p,"head",st.position+Vector2(0,27*u),"ПОЙМАЛ!",19*u,Color(P.TEAL,a),HORIZONTAL_ALIGNMENT_CENTER,st.size.x)
		p.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)


## Steering wheel (touch): left / right halves are the steer zones; it tilts with the lean.
static func _wheel(p: AlpinePanel,u: float,c: Vector2) -> void:
	var R:=46*u
	p.zones["left"]=Rect2(c.x-R-8*u,c.y-R-8*u,R+8*u,2*R+16*u)
	p.zones["right"]=Rect2(c.x,c.y-R-8*u,R+8*u,2*R+16*u)
	var l: bool="left" in p.touches.values()
	var rgt: bool="right" in p.touches.values()
	var turn:=(float(rgt)-float(l))*.45+_lean*.25
	var on:=l or rgt
	var a:=1. if on else .78
	p.draw_circle(c+Vector2(0,4*u),R,Color(P.INK,.5*a))
	p.draw_circle(c,R,Color(P.PAPER,.55*a))
	p.draw_arc(c,R-6*u,0.,TAU,48,Color(P.INK,a),10*u,true)
	p.draw_arc(c,R-6*u,0.,TAU,48,Color(P.PAPER2,a*.6),3*u,true)
	for ang in [PI*.5,PI*1.17,PI*1.83]:
		var d:=Vector2.from_angle(ang+turn)
		p.draw_line(c+d*9*u,c+d*(R-10*u),Color(P.INK,a),6*u)
	p.draw_circle(c,11*u,Color(P.INK,a))
	p.draw_circle(c,5*u,Color(P.RUST,a))


## Pedals (touch): wide brake + tall gas, ribbed rubber in a metal frame; gas fills rust on lean.
static func _pedals2(p: AlpinePanel,u: float,base: float,now: float) -> void:
	var gr:=Rect2(p.size.x-18*u-70*u,base-112*u,70*u,112*u)
	var br:=Rect2(gr.position.x-12*u-92*u,base-70*u,92*u,70*u)
	var fill:=clampf((absf(_lean)-.3)/.5,0.,1.)
	for k in 2:
		var id:String=["brake","gas"][k]
		var r0:Rect2=[br,gr][k]
		p.zones[id]=r0
		var down: bool=id in p.touches.values()
		var rr:=r0
		if down: rr.position.y+=4*u
		var a:=1. if down else .8
		var sb:=StyleBoxFlat.new()
		sb.bg_color=Color(P.INK,.82*a)
		sb.set_corner_radius_all(int(12*u))
		sb.border_color=Color(P.PAPER2,a)
		sb.set_border_width_all(maxi(1,int(3*u)))
		sb.shadow_color=Color(P.INK,.6)
		sb.shadow_offset=Vector2(0,0. if down else 5*u)
		p.draw_style_box(sb,rr)
		if k==1 and fill>0.:
			var pulse:=.85+.15*sin(now*12.) if _lean_alarm else 1.
			var fr:=Rect2(rr.position.x+4*u,rr.end.y-4*u-(rr.size.y-8*u)*fill,rr.size.x-8*u,(rr.size.y-8*u)*fill)
			p.draw_rect(fr,Color(P.RUST,.9*pulse))
		var ribs:=5 if k==1 else 4
		for n in ribs:
			if k==1:
				var x:=rr.position.x+14*u+n*(rr.size.x-28*u)/(ribs-1)
				p.draw_line(Vector2(x,rr.position.y+14*u),Vector2(x,rr.end.y-14*u),Color(P.PAPER2,.55*a),4*u)
			else:
				var yy:=rr.position.y+14*u+n*(rr.size.y-28*u)/(ribs-1)
				p.draw_line(Vector2(rr.position.x+14*u,yy),Vector2(rr.end.x-14*u,yy),Color(P.PAPER2,.55*a),4*u)


static func _arrow(p: CanvasItem,c: Vector2,s: float,col: Color) -> void:
	p.draw_line(c-Vector2(s,0),c+Vector2(s*.6,0),col,s*.45)
	p.draw_colored_polygon(PackedVector2Array([c+Vector2(s,0),c+Vector2(s*.2,-s*.7),c+Vector2(s*.2,s*.7)]),col)


static func _result(p: AlpinePanel,r: MoveRun,u: float,portrait: bool) -> void:
	var o:=r.outcome
	if o.is_empty(): return
	p.draw_rect(Rect2(Vector2.ZERO,p.size),Color(P.TEAL,.88))
	# Halftone over the scrim.
	var step:=7*u
	var yy:=0.
	while yy<p.size.y:
		var xx:=fmod(yy/step,2.)*step*.5
		while xx<p.size.x:
			p.draw_circle(Vector2(xx,yy),1.*u,Color(P.INK,.18))
			xx+=step
		yy+=step
	var t:=r.phase_time
	var pad:=18*u
	var w:=minf(p.size.x-2*pad,420*u)
	var x:=p.size.x*.5-w*.5
	# Landscape: title + photo on the left, waybill + cash + buttons on the right.
	var tx:=x
	var tw:=w
	if not portrait:
		tw=minf(p.size.x*.42,520*u)
		tx=p.size.x*.27-tw*.5
		w=minf(p.size.x*.40,440*u)
		x=p.size.x*.74-w*.5
	var cr:=P.coins(p,Vector2(p.size.x-14*u,16*u),u,r.money)
	var y:=cr.end.y+44*u
	var title:="ДОВЕЗЛИ!" if o.main_ok else "НЕ ДОВЕЗЛИ"
	for k in [[Vector2(6,6),P.TEAL_L],[Vector2(3,3),P.RUST],[Vector2.ZERO,P.PAPER]]:
		P.text(p,"disp",Vector2(tx,y)+(k[0] as Vector2)*u,title,44*u,k[1])
	var rows:=r.stack.bodies.size()
	for i in 3:
		var lit:=i<int(o.stars) and t>.5+rows*.14+.3*i
		var c:=Vector2(tx+tw-18*u-(2-i)*36*u,y-14*u)
		var sz:=34*u*(1.+(maxf(0.,.4-(t-(.5+rows*.14+.3*i)))*1.5 if lit else 0.))
		P.draw_icon(p,"star",c+Vector2(2,2)*u,sz,P.INK if lit else Color(0,0,0,0))
		P.draw_icon(p,"star",c,sz,P.MUST if lit else Color(P.PAPER,.25))
	y+=14*u
	# Photo, slightly turned.
	var ph:=Vector2(tw-60*u,(tw-60*u)*.5) if portrait else Vector2(tw-24*u,(tw-24*u)*.56)
	var pc:=Vector2(tx+tw*.5,y+ph.y*.5+12*u)
	p.draw_set_transform(pc,deg_to_rad(-2.4),Vector2.ONE)
	var frame:=Rect2(-ph*.5-Vector2(8,8)*u,ph+Vector2(16,40)*u)
	P.plate(p,frame,u,P.PAPER,0.)
	var img:=Rect2(-ph*.5,ph)
	if r.photo!=null: P.draw_image(p,r.photo,img,true)
	else: p.draw_rect(img,P.SKY)
	p.draw_rect(img,P.INK,false,2*u)
	P.label(p,Vector2(img.position.x+2*u,img.end.y+24*u),"%s · %.0f с" % [MoveRun.ORDERS[r.order].client,float(o.seconds)],11*u)
	p.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	y=pc.y+ph.y*.5+44*u if portrait else cr.end.y+24*u
	# Bottom block first, so the waybill rows shrink instead of running under it.
	var b:=p.size.y-24*u
	var btn:=Rect2(x,b-64*u,w,64*u)
	var sum:=Rect2(x,btn.position.y-16*u-58*u,w,58*u)
	var rh:=clampf((sum.position.y-14*u-y-56*u)/maxf(1.,rows),20*u,30*u)
	# Waybill rows.
	var bill:=Rect2(x,y,w,rows*rh+56*u)
	P.plate(p,bill,u,P.PAPER,0.)
	var ly:=bill.position.y+10*u
	for i in rows:
		if t<.5+i*.14: break
		var key:String=r.stack.keys[i]
		var ok: bool=i in o.delivered
		var row:=Rect2(bill.position.x+12*u,ly,bill.size.x-24*u,rh)
		P.draw_image(p,P.item_icon(key),Rect2(row.position+Vector2(0,2*u),Vector2(34*u,26*u)*rh/(30*u)))
		var name:=("★ " if r.is_special(key) else "")+String(RoofStack.CATALOG[key].label)+("" if ok else " · упал")
		P.text(p,"head",row.position+Vector2(42*u,20*u),name,15*u,P.INK if ok else Color(P.INK,.45))
		P.text(p,"num",row.position+Vector2(0,22*u),("+%d" % r.stack.prices[i]) if ok else "0",21*u,P.INK if ok else P.BRAKE,HORIZONTAL_ALIGNMENT_RIGHT,row.size.x)
		var dy:=row.end.y-1*u
		var dx:=row.position.x
		while dx<row.end.x:
			p.draw_rect(Rect2(dx,dy,2*u,2*u),Color(P.INK,.3))
			dx+=6*u
		ly+=rh
	# Star conditions.
	var cy:=bill.end.y-40*u
	var cw:=(bill.size.x-24*u-12*u)/3.
	var conds:=[["star","Главная цела",bool(o.main_ok)],["star","Всё цело",int(o.stars)>=2],["khach","Горячий",bool(o.hot) and int(o.stars)>=3]]
	for i in 3:
		var cr2:=Rect2(bill.position.x+12*u+i*(cw+6*u),cy,cw,30*u)
		var on: bool=conds[i][2]
		p.draw_rect(cr2,Color(P.INK,1. if on else .3),false,2*u)
		P.draw_icon(p,conds[i][0],cr2.position+Vector2(14*u,15*u),16*u,(P.MUST if on else Color(P.INK,.3)) if conds[i][0]=="star" else (Color.WHITE if on else Color(1,1,1,.35)))
		var cpx:=minf(11*u,11*u*(cw-32*u)/maxf(1.,P.width_of("head",conds[i][1],11*u)))
		P.text(p,"head",cr2.position+Vector2(26*u,15*u+cpx*.4),conds[i][1],cpx,Color(P.INK,1. if on else .45))
	# Cash bar above the buttons.
	p.draw_rect(sum,P.INK)
	P.label(p,sum.position+Vector2(14*u,35*u),"в кассу",11*u,P.PAPER)
	var total:=int(float(o.fee)*clampf((t-.5-rows*.14)/.6,0.,1.))
	P.text(p,"num",Vector2(sum.position.x,sum.position.y+46*u),"+%d" % total,44*u,P.MUST,HORIZONTAL_ALIGNMENT_RIGHT,sum.size.x-16*u)
	if int(o.tip)>0: P.text(p,"head",sum.position+Vector2(14*u,50*u),"чаевые +%d" % int(o.tip),11*u,P.PAPER)
	var lw:=w*.38
	button(p,"ride",Rect2(btn.position,Vector2(lw,btn.size.y)),u,"Покатушки","sec",13.)
	button(p,"next",Rect2(btn.position.x+lw+12*u,btn.position.y,w-lw-12*u,btn.size.y),u,"Ещё рейс","pri",18.,"go")


## Pause «Перекур».
static func menu(p: AlpinePanel,r: MoveRun) -> void:
	# The card is 440u tall: shrink it to fit short browser windows.
	var u:=minf(unit(p),(p.size.y-40.)/440.)
	p.draw_rect(Rect2(Vector2.ZERO,p.size),Color(P.TEAL,.86))
	var w:=minf(p.size.x-48*u,380*u)
	var x:=p.size.x*.5-w*.5
	var h:=440*u
	var y:=p.size.y*.5-h*.5
	P.hero(p,Rect2(x,y,w,h),u)
	P.text(p,"disp",Vector2(x,y+56*u),"ПЕРЕКУР",40*u,P.INK,HORIZONTAL_ALIGNMENT_CENTER,w)
	var ix:=x+18*u
	var iw:=w-36*u
	button(p,"resume",Rect2(ix,y+80*u,iw,64*u),u,"Продолжить","pri",19.,"go")
	var half:=(iw-10*u)*.5
	button(p,"retry",Rect2(ix,y+160*u,half,56*u),u,"Заново","sec",14.)
	button(p,"order" if r.free_ride else "ride",Rect2(ix+half+10*u,y+160*u,half,56*u),u,"К заказу" if r.free_ride else "Покатушки","sec",14.)
	button(p,"camera",Rect2(ix,y+232*u,iw,50*u),u,"Камера · "+String(RallyDriveCamera.VIEWS[r.camera_view].name),"sec",13.,"photo")
	# Fine-tuning (lab/admin): in a browser F1 and ` can be taken by the page, K always works.
	button(p,"lab",Rect2(ix,y+292*u,iw,50*u),u,"Тонкие настройки"+("" if p.touch else " · K"),"sec",13.)
	var help:="Q Пиппо · C камера · R на дорогу · K настройки · Esc" if not p.touch else "Тап по плашке Пиппо — в салон и обратно"
	P.text(p,"body",Vector2(ix,y+h-56*u),help,12.5*u,P.INK2,HORIZONTAL_ALIGNMENT_CENTER,iw)
	P.label(p,Vector2(ix,y+h-26*u),"бруно и пиппо · доставка",10*u,P.RUST,HORIZONTAL_ALIGNMENT_CENTER,iw)
