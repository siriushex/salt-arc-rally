class_name AlpineCrew
extends Node3D
## Animated in world space so the pair stays on the dock when the truck leaves.
var boss: Node3D
var porter: Node3D
var parcel: Node3D
var held_key := ""
var duck: Node3D
var held := -2
var models := FreightBed.new()
const BRUNO_SKIN := "res://assets/characters/bruno/bruno.glb"


func _exit_tree() -> void:
	models.free()


static func joint(parent: Node3D,p: Vector3) -> Node3D:
	var n:=Node3D.new()
	n.position=p
	parent.add_child(n)
	return n


static func fridge(parent: Node3D) -> Node3D:
	var body:=joint(parent,Vector3.ZERO)
	var mint:=RallyArt.material(Color("#b2e2ca"),.23,.13)
	var chrome:=RallyArt.material(Color("#c2d2d9"),.2,.78)
	var seam:=RallyArt.material(Color("#36565a"))
	RallyArt.box(body,Vector3.ZERO,Vector3(.83,1.54,.74),mint)
	for y in [-.24,.54]:
		RallyArt.box(body,Vector3(0,y,.39),Vector3(.81,1.04 if y<0. else .46,.055),mint)
		RallyArt.box(body,Vector3(-.31,y,.47),Vector3(.038,.34,.05),chrome)
	RallyArt.box(body,Vector3(0,.299,.411),Vector3(.82,.022,.026),seam)
	for i in [-1,1]: RallyArt.box(body,Vector3(.316*i,0,0),Vector3(.052,1.56,.854),RallyArt.material(Color("#bc632a")))
	var toy:=joint(body,Vector3(.11,.48,.465))
	toy.name="Duck"
	var yellow:=RallyArt.material(Color("#ffcc21"))
	RallyArt.box(toy,Vector3.ZERO,Vector3(.17,.1,.066),yellow)
	RallyArt.box(toy,Vector3(.055,.071,0),Vector3(.091,.087,.067),yellow)
	RallyArt.box(toy,Vector3(.11,.058,0),Vector3(.073,.034,.051),RallyArt.material(Color("#f87216")))
	RallyArt.box(toy,Vector3(.066,.081,.039),Vector3.ONE*.021,seam)
	return body


static func cheese(parent: Node3D) -> Node3D:
	var box:=joint(parent,Vector3.ZERO)
	var wood:=RallyArt.material(Color("#b97734"))
	var cheese_paint:=RallyArt.material(Color("#ffc33d"))
	RallyArt.box(box,Vector3.ZERO,Vector3(.69,.29,.48),wood)
	RallyArt.cylinder(box,Vector3.UP*.15,.212,.14,cheese_paint,20)
	for side in [-1,1]:
		RallyArt.box(box,Vector3(side*.23,0,0),Vector3(.056,.34,.51),RallyArt.material(Color("#eaca8e")))
	return box


static func person(parent: Node3D,tall: bool,host := false) -> Node3D:
	var n:=joint(parent,Vector3.ZERO)
	var cloth:=RallyArt.material(Color("#893b60" if host else ("#596349" if tall else "#f67a25")))
	var hair:=RallyArt.material(Color("#56362c" if host else ("#27232b" if tall else "#be5020")))
	var boot:=RallyArt.material(Color("#302930"))
	var skin:=RallyArt.material(Color("#f1b27b"))
	var shirt:=RallyArt.material(Color("#fff1d8"))
	var pants:=cloth if tall else RallyArt.material(Color("#314956"))
	var hip:=.9 if tall else .61
	var torso:=.76 if tall else .62
	var w:=.45 if tall else .7
	var chest:=joint(n,Vector3.UP*hip)
	chest.name="Chest"
	RallyArt.box(chest,Vector3.UP*torso*.46,Vector3(w,torso,.4),cloth)
	RallyArt.box(chest,Vector3(0,torso*.52,.21),Vector3(.11,torso,.024),shirt)
	RallyArt.box(chest,Vector3.UP*.057,Vector3(w+.021,.09,.43),boot)
	var head:=joint(chest,Vector3.UP*(torso+.19))
	head.name="Head"
	RallyArt.box(head,Vector3.ZERO,Vector3(.46,.46,.405),skin)
	RallyArt.box(head,Vector3(0,.017,.245),Vector3(.142,.117,.15),skin)
	RallyArt.box(head,Vector3(0,.224 if not tall else .324,-.04),Vector3(.54,.173 if not tall else .38,.5),hair)
	RallyArt.box(head,Vector3(0,.093,-.19),Vector3(.55,.44,.19),hair)
	for k in [-1,1]:
		if not tall:
			RallyArt.box(head,Vector3(.242*k,-.004,-.053),Vector3(.106,.444,.328),hair)
			if not host: RallyArt.box(head,Vector3(.098*k,-.067,.243),Vector3(.21,.087,.078),hair).rotation.z=-k*.18
		RallyArt.box(head,Vector3(k*.099,.058,.213),Vector3(.04,.064,.026),boot)
		RallyArt.box(head,Vector3(k*.108,.128,.216),Vector3(.106,.026,.025),hair)
		var arm:=joint(chest,Vector3(k*(w*.5+.071),torso*.79,0))
		arm.name="Arm"+str(k)
		RallyArt.box(arm,Vector3.DOWN*.145,Vector3(.17,.34,.19),shirt)
		var elbow:=joint(arm,Vector3.DOWN*.297)
		elbow.name="Elbow"
		RallyArt.box(elbow,Vector3.DOWN*.16,Vector3(.15,.355,.16),skin)
		RallyArt.box(elbow,Vector3.DOWN*.36,Vector3(.18,.17,.186),boot)
		var leg:=joint(n,Vector3(k*.144,hip,0))
		leg.name="Leg"+str(k)
		RallyArt.box(leg,Vector3.DOWN*hip*.46,Vector3(.207,hip*.93,.242),pants)
		RallyArt.box(leg,Vector3(0,-hip+.084,.055),Vector3(.234,.168,.37),boot)
		# Knee joint for skinned models (the boxes stay one straight segment).
		joint(leg,Vector3.DOWN*hip*.5).name="Knee"
	return n


func _ready() -> void:
	models.alpine=true
	boss=person(self,false)
	porter=person(self,true)
	if ResourceLoader.exists(BRUNO_SKIN): RigSkin.dress(porter,load(BRUNO_SKIN))
	boss.position=Vector3(-1.95,0,2.4)
	boss.rotation.y=.96
	porter.rotation.y=-PI*.5


func lift(id: int,t: float,target: Vector3,key := "") -> void:
	if id!=held or key!=held_key:
		if parcel!=null: parcel.queue_free()
		held=id
		held_key=key
		parcel=joint(self,Vector3.ZERO)
		# Load kit model when there is one (the porter carries the real thing).
		var kit:=RoofStack.kit_model(parcel,key) if key!="" else null
		if kit!=null: kit.scale=Vector3.ONE*RoofStack.SCALE
		elif id<0:
			parcel.queue_free()
			parcel=fridge(self)
		else: models._model(parcel,id)
	parcel.show()
	var up:=smoothstep(.1,.61,t)
	var reach:=smoothstep(.45,.99,t)
	var stride:=sin(t*TAU*1.5)
	porter.position=Vector3(2.95-up*1.41,.051*absf(stride),1.94+.42*(1.-up))
	var from:=porter.position+Vector3(-.56,1.07+up*.53,0)
	parcel.position=from.lerp(target,reach)+Vector3.UP*sin(reach*PI)*.76
	parcel.rotation.z=.15*sin(t*TAU)
	porter.get_node("Chest").rotation.x=.2*(1.-up)-.11*up+.27*reach
	porter.get_node("Chest/Head").rotation.x=.13-.31*up
	boss.get_node("Chest/Head").rotation.y=.35*sin(t*TAU)
	for k in [-1,1]:
		porter.get_node("Leg"+str(k)).rotation.x=.35*k*stride*(1.-reach)
		porter.get_node("Chest/Arm"+str(k)).rotation.x=-.75-1.23*up
		porter.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=-.73+.63*reach
		boss.get_node("Chest/Arm"+str(k)).rotation.x=-.75-.48*sin(t*TAU)*k
		boss.get_node("Chest/Arm"+str(k)+"/Elbow").rotation.x=-.89
