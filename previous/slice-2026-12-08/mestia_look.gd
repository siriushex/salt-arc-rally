class_name MestiaLook
extends Node3D
## «Длинные тени Местии» (docs/concept_v3/ART_DIRECTION.md, раздел ★).
## Low-poly world of large matte facets in one or two tones per surface, a low
## side sun with long crisp shadows and haze only in the far valley.
## Enabled by `--look=mestia`; the default look and all checks stay unchanged.
## Everything static is merged into a few vertex-coloured meshes.

const SKY := "#dcc9ab"
const SKY_TOP := "#b9c2bd"
const MEADOW := "#9c9c6c"
const ROAD := "#857460"
const STONE := "#a49a86"
const STONE_DARK := "#8c8270"
const ARCH_STONE := "#7d7361"
const SHADOW := "#514c44"
const WATER := "#537e79"
const WOOD := "#6b5440"
const WOOD_DARK := "#4f3e30"
const SLATE := "#6f6a63"
const SNOW := "#efe9df"
const COW := "#6e4a35"
const COW_PALE := "#e8e0d0"
const CARPET := "#7a1f35"
const BLADE := "#7c8150"
const BLADE_DRY := "#b3a77a"

var c: AlpineCourse
var rng := RandomNumberGenerator.new()
## One SurfaceTool per layer so shadow casting can differ: world, grass, far.
var _world := SurfaceTool.new()
var _grass := SurfaceTool.new()
var _far := SurfaceTool.new()


static func on() -> bool:
	return "--look=mestia" in OS.get_cmdline_user_args() or \
		str(ProjectSettings.get_setting("application/config/look","")) == "mestia"


static func paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=1.
	m.metallic_specular=.2
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m


## Light, sky and haze. Called after AlpineLand has set its own values.
static func light(world: RallyWorld) -> void:
	var env := world.environment
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color=Color(SKY_TOP)
	sky.sky_horizon_color=Color(SKY)
	sky.sky_curve=.18
	sky.ground_horizon_color=Color(SKY)
	sky.ground_bottom_color=Color("#b4a58b")
	sky.sun_angle_max=6.
	env.sky.sky_material=sky
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.86
	env.adjustment_enabled=true
	env.adjustment_contrast=1.06
	env.adjustment_saturation=1.08
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#a9b6c0")
	env.ambient_light_energy=.42
	env.glow_enabled=false
	env.ssao_enabled=false
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_light_color=Color(SKY)
	env.fog_light_energy=1.
	env.fog_density=.62
	env.fog_depth_begin=55.
	env.fog_depth_end=900.
	env.fog_depth_curve=1.15
	env.fog_sky_affect=0.
	var sun := world.sun
	# Low sun from the left and slightly ahead: shadows run across the road
	# towards the camera, four times longer than the objects are tall.
	sun.rotation_degrees=Vector3(-14.,-100.,0.)
	sun.light_color=Color("#ffe4bd")
	sun.light_energy=1.45
	sun.shadow_enabled=true
	sun.shadow_blur=.35
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance=95.
	sun.directional_shadow_split_1=.22


static func ground(mat: ShaderMaterial) -> void:
	mat.shader=preload("res://shaders/mestia.gdshader")


static func water(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("shallow",Color("#6f978d"))
	mat.set_shader_parameter("deep",Color("#3f6763"))


func build(track: AlpineCourse) -> void:
	c=track
	rng.seed=20261208
	for st in [_world,_grass,_far]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mountains()
	_yard()
	_towers()
	_fence_and_poles()
	_walls()
	_rocks()
	_cows()
	_tufts()
	_client(240.)
	_commit(_world,true)
	_commit(_grass,false)
	_commit(_far,false)


func _commit(st: SurfaceTool,shadows: bool) -> void:
	var node := MeshInstance3D.new()
	node.mesh=st.commit()
	node.material_override=paint()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _at(s: float,x: float) -> Vector3:
	var p := c.road(s,x)
	return Vector3(p.x,c.height_at(p.x,p.y),p.y)


func _yaw(s: float) -> Basis:
	var d := c.direction(s)
	return Basis(Vector3.UP,atan2(-d.x,-d.y))


## ---- Faceted primitives -------------------------------------------------

func _tri(st: SurfaceTool,a: Vector3,b: Vector3,d: Vector3,col: Color,inside := Vector3.INF) -> void:
	var n := (b-a).cross(d-a)
	if n.length_squared()<1e-10: return
	n=n.normalized()
	if inside!=Vector3.INF and n.dot((a+b+d)/3.-inside)<0.: n=-n
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(d)


func _quad(st: SurfaceTool,a: Vector3,b: Vector3,d: Vector3,e: Vector3,col: Color,inside: Vector3) -> void:
	_tri(st,a,b,d,col,inside)
	_tri(st,a,d,e,col,inside)


## Box with a slight random tint so hand-laid stones read as separate pieces.
func _box(st: SurfaceTool,centre: Vector3,size: Vector3,basis: Basis,col: Color,
		under := Color(0,0,0,0)) -> void:
	var h := size*.5
	var v: Array[Vector3]=[]
	for k in 8:
		v.append(centre+basis*Vector3(h.x*(1 if k&1 else -1),h.y*(1 if k&2 else -1),h.z*(1 if k&4 else -1)))
	var faces := [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]
	for i in faces.size():
		var f: Array=faces[i]
		var tint := col
		if i==2 and under.a>0.: tint=under
		_quad(st,v[f[0]],v[f[1]],v[f[2]],v[f[3]],tint,centre)


## Tapered n-gon prism: stone shafts, roofs, posts, cow legs.
func _prism(st: SurfaceTool,base: Vector3,r0: float,r1: float,height: float,sides: int,
		col: Color,top_col: Color,turn := 0.,lean := Vector3.ZERO) -> void:
	var lo: Array[Vector3]=[]
	var hi: Array[Vector3]=[]
	for k in sides:
		var a := turn+TAU*k/sides
		var d := Vector3(cos(a),0,sin(a))
		lo.append(base+d*r0)
		hi.append(base+d*r1+Vector3.UP*height+lean)
	var mid := base+Vector3.UP*height*.5+lean*.5
	for k in sides:
		var u := (k+1)%sides
		_quad(st,lo[k],lo[u],hi[u],hi[k],col.lightened(.04*sin(k*1.7)),mid)
	var cap := base+Vector3.UP*height+lean
	for k in sides:
		if r1>.001: _tri(st,hi[k],hi[(k+1)%sides],cap,top_col,mid)


## Lumpy boulder: a jittered low sphere, every face flat.
func _boulder(st: SurfaceTool,centre: Vector3,radius: float,col: Color) -> void:
	var rings := 3
	var seg := 6
	var pts := []
	var squash := rng.randf_range(.55,.8)
	for i in rings+1:
		var row: Array[Vector3]=[]
		var lat := PI*(float(i)/rings-.5)
		for j in seg:
			var lon := TAU*j/seg+i*.4
			var r := radius*rng.randf_range(.78,1.12)
			row.append(centre+Vector3(cos(lat)*cos(lon)*r,(sin(lat)*.5+.35)*r*squash*2.,cos(lat)*sin(lon)*r))
		pts.append(row)
	for i in rings:
		for j in seg:
			var u := (j+1)%seg
			var tint := col.lightened(rng.randf_range(-.05,.06))
			_quad(st,pts[i][j],pts[i][u],pts[i+1][u],pts[i+1][j],tint,centre+Vector3.UP*radius*.3)


## ---- Scenery ------------------------------------------------------------

## Three ridges of faceted peaks, paler with distance; fog adds the rest.
func _mountains() -> void:
	# [radius, min peak, max peak, rock, snowline, count]: low near hills,
	# then snowy ridges; every ridge is a row of uneven, leaning peaks.
	var layers := [[330.,30.,62.,"#8a8a6c",999.,58],[450.,105.,165.,"#857f70",122.,46],[600.,175.,255.,"#9a917f",168.,40]]
	var centre := Vector3(0,-30,-120)
	for L in layers:
		var count: int=L[5]
		var foot: Array[Vector3]=[]
		var peak: Array[Vector3]=[]
		var knee: Array[Vector3]=[]
		var back: Array[Vector3]=[]
		for k in count:
			var a := TAU*(k+rng.randf_range(-.35,.35))/count
			var d := Vector3(cos(a),0,sin(a)*1.25)
			var side := Vector3(-d.z,0,d.x)
			var r: float=L[0]*rng.randf_range(.94,1.06)
			var h: float=rng.randf_range(L[1],L[2]) if k%3!=1 else rng.randf_range(L[1]*.4,L[1]*.7)
			foot.append(centre+d*(r-90.))
			peak.append(centre+d*r+Vector3.UP*h+side*rng.randf_range(-14.,14.))
			knee.append(centre+d*(r-45.)+Vector3.UP*h*rng.randf_range(.35,.6)+side*rng.randf_range(-20.,20.))
			back.append(centre+d*(r+100.))
		var rock := Color(L[3])
		for k in count:
			var u := (k+1)%count
			for t in [[foot[k],foot[u],knee[u]],[foot[k],knee[u],knee[k]],[knee[k],knee[u],peak[u]],[knee[k],peak[u],peak[k]],[peak[k],peak[u],back[u]],[peak[k],back[u],back[k]]]:
				var avg: float=(t[0].y+t[1].y+t[2].y)/3.
				var tint := Color(SNOW) if avg>L[4]+centre.y else rock.lightened(rng.randf_range(-.04,.05))
				_tri(_far,t[0],t[1],t[2],tint,centre)


## Stone houses with a heavy stone floor and a light wooden balcony.
func _house(p: Vector3,turn: float,w: float,d: float,client := false) -> void:
	var ax := Basis(Vector3.UP,turn)
	var h := 4.6
	var stone := Color(STONE).lightened(rng.randf_range(-.04,.04))
	_box(_world,p+Vector3.UP*(h*.5-.4),Vector3(w,h+.8,d),ax,stone)
	RallyArt.solid_box(self,p+Vector3.UP*(h*.5),Vector3(w,h,d)).basis=ax
	# Wooden upper floor, set back, with a gallery on the road side.
	_box(_world,p+ax*Vector3(0,h+1.25,-.3),Vector3(w*.94,2.5,d*.86),ax,Color(WOOD))
	_box(_world,p+ax*Vector3(0,h+.12,d*.5+.55),Vector3(w*.96,.18,1.2),ax,Color(WOOD_DARK))
	for i in int(w/1.2)+1:
		_box(_world,p+ax*Vector3(-w*.46+i*w*.92/int(w/1.2),h+.7,d*.5+1.1),Vector3(.12,1.,.12),ax,Color(WOOD_DARK))
	_box(_world,p+ax*Vector3(0,h+1.2,d*.5+1.1),Vector3(w*.95,.12,.14),ax,Color(WOOD_DARK))
	if client:
		_box(_world,p+ax*Vector3(0,h+.55,d*.5+1.17),Vector3(w*.5,1.25,.05),ax,Color(CARPET))
	# Low slate roof, gable along the long side.
	var top := h+2.5
	for side in [-1,1]:
		var tilt := ax*Basis(Vector3.RIGHT,side*.36)
		_box(_world,p+ax*Vector3(0,top+.62,side*d*.26),Vector3(w*1.06,.22,d*.6),tilt,Color(SLATE))
	# Dark window slits, few and deliberate.
	for side in [-1,1]:
		_box(_world,p+ax*Vector3(side*w*.27,2.4,d*.5+.02),Vector3(.5,.9,.06),ax,Color(SHADOW))


## Svan tower: tapering stone shaft, a slightly wider fighting gallery and a
## low pyramid roof of slate. Each one leans a little — built by hand.
func _tower(p: Vector3,h: float) -> void:
	var lean := Vector3(rng.randf_range(-.25,.25),0,rng.randf_range(-.25,.25))
	var turn := rng.randf_range(0.,PI*.5)
	var w := rng.randf_range(2.1,2.5)
	var stone := Color(STONE).lightened(rng.randf_range(-.05,.05))
	_prism(_world,p+Vector3.DOWN,w*1.42,w*1.18,h+1.,4,stone,stone,turn+PI*.25,lean)
	var top := p+Vector3.UP*h+lean
	_prism(_world,top,w*1.3,w*1.36,1.7,4,stone.lightened(.04),stone,turn+PI*.25)
	_prism(_world,top+Vector3.UP*1.7,w*1.55,0.,1.5,4,Color(SLATE),Color(SLATE),turn+PI*.25)
	RallyArt.solid_box(self,p+Vector3.UP*h*.5,Vector3(w*1.9,h,w*1.9))
	# Two window slits under the gallery, facing the road.
	var ax := Basis(Vector3.UP,-turn)
	for y in [h-2.5,h*.55]:
		for f in 2:
			var face := ax*Basis(Vector3.UP,f*PI*.5)
			_box(_world,p+lean*(y/h)+Vector3.UP*y+face*Vector3(0,0,w*1.2*(1.-.1*y/h)+.05),Vector3(.22,.75,.08),face,Color(SHADOW))


func _towers() -> void:
	# Groups with long empty stretches between them.
	for g in [[24.,-22.,3],[118.,30.,2],[205.,-26.,4],[-30.,26.,2],[262.,18.,1]]:
		for k in g[2]:
			var p := _at(g[0]+k*rng.randf_range(5.,9.),g[1]+k*rng.randf_range(-4.,6.)*signf(g[1]))
			_tower(p,rng.randf_range(15.,21.))


func _yard() -> void:
	for h in [[-46.,-13.,8.5,6.],[-36.,14.,9.,6.5],[-22.,-15.,7.5,6.],[-12.,15.5,8.,6.],[10.,-14.,7.,5.5]]:
		var p := _at(h[0],h[1])
		var yaw := _yaw(h[0]).get_euler().y+(PI*.5 if h[1]<0. else -PI*.5)
		_house(p,yaw,h[2],h[3])


func _client(s: float) -> void:
	var p := _at(s,-11.)
	_house(p,_yaw(s).get_euler().y+PI*.5,9.,6.5,true)


## Wooden fence on the sunny side and a line of poles with a sagging wire:
## both throw long shadows across the road, like the reference video.
func _fence_and_poles() -> void:
	var s := 20.
	while s<88.:
		var p := _at(s,-6.6)
		_prism(_world,p,.09,.08,1.3,5,Color(WOOD),Color(WOOD))
		var q := _at(s+2.4,-6.6)
		for y in [.55,1.05]:
			_stick(p+Vector3.UP*y,q+Vector3.UP*y,.07,Color(WOOD_DARK))
		s+=2.4
	var last := Vector3.INF
	s=-8.
	while s<236.:
		var p := _at(s,-9.2)
		_prism(_world,p,.15,.12,7.2,6,Color(WOOD_DARK),Color(WOOD_DARK),0.,Vector3(rng.randf_range(-.15,.15),0,0))
		_box(_world,p+Vector3.UP*6.7,Vector3(1.3,.12,.12),_yaw(s),Color(WOOD_DARK))
		var top := p+Vector3.UP*6.75
		if last!=Vector3.INF:
			for k in 6:
				var a := last.lerp(top,k/6.)-Vector3.UP*.5*sin(PI*k/6.)
				var b := last.lerp(top,(k+1)/6.)-Vector3.UP*.5*sin(PI*(k+1)/6.)
				_stick(a,b,.035,Color("#3a332c"))
		last=top
		s+=29.


func _stick(a: Vector3,b: Vector3,width: float,col: Color) -> void:
	var line := b-a
	var up := Vector3.UP if absf(line.normalized().y)<.98 else Vector3.FORWARD
	_box(_world,(a+b)*.5,Vector3(width,width,line.length()),Basis.looking_at(line,up),col)


## Dry stone walls along fields: hand-laid blocks of slightly different tone.
func _walls() -> void:
	for run in [[100.,158.,7.4],[182.,214.,7.6],[-2.,14.,-6.8]]:
		var s: float=run[0]
		while s<run[1]:
			var p := _at(s,run[2])
			var yaw := _yaw(s)
			for row in 2:
				var len := rng.randf_range(.55,.9)
				_box(_world,p+Vector3.UP*(.22+row*.4)+yaw*Vector3(0,0,row*.25),Vector3(.55,.42,len),yaw*Basis(Vector3.UP,rng.randf_range(-.08,.08)),
					Color(STONE).lightened(rng.randf_range(-.08,.05)))
			s+=rng.randf_range(.6,.85)


func _rocks() -> void:
	for i in 26:
		var s := rng.randf_range(-20.,250.)
		var side := rng.randf_range(10.,38.)*(1. if rng.randf()<.62 else -1.)
		var q := c.locate(Vector2(_at(s,side).x,_at(s,side).z))
		if c.bank(q)<4.: continue
		for k in rng.randi_range(1,4):
			var p := _at(s+rng.randf_range(-2.5,2.5),side+rng.randf_range(-2.5,2.5))
			_boulder(_world,p+Vector3.DOWN*.15,rng.randf_range(.45,1.9)/(k+1)*2.,Color(STONE_DARK))


## Cows are blocky, broad and calm; the road is theirs.
func _cow(p: Vector3,turn: float) -> void:
	var ax := Basis(Vector3.UP,turn)
	var body := Color(COW).lightened(rng.randf_range(-.05,.08))
	_box(_world,p+ax*Vector3(0,1.12,0),Vector3(.95,.82,1.9),ax,body)
	_box(_world,p+ax*Vector3(0,1.18,.35),Vector3(.97,.6,.55),ax,Color(COW_PALE))
	_box(_world,p+ax*Vector3(0,1.32,1.18),Vector3(.5,.5,.62),ax*Basis(Vector3.RIGHT,.45),body)
	_box(_world,p+ax*Vector3(0,1.08,1.42),Vector3(.42,.3,.2),ax*Basis(Vector3.RIGHT,.45),Color(COW_PALE))
	for side in [-1,1]:
		_box(_world,p+ax*Vector3(side*.3,1.62,1.1),Vector3(.32,.07,.07),ax*Basis(Vector3.FORWARD,side*-.5),Color(COW_PALE))
		for z in [-.7,.7]:
			_box(_world,p+ax*Vector3(side*.3,.36,z),Vector3(.16,.72,.16),ax,body.darkened(.15))
	_box(_world,p+ax*Vector3(0,.95,-1.0),Vector3(.06,.7,.06),ax*Basis(Vector3.RIGHT,.15),body.darkened(.2))


func _cows() -> void:
	_cow(_at(60.,8.8),.4)
	_cow(_at(66.,12.),-1.9)
	_cow(_at(171.,9.5),2.6)


## Tufts only along the road edges, in clusters with long bare stretches.
func _tufts() -> void:
	var s := -10.
	while s<238.:
		var side := -1. if rng.randf()<.5 else 1.
		var n := rng.randi_range(3,7)
		for k in n:
			var p := _at(s+rng.randf_range(-1.6,1.6),side*rng.randf_range(5.2,7.6))
			var col := Color(BLADE) if rng.randf()<.7 else Color(BLADE_DRY)
			for b in 5:
				var a := rng.randf_range(0.,TAU)
				var root := p+Vector3(cos(a),0,sin(a))*.07
				var h := rng.randf_range(.28,.55)
				var tip := root+Vector3(cos(a)*.16,h,sin(a)*.16)
				var w := Vector3(-sin(a),0,cos(a))*.05
				_tri(_grass,root-w,root+w,tip,col.lightened(rng.randf_range(-.04,.05)))
		s+=rng.randf_range(6.,16.)


## ---- Road pieces (MoveTrack) ---------------------------------------------

## Visual of the low arch: thick stone piers, a coursed stone lintel with a
## clean dark underside at `clearance`, slate cap. Collision stays in MoveTrack.
func arch(root: Node3D,clearance: float) -> void:
	rng.seed=921
	_world.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := 5.05
	var outer := 6.9
	var depth := 1.7
	var course := .78
	# Piers.
	for side in [-1,1]:
		var y := 0.
		var row := 0
		while y<clearance:
			var hgt := minf(course,clearance-y)
			var split := rng.randf_range(.35,.65)
			for k in 2:
				var x0 := inner if k==0 else lerpf(inner,outer,split)
				var x1 := lerpf(inner,outer,split) if k==0 else outer
				_box(_world,Vector3(side*(x0+x1)*.5,y+hgt*.5,rng.randf_range(-.05,.05)),Vector3(x1-x0,hgt,depth),Basis.IDENTITY,
					Color(ARCH_STONE).lightened(rng.randf_range(-.1,.08)))
			y+=hgt
			row+=1
	# Lintel: three courses of stones, the lowest has a dark underside.
	var top := clearance+1.75
	var y2 := clearance
	var level := 0
	while y2<top:
		var hgt := minf(.88,top-y2)
		var x := -outer
		while x<outer-.01:
			var wdt := minf(rng.randf_range(1.1,1.9),outer-x)
			var under := Color(SHADOW) if level==0 else Color(0,0,0,0)
			_box(_world,Vector3(x+wdt*.5,y2+hgt*.5,rng.randf_range(-.05,.05)),Vector3(wdt,hgt,depth+.06*level),Basis.IDENTITY,
				Color(ARCH_STONE).lightened(rng.randf_range(-.1,.08)),under)
			x+=wdt
		y2+=hgt
		level+=1
	# Haunches soften the inner corners (outside the car's path).
	for side in [-1,1]:
		_box(_world,Vector3(side*(inner-.25),clearance-.22,0),Vector3(.5,.44,depth),Basis.IDENTITY,Color(STONE_DARK),Color(SHADOW))
	_box(_world,Vector3(0,top+.12,0),Vector3(outer*2.+.5,.24,depth+.5),Basis.IDENTITY,Color(SLATE))
	var node := MeshInstance3D.new()
	node.mesh=_world.commit()
	node.material_override=paint()
	root.add_child(node)


## A log half-sunk across the road in place of the striped bump.
func bump(body: Node3D) -> void:
	_world.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := _world
	var sides := 7
	var lo: Array[Vector3]=[]
	var hi: Array[Vector3]=[]
	for k in sides:
		var a := TAU*k/sides
		var d := Vector3(0,cos(a),sin(a))*.2
		lo.append(Vector3(-4.5,0,0)+d)
		hi.append(Vector3(4.5,0,0)+d)
	for k in sides:
		var u := (k+1)%sides
		_quad(st,lo[k],lo[u],hi[u],hi[k],Color(WOOD).lightened(.05*sin(k*2.1)),Vector3.ZERO)
	for k in sides:
		_tri(st,lo[k],lo[(k+1)%sides],Vector3(-4.5,0,0),Color("#9c8063"),Vector3(0,0,0))
		_tri(st,hi[k],hi[(k+1)%sides],Vector3(4.5,0,0),Color("#9c8063"),Vector3(0,0,0))
	var node := MeshInstance3D.new()
	node.mesh=_world.commit()
	node.material_override=paint()
	body.add_child(node)
