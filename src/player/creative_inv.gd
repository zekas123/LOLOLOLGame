extends Node

## Креатив-инвентарь (GM-режим, клавиша K или /gm).
## Делает ресурсы/блоки/прочность бесконечными, убирает заготовки и раскладывает
## предметы по структурированным рядам (6x6): инструменты/оружие, станции, блоки, руды, слитки.
## Повторное нажатие K возвращает исходный инвентарь игрока.

const ItemDB := preload("res://src/core/item_db.gd")

const EXCLUDED_IDS: Array[StringName] = [
	&"axe_head", &"axe_head_blank",
	&"pickaxe_head", &"pickaxe_head_blank",
	&"shovel_head", &"shovel_head_blank",
	&"stone_blade", &"stone_blade_blank",
	&"sword_hilt",
]

# Структурированная раскладка сетки 6x6 (по 6 слотов в ряд).
const GM_GRID_LAYOUT: Array[StringName] = [
	# Ряд 1 (0..5): Инструменты и оружие
	&"pickaxe", &"axe", &"shovel", &"stone_spear", &"stone_sword", &"",
	# Ряд 2 (6..11): Станции и постройки
	&"workbench", &"sawmill", &"grindstone", &"furnace", &"chest", &"",
	# Ряд 3 (12..17): Природные блоки и древесина
	&"earth", &"stone", &"wood", &"log", &"boards", &"stick",
	# Ряд 4 (18..23): Руды
	&"coal", &"copper", &"iron", &"silver", &"gold", &"diamond",
	# Ряд 5 (24..29): Самоцветы, базовые слитки и прочее
	&"ruby", &"emerald", &"copper_ingot", &"iron_ingot", &"pebble", &"",
	# Ряд 6 (30..35): Медные слитки Т1–Т5
	&"copper_tier1", &"copper_tier2", &"copper_tier3", &"copper_tier4", &"copper_tier5", &"",
]

var hotbar: Node
var inventory: Node
var _saved_hotbar := []
var _saved_weapon: Dictionary = {}
var _saved_grid := []
var _active := false

func _ready() -> void:
	name = "CreativeInventory"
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

func _make_gm_meta(item_id: StringName) -> Dictionary:
	var meta := {}
	if item_id == &"stone_sword" or item_id in [&"pickaxe", &"axe", &"shovel"]:
		meta["quality"] = 100
	return ItemDB.init_durability_meta(item_id, meta)

func _activate() -> void:
	# Сохраняем оригинал (хотбар + оружие [F] + сетка инвентаря).
	_saved_hotbar.clear()
	for i in 5:
		_saved_hotbar.append(hotbar.get_item(i))
	_saved_weapon = hotbar.get_weapon_item() if hotbar.has_method("get_weapon_item") else {}
	if inventory != null and inventory.has_method("get_save_data"):
		_saved_grid = inventory.get_save_data()

	# Быстрый набор на хотбар + меч в слот [F].
	var quick_bar: Array[StringName] = [&"pickaxe", &"axe", &"shovel", &"stone_spear", &"workbench"]
	for i in 5:
		var qid := quick_bar[i]
		if ItemDB.has(qid):
			var stack := ItemDB.max_stack(qid)
			var amt := 99 if stack > 1 else 1
			hotbar.set_item(i, qid, amt, _make_gm_meta(qid))
		else:
			hotbar.clear_item(i)
	if hotbar.has_method("set_weapon_item") and ItemDB.has(&"stone_sword"):
		hotbar.set_weapon_item(&"stone_sword", 1, _make_gm_meta(&"stone_sword"))

	# Структурированная сетка инвентаря (без заготовок).
	if inventory != null and inventory.has_method("get_grid_size"):
		var size: int = int(inventory.get_grid_size())
		var placed := {}
		for i in size:
			inventory.set_grid_item(i, &"", 0)
		for i in mini(size, GM_GRID_LAYOUT.size()):
			var id := GM_GRID_LAYOUT[i]
			if id == &"" or not ItemDB.has(id) or id in EXCLUDED_IDS:
				continue
			var stack := ItemDB.max_stack(id)
			var amt := 99 if stack > 1 else 1
			inventory.set_grid_item(i, id, amt, _make_gm_meta(id))
			placed[id] = true
		# Любые новые предметы, не указанные в таблице, докладываем в оставшиеся пустые слоты.
		for id in ItemDB.all_ids():
			if id in EXCLUDED_IDS or placed.has(id):
				continue
			var empty_idx := -1
			for i in size:
				var cur: Dictionary = inventory.get_grid_item(i)
				if cur.get("id", &"") == &"" or int(cur.get("count", 0)) <= 0:
					empty_idx = i
					break
			if empty_idx < 0:
				break
			var stack := ItemDB.max_stack(id)
			var amt := 99 if stack > 1 else 1
			inventory.set_grid_item(empty_idx, id, amt, _make_gm_meta(id))
			placed[id] = true

func _deactivate() -> void:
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
	if hotbar.has_method("set_weapon_item") and hotbar.has_method("clear_weapon_item"):
		var wid := StringName(_saved_weapon.get("id", &""))
		if wid != &"":
			var wmeta: Dictionary = _saved_weapon.get("meta", {}) if _saved_weapon.get("meta") is Dictionary else {}
			hotbar.set_weapon_item(wid, 1, wmeta)
		else:
			hotbar.clear_weapon_item()
	if inventory != null and inventory.has_method("load_save_data"):
		inventory.load_save_data(_saved_grid)
	_saved_hotbar.clear()
	_saved_weapon = {}
	_saved_grid = []
