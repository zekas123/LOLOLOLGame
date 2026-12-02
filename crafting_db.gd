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
		"id": &"workbench",
		"result": &"workbench",
		"amount": 1,
		"ingredients": {&"stick": 1, &"stone": 1},
		"success_chance": 0.9,
		"craft_time": 1.5,
		"station": &"inventory",
	},

	# --- Крафт на верстаке ---
	{
		"id": &"shovel",
		"result": &"shovel",
		"amount": 1,
		"ingredients": {&"stick": 1, &"stone": 1},
		"success_chance": 0.9, # каменная лопата — 90%
		"craft_time": 1.5,
		"station": &"workbench",
	},
	{
		"id": &"axe",
		"result": &"axe",
		"amount": 1,
		"ingredients": {&"stick": 1, &"stone": 1},
		"success_chance": 0.7, # каменный топор — 70%
		"craft_time": 1.5,
		"station": &"workbench",
	},
	{
		"id": &"pickaxe",
		"result": &"pickaxe",
		"amount": 1,
		"ingredients": {&"stick": 1, &"stone": 1},
		"success_chance": 0.5, # каменная кирка — 50%
		"craft_time": 1.5,
		"station": &"workbench",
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

## Найти рецепт по id (пустой словарь, если не найден).
static func find(id: StringName) -> Dictionary:
	for recipe in RECIPES:
		if recipe.get("id", &"") == id:
			return recipe
	return {}
