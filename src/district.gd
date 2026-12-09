class_name MiamiDistrict
extends Node3D

const CREAM := Color("#fff2d7")
const INK := Color("#283843")
const GLASS := Color("#376379")
const CORAL := Color("#f2755b")
const AQUA := Color("#25b4ad")
const PALETTE := [Color("#ffd1a4"),Color("#e7eee8"),Color("#80cdbf"),Color("#f9a692"),Color("#fbce75"),Color("#a7cdd9")]
var course: RallyCourse
var facades: StandardMaterial3D
var crop_material: ShaderMaterial
var palms: MultiMeshInstance3D
var trees: MultiMeshInstance3D
var field_nodes: Array[MultiMeshInstance3D] = []
var homes := 0
var stalks := 0
var _rng := RandomNumberGenerator.new()
var _boxes: Array[Transform3D] = []
var _colors: Array[Color] = []
var _glass: Array[Transform3D] = []
var _palm_spots: Array[Transform3D] = []


func _ready() -> void:
	_rng.seed = 451006
	for z in [-16,48,112]:
		for block in [-160,-80,0,80]:
			for lot in [18,40,62]:
				var x: float = block+lot
				for face in [-1,1]:
					if z==-16 and face<0 or z==112 and face>0:
						continue
					_house(Vector2(x,z+face*18.3),-face,_rng.randi_range(0,5),z==-16)
				if z==-16:
					_palm(Vector2(x-7.2,-24.7))
					_palm(Vector2(x-8.7,-7.65))
				elif lot!=40:
					_palm(Vector2(x+6.1,z-9.4))
			_sidewalk(block,z)
	for i in [3,4]:
		var p := Miami.STOPS[i]
		var facing := 1.0 if i==3 else -1.0
		_house(p-Vector2(0,facing*15),facing,i,false)
		_barn(p+Vector2(24,-facing*14))
	for i in Miami.STOPS.size():
		var pos := Miami.STOPS[i]
		var sign_side := 1.0 if i in [0,4,5,6] else -1.0
		_address(pos+Vector2(4.6,sign_side*3.84),Miami.STREETS[i],-sign_side)
	_beach()
	_countryside()
	palms = Tropical.batch(self,Tropical.new().palm(),_palm_spots)
	for pair in [[_boxes,false],[_glass,true]]:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		var shiny: bool = pair[1]
		var mat := RallyArt.material(GLASS if shiny else Color.WHITE,0.16 if shiny else 0.72,0.45 if shiny else 0.0)
		mat.vertex_color_use_as_albedo = not shiny
		cube.material = mat
		if shiny:
			Tropical.batch(self,cube,_glass)
		else:
			facades = mat
			Tropical.batch(self,cube,_boxes,_colors)


func _at(p: Vector2,elevation := 0.0) -> Vector3:
	return Vector3(p.x,course.height_at(p.x,p.y)+elevation,p.y)


func _box(p: Vector3,size: Vector3,color: Color,rot := Vector3.ZERO) -> void:
	var pose := Transform3D(Basis.from_euler(rot).scaled_local(size),p)
	if color==GLASS:
		_glass.append(pose)
	else:
		_boxes.append(pose)
		_colors.append(color)


func _house(p: Vector2,face: float,style: int,ocean: bool) -> void:
	homes += 1
	var base := _at(p)
	var floors := (2+(style%2)) if ocean else (2 if style in [1,4] else 1)
	var h := floors*3.15
	var w := 14.7 if ocean else 13.3
	var color: Color = PALETTE[style]
	var front := base+Vector3(0,0,face*5.48)
	_box(base+Vector3.UP*(h*.5-.26),Vector3(w,h+.52,10.9),color)
	RallyArt.solid_box(self,base+Vector3.UP*(h*.5-.25),Vector3(w,h+.55,10.9))
	_box(base+Vector3.UP*(h+.14),Vector3(w+.55,.31,11.47),CREAM)
	_box(base+Vector3(3.4,h+.47,0),Vector3(2.5,.72,2.1),Color("#9baba7"))
	_box(base+Vector3(3.4,h+.86,0),Vector3(2.17,.09,1.1),INK)
	if not ocean and style%2==0:
		for side in [-1,1]:
			_box(base+Vector3(0,h+.89,side*2.85),Vector3(w+1.0,.24,6.05),Color("#b95d44"),Vector3(side*.249,0,0))
	for floor_i in floors:
		var row := front+Vector3.UP*(floor_i*3.15)
		for j in [-2,-1,0,1,2]:
			if j==0 and floor_i==0:
				continue
			var pane := row+Vector3(j*2.58,1.72,face*.046)
			_box(pane,Vector3(2.04,1.73,.1),CREAM)
			_box(pane+Vector3(0,0,face*.079),Vector3(1.87,1.54,.08),GLASS)
			_box(pane+Vector3(0,0,face*.13),Vector3(.057,1.62,.065),CREAM)
			_box(pane+Vector3(0,.96,face*.33),Vector3(2.31,.115,.89),AQUA if style%2 else CORAL)
			_box(base+Vector3(j*2.55,1.8+floor_i*3.15,-face*5.48),Vector3(1.61,1.41,.12),GLASS)
		for side in [-1,1]:
			for z in [-3,0,3]:
				_box(base+Vector3(side*(w*.5+.025),1.72+floor_i*3.15,z),Vector3(.09,1.41,1.75),GLASS)
		if floor_i>0:
			_box(row+Vector3(0,.07,.66*face),Vector3(w+.4,.24,1.49),CREAM)
			for y in [0.46,1.04]:
				_box(row+Vector3(0,y,1.33*face),Vector3(w,.053,.053),INK)
			for j in range(-6,7):
				_box(row+Vector3(j,0.55,face*1.33),Vector3(.04,1,.04),INK)
	_box(front+Vector3(0,1.18,face*.127),Vector3(1.65,2.4,.18),INK)
	_box(front+Vector3(.42,1.1,face*.24),Vector3(.064,.46,.08),CREAM)
	_box(front+Vector3(0,2.61,face*.80),Vector3(2.65,.24,1.67),CORAL if style%2 else AQUA)
	_box(front+Vector3(0,-.023,face*3.6),Vector3(2.33,.15,7.2),Color("#d2c6ad"))
	for side in [-1,1]:
		_box(front+Vector3(side*4.62,.24,face*1.9),Vector3(4.03,.72,1.01),Color("#638446"))
	if ocean:
		for y in [h-.25,h+.32]:
			_box(front+Vector3(0,y,face*.33),Vector3(w+.64,.18,.55),AQUA if style%2 else CORAL)
		for j in [-1,0,1]:
			_box(front+Vector3(j*.47,h+.17,face*.39),Vector3(.31,1.68-absf(j)*.44,.61),CREAM)


func _sidewalk(x: int,z: int) -> void:
	for side in [-1,1]:
		for j in 16:
			var p := Vector2(x+10+j*4,z+side*6.65)
			_box(_at(p,-.047),Vector3(3.975,.20,2.05),Color("#d4ccbb"))
		var pole := _at(Vector2(x+10,z+side*8.22))
		_box(pole+Vector3.UP*2.55,Vector3(.12,5.1,.12),INK)
		_box(pole+Vector3(0,5.12,-.62*side),Vector3(.22,.19,1.42),INK)
		_box(pole+Vector3(0,5.0,-1.21*side),Vector3(.43,.14,.84),CREAM)


func _address(p: Vector2,street: String,face: float) -> void:
	var base := _at(p)
	_box(base+Vector3.UP*1.23,Vector3(.09,2.46,.09),INK)
	_box(base+Vector3.UP*2.34,Vector3(3.38,.63,.092),Color("#076f69"))
	for s in [-1,1]:
		var label := Label3D.new()
		label.text = street
		label.position = base+Vector3(0,2.34,face*.06*s)
		label.rotation.y = 0.0 if s*face>0 else PI
		label.font_size = 48
		label.pixel_size = .009
		label.outline_size = 0
		label.visibility_range_end = 62
		add_child(label)


func _barn(p: Vector2) -> void:
	var a := _at(p)
	_box(a+Vector3.UP*2.12,Vector3(12,5.68,10),Color("#af4e37"))
	RallyArt.solid_box(self,a+Vector3.UP*2.32,Vector3(12,5.61,10))
	for side in [-1,1]:
		_box(a+Vector3(side*3.3,6,0),Vector3(7.2,.26,11.4),Color("#596266"),Vector3(0,0,-side*.34))
		_box(a+Vector3(0,1.91,side*5.04),Vector3(4.21,4.14,.14),INK)
		_box(a+Vector3(0,4.13,side*5.11),Vector3(4.57,.22,.18),CREAM)
	var silo := RallyArt.material(Color("#adbfba"),.32,.45)
	RallyArt.cylinder(self,a+Vector3(10,4,0),2.21,9,silo,20)
	RallyArt.solid_box(self,a+Vector3(10,4,0),Vector3(4.0,9,4.0))


func _palm(p: Vector2) -> void:
	var angle := _rng.randf_range(0,TAU)
	_palm_spots.append(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*_rng.randf_range(.79,1.26)),_at(p,-.12)))
	RallyArt.solid_box(self,_at(p,2.56),Vector3(.38,5.3,.38))


func _beach() -> void:
	for k in range(-14,15):
		var x := k*14.2
		_palm(Vector2(x,-29.2+_rng.randf_range(-.8,.8)))
		var sand := _at(Vector2(x+4, RallyCourse.shore_z(x+4)+13.3))
		_box(sand+Vector3.UP*1.29,Vector3(.043,2.67,.043),CREAM)
		for j in 12:
			var a := j*TAU/12.0
			var color := (CORAL if k%2==0 else AQUA) if j%2==0 else CREAM
			_box(sand+Vector3(.66*sin(a),2.47,.66*cos(a)),Vector3(.64,.069,1.39),color,Vector3(.28,a,0))
		_box(sand+Vector3(1.14,.049,0),Vector3(.92,.045,2.07),AQUA if k%2 else CORAL,Vector3(0,.19,0))
	for x in [-150,-22,127]:
		var p := _at(Vector2(x,-39))
		for side in [-1,1]:
			_box(p+Vector3(side*1.42,1,0),Vector3(.18,2.65,2.46),CREAM)
		_box(p+Vector3.UP*2.1,Vector3(4.7,.24,4.02),CREAM)
		_box(p+Vector3.UP*3.17,Vector3(3.62,2.0,2.82),CORAL if x<0 else AQUA)
		_box(p+Vector3(0,3.46,-1.426),Vector3(3.52,.93,.06),GLASS)
		_box(p+Vector3.UP*4.31,Vector3(4.48,.22,3.59),CREAM)
		_box(p+Vector3(0,1,-3.2),Vector3(1.63,.16,4.8),CREAM,Vector3(-.47,0,0))
		RallyArt.solid_box(self,p+Vector3.UP*2.1,Vector3(3.6,4.2,2.84))


func _countryside() -> void:
	var plants: Array[Transform3D] = []
	for k in 400:
		var p := Vector2(_rng.randf_range(-152,-8),_rng.randf_range(123,271))
		if k>270:
			p = Vector2((-1 if k%2==0 else 1)*_rng.randf_range(182,239),_rng.randf_range(21,278))
		if Miami.trail_distance(p)<6.2 or Miami.urban_distance(p)<8.2 or p.distance_to(Miami.STOPS[4])<30 or p.distance_to(Vector2(-56,193))<16:
			continue
		var size := _rng.randf_range(.66,1.48)
		plants.append(Transform3D(Basis(Vector3.UP,_rng.randf_range(0,TAU)).scaled(Vector3.ONE*size),_at(p,-.23)))
		RallyArt.solid_box(self,_at(p,2.7),Vector3(.68*size,5.8,.68*size))
	for j in 74:
		var p := Vector2(_rng.randf_range(-262,262),_rng.randf_range(276,327))
		plants.append(Transform3D(Basis(Vector3.UP,_rng.randf_range(0,TAU)).scaled(Vector3.ONE*_rng.randf_range(.7,1.57)),_at(p,-.28)))
	trees = Tropical.batch(self,Tropical.new().tree(),plants)
	for z in range(125,232,11):
		var x := -80.0+18.0*sin((z-112.0)*.076)
		for side in [-1,1]:
			var pole := _at(Vector2(x+side*3.51,z))
			_box(pole+Vector3.UP*.46,Vector3(.116,.99,.116),CREAM)
			_box(pole+Vector3.UP*.83,Vector3(.14,.22,.14),CORAL)
	var corn := Tropical.new().corn()
	crop_material = ShaderMaterial.new()
	crop_material.shader = preload("res://shaders/crops.gdshader")
	corn.surface_set_material(0,crop_material)
	for row in 4:
		for col in 5:
			var plot: Array[Transform3D] = []
			for j in 19:
				for k in 19:
					var p := Vector2(14+col*26.4+j*1.39,128+row*25.2+k*1.33)
					if not Miami.is_corn(p) or p.distance_to(Vector2(80,222))<13 or p.distance_to(Vector2(104,223))<15:
						continue
					p.x += _rng.randf_range(-.10,.1)
					var size := _rng.randf_range(.83,1.16)
					plot.append(Transform3D(Basis(Vector3.UP,_rng.randf_range(.0,TAU)).scaled(Vector3.ONE*size),_at(p,-.12)))
			stalks += plot.size()
			var field := Tropical.batch(self,corn,plot)
			field.visibility_range_end = 175
			field_nodes.append(field)
