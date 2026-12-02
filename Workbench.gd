extends StaticBody3D
## Установленный верстак. Его можно поставить, а потом забрать обратно:
## ЛКМ рукой или любым инструментом по верстаку возвращает предмет в инвентарь.

const PICKUP_ITEM_ID := &"workbench"
const STATION_ID := &"workbench"

func _ready() -> void:
	add_to_group("placed_structures")

## id предмета, который вернётся в инвентарь при разборе постройки.
func get_pickup_item_id() -> StringName:
	return PICKUP_ITEM_ID

## Какой интерфейс открывать по ПКМ. Сейчас это верстак.
func get_station_id() -> StringName:
	return STATION_ID
