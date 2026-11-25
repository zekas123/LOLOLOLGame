extends StaticBody3D
## Дерево: держит несколько ударов, затем падает и отдаёт древесину в хотбар.

const WOOD_TEX := preload("res://assets/items/wood.png")
const WOOD_DROP := 10

@export var max_health: int = 3
var current_health: int

func _ready() -> void:
	current_health = max_health
	add_to_group("choppable_trees")

func take_damage(amount: int = 1) -> void:
	current_health -= amount

	# Покачивание родительской модели при ударе
	var parent_tree = get_parent()
	var tween = create_tween()
	tween.tween_property(parent_tree, "scale", parent_tree.scale * 1.05, 0.05)
	tween.tween_property(parent_tree, "scale", parent_tree.scale, 0.05)

	if current_health <= 0:
		chop_down()

func chop_down() -> void:
	_give_wood(WOOD_DROP)
	get_parent().queue_free()

## Отдаёт древесину в хотбар игрока (он живёт в другом поддереве сцены).
func _give_wood(amount: int) -> void:
	var hotbar := _find_hotbar(get_tree().root)
	if hotbar != null and hotbar.has_method("add_item"):
		hotbar.add_item(WOOD_TEX, amount)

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
