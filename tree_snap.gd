@tool
extends Node3D
## Ставит объект (дерево) на поверхность воксельного террейна.
## Работает и в редакторе, и в игре: находит террейн и поднимает/опускает
## узел так, чтобы его основание стояло на земле.

func _ready() -> void:
	add_to_group("terrain_snap")
	call_deferred("_snap")


func _snap() -> void:
	var tree := get_tree()
	if tree == null:
		return
	# Ищем террейн внутри своей сцены, а не во всём дереве редактора.
	var start: Node = tree.current_scene
	if start == null:
		start = owner
	if start == null:
		start = tree.root
	var terrain := _find_terrain(start)
	if terrain == null:
		return

	var x := global_position.x
	var z := global_position.z
	var top := -1
	for y in range(int(terrain.world_height) - 1, -1, -1):
		var wp := Vector3(x, (y + 0.5) * float(terrain.voxel_size), z)
		if terrain.is_solid_world(wp):
			top = y
			break
	if top >= 0:
		global_position.y = float(top + 1) * float(terrain.voxel_size)


func _find_terrain(node: Node) -> Node:
	if node == null:
		return null
	if node.has_method("is_solid_world"):
		return node
	for child in node.get_children():
		var found := _find_terrain(child)
		if found != null:
			return found
	return null
