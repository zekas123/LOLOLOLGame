extends StaticBody3D
## Установленный шлифовальный станок. Её можно поставить, а потом забрать обратно:
## ЛКМ рукой или любым инструментом по станку возвращает предмет в инвентарь.

const PICKUP_ITEM_ID := &"grindstone"
const STATION_ID := &"grindstone"

func _ready() -> void:
	add_to_group("placed_structures")

## id предмета, который вернётся в инвентарь при разборе постройки.
func get_pickup_item_id() -> StringName:
	return PICKUP_ITEM_ID

## Какой интерфейс открывать по ПКМ. Сейчас это шлифовальный станок.
func get_station_id() -> StringName:
	return STATION_ID
