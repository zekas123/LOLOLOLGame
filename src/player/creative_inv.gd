extends Node

## Тестовый инвентарь (креатив). Висит на Character как отдельный узел.
## K — подменяет хотбар + сетку инвентаря на все предметы из ItemDB
## (стакаемые ×128, нестакаемые ×1). Повторное K возвращает оригинал обратно.

const ItemDB := preload("res://src/core/item_db.gd")

var hotbar: Node
var inventory: Node
var _saved_hotbar := []
var _saved_grid := []
var _active := false

func _ready() -> void:
	var char: Node = get_parent()
	hotbar = char.get_node_or_null("Hotbar")
	inventory = char.get_node_or_null("Inventory")

## Включён ли креатив (GM-режим) прямо сейчас. Нужно чату для /gm.
func is_active() -> bool:
	return _active

func toggle() -> void:
	if hotbar == null:
		return
	if _active:
		_deactivate()
	else:
		_activate()
	_active = not _active

func _activate() -> void:
	# Сохраняем оригинал один раз (хотбар + сетка инвентаря).
	if _saved_hotbar.size() == 0:
		for i in 5:
			_saved_hotbar.append(hotbar.get_item(i))
		if inventory != null and inventory.has_method("get_save_data"):
			_saved_grid = inventory.get_save_data()
	# Очищаем хотбар.
	for i in 5:
		hotbar.clear_item(i)
	# Очищаем сетку инвентаря.
	if inventory != null and inventory.has_method("get_grid_size"):
		var size: int = int(inventory.get_grid_size())
		for i in size:
			inventory.set_grid_item(i, &"", 0)
	# Выдаём все предметы из игры.
	var ids := ItemDB.all_ids()
	for item_id in ids:
		var stack := ItemDB.max_stack(item_id)
		var amount := 99 if stack > 1 else 1
		var meta := ItemDB.init_durability_meta(item_id)
		hotbar.add_item(item_id, amount, meta)

func _deactivate() -> void:
	# Возвращаем хотбар.
	for i in 5:
		var item = {}
		if i < _saved_hotbar.size():
			item = _saved_hotbar[i]
		var id: StringName = item.get("id", &"")
		var count: int = int(item.get("count", 0))
		var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
		if id != &"" and count > 0:
			hotbar.set_item(i, id, count, meta)
		else:
			hotbar.clear_item(i)
	# Возвращаем сетку инвентаря.
	if inventory != null and inventory.has_method("load_save_data"):
		inventory.load_save_data(_saved_grid)
