class_name AlpineVillage
extends Node3D
## One MultiMesh per silhouette. Visible lintels and collision boxes share transforms.
const OAK := "#704638"
const IVORY := "#e7d5b7"
const ORANGE := "#ff8121"
const PINE := "#385949"
const SNOW := "#e1eef6"
const STONE := "#c6b99f"
const ROOF := "#ad563d"
const ARCH := 2.91
var c: AlpineCourse
var rng := RandomNumberGenerator.new()
var pieces := [[],[],[],[]]
var gondola: Node3D
var cable: Vector3
var tow := 0.


func _at(s: float,x: float,branch := false) -> Vector3:
	var p := c.road(s,x,branch)
	return Vector3(p.x,c.height_at(p.x,p.y),p.y)


func _piece(p: Vector3,sz: Vector3,col: String,kind := 0,basis := Basis.IDENTITY,solid := false) -> void:
	pieces[kind].append([Transform3D(basis.scaled_local(sz),p),Color(col).srgb_to_linear()])
	if solid: RallyArt.solid_box(self,p,sz).basis=basis


func _stick(a: Vector3,b: Vector3,width: float,color: String) -> void:
	var line := b-a
	var up := Vector3.UP if absf(line.normalized().y)<.98 else Vector3.FORWARD
	_piece((a+b)*.5,Vector3(width,width,line.length()),color,0,Basis.looking_at(line,up))


func _flush() -> void:
	var m := RallyArt.material(Color.WHITE)
	m.vertex_color_use_as_albedo=true
	for kind in pieces.size():
		var parts: Array=pieces[kind]
		if parts.is_empty(): continue
		var mesh: PrimitiveMesh
		if kind==0: mesh=BoxMesh.new()
		else:
			var shape := CylinderMesh.new()
			shape.height=1.
			shape.bottom_radius=.5
			shape.top_radius=[.5,.022,.5,.29][kind]
			shape.radial_segments=7 if kind!=2 else 12
			shape.rings=0
			mesh=shape
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		batch.mesh=mesh
		batch.instance_count=parts.size()
		for i in parts.size():
			batch.set_instance_transform(i,parts[i][0])
			batch.set_instance_color(i,parts[i][1])
		var node := MultiMeshInstance3D.new()
		node.material_override=m
		node.multimesh=batch
		add_child(node)
	pieces.clear()


func _sign(pos: Vector3,title: String,turn := 0.,sz := .012) -> void:
	var tag := Label3D.new()
	tag.text=title
	tag.font_size=45
	tag.outline_size=10
	tag.outline_modulate=Color("#222c33")
	tag.modulate=Color("#fff1c7")
	tag.position=pos
	tag.rotation.y=turn
	tag.pixel_size=sz
	add_child(tag)


func _pine(p: Vector3,h: float,snow: bool) -> void:
	_piece(p+Vector3.UP*h*.21,Vector3(.30,h*.53,.30),OAK,2,Basis.IDENTITY,h>5. and c.road_dist(c.locate(Vector2(p.x,p.z)))<13.)
	for j in 3:
		var w := h*(.44-.073*j)
		var mid := p+Vector3.UP*h*(.42+j*.185)
		_piece(mid,Vector3(w,h*.46,w),["#214939",PINE,"#477359"][j],1)
		if snow: _piece(mid+Vector3.UP*h*.065,Vector3(w*.88,h*.37,w*.88),SNOW,1)


func _house(p: Vector3,turn: float,levels: int,label := "",snow := false) -> void:
	var ax:=Basis(Vector3.UP,turn)
	var h:=2.93*levels
	var tint: String=[IVORY,"#f2dea8","#ddab81"][rng.randi_range(0,2)]
	var shutter: String=[PINE,"#934334","#44676a"][rng.randi_range(0,2)]
	_piece(p+Vector3.UP*(h*.5-.6),Vector3(8.6,h+1.2,7.1),tint,0,ax,true)
	_piece(p+Vector3.UP*.11,Vector3(8.84,.58,7.27),STONE,0,ax)
	for side in [-1,1]:
		var tilt := ax*Basis(Vector3.FORWARD,side*.437)
		_piece(p+ax*Vector3(2.5*side,h+.99,0),Vector3(5.63,.35,8.44),ROOF,0,tilt)
		if snow: _piece(p+ax*Vector3(2.5*side,h+1.21,0),Vector3(5.69,.24,8.55),SNOW,0,tilt)
		for j in 5:
			_piece(p+ax*Vector3((j+.5)*.86*side,h+(.86-.18*j),0),Vector3(.87,maxf(.2,1.8-j*.36),7.05),OAK,0,ax)
	_piece(p+ax*Vector3(2.3,h+2.,-1.8),Vector3(.67,2.12,.78),STONE,0,ax)
	_piece(p+ax*Vector3(2.3,h+3.12,-1.8),Vector3(.88,.22,.98),ROOF,0,ax)
	for j in levels:
		var y:=1.55+j*2.91
		_piece(p+ax*Vector3(0,y+1.25,0),Vector3(8.85,.18,7.3),OAK,0,ax)
		for face in [0.,PI*.5,-PI*.5,PI]:
			var b := ax*Basis(Vector3.UP,face)
			var edge := 3.58 if absf(sin(face))<.1 else 4.33
			for x in [-2.36,0.,2.36]:
				if x==0. and j==0 and face==0.:
					_piece(p+b*Vector3(0,1.24,edge),Vector3(1.47,2.5,.13),OAK,0,b)
					continue
				_piece(p+b*Vector3(x,y,edge),Vector3(1.,1.36,.12),"#ffcb68" if snow else "#384f58",0,b)
				_piece(p+b*Vector3(x,y,edge+.08),Vector3(.059,1.39,.04),IVORY,0,b)
				_piece(p+b*Vector3(x,y+.14,edge+.09),Vector3(1.04,.051,.04),IVORY,0,b)
				for signum in [-1,1]:
					_piece(p+b*Vector3(x+.72*signum,y,edge+.04),Vector3(.39,1.43,.14),shutter,0,b)
				_piece(p+b*Vector3(x,y-.75,edge+.11),Vector3(1.34,.14,.42),OAK,0,b)
		if j>0:
			for dy in [-1.37,-.54]:
				_piece(p+ax*Vector3(0,y+dy,4.04),Vector3(8.63,.15,1.26 if dy< -1. else .14),OAK,0,ax)
			for i in 32:
				_piece(p+ax*Vector3(i*.26-4.,y-.92,4.51),Vector3(.135,.85,.14),OAK,0,ax)
	if label!="":
		_piece(p+ax*Vector3(0,3.49,4.7),Vector3(7.6,.93,.2),PINE,0,ax)
		_sign(p+ax*Vector3(0,3.5,4.84),label,turn,.012)


func _tower(p: Vector3) -> void:
	_piece(p+Vector3.UP*9.,Vector3(5.4,19.,5.4),IVORY,0,Basis.IDENTITY,true)
	for y in [4.,13.,18.8]: _piece(p+Vector3.UP*y,Vector3(5.9,.46,5.9),STONE)
	_piece(p+Vector3.UP*22.1,Vector3(8.9,7.,8.9),ROOF,1)
	_piece(p+Vector3.UP*25.9,Vector3(.28,1.9,.28),"#d7a449",2)
	for j in 4:
		var ax := Basis(Vector3.UP,j*PI*.5)
		var f := p+ax*Vector3(0,15.92,2.75)
		_piece(f,Vector3(3.86,.26,3.86),OAK,2,ax*Basis(Vector3.RIGHT,PI*.5))
		_piece(f+ax.z*.14,Vector3(3.44,.10,3.44),"#ffedbc",2,ax*Basis(Vector3.RIGHT,PI*.5))
		for k in 12:
			var line := ax*Basis(Vector3.BACK,k*TAU/12.)
			_piece(f+ax.z*.22+line.y*1.4,Vector3(.10,.28,.055),OAK,0,line)
		_stick(f+ax.z*.23,f+ax*Vector3(1.,.56,.23),.12,OAK)
		_stick(f+ax.z*.23,f+ax*Vector3(-.7,.77,.23),.14,OAK)


func _peaks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 54:
		var ang := TAU*j/54.
		var centre := Vector3(cos(ang)*316.,-12.,sin(ang)*472.-232.)
		var peak := centre+Vector3(rng.randf_range(-38.,38.),rng.randf_range(72.,147.),rng.randf_range(-30.,30.))
		var ring: Array[Vector3]=[]
		var ice: Array[Vector3]=[]
		for k in 11:
			var v:=Vector3(cos(k*TAU/11.),0,sin(k*TAU/11.))
			var foot:=centre+v*rng.randf_range(85.,166.)
			ring.append(foot)
			ice.append(foot.lerp(peak,rng.randf_range(.54,.84))+v*6.)
		for k in 11:
			var u:=(k+1)%11
			var tint:=Color("#536c7b").lightened(rng.randf_range(0.,.16)).srgb_to_linear()
			for v in [ring[k],ring[u],ice[k],ice[k],ring[u],ice[u]]:
				st.set_color(tint)
				st.add_vertex(v)
			for v in [ice[k],ice[u],peak]:
				st.set_color(Color(SNOW).srgb_to_linear())
				st.add_vertex(v)
	st.generate_normals()
	var paint:=RallyArt.material(Color.WHITE)
	paint.vertex_color_use_as_albedo=true
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	RallyArt.mesh(self,Vector3.ZERO,st.commit(),paint).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _gate(s: float,finish: bool) -> void:
	var yaw:=c.pose(s).basis
	for direction in [-1,1]:
		var p:=_at(s,direction*4.7)
		_piece(p+Vector3.UP*1.94,Vector3(.084,3.94,.084),OAK,2)
		if finish:
			for a in 4:
				for b in 5:
					_piece(p+yaw*Vector3(direction*(a+.5)*.24,3.76-b*.24,0),Vector3(.245,.245,.04),IVORY if (a+b)%2 else "#25313b",0,yaw)
		else:
			_piece(p+yaw*Vector3(.32*direction,2.46,0),Vector3(.62,2.73,.064),ORANGE,0,yaw)
			for k in 2:
				_piece(p+yaw*Vector3(.32*direction,1.33+k*.22,.041),Vector3(.62,.108,.096),IVORY,0,yaw)


func _arch() -> void:
	var p:=_at(90.,0.)
	for side in [-1,1]:
		_piece(p+Vector3(4.36*side,3.4,0),Vector3(2.7,7.6,3.65),STONE,0,Basis.IDENTITY,true)
		for i in 9:
			_piece(p+Vector3(side*4.36,.4+i*.79,0),Vector3(2.77,.12,3.72),IVORY)
	for i in range(-6,7):
		var bottom := ARCH-.79*pow(float(i)/6.,2.)
		_piece(p+Vector3(i*.47,(bottom+7.)*.5,0),Vector3(.471,7.-bottom,3.55),IVORY,0,Basis.IDENTITY,true)
		get_child(-1).set_meta("lintel",true)
		for z in [-1.79,1.79]:
			_piece(p+Vector3(i*.47,bottom+.115,z),Vector3(.472,.23,.05),ORANGE if i%2 else "#fff3c8")
	_piece(p+Vector3.UP*7.28,Vector3(12.5,.51,4.55),ROOF)
	_sign(p+Vector3(0,5.15,1.84),"VIEILLE  PORTE")
	_tower(_at(90.,-9.))


func _pier(s: float) -> void:
	var p:=_at(s,11.)
	_house(p,-1.2,2,"✳   PORT DU LAC")
	for i in 26: _piece(p+Vector3(5+i*.76,.15,-2),Vector3(.73,.22,4.),OAK)
	for i in 7:
		for j in [-1,1]: _piece(p+Vector3(5+i*3.,-.58,-2+j*1.98),Vector3(.31,2.9,.31),OAK,2)


func _dairy(s: float) -> void:
	var p:=_at(s,-10.9)
	_house(p,PI*.5,2,"✳   FROMAGERIE")
	for i in 3:
		_piece(p+Vector3(4.25,2.16,i*.52-.52),Vector3(.35,.37,.35),"#d99739",3)
		_piece(p+Vector3(4.25,1.94,i*.52-.52),Vector3(.095,.13,.095),OAK,2)


func build(track: AlpineCourse) -> void:
	c=track
	rng.seed=86319+c.leg
	_peaks()
	for s in c.checks: _gate(s,s==c.length)
	for i in 570:
		var s:=rng.randf_range(8.,c.length)
		var side:=rng.randf_range(8.3,60.) * (-1. if i%2 else 1.)
		var p:=_at(s,side)
		var q:=c.locate(Vector2(p.x,p.z))
		if c.road_dist(q)<7.8 or c.bank(q)<2. or q.y<20. or q.y>c.length-17.: continue
		if c.leg==0 and (side<0. or side<24.): continue
		if c.leg==1 and s<155.: continue
		if c.leg==2 and s>324. and s<475. and side>0.: continue
		if i%4:
			_pine(p,rng.randf_range(4.9,12.9),p.y>c.snowline-2.)
		else:
			var w:=rng.randf_range(.65,3.4)
			_piece(p,Vector3(w,w*1.36,w*.87),"#788181" if p.y<c.snowline else SNOW,3)
	if c.leg==0:
		for j in 8:
			for k in [-1,1]:
				_house(_at(-53.+j*10.,k*(14.8 if j>3 else 10.4)), -k*PI*.5,2+j%2)
		_tower(_at(20.,-8.9))
		var p:=_at(2.,7.)
		_piece(p+Vector3.UP*.32,Vector3(4.65,.88,4.65),STONE,2,Basis.IDENTITY,true)
		_piece(p+Vector3.UP*.8,Vector3(4.,.14,4.),"#4dafa9",2)
		_piece(p+Vector3.UP*1.4,Vector3(.81,1.63,.81),IVORY,2)
		_piece(p+Vector3.UP*2.38,Vector3(1.17,.63,.5),OAK,3)
		_piece(p+Vector3(-.47,2.88,0),Vector3(.48,.68,.4),OAK,3)
		for k in [-1,1]: _piece(p+Vector3(-.42,3.35,k*.14),Vector3(.12,.52,.12),STONE,1)
		for j in 8:
			for k in range(35,213,3):
				var a:=_at(k,j*2.1+6.7)
				var b:=_at(k+3,j*2.1+6.7)
				_piece(a+Vector3.UP*.85,Vector3(.09,1.8,.09),OAK)
				_stick(a+Vector3.UP,b+Vector3.UP,.71,["#769740","#527338","#638337"][j%3])
				_piece(a+Vector3(-.31,.81,0),Vector3(.23,.37,.23),"#55415c",3)
		_dairy(240.)
		var warn:=_at(125.,4.85)
		_piece(warn+Vector3.UP*1.26,Vector3(.12,2.52,.12),OAK)
		_piece(warn+Vector3.UP*2.56,Vector3(1.65,1.53,.14),ORANGE)
		_sign(warn+Vector3(0,2.56,.084),"30",0.,.029)
	elif c.leg==1:
		_dairy(0.)
		for j in 7:
			_house(_at(j*10.+14.,-10.35),PI*.5,2+j%2)
			_house(_at(j*10.+28.,11.7,true),-PI*.5,2+j%2)
		_arch()
		_pier(479.)
		_tower(_at(448.,-11.7))
		for j in 6:
			_house(_at(457.+j*10.,-21.),.85,2+j%2)
		for i in 230:
			var s:=rng.randf_range(222.,436.)
			var p:=_at(s,rng.randf_range(-12.4,-6.95))
			if i%8==0: _piece(p,Vector3(1.4,1.66,1.4),"#998576",3)
			else:
				for k in 3: _piece(p+Vector3(k*.11,.19,k*.09),Vector3(.12,.54,.13),"#80983c",1,Basis(Vector3.FORWARD,k*.43-.37))
		for j in range(317,451,32):
			var flag:=_at(j,-5.6)
			_piece(flag+Vector3.UP*1.7,Vector3(.08,3.51,.08),OAK,2)
			_piece(flag+Vector3.UP*2.81,Vector3(.6,1.54,.075),ORANGE)
		for j in 8:
			_house(_at(240.+j*25.,-17.-j%3*3.),1.24,2)
	else:
		_pier(0.)
		_highland()
	if c.leg>0:
		var p:=_at(c.fork-5.,-4.9)
		_piece(p+Vector3.UP*1.54,Vector3(.19,3.19,.19),OAK)
		_piece(p+Vector3.UP*2.6,Vector3(5.6,1.19,.19),PINE)
		_sign(p+Vector3(0,2.6,.12),"↑  АРКА    ↗  +65 м" if c.leg==1 else "↑  ПЕСОК    ↗  +90 м",0.,.011)
		for j in range(int(c.fork+5.),int(c.merge),8):
			for k in [-1,1]:
				var b:=_at(j,k*4.7,true)
				_piece(b+Vector3.UP*.5,Vector3(.2,1.,.2),IVORY)
				_piece(b+Vector3.UP*.86,Vector3(.22,.2,.22),ORANGE)
	_flush()


func _highland() -> void:
	for j in range(-10,11):
		var p:=_at(80.+j, -30.)
		_piece(p+Vector3.UP*4.5,Vector3(6.,12.+cos(j)*2.,2.5),"#647579",3)
		_piece(p+Vector3(3.,4.65,0),Vector3(1.26,10.6,1.14),"#a3d9de",2)
		_piece(p+Vector3(4.,.12,0),Vector3(2.55,.44,1.5),SNOW,3)
	for j in range(62,99):
		var p:=Vector3(13.,1.15+1.2*sin(PI*(j-62.)/36.),-j)
		_piece(p,Vector3(2.72,.34,1.02),OAK)
		for k in [-1,1]:
			_piece(p+Vector3(k*1.29,1.,0),Vector3(.18,.14,1.08),ROOF)
			if j%3==0: _piece(p+Vector3(k*1.29,-1.,0),Vector3(.19,4.1,.19),OAK)
	for j in range(370,470,3):
		var x:=c.deviation(j)*.5
		if x<8.: continue
		var p:=_at(j,x)
		var w:=minf(x-5.,12.)
		_piece(p,Vector3(w,1.4*w,w),"#ad8971",3)
	for j in range(542,650,5):
		var p:=_at(j,5.6)
		_piece(p+Vector3.UP*.47,Vector3(.46,1.06,.48),STONE,3,Basis.IDENTITY,true)
		_piece(p+Vector3.UP,Vector3(.37,.15,.39),ORANGE)
	for i in [-1,0,1]:
		_house(_at(776.,9.*i),PI,3 if i==0 else 2,"✳   HÔTEL  BELLEVUE" if i==0 else "",true)
	var ends: Array[Vector3]=[]
	for s in [619.,779.]:
		var p:=_at(s,16.)
		_piece(p+Vector3.UP*10.,Vector3(.62,27.,.62),"#3d444c",2)
		ends.append(p+Vector3.UP*22.)
	cable=ends[0]
	for x in [-.64,.64]: _stick(ends[0]+Vector3.RIGHT*x,ends[1]+Vector3.RIGHT*x,.09,"#2a3339")
	gondola=Node3D.new()
	add_child(gondola)
	RallyArt.box(gondola,Vector3.DOWN*2.1,Vector3(2.5,2.42,2.94),RallyArt.material(Color("#d14729")))
	RallyArt.box(gondola,Vector3.DOWN*1.81,Vector3(2.53,1.12,2.96),RallyArt.material(Color("#253947")))
	RallyArt.box(gondola,Vector3.DOWN*.5,Vector3(.14,1.,.14),RallyArt.material(Color(OAK)))
	gondola.set_meta("end",ends[1])


func _process(dt: float) -> void:
	if gondola==null: return
	tow+=dt
	gondola.position=cable.lerp(gondola.get_meta("end"),.5+.5*sin(tow*.195))
