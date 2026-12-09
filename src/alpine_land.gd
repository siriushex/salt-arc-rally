class_name AlpineLand
extends Node3D

var c: AlpineCourse
var rng := RandomNumberGenerator.new()
var ground: ShaderMaterial
var lake: ShaderMaterial


func build(world: RallyWorld,track: AlpineCourse) -> void:
	c=track
	rng.seed=48930+c.leg
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color=Color("#2779cb")
	sky.sky_horizon_color=Color("#b7dbed")
	sky.sky_curve=.092
	sky.ground_horizon_color=sky.sky_horizon_color
	sky.ground_bottom_color=Color("#8199a8")
	world.environment.sky.sky_material=sky
	world.environment.ambient_light_energy=.415
	world.environment.fog_light_color=Color("#bfdff6")
	world.environment.fog_density=.00132
	world.environment.tonemap_exposure=.69
	world.environment.adjustment_contrast=1.085
	world.environment.adjustment_saturation=1.19
	world.sun.rotation_degrees.x=-[27.,47.,12.][c.leg]
	world.sun.light_energy=1.28
	ground=ShaderMaterial.new()
	world.ground_material=ground
	ground.shader=preload("res://shaders/alpine.gdshader")
	ground.set_shader_parameter("chapter",float(c.leg))
	lake=ShaderMaterial.new()
	world.water_material=lake
	lake.shader=preload("res://shaders/lake.gdshader")
	lake.set_shader_parameter("current",c.flow if c.leg==2 else 0.)
	var mestia := MestiaLook.on() and c.leg==0
	if mestia:
		MestiaLook.light(world)
		MestiaLook.ground(ground,c.length,Vector2(MestiaLook.FOREST_A,MestiaLook.FOREST_B) if c.route==1 else Vector2(-1,-1))
		MestiaLook.water(lake)
	_terrain(mestia)
	if mestia:
		var look := MestiaLook.new()
		add_child(look)
		look.build(c)
		if c.gomis!=null:
			# Gomis Mta: the mountain road past the fields (src/gomis_land.gd).
			var gomis := GomisLand.new()
			gomis.name="GomisLand"
			add_child(gomis)
			gomis.build_gomis(c)
		if c.route==1:
			# Off-road forest: mud patch with ruts, Gela's UAZ, winch anchors.
			var wild := MestiaWild.new()
			wild.name="MestiaWild"
			add_child(wild)
			wild.build_wild(c,ground,lake)
		# Compile every material once at load, not on first sight (src/shader_warm.gd).
		ShaderWarm.run(world)
		return
	var village := AlpineVillage.new()
	add_child(village)
	village.build(c)


func _terrain(mestia := false) -> void:
	var xs := PackedFloat32Array([-321.,-210.,-149.,-118.,-102.])
	for i in range(-94,113):
		if (i< -72 or i>88 or (c.leg!=2 and i< -34)) and i%3!=0: continue
		xs.append(i)
	xs.append_array([130.,171.,217.,270.,343.])
	var zs := PackedFloat32Array()
	var start: int = [-290,-540,-627][c.leg]
	if c.route==1: start=int(c.point(c.length+70.).y)
	for i in range(start,110 if c.leg==0 else 42):
		zs.append(i)
		if c.leg==2 and i< -102 and i> -318: zs.append(i+.5)
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var masks := PackedVector2Array()
	var water := PackedVector3Array()
	var depths := PackedVector2Array()
	var idx := PackedInt32Array()
	var wet_idx := PackedInt32Array()
	var normals := PackedVector3Array()
	var patch := PackedByteArray()
	var vis_idx := PackedInt32Array()
	var stride := xs.size()
	for z in zs:
		for x in xs:
			var q := c.locate(Vector2(x,z))
			var y := c.elevation(q)
			var bank := c.bank(q)
			vertices.append(Vector3(x,y,z))
			uv.append(q)
			masks.append(Vector2(bank,c.road_dist(q)))
			water.append(Vector3(x,0,z))
			depths.append(Vector2(bank,maxf(0.,-y)))
			patch.append(int(mestia and c.logging_patch(q)))
	for i in vertices.size():
		var x := i%stride
		var dx := vertices[i+int(x<stride-1)]-vertices[i-int(x>0)]
		var dz := vertices[i+stride*int(i<vertices.size()-stride)]-vertices[i-stride*int(i>=stride)]
		normals.append(dz.cross(dx).normalized())
		if x==stride-1 or i>=vertices.size()-stride: continue
		var k := i+stride
		var pair := PackedInt32Array([i,i+1,k,i+1,k+1,k])
		idx.append_array(pair)
		# Mud patch cells stay open in the visible mesh (MestiaWild fills them).
		if not (patch[i] and patch[i+1] and patch[k] and patch[k+1]): vis_idx.append_array(pair)
		if minf(minf(depths[i].x,depths[i+1].x),minf(depths[k].x,depths[k+1].x))<=0.:
			wet_idx.append_array(pair)
	var geometry := _grid(vertices,normals,uv,masks,vis_idx,ground)
	if vis_idx.size()!=idx.size():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_INDEX]=idx
		geometry=ArrayMesh.new()
		geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var body := StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	var shape := CollisionShape3D.new()
	shape.shape=geometry.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	normals.fill(Vector3.UP)
	_grid(water,normals,uv,depths,wet_idx,lake)


func _grid(vertices: PackedVector3Array,normals: PackedVector3Array,uv: PackedVector2Array,
		masks: PackedVector2Array,idx: PackedInt32Array,mat: ShaderMaterial) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=masks
	arrays[Mesh.ARRAY_INDEX]=idx
	var geo := ArrayMesh.new()
	geo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mesh := RallyArt.mesh(self,Vector3.ZERO,geo,mat)
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return geo
