class_name RallyArt
extends RefCounted


static func material(color: Color, roughness: float = 0.78, metal: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	result.metallic = metal
	return result


static func luminous(color: Color, strength: float = 1.0) -> StandardMaterial3D:
	var result: StandardMaterial3D = material(color, 0.35)
	result.emission_enabled = true
	result.emission = color
	result.emission_energy_multiplier = strength
	return result


static func box(
	parent: Node3D, where: Vector3, size: Vector3, paint: Material
) -> MeshInstance3D:
	var primitive := BoxMesh.new()
	primitive.size = size
	return mesh(parent, where, primitive, paint)


static func cylinder(
	parent: Node3D, where: Vector3, radius: float, length: float, paint: Material, sides: int = 12
) -> MeshInstance3D:
	var primitive := CylinderMesh.new()
	primitive.top_radius = radius
	primitive.bottom_radius = radius
	primitive.height = length
	primitive.radial_segments = sides
	primitive.rings = 0
	return mesh(parent, where, primitive, paint)


static func beam(
	parent: Node3D, start: Vector3, finish: Vector3, width: float, paint: Material
) -> MeshInstance3D:
	var line: Vector3 = finish - start
	var piece: MeshInstance3D = box(
		parent, (start + finish) * 0.5, Vector3(width, width, line.length()), paint
	)
	var up: Vector3 = Vector3.FORWARD if absf(line.normalized().y) > 0.99 else Vector3.UP
	piece.basis = Basis.looking_at(line, up)
	return piece


static func mesh(
	parent: Node3D, where: Vector3, geometry: Mesh, paint: Material
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = paint
	instance.position = where
	parent.add_child(instance)
	return instance


static func panel(
	parent: Node3D, corners: PackedVector3Array, paint: Material
) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(1, corners.size() - 1):
		surface.add_vertex(corners[0])
		surface.add_vertex(corners[index])
		surface.add_vertex(corners[index + 1])
	surface.generate_normals()
	return mesh(parent, Vector3.ZERO, surface.commit(), paint)


static func solid_box(parent: Node3D, where: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = where
	body.collision_layer = 4
	body.set_meta("impact_surface","tree" if maxf(size.x,size.z)<1.25 else "wall")
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var geometry := BoxShape3D.new()
	geometry.size = size
	shape.shape = geometry
	body.add_child(shape)
	parent.add_child(body)
	return body
