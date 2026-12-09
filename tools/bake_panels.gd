extends SceneTree
## Regenerate small triangles for local metal folds. Original GLBs remain untouched.
func _initialize() -> void:
	for vehicle in ["roadster","cybertruck"]:
		var scene := (load("res://assets/"+vehicle+".glb") as PackedScene).instantiate()
		for part in scene.get_node("Shell").get_children():
			if not part is MeshInstance3D: continue
			var mesh: Mesh = part.mesh
			var data := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			if not ids.size():
				for j in vertices.size(): ids.append(j)
			var tri := SurfaceTool.new()
			tri.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(0,ids.size(),3):
				var a := ids[i]
				var b := ids[i+1]
				var c := ids[i+2]
				_split(tri,vertices[a],vertices[b],vertices[c],normals[a],normals[b],normals[c],0)
			tri.index()
			var dense := tri.commit()
			var output: String = "res://assets/panels/"+vehicle+"-"+str(part.name)+".res"
			print(output," ",dense.surface_get_array_len(0))
			if ResourceSaver.save(dense,output,ResourceSaver.FLAG_COMPRESS)!=OK:
				quit(1)
				return
		scene.free()
	quit()


func _split(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,x: Vector3,y: Vector3,z: Vector3,depth: int) -> void:
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	if depth<14 and maxf(ab,maxf(bc,ca))>.0121:
		if bc>ab and bc>=ca:
			_split(st,b,c,a,y,z,x,depth)
		elif ca>ab and ca>bc:
			_split(st,c,a,b,z,x,y,depth)
		else:
			var mid := (a+b)*.5
			var normal := (x+y).normalized()
			_split(st,a,mid,c,x,normal,z,depth+1)
			_split(st,mid,b,c,normal,y,z,depth+1)
		return
	st.set_normal(x)
	st.add_vertex(a)
	st.set_normal(y)
	st.add_vertex(b)
	st.set_normal(z)
	st.add_vertex(c)
