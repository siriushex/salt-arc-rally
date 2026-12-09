class_name MoveTrack
extends Node3D
## Level 1 hazards on the 240 m road from the square to the dairy.
## Bumps shake the tower; the vineyard gate has a low beam that strips the top
## of a tall tower. Clearance is shown on the gate and in the loading HUD.

const BUMPS := [38.,58.,122.,150.,157.,196.]
const GATE := 92.
## Beam bottom above the road surface, metres.
## Low stone gate: the full flat load (2.42 m) passes; Pippo standing up
## behind it (≈2.67 m) does not, so he has to dive into the cabin.
const CLEARANCE := 2.55
## The gate is off for now (Alex, 2026-12-08): no beam, no clearance rule.
const ARCH := false
var course: AlpineCourse


func build(c: AlpineCourse) -> void:
	course=c
	var hazard:=RallyArt.material(Color("#f2c230"),.6)
	var dark:=RallyArt.material(Color("#26262b"),.7)
	# Long road: roots across the forest track and ruts in the field.
	var bumps: Array=BUMPS+([266.,302.,331.,474.,551.] if c.route==1 else [])
	for s in bumps:
		var p:=c.point(s)
		var dir:=c.direction(s)
		var body:=StaticBody3D.new()
		body.collision_layer=1
		body.collision_mask=0
		add_child(body)
		body.global_position=Vector3(p.x,c.height_at(p.x,p.y)-.05,p.y)
		body.rotation.y=atan2(dir.x,dir.y)
		var shape:=CollisionShape3D.new()
		var cyl:=CylinderShape3D.new()
		cyl.radius=.2
		cyl.height=9.
		shape.shape=cyl
		shape.rotation.z=PI*.5
		body.add_child(shape)
		if MestiaLook.on():
			var log_art:=MestiaLook.new()
			log_art.bump(body)
			log_art.free()
			continue
		for k in 9:
			var piece:=RallyArt.cylinder(body,Vector3(-4.+k,0,0),.2,.98,hazard if k%2 else dark,14)
			piece.rotation.z=PI*.5
	if ARCH: _gate()


func _gate() -> void:
	var c:=course
	var p:=c.point(GATE)
	var dir:=c.direction(GATE)
	var ground:=c.height_at(p.x,p.y)
	var root:=Node3D.new()
	add_child(root)
	root.global_position=Vector3(p.x,ground,p.y)
	root.rotation.y=atan2(dir.x,dir.y)
	var mestia:=MestiaLook.on()
	if mestia:
		var look:=MestiaLook.new()
		root.add_child(look)
		look.arch(root,CLEARANCE)
	var stone:=RallyArt.material(Color("#b9a184"),.85)
	var wood:=RallyArt.material(Color("#6b4428"),.8)
	var red:=RallyArt.material(Color("#dd3e30"),.6)
	var white:=RallyArt.material(Color("#fff3df"),.6)
	for side in [-1,1]:
		var post:=StaticBody3D.new()
		post.collision_layer=1
		post.collision_mask=0
		root.add_child(post)
		post.position=Vector3(5.6*side,2.3,0)
		var shape:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(1.1,4.6,1.1)
		shape.shape=box
		post.add_child(shape)
		if mestia: continue
		RallyArt.box(post,Vector3.ZERO,box.size,stone)
		RallyArt.box(post,Vector3.UP*2.4,Vector3(1.3,.25,1.3),white)
	var beam:=StaticBody3D.new()
	beam.collision_layer=1
	beam.collision_mask=0
	beam.set_meta("lintel",true)
	root.add_child(beam)
	beam.position=Vector3(0,CLEARANCE+.3,0)
	var bs:=CollisionShape3D.new()
	var bb:=BoxShape3D.new()
	bb.size=Vector3(12.3,.6,.7)
	bs.shape=bb
	beam.add_child(bs)
	if mestia: return
	RallyArt.box(beam,Vector3.ZERO,bb.size,wood)
	for i in 12:
		RallyArt.box(beam,Vector3(-5.5+i,-.33,.36),Vector3(.5,.12,.04),red if i%2 else white)
	var sign:=Label3D.new()
	sign.text="↕ %.1f м" % CLEARANCE
	sign.font_size=96
	sign.outline_size=20
	sign.pixel_size=.01
	sign.modulate=Color("#fff3df")
	sign.position=Vector3(0,CLEARANCE+.32,.4)
	sign.rotation.y=PI
	beam.add_child(sign)
	var back:=sign.duplicate() as Label3D
	back.rotation.y=0.
	back.position.z=-.4
	beam.add_child(back)
	# Grape vines along the posts so the gate reads as the vineyard entrance.
	var leaf:=RallyArt.material(Color("#6f9a3a"),.9)
	for side in [-1,1]:
		for k in 4:
			RallyArt.box(root,Vector3(5.6*side+(.62*side),.6+k*1.05,0),Vector3(.18,.7,.9),leaf)
