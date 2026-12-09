class_name GomisLand
extends MestiaLook
## Gomis Mta scenery and ground (docs/plans/2026-12-09-gomis-track.md).
## Terrain mesh + heightmap collision from the bake (src/gomis_route.gd), edge
## posts, chevrons, brake boards, landmarks 1–7, obstacles О1–О5, the summit
## village with the lit warehouse, a forest on the slopes, the cloud sea below
## the road and far ranges beyond the massif. Reuses MestiaLook's painted
## primitives and kit models, so it reads as the same world.

const CH := 48
var g: GomisRoute
var hf := PackedFloat32Array()
var attr := PackedFloat32Array()
var ground_mat: ShaderMaterial
var _r3 := Vector3.RIGHT
var _f3 := Vector3.FORWARD

const POST := "#efe6d6"
const POST_RED := "#c2463a"
const CHEVRON := "#f0c03a"
const BARREL := "#c23a2e"
const LAMP := "#ffcf7a"


func build_gomis(track: AlpineCourse) -> void:
	c=track
	g=c.gomis
	rng.seed=20261211
	_mrng.seed=20261212
	_r3=Vector3(g.right.x,0.,g.right.y)
	_f3=Vector3(g.fwd.x,0.,g.fwd.y)
	_heights()
	_ground()
	_collision()
	for st in [_world,_grass,_far]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_posts()
	_signs()
	_landmarks()
	_obstacles()
	_village()
	_crags()
	_woods()
	_ranges()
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
		add_child(node)
	_cloud_sea()


# --- frames -------------------------------------------------------------------

## World point of a local (x, y) with the ground height, plus `up`.
func lw(l: Vector2,up := 0.) -> Vector3:
	var w := g.to_world(l)
	return Vector3(w.x,g.height(w)+up,w.y)


## Local point at station s (local) and lateral offset (right +).
func lroad(s: float,off := 0.) -> Vector2:
	var h := deg_to_rad(g.H[g._index(s)])
	return g.local_point(s)+Vector2(sin(h),-cos(h))*off


func at(s: float,off := 0.,up := 0.) -> Vector3:
	return lw(lroad(s,off),up)


## Basis whose -Z looks along the local heading h (degrees).
func yaw_h(h: float) -> Basis:
	var r := deg_to_rad(h)
	var d := g.right*cos(r)+g.fwd*sin(r)
	return Basis(Vector3.UP,atan2(-d.x,-d.y))


func yaw_s(s: float) -> Basis:
	return yaw_h(g.H[g._index(s)])


# --- ground ---------------------------------------------------------------------

func _heights() -> void:
	hf.resize(g.nx*g.ny)
	for i in g.ny:
		var blend := g.y0+i*g.step<GomisRoute.BLEND
		for j in g.nx:
			var k := i*g.nx+j
			hf[k]=g.vertex_height(i,j) if blend else g.base+g.hgt[k]
	attr=FileAccess.get_file_as_bytes(GomisRoute.DIR+"attr.bin").to_float32_array()


func _vtx(i: int,j: int) -> Vector3:
	var w := g.to_world(Vector2(g.x0+j*g.step,g.y0+i*g.step))
	return Vector3(w.x,hf[i*g.nx+j],w.y)


func _ground() -> void:
	ground_mat=ShaderMaterial.new()
	ground_mat.shader=preload("res://shaders/gomis_ground.gdshader")
	ground_mat.set_shader_parameter("seam",g.seam)
	var phone := RenderingServer.get_current_rendering_method()=="gl_compatibility"
	for ci in range(0,g.ny-1,CH):
		for cj in range(0,g.nx-1,CH):
			var near := _chunk_mesh(ci,cj,1)
			var far := _chunk_mesh(ci,cj,4)
			var a := MeshInstance3D.new()
			a.mesh=near
			a.material_override=ground_mat
			a.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			a.visibility_range_end=(150. if phone else 230.)
			a.visibility_range_end_margin=10.
			add_child(a)
			var b := MeshInstance3D.new()
			b.mesh=far
			b.material_override=ground_mat
			b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.visibility_range_begin=(150. if phone else 230.)
			b.visibility_range_begin_margin=10.
			add_child(b)


func _chunk_mesh(ci: int,cj: int,stride: int) -> ArrayMesh:
	var i1 := mini(ci+CH,g.ny-1)
	var j1 := mini(cj+CH,g.nx-1)
	var rows: Array[int]=[]
	var cols: Array[int]=[]
	for i in range(ci,i1+1,stride): rows.append(i)
	if rows[-1]!=i1: rows.append(i1)
	for j in range(cj,j1+1,stride): cols.append(j)
	if cols[-1]!=j1: cols.append(j1)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var nx := g.nx
	var Y: Dictionary=g.yard
	var yc := Vector2(Y.x,Y.y)
	for i in rows:
		for j in cols:
			var k := i*nx+j
			v.append(_vtx(i,j))
			var hx := hf[k+(1 if j<nx-1 else 0)]-hf[k-(1 if j>0 else 0)]
			var hy := hf[k+(nx if i<g.ny-1 else 0)]-hf[k-(nx if i>0 else 0)]
			n.append((Vector3.UP*2.*g.step-_r3*hx-_f3*hy).normalized())
			var lat := attr[k*3]
			var half := attr[k*3+1]
			var s := g.seam+g.S[g.near[k]]
			uv.append(Vector2(lat,s))
			uv2.append(Vector2(half,attr[k*3+2]))
			var sf := g.surf[k]
			var l := Vector2(g.x0+j*g.step,g.y0+i*g.step)
			var yard := 1.-smoothstep(float(Y.r)-3.,float(Y.r)+1.,l.distance_to(yc))
			col.append(Color(yard,float(sf==6),float(sf==1),float(sf==3 and absf(lat)<half+.5)))
	var w := cols.size()
	for r in rows.size()-1:
		for q in w-1:
			var a := r*w+q
			var b := a+w
			idx.append_array([a,b,a+1,a+1,b,b+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_COLOR]=col
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


## Heightmap collision in the local frame: x = right, z = back (−forward).
func _collision() -> void:
	var data := PackedFloat32Array()
	data.resize(g.nx*g.ny)
	for r in g.ny:
		var i := g.ny-1-r
		for j in g.nx:
			data[r*g.nx+j]=hf[i*g.nx+j]/g.step
	var shape := HeightMapShape3D.new()
	shape.map_width=g.nx
	shape.map_depth=g.ny
	shape.map_data=data
	var body := StaticBody3D.new()
	body.name="GomisGround"
	body.collision_layer=1
	body.collision_mask=0
	var cs := CollisionShape3D.new()
	cs.shape=shape
	body.add_child(cs)
	var centre := g.to_world(Vector2(g.x0+(g.nx-1)*.5*g.step,g.y0+(g.ny-1)*.5*g.step))
	body.transform=Transform3D(Basis(_r3,Vector3.UP,-_f3).scaled_local(Vector3.ONE*g.step),Vector3(centre.x,0.,centre.y))
	add_child(body)


# --- road furniture -----------------------------------------------------------

## White posts with a red band on the drop side wherever the slope falls away.
func _posts() -> void:
	var s := 300.
	while s<g.total-30.:
		var hw := g.half_width(s)
		for side in [-1.,1.]:
			var p := at(s,side*(hw+.7))
			var drop := g.road_height(s)-lw(lroad(s,side*(hw+4.))).y
			if drop>2.2:
				_post(p)
		s+=9.


func _post(p: Vector3) -> void:
	_prism(_world,p+Vector3.DOWN*.3,.11,.09,1.25,5,Color(POST),Color(POST))
	_prism(_world,p+Vector3.UP*.72,.115,.11,.2,5,Color(POST_RED),Color(POST_RED))


## Chevron boards on the outside of each hairpin, brake boards at 35/22/10 m.
func _signs() -> void:
	for hp in g.hairpins:
		var s0: float=hp.s_in
		var s1: float=hp.s_out
		var outer: float=-1. if hp.dir=="R" else 1.
		var n := 5
		for k in n:
			var s := lerpf(s0+3.,s1-3.,float(k)/(n-1))
			var hw := g.half_width(s)
			var p := at(s,outer*(hw+1.6))
			p.y=maxf(p.y,g.road_height(s))
			var b := yaw_s(s)
			_board(p,b,Vector2(1.,.7),Color(CHEVRON),true,outer)
		for d: float in [35.,22.,10.]:
			var s := s0-d
			var p := at(s,g.half_width(s)+1.4)
			p.y=maxf(p.y,g.road_height(s))
			_board(p,yaw_s(s),Vector2(.55,.9),Color(POST),false,0.,int(d/10.))
	var gate_s: float=g.spans["village gate"][0]-30.
	_board(at(gate_s,g.half_width(gate_s)+1.4),yaw_s(gate_s),Vector2(.8,.8),Color(CHEVRON),false,0.,0)


## A board on a post facing the driver; chevron arrows or brake stripes.
func _board(p: Vector3,b: Basis,size: Vector2,col: Color,chevron: bool,outer: float,stripes := 0) -> void:
	var face := b*Basis(Vector3.UP,PI)
	_prism(_world,p+Vector3.DOWN*.3,.07,.06,1.35+size.y*.5,4,Color(WOOD_DARK),Color(WOOD_DARK))
	var c0 := p+Vector3.UP*(1.2+size.y*.5)
	_box(_world,c0,Vector3(size.x,size.y,.06),face,col)
	var front := face*Vector3(0,0,-.04)
	if chevron:
		for k in 2:
			var x := (k-.5)*size.x*.42*-outer
			for sgn in [-1.,1.]:
				var tilt := face*Basis(Vector3.FORWARD,sgn*.75*outer)
				_box(_world,c0+front+face*Vector3(x,sgn*size.y*.17,0),Vector3(.1,size.y*.42,.03),tilt,Color(SHADOW))
	else:
		for k in stripes:
			_box(_world,c0+front+face*Vector3(0,size.y*(.3-k*.28),0),Vector3(size.x*.85,.1,.03),face,Color(POST_RED))


# --- landmarks ------------------------------------------------------------------

func _mark(prefix: String) -> Dictionary:
	for m in g.marks:
		if String(m.label).begins_with(prefix): return m
	return {}


func _mpos(m: Dictionary,up := 0.) -> Vector3:
	return lw(Vector2(m.x,m.y),up)


func _landmarks() -> void:
	# 1 Start: a lean-to with crates.
	var m := _mark("1 ")
	var p := _mpos(m)
	var b := yaw_h(m.h)
	for x in [-2.,2.]:
		for z in [-1.4,1.4]:
			_prism(_world,p+b*Vector3(x,-.2,z),.12,.1,2.7-z*.25,5,Color(WOOD_DARK),Color(WOOD_DARK))
	_box(_world,p+b*Vector3(0,2.65,0),Vector3(5.,.16,3.6),b*Basis(Vector3.RIGHT,.12),Color(SLATE))
	for k in 4:
		var q := p+b*Vector3(-1.4+k*.9,.35+(.6 if k==1 else 0.),rng.randf_range(-.6,.6))
		_box(_world,q,Vector3(.75,.7,.75),b*Basis(Vector3.UP,rng.randf_range(-.3,.3)),Color(STRAW).darkened(.15))
	RallyArt.solid_box(self,p+Vector3.UP*.6,Vector3(4.4,1.2,3.)).basis=b
	# 2 Red barrel.
	m=_mark("2 ")
	p=_mpos(m)
	_prism(_world,p+Vector3.DOWN*.1,.42,.42,1.1,8,Color(BARREL),Color(BARREL).darkened(.2))
	RallyArt.solid_box(self,p+Vector3.UP*.5,Vector3(.8,1.,.8))
	# 3 Lone pine on the outcrop.
	m=_mark("3 ")
	p=_mpos(m)
	_boulder(_world,p,3.2,Color(STONE_DARK))
	_fir(p+Vector3.UP*1.6,15.)
	# 4 Shepherd's stone hut.
	m=_mark("4 ")
	p=_mpos(m)
	b=yaw_h(m.h)
	_box(_world,p+Vector3.UP*1.,Vector3(5.,2.8,4.),b,Color(STONE))
	for side in [-1,1]:
		_box(_world,p+b*Vector3(0,2.75,side*1.05),Vector3(5.6,.2,2.5),b*Basis(Vector3.RIGHT,side*.38),Color(SLATE))
	_box(_world,p+b*Vector3(0,.9,2.02),Vector3(.9,1.6,.08),b,Color(SHADOW))
	RallyArt.solid_box(self,p+Vector3.UP*1.4,Vector3(5.,2.8,4.)).basis=b
	for k in 9:
		var a := TAU*k/9.
		_box(_world,p+b*Vector3(cos(a)*6.5,.35,4.+sin(a)*3.5),Vector3(1.1,.7,.7),b*Basis(Vector3.UP,a),Color(STONE_DARK))
	# 6 Rock tooth above the clouds.
	m=_mark("6 ")
	p=_mpos(m,-2.)
	for k in 3:
		var o := Vector3(rng.randf_range(-2.,2.),0,rng.randf_range(-2.,2.))
		_prism(_world,p+o,3.4-k*.8,.3,16.-k*3.,6,Color(STONE_DARK).lightened(k*.05),Color(STONE),rng.randf()*TAU,Vector3(.8,0,.4))
	RallyArt.solid_box(self,p+Vector3.UP*6.,Vector3(5.,12.,5.))
	# 7 Wind pump on the ridge.
	m=_mark("7 ")
	p=_mpos(m)
	for k in 4:
		var a := TAU*k/4.+.785
		_prism(_world,p+Vector3(cos(a)*1.3,-.2,sin(a)*1.3),.09,.07,9.,4,Color(WOOD_DARK),Color(WOOD_DARK),0.,Vector3(-cos(a)*1.,0,-sin(a)*1.))
	var hub := p+Vector3.UP*9.2
	var face := yaw_h(m.h+90.)
	for k in 8:
		var bl := face*Basis(Vector3.FORWARD,TAU*k/8.)
		_box(_world,hub+bl*Vector3(0,1.15,0)+face*Vector3(0,0,-.3),Vector3(.42,2.1,.05),bl,Color(POST))
	_box(_world,hub+face*Vector3(0,0,.9),Vector3(.08,.9,1.6),face,Color(POST_RED))
	RallyArt.solid_box(self,p+Vector3.UP*2.,Vector3(2.4,4.,2.4))


# --- obstacles --------------------------------------------------------------------

func _obstacles() -> void:
	# О1 puddle: mud ground is baked; a glossy water skin on top.
	var m := _mark("О1")
	var s0: float=m.s
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 16:
		var a := s0-8.+k
		for t in [[a,.0],[a,2.9],[a+1.,2.9],[a,.0],[a+1.,2.9],[a+1.,.0]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(at(t[0],t[1]+.05*sin(t[0]),.02))
	var puddle := MeshInstance3D.new()
	puddle.mesh=st.commit()
	var wm := StandardMaterial3D.new()
	wm.albedo_color=Color(.32,.36,.40,.72)
	wm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness=.08
	wm.metallic_specular=.8
	puddle.material_override=wm
	add_child(puddle)
	# О2 log bridge over the stream gully (no rails), 4.4 m wide.
	m=_mark("О2")
	var sb: float=m.s
	var top := g.road_height(sb)
	var b := yaw_s(sb)
	var mid := at(sb)
	mid.y=top
	var deck := StaticBody3D.new()
	deck.collision_layer=1
	deck.collision_mask=0
	deck.transform=Transform3D(b,mid+Vector3.DOWN*.2)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=Vector3(4.4,.4,14.)
	cs.shape=box
	deck.add_child(cs)
	add_child(deck)
	for k in 28:
		var z := -6.75+k*.5
		_box(_world,mid+b*Vector3(0,-.08,z),Vector3(4.4,.16,.46),b,Color(WOOD).lightened(rng.randf_range(-.06,.06)))
	for x in [-1.8,1.8]:
		_box(_world,mid+b*Vector3(x,-.35,0),Vector3(.45,.4,14.4),b,Color(WOOD_DARK))
		for z in [-6.6,6.6]:
			_prism(_world,mid+b*Vector3(x,-3.,z),.25,.22,2.8,6,Color(WOOD_DARK),Color(WOOD_DARK))
	# Creek water in the gully bed.
	for side in [-1.,1.]:
		for k in 6:
			var q := mid+b*Vector3(side*(3.+k*5.),0,0)
			q.y=g.height(Vector2(q.x,q.z))+.1
			_boulder(_world,q+b*Vector3(0,0,rng.randf_range(-2.,2.)),rng.randf_range(.5,1.1),Color(STONE_DARK))
	# О3 rockfall on the right: boulders leave 4 m on the cliff side.
	m=_mark("О3")
	var sr: float=m.s
	for k in 7:
		var s := sr-7.+k*2.2+rng.randf_range(-.5,.5)
		var r := rng.randf_range(.55,1.1)
		var off := g.half_width(s)-r*.6+rng.randf_range(-.3,.4)
		var p := at(s,off)
		_boulder(_world,p+Vector3.DOWN*r*.25,r,Color(STONE).darkened(rng.randf_range(0.,.15)))
		var body := StaticBody3D.new()
		body.collision_layer=4
		body.collision_mask=0
		body.set_meta("impact_surface","wall")
		body.position=p+Vector3.UP*r*.25
		var sh := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius=r*.85
		sh.shape=sp
		body.add_child(sh)
		add_child(body)
	# scree fan up the slope
	for k in 30:
		var s := sr+rng.randf_range(-10.,10.)
		var p := at(s,g.half_width(s)+rng.randf_range(1.,12.))
		_boulder(_world,p,rng.randf_range(.25,.7),Color(STONE_DARK))
	# О5 village gate: 5.4 m clear, beam at 4.4 m.
	m=_mark("О5")
	var sg: float=m.s
	b=yaw_s(sg)
	for side in [-1.,1.]:
		var p := at(sg,side*3.)
		_prism(_world,p+Vector3.DOWN*.3,.28,.24,5.,6,Color(WOOD_DARK),Color(WOOD_DARK))
		RallyArt.solid_box(self,p+Vector3.UP*2.2,Vector3(.5,4.4,.5))
	var beam := at(sg)
	beam.y=g.road_height(sg)+4.6
	_box(_world,beam,Vector3(7.,.4,.4),b,Color(WOOD))
	_box(_world,beam+Vector3.UP*.5,Vector3(2.4,.6,.08),b,Color(CARPET))


# --- the summit village ------------------------------------------------------------

func _yl(a: float,lat: float) -> Vector2:
	var Y: Dictionary=g.yard
	var h := deg_to_rad(float(Y.h))
	return Vector2(Y.x,Y.y)+Vector2(cos(h),sin(h))*a+Vector2(sin(h),-cos(h))*lat


func _village() -> void:
	var Y: Dictionary=g.yard
	var b := yaw_h(Y.h)
	# Island of the roundabout: low stone ring, a tree.
	var isl := lw(_yl(Y.island[0],Y.island[1]))
	var ir: float=Y.island_r
	for k in 14:
		var a := TAU*k/14.
		_box(_world,isl+Vector3(cos(a)*ir,.25,sin(a)*ir),Vector3(ir*.5,.55,.55),Basis(Vector3.UP,-a+PI*.5),Color(STONE).lightened(rng.randf_range(-.05,.05)))
	_birch(isl,7.)
	var body := StaticBody3D.new()
	body.collision_layer=4
	body.collision_mask=0
	body.set_meta("impact_surface","wall")
	body.position=isl+Vector3.UP*.5
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius=ir
	cyl.height=1.2
	cs.shape=cyl
	body.add_child(cs)
	add_child(body)
	# Unloading zone: frame on the ground and four glowing bollards.
	var z: Array=Y.zone
	var zc := lw(_yl(z[0],z[1]),.03)
	for side in [-1.,1.]:
		_box(_world,zc+b*Vector3(side*z[3]*.5,0,0),Vector3(.25,.06,z[2]),b,Color(CHEVRON))
		_box(_world,zc+b*Vector3(0,0,side*z[2]*.5),Vector3(z[3],.06,.25),b,Color(CHEVRON))
	var glow := RallyArt.luminous(Color(LAMP),2.2)
	for sx in [-1.,1.]:
		for sz in [-1.,1.]:
			var q := zc+b*Vector3(sx*(z[3]*.5+.6),0,sz*z[2]*.5)
			_prism(_world,q,.14,.12,2.,6,Color(WOOD_DARK),Color(WOOD_DARK))
			var cap := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius=.2
			sm.height=.4
			cap.mesh=sm
			cap.material_override=glow
			cap.position=q+Vector3.UP*2.2
			add_child(cap)
	# The warehouse: stone ground floor, timber gable, a lit doorway facing the zone.
	var wh: Array=Y.warehouse
	var wc := lw(_yl(wh[0],wh[1]))
	var wb := b*Basis(Vector3.UP,PI*.5)
	var W: float=wh[2]
	var D: float=wh[3]
	_box(_world,wc+Vector3.UP*2.,Vector3(D,5.,W),wb,Color(STONE))
	_box(_world,wc+Vector3.UP*5.6,Vector3(D*.96,2.2,W*.96),wb,Color(WOOD))
	for side in [-1,1]:
		_box(_world,wc+wb*Vector3(0,7.4,side*W*.26),Vector3(D*1.08,.25,W*.6),wb*Basis(Vector3.RIGHT,side*.42),Color(SLATE))
	RallyArt.solid_box(self,wc+Vector3.UP*2.5,Vector3(D,5.,W)).basis=wb
	var door := wc+b*Vector3(0,1.9,W*.5+.05)
	var lit := MeshInstance3D.new()
	var qm := BoxMesh.new()
	qm.size=Vector3(4.2,3.6,.1)
	lit.mesh=qm
	lit.material_override=RallyArt.luminous(Color(LAMP),1.6)
	lit.transform=Transform3D(b,door)
	add_child(lit)
	var lamp := OmniLight3D.new()
	lamp.light_color=Color(LAMP)
	lamp.light_energy=2.4
	lamp.omni_range=16.
	lamp.position=door+b*Vector3(0,1.2,2.)
	add_child(lamp)
	_box(_world,door+b*Vector3(0,2.3,.6),Vector3(5.,.2,1.6),b,Color(WOOD_DARK))
	# Houses around the plaza and a stone tower.
	for k in 7:
		var a := deg_to_rad(float(Y.h))+PI*.35+k*.62
		var l := Vector2(Y.x,Y.y)+Vector2(cos(a),sin(a))*(float(Y.r)+9.+rng.randf_range(0.,5.))
		var p := lw(l)
		if absf(wrapf(a-deg_to_rad(float(Y.h)+180.),-PI,PI))<.5: continue
		_house(p,-a+PI*.5,rng.randf_range(7.,9.),rng.randf_range(5.5,7.))
	var tw := lw(_yl(-6.,-22.))
	_tower(tw,22.)
	RallyArt.solid_box(self,tw+Vector3.UP*8.,Vector3(4.,16.,4.))


# --- crags ------------------------------------------------------------------------

## Faceted rock horns above the village in the style of the Mestia ranges:
## jittered rings narrowing to a leaning tip, flat faces lit by the low sun
## (warm rock on the sun side, violet in shade), a few satellite spires.
func _crags() -> void:
	for pk in g.peaks:
		var foot := lw(Vector2(pk.x,pk.y))
		var base_y: float=g.base+float(pk.base)
		var top_y: float=g.base+float(pk.top)
		var h := top_y-base_y
		var c0 := Vector3(foot.x,base_y,foot.z)
		_horn(c0,h,h*.55,_mrng.randf_range(0.,TAU))
		for k in 2:
			var a := _mrng.randf_range(0.,TAU)
			var o := Vector3(cos(a),0,sin(a))*h*_mrng.randf_range(.3,.45)
			var hh := h*_mrng.randf_range(.4,.55)
			var q := c0+o
			q.y=minf(c0.y,g.height(Vector2(q.x,q.z)))-2.
			_horn(q,hh+(c0.y-q.y),hh*.6,a)


func _horn(c0: Vector3,h: float,r: float,turn: float) -> void:
	# A pyramid from a foot ring lying on the slope up to a leaning tip; the
	# rings in between are lerped foot -> tip and kicked outwards so the faces
	# break into crags instead of a smooth cone.
	var n := 9
	var lean := Vector3(_mrng.randf_range(-.12,.12),0,_mrng.randf_range(-.12,.12))*h
	var tip := c0+Vector3.UP*h+lean
	var foot: Array[Vector3]=[]
	for k in n:
		var a: float=turn+TAU*k/n+_mrng.randf_range(-.18,.18)
		var v := c0+Vector3(cos(a),0,sin(a))*r*_mrng.randf_range(.8,1.15)
		v.y=g.height(Vector2(v.x,v.z))-3.
		foot.append(v)
	var rings: Array=[foot]
	for t in [.3,.55,.78]:
		var ring: Array[Vector3]=[]
		for k in n:
			var v: Vector3=foot[k].lerp(tip,t)
			var out := Vector3(v.x-tip.x,0,v.z-tip.z)
			v+=out*_mrng.randf_range(-.08,.22)+Vector3.UP*_mrng.randf_range(-.04,.04)*h
			ring.append(v)
		rings.append(ring)
	var mid := c0+Vector3.UP*h*.35+lean*.35
	var pts := PackedVector3Array()
	for i in rings.size():
		for k in n:
			var u := (k+1)%n
			var a: Vector3=rings[i][k]
			var b: Vector3=rings[i][u]
			pts.append(a)
			if i<rings.size()-1:
				var d: Vector3=rings[i+1][u]
				var e: Vector3=rings[i+1][k]
				_crag_tri(a,b,d,mid)
				_crag_tri(a,d,e,mid)
			else:
				_crag_tri(a,b,tip,mid)
	pts.append(tip)
	var body := StaticBody3D.new()
	body.collision_layer=4
	body.collision_mask=0
	body.set_meta("impact_surface","wall")
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points=pts
	cs.shape=sh
	body.add_child(cs)
	add_child(body)


func _crag_tri(a: Vector3,b: Vector3,d: Vector3,inside: Vector3) -> void:
	var nn := (b-a).cross(d-a).normalized()
	if nn.dot((a+b+d)/3.-inside)<0.: nn=-nn
	var lit := clampf(nn.dot(SUN_TO)*1.25+.2,0.,1.)
	var rock := Color("#857c8c").lightened(_mrng.randf_range(-.05,.05))
	lit=floor(lit*3.)/2.
	var col := Color("#3e4378").lerp(rock.darkened(.15),.35).lerp(rock.lerp(Color("#d2a882"),.35),clampf(lit,0.,1.))
	if nn.y>.45 and _mrng.randf()<.5: col=col.lerp(Color(PINE).lightened(.1),.6)  # grassy ledge
	# Godot treats clockwise triangles as front faces: wind them so the outside shows.
	if (b-a).cross(d-a).dot(nn)>0.: _tri(_world,a,d,b,col,inside)
	else: _tri(_world,a,b,d,col,inside)


# --- vegetation -----------------------------------------------------------------

func _woods() -> void:
	var Y: Dictionary=g.yard
	var yc := Vector2(Y.x,Y.y)
	var step := 7.5
	var x := g.x0+4.
	while x<g.x0+(g.nx-2)*g.step:
		var y := 6.
		while y<g.y0+(g.ny-2)*g.step:
			var l := Vector2(x+rng.randf_range(-3.,3.),y+rng.randf_range(-3.,3.))
			y+=step
			var k := g._cell(l)
			var half := attr[k*3+1]
			var lat := absf(attr[k*3])
			var slope := attr[k*3+2]
			var h := g.base+g.hgt[k]
			if _cloudy(l,g.base+g.clouds+2.,0.) or slope>.95 or lat<half+4. or l.distance_to(yc)<float(Y.r)+8.: continue
			var dense := sin(l.x*.021+1.)*cos(l.y*.017)+.35*sin(l.x*.07+l.y*.05)
			var p := lw(l)
			if dense>.25 and rng.randf()<.75:
				_fir(p,rng.randf_range(7.,13.))
			elif rng.randf()<.08:
				_boulder(_world,p,rng.randf_range(.6,1.6),Color(STONE_DARK).lightened(rng.randf_range(0.,.1)))
			elif rng.randf()<.07:
				_bush(p,rng.randf_range(.8,1.4))
		x+=step


# --- far scenery ---------------------------------------------------------------------

## A cloud sea below the road (concept: the massif rises out of a warm,
## dense cloud layer). A pale floor to the horizon and overlapping rounded
## puffs lit by the low sun: warm crowns, lilac bellies, two sizes.
func _cloud_sea() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lvl := g.base+g.clouds
	var cx := g.x0+g.nx*g.step*.5
	var cy := g.y0+g.ny*g.step*.5
	var floor_c := Color("#ece2ea")
	# Floor: 50 m cells wherever the ground sinks under the layer, never on the
	# Mestia side or the meadow lead-in, never on the road (it climbs through a gap).
	var cell := 50.
	var R := 2600.
	var gx := cx-R
	while gx<cx+R:
		var gy := cy-R
		while gy<cy+R:
			var ok := true
			for o in [Vector2(0,0),Vector2(cell,0),Vector2(0,cell),Vector2(cell,cell),Vector2(cell*.5,cell*.5)]:
				if not _cloudy(Vector2(gx,gy)+o,lvl,6.): ok=false
			if ok and Vector2(gx+cell*.5,gy+cell*.5).distance_to(Vector2(cx,cy))<R:
				var q: Array=[]
				for o in [Vector2(0,0),Vector2(cell,0),Vector2(cell,cell),Vector2(0,cell)]:
					var w := g.to_world(Vector2(gx,gy)+o)
					q.append(Vector3(w.x,lvl-2.5,w.y))
				for e in [0,2,1,0,3,2]:
					st.set_color(floor_c)
					st.set_normal(Vector3.UP)
					st.add_vertex(q[e])
			gy+=cell
		gx+=cell
	var spacing := 30.
	var x := cx-1100.
	while x<cx+1100.:
		var y := cy-1100.
		while y<cy+1100.:
			var l := Vector2(x,y)+Vector2(_mrng.randf_range(-12.,12.),_mrng.randf_range(-12.,12.))
			y+=spacing
			var d := l.distance_to(Vector2(cx,cy))
			if d>1100. or not _cloudy(l,lvl,12.): continue
			var w := g.to_world(l)
			var big := _mrng.randf_range(16.,32.)*lerpf(1.,1.6,clampf((d-500.)/600.,0.,1.))
			_dome(st,Vector3(w.x,lvl-3.,w.y),big,_mrng.randf_range(.32,.45))
			if _mrng.randf()<.55:
				var o := Vector3(_mrng.randf_range(-.4,.4),0,_mrng.randf_range(-.4,.4))*big
				_dome(st,Vector3(w.x,lvl+big*.12,w.y)+o,big*_mrng.randf_range(.45,.65),_mrng.randf_range(.45,.6))
		x+=spacing
	# Wisps drifting over the road where it climbs through the layer.
	for s in range(int(g.spans["start straight"][0]),int(g.total),6):
		var zr := g.road_height(s)
		if absf(zr-lvl)>7. or _mrng.randf()<.35: continue
		var side := -1. if _mrng.randf()<.5 else 1.
		var p := at(s,side*(g.half_width(s)+_mrng.randf_range(4.,9.)))
		p.y=lvl-1.
		_dome(st,p,_mrng.randf_range(5.,9.),.5)
	var node := MeshInstance3D.new()
	node.mesh=st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo=true
	node.material_override=m
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Clouds may stand here: beyond the meadow lead-in, off the road, and only
## where the ground lies under the layer.
func _cloudy(l: Vector2,lvl: float,clear: float) -> bool:
	if l.y<g.spans["foot"][0]: return false
	var inside := l.x>g.x0 and l.x<g.x0+(g.nx-1)*g.step and l.y>g.y0 and l.y<g.y0+(g.ny-1)*g.step
	if not inside: return true
	var k := g._cell(l)
	if absf(attr[k*3])<attr[k*3+1]+clear: return false
	return g.base+g.hgt[k]<lvl-1.


## Half-dome puff; colour from the low sun: warm crown, lilac belly.
func _dome(st: SurfaceTool,c0: Vector3,r: float,squash: float) -> void:
	var top := Color("#fff3e2")
	var warm := Color("#ffd9b8")
	var low := Color("#b8b2dc")
	var seg := 9
	var rings := 3
	var tw := _mrng.randf_range(0.,TAU)
	for i in rings:
		var t0 := PI*.5*i/rings
		var t1 := PI*.5*(i+1)/rings
		for j in seg:
			var a0 := tw+TAU*j/seg
			var a1 := tw+TAU*(j+1)/seg
			var pts := []
			for q in [[t0,a0],[t0,a1],[t1,a1],[t1,a0]]:
				var dir := Vector3(cos(q[0])*cos(q[1]),sin(q[0]),cos(q[0])*sin(q[1]))
				var p := c0+Vector3(dir.x*r,dir.y*r*squash,dir.z*r)
				var lit := clampf(dir.dot(SUN_TO)*.8+.35,0.,1.)
				var col := low.lerp(top,clampf(sin(q[0])*.6+lit*.55,0.,1.))
				col=col.lerp(warm,lit*lit*.45)
				pts.append([p,col])
			for tri in [[0,1,2],[0,2,3]]:
				for e in tri:
					st.set_color(pts[e][1])
					st.set_normal(Vector3.UP)
					st.add_vertex(pts[e][0])


## Two ridges of faceted peaks beyond the massif (the Mestia ring is cut there).
func _ranges() -> void:
	var cx := g.x0+g.nx*g.step*.5
	var cy := g.y0+g.ny*g.step*.5
	var centre := lw(Vector2(cx,cy))
	centre.y=-30.
	var layers := [[1250.,280.,420.,"#9a90a8",260.,44,false],[1750.,420.,640.,"#aeb0cc",360.,40,false]]
	for L in layers:
		var count: int=L[5]
		var rows: Array=[[],[],[],[],[]]
		for k in count:
			var a := TAU*(k+_mrng.randf_range(-.35,.35))/count
			var dl := Vector2(cos(a),sin(a))
			var d3 := _r3*dl.x+_f3*dl.y
			var side := Vector3(-d3.z,0,d3.x)
			var r: float=L[0]*_mrng.randf_range(.94,1.06)
			var h: float=_mrng.randf_range(L[1],L[2]) if k%3!=1 else _mrng.randf_range(L[1]*.4,L[1]*.7)
			rows[0].append(centre+d3*(r-90.))
			rows[1].append(centre+d3*(r-45.)+Vector3.UP*h*_mrng.randf_range(.35,.55)+side*_mrng.randf_range(-20.,20.))
			rows[2].append(centre+d3*(r-16.)+Vector3.UP*h*_mrng.randf_range(.72,.84)+side*_mrng.randf_range(-10.,10.))
			rows[3].append(centre+d3*r+Vector3.UP*h+side*_mrng.randf_range(-14.,14.))
			rows[4].append(centre+d3*(r+100.))
		for k in count:
			var u := (k+1)%count
			# Keep only the half beyond the seam: behind it the Mestia ring stands.
			var mid_l := g.to_local(Vector2(rows[3][k].x,rows[3][k].z))
			if mid_l.y<-60.: continue
			for row in 4:
				var p0: Vector3=rows[row][k]
				var p1: Vector3=rows[row][u]
				var q0: Vector3=rows[row+1][k]
				var q1: Vector3=rows[row+1][u]
				for t in [[p0,p1,q1],[p0,q1,q0]]:
					_mtri_keep(t[0],t[1],t[2],L,centre,row)


## Like MestiaLook._mtri but never cut (these peaks are ours).
func _mtri_keep(a: Vector3,b: Vector3,d: Vector3,L: Array,centre: Vector3,row: int) -> void:
	var n := (b-a).cross(d-a).normalized()
	if n.dot((a+b+d)/3.-centre)<0.: n=-n
	var lit := clampf(n.dot(SUN_TO)*1.3+.15,0.,1.)
	var top: float=maxf(a.y,maxf(b.y,d.y))-centre.y
	var avg: float=(a.y+b.y+d.y)/3.-centre.y
	var col: Color
	var snowline: float=L[4]
	if row>=2 and top>snowline and (avg>snowline*.92 or row==3) and _mrng.randf()>.12:
		col=Color("#c6d3ee").lerp(Color("#f8f5ee"),lit)
	else:
		var rock := Color(L[3]).lightened(_mrng.randf_range(-.04,.04))
		col=rock.darkened(.12).lerp(Color("#8e94bf"),.32).lerp(rock.lightened(.1),lit)
	_tri(_far,a,b,d,col,centre)
