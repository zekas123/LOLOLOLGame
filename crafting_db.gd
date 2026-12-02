extends RefCounted
## Реестр рецептов крафта.
##
## Чтобы добавить новый рецепт — просто допиши словарь в RECIPES:
##
## {
##     "id": &"уникальный_id",          # id самого рецепта
##     "result": &"item_id",            # что получится (id из item_db.gd)
##     "amount": 1,                     # сколько получится за раз
##     "ingredients": {&"wood": 1},     # что потратится: {id: количество}
##     "success_chance": 0.9,           # шанс успеха 0..1
##     "craft_time": 1.5,               # сколько секунд идёт создание
## }
##
## Название и иконку UI берёт из item_db.gd по полю result.
## Больше ничего править не нужно: карточка рецепта появится в окне
## «ПЕРСОНАЖ» автоматически.

const RECIPES := [
	{
		"id": &"workbench",
		"result": &"workbench",
		"amount": 1,
		"ingredients": {&"wood": 1, &"stone": 1},
		"success_chance": 0.9,
		"craft_time": 1.5,
	},
]

## Все рецепты (для построения UI).
static func all() -> Array:
	return RECIPES

## Найти рецепт по id (пустой словарь, если не найден).
static func find(id: StringName) -> Dictionary:
	for recipe in RECIPES:
		if recipe.get("id", &"") == id:
			return recipe
	return {}
