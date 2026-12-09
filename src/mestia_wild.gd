class_name MestiaWild
extends MestiaLook
## Off-road forest of the long road (docs/plans/2026-12-09-offroad-into-mestia.md,
## step 3). The logging track gets a finer mud mesh the rut map digs into,
## log piles and stumps, firs that hold a winch, and Gela's UAZ stuck in the
## bog at BOG. The player's car gets the front winch (L hooks, gas reels in,
## brake pays out), mud clods and body grime (ProvingFx).
## Extends MestiaLook only to reuse its painted primitives and kit loader;
## `build` is never called here, so none of the village is rebuilt.

const MUD_SHADER := preload("res://shaders/mestia_mud.gdshader")
const WATER_SHADER := preload("res://shaders/mestia_water.gdshader")
const BARK := "#5a4636"
const CUT := "#e2bd84"
const CUT_RING := "#b98a55"
const UAZ_BODY := "#6f8656"
const UAZ_ROOF := "#e8e2d2"
const UAZ_GLASS := "#33414f"
const TYRE := "#2b2a2e"

var mud_mat: ShaderMaterial
var water_mat: ShaderMaterial
var water_rings: Array[Vector4]=[]
var rings_made := 0
var ford_sign := Vector3.ZERO
var stones: Array[Vector4]=[]
var _loops := {}
var _drive_audio: Node
var wade_level := 0.  # QA: current wading loop volume
var _ring_cursor := 0
var _clock := 0.
var mud_cells := 0
var uaz: RallyVehicle
var uaz_home := Vector3.ZERO
var gela_freed := false
var winch: Winch
var fx: ProvingFx
var bus: ProvingAudioBus
var anchors: Array[Node3D] = []
var player: RallyVehicle
var _hint_wait := 0.
var _stuck := 0.
var _button: Button
var _layer: CanvasLayer
var _phone := false
var props: MestiaProps


func build_wild(track: AlpineCourse,ground: ShaderMaterial,lake: ShaderMaterial = null) -> void:
	c=track
	rng.seed=20261209
	_phone=RenderingServer.get_current_rendering_method()=="gl_compatibility"
	_world.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ruts()
	_mud_patch(ground)
	_logging_props()
	_anchor_trees()
	_water(lake)
	_old_ford()
	_field_track()
	_commit(_world,true)
	_crops()
	_gela()
	# Step 6: breakables along the road and the rocky climb to the tower.
	props=MestiaProps.new()
	props.name="MestiaProps"
	add_child(props)
	if not "--offroad-before=6" in OS.get_cmdline_user_args(): props.build_props(c)
	bus=ProvingAudioBus.new()
	add_child(bus)
	fx=ProvingFx.new()
	fx.course=c
	fx.ground=self  # rings on the water
	add_child(fx)
	var drop_mat := ShaderMaterial.new()
	drop_mat.shader=preload("res://shaders/mestia_drop.gdshader")
	fx.set_drop_style(drop_mat,1.35,.2)
	_touch_button()


func _track(s: float,side: float) -> Vector3:
	var p := c.logging_point(s,side)
	return Vector3(p.x,c.height_at(p.x,p.y),p.y)


## Heading of the logging track (local -Z along increasing s).
func _track_yaw(s: float) -> Basis:
	var d := (c.logging_point(s+.5)-c.logging_point(s-.5)).normalized()
	return Basis(Vector3.UP,atan2(-d.x,-d.y))


## ---- Rut map over the logging track, old truck lanes pre-dug ---------------

func _ruts() -> void:
	var lo := Vector2(INF,INF)
	var hi := -lo
	var s := c.LOGGING.x
	while s<=c.LOGGING.w:
		for side in [-5.,5.]:
			var p := c.logging_point(s,side)
			lo=lo.min(p)
			hi=hi.max(p)
		s+=1.
	c.ruts=RutMap.new(Rect2(lo-Vector2.ONE*2.,hi-lo+Vector2.ONE*4.),.25)
	# Old lanes of the logging trucks: shallow on the dry stretches, deep and
	# water-filled in the bog. The wobble keeps them from looking ruled.
	s=c.LOGGING.x+3.
	while s<c.LOGGING.w-3.:
		var wob := .12*sin(s*.23)+.06*sin(s*.71)
		for side in [-.86,.86]:
			var p := c.logging_point(s,side+wob)
			var md := c.mud_depth(p.x,p.y)
			if md<=.01: continue
			c.ruts.press(p.x,p.y,.3,.05+md*.42,maxf(md,.06))
		s+=.3


## ---- Mud patch mesh (fills the cells AlpineLand left open) -----------------

func _corner(x: int,z: int,cache: Dictionary) -> Array:
	var key := Vector2i(x,z)
	if key in cache: return cache[key]
	var q := c.locate(Vector2(x,z))
	var y := c.elevation(q)
	var e := [y,c.logging_patch(q),Vector3.UP]
	cache[key]=e
	return e


func _normal(x: int,z: int) -> Vector3:
	var h := func(px: float,pz: float) -> float: return c.elevation(c.locate(Vector2(px,pz)))
	var dx := Vector3(2.,h.call(x+1.,z)-h.call(x-1.,z),0.)
	var dz := Vector3(0.,h.call(x,z+1.)-h.call(x,z-1.),2.)
	return dz.cross(dx).normalized()


func _mud_patch(ground: ShaderMaterial) -> void:
	var rect := c.ruts.rect
	var n := 2 if _phone else 4
	var cache := {}
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var index := {}
	for z in range(floori(rect.position.y),ceili(rect.end.y)):
		for x in range(floori(rect.position.x),ceili(rect.end.x)):
			var a: Array=_corner(x,z,cache)
			var b: Array=_corner(x+1,z,cache)
			var d: Array=_corner(x,z+1,cache)
			var e: Array=_corner(x+1,z+1,cache)
			if not (a[1] and b[1] and d[1] and e[1]): continue
			mud_cells+=1
			for k in [[a,x,z],[b,x+1,z],[d,x,z+1],[e,x+1,z+1]]:
				if k[0][2]==Vector3.UP: k[0][2]=_normal(k[1],k[2])
			var ids := []
			for j in n+1:
				var row := []
				for i in n+1:
					var key := Vector2i(x*n+i,z*n+j)
					if key in index:
						row.append(index[key])
						continue
					var u := float(i)/n
					var v := float(j)/n
					# Same split as AlpineLand: (x,z)-(x+1,z)-(x,z+1) and the rest.
					var y: float=a[0]+u*(b[0]-a[0])+v*(d[0]-a[0]) if u+v<=1. else \
						e[0]+(1.-u)*(d[0]-e[0])+(1.-v)*(b[0]-e[0])
					var nrm: Vector3=((a[2] as Vector3).lerp(b[2],u)).lerp((d[2] as Vector3).lerp(e[2],u),v).normalized()
					var px := x+u
					var pz := z+v
					var q := c.locate(Vector2(px,pz))
					var lane := q.x-c.logging_x(q.y)
					var rd := c.road_dist(q)
					var weight := (1.-smoothstep(2.4,3.,absf(lane)))*smoothstep(5.5,6.9,rd)
					var wet := clampf(c.mud_depth(px,pz)*4.,0.,1.)
					index[key]=verts.size()
					row.append(verts.size())
					verts.append(Vector3(px,y,pz))
					norms.append(nrm)
					uv.append(Vector2(lane,rd))
					uv2.append(Vector2(weight,wet))
				ids.append(row)
			for j in n:
				for i in n:
					idx.append_array([ids[j][i],ids[j][i+1],ids[j+1][i],ids[j][i+1],ids[j+1][i+1],ids[j+1][i]])
	if idx.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mud_mat=ShaderMaterial.new()
	mud_mat.shader=MUD_SHADER
	# Grass ring must match the ground exactly: copy its meadow colours.
	for p in ["meadow","meadow_dry","meadow_deep"]:
		var val: Variant=ground.get_shader_parameter(p) if ground else null
		if val==null and ground and ground.shader:
			val=RenderingServer.shader_get_parameter_default(ground.shader.get_rid(),p)
		if val!=null: mud_mat.set_shader_parameter(p,val)
	var r := c.ruts
	mud_mat.set_shader_parameter("ruts",r.texture)
	mud_mat.set_shader_parameter("rut_rect",Vector4(r.rect.position.x,r.rect.position.y,r.rect.size.x+r.cell,r.rect.size.y+r.cell))
	mud_mat.set_shader_parameter("rut_cell",r.cell)
	var mi := MeshInstance3D.new()
	mi.name="LoggingMud"
	mi.mesh=mesh
	mi.material_override=mud_mat
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin=1.
	add_child(mi)


## ---- Logging: log piles, stumps, a felled trunk --------------------------

## Horizontal log between a and b: bark sides, pale cut ends with a ring.
func _log(a: Vector3,b: Vector3,r: float,sides := 7) -> void:
	var ax := (b-a).normalized()
	var s1 := ax.cross(Vector3.UP).normalized()
	if s1.length()<.1: s1=Vector3.RIGHT
	var s2 := s1.cross(ax)
	var turn := rng.randf_range(0.,TAU)
	var ra: Array[Vector3]=[]
	var rb: Array[Vector3]=[]
	for k in sides:
		var t := turn+TAU*k/sides
		var o := (s1*cos(t)+s2*sin(t))*r*rng.randf_range(.92,1.06)
		ra.append(a+o)
		rb.append(b+o)
	var mid := (a+b)*.5
	var bark := Color(BARK).lightened(rng.randf_range(-.08,.08))
	for k in sides:
		var u := (k+1)%sides
		_quad(_world,ra[k],ra[u],rb[u],rb[k],bark.lightened(.05*sin(k*1.9)),mid)
	for end in [[a,ra],[b,rb]]:
		var centre: Vector3=end[0]
		var ring: Array=end[1]
		for k in sides:
			var u := (k+1)%sides
			var inner_a: Vector3=centre.lerp(ring[k],.62)
			var inner_b: Vector3=centre.lerp(ring[u],.62)
			_quad(_world,ring[k],ring[u],inner_b,inner_a,Color(CUT_RING),mid)
			_tri(_world,inner_a,inner_b,centre,Color(CUT).lightened(rng.randf_range(-.04,.04)),mid)


func _solid(centre: Vector3,shape: Shape3D,basis := Basis.IDENTITY) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	body.set_meta("impact_surface","wood")
	var cs := CollisionShape3D.new()
	cs.shape=shape
	body.add_child(cs)
	body.transform=Transform3D(basis,centre)
	add_child(body)
	return body


func _pile(s: float,side: float) -> void:
	var base := _track(s,side)
	var yaw := _track_yaw(s)
	var fwd := yaw*Vector3.FORWARD
	var right := yaw*Vector3.RIGHT
	var length := 5.2
	var r := .24
	var rows := [6,5,4]
	for row in rows.size():
		var count: int=rows[row]
		for k in count:
			var off := (k-(count-1)*.5)*r*2.02
			var jitter := rng.randf_range(-.25,.25)
			var centre := base+right*off+Vector3.UP*(r+row*r*1.72)
			_log(centre-fwd*(length*.5+jitter),centre+fwd*(length*.5-jitter),r*rng.randf_range(.9,1.08))
	# Two posts hold the stack on the track side.
	for e in [-1.,1.]:
		var post: Vector3 = base+fwd*e*1.6-right*signf(side)*(rows[0]*r+.1)
		_prism(_world,post+Vector3.DOWN*.3,.08,.07,1.9,5,Color(WOOD_DARK),Color(WOOD_DARK))
	var box := BoxShape3D.new()
	box.size=Vector3(rows[0]*r*2.1,rows.size()*r*1.72+.2,length)
	_solid(base+Vector3.UP*box.size.y*.5,box,yaw)


func _stump(p: Vector3,r: float,h: float) -> void:
	var top := Color(CUT).lightened(rng.randf_range(-.05,.05))
	_prism(_world,p+Vector3.DOWN*.15,r*1.15,r,h+.15,7,Color(BARK).lightened(rng.randf_range(-.06,.06)),top,rng.randf_range(0.,TAU))
	# Roots splaying out on the ground.
	for k in 4:
		var a := rng.randf_range(0.,TAU)
		var d := Vector3(cos(a),0,sin(a))
		_prism(_world,p+d*r*.9+Vector3.DOWN*.12,r*.32,r*.12,.22,4,Color(BARK),Color(BARK),a,d*r*.8)
	var cyl := CylinderShape3D.new()
	cyl.radius=r
	cyl.height=h+.3
	var body := _solid(p+Vector3.UP*(h*.5-.1),cyl)
	body.add_to_group("winch_anchor")
	body.set_meta("anchor_point",p+Vector3.UP*h*.7)
	anchors.append(body)


func _logging_props() -> void:
	_pile(273.,4.)
	_pile(318.,-4.)
	var s := c.LOGGING.y
	while s<c.LOGGING.z+6.:
		for side in [-1.,1.]:
			if rng.randf()<.55:
				var p := _track(s+rng.randf_range(-2.,2.),side*rng.randf_range(3.3,4.6))
				_stump(p,rng.randf_range(.26,.42),rng.randf_range(.35,.65))
		s+=rng.randf_range(5.,8.)
	# A felled trunk along the left verge before the bog, branches lopped.
	var a := _track(282.,-4.3)
	var b := _track(290.5,-4.7)
	_log(a+Vector3.UP*.3,b+Vector3.UP*.26,.3,8)
	var cyl := CylinderShape3D.new()
	cyl.radius=.3
	cyl.height=a.distance_to(b)
	var dir := (b-a).normalized()
	var basis := Basis(dir.cross(Vector3.UP).normalized(),dir,dir.cross(Vector3.UP).normalized().cross(dir)).orthonormalized()
	_solid((a+b)*.5+Vector3.UP*.28,cyl,basis)


## ---- Firs beside the track that hold a winch rope ------------------------

func _anchor_trees() -> void:
	var spots := [[259.,-5.6],[270.,-5.8],[280.,5.5],[291.,-5.6],[299.,5.7],[306.,-5.5],[314.,5.9],[326.,-5.7]]
	for spot in spots:
		var base := _track(spot[0],spot[1])
		var h := rng.randf_range(10.,13.5)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w := h*rng.randf_range(.72,.86)
		var xf := Transform3D(Basis(Vector3.UP,rng.randf_range(0.,TAU)).scaled(Vector3(w,h,w)),Vector3.DOWN*.2)
		if not _kit(st,"fir_a" if rng.randf()<.5 else "fir_b",xf):
			_prism(st,Vector3.DOWN*.2,h*.035,h*.025,h*.25,5,Color(WOOD_DARK),Color(WOOD_DARK))
			for k in 3:
				_prism(st,Vector3.UP*h*(.18+k*.24),h*(.3-k*.075),0.,h*(.42-k*.06),7,Color([PINE_DARK,PINE,PINE_SUN][k]),Color(PINE))
		var crown := MeshInstance3D.new()
		crown.mesh=st.commit()
		crown.material_override=paint()
		crown.visibility_range_end=170. if _phone else 260.
		var cyl := CylinderShape3D.new()
		cyl.radius=.32
		cyl.height=3.
		var body := _solid(base+Vector3.UP*1.3,cyl)
		body.name="AnchorFir"
		crown.position=Vector3.DOWN*1.3
		body.add_child(crown)
		body.add_to_group("winch_anchor")
		body.set_meta("anchor_point",base+Vector3.UP*.9)
		body.set_meta("crown",crown)
		# A sling of webbing around the trunk at hook height.
		_prism(_world,base+Vector3.UP*.8,.36,.36,.14,7,Color("#d9a23a"),Color("#d9a23a"))
		anchors.append(body)


## ---- Gela's UAZ «буханка», nose-deep in the bog --------------------------

func _gela() -> void:
	uaz=RallyVehicle.new()
	uaz.name="GelaUAZ"
	uaz.course=c
	uaz.tune=(load("res://src/proving/offroader.tres") as RallyTuning).duplicate() as RallyTuning
	uaz.tune.model_name="УАЗ Гелы"
	var s := c.BOG+3.
	var p := _track(s,1.25)
	var yaw := _track_yaw(s)
	uaz_home=p+Vector3.UP*(uaz.tune.ride_height()-.67-.12)
	uaz.transform=Transform3D(yaw*Basis(Vector3.RIGHT,-.07)*Basis(Vector3.FORWARD,.05),uaz_home)
	uaz.freeze=true
	uaz.freeze_mode=RigidBody3D.FREEZE_MODE_STATIC
	add_child(uaz)
	uaz.offroad=OffroadPhysics.new(uaz,c)
	uaz.offroad.neutral=true
	uaz.add_to_group("winch_anchor")
	uaz.set_meta("hook_bias",8.)
	uaz.add_child(_uaz_art())
	# Its wheels have churned deep holes.
	for k in 24:
		for side in [-.81,.81]:
			var q := c.logging_point(s-5.+k*.4,1.25+side)
			c.ruts.press(q.x,q.y,.32,.38,maxf(c.mud_depth(q.x,q.y),.2))


## The van as painted facets: a loaf body (lower box + tapered upper with a
## rounded roof), white roof, dark glass bands, bumpers, spare wheel, mud
## up to the windows on the lower half.
func _uaz_art() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 4.15
	var W := 1.92
	var base := -.42
	var body := Color(UAZ_BODY)
	var mud := Color("#6b5038")
	# Lower body (mud-caked), upper body, roof cap.
	_box(st,Vector3(0,base+.38,0),Vector3(W,.76,L),Basis.IDENTITY,mud.lerp(body,.35),Color(SHADOW))
	_box(st,Vector3(0,base+.97,0),Vector3(W-.02,.42,L-.06),Basis.IDENTITY,body)
	# Upper glass band and roof: a tapered prism-ish loaf, rounded at the ends.
	var y0 := base+1.18
	var y1 := base+1.62
	var y2 := base+1.86
	var rows := [[-L*.5+.06,.0],[-L*.5+.22,.12],[L*.5-.3,.12],[L*.5-.06,.0]]
	var prev: Array=[]
	for r in rows:
		var z: float=r[0]
		var inset: float=r[1]
		var ring := [Vector3(-W*.5+.02,y0,z),Vector3(-W*.5+.1,y1-inset*.5,z),Vector3(-W*.5+.38+inset,y2-inset,z),
			Vector3(W*.5-.38-inset,y2-inset,z),Vector3(W*.5-.1,y1-inset*.5,z),Vector3(W*.5-.02,y0,z)]
		if prev.size():
			for k in 5:
				var col := Color(UAZ_GLASS) if k in [0,4] else Color(UAZ_ROOF)
				_quad(st,prev[k],prev[k+1],ring[k+1],ring[k],col,Vector3(0,base+.9,0))
		prev=ring
	# Window pillars over the glass band.
	for z in [-1.55,-.6,.4,1.35]:
		for sx in [-1.,1.]:
			_box(st,Vector3(sx*(W*.5-.05),(y0+y1)*.5,z),Vector3(.05,y1-y0,.12),Basis.IDENTITY,body)
	# End caps of the roof loaf.
	for zf in [-1.,1.]:
		var z: float = zf*(L*.5-.06)
		_quad(st,Vector3(-W*.5+.02,y0,z),Vector3(W*.5-.02,y0,z),Vector3(W*.5-.38,y2,z),Vector3(-W*.5+.38,y2,z),
			Color(UAZ_GLASS) if zf<0. else body,Vector3(0,base+1.,0))
	# Bumpers, headlights, grille, spare wheel on the back door.
	for zf in [-1.,1.]:
		_box(st,Vector3(0,base+.2,zf*(L*.5+.06)),Vector3(W+.06,.16,.12),Basis.IDENTITY,Color(TYRE))
	for sx in [-1.,1.]:
		_box(st,Vector3(sx*.62,base+.72,-L*.5-.02),Vector3(.24,.24,.06),Basis.IDENTITY,Color("#f1e7c2"))
	_box(st,Vector3(0,base+.72,-L*.5-.02),Vector3(.7,.3,.05),Basis.IDENTITY,body.darkened(.25))
	_wheel(st,Vector3(.42,base+.98,L*.5+.12),.36,.22,Vector3.BACK)
	# Wheels sunk in the mud, roof rack with two planks.
	for sx in [-1.,1.]:
		for zf in [-1.,1.]:
			_wheel(st,Vector3(sx*.81,-.47,zf*1.275),.42,.3,Vector3.RIGHT)
	for sx in [-.5,.5]:
		_box(st,Vector3(sx,y2+.07,0),Vector3(.06,.08,L-.9),Basis.IDENTITY,Color(TYRE))
	for k in 2:
		_box(st,Vector3(-.15+k*.3,y2+.16,.1),Vector3(.22,.07,3.),Basis(Vector3.UP,.03*k),Color(WOOD))
	var mi := MeshInstance3D.new()
	mi.name="UazArt"
	mi.mesh=st.commit()
	mi.material_override=paint()
	return mi


func _wheel(st: SurfaceTool,centre: Vector3,r: float,width: float,axis: Vector3) -> void:
	var a := axis.normalized()
	var s1 := a.cross(Vector3.UP if absf(a.y)<.9 else Vector3.RIGHT).normalized()
	var s2 := a.cross(s1)
	var sides := 9
	var o: Array[Vector3]=[]
	for k in sides:
		var t := TAU*k/sides
		o.append((s1*cos(t)+s2*sin(t))*r)
	for k in sides:
		var u := (k+1)%sides
		_quad(st,centre+o[k]-a*width*.5,centre+o[u]-a*width*.5,centre+o[u]+a*width*.5,centre+o[k]+a*width*.5,Color(TYRE),centre)
		for e in [-1.,1.]:
			var face: Vector3 = centre+a*width*.5*e
			_tri(st,face+o[k],face+o[u],face,Color("#4a4a50") if k%3 else Color(TYRE),centre)


## ---- Touch: one rope button ----------------------------------------------

func _touch_button() -> void:
	_layer=CanvasLayer.new()
	_layer.layer=4
	add_child(_layer)
	_button=Button.new()
	_button.text="Трос"
	_button.focus_mode=Control.FOCUS_NONE
	_button.add_theme_font_size_override("font_size",28)
	_button.custom_minimum_size=Vector2(150,86)
	_button.anchor_left=1.
	_button.anchor_right=1.
	_button.anchor_top=.42
	_button.anchor_bottom=.42
	_button.offset_left=-176.
	_button.offset_right=-26.
	_button.visible=false
	_button.pressed.connect(func(): if winch: winch.toggle())
	_layer.add_child(_button)


## ---- Per frame -------------------------------------------------------------

func _game() -> Node:
	return get_tree().current_scene if is_inside_tree() else null


func _notice(text: String) -> void:
	var g := _game()
	if g and g.has_method("_notice"): g.call("_notice",text)


func _bind(car: RallyVehicle) -> void:
	player=car
	if winch: winch.queue_free()
	winch=null
	fx.car=null
	if car==null or car.offroad==null: return
	winch=Winch.new()
	winch.car=car
	winch.message.connect(_notice)
	add_child(winch)
	fx.car=car
	var art := car.get_node_or_null("CarArt") as Node3D
	if art: fx.attach_grime.call_deferred(art)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_L and winch:
		winch.toggle()
		get_viewport().set_input_as_handled()


func _physics_process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	# A side camera (photo, cutscene, QA) keeps the bound car: spray, hull foam and the winch go on.
	var car: RallyVehicle=cam.vehicle if cam is RallyDriveCamera else (player if is_instance_valid(player) else null)
	if car!=player or (car and winch==null and car.offroad): _bind(car)
	_spray(dt)
	if player==null or not is_instance_valid(player): return
	_cow_bump(dt)
	var at := player.global_position
	# Gela's van sleeps until the player is near (one more car is not free).
	var near := at.distance_to(uaz.global_position)<90.
	if uaz.freeze==near: uaz.freeze=not near
	if not uaz.freeze: uaz.drive(0.,0.,0.,false,false,false)
	if not gela_freed and Vector2(uaz.global_position.x-uaz_home.x,uaz.global_position.z-uaz_home.z).length()>4.5:
		gela_freed=true
		_notice("Гела: «Вытащил! Спасибо, генацвале — с меня чурчхела»")
	if winch==null: return
	var g := _game()
	var chapter: Variant=g.get("chapter") if g else null
	var gas := Input.get_action_strength(&"throttle")
	var slow := Input.get_action_strength(&"brake")
	if chapter!=null:
		gas=maxf(gas,float(chapter.get("throttle")))
		slow=maxf(slow,float(chapter.get("brake")))
	if winch.attached():
		# Gas (or handbrake: brake the car and let the drum pull) reels in.
		var hold := Input.is_action_pressed(&"handbrake")
		winch.reel=1. if gas>.1 or hold else (-1. if slow>.1 and player.forward_speed<.4 else 0.)
	# Hint once the car is plainly stuck in the mud with a tree in reach.
	var off := player.offroad
	var in_mud := off.wheel_mud[0]+off.wheel_mud[1]+off.wheel_mud[2]+off.wheel_mud[3]>0.
	_stuck=_stuck+dt if in_mud and gas>.3 and player.speed<1.2 and not winch.attached() else 0.
	_hint_wait=maxf(0.,_hint_wait-dt)
	if _stuck>2.5 and _hint_wait<=0. and _anchor_in_reach():
		_hint_wait=20.
		_notice("Засели? L — трос за дерево, газ или пробел — тянуть" if not _touch() else "Засели? «Трос» — за дерево, газ — тянуть")


func _anchor_in_reach() -> bool:
	if winch==null: return false
	var h := winch.hook_point()
	for a in anchors+[uaz]:
		var p: Vector3=a.get_meta("anchor_point",a.global_position)
		if h.distance_to(p)<Winch.REACH: return true
	return false


func _touch() -> bool:
	var g := _game()
	var ui: Variant=g.get("alpine_ui") if g else null
	return ui!=null and bool(ui.get("touch"))


func _process(dt: float) -> void:
	if c and c.ruts: c.ruts.flush(dt)
	if c and c.crush: c.crush.flush(dt)
	_crop_car()
	_sound()
	_clock+=dt
	if water_mat:
		water_mat.set_shader_parameter("clock",_clock)
		water_mat.set_shader_parameter("rings",water_rings)
		_hull_foam()
	if _button:
		_button.visible=_touch() and player!=null and winch!=null and (winch.attached() or _anchor_in_reach())
		_button.text="Отцепить" if winch and winch.attached() else "Трос"


## ---- River (step 4): current, riffles, rings, the old deep ford ----------

## Foam round the car body while it wades (shader: car_at, car_k).
var hull_wade := 0.
func _hull_foam() -> void:
	var car := player
	var k := 0.
	if car and car.offroad:
		var w := car.offroad.wheel_water
		k=clampf(maxf(maxf(w[0],w[1]),maxf(w[2],w[3]))/.25,0.,1.)
	hull_wade=lerpf(hull_wade,k,.15)
	if car==null or car.offroad==null or (hull_wade<.01 and k==0.):
		water_mat.set_shader_parameter("car_k",Vector4(2.2,.95,0.,0.))
		return
	var f := -car.global_basis.z
	var f2 := Vector2(f.x,f.z).normalized()
	var half := Vector2(car.tune.body_size.z*.5+.3,car.tune.body_size.x*.5+.05)  # art overhangs the collision box
	water_mat.set_shader_parameter("car_at",Vector4(car.global_position.x,car.global_position.z,f2.x,f2.y))
	water_mat.set_shader_parameter("car_k",Vector4(half.x,half.y,hull_wade,car.linear_velocity.length()))

## Swap the shared lake/river material to the Mestia water shader, keeping the
## colours MestiaLook.water set.
func _water(lake: ShaderMaterial) -> void:
	if lake==null or "--no-river-fx" in OS.get_cmdline_user_args(): return  # A/B perf switch
	var keep := {}
	for n in ["shallow","deep","wave_speed","wave_scale","foam_amount","current"]:
		var v: Variant=lake.get_shader_parameter(n)
		if v!=null: keep[n]=v
	lake.shader=WATER_SHADER
	for n in keep: lake.set_shader_parameter(n,keep[n])
	MestiaLook.water(lake)  # the Mestia palette (cool ultramarine)
	lake.set_shader_parameter("river_s",c.RIVER)
	lake.set_shader_parameter("deep_ford",c.DEEP_FORD)
	lake.set_shader_parameter("river_w",c.RIVER_W)
	water_mat=lake
	for i in 16: water_rings.append(Vector4.ZERO)


## A ring pushed out on the water (ProvingFx calls this: bow wave, splashes).
func ring(p: Vector3,strength: float) -> void:
	if water_mat==null: return
	water_rings[_ring_cursor]=Vector4(p.x,strength,p.z,_clock)
	_ring_cursor=(_ring_cursor+1)%water_rings.size()
	rings_made+=1


## Point in the `locate` frame (lateral = x offset from the road centre).
func _qat(s: float,lateral: float) -> Vector3:
	var p := c.point(s)+Vector2(lateral,0.)
	return Vector3(p.x,c.height_at(p.x,p.y),p.y)


## The old ford downstream: striped depth poles on both banks, a warning
## board, and boulders breaking the current along its edges.
func _old_ford() -> void:
	var R := c.RIVER
	var x := c.DEEP_FORD
	for bank in [-1.,1.]:
		# Find the water's edge on this bank.
		var s := R
		while absf(s-R)<c.RIVER_W+14. and c.bank(c.locate(Vector2(_qat(s,x).x,_qat(s,x).z)))<.6: s+=bank*.5
		for side in [-2.4,2.4]:
			var foot := _qat(s+bank*.6,x+side)
			_prism(_world,foot+Vector3.DOWN*.4,.07,.06,2.6,6,Color("#f2efe6"),Color("#f2efe6"))
			for k in 4:
				_prism(_world,foot+Vector3.UP*(.15+k*.55),.075,.075,.25,6,Color("#c0473a"),Color("#c0473a"))
	# Board on the near bank, facing the road.
	var sp := R
	while c.bank(c.locate(Vector2(_qat(sp,x+6.).x,_qat(sp,x+6.).z)))<1.5 and sp>R-c.RIVER_W-20.: sp-=.5
	var at := _qat(sp-1.,x+6.)
	ford_sign=at
	_box(_world,at+Vector3.UP*1.1,Vector3(.12,2.2,.12),Basis.IDENTITY,Color(WOOD_DARK))
	var b := Basis(Vector3.UP,-.5)
	_box(_world,at+Vector3.UP*1.85,Vector3(1.9,.62,.08),b,Color("#f2efe6"))
	_box(_world,at+Vector3.UP*1.85+b*Vector3(0,0,.012),Vector3(1.78,.5,.08),b,Color("#c0473a"))
	for face in [1.,-1.]:
		var t := Label3D.new()
		t.text="СТАРЫЙ БРОД\nглубоко!"
		t.font_size=36
		t.pixel_size=.0058
		t.outline_size=0
		t.modulate=Color("#fbf6ea")
		t.shaded=true
		t.double_sided=false
		t.position=at+Vector3.UP*1.85+b*Vector3(0,0,.06*face)
		t.basis=b*Basis(Vector3.UP,0. if face>0. else PI)
		add_child(t)
	# Boulders along both edges of the old crossing; the current foams round them.
	var span := 2.*c.RIVER_W
	for k in 22:
		var s := R-c.RIVER_W+k*span/21.+rng.randf_range(-.3,.3)
		var side := (1. if k%2 else -1.)*rng.randf_range(5.,6.8)
		var p := _qat(s,x+side)
		var r := rng.randf_range(.3,.55)
		var wl := c.water_level(p.x,p.z)
		if wl==-INF or wl-p.y<.1:
			_boulder(_world,p+Vector3.DOWN*.25,r,Color(STONE_DARK).lightened(rng.randf_range(-.06,.05)))
			continue
		# In the water the marker stones stand proud of it: foam only where a stone breaks the surface.
		r = rng.randf_range(.4,.6)
		_boulder(_world,Vector3(p.x,wl-r*.4,p.z),r,Color(STONE_DARK).lightened(rng.randf_range(-.06,.05)))
		stones.append(Vector4(p.x,p.z,r*.85,0.))
	# Boulders breaking the surface along the river, away from both crossings.
	for k in 34:
		var lat := rng.randf_range(-60.,70.)
		if absf(lat)<9. or absf(lat-x)<8.: continue
		var s := R+rng.randf_range(-c.RIVER_W*.7,c.RIVER_W*.7)-5.*sin(lat*.045)-2.*sin(lat*.13)
		var p := _qat(s,lat)
		if c.water_depth(p.x,p.z)<.15: continue
		var r := rng.randf_range(.35,.7)
		_boulder(_world,Vector3(p.x,c.water_level(p.x,p.z)-r*.45,p.z),r,Color(STONE_DARK).lightened(rng.randf_range(-.06,.05)))
		stones.append(Vector4(p.x,p.z,r*.8,0.))
	stones.resize(40)
	if water_mat: water_mat.set_shader_parameter("stones",stones)


## ---- Sound of the wild (river step): wading, mud, the river, the winch ----

func _loop(n: String,stream: String,unit: float) -> AudioStreamPlayer3D:
	if _loops.has(n): return _loops[n]
	var p := AudioStreamPlayer3D.new()
	p.stream=ProvingAudio.wav(stream,true)
	p.unit_size=unit
	p.max_db=3.
	p.volume_db=-80.
	p.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(p)
	p.play()
	_loops[n]=p
	return p


func _snd(n: String,stream: String,vol: float,pitch: float,at: Vector3,unit := 12.) -> void:
	var p := _loop(n,stream,unit)
	p.global_position=at
	p.volume_db=-80. if vol<=.001 or _muted() else linear_to_db(vol)
	p.pitch_scale=clampf(pitch,.05,4.)


func _muted() -> bool:
	if _drive_audio==null:
		var n: Node=self
		while n and n.get("_audio")==null: n=n.get_parent()
		if n: _drive_audio=n.get("_audio")
	return _drive_audio!=null and bool(_drive_audio.get("muted"))


func _sound() -> void:
	var car := player
	if car==null or car.offroad==null or not is_inside_tree(): return
	var off := car.offroad
	var water := 0.
	var mud := 0.
	for i in 4:
		var w: RallyVehicle.WheelContact=car.wheels[i]
		var slip := absf(w.roll*car.tune.wheel_radius-car.forward_speed)
		if off.wheel_water[i]>.03:
			water+=clampf(car.speed/6.+slip*.1,0.,1.2)*.25*clampf(off.wheel_water[i]*3.,.3,1.)
		if w.grounded and off.wheel_mud[i]>.02:
			mud+=(clampf(car.speed/8.,0.,1.)+w.spin)*.25
	if off.submerged>.05: water=maxf(water,clampf(car.speed/5.,.25,1.))
	wade_level=water
	_snd("wade","water_loop",water*1.1,.8+car.speed*.04,car.global_position)
	_snd("mud","mud_loop",mud,.85+car.speed*.03,car.global_position)
	# The river itself: a source on the water nearest the car, louder by the riffles.
	var q := c.locate(Vector2(car.global_position.x,car.global_position.z))
	var centre := c.RIVER-5.*sin(q.x*.045)-2.*sin(q.x*.13)
	var src := c.point(clampf(q.y,centre-c.RIVER_W+2.,centre+c.RIVER_W-2.))+Vector2(q.x,0.)
	_snd("river","water_loop",.55,.62,Vector3(src.x,.3,src.y),9.)
	var reeling := winch!=null and winch.attached() and winch.reel!=0.
	_snd("winch","winch_loop",.7 if reeling else 0.,.9+absf(winch.tension if winch else 0.)*.00002,car.global_position)


## Spray fans off the front wheels when driving through water at speed: the
## Truckful-style white wedge either side of the bonnet.
var fans_emitted := 0
var _chaff_credit := 0.
## QA: straw bits thrown out of the crops.
var chaff := 0
var _fan_credit := 0.

func _spray(dt: float) -> void:
	var car := player
	if car==null or car.offroad==null: return
	var off := car.offroad
	var b := car.global_basis
	var fwd := -b.z
	var any := false
	for i in 2:
		var w: RallyVehicle.WheelContact=car.wheels[i]
		var depth := off.wheel_water[i]
		if depth<.08 or car.speed<2.5: continue
		any=true
		var side := signf(car.mounts[i].x)
		_fan_credit+=car.speed*minf(depth,.6)*22.*dt
		while _fan_credit>=1.:
			_fan_credit-=1.
			var a := rng.randf_range(.25,1.25)
			var out := (b.x*side*sin(a)+fwd*cos(a)).normalized()
			var v := out*rng.randf_range(1.5,2.+car.speed*.35)+Vector3.UP*rng.randf_range(1.4,2.2+car.speed*.25)+car.linear_velocity*.5
			fx.drop(w.point+Vector3.UP*depth+b.x*side*.25,v,rng.randf_range(.04,.09),Color(.95,.98,1.,.9),1.1)
			fans_emitted+=1
			# Every few drops a big faint blob: together they read as the sheet of spray.
			if fans_emitted%3==0:
				fx.drop(w.point+Vector3.UP*(depth+.1)+b.x*side*.4,v*.55+Vector3.UP*.4,rng.randf_range(.2,.34),Color(.95,.99,1.,.32),.55)
	if not any: _fan_credit=0.
	# Crops: freshly flattened stalks throw straw and husk off the bumper.
	if off.crop_fresh>0. and car.speed>1.5:
		_chaff_credit+=off.crop_fresh*.35
		while _chaff_credit>=1.:
			_chaff_credit-=1.
			var at := car.global_position+fwd*car.tune.body_size.z*.5+b.x*rng.randf_range(-.9,.9)+Vector3.UP*rng.randf_range(.2,.7)
			var v := Vector3(rng.randf_range(-1.2,1.2),rng.randf_range(1.5,3.2),rng.randf_range(-1.2,1.2))+car.linear_velocity*.45
			var col := Color("#e2c977") if rng.randf()<.7 else Color("#a8b860")
			fx._chunk(at,v,rng.randf_range(.04,.08),col,2.2,true)
			chaff+=1
	else: _chaff_credit=0.


## ---- Field (step 5): field track, washboard, bale kicker, crops, cows ------

const CROP_SHADER := preload("res://shaders/proving_crop.gdshader")
var crop_mats: Array[ShaderMaterial]=[]
var crop_count := 0
var kicker: StaticBody3D
## QA: cow bumps felt by the car.
var cow_bumps := 0
var _herd_node: Node
var _bumped := {}


## Lateral of the field track and a world point on it.
func _fpt(s: float,side := 0.) -> Vector3:
	return _qat(s,c.field_x(s)+side)


## The worn track: two dirt wheel lanes with a grass hump, painted on the
## stubble 4 cm above the ground (the ripples and whoops are in the terrain).
func _field_track() -> void:
	var lanes := [[-1.2,-.45],[.45,1.2]]
	var col := Color(ROAD).lightened(.12)
	var s := c.FIELD_TRACK.x
	while s<c.FIELD_TRACK.w:
		var s1 := minf(s+1.,c.FIELD_TRACK.w)
		if c.road_dist(Vector2(c.field_x(s),s))>6.4 and c.road_dist(Vector2(c.field_x(s1),s1))>6.4:
			for l in lanes:
				var a := _fpt(s,l[0])+Vector3.UP*.04
				var b := _fpt(s,l[1])+Vector3.UP*.04
				var d := _fpt(s1,l[1])+Vector3.UP*.04
				var e := _fpt(s1,l[0])+Vector3.UP*.04
				var k := col.lightened(.04*sin(s*1.3)) if c.WASHBOARD.x>s or s>c.WASHBOARD.y else col.darkened(.07*(.5+.5*sin(s*TAU/3.)))
				_quad(_world,a,e,d,b,k,a+Vector3.DOWN)  # Godot: clockwise faces front
		s=s1
	_kicker()


## A kicker of square bales with two planks on the field track: one hit at
## speed throws the car (and whatever is on its roof) a good few metres.
func _kicker() -> void:
	var s := c.KICKER
	var at := _fpt(s)
	var ahead := _fpt(s+1.)-_fpt(s-1.)
	ahead.y=0.
	var b := Basis.looking_at(ahead.normalized(),Vector3.UP)
	var rise := .95
	var run := 4.2
	var top := .9
	var half := 1.4
	kicker=StaticBody3D.new()
	kicker.name="BaleKicker"
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for x in [-half,half]:
		pts.append_array([Vector3(x,-.3,run*.5),Vector3(x,0.,run*.5),Vector3(x,rise,-run*.5),
			Vector3(x,rise,-run*.5-top),Vector3(x,-.3,-run*.5-top)])
	shape.points=pts
	var cs := CollisionShape3D.new()
	cs.shape=shape
	kicker.add_child(cs)
	kicker.transform=Transform3D(b,at)
	add_child(kicker)
	var straw := Color(STRAW)
	# Square bales: two layers at the top, one under the middle of the planks.
	for x in [-.95,0.,.95]:
		for layer in 2:
			var cen := at+b*Vector3(x,.24+layer*.47,-run*.5-top*.5+.05)
			_box(_world,cen,Vector3(.92,.46,1.05),b,straw.lightened(.05*sin(x*3.+layer)),Color(STRAW_DARK))
		_box(_world,at+b*Vector3(x,.24,-run*.5+1.25),Vector3(.92,.46,1.05),b,straw.darkened(.04),Color(STRAW_DARK))
		# Twine bands.
		_box(_world,at+b*Vector3(x,.48,-run*.5-top*.5+.05),Vector3(.94,.95,.04),b,Color(STRAW_DARK))
	# Two planks for the wheels, slope from the ground to the bale top.
	var slope := Basis(b.x,atan2(rise,run))
	for x in [-.78,.78]:
		var mid := at+b*Vector3(x,rise*.5+.04,0.)
		_box(_world,mid,Vector3(.62,.07,sqrt(run*run+rise*rise)+.1),slope*b,Color(WOOD).lightened(.08),Color(WOOD_DARK))
		_box(_world,at+b*Vector3(x,rise+.04,-run*.5-top*.5),Vector3(.62,.07,top+.1),b,Color(WOOD).lightened(.08),Color(WOOD_DARK))
	# A painted arrow board beside it.
	var post := at+b*Vector3(half+.9,0.,1.)
	_prism(_world,post,.06,.05,1.3,4,Color(WOOD_DARK),Color(WOOD_DARK))
	_box(_world,post+Vector3.UP*1.15,Vector3(.08,.38,.7),b,Color("#c0473a"))
	_box(_world,post+Vector3.UP*1.15+b.x*.045,Vector3(.02,.1,.46),b,Color("#f2efe6"))


## Wheat and corn right of the field track that the car flattens for good.
func _crops() -> void:
	var lo := Vector2(INF,INF)
	var hi := -lo
	for s in range(int(c.WHEAT.x),int(c.CORN.y)+1,4):
		for x in [c.CROP_X.x,c.CROP_X.y]:
			var p := _qat(s,x)
			lo=Vector2(minf(lo.x,p.x),minf(lo.y,p.z))
			hi=Vector2(maxf(hi.x,p.x),maxf(hi.y,p.z))
	c.crush=CrushMap.new(Rect2(lo-Vector2(2,2),hi-lo+Vector2(4,4)),.4)
	var pf := ProvingField.new()
	var wheat := pf._wheat_mesh()
	var corn := pf._corn_mesh()
	pf.free()
	var dens := .6 if _phone else 1.
	_crop_floor()
	_crop_block(c.WHEAT,wheat,_crop_mat(1.,1.,Color("#c49a3c"),Color("#f4de88"),Color("#86703c")),2.4*dens)
	_crop_block(c.CORN,corn,_crop_mat(2.3,1.25,Color("#5c8c2e"),Color("#b9d366"),Color("#7a7038")),.75*dens)


func _crop_mat(h: float,stiff: float,base: Color,tip: Color,crushed: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader=CROP_SHADER
	m.set_shader_parameter("crush",c.crush.texture)
	m.set_shader_parameter("crush_rect",Vector4(c.crush.rect.position.x,c.crush.rect.position.y,
		c.crush.rect.size.x+c.crush.cell,c.crush.rect.size.y+c.crush.cell))
	m.set_shader_parameter("height",h)
	m.set_shader_parameter("stiffness",stiff)
	m.set_shader_parameter("springback",0.)
	m.set_shader_parameter("base_col",base)
	m.set_shader_parameter("tip_col",tip)
	m.set_shader_parameter("crushed_col",crushed)
	crop_mats.append(m)
	return m


func _crop_block(span: Vector2,mesh: Mesh,mat: ShaderMaterial,per_m2: float) -> void:
	var w := c.CROP_X.y-c.CROP_X.x
	var s := span.x
	while s<span.y:
		var s1 := minf(s+12.,span.y)
		var count := int((s1-s)*w*per_m2)
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=count
		for i in count:
			# Rows along the station with a little jitter: a sown field, not a meadow.
			var lat := c.CROP_X.x+rng.randf()*w
			var st := rng.randf_range(s,s1)
			var p := _qat(st,lat)
			var k := rng.randf_range(.85,1.15)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(k,k*rng.randf_range(.88,1.12),k))
			mm.set_instance_transform(i,Transform3D(basis,p+Vector3.DOWN*.03))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh=mm
		mi.material_override=mat
		mi.visibility_range_end=70. if _phone else 120.
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _phone else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.extra_cull_margin=3.
		add_child(mi)
		crop_count+=count
		s=s1


func _crop_car() -> void:
	if crop_mats.is_empty() or player==null or not is_instance_valid(player): return
	var car := player
	var fwd := -car.global_basis.z
	for m in crop_mats:
		m.set_shader_parameter("car_pos",car.global_position)
		m.set_shader_parameter("car_fwd",fwd)
		m.set_shader_parameter("car_vel",car.linear_velocity)
		m.set_shader_parameter("car_half",Vector2(car.tune.body_size.x*.5,car.tune.body_size.z*.5))
		m.set_shader_parameter("time_s",_clock)


## Cows are heavy: hitting one is a soft, heavy shove for the car (the herd
## itself makes the cow stumble aside). Sheep are too light to notice.
func _cow_bump(dt: float) -> void:
	if _herd_node==null:
		for n in get_parent().get_children():
			if n!=self and n is MestiaLook and (n as MestiaLook)._herd: _herd_node=(n as MestiaLook)._herd
		if _herd_node==null: return
	for k in _bumped.keys():
		_bumped[k]-=dt
		if _bumped[k]<=0.: _bumped.erase(k)
	var car := player
	var xf := car.global_transform
	var half := Vector2(car.tune.body_size.x*.5+.45,car.tune.body_size.z*.5+.55)
	for b in _herd_node._beasts:
		if b.sheep or b.air>0.: continue
		var l: Vector3=xf.affine_inverse()*(b.pos as Vector3)
		if absf(l.x)>half.x or absf(l.z)>half.y or absf(l.y)>1.6: continue
		var key := "%s%d" % [b.model,b.i]
		if _bumped.has(key): continue
		_bumped[key]=1.2
		var v := car.linear_velocity
		var to := Vector3(b.pos.x-xf.origin.x,0.,b.pos.z-xf.origin.z).normalized()
		var closing := maxf(v.dot(to),0.)
		if closing<.5: continue
		# Momentum shared with a ~450 kg cow, softened (it gives way).
		var dv := minf(closing*450./(car.mass+450.)*.8,5.)
		car.apply_central_impulse(-to*dv*car.mass)
		car.apply_torque_impulse(Vector3.UP*signf(l.x)*-dv*car.mass*.35)
		cow_bumps+=1
		ProvingAudioBus.play("bump_stop",xf.origin,clampf(closing/8.,.35,1.))


## Soil and stalk bases under the crops; flattened straw shows in it (crush map).
func _crop_floor() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for span in [c.WHEAT,c.CORN]:
		var col := Color("#9a7a30") if span==c.WHEAT else Color("#5d6a28")
		var s: float=span.x
		while s<span.y:
			var s1 := minf(s+1.,span.y)
			var x := c.CROP_X.x
			while x<c.CROP_X.y:
				var x1 := minf(x+1.,c.CROP_X.y)
				var a := _qat(s,x)+Vector3.UP*.03
				var b := _qat(s,x1)+Vector3.UP*.03
				var d := _qat(s1,x1)+Vector3.UP*.03
				var e := _qat(s1,x)+Vector3.UP*.03
				st.set_color(col)
				st.set_normal(Vector3.UP)
				for v in [a,e,d,a,d,b]: st.add_vertex(v)
				x=x1
			s=s1
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name="CropFloor"
	mi.mesh=st.commit()
	var m := ShaderMaterial.new()
	m.shader=preload("res://shaders/mestia_cropfloor.gdshader")
	m.set_shader_parameter("crush",c.crush.texture)
	m.set_shader_parameter("crush_rect",Vector4(c.crush.rect.position.x,c.crush.rect.position.y,
		c.crush.rect.size.x+c.crush.cell,c.crush.rect.size.y+c.crush.cell))
	mi.material_override=m
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
