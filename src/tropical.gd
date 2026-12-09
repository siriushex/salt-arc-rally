class_name Tropical
extends RefCounted
## Batch each species as one coloured mesh, with separate transforms for the grove and fields.
var _surface := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 10932
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _tri(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	_surface.set_color(tint)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)


func _branch(a: Vector3,b: Vector3,r1: float,r2: float,tint: Color, sides: int = 7) -> void:
	var axis := (b-a).normalized()
	var x := axis.cross(Vector3.FORWARD if absf(axis.z)<0.95 else Vector3.RIGHT).normalized()
	var y := axis.cross(x)
	for i in sides:
		var t := i*TAU/sides
		var u := t+TAU/sides
		var p := x*cos(t)+y*sin(t)
		var q := x*cos(u)+y*sin(u)
		_tri(a+p*r1,b+p*r2,a+q*r1,tint)
		_tri(a+q*r1,b+p*r2,b+q*r2,tint)


func _finish() -> ArrayMesh:
	_surface.generate_normals()
	var mesh := _surface.commit()
	var mat := RallyArt.material(Color.WHITE,0.87)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	return mesh


func palm() -> ArrayMesh:
	var crown := Vector3.ZERO
	for k in 18:
		var new_tip := Vector3(0.68*pow(float(k+1)/18,2.0),(k+1)*0.43,0.12*sin(k*0.2))
		_branch(crown,new_tip,0.254-k*.005,0.224-k*.005,Color("#916846").lightened((k%3)*0.041))
		crown = new_tip
	for k in 19:
		var t := k*2.4
		var ray := Vector3(cos(t),0,sin(t))
		var side := ray.cross(Vector3.UP)
		var lift := 1.0 + (k%4)*0.88
		var reach := 3.83 - (k%4)*0.32
		var last := crown
		var tint := [Color("#52732d"),Color("#728d37"),Color("#758e32"),Color("#94a93d")][k%4] as Color
		for j in range(1,12):
			var f := j/11.0
			var at := crown + ray*reach*f + Vector3.UP*(lift*f-2.97*f*f)
			var span := (0.14+0.56*sin(PI*f))
			for sign_side in [-1,1]:
				var end: Vector3 = (last+at)*0.5 + side*span*sign_side + ray*(0.22+f*0.25) - Vector3.UP*(span*0.62+0.08)
				_tri(last,at,end,tint)
				_tri(at,end,end+ray*.16,tint.darkened(0.09))
			last = at
	return _finish()


func tree() -> ArrayMesh:
	_branch(Vector3.ZERO,Vector3(0.15,5.7,0),0.43,0.159,Color("#71513c"),9)
	for k in 9:
		var t := k*2.4
		var p := Vector3(cos(t)*1.84,4.34+k*.38,sin(t)*1.84)
		if k==8:
			p = Vector3(0,7.85,0)
		_branch(Vector3(0,2.4+k*0.31,0),p,0.15,0.052,Color("#674938"))
		var tint := Color("#24451b").lightened(_rng.randf_range(0.0,0.093))
		for j in 12:
			var a := TAU*j/12.0
			var b := a+TAU/12.0
			var one := p+Vector3(cos(a)*2.08,.37*sin(a*3.0+float(k)),sin(a)*2.08)
			var two := p+Vector3(cos(b)*2.08,.37*sin(b*3.0+float(k)),sin(b)*2.08)
			_tri(p+Vector3.UP*1.19,one,two,tint)
			_tri(p-Vector3.UP*1.07,one,two,tint.darkened(0.23))
			for q in 4:
				var leaf := one.lerp(two,_rng.randf()) + Vector3.UP*_rng.randf_range(-.46,.58)
				_tri(leaf-Vector3.UP*.28,leaf+Vector3.UP*.31,leaf+Vector3(cos(b)*.36,.23,sin(b)*.42),tint)
	return _finish()


func corn() -> ArrayMesh:
	_branch(Vector3.ZERO,Vector3.UP*2.12,.033,.013,Color("#92a039"),4)
	for i in 9:
		var dir := Vector3(cos(i*2.6),0,sin(i*2.6))
		var base := Vector3.UP*(0.29+i*.183)
		var mid := base+dir*.28+Vector3.UP*.33
		var apex := base+dir*.55+Vector3.UP*(0.13+i*.021)
		var w := dir.cross(Vector3.UP)*.076
		var c := Color("#5c8123").lightened((i%4)*.049)
		_tri(base,mid+w,mid-w,c)
		_tri(mid-w,mid+w,apex,c)
	_branch(Vector3(0,1.1,0),Vector3(.11,1.46,.054),.059,.032,Color("#f6b536"),4)
	for k in 4:
		_tri(Vector3(0,1.96,0),Vector3(0.04,2.09,0.02),Vector3(cos(k*1.57)*.13,2.34,sin(k*1.57)*.13),Color("#eac67b"))
	return _finish()


static func batch(parent: Node3D, shape: Mesh, poses: Array[Transform3D], colors: Array[Color] = []) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = not colors.is_empty()
	multi.mesh = shape
	multi.instance_count = poses.size()
	for i in poses.size():
		multi.set_instance_transform(i,poses[i])
		if multi.use_colors:
			multi.set_instance_color(i,colors[i])
	var result := MultiMeshInstance3D.new()
	result.multimesh = multi
	parent.add_child(result)
	return result
