extends PlacedStructure
## Сундук-контейнер: хранит до 27 стеков.
##
## Содержимое живёт на самом объекте в мире. Окно сундука
## (`chest_ui.gd`) читает и меняет слоты через методы этого скрипта.

const SLOT_COUNT := 27
const ItemDB := preload("res://src/core/item_db.gd")

var _slots: Array[Dictionary] = []


func _ready() -> void:
	super()
	_ensure_slots()


func _ensure_slots() -> void:
	while _slots.size() < SLOT_COUNT:
		_slots.append({"id": &"", "count": 0, "meta": {}})


func get_slot_count() -> int:
	return SLOT_COUNT


## Содержимое слота (копия).
func get_slot(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return {"id": &"", "count": 0, "meta": {}}
	return _slots[index].duplicate(true)


func set_slot(index: int, item_id: StringName, count: int, meta: Dictionary = {}) -> void:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return
	if item_id == &"" or count <= 0:
		_slots[index] = {"id": &"", "count": 0, "meta": {}}
		return
	var clean_meta := meta.duplicate(true) if meta != null else {}
	_slots[index] = {"id": item_id, "count": mini(count, ItemDB.max_stack(item_id)), "meta": clean_meta}


## Кладёт предметы в свободные слоты. Возвращает остаток, который не влез.
func add_item(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	_ensure_slots()
	if not ItemDB.has(item_id) or amount <= 0:
		return amount
	var clean_meta := meta.duplicate(true) if meta != null else {}
	var cap := ItemDB.max_stack(item_id)
	var left := amount

	if cap > 1:
		for i in _slots.size():
			if left <= 0:
				break
			if _slots[i].get("id", &"") != item_id:
				continue
			var slot_meta: Dictionary = _slots[i].get("meta", {}) if _slots[i].get("meta") is Dictionary else {}
			if slot_meta != clean_meta:
				continue
			var current := int(_slots[i].get("count", 0))
			if current >= cap:
				continue
			var add := mini(left, cap - current)
			_slots[i]["count"] = current + add
			left -= add

	for i in _slots.size():
		if left <= 0:
			break
		if _slots[i].get("id", &"") != &"":
			continue
		var add := mini(left, cap)
		_slots[i] = {"id": item_id, "count": add, "meta": clean_meta.duplicate(true)}
		left -= add

	return left


func is_empty() -> bool:
	_ensure_slots()
	for item in _slots:
		if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
			return false
	return true
