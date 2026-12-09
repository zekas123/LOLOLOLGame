extends RefCounted
## Реестр рецептов крафта.
##
## Чтобы добавить новый рецепт — просто допиши словарь в RECIPES:
##
## {
##     "id": &"уникальный_id",          # id самого рецепта
##     "result": &"item_id",            # что получится (id из item_db.gd)
##     "amount": 1,                     # сколько получится за раз
##     "ingredients": {&"stick": 1},     # что потратится: {id: количество}
##     "success_chance": 0.9,           # шанс успеха 0..1
##     "craft_time": 1.5,               # сколько секунд идёт создание
##     "station": &"inventory",         # где крафтить: "inventory" | "workbench"
## }
##
## station = &"inventory"  — карточка в окне «ПЕРСОНАЖ».
## station = &"workbench"  — карточка в интерфейсе верстака (ПКМ по верстаку).
##
## Название и иконку UI берёт из item_db.gd по полю result.
## Больше ничего править не нужно: карточка появится в нужном окне сама.

const RECIPES := [
	# --- Крафт в инвентаре ---
	{
		"id": &"stone_spear",
		"result": &"stone_spear",
		"amount": 1,
		"ingredients": {&"stick": 2, &"pebble": 2},
		"success_chance": 0.85,
		"craft_time": 1.5,
		"station": &"inventory",
	},
	{
		"id": &"workbench",
		"result": &"workbench",
		"amount": 1,
		"ingredients": {&"stick": 1, &"pebble": 1},
		"success_chance": 0.9,
		"craft_time": 1.5,
		"station": &"inventory",
	},
	{
		"id": &"sawmill",
		"result": &"sawmill",
		"amount": 1,
		"ingredients": {&"axe": 1, &"log": 4},
		"success_chance": 1.0,
		"craft_time": 1.5,
		"station": &"inventory",
	},

	# --- Крафт на верстаке (заготовки каменных инструментов под заточку) ---
	{
		"id": &"shovel_head_blank",
		"result": &"shovel_head_blank",
		"amount": 1,
		"ingredients": {&"stone": 1, &"pebble": 2},
		"success_chance": 0.9,
		"craft_time": 1.8,
		"station": &"workbench",
	},
	{
		"id": &"axe_head_blank",
		"result": &"axe_head_blank",
		"amount": 1,
		"ingredients": {&"stone": 2, &"pebble": 2},
		"success_chance": 0.85,
		"craft_time": 2.0,
		"station": &"workbench",
	},
	{
		"id": &"pickaxe_head_blank",
		"result": &"pickaxe_head_blank",
		"amount": 1,
		"ingredients": {&"stone": 3, &"pebble": 2},
		"success_chance": 0.85,
		"craft_time": 2.0,
		"station": &"workbench",
	},
	{
		"id": &"grindstone",
		"result": &"grindstone",
		"amount": 1,
		"ingredients": {&"stone": 1, &"pebble": 4},
		"success_chance": 1.0, # шлифовальный станок — 100%
		"craft_time": 1.5,
		"station": &"workbench",
	},
	{
		"id": &"chest",
		"result": &"chest",
		"amount": 1,
		"ingredients": {&"boards": 4},
		"success_chance": 1.0,
		"craft_time": 1.5,
		"station": &"workbench",
	},
	{
		"id": &"stone_blade_blank",
		"result": &"stone_blade_blank",
		"amount": 1,
		"ingredients": {&"stone": 2, &"pebble": 2},
		"success_chance": 0.9,
		"craft_time": 2.0,
		"station": &"workbench",
	},
	{
		"id": &"furnace",
		"result": &"furnace",
		"amount": 1,
		"ingredients": {&"stone": 2, &"boards": 2},
		"success_chance": 1.0,
		"craft_time": 1.5,
		"station": &"inventory",
	},

	# --- Крафт на пилораме ---
	{
		"id": &"log_to_sticks",
		"result": &"stick",
		"amount": 3,
		"ingredients": {&"log": 1},
		"success_chance": 1.0,
		"craft_time": 2.0,
		"station": &"sawmill",
	},
	{
		"id": &"log_to_boards",
		"result": &"boards",
		"amount": 1,
		"ingredients": {&"log": 1},
		"success_chance": 1.0,
		"craft_time": 2.0,
		"station": &"sawmill",
	},
	{
		"id": &"sword_hilt",
		"result": &"sword_hilt",
		"amount": 1,
		"ingredients": {&"log": 1, &"stick": 2},
		"success_chance": 1.0,
		"craft_time": 2.0,
		"station": &"sawmill",
	},
	{
		"id": &"tool_handle",
		"result": &"tool_handle",
		"amount": 1,
		"ingredients": {&"log": 1, &"stick": 2},
		"success_chance": 1.0,
		"craft_time": 2.0,
		"station": &"sawmill",
	},

	# --- Крафт на шлифовальном станке ---
	{
		"id": &"stone_to_pebbles",
		"result": &"pebble",
		"amount": 1,
		"ingredients": {&"stone": 1},
		"success_chance": 1.0,
		"craft_time": 1.5,
		"station": &"grindstone",
	},
]


## Все рецепты (для отладки/общих нужд).
static func all() -> Array:
	return RECIPES

## Рецепты, которые показываются в окне «ПЕРСОНАЖ».
static func inventory_recipes() -> Array:
	return _for_station(&"inventory")

## Рецепты, которые показываются в интерфейсе верстака.
static func workbench_recipes() -> Array:
	return _for_station(&"workbench")

static func _for_station(station: StringName) -> Array:
	var result := []
	for recipe in RECIPES:
		# Старые рецепты без station считаем инвентарными.
		if StringName(recipe.get("station", &"inventory")) == station:
			result.append(recipe)
	return result

## Рецепты, которые показываются в интерфейсе пилорамы.
static func sawmill_recipes() -> Array:
	return _for_station(&"sawmill")

## Рецепты, которые показываются в интерфейсе шлифовального станка.
static func grindstone_recipes() -> Array:
	return _for_station(&"grindstone")
static func find(id: StringName) -> Dictionary:
	for recipe in RECIPES:
		if recipe.get("id", &"") == id:
			return recipe
	return {}
