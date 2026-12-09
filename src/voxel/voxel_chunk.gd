@tool
extends StaticBody3D
## Один чанк воксельного террейна: меш + коллизия.
## Данные вокселей живут в voxel_terrain.gd, чанк только рисует и отдаёт физику.

var terrain: Node3D
var chunk_coord := Vector2i.ZERO
var mesh_instance: MeshInstance3D
var collision_shape: CollisionShape3D
var material: Material

func setup(p_terrain: Node3D, coord: Vector2i, p_material: Material) -> void:
	terrain = p_terrain
	chunk_coord = coord
	material = p_material
	add_to_group("voxel_terrain")

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	add_child(mesh_instance)

	collision_shape = CollisionShape3D.new()
	collision_shape.name = "Collision"
	add_child(collision_shape)

func rebuild() -> void:
	# Ручная пересборка в главном потоке (копание, редактор). Первичная генерация идёт в потоках.
	apply_data(terrain.build_chunk_arrays(chunk_coord))

## Применяет готовые массивы меша и коллизии (вызывать только из главного потока).
func apply_data(data: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.vertices
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_COLOR] = data.colors
	arrays[Mesh.ARRAY_INDEX] = data.indices

	var mesh := ArrayMesh.new()
	if not data.indices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
	mesh_instance.mesh = mesh

	if data.faces.size() >= 3:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(data.faces)
		collision_shape.shape = shape
	else:
		collision_shape.shape = null

func dig_at(world_point: Vector3, world_normal: Vector3, allowed_types: Array = [], custom_radius: float = -1.0) -> Dictionary:
	return terrain.dig_at(world_point, world_normal, allowed_types, custom_radius)

func get_voxel_type_at(world_point: Vector3, world_normal: Vector3) -> int:
	return terrain.get_voxel_type_at(world_point, world_normal)

func place_at(world_point: Vector3, world_normal: Vector3, block_type: int) -> bool:
	return terrain.place_at(world_point, world_normal, block_type)
