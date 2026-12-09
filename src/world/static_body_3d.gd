extends StaticBody3D
## Дерево: держит несколько ударов, затем полностью исчезает и отдаёт
## 10 брёвен в хотбар игрока.

const LOG_DROP := 10

@export var max_health: int = 10
var current_health: int
var _hit_tween: Tween = null

func _ready() -> void:
	current_health = max_health
	add_to_group("choppable_trees")

func take_damage(amount: int = 1) -> void:
	current_health -= amount

	# Покачивание родительской модели при ударе (один активный твин, без лагов).
	var parent_tree = get_parent()
	if parent_tree is Node3D and _hit_tween == null:
		_hit_tween = create_tween()
		_hit_tween.tween_property(parent_tree, "scale", parent_tree.scale * 1.05, 0.05)
		_hit_tween.tween_property(parent_tree, "scale", parent_tree.scale, 0.05)
		_hit_tween.tween_callback(_clear_hit_tween)

	if current_health <= 0:
		chop_down()

func _clear_hit_tween() -> void:
	_hit_tween = null

func chop_down() -> void:
	_give_logs(LOG_DROP)
	get_parent().queue_free()

## Отдаёт брёвна в хотбар игрока.
func _give_logs(amount: int) -> void:
	var hotbar := _find_hotbar(get_tree().root)
	if hotbar != null and hotbar.has_method("add_item"):
		hotbar.add_item(&"log", amount)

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
