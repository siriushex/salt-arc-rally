class_name PosterUi
extends RefCounted
## «Плакат Местии» UI tokens and drawing primitives (docs/ui_v1/UI_SPEC.md).
## Flat paper plates with a 2 dp ink keyline and a hard offset shadow, no blur.

const PAPER := Color("#EDE1C8")
const PAPER2 := Color("#E2D3B4")
const INK := Color("#26201B")
const INK2 := Color("#4A4036")
const RUST := Color("#C4552B")
const TEAL := Color("#1E4B49")
const TEAL_L := Color("#2F6B67")
const MUST := Color("#E0A93B")
const SKY := Color("#A9BDB7")
const OK := Color("#5E7F45")
const BRAKE := Color("#A43620")
const GAS := Color("#2F5B43")
const CREAM := Color("#FFF1D6")
const PIPPO := Color("#C96A36")

static var _icons := {}
static var _images := {}
static var _fonts := {}


## Fonts by role. System fonts in the prototype; licensed files replace them later.
static func font(kind: String) -> Font:
	if kind in _fonts: return _fonts[kind]
	var f:=SystemFont.new()
	match kind:
		"disp": f.font_names=PackedStringArray(["Phosphate","Futura","Avenir Next Condensed","Arial Black"])
		"num": f.font_names=PackedStringArray(["DIN Condensed","Avenir Next Condensed","Arial Narrow","Roboto Condensed"])
		"body": f.font_names=PackedStringArray(["Gill Sans","Avenir Next","Noto Sans"])
		_: f.font_names=PackedStringArray(["Futura","Avenir Next","Noto Sans"])
	f.font_weight=400 if kind=="disp" else (600 if kind=="body" else 700)
	_fonts[kind]=f
	return f


static func icon(name: String) -> Texture2D:
	if not name in _icons:
		var p:="res://assets/ui/icons/%s.svg" % name
		_icons[name]=load(p) if ResourceLoader.exists(p) else null
	return _icons[name]


static func image(path: String) -> Texture2D:
	if not path in _images: _images[path]=load(path) if ResourceLoader.exists(path) else null
	return _images[path]


static func item_icon(key: String) -> Texture2D:
	return image("res://assets/ui/items/%s.png" % key)


## Paper plate: shadow offset (ink), fill, 2 dp keyline. shade=0 — flat.
static func plate(ci: CanvasItem,r: Rect2,u: float,fill:=PAPER,shade:=4.,shadow:=INK) -> void:
	if shade>0.: ci.draw_rect(Rect2(r.position+Vector2(0,shade*u),r.size),shadow)
	ci.draw_rect(r,fill)
	ci.draw_rect(r,INK,false,2.*u)


## Hero plate: print offset to the lower right in teal (titles, the main button).
static func hero(ci: CanvasItem,r: Rect2,u: float,fill:=PAPER,offset:=TEAL) -> void:
	ci.draw_rect(Rect2(r.position+Vector2(5,5)*u,r.size),offset)
	ci.draw_rect(r,fill)
	ci.draw_rect(r,INK,false,2.*u)


static func pill(ci: CanvasItem,r: Rect2,u: float,fill:=PAPER,shade:=4.) -> void:
	var rad:=r.size.y*.5
	var sb:=StyleBoxFlat.new()
	sb.bg_color=fill
	sb.set_corner_radius_all(int(rad))
	sb.border_color=INK
	sb.set_border_width_all(maxi(1,int(2.*u)))
	sb.shadow_color=INK
	sb.shadow_offset=Vector2(0,shade*u)
	sb.shadow_size=0
	ci.draw_style_box(sb,r)


static func disc(ci: CanvasItem,c: Vector2,rad: float,u: float,fill: Color,shade:=4.) -> void:
	if shade>0.: ci.draw_circle(c+Vector2(0,shade*u),rad,INK)
	ci.draw_circle(c,rad,fill)
	ci.draw_arc(c,rad-u,0.,TAU,48,INK,2.*u,true)


static func draw_icon(ci: CanvasItem,name: String,c: Vector2,side: float,col:=INK) -> void:
	var t:=icon(name)
	if t==null: return
	ci.draw_texture_rect(t,Rect2(c-Vector2(side,side)*.5,Vector2(side,side)),false,col)


static func draw_image(ci: CanvasItem,t: Texture2D,r: Rect2,cover:=false) -> void:
	if t==null: return
	var ts:=t.get_size()
	if cover:
		var aim:=r.size.x/r.size.y
		var crop:=Rect2(Vector2.ZERO,ts)
		if ts.x/ts.y>aim: crop=Rect2((ts.x-ts.y*aim)*.5,0,ts.y*aim,ts.y)
		else: crop=Rect2(0,0,ts.x,ts.x/aim)
		ci.draw_texture_rect_region(t,r,crop)
		return
	var k:=minf(r.size.x/ts.x,r.size.y/ts.y)
	var s:=ts*k
	ci.draw_texture_rect(t,Rect2(r.position+(r.size-s)*.5,s),false)


## Text helpers. y is the baseline.
static func text(ci: CanvasItem,kind: String,pos: Vector2,s: String,px: float,col:=INK,align:=HORIZONTAL_ALIGNMENT_LEFT,width:=-1.) -> void:
	ci.draw_string(font(kind),pos,s,align,width,maxi(6,int(px)),col)


static func label(ci: CanvasItem,pos: Vector2,s: String,px: float,col:=INK,align:=HORIZONTAL_ALIGNMENT_LEFT,width:=-1.) -> void:
	# Caps label with tracking.
	var up:=s.to_upper()
	var f:=font("head")
	var sp:=px*.16
	var w:=0.
	for ch in up: w+=f.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px)).x+sp
	w-=sp
	var x:=pos.x
	if align==HORIZONTAL_ALIGNMENT_CENTER and width>0.: x+=(width-w)*.5
	elif align==HORIZONTAL_ALIGNMENT_RIGHT and width>0.: x+=width-w
	for ch in up:
		ci.draw_string(f,Vector2(x,pos.y),ch,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px),col)
		x+=f.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px)).x+sp


static func width_of(kind: String,s: String,px: float) -> float:
	return font(kind).get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px)).x


## Coin counter plate. Returns its rect.
static func coins(ci: CanvasItem,right_top: Vector2,u: float,value: int,h:=48.) -> Rect2:
	var s:=str(value)
	var w:=width_of("num",s,28*u)+52*u
	var r:=Rect2(right_top-Vector2(w,0),Vector2(w,h*u))
	plate(ci,r,u)
	disc(ci,r.position+Vector2(22*u,r.size.y*.5),11*u,u,MUST,0.)
	ci.draw_arc(r.position+Vector2(22*u,r.size.y*.5),7*u,0.,TAU,24,Color(INK,.35),1.4*u)
	text(ci,"num",r.position+Vector2(38*u,r.size.y*.5+10*u),s,28*u)
	return r
