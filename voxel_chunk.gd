extends StaticBody3D
## Один чанк воксельного террейна: меш + коллизия.
## Данные вокселей живут в voxel_terrain.gd, чанк только рисует и отдаёт физику.

var terrain: Node3D
var chunk_coord := Vector2i.ZERO
var mesh_instance: MeshInstance3D
var collision_shape: CollisionShape3D
var materials: Dictionary = {}  # тип вокселя -> Material

func setup(p_terrain: Node3D, coord: Vector2i, p_materials: Dictionary) -> void:
	terrain = p_terrain
	chunk_coord = coord
	materials = p_materials
	add_to_group("voxel_terrain")

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	add_child(mesh_instance)

	collision_shape = CollisionShape3D.new()
	collision_shape.name = "Collision"
	add_child(collision_shape)

func rebuild() -> void:
	var data: Dictionary = terrain.build_chunk_arrays(chunk_coord)

	var mesh := ArrayMesh.new()
	var has_surface := false
	for type in data.keys():
		var d: Dictionary = data[type] as Dictionary
		if d["indices"].size() == 0:
			continue
		has_surface = true

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = d["vertices"]
		arrays[Mesh.ARRAY_NORMAL] = d["normals"]
		arrays[Mesh.ARRAY_COLOR] = d["colors"]
		arrays[Mesh.ARRAY_INDEX] = d["indices"]

		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surf_idx := mesh.get_surface_count() - 1
		if materials.has(type):
			mesh.surface_set_material(surf_idx, materials[type])

	mesh_instance.mesh = mesh if has_surface else null

	if data.size() > 0:
		# Собираем все faces для коллизии из всех поверхностей.
		var all_faces := PackedVector3Array()
		for type in data.keys():
			var d: Dictionary = data[type] as Dictionary
			for f in d["faces"]:
				all_faces.append(f)
		if all_faces.size() >= 3:
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(all_faces)
			collision_shape.shape = shape
		else:
			collision_shape.shape = null
	else:
		collision_shape.shape = null

func dig_at(world_point: Vector3, world_normal: Vector3, allowed_types: Array = []) -> Dictionary:
	return terrain.dig_at(world_point, world_normal, allowed_types)

func get_voxel_type_at(world_point: Vector3, world_normal: Vector3) -> int:
	return terrain.get_voxel_type_at(world_point, world_normal)

func place_at(world_point: Vector3, world_normal: Vector3, block_type: int) -> bool:
	return terrain.place_at(world_point, world_normal, block_type)
