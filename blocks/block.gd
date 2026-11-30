extends StaticBody3D
## Один отдельный блок-сцена: можно ставить визуально в редакторе
## как дерево, ломать инструментом, получать дроп.

@export var block_type: int = 2  # 1=GRASS, 2=DIRT, 3=STONE, 4=WOOD
@export var item_drop: StringName = &"stone"  # что выпадает при разрушении
@export var max_health: int = 1
var current_health: int

const VOXEL_SIZE := 100.0

var _base_scale := Vector3.ONE

func _ready() -> void:
	current_health = max_health
	# Блок сам задаёт свой размер: сцена-куб 1×1×1 масштабируется до вокселя.
	_base_scale = Vector3.ONE * VOXEL_SIZE
	scale = _base_scale
	add_to_group("placeable_blocks")

func take_damage(amount: int = 1) -> void:
	current_health -= amount

	var tween = create_tween()
	tween.tween_property(self, "scale", _base_scale * 1.05, 0.05)
	tween.tween_property(self, "scale", _base_scale, 0.05)

	if current_health <= 0:
		_break()

func _break() -> void:
	_give_drop()
	queue_free()

func _give_drop() -> void:
	var hotbar := _find_hotbar(get_tree().root)
	if hotbar != null and hotbar.has_method("add_item"):
		hotbar.add_item(item_drop, 1)

func _find_hotbar(node: Node) -> Node:
	if node == null:
		return null
	if node.name == "Hotbar" and node.has_method("add_item"):
		return node
	for child in node.get_children():
		var found := _find_hotbar(child)
		if found != null:
			return found
	return null
