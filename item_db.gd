extends RefCounted
## Единый реестр предметов и инструментов.
##
## Вся игра завязана на строковый id предмета (`StringName`). Чтобы добавить
## новый предмет, достаточно дописать запись в ITEMS — остальной код
## (хотбар, инвентарь, копание, постановка) подхватит её автоматически.
##
## Схема записи:
##   name        — человекочитаемое имя (тултипы, отладка)
##   icon        — Texture2D для слота
##   kind        — "block" | "tool" | "material"
##   max_stack   — сколько штук в одном слоте (по умолчанию DEFAULT_MAX_STACK)
##
## kind == "block" — блок, который можно поставить:
##   block_type  — тип вокселя из voxel_terrain.gd:
##                 1 = GRASS, 2 = DIRT, 3 = STONE, 4 = WOOD
##
## kind == "tool" — инструмент:
##   tool = {
##       voxel_types — какие типы вокселей копает ([] — не копает)
##       chops_trees — рубит ли деревья
##       power       — сила удара (урон дереву / блоков за удар)
##       cooldown    — пауза между ударами в секундах
##   }
##
## kind == "material" — ресурс без применения (руды и т.п.).
##
## kind == "placeable" — объект, который ставится в мир как отдельная 3D-сцена:
##   scene      — путь к PackedScene (например, верстак)
##   place_size — габариты объекта в юнитах мира (X, Y, Z) для проверки места
##
## Пример расширения:
##   1. Добавь запись в ITEMS (например, &"hoe" с kind "tool").
##   2. Для нового типа добычи укажи voxel_types или chops_trees.
##   3. Больше ничего менять не нужно.

const DEFAULT_MAX_STACK := 999

const ITEMS := {
	# --- Блоки (можно ставить) ---
	&"earth": {
		"name": "Земля",
		"icon": preload("res://assets/items/earn.png"),
		"kind": "block",
		"block_type": 2, # DIRT
	},
	&"stone": {
		"name": "Камень",
		"icon": preload("res://assets/items/stone.png"),
		"kind": "block",
		"block_type": 3, # STONE
	},
	&"wood": {
		"name": "Дерево",
		"icon": preload("res://assets/items/wood.png"),
		"kind": "block",
		"block_type": 4, # WOOD
	},

	# --- Палки (материал для крафта, выбивается из деревьев рукой) ---
	&"stick": {
		"name": "Палка",
		"icon": preload("res://assets/items/stick.png"),
		"kind": "material",
	},
	&"log": {
		"name": "Бревно",
		"icon": preload("res://assets/items/wood.png"),
		"kind": "material",
	},
	&"boards": {
		"name": "Доски",
		"icon": preload("res://assets/items/boards.png"),
		"kind": "material",
	},
	&"pebble": {
		"name": "Камушек",
		"icon": preload("res://assets/items/Pebble.png"),
		"kind": "material",
	},

	# --- Руды (материалы, добываются киркой) ---
	&"coal": {
		"name": "Уголь",
		"icon": preload("res://assets/items/coal.png"),
		"kind": "material",
	},
	&"iron": {
		"name": "Железо",
		"icon": preload("res://assets/items/iron.png"),
		"kind": "material",
	},
	&"silver": {
		"name": "Серебро",
		"icon": preload("res://assets/items/silver.png"),
		"kind": "material",
	},
	&"gold": {
		"name": "Золото",
		"icon": preload("res://assets/items/gold.png"),
		"kind": "material",
	},
	&"ruby": {
		"name": "Рубин",
		"icon": preload("res://assets/items/ruby.png"),
		"kind": "material",
	},
	&"emerald": {
		"name": "Изумруд",
		"icon": preload("res://assets/items/emerald.png"),
		"kind": "material",
	},
	&"diamond": {
		"name": "Алмаз",
		"icon": preload("res://assets/items/diamond.png"),
		"kind": "material",
	},

	# --- Постройки (ставятся отдельной 3D-сценой) ---
	&"workbench": {
		"name": "Верстак",
		"icon": preload("res://assets/items/workbench.png"),
		"kind": "placeable",
		"max_stack": 99,
		"scene": "res://Workbench.tscn",
		"place_size": Vector3(90.0, 98.0, 108.0),
	},
	&"sawmill": {
		"name": "Пилорама",
		"icon": preload("res://assets/items/workbench.png"),
		"kind": "placeable",
		"max_stack": 99,
		"scene": "res://Sawmill.tscn",
		"place_size": Vector3(400.0, 400.0, 480.0),
	},
	&"grindstone": {
		"name": "Шлифовальный станок",
		"icon": preload("res://assets/items/workbench.png"),
		"kind": "placeable",
		"max_stack": 99,
		"scene": "res://Grindstone.tscn",
		"place_size": Vector3(100.0, 100.0, 120.0),
	},

	# --- Инструменты ---
	&"shovel": {
		"name": "Каменная лопата",
		"icon": preload("res://assets/tools/Shovel.png"),
		"kind": "tool",
		"max_stack": 1,
		"tool": {
			"voxel_types": [1, 2], # GRASS + DIRT
			"chops_trees": false,
			"power": 1,
			"cooldown": 0.45,
		},
	},
	&"pickaxe": {
		"name": "Каменная кирка",
		"icon": preload("res://assets/tools/Pickaxe.png"),
		"kind": "tool",
		"max_stack": 1,
		"tool": {
			"voxel_types": [3, 5, 6, 7, 8, 9, 10, 11], # STONE + все руды
			"chops_trees": false,
			"power": 1,
			"cooldown": 0.45,
		},
	},
	&"axe": {
		"name": "Каменный топор",
		"icon": preload("res://assets/tools/axe.png"),
		"kind": "tool",
		"max_stack": 1,
		"tool": {
			"voxel_types": [], # деревья рубятся флагом chops_trees
			"chops_trees": true,
			"power": 1,
			"cooldown": 0.45,
		},
	},
}


# ---------------------------------------------------------------------------
# Общие свойства
# ---------------------------------------------------------------------------

static func has(id: StringName) -> bool:
	return ITEMS.has(id)

static func get_def(id: StringName) -> Dictionary:
	return ITEMS.get(id, {})

static func icon(id: StringName) -> Texture2D:
	return ITEMS.get(id, {}).get("icon", null)

static func display_name(id: StringName) -> String:
	return String(ITEMS.get(id, {}).get("name", str(id)))

static func kind(id: StringName) -> String:
	return String(ITEMS.get(id, {}).get("kind", ""))

static func max_stack(id: StringName) -> int:
	return int(ITEMS.get(id, {}).get("max_stack", DEFAULT_MAX_STACK))

static func is_block_item(id: StringName) -> bool:
	return kind(id) == "block"

static func is_tool_item(id: StringName) -> bool:
	return kind(id) == "tool"

static func is_placeable_item(id: StringName) -> bool:
	return kind(id) == "placeable"

## Сцена, которую нужно создать при установке предмета (или null).
static func placeable_scene(id: StringName) -> PackedScene:
	var path: String = String(ITEMS.get(id, {}).get("scene", ""))
	if path.is_empty():
		return null
	return load(path) as PackedScene

## Габариты устанавливаемого объекта в юнитах мира.
static func placeable_size(id: StringName) -> Vector3:
	return ITEMS.get(id, {}).get("place_size", Vector3(100.0, 100.0, 100.0))


# ---------------------------------------------------------------------------
# Блоки
# ---------------------------------------------------------------------------

static func block_type(id: StringName) -> int:
	return int(ITEMS.get(id, {}).get("block_type", 0))


# ---------------------------------------------------------------------------
# Инструменты
# ---------------------------------------------------------------------------

static func tool_data(id: StringName) -> Dictionary:
	return ITEMS.get(id, {}).get("tool", {})

## Какие типы вокселей копает инструмент (копия массива).
static func tool_voxel_types(id: StringName) -> Array:
	var types: Array = tool_data(id).get("voxel_types", [])
	return types.duplicate()

static func tool_chops_trees(id: StringName) -> bool:
	return bool(tool_data(id).get("chops_trees", false))

static func tool_power(id: StringName) -> int:
	return int(tool_data(id).get("power", 1))

static func tool_cooldown(id: StringName) -> float:
	return float(tool_data(id).get("cooldown", 0.45))

## Может ли инструмент копать данный тип вокселя.
static func tool_can_mine_voxel(id: StringName, voxel_type: int) -> bool:
	if not is_tool_item(id):
		return false
	return voxel_type in tool_voxel_types(id)
