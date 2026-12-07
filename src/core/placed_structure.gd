@tool
class_name PlacedStructure
extends StaticBody3D
## Универсальная постройка, созданная плагином «Item Creator».
##
## Отличие от ручных Workbench.gd / Sawmill.gd / Grindstone.gd: id предмета
## и станции хранятся в экспортируемых полях, а не в константах. Поэтому одна
## сцена-шаблон подходит для любого нового устанавливаемого предмета.
##
## По ЛКМ постройка возвращается в инвентарь, по ПКМ открывается интерфейс,
## если `station_id` совпадает с одним из существующих (workbench/sawmill/…).

@export var pickup_item_id: StringName = &""
@export var station_id: StringName = &""


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("placed_structures")


## id предмета, который вернётся в инвентарь при разборе постройки.
func get_pickup_item_id() -> StringName:
	return pickup_item_id


## Какой интерфейс открывать по ПКМ (пусто — никакой).
func get_station_id() -> StringName:
	return station_id
