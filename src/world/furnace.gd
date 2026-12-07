extends PlacedStructure
## Плавильная печь: 3 слота (топливо, руда, результат).
## Слот 0 — топливо (stick/wood/boards/coal), слот 1 — руда, слот 2 — результат.
## В слот 2 нельзя положить вручную. 1 топливо = 1 плавка (1 руда -> 1 результат).
## Топливо сжигается → энергия → тратится на плавку. Если энергии нет — пауза.

const SLOT_COUNT := 3
const ItemDB := preload("res://src/core/item_db.gd")

const SMELT_TIME := 10.0
const SMELT_ENERGY_PER_SEC := 10.0

# Рецепты плавки: руда -> результат. Добавлять новые руды сюда.
var _smelting_recipes := {
	&"iron": &"iron_ingot",
}

var _slots: Array[Dictionary] = []
var _fuel_energy: float = 0.0
var _max_fuel_energy: float = 0.0
var _smelt_progress: float = 0.0
var _is_smelting: bool = false
var _ore_in_process: int = 0          # 0 или 1 — руда в процессе плавки
var _current_ore_id: StringName = &"" # Какая руда плавится сейчас


func _ready() -> void:
	super()
	_ensure_slots()


func _ensure_slots() -> void:
	while _slots.size() < SLOT_COUNT:
		_slots.append({"id": &"", "count": 0})


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	# 1. Руда в процессе и энергия есть — плавим (даже без топлива в слоте 0).
	if _ore_in_process > 0 and _fuel_energy > 0.0:
		_fuel_energy = maxf(_fuel_energy - delta * SMELT_ENERGY_PER_SEC, 0.0)
		_smelt_progress += delta / SMELT_TIME

		if _smelt_progress >= 1.0:
			# Готово — добавляем результат в слот 2.
			var result_id: StringName = _smelting_recipes.get(_current_ore_id, &"")
			var result_slot := _slots[2]
			var result_count := int(result_slot.get("count", 0))
			var cap := ItemDB.max_stack(result_id)
			_slots[2] = {"id": result_id, "count": mini(result_count + 1, cap)}

			_smelt_progress = 0.0
			_ore_in_process = 0
			_current_ore_id = &""
			_is_smelting = false
			# Остаток энергии НЕ сгорает — используется для следующей руды.
		return

	# 2. Руда в процессе, энергия кончилась — берём следующее топливо из слота 0.
	if _ore_in_process > 0 and _fuel_energy <= 0.0:
		var fuel_slot := _slots[0]
		var fuel_id := StringName(fuel_slot.get("id", &""))
		var fuel_count := int(fuel_slot.get("count", 0))
		if fuel_count > 0:
			_slots[0] = {"id": fuel_id, "count": fuel_count - 1}
			if _slots[0].get("count", 0) <= 0:
				_slots[0] = {"id": &"", "count": 0}
			_fuel_energy = _fuel_energy_value(fuel_id)
			_max_fuel_energy = _fuel_energy
			_is_smelting = true
			# Продолжаем ту же руду с того же прогресса.
			return
		else:
			# Топлива нет — ждём, пока игрок положит.
			_is_smelting = false
			return

	# 3. Руды не в процессе — начинаем новую плавку.
	if _ore_in_process <= 0:
		var ore_slot := _slots[1]
		var ore_id := StringName(ore_slot.get("id", &""))
		var ore_count := int(ore_slot.get("count", 0))

		if ore_count > 0:
			var result_id: StringName = _smelting_recipes.get(ore_id, &"")
			if result_id != &"":
				# Если есть остаток энергии — используем его, топливо не тратим.
				if _fuel_energy <= 0.0:
					# Нужно новое топливо из слота 0.
					var fuel_slot := _slots[0]
					var fuel_id := StringName(fuel_slot.get("id", &""))
					var fuel_count := int(fuel_slot.get("count", 0))
					if fuel_count > 0:
						_slots[0] = {"id": fuel_id, "count": fuel_count - 1}
						if _slots[0].get("count", 0) <= 0:
							_slots[0] = {"id": &"", "count": 0}
						_fuel_energy = _fuel_energy_value(fuel_id)
					else:
						# Топлива нет и энергии нет — ждём.
						return

				# Тратим 1 руду.
				_slots[1] = {"id": ore_id, "count": ore_count - 1}
				if _slots[1].get("count", 0) <= 0:
					_slots[1] = {"id": &"", "count": 0}

				_max_fuel_energy = _fuel_energy
				_ore_in_process = 1
				_current_ore_id = ore_id
				_is_smelting = true
				_smelt_progress = 0.0


# ---------------------------------------------------------------------------
# Интерфейс для окна печи
# ---------------------------------------------------------------------------

func get_slot_count() -> int:
	return SLOT_COUNT


func get_slot(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return {"id": &"", "count": 0}
	return _slots[index].duplicate()


## Установить слот. Слот 2 (результат) не принимает предметы вручную.
func set_slot(index: int, item_id: StringName, count: int) -> void:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return
	if index == 2:
		return
	if item_id == &"" or count <= 0:
		_slots[index] = {"id": &"", "count": 0}
		return
	var cap := ItemDB.max_stack(item_id)
	_slots[index] = {"id": item_id, "count": mini(count, cap)}


## Уменьшить слот (забор предметов, работает и со слотом результата).
func decrement_slot(index: int, amount: int) -> int:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return 0
	var item_id := StringName(_slots[index].get("id", &""))
	var count := int(_slots[index].get("count", 0))
	if item_id == &"" or count <= 0 or amount <= 0:
		return 0
	var take := mini(amount, count)
	_slots[index] = {"id": item_id, "count": count - take}
	if _slots[index].get("count", 0) <= 0:
		_slots[index] = {"id": &"", "count": 0}
	return take


## Добавить предмет в любой слот (внутреннее, включая результат).
func _add_to_slot(index: int, item_id: StringName, count: int) -> void:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return
	if item_id == &"" or count <= 0:
		return
	var cap := ItemDB.max_stack(item_id)
	var current := int(_slots[index].get("count", 0))
	_slots[index] = {"id": item_id, "count": mini(current + count, cap)}


## Добавить предмет в подходящий слот (топливо или руда). Слот 2 не принимает.
func add_item_leftover(item_id: StringName, amount: int) -> int:
	_ensure_slots()
	if not ItemDB.has(item_id) or amount <= 0:
		return amount
	var left := amount

	var valid_slots := []
	if item_id == &"stick" or item_id == &"wood" or item_id == &"boards" or item_id == &"coal":
		valid_slots.append(0)
	elif _smelting_recipes.has(item_id):
		valid_slots.append(1)

	if valid_slots.is_empty():
		return amount

	var cap := ItemDB.max_stack(item_id)

	for si in valid_slots:
		if left <= 0:
			break
		if _slots[si].get("id", &"") != item_id:
			continue
		var current := int(_slots[si].get("count", 0))
		if current >= cap:
			continue
		var add := mini(left, cap - current)
		_slots[si]["count"] = current + add
		left -= add

	for si in valid_slots:
		if left <= 0:
			break
		if _slots[si].get("id", &"") != &"":
			continue
		var add := mini(left, cap)
		_slots[si] = {"id": item_id, "count": add}
		left -= add

	return left


func get_fuel_ratio() -> float:
	if _max_fuel_energy <= 0.0:
		return 0.0
	return clampf(_fuel_energy / _max_fuel_energy, 0.0, 1.0)


func get_smelt_progress() -> float:
	return clampf(_smelt_progress, 0.0, 1.0)


func is_smelting() -> bool:
	return _is_smelting


func _fuel_energy_value(item_id: StringName) -> float:
	match item_id:
		&"stick": return 15.0
		&"wood": return 30.0
		&"boards": return 25.0
		&"coal": return 200.0
		_: return 0.0


## Очистить печь: всё возвращается в инвентарь, состояние сбрасывается.
func clear_furnace(hotbar: Node, inventory: Node) -> void:
	_ensure_slots()
	for i in _slots.size():
		var item := _slots[i]
		var item_id := StringName(item.get("id", &""))
		var count := int(item.get("count", 0))
		if item_id != &"" and count > 0:
			_slots[i] = {"id": &"", "count": 0}
			_return_item(item_id, count, hotbar, inventory)

	_is_smelting = false
	_smelt_progress = 0.0
	_fuel_energy = 0.0
	_max_fuel_energy = 0.0
	_ore_in_process = 0
	_current_ore_id = &""


func _return_item(item_id: StringName, count: int, hotbar: Node, inventory: Node) -> void:
	if hotbar != null and hotbar.has_method("add_item_leftover"):
		hotbar.call("add_item_leftover", item_id, count)
	elif inventory != null and inventory.has_method("add_item_to_grid"):
		inventory.call("add_item_to_grid", item_id, count)
