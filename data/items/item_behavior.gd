class_name ItemBehavior
extends RefCounted
## Базовый класс для скрипта предмета.
##
## Создай скрипт с `extends ItemBehavior` (или `extends "res://data/items/item_behavior.gd"`),
## назначь его в поле `behavior` ресурса предмета — и `character.gd` вызовет
## `on_use`, когда игрок нажмёт ЛКМ с этим предметом в руке.
##
## Плагин «Item Creator» умеет создавать такую заготовку автоматически.
##
## Пример:
##   extends ItemBehavior
##
##   func on_use(character: Node, item_id: StringName) -> bool:
##       print("использовал ", item_id)
##       return true
##
## Возвращай `true`, если действие обработано (предмет «израсходован» логикой
## игры не будет — решай сам, что делать с количеством).


## Вызывается по ЛКМ, если предмет не блок, не инструмент и не постройка.
## `character` — игрок (Node3D), можно кастовать к своему типу.
func on_use(_character: Node, _item_id: StringName) -> bool:
	return false
