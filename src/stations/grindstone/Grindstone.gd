extends StaticBody3D
## Шлифовальный станок: 3 слота (0 — Сырьё, 1 — Готово, 2 — Отбраковка).
##
## Перерабатывает камень в 1–4 камушка и доводит слитки меди по тирам:
##   Тир 5 -> Тир 4 (75%)
##   Тир 4 -> Тир 3 (55%)
##   Тир 3 -> Тир 2 (35%)
##   Тир 2 -> Тир 1 (18%)
## При неудаче шлифовки меди в слот «Отбраковка» падает `copper_ingot`
## («Медная крица»), из 2 штук которой в печи выплавляется новый слиток.

const PICKUP_ITEM_ID := &"grindstone"
const STATION_ID := &"grindstone"
const SLOT_COUNT := 3

const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

## Показатель кривой качества станка: q = clampi(int(floor(1 + 100 * u^k)), 1, 100).
## На этом примитивном каменном станке k = 2.5 (большинство лезвий в сколах, 93+ редкость ~3.3%, 100 — ~0.4%).
## У будущих улучшенных станков достаточно уменьшить эту переменную (например, 1.2 или 0.7).
@export_range(0.4, 8.0, 0.1) var blade_quality_exponent: float = 2.5
## Пониженный шанс успешной повторной переточки уже готового каменного лезвия (по умолчанию 35%).
@export_range(0.05, 0.95, 0.05) var blade_regrind_chance: float = 0.35

const SHARPEN_BLANKS := {
	&"stone_blade_blank": &"stone_blade",
	&"pickaxe_head_blank": &"pickaxe_head",
	&"axe_head_blank": &"axe_head",
	&"shovel_head_blank": &"shovel_head",
}
const SHARPENED_PARTS := {
	&"stone_blade": true,
	&"pickaxe_head": true,
	&"axe_head": true,
	&"shovel_head": true,
}

const RECIPES := {
	&"stone": {
		"success_id": &"pebble",
		"min_amount": 1,
		"max_amount": 4,
		"chance": 1.0,
		"fail_id": &"",
		"time": 1.4,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"stone_blade_blank": {
		"success_id": &"stone_blade",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 1.0,
		"fail_id": &"",
		"time": 2.2,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"pickaxe_head_blank": {
		"success_id": &"pickaxe_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 1.0,
		"fail_id": &"",
		"time": 2.2,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"axe_head_blank": {
		"success_id": &"axe_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 1.0,
		"fail_id": &"",
		"time": 2.2,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"shovel_head_blank": {
		"success_id": &"shovel_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 1.0,
		"fail_id": &"",
		"time": 2.0,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"stone_blade": {
		"success_id": &"stone_blade",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.35,
		"fail_id": &"pebble",
		"fail_max_amount": 2,
		"time": 2.4,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"pickaxe_head": {
		"success_id": &"pickaxe_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.35,
		"fail_id": &"pebble",
		"fail_max_amount": 2,
		"time": 2.4,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"axe_head": {
		"success_id": &"axe_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.35,
		"fail_id": &"pebble",
		"fail_max_amount": 2,
		"time": 2.4,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"shovel_head": {
		"success_id": &"shovel_head",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.35,
		"fail_id": &"pebble",
		"fail_max_amount": 2,
		"time": 2.2,
		"tier_from": 0,
		"tier_to": 0,
	},
	&"copper_tier5": {
		"success_id": &"copper_tier4",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.75,
		"fail_id": &"copper_ingot",
		"time": 1.6,
		"tier_from": 5,
		"tier_to": 4,
	},
	&"copper_tier4": {
		"success_id": &"copper_tier3",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.55,
		"fail_id": &"copper_ingot",
		"time": 1.9,
		"tier_from": 4,
		"tier_to": 3,
	},
	&"copper_tier3": {
		"success_id": &"copper_tier2",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.35,
		"fail_id": &"copper_ingot",
		"time": 2.2,
		"tier_from": 3,
		"tier_to": 2,
	},
	&"copper_tier2": {
		"success_id": &"copper_tier1",
		"min_amount": 1,
		"max_amount": 1,
		"chance": 0.18,
		"fail_id": &"copper_ingot",
		"time": 2.6,
		"tier_from": 2,
		"tier_to": 1,
	},
}

var _slots: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

var _working := false
var _auto_batch := false
var _active_input_id: StringName = &""
var _active_input_meta: Dictionary = {}
var _progress := 0.0
var _duration := 1.5

var _session_success := 0
var _session_fail := 0
var _last_event_text := ""
var _last_event_kind := "info" # "info" | "success" | "fail"
var _event_seq := 0


func _ready() -> void:
	add_to_group("placed_structures")
	_rng.randomize()
	_ensure_slots()


func _ensure_slots() -> void:
	while _slots.size() < SLOT_COUNT:
		_slots.append({"id": &"", "count": 0, "meta": {}})


func get_pickup_item_id() -> StringName:
	return PICKUP_ITEM_ID


func get_station_id() -> StringName:
	return STATION_ID


func get_slot_count() -> int:
	return SLOT_COUNT


func is_empty() -> bool:
	_ensure_slots()
	if _working and _active_input_id != &"":
		return false
	for slot in _slots:
		if StringName(slot.get("id", &"")) != &"" and int(slot.get("count", 0)) > 0:
			return false
	return true


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if _working:
		_progress += delta / maxf(_duration, 0.1)
		if _progress >= 1.0:
			_finish_active_item()
			if _auto_batch:
				if not _begin_next_item():
					_auto_batch = false
		return

	if _auto_batch:
		if not _begin_next_item():
			_auto_batch = false


# ---------------------------------------------------------------------------
# Управление обработкой
# ---------------------------------------------------------------------------

## Запустить обработку ровно 1 предмета из входного слота.
func start_single() -> bool:
	_auto_batch = false
	if _working:
		return false
	return _begin_next_item()


## Запустить автоматическую обработку всей пачки во входном слоте.
func start_batch() -> bool:
	if _working:
		_auto_batch = true
		return true
	if _begin_next_item():
		_auto_batch = true
		return true
	_auto_batch = false
	return false


## Остановить авто-повтор пачки (текущий предмет дошлифуется до конца).
func stop_batch() -> void:
	_auto_batch = false


func can_start() -> bool:
	if _working:
		return false
	return get_blocker_reason().is_empty() and _has_valid_input()


func roll_blade_quality() -> int:
	var u := _rng.randf()
	var k := maxf(0.1, blade_quality_exponent)
	return clampi(int(floor(1.0 + 100.0 * pow(u, k))), 1, 100)


func get_blade_quality_exponent() -> float:
	return blade_quality_exponent


func get_blade_regrind_chance() -> float:
	return blade_regrind_chance


func _has_valid_input() -> bool:
	_ensure_slots()
	var in_id := StringName(_slots[0].get("id", &""))
	var in_count := int(_slots[0].get("count", 0))
	if in_id == &"" or in_count <= 0 or not RECIPES.has(in_id):
		return false
	if SHARPENED_PARTS.has(in_id):
		var m: Dictionary = _slots[0].get("meta", {}) if _slots[0].get("meta") is Dictionary else {}
		if int(m.get("quality", 0)) >= 100:
			return false
	return true


## Причина, почему станок сейчас не может начать обработку (пустая строка — всё ок).
func get_blocker_reason() -> String:
	_ensure_slots()
	var in_id := StringName(_slots[0].get("id", &""))
	var in_count := int(_slots[0].get("count", 0))
	if in_id == &"" or in_count <= 0:
		return ""
	if not RECIPES.has(in_id):
		return Loc.t("grindstone.blocker_invalid")
	if SHARPENED_PARTS.has(in_id):
		var m: Dictionary = _slots[0].get("meta", {}) if _slots[0].get("meta") is Dictionary else {}
		if int(m.get("quality", 0)) >= 100:
			return Loc.t("grindstone.ev_blade_max")
	var recipe: Dictionary = RECIPES[in_id]
	var success_id := StringName(recipe.get("success_id", &""))
	var max_amt := int(recipe.get("max_amount", 1))
	if not _slot_can_fit(1, success_id, max_amt):
		return Loc.t("grindstone.blocker_output_full")
	var fail_id := StringName(recipe.get("fail_id", &""))
	var fail_amt := int(recipe.get("fail_max_amount", 1))
	if fail_id != &"" and not _slot_can_fit(2, fail_id, fail_amt):
		return Loc.t("grindstone.blocker_scrap_full")
	return ""


func _begin_next_item() -> bool:
	_ensure_slots()
	if _working:
		return false
	var in_id := StringName(_slots[0].get("id", &""))
	var in_count := int(_slots[0].get("count", 0))
	var in_meta: Dictionary = _slots[0].get("meta", {}) if _slots[0].get("meta") is Dictionary else {}
	if in_id == &"" or in_count <= 0 or not RECIPES.has(in_id):
		return false
	if not get_blocker_reason().is_empty():
		return false

	var recipe: Dictionary = RECIPES[in_id]
	var left := in_count - 1
	if left > 0:
		_slots[0] = {"id": in_id, "count": left, "meta": in_meta.duplicate(true)}
	else:
		_slots[0] = {"id": &"", "count": 0, "meta": {}}

	_active_input_id = in_id
	_active_input_meta = in_meta.duplicate(true)
	_duration = maxf(0.1, float(recipe.get("time", 1.5)))
	_progress = 0.0
	_working = true
	return true


func _finish_active_item() -> void:
	var in_id := _active_input_id
	var in_meta := _active_input_meta.duplicate(true)
	_working = false
	_progress = 0.0
	_active_input_id = &""
	_active_input_meta = {}

	if in_id == &"" or not RECIPES.has(in_id):
		return

	# 1) Первичная заточка каменной заготовки лезвия или наконечника (прогрессивное качество 1..100)
	if SHARPEN_BLANKS.has(in_id):
		var out_id: StringName = SHARPEN_BLANKS[in_id]
		var q := roll_blade_quality()
		var out_meta := {"quality": q}
		_add_to_slot(1, out_id, 1, out_meta)
		_session_success += 1
		var g_name := ItemDB.quality_grade_name(q)
		if q >= 93:
			_push_event(Loc.t("grindstone.ev_blade_ideal", {
				"item": ItemDB.display_name(out_id),
				"quality": q,
				"grade": g_name,
			}), "jackpot")
		else:
			_push_event(Loc.t("grindstone.ev_blade_done", {
				"item": ItemDB.display_name(out_id),
				"quality": q,
				"grade": g_name,
			}), "success")
		return

	# 2) Рискованная повторная переточка уже готового каменного лезвия/наконечника
	if SHARPENED_PARTS.has(in_id):
		var old_q := clampi(int(in_meta.get("quality", 25)), 1, 100)
		var roll_re := _rng.randf()
		if roll_re < blade_regrind_chance:
			var fresh_q := roll_blade_quality()
			var boosted_q := clampi(maxi(old_q + _rng.randi_range(4, 14), fresh_q), 1, 100)
			_add_to_slot(1, in_id, 1, {"quality": boosted_q})
			_session_success += 1
			var g_name := ItemDB.quality_grade_name(boosted_q)
			if boosted_q >= 93:
				_push_event(Loc.t("grindstone.ev_blade_ideal", {
					"item": ItemDB.display_name(in_id),
					"quality": boosted_q,
					"grade": g_name,
				}), "jackpot")
			else:
				_push_event(Loc.t("grindstone.ev_blade_regrind_ok", {
					"old": old_q,
					"quality": boosted_q,
					"grade": g_name,
				}), "success")
		else:
			var pebbles := _rng.randi_range(1, 2)
			_add_to_slot(2, &"pebble", pebbles)
			_session_fail += 1
			_push_event(Loc.t("grindstone.ev_blade_shattered", {
				"old": old_q,
				"item": ItemDB.display_name(&"pebble"),
				"amount": pebbles,
			}), "fail")
		return

	var recipe: Dictionary = RECIPES[in_id]
	var chance := float(recipe.get("chance", 1.0))
	var roll := _rng.randf()

	if roll < chance:
		var success_id := StringName(recipe.get("success_id", &""))
		var min_amt := int(recipe.get("min_amount", 1))
		var max_amt := int(recipe.get("max_amount", 1))
		var amount := _rng.randi_range(min_amt, max_amt) if max_amt > min_amt else min_amt
		_add_to_slot(1, success_id, amount)
		_session_success += 1
		if int(recipe.get("tier_to", 0)) == 1:
			_push_event(Loc.t("grindstone.ev_jackpot", {"item": ItemDB.display_name(success_id)}), "jackpot")
		elif amount > 1:
			_push_event(Loc.t("grindstone.ev_done_multi", {"item": ItemDB.display_name(success_id), "amount": amount}), "success")
		else:
			_push_event(Loc.t("grindstone.ev_success", {"item": ItemDB.display_name(success_id)}), "success")
	else:
		var fail_id := StringName(recipe.get("fail_id", &""))
		if fail_id != &"":
			_add_to_slot(2, fail_id, 1)
		_session_fail += 1
		_push_event(Loc.t("grindstone.ev_fail", {"item": ItemDB.display_name(fail_id)}), "fail")


func _push_event(text: String, kind: String) -> void:
	_last_event_text = text
	_last_event_kind = kind
	_event_seq += 1


# ---------------------------------------------------------------------------
# Быстрый перенос «Готово -> Сырьё» для цепочки тиров (T5 -> T4 -> T3 -> T2 -> T1)
# ---------------------------------------------------------------------------

func can_promote_output() -> bool:
	_ensure_slots()
	if _working:
		return false
	var out_id := StringName(_slots[1].get("id", &""))
	var out_count := int(_slots[1].get("count", 0))
	var out_meta: Dictionary = _slots[1].get("meta", {}) if _slots[1].get("meta") is Dictionary else {}
	if out_id == &"" or out_count <= 0 or not RECIPES.has(out_id):
		return false
	if SHARPENED_PARTS.has(out_id) and int(out_meta.get("quality", 0)) >= 100:
		return false
	var in_id := StringName(_slots[0].get("id", &""))
	var in_count := int(_slots[0].get("count", 0))
	if in_id == &"" or in_count <= 0:
		return true
	var in_meta: Dictionary = _slots[0].get("meta", {}) if _slots[0].get("meta") is Dictionary else {}
	return in_id == out_id and in_meta == out_meta and in_count < ItemDB.max_stack(out_id)


func promote_output_to_input() -> int:
	if not can_promote_output():
		return 0
	var out_id := StringName(_slots[1].get("id", &""))
	var out_count := int(_slots[1].get("count", 0))
	var out_meta: Dictionary = _slots[1].get("meta", {}) if _slots[1].get("meta") is Dictionary else {}
	var in_count := int(_slots[0].get("count", 0))
	var cap := ItemDB.max_stack(out_id)
	var move := mini(out_count, cap - in_count)
	if move <= 0:
		return 0
	_slots[0] = {"id": out_id, "count": in_count + move, "meta": out_meta.duplicate(true)}
	var rem := out_count - move
	if rem > 0:
		_slots[1] = {"id": out_id, "count": rem, "meta": out_meta.duplicate(true)}
	else:
		_slots[1] = {"id": &"", "count": 0, "meta": {}}
	reset_session_stats()
	_push_event(Loc.t("grindstone.ev_promoted", {"item": ItemDB.display_name_for(out_id, out_meta), "count": move}), "info")
	return move


# ---------------------------------------------------------------------------
# Слоты и инвентарь
# ---------------------------------------------------------------------------

func is_valid_input(item_id: StringName) -> bool:
	return RECIPES.has(item_id)


func get_recipe_for(item_id: StringName) -> Dictionary:
	if not RECIPES.has(item_id):
		return {}
	var rec: Dictionary = (RECIPES[item_id] as Dictionary).duplicate(true)
	if SHARPENED_PARTS.has(item_id):
		rec["chance"] = blade_regrind_chance
	return rec


func get_slot(index: int) -> Dictionary:
	_ensure_slots()
	if index < 0 or index >= _slots.size():
		return {"id": &"", "count": 0, "meta": {}}
	return _slots[index].duplicate(true)


func _slot_can_fit(index: int, item_id: StringName, amount: int, meta: Dictionary = {}) -> bool:
	_ensure_slots()
	if item_id == &"" or amount <= 0:
		return true
	var cur_id := StringName(_slots[index].get("id", &""))
	var cur_count := int(_slots[index].get("count", 0))
	if cur_id == &"" or cur_count <= 0:
		return true
	var cap := ItemDB.max_stack(item_id)
	if cap <= 1:
		return false
	var cur_meta: Dictionary = _slots[index].get("meta", {}) if _slots[index].get("meta") is Dictionary else {}
	return cur_id == item_id and cur_meta == meta and cur_count + amount <= cap


func _add_to_slot(index: int, item_id: StringName, count: int, meta: Dictionary = {}) -> void:
	_ensure_slots()
	if index < 0 or index >= _slots.size() or item_id == &"" or count <= 0:
		return
	var cap := ItemDB.max_stack(item_id)
	var cur_count := int(_slots[index].get("count", 0))
	var cur_id := StringName(_slots[index].get("id", &""))
	if cur_id != &"" and cur_id != item_id and cur_count > 0:
		return
	var clean_meta := meta.duplicate(true) if meta != null else {}
	_slots[index] = {"id": item_id, "count": mini(cur_count + count, cap), "meta": clean_meta}


## Кладёт предмет во входной слот (0). Выходные слоты (1 и 2) вручную не принимают.
## Возвращает остаток, который не влез.
func add_item_leftover(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	_ensure_slots()
	if not ItemDB.has(item_id) or amount <= 0 or not RECIPES.has(item_id):
		return amount
	var clean_meta := meta.duplicate(true) if meta != null else {}
	if SHARPENED_PARTS.has(item_id) and int(clean_meta.get("quality", 0)) >= 100:
		return amount

	var cur_id := StringName(_slots[0].get("id", &""))
	var cur_count := int(_slots[0].get("count", 0))
	var cur_meta: Dictionary = _slots[0].get("meta", {}) if _slots[0].get("meta") is Dictionary else {}
	var cap := ItemDB.max_stack(item_id)

	if cur_id != &"" and cur_count > 0 and (cur_id != item_id or cur_meta != clean_meta):
		return amount

	if cur_id == &"" or cur_count <= 0:
		reset_session_stats()

	var space := cap - (cur_count if cur_id == item_id else 0)
	if space <= 0:
		return amount
	var add := mini(amount, space)
	_slots[0] = {"id": item_id, "count": (cur_count if cur_id == item_id else 0) + add, "meta": clean_meta}
	return amount - add


func decrement_slot(index: int, amount: int) -> int:
	_ensure_slots()
	if index < 0 or index >= _slots.size() or amount <= 0:
		return 0
	var item_id := StringName(_slots[index].get("id", &""))
	var count := int(_slots[index].get("count", 0))
	var meta: Dictionary = _slots[index].get("meta", {}) if _slots[index].get("meta") is Dictionary else {}
	if item_id == &"" or count <= 0:
		return 0
	var take := mini(amount, count)
	var rem := count - take
	if rem > 0:
		_slots[index] = {"id": item_id, "count": rem, "meta": meta.duplicate(true)}
	else:
		_slots[index] = {"id": &"", "count": 0, "meta": {}}
	return take


## Забрать всё из станка (включая предмет в процессе шлифовки) в инвентарь игрока.
func clear_station(hotbar: Node, inventory: Node) -> void:
	_ensure_slots()
	_auto_batch = false
	if _working and _active_input_id != &"":
		var active_id := _active_input_id
		var active_meta := _active_input_meta.duplicate(true)
		_working = false
		_progress = 0.0
		_active_input_id = &""
		_active_input_meta = {}
		_return_to_player(active_id, 1, active_meta, hotbar, inventory)

	for i in _slots.size():
		var item_id := StringName(_slots[i].get("id", &""))
		var count := int(_slots[i].get("count", 0))
		var meta: Dictionary = _slots[i].get("meta", {}) if _slots[i].get("meta") is Dictionary else {}
		if item_id == &"" or count <= 0:
			continue
		var left := _return_to_player(item_id, count, meta, hotbar, inventory)
		if left > 0:
			_slots[i] = {"id": item_id, "count": left, "meta": meta.duplicate(true)}
		else:
			_slots[i] = {"id": &"", "count": 0, "meta": {}}
	reset_session_stats()


func _return_to_player(item_id: StringName, count: int, meta: Dictionary, hotbar: Node, inventory: Node) -> int:
	if hotbar != null and hotbar.has_method("add_item_leftover"):
		return int(hotbar.call("add_item_leftover", item_id, count, meta))
	if inventory != null and inventory.has_method("add_item_to_grid"):
		return int(inventory.call("add_item_to_grid", item_id, count, meta))
	return count


# ---------------------------------------------------------------------------
# Геттеры состояния для UI
# ---------------------------------------------------------------------------

func is_working() -> bool:
	return _working


func is_auto_batch() -> bool:
	return _auto_batch


func get_progress() -> float:
	return clampf(_progress, 0.0, 1.0)


func get_active_input_id() -> StringName:
	return _active_input_id


func get_active_input_meta() -> Dictionary:
	return _active_input_meta.duplicate(true)


func get_session_stats() -> Dictionary:
	return {"success": _session_success, "fail": _session_fail}


func reset_session_stats() -> void:
	_session_success = 0
	_session_fail = 0


func get_last_event() -> Dictionary:
	return {
		"text": _last_event_text,
		"kind": _last_event_kind,
		"seq": _event_seq,
	}
