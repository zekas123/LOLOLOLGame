extends StaticBody3D
## Дерево: два состояния — целое дерево и пень.
## Состояние 1: целое дерево (здоровье max_health). При срубании отдаёт древесину,
## обрезается под корень (оставляя 15% высоты) и переходит в состояние 2 — пень.
## Состояние 2: пень (здоровье 1). Ещё один удар удаляет пень полностью.

const WOOD_DROP := 10
# Остаточная высота пня в долях от исходной (0.15 = 15%).
const STUMP_HEIGHT := 0.15

@export var max_health: int = 3
var current_health: int
# 1 = целое дерево, 2 = пень.
var tree_state: int = 1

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
	if tree_state == 1:
		# Первый сруб: отдаём древесину и обрезаем дерево под пень.
		_give_wood(WOOD_DROP)
		_cut_to_stump()
		tree_state = 2
		current_health = 1 # пень ломается одним ударом
	else:
		# Пень: удаляем полностью.
		_give_wood(int(WOOD_DROP / 2))
		get_parent().queue_free()

## Обрезает дерево под пень: оставляет только STUMP_HEIGHT от высоты.
func _cut_to_stump() -> void:
	var parent_tree = get_parent()
	if parent_tree is Node3D:
		var s = parent_tree.scale
		parent_tree.scale = Vector3(s.x, STUMP_HEIGHT, s.z)

## Отдаёт древесину в хотбар игрока (он живёт в другом поддереве сцены).
func _give_wood(amount: int) -> void:
	var hotbar := _find_hotbar(get_tree().root)
	if hotbar != null and hotbar.has_method("add_item"):
		hotbar.add_item(&"wood", amount)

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
