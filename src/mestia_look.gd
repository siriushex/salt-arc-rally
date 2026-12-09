class_name MestiaLook
extends Node3D
## «Длинные тени Местии» (docs/concept_v3/ART_DIRECTION.md, раздел ★).
## Low-poly world of large matte facets in one or two tones per surface, a low
## side sun with long crisp shadows and haze only in the far valley.
## Enabled by `--look=mestia`; the default look and all checks stay unchanged.
## Everything static is merged into a few vertex-coloured meshes.

const SKY := "#f1dcc2"
const SKY_TOP := "#7fb0dc"
const HAZE := "#aebfd2"
const MEADOW := "#9c9c6c"
const ROAD := "#857460"
const STONE := "#b9b3a6"
const STONE_DARK := "#8e8c93"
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
const BLADE := "#7fae3a"
const BLADE_DRY := "#d3cf55"
const PINE := "#2f6a4c"
const PINE_DARK := "#1c4434"
const PINE_SUN := "#5b9550"
const BIRCH := "#e9e2d2"
const LEAF := "#86b442"
const STRAW := "#d4b46a"
const STRAW_DARK := "#b48f4c"
const REED := "#8f8a55"

var c: AlpineCourse
var rng := RandomNumberGenerator.new()
## Animals draw from their own stream so the rest of the world keeps its layout.
var _arng := RandomNumberGenerator.new()
## Mountains, the landmark peak and clouds (2026-12-09 pass) have their own stream too.
var _mrng := RandomNumberGenerator.new()
const HERD := preload("res://src/mestia_herd.gd")
var _herd: Node3D
## One SurfaceTool per layer so shadow casting can differ: world, grass, far.
var _world := SurfaceTool.new()
var _grass := SurfaceTool.new()
var _far := SurfaceTool.new()
## Foliage in 50 m grid chunks so culling and visibility range work
## (one merged mesh cost phones ~5 ms, 2026-12-09).
var _chunks := {}
const CHUNK := 50.


func _chunk(p: Vector3) -> SurfaceTool:
	var k := Vector2i(floori(p.x/CHUNK),floori(p.z/CHUNK))
	if not k in _chunks:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_chunks[k]=st
	return _chunks[k]


## The Move slice turns the look on by default; `--look=alpine` turns it off.
static var force := false


static func on() -> bool:
	if "--look=alpine" in OS.get_cmdline_user_args(): return false
	return force or "--look=mestia" in OS.get_cmdline_user_args() or \
		str(ProjectSettings.get_setting("application/config/look","")) == "mestia"


static func paint(ridge := 0.) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader=preload("res://shaders/painterly_world.gdshader")
	m.set_shader_parameter("ridge",ridge)
	m.set_shader_parameter("print_amt",0. if ridge>.5 else .9)
	m.set_shader_parameter("haze",Color(HAZE))
	return m


## Light, sky and haze. Called after AlpineLand has set its own values.
static var lit_world: RallyWorld


static func light(world: RallyWorld) -> void:
	lit_world=world
	var env := world.environment
	var sky := ProceduralSkyMaterial.new()
	# Cool zenith into a warm peach horizon (temperature contrast, ANALYSIS §1).
	sky.sky_top_color=Color(SKY_TOP)
	sky.sky_horizon_color=Color(SKY)
	sky.sky_curve=.22
	sky.ground_horizon_color=Color(SKY)
	sky.ground_bottom_color=Color("#a99c94")
	sky.sun_angle_max=6.
	env.sky.sky_material=sky
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=.76
	env.adjustment_enabled=true
	env.adjustment_contrast=1.06
	env.adjustment_saturation=1.06
	env.adjustment_color_correction=_grade()
	# Cool blue ambient: every shadow reads blue (Truckful 01/17/18).
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#7d92d6")
	env.ambient_light_energy=.55
	env.glow_enabled=false
	env.ssao_enabled=false
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_light_color=Color(HAZE)
	env.fog_light_energy=1.
	env.fog_density=.7
	env.fog_depth_begin=45.
	env.fog_depth_end=1100.
	env.fog_depth_curve=1.1
	env.fog_sky_affect=0.
	var sun := world.sun
	# Low sun from the left and slightly ahead: shadows run across the road
	# towards the camera, four times longer than the objects are tall.
	sun.rotation_degrees=Vector3(-24.,-100.,0.)
	sun.light_color=Color("#fff0d8")
	sun.light_energy=1.5
	sun.shadow_enabled=true
	sun.shadow_blur=.35
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance=95.
	sun.directional_shadow_split_1=.22
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		# Phones: one softer cascade over the play area only (review #2).
		sun.shadow_blur=.8
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance=60.


## Per-channel curve: lifted violet shadows, neutral mids, cream highlights.
static func _grade() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets=PackedFloat32Array([0.,.18,.5,.82,1.])
	g.colors=PackedColorArray([Color(.03,.035,.09),Color(.15,.17,.26),Color(.5,.5,.5),Color(.86,.85,.8),Color(1.,.99,.95)])
	var t := GradientTexture1D.new()
	t.gradient=g
	t.width=256
	return t


static func ground(mat: ShaderMaterial,client_s := 234.,forest := Vector2(-1,-1)) -> void:
	mat.shader=preload("res://shaders/mestia.gdshader")
	# Truckful pass: saturated meadow, lilac asphalt (shader defaults).
	mat.set_shader_parameter("client_s",client_s)
	mat.set_shader_parameter("forest_s",forest)


static func water(mat: ShaderMaterial) -> void:
	# Cool ultramarine body against the warm banks (ANALYSIS §1), muted.
	mat.set_shader_parameter("shallow",Color("#7397a0"))
	mat.set_shader_parameter("deep",Color("#34557a"))


func build(track: AlpineCourse) -> void:
	c=track
	tree_exiting.connect(func():
		RenderingServer.global_shader_parameter_set("focus_pos",Vector3(0,-1000,0))
		RenderingServer.global_shader_parameter_set("focus_ahead",Vector3(0,-1000,0)))
	rng.seed=20261208
	_arng.seed=20261209
	for st in [_world,_grass,_far]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mountains()
	_clouds()
	_yard()
	_bureau(-3.,8.6)
	_towers()
	_fence_and_poles()
	_walls()
	_rocks()
	_herd=HERD.new()
	_herd.c=c
	add_child(_herd)
	_cows()
	_flocks()
	_tufts()
	_hedges()
	if c.route==1:
		_forest()
		_forest_props()
		_river()
		_field()
	_client(c.length)
	_commit(_world,true)
	_commit(_grass,false)
	_commit(_far,false,1.)
	var phone := RenderingServer.get_current_rendering_method()=="gl_compatibility"
	for k in _chunks:
		var node := MeshInstance3D.new()
		node.mesh=(_chunks[k] as SurfaceTool).commit()
		node.material_override=paint()
		node.visibility_range_end=170. if phone else 260.
		node.visibility_range_end_margin=20.
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(node)
	var herd_mat := paint()
	herd_mat.set_shader_parameter("keep",1.)
	_herd.finish(_kit_mesh,herd_mat)
	_air()
	_birds()


func _commit(st: SurfaceTool,shadows: bool,ridge := 0.) -> void:
	var node := MeshInstance3D.new()
	node.mesh=st.commit()
	node.material_override=paint(ridge)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _at(s: float,x: float) -> Vector3:
	var p := c.road(s,x)
	return Vector3(p.x,c.height_at(p.x,p.y),p.y)


func _yaw(s: float) -> Basis:
	var d := c.direction(s)
	return Basis(Vector3.UP,atan2(-d.x,-d.y))


## ---- Blender kit (tools/mestia_kit.py) ------------------------------------

static var _kits := {}

## Append a kit model (vertex-coloured GLB) into the world mesh, so the whole
## village stays one draw call. Colours come in linear; the world shader
## expects sRGB like the hand-placed boxes.
func _kit(st: SurfaceTool,name: String,xf: Transform3D) -> bool:
	if not name in _kits:
		var path := "res://assets/mestia/%s.glb" % name
		if not ResourceLoader.exists(path):
			_kits[name]=[]
		else:
			var scene: Node=(load(path) as PackedScene).instantiate()
			var mi := scene.find_children("*","MeshInstance3D",true,false)
			var arrs: Array=[]
			if mi.size(): arrs=(mi[0] as MeshInstance3D).mesh.surface_get_arrays(0)
			scene.free()
			_kits[name]=arrs
	var a: Array=_kits[name]
	if a.is_empty(): return false
	var pos: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var col: PackedColorArray=a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
	var idx: PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	var nb := xf.basis.inverse().transposed()
	var n := idx.size() if idx.size() else pos.size()
	for k in n:
		var i := idx[k] if idx.size() else k
		st.set_color(col[i].linear_to_srgb() if col.size() else Color(STONE))
		st.set_normal((nb*nor[i]).normalized())
		st.add_vertex(xf*pos[i])
	return true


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
	_mrng.seed=20261210
	_legacy_rng()
	# Art direction (concept_v3 §1/§5.3): mountains as flat layers, snow white
	# with blue faces, rock in two tones by the sun with blue-violet shade.
	# [radius, min peak, max peak, rock, snowline above centre, count, forest]
	var layers := [[300.,26.,52.,"#4f6a45",999.,52,true],[440.,95.,150.,"#8c8276",112.,44,false],[600.,170.,255.,"#a097a2",150.,38,false]]
	var centre := Vector3(0,-30,-120)
	var grow := 1.
	if c.route==1:
		var mid := c.point(c.length*.5)
		centre=Vector3(mid.x*.5,-30,mid.y+20.)
		grow=1.22
	_mcentre=centre
	_mgrow=grow
	# Keep every ridge clear of the road whatever shape the course takes: the
	# near ridge's foot stays 60 m beyond the farthest road point (ring metric,
	# z stretched by 1.25), and each ridge stands behind the previous one.
	var reach := 0.
	var s := 0.
	while s<=c.length:
		var p := c.point(s)
		reach=maxf(reach,Vector2(p.x-centre.x,(p.y-centre.z)/1.25).length())
		s+=8.
	var radii: Array[float]=[]
	var prev := reach+150.-140.
	for L in layers:
		prev=maxf(L[0]*grow,prev+140.)
		radii.append(prev)
	_mreach=radii[2]
	for li in layers.size():
		var L: Array=layers[li]
		var count: int=L[5]
		var rows: Array=[[],[],[],[],[]]  # foot, knee, shoulder, peak, back
		for k in count:
			var a := TAU*(k+_mrng.randf_range(-.35,.35))/count
			var d := Vector3(cos(a),0,sin(a)*1.25)
			var side := Vector3(-d.z,0,d.x)
			var r: float=radii[li]*_mrng.randf_range(.97,1.06)
			var h: float=_mrng.randf_range(L[1],L[2]) if k%3!=1 else _mrng.randf_range(L[1]*.4,L[1]*.7)
			var pk := centre+d*r+Vector3.UP*h+side*_mrng.randf_range(-14.,14.)
			rows[0].append(centre+d*(r-90.))
			rows[1].append(centre+d*(r-45.)+Vector3.UP*h*_mrng.randf_range(.35,.55)+side*_mrng.randf_range(-20.,20.))
			rows[2].append(centre+d*(r-16.)+Vector3.UP*h*_mrng.randf_range(.72,.84)+side*_mrng.randf_range(-10.,10.))
			if L[0]>400. and h>L[1]: _shoulders.append([rows[2][k],d])
			rows[3].append(pk)
			rows[4].append(centre+d*(r+100.))
		for k in count:
			var u := (k+1)%count
			for row in 4:
				var p0: Vector3=rows[row][k]
				var p1: Vector3=rows[row][u]
				var q0: Vector3=rows[row+1][k]
				var q1: Vector3=rows[row+1][u]
				for t in [[p0,p1,q1],[p0,q1,q0]]:
					_mtri(t[0],t[1],t[2],L,centre,row)
	_peak(centre)


var _mcentre := Vector3.ZERO
var _shoulders: Array=[]
var _mgrow := 1.
var _mreach := 600.
## Direction towards the sun (MestiaLook.light: rotation -24°, -100°).
const SUN_TO := Vector3(-0.8977,0.4067,-0.1583)


func _mtri(a: Vector3,b: Vector3,d: Vector3,L: Array,centre: Vector3,row: int) -> void:
	var n := (b-a).cross(d-a).normalized()
	if n.dot((a+b+d)/3.-centre)<0.: n=-n
	var lit := clampf(n.dot(SUN_TO)*1.3+.15,0.,1.)
	var top: float=maxf(a.y,maxf(b.y,d.y))-centre.y
	var avg: float=(a.y+b.y+d.y)/3.-centre.y
	var col: Color
	var snowline: float=L[4]
	# Snow caps from the shoulder row up, with a few dark rock ribs through them.
	if row>=2 and top>snowline and (avg>snowline*.92 or row==3) and _mrng.randf()>.12:
		col=Color("#c6d3ee").lerp(Color("#f8f5ee"),lit)
	elif L[6]:
		var base := Color(L[3]).lightened(_mrng.randf_range(-.04,.04))
		col=base.darkened(.3).lerp(Color("#2f4a52"),.25).lerp(base.lightened(.12),lit)
	else:
		var rock := Color(L[3]).lightened(_mrng.randf_range(-.04,.04))
		col=rock.darkened(.12).lerp(Color("#8e94bf"),.32).lerp(rock.lightened(.1),lit)
	# Gomis Mta (src/gomis_land.gd) stands where this part of the ring was.
	if c.gomis!=null and (c.gomis.hides(a) or c.gomis.hides(b) or c.gomis.hides(d)): return
	_tri(_far,a,b,d,col,centre)


## The landmark at the end of the road: a twin-horned snowy peak in the spirit
## of the Svan giants (own shape, no real mountain copied).
func _peak(centre: Vector3) -> void:
	var end := c.point(c.length)
	var dir := Vector3(end.x-centre.x,0,end.y-centre.z).normalized()
	if c.route==0: dir=Vector3(0,0,-1)
	var side := Vector3(-dir.z,0,dir.x)
	var base := centre+dir*(_mreach+90.)+Vector3.UP*-10.
	if c.gomis!=null: base=c.gomis.peak_base(centre)
	var L := ["", 0., 0., "#9a8f9c", 175., 0, false]
	for horn in [[-28.,330.,1.],[30.,300.,.85]]:
		var top: Vector3=base+side*horn[0]+Vector3.UP*horn[1]
		var ring: Array[Vector3]=[]
		var mid: Array[Vector3]=[]
		var n := 9
		for k in n:
			var a := TAU*k/n+_mrng.randf_range(-.15,.15)
			var off := (side*cos(a)+dir*sin(a))
			ring.append(base+side*horn[0]+off*_mrng.randf_range(120.,170.)*horn[2])
			mid.append(base+side*horn[0]+off*_mrng.randf_range(38.,62.)*horn[2]+Vector3.UP*horn[1]*_mrng.randf_range(.55,.7))
		for k in n:
			var u := (k+1)%n
			_mtri(ring[k],ring[u],mid[u],L,base,1)
			_mtri(ring[k],mid[u],mid[k],L,base,1)
			_mtri(mid[k],mid[u],top,L,base,3)


## Flat cut-out clouds (the world's signature from concept B, without sticks),
## drifting slowly around the valley.
var _cloud_node: MeshInstance3D

func _clouds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 9 loose ones around the ring: a separate cloud now and then, never a band.
	for i in 9:
		var a := TAU*i/9.+_mrng.randf_range(-.2,.2)
		# A small ring around the camera (it follows the camera, see _process):
		# beyond roadside trees, nearer than the ridges, base 8–15° up: the
		# portrait camera (fov 64, pitch -9°) only sees sky up to ~23°.
		# Scaled down so it reads as far clouds in front of the mountains.
		var r := _mrng.randf_range(62.,74.)
		var centre := Vector3(cos(a)*r,_mrng.randf_range(9.,18.),sin(a)*r)
		var face := (-centre*Vector3(1,0,1)).normalized()
		var right := Vector3.UP.cross(face).normalized()
		_puff(st,centre,face,right,_mrng.randf_range(13.,24.))
	_cloud_node=MeshInstance3D.new()
	_cloud_node.mesh=st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.disable_fog=true
	_cloud_node.material_override=m
	_cloud_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved to the camera every rendered frame: interpolation would pin it to
	# its last physics-tick transform (the world origin) and hide it.
	_cloud_node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cloud_node)
	_peak_clouds(m)


## One flat cut-out cloud: 4–6 half-discs on a hard flat base, warm crown,
## cool violet belly.
func _puff(st: SurfaceTool,centre: Vector3,face: Vector3,right: Vector3,w: float) -> void:
	for k in _mrng.randi_range(4,6):
		var cx := _mrng.randf_range(-.5,.5)*w
		var rr := _mrng.randf_range(.22,.38)*w
		var cy := _mrng.randf_range(0.,.25)*w*(1.-absf(cx)/w)
		var o := centre+right*cx+Vector3.UP*cy
		var seg := 10
		for j in seg:
			var t0 := PI*j/seg
			var t1 := PI*(j+1)/seg
			var p0 := o+right*cos(t0)*rr+Vector3.UP*sin(t0)*rr*.62
			var p1 := o+right*cos(t1)*rr+Vector3.UP*sin(t1)*rr*.62
			var top := Color("#fffaf0")
			var low := Color("#aab3d8")
			for v in [[o,low],[p0,top.lerp(low,1.-sin(t0))],[p1,top.lerp(low,1.-sin(t1))]]:
				st.set_color(v[1])
				st.set_normal(face)
				st.add_vertex(v[0])


## Cloud banks resting on the shoulders of the middle and far ridges, on the
## valley side: world-fixed, so they show wherever a mountain wall fills the view.
func _peak_clouds(m: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _shoulders.size():
		if i%3!=0: continue
		var sp: Vector3=_shoulders[i][0]
		if c.gomis!=null and c.gomis.hides(sp): continue
		var d: Vector3=_shoulders[i][1]
		var face := -d
		var right := Vector3.UP.cross(face).normalized()
		_puff(st,sp-d*35.+Vector3.UP*_mrng.randf_range(-25.,5.),face,right,_mrng.randf_range(90.,150.))
	var n := MeshInstance3D.new()
	n.mesh=st.commit()
	n.material_override=m
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


## Replays the old mountain build into a throwaway mesh only to advance
## `rng` exactly as before, so the rest of the world keeps its layout.
func _legacy_rng() -> void:
	var dummy := SurfaceTool.new()
	dummy.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [radius, min peak, max peak, rock, snowline, count]: low near hills,
	# then snowy ridges; every ridge is a row of uneven, leaning peaks.
	var layers := [[330.,30.,62.,"#8a8a6c",999.,58],[450.,105.,165.,"#857f70",122.,46],[600.,175.,255.,"#9a917f",168.,40]]
	var centre := Vector3(0,-30,-120)
	var grow := 1.
	if c.route==1:
		var mid := c.point(c.length*.5)
		centre=Vector3(mid.x*.5,-30,mid.y+20.)
		grow=1.22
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
			var r: float=L[0]*grow*rng.randf_range(.94,1.06)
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
				_tri(dummy,t[0],t[1],t[2],tint,centre)


## Stone houses with a heavy stone floor and a light wooden balcony.
func _house(p: Vector3,turn: float,w: float,d: float,client := false) -> void:
	var ax := Basis(Vector3.UP,turn)
	var h := 4.6
	if not client and _kit(_world,"house",Transform3D(ax*Basis.from_scale(Vector3(w/7.6,1.1,d/5.6)),p+Vector3.DOWN*.4)):
		RallyArt.solid_box(self,p+Vector3.UP*(h*.5),Vector3(w,h,d)).basis=ax
		return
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
	var k := w*1.42/3.1
	if _kit(_world,"tower",Transform3D(Basis(Vector3.UP,turn)*Basis.from_scale(Vector3(k,h/18.,k)),p+Vector3.DOWN)):
		RallyArt.solid_box(self,p+Vector3.UP*h*.5,Vector3(w*1.9,h,w*1.9))
		return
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


## The bureau: a stone-and-timber shed and a sign with only a pictogram
## (a car with a stack on its roof), facing the road at the start yard.
func _bureau(s: float,x: float) -> void:
	var turn := _yaw(s)
	var side := turn.x*signf(x)
	var p := _at(s,x)
	_box(_world,p+Vector3.UP*1.4+side*1.6,Vector3(4.2,2.8,3.6),turn,Color(STONE),Color(SHADOW))
	_box(_world,p+Vector3.UP*2.95+side*1.6,Vector3(4.6,.28,4.),turn,Color(SLATE))
	_box(_world,p+Vector3.UP*1.05-side*.54,Vector3(.06,2.1,1.5),turn,Color(WOOD_DARK))
	var q := _at(s+3.2,x-2.4)
	for k in [-1,1]:
		_box(_world,q+Vector3.UP*1.05+turn.z*.75*k,Vector3(.1,2.1,.1),turn,Color(WOOD_DARK))
	var board := q+Vector3.UP*1.65
	_box(_world,board,Vector3(.06,1.15,1.7),turn,Color("#efe4cc"),Color(WOOD))
	var face := board-side*.05
	var ink := Color("#2f2a25")
	_box(_world,face+Vector3.UP*-.2,Vector3(.02,.2,.95),turn,ink)
	_box(_world,face+Vector3.UP*-.05+turn.z*.05,Vector3(.02,.12,.5),turn,ink)
	for k in [-1,1]: _box(_world,face+Vector3.UP*-.33+turn.z*.3*k,Vector3(.03,.15,.15),turn,ink)
	_box(_world,face+Vector3.UP*.17,Vector3(.02,.34,.36),turn,Color("#295a58"))
	_box(_world,face+Vector3.UP*.4+turn.z*-.03,Vector3(.02,.12,.3),turn,Color("#c48a4a"))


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
	while s<(236. if c.route==0 else c.length-8.):
		if c.route==1 and s>FOREST_A-10. and s<FOREST_B+40.: s+=29.; continue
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
## Dry-stone walls (Truckful 01/02): dark mortar core, flat-coloured uneven
## stones with gaps that read as seams, a grass crest on top.
func _walls() -> void:
	for run in [[100.,158.,7.4],[182.,214.,7.6],[-2.,14.,-6.8]]:
		var s: float=run[0]
		while s<run[1]:
			var step := rng.randf_range(.6,.85)
			var p := _at(s,run[2])
			var yaw := _yaw(s)
			_box(_world,p+Vector3.UP*.42,Vector3(.5,.84,step+.02),yaw,Color("#4b4a57"))
			for row in 3:
				var off := rng.randf_range(-.12,.12)
				var len := step*rng.randf_range(.55,.8)
				var hh := rng.randf_range(.2,.27)
				var sh := Color(STONE).lightened(rng.randf_range(-.14,.08))
				if rng.randf()<.25: sh=sh.lerp(Color("#a7b48a"),.35)
				_box(_world,p+Vector3.UP*(.15+row*.27)+yaw*Vector3(0,0,off),Vector3(.56,hh,len),
					yaw*Basis(Vector3.UP,rng.randf_range(-.1,.1)),sh)
				if rng.randf()<.7:
					_box(_world,p+Vector3.UP*(.15+row*.27)+yaw*Vector3(0,0,off+step*.5),Vector3(.54,hh*.8,step*.3),
						yaw,sh.darkened(.06))
			for k in 4:
				var q := p+Vector3.UP*.86+yaw*Vector3(rng.randf_range(-.2,.2),0,rng.randf_range(-.4,.4))
				_blade(q,rng.randf_range(.18,.4),Color(BLADE) if rng.randf()<.6 else Color(BLADE_DRY))
			s+=step


func _blade(root: Vector3,h: float,col: Color) -> void:
	var a := rng.randf_range(0.,TAU)
	var tip := root+Vector3(cos(a)*.14,h,sin(a)*.14)
	var w := Vector3(-sin(a),0,cos(a))*.06
	_tri(_grass,root-w,root+w,tip,col.lightened(rng.randf_range(-.06,.08)))


func _rocks() -> void:
	for i in (26 if c.route==0 else 60):
		var s := rng.randf_range(-20.,c.length+10.)
		var side := rng.randf_range(10.,38.)*(1. if rng.randf()<.62 else -1.)
		var q := c.locate(Vector2(_at(s,side).x,_at(s,side).z))
		if c.bank(q)<4.: continue
		for k in rng.randi_range(1,4):
			var p := _at(s+rng.randf_range(-2.5,2.5),side+rng.randf_range(-2.5,2.5))
			_boulder(_world,p+Vector3.DOWN*.15,rng.randf_range(.45,1.9)/(k+1)*2.,Color(STONE_DARK))


## Cows are blocky, broad and calm; the road is theirs.
func _cow(p: Vector3,turn: float) -> void:
	# Rounded kit cow (tools/animal_kit.py, forward -Z); boxes stay as fallback.
	var model := "cow_a" if _arng.randf()<.5 else "cow_b"
	if ResourceLoader.exists("res://assets/mestia/%s.glb" % model):
		var x := c.locate(Vector2(p.x,p.z)).x
		var lo := -24. if x< -7.5 else (6. if x>7. and c.route==0 else -6.6)
		var hi := -7.9 if x< -7.5 else 20.
		_herd.add(model,p,turn+PI,_arng.randf_range(.92,1.08),"cow",lo,hi)
		return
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
	if c.route==1:
		# A small herd owns the field road: two on it, the rest grazing.
		_cow(_at(505.,6.2),1.3)
		_cow(_at(509.,-5.8),-1.7)
		_cow(_at(498.,11.),.2)
		_cow(_at(532.,-14.),2.2)
		_cow(_at(541.,-17.5),-.6)


## Truckful 18: a flock of round mint-white sheep at a sunny bend, some on
## the verge and the road edge, all loosely facing the same way.
func _sheep(p: Vector3,turn: float,lo: float,hi: float) -> void:
	_herd.add("sheep_a" if _arng.randf()<.6 else "sheep_b",p,turn,_arng.randf_range(1.2,1.45),"sheep",lo,hi)


func _flocks() -> void:
	# [station, lateral from, lateral to, strip lo, strip hi]: behind the wall
	# at 128 m; right on the field road at 466 m like Truckful 18.
	var spots: Array=[[128.,10.,14.,8.3,18.]]
	if c.route==1: spots.append([466.,-.5,7.,-6.6,14.])
	for f in spots:
		var base: float=f[0]
		var head := atan2(-c.direction(base).x,-c.direction(base).y)+.5
		for k in 10:
			var x := _arng.randf_range(f[1],f[2])
			_sheep(_at(base+_arng.randf_range(-6.,7.),x),head+_arng.randf_range(-.6,.6),f[3],f[4])


## Kit model as a standalone mesh (for the herd's MultiMeshes).
func _kit_mesh(model: String) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _kit(st,model,Transform3D.IDENTITY): return null
	return st.commit()


## Dense roadside verge (Truckful 01/17): clumps of yellow-green blades along
## both edges with short gaps, taller dry heads among them.
func _tufts() -> void:
	var s := -10.
	while s<c.length-2.:
		for side in [-1.,1.]:
			if rng.randf()<.25: continue
			var n := rng.randi_range(4,9)
			for k in n:
				var p := _at(s+rng.randf_range(-1.4,1.4),side*rng.randf_range(5.,7.4))
				var dry := rng.randf()<.35
				var col := Color(BLADE_DRY) if dry else Color(BLADE)
				for b in 6:
					_blade(p+Vector3(rng.randf_range(-.1,.1),0,rng.randf_range(-.1,.1)),rng.randf_range(.25,.6)*(1.3 if dry else 1.),col)
		s+=rng.randf_range(2.5,5.)


## ---- Long road: forest, river, fields ------------------------------------

const FOREST_A := 222.
const FOREST_B := 362.


## A fir: Truckful-style drooping sawtooth tiers (tools/foliage_kit.py),
## falls back to stacked cones if the kit is missing.
func _fir(p: Vector3,h: float) -> void:
	var turn := rng.randf_range(0.,TAU)
	var w := h*rng.randf_range(.72,.9)
	var xf := Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(w,h,w)),p+Vector3.DOWN*.2)
	if _kit(_chunk(p),"fir_a" if rng.randf()<.55 else "fir_b",xf): return
	var tint := rng.randf_range(-.05,.05)
	_prism(_world,p+Vector3.DOWN*.2,h*.035,h*.025,h*.25,5,Color(WOOD_DARK),Color(WOOD_DARK),turn)
	var cols := [Color(PINE_DARK),Color(PINE),Color(PINE_SUN)]
	for k in 3:
		var y := h*(.18+k*.24)
		var r := h*(.3-k*.075)
		var c0: Color=cols[k].lightened(tint)
		_prism(_world,p+Vector3.UP*y,r,0.,h*(.42-k*.06),7,c0,c0,turn+k*.4)


## A broadleaf: ragged crown of leaf clumps (tools/foliage_kit.py).
func _birch(p: Vector3,h: float) -> void:
	var w := h*rng.randf_range(.9,1.15)
	var xf := Transform3D(Basis(Vector3.UP,rng.randf_range(0.,TAU)).scaled(Vector3(w,h,w)),p+Vector3.DOWN*.15)
	if _kit(_chunk(p),"tree_a" if rng.randf()<.5 else "tree_b",xf): return
	_prism(_world,p+Vector3.DOWN*.2,.13,.09,h*.75,5,Color(BIRCH),Color(BIRCH))
	for k in 3:
		var o := Vector3(rng.randf_range(-.8,.8),h*rng.randf_range(.62,.9),rng.randf_range(-.8,.8))
		_boulder(_world,p+o,h*rng.randf_range(.17,.24),Color(LEAF).lightened(rng.randf_range(-.06,.06)))


func _bush(p: Vector3,size: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP,rng.randf_range(0.,TAU)).scaled(Vector3.ONE*size*rng.randf_range(.9,1.3)),p+Vector3.DOWN*.1)
	_kit(_chunk(p),"bush_a" if rng.randf()<.5 else "bush_b",xf)


## Bushes along the verge and leafy trees around the village (Truckful 01/17:
## the road runs through layers of hedge, wall and crowns).
func _hedges() -> void:
	var s := -20.
	while s<c.length:
		for side in [-1.,1.]:
			if rng.randf()<.45: continue
			var off: float=side*rng.randf_range(8.,13.)
			var q := c.locate(Vector2(_at(s,off).x,_at(s,off).z))
			if c.bank(q)<3.: continue
			if c.route==1 and s>FOREST_A-6. and s<FOREST_B+6. and rng.randf()<.5: continue
			for k in rng.randi_range(1,3):
				_bush(_at(s+rng.randf_range(-1.5,1.5),off+side*rng.randf_range(0.,2.)),rng.randf_range(1.,1.9))
		s+=rng.randf_range(6.,12.)
	for i in (26 if c.route==0 else 44):
		var at := rng.randf_range(-40.,c.length+20.)
		if c.route==1 and at>FOREST_A-10. and at<FOREST_B+10.: continue
		var off := rng.randf_range(12.,45.)*(1. if rng.randf()<.5 else -1.)
		var q := c.locate(Vector2(_at(at,off).x,_at(at,off).z))
		if c.bank(q)<4.: continue
		_birch(_at(at,off),rng.randf_range(6.,10.))


## Pine forest on both sides; denser further from the road, a clear verge.
func _forest() -> void:
	var s := FOREST_A
	while s<FOREST_B:
		for side in [-1.,1.]:
			var n := rng.randi_range(2,4)
			for k in n:
				var off: float=side*rng.randf_range(8.5,58.)
				var at := s+rng.randf_range(-2.,2.)
				var q := c.locate(Vector2(_at(at,off).x,_at(at,off).z))
				if c.bank(q)<3.: continue
				if c.on_logging(q,4.)>0.: continue  # logging-track clearing (offroad)
				var edge := smoothstep(FOREST_A-4.,FOREST_A+18.,at)*(1.-smoothstep(FOREST_B-18.,FOREST_B+4.,at))
				if rng.randf()>edge*.95+.05: continue
				if rng.randf()<.14: _birch(_at(at,off),rng.randf_range(7.,10.))
				else: _fir(_at(at,off),rng.randf_range(8.,15.)*(1.+absf(off)*.006))
		s+=rng.randf_range(2.6,3.8)
	# A few loose firs at the forest mouth and on the far hills.
	for i in 40:
		var at := rng.randf_range(160.,FOREST_A+10.) if i<20 else rng.randf_range(FOREST_B-10.,FOREST_B+30.)
		var off := rng.randf_range(14.,70.)*(1. if rng.randf()<.5 else -1.)
		var q := c.locate(Vector2(_at(at,off).x,_at(at,off).z))
		if c.bank(q)<4.: continue
		_fir(_at(at,off),rng.randf_range(7.,13.))


## The ford: stones along both edges, reeds on the banks, a narrow wooden
## footbridge beside the road for walkers (the car takes the water).
func _river() -> void:
	var R := c.RIVER
	for side in [-1.,1.]:
		for k in int(c.RIVER_W*1.8):  # river width (offroad)
			var p := _at(R-c.RIVER_W+k*1.1,side*rng.randf_range(5.6,6.4))
			_boulder(_world,p+Vector3.DOWN*.35,rng.randf_range(.35,.6),Color(STONE_DARK).lightened(rng.randf_range(-.05,.05)))
	# Reeds along the water line on both banks, in clumps.
	var x := -70.
	while x<80.:
		for bank in [-1.,1.]:
			var q := Vector2(x,R+bank*(c.RIVER_W+.4)-5.*sin(x*.045)-2.*sin(x*.13))  # river width (offroad)
			var p := _at(q.y,q.x)
			var m := c.locate(Vector2(p.x,p.z))
			if absf(m.x)<7.: continue
			for b in 6:
				var root := p+Vector3(rng.randf_range(-.6,.6),-.1,rng.randf_range(-.6,.6))
				var tip := root+Vector3(rng.randf_range(-.2,.2),rng.randf_range(.9,1.6),rng.randf_range(-.2,.2))
				var w := Vector3(.06,0,.03)
				_tri(_grass,root-w,root+w,tip,Color(REED).lightened(rng.randf_range(-.06,.06)))
		x+=rng.randf_range(1.6,3.4)
	# Footbridge on the right of the ford: posts, deck, one handrail.
	var yaw := _yaw(R)
	var a := _at(R-c.RIVER_W-4.,8.6)  # river width (offroad)
	var b := _at(R+c.RIVER_W+4.,8.6)
	var top := maxf(a.y,b.y)+.6
	var mid := (a+b)*.5
	mid.y=top
	var len := Vector2(b.x-a.x,b.z-a.z).length()
	_box(_world,mid,Vector3(1.5,.12,len),yaw,Color(WOOD))
	var posts := int(c.RIVER_W)
	for k in posts+1:
		var t := float(k)/posts
		var p := a.lerp(b,t)
		var bottom := minf(p.y,-.6)
		_box(_world,Vector3(p.x,(bottom+top)*.5,p.z),Vector3(.16,top-bottom,.16),yaw,Color(WOOD_DARK))
		_box(_world,Vector3(p.x,top+.5,p.z)+yaw*Vector3(.68,0,0),Vector3(.08,1.,.08),yaw,Color(WOOD_DARK))
	_box(_world,mid+Vector3.UP*.98+yaw*Vector3(.68,0,0),Vector3(.08,.08,len),yaw,Color(WOOD))
	for k in int(len/.3):
		var p := a.lerp(b,(k+.5)/int(len/.3))
		_box(_world,Vector3(p.x,top+.07,p.z),Vector3(1.55,.03,.22),yaw,Color(WOOD).lightened(rng.randf_range(-.06,.06)))


## Open fields: hay bales, a haystack, a scarecrow, a long field fence.
func _field() -> void:
	var F0 := 420.
	var F1 := c.length-30.
	# Mown strips: straw rows on both sides, parallel to the road.
	for side in [-1.,1.]:
		for row in 5:
			var off: float=side*(10.+row*4.5)
			var s := F0
			while s<F1:
				var p := _at(s,off)
				if c.route==1 and c.on_field_track(c.locate(Vector2(p.x,p.z)),2.4)>0.: s+=1.5; continue  # field track (offroad)
				# Truckful 17: dry yellow tufts, not dark flat spikes.
				for b in 3:
					var root := p+Vector3(rng.randf_range(-.4,.4),0,rng.randf_range(-.4,.4))
					var h := rng.randf_range(.2,.35)
					for k in 3: _blade(root,h*1.2,Color(BLADE_DRY) if k else Color(STRAW))
				s+=rng.randf_range(1.2,2.)
	# Round bales lying on the stubble.
	for i in 16:
		var s := rng.randf_range(F0+5.,F1)
		var off := rng.randf_range(12.,40.)*(1. if rng.randf()<.5 else -1.)
		var p := _at(s,off)
		if c.route==1 and c.on_field_track(c.locate(Vector2(p.x,p.z)),3.2)>0.: continue  # field track (offroad)
		_bale(p,rng.randf_range(0.,PI))
	# Haystack with a pole and a scarecrow in a striped shirt.
	var h := _at(478.,-19.)
	_prism(_world,h,2.3,.3,3.4,9,Color(STRAW),Color(STRAW_DARK))
	_prism(_world,h+Vector3.UP*3.2,.06,.05,1.2,4,Color(WOOD_DARK),Color(WOOD_DARK))
	var sc := _at(536.,13.5)
	var yaw := _yaw(536.)
	_prism(_world,sc,.07,.06,2.2,4,Color(WOOD_DARK),Color(WOOD_DARK))
	_box(_world,sc+Vector3.UP*1.75,Vector3(1.8,.08,.08),yaw,Color(WOOD_DARK))
	_box(_world,sc+Vector3.UP*1.55,Vector3(.6,.7,.3),yaw,Color("#e6dccb"))
	for k in 3: _box(_world,sc+Vector3.UP*(1.35+k*.2),Vector3(.62,.07,.32),yaw,Color("#3b3a45"))
	_boulder(_world,sc+Vector3.UP*2.1,.22,Color(STRAW))
	_box(_world,sc+Vector3.UP*2.32,Vector3(.6,.06,.6),yaw,Color("#6f4b2f"))
	_box(_world,sc+Vector3.UP*2.42,Vector3(.32,.16,.32),yaw,Color("#6f4b2f"))
	# Split-rail fence along the left of the field road.
	var s2 := F0
	while s2<F1:
		var p := _at(s2,-7.2)
		var q := _at(s2+3.,-7.2)
		_prism(_world,p,.08,.07,1.2,5,Color(WOOD),Color(WOOD))
		for y in [.5,.95]: _stick(p+Vector3.UP*y,q+Vector3.UP*y,.07,Color(WOOD_DARK))
		s2+=3.


## A round hay bale lying on its side: straw drum, darker spiral ends.
func _bale(p: Vector3,turn: float) -> void:
	var ax := Basis(Vector3.UP,turn)
	var r := .78
	var half := .72
	var seg := 10
	var centre := p+Vector3.UP*(r-.05)
	var ring: Array[Vector3]=[]
	for k in seg:
		var a := TAU*k/seg
		ring.append(Vector3(0,sin(a)*r,cos(a)*r))
	for k in seg:
		var u := (k+1)%seg
		var col := Color(STRAW).lightened(.05*sin(k*2.3))
		_quad(_world,centre+ax*(ring[k]+Vector3(-half,0,0)),centre+ax*(ring[u]+Vector3(-half,0,0)),
			centre+ax*(ring[u]+Vector3(half,0,0)),centre+ax*(ring[k]+Vector3(half,0,0)),col,centre)
		for side in [-1.,1.]:
			_tri(_world,centre+ax*(ring[k]+Vector3(side*half,0,0)),centre+ax*(ring[u]+Vector3(side*half,0,0)),
				centre+ax*Vector3(side*(half+.04),0,0),Color(STRAW_DARK),centre)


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


## Air: slow warm motes and pollen drifting around the camera (ANALYSIS §5).
## CPU particles so gl_compatibility on phones gets the same picture.
var _motes: CPUParticles3D

func _air() -> void:
	_motes=CPUParticles3D.new()
	_motes.amount=70
	_motes.lifetime=9.
	_motes.preprocess=9.
	_motes.local_coords=false
	_motes.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents=Vector3(18,5,9)
	_motes.direction=Vector3(1,.2,.3)
	_motes.spread=60.
	_motes.initial_velocity_min=.15
	_motes.initial_velocity_max=.5
	_motes.gravity=Vector3(.12,-.03,0)
	_motes.scale_amount_min=.6
	_motes.scale_amount_max=1.4
	var fade := Gradient.new()
	fade.offsets=PackedFloat32Array([0.,.2,.8,1.])
	fade.colors=PackedColorArray([Color(1,.92,.78,0),Color(1,.92,.78,.75),Color(1,.9,.8,.6),Color(1,.9,.8,0)])
	_motes.color_ramp=fade
	var quad := QuadMesh.new()
	quad.size=Vector2(.16,.16)
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo=true
	m.albedo_texture=_dot()
	m.disable_fog=true
	quad.material=m
	_motes.mesh=quad
	_motes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)


static func _dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,0)])
	var t := GradientTexture2D.new()
	t.gradient=g
	t.fill=GradientTexture2D.FILL_RADIAL
	t.fill_from=Vector2(.5,.5)
	t.fill_to=Vector2(.5,0.)
	t.width=32
	t.height=32
	return t


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam==null: return
	if _motes: _motes.global_position=cam.global_position-cam.global_basis.z*20.
	if _cloud_node:
		_cloud_node.rotation.y+=dt*.004
		_cloud_node.global_position=cam.global_position
	if cam is RallyDriveCamera and cam.vehicle:
		RenderingServer.global_shader_parameter_set("focus_pos",cam.vehicle.global_position+Vector3.UP*1.4)
		var v := cam.vehicle as RigidBody3D
		var fwd: Vector3 = -cam.vehicle.global_basis.z
		var lead := clampf((v.linear_velocity.length() if v else 0.)*1.3,6.,18.)
		RenderingServer.global_shader_parameter_set("focus_ahead",cam.vehicle.global_position+fwd*lead+Vector3.UP*1.)
	_fly(dt,cam.global_position-cam.global_basis.z*8.)
	if cam is RallyDriveCamera and cam.vehicle: _dusk(dt,cam.vehicle)
	if _herd: _herd.car=cam.vehicle if cam is RallyDriveCamera else null


## ---- World reaction (ANALYSIS §6) ----------------------------------------

## Small flocks of jackdaws peck at the roadside and lift off as the car comes.
## Each bird: [node, rest position, phase, flight time (-1 = on ground), dir].
var _flock: Array=[]

func _birds() -> void:
	var mesh := _bird_mesh()
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#2f2c33")
	mat.roughness=1.
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	for spot in [[26.,6.5],[96.,-6.],[150.,7.],[205.,-6.5]]:
		var centre := _at(spot[0],spot[1])
		var mid := c.road(spot[0],0.)
		for k in 5:
			var b := MeshInstance3D.new()
			b.mesh=mesh
			b.material_override=mat
			b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var p := centre+Vector3(rng.randf_range(-1.8,1.8),0,rng.randf_range(-1.8,1.8))
			p.y=c.height_at(p.x,p.z)+.12
			add_child(b)
			b.position=p
			b.rotation.y=rng.randf_range(0.,TAU)
			var away := Vector3(p.x-mid.x,0,p.z-mid.y).normalized()
			_flock.append([b,p,rng.randf_range(0.,TAU),-1.,(away+Vector3(rng.randf_range(-.4,.4),0,rng.randf_range(-.4,.4))).normalized()])


func _bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body wedge plus two wings; the wings flap through node scale.
	for t in [[Vector3(0,.06,.16),Vector3(-.05,.02,-.12),Vector3(.05,.02,-.12)],
			[Vector3(0,.06,.04),Vector3(-.26,.08,-.04),Vector3(0,.05,-.08)],
			[Vector3(0,.06,.04),Vector3(.26,.08,-.04),Vector3(0,.05,-.08)],
			[Vector3(0,.02,-.12),Vector3(-.06,.04,-.24),Vector3(.06,.04,-.24)]]:
		st.set_normal(Vector3.UP)
		for v in t: st.add_vertex(v)
	return st.commit()


func _fly(dt: float,car_at: Vector3) -> void:
	for f in _flock:
		var b: MeshInstance3D=f[0]
		f[2]+=dt
		if f[3]<0.:
			# Pecking hop on the ground.
			b.position.y=(f[1] as Vector3).y+max(0.,sin(f[2]*3.1))*.05
			if b.position.distance_to(car_at)<16.: f[3]=0.
			continue
		if f[3]>9.:
			b.hide()
			continue
		f[3]+=dt
		var t: float=f[3]
		var dir: Vector3=f[4]
		b.position=(f[1] as Vector3)+dir*(t*6.5+t*t*.6)+Vector3.UP*(t*3.2+sin(f[2]*2.)*.15)
		b.rotation.y=atan2(dir.x,dir.z)
		b.scale=Vector3(1.,1.+.9*sin(f[2]*22.),1.)


## A short one-shot burst: wood chips and dust when cargo falls, stone dust
## at the arch. Cheap CPU particles that free themselves.
static func burst(parent: Node,at: Vector3,col: Color,count := 18,size := .07) -> void:
	var p := CPUParticles3D.new()
	p.one_shot=true
	p.amount=count
	p.lifetime=1.1
	p.explosiveness=.92
	p.local_coords=false
	p.direction=Vector3.UP
	p.spread=70.
	p.initial_velocity_min=1.5
	p.initial_velocity_max=4.
	p.gravity=Vector3(0,-9.,0)
	p.angular_velocity_min=-400.
	p.angular_velocity_max=400.
	var fade := Gradient.new()
	fade.colors=PackedColorArray([col,Color(col,0.)])
	fade.offsets=PackedFloat32Array([.6,1.])
	p.color_ramp=fade
	var box := BoxMesh.new()
	box.size=Vector3(size,size*.4,size*1.6)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness=1.
	box.material=m
	p.mesh=box
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position=at
	p.emitting=true
	p.finished.connect(p.queue_free)


## ---- Forest dusk (Truckful 07/08/11/15/16, шаг 3) ---------------------------
## Under the canopy the day goes out: sun and sky fade, shadows go blue-black,
## the car's headlights and the lanterns at the fork carry the picture.

var dark := 0.
var _base := {}
var _heads: Array[Light3D]=[]
var _lamps: Array[OmniLight3D]=[]
var _bulbs: Array[StandardMaterial3D]=[]
const DUSK_IN := 8.    # metres of fade at each end of the forest


func _forest_k(at: Vector3) -> float:
	if c.route!=1: return 0.
	var q := c.locate(Vector2(at.x,at.z))
	var s := q.y
	return smoothstep(FOREST_A-DUSK_IN,FOREST_A+DUSK_IN*2.,s)*(1.-smoothstep(FOREST_B-DUSK_IN*2.,FOREST_B+DUSK_IN,s))*(1.-.68*c.on_logging(q,4.))  # logging clearing: open sky (offroad)


func _dusk(dt: float,car: Node3D) -> void:
	if c.route!=1 or lit_world==null: return
	var env := lit_world.environment
	var sun := lit_world.sun
	if _base.is_empty():
		_base={"sun":sun.light_energy,"amb":env.ambient_light_energy,"ambc":env.ambient_light_color,
			"fog":env.fog_light_color,"bg":env.background_energy_multiplier,"exp":env.tonemap_exposure}
		_headlights(car)
	dark=lerpf(dark,_forest_k(car.global_position),1.-exp(-dt*3.))
	var k := dark
	sun.light_energy=lerpf(_base.sun,.1,k)
	env.ambient_light_energy=lerpf(_base.amb,.28,k)
	env.ambient_light_color=(_base.ambc as Color).lerp(Color("#36506a"),k)
	env.fog_light_color=(_base.fog as Color).lerp(Color("#1b2a30"),k)
	env.background_energy_multiplier=lerpf(_base.bg,.35,k)
	env.tonemap_exposure=lerpf(_base.exp,.95,k)
	# Off lights are hidden, not just dimmed: on gl_compatibility every light
	# touching a mesh is an extra pass even at zero energy.
	for h in _heads:
		h.light_energy=(12. if h is SpotLight3D else 2.4)*k
		h.visible=k>.02
	for l in _lamps:
		l.light_energy=4.*k
		l.visible=k>.02
	for b in _bulbs: b.emission_energy_multiplier=.3+1.6*k


func _headlights(car: Node3D) -> void:
	var v := car as RallyVehicle
	var half := v.tune.body_size.z*.5 if v else 2.1
	for side in [-1.,1.]:
		var h := SpotLight3D.new()
		h.position=Vector3(side*.6,.55,-half-.1)
		h.rotation_degrees=Vector3(-11.,side*-4.,0.)
		h.light_color=Color("#ffb45c")
		h.light_energy=0.
		h.spot_range=30.
		h.spot_angle=27.
		h.spot_angle_attenuation=.6
		h.spot_attenuation=.7
		h.shadow_enabled=false
		car.add_child(h)
		_heads.append(h)
	# Cab lamp over the load: Pippo and the cargo stay readable under the
	# canopy (Truckful 11 keeps the truck lit). Lights the car's own materials.
	var fill := OmniLight3D.new()
	fill.position=Vector3(0,3.5,.2)
	fill.light_color=Color("#ffd9a8")
	fill.light_energy=0.
	fill.omni_range=2.7
	fill.omni_attenuation=.8
	fill.shadow_enabled=false
	car.add_child(fill)
	_heads.append(fill)


## Lanterns along the forest road and a signpost at the fork, painted boards
## with a white rim (Truckful 09/16).
func _forest_props() -> void:
	for l in [[248.,-6.2],[292.,6.4],[300.,-6.3],[338.,6.2]]:
		_lantern(l[0],l[1])
	_signpost(296.,6.,[["Ушгули 44","#2f7f86"],["Лахири 9","#c0473a"],["Местиа 3","#8aa83c"]])


func _lantern(s: float,side: float) -> void:
	var p := _at(s,side)
	var yaw := _yaw(s)
	var inward := yaw*Vector3(-signf(side),0,0)
	_box(_world,p+Vector3.UP*1.6,Vector3(.16,3.4,.16),yaw,Color(WOOD_DARK))
	_box(_world,p+Vector3.UP*3.25+inward*.45,Vector3(.9,.1,.1),yaw,Color(WOOD_DARK))
	var lamp := p+Vector3.UP*2.95+inward*.85
	_box(_world,lamp+Vector3.UP*.27,Vector3(.42,.1,.42),yaw,Color("#3a3036"))
	var bulb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size=Vector3(.26,.36,.26)
	bulb.mesh=bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#e89a48")
	mat.emission_enabled=true
	mat.emission=Color("#ff9a3c")
	mat.emission_energy_multiplier=.4
	bulb.material_override=mat
	bulb.position=lamp
	bulb.basis=yaw
	bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bulb)
	_bulbs.append(mat)
	var o := OmniLight3D.new()
	o.position=lamp+Vector3.DOWN*.3
	o.light_color=Color("#ffa04a")
	o.light_energy=0.
	o.omni_range=11.
	o.omni_attenuation=1.3
	o.shadow_enabled=false
	o.distance_fade_enabled=true
	o.distance_fade_begin=60.
	o.distance_fade_length=20.
	add_child(o)
	_lamps.append(o)


func _signpost(s: float,side: float,boards: Array) -> void:
	var p := _at(s,side)
	var yaw := _yaw(s)
	_box(_world,p+Vector3.UP*1.5,Vector3(.14,3.,.14),yaw,Color(WOOD_DARK))
	for i in boards.size():
		var y := 2.55-i*.55
		var ang := .3 if i%2==0 else -.35
		var b := yaw*Basis(Vector3.UP,ang)
		var mid := p+Vector3.UP*y+b*Vector3(-.78*signf(side),0,0)
		_box(_world,mid,Vector3(1.6,.44,.08),b,Color("#f2efe6"))
		_box(_world,mid+b*Vector3(0,0,.012),Vector3(1.48,.34,.08),b,Color(boards[i][1]))
		for face in [1.,-1.]:
			var t := Label3D.new()
			t.text=boards[i][0]
			t.font_size=40
			t.pixel_size=.0062
			t.outline_size=0
			t.modulate=Color("#fbf6ea")
			t.shaded=true
			t.double_sided=false
			t.position=mid+b*Vector3(0,0,.06*face)
			t.basis=b*Basis(Vector3.UP,0. if face>0. else PI)
			add_child(t)
