class_name AlpineRoom
extends Node3D
## The handover is staged off the road. Each delivered ID has one place in the room.
var porter: Node3D
var shutter: Array[MeshInstance3D]=[]
var lamp: OmniLight3D
var has_tv := false
var has_lamp := false
var active := false
var t := 0.
var remote: Node3D
var roadcam: Camera3D
var screen_view: SubViewport


func build(ids: Array,bed: FreightBed,cam: Camera3D) -> void:
	position=Vector3(0,205.,0)
	has_tv=6 in ids
	has_lamp=7 in ids
	var oak:=RallyArt.material(Color("#834a2d"))
	var plaster:=RallyArt.material(Color("#edce95"))
	var teal:=RallyArt.material(Color("#24544e"))
	RallyArt.box(self,Vector3(0,1.91,-2.),Vector3(13.,5.2,.22),plaster)
	for i in 24:
		RallyArt.box(self,Vector3(-6.+i*.525,-.11,1.),Vector3(.517,.2,8.),oak)
	for i in [-1,1]:
		RallyArt.box(self,Vector3(4.55*i,2.,-1.82),Vector3(.26,5.,.32),oak)
		RallyArt.box(self,Vector3(i*4.55,2.35,-1.58),Vector3(1.75,2.1,.12),RallyArt.luminous(Color("#a1cce4"),.87))
		shutter.append(RallyArt.box(self,Vector3(i*4.55,2.35,-1.42),Vector3(1.85,2.28,.14),teal))
	for i in [0.,3.72]: RallyArt.box(self,Vector3(0,i,-1.73),Vector3(13.,.26,.33),oak)
	var seats := [Vector3(-1.,.42,-1.),Vector3(-.43,.15,1.7),Vector3(-3.,.3,.38),Vector3(2.4,.4,-.9),
		Vector3(.26,.33,.63),Vector3(-2.,.46,1.34),Vector3(0,2.17,-1.7),Vector3(1.46,1.09,-.84),
		Vector3(2.56,.24,1.21),Vector3(3.48,.22,1.13),Vector3(2.56,.69,1.21),Vector3(3.48,.65,1.13)]
	for i in ids:
		var prop := AlpineCrew.joint(self,seats[i])
		prop.scale=Vector3.ONE*(2.64 if i==6 else 1.39)
		bed._model(prop,i)
		if i==6:
			# A live feed of the roadside camera plays on the delivered television.
			var view:=SubViewport.new()
			view.size=Vector2i(480,270)
			view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			add_child(view)
			roadcam=Camera3D.new()
			screen_view=view
			view.render_target_update_mode=SubViewport.UPDATE_DISABLED
			view.add_child(roadcam)
			roadcam.global_transform=cam.global_transform
			roadcam.far=155.
			roadcam.make_current()
			var screen:=StandardMaterial3D.new()
			screen.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			screen.albedo_texture=view.get_texture()
			RallyArt.box(prop,Vector3(0,0,.09),Vector3(.766,.43,.012),screen)
	var table:=RallyArt.box(self,Vector3(-.18,.4,1.92),Vector3(1.415,.16,.76),oak)
	for x in [-.59,.59]: RallyArt.box(table,Vector3(x,-.22,0),Vector3(.084,.45,.65),oak)
	AlpineCrew.cheese(self).position=Vector3(-.18,.63,1.92)
	porter=AlpineCrew.person(self,true)
	porter.position=Vector3(2.04,0,-.25)
	porter.rotation.y=-1.97
	if not has_lamp: RallyArt.box(self,Vector3(1.86,1.43,-1.77),Vector3(.17,.22,.081),teal)
	if not has_tv:
		var host:=AlpineCrew.person(self,false,true)
		host.position=Vector3(-2.43,0,.1)
		host.rotation.y=2.23
		remote=host.get_node("Chest/Arm1")
		RallyArt.box(remote,Vector3(0,-.78,0),Vector3(.1,.26,.067),teal)
	lamp=OmniLight3D.new()
	lamp.light_color=Color("#ffb44c")
	lamp.position=Vector3(1.46,1.93,-.4) if has_lamp else Vector3(0,3.,1.)
	lamp.omni_range=8.
	lamp.light_energy=.1
	add_child(lamp)


func show_room(cam: Camera3D) -> void:
	active=true
	t=0.
	if screen_view!=null: screen_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	cam.fov=82. if cam.get_viewport().get_visible_rect().size.aspect()<.9 else 48.
	cam.look_at_from_position(position+Vector3(0,2.21,7.4),position+Vector3(0,.75,0))


func _process(dt: float) -> void:
	if not active: return
	t+=dt
	for i in 2: shutter[i].position.x=(4.55+smoothstep(0.,1.,t)*1.8)*(-1. if i==0 else 1.)
	porter.get_node("Chest/Arm-1").rotation.x=-1.66*smoothstep(.6,1.33,t)*(1.-smoothstep(1.6,2.1,t))
	if remote!=null: remote.rotation.x=-1.57*smoothstep(.15,.68,t)
	lamp.light_energy=2.48 if t>=1.29 else .1
