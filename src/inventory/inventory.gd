extends CanvasLayer
## Инвентарь в духе CRMP-меню: слева персонаж и снаряжение, справа сетка слотов.
##
## Это ДВА независимых окна: «ПЕРСОНАЖ» и «ИНВЕНТАРЬ». Каждое таскается за
## свою шапку, у каждого свой замочек, который возвращает только это окно на
## его штатное место и фиксирует его.
##
## Игра при этом НЕ встаёт на паузу: персонаж продолжает бегать, просто мышь
## отпущена для UI.

const SLOT_SIZE := 86.0
const SLOT_GAP := 10
const GRID_COLUMNS := 6
const GRID_ROWS := 8
# Блок «СНАРЯЖЕНИЕ» он же хотбар: 5 слотов, как в HUD справа.
const HOTBAR_SLOTS := 5
const HOTBAR_SLOT_SIZE := 52.0
const HOTBAR_GAP := 6

const HotbarSlot := preload("res://src/inventory/hotbar_slot.gd")
const ItemDB := preload("res://src/core/item_db.gd")
const CraftingDB := preload("res://src/core/crafting_db.gd")
const Loc := preload("res://src/core/loc.gd")

const CHAR_WINDOW_SIZE := Vector2(380.0, 566.0)
const INV_WINDOW_SIZE := Vector2(620.0, 566.0)
const WINDOW_GAP := 16.0
# Суммарный габарит пары — только для расчёта стартовой раскладки.
const WINDOW_SIZE := Vector2(1016.0, 566.0)

# --- Палитра ---
const PANEL_BG := Color(0.075, 0.08, 0.10, 0.98)
const PANEL_BORDER := Color(0.20, 0.21, 0.27, 1.0)
const SLOT_BG := Color(0.10, 0.105, 0.13, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const SLOT_BORDER_HOVER := Color(0.50, 0.55, 0.95, 1.0)
const DARK_BG := Color(0.05, 0.055, 0.07, 1.0)
const TEXT := Color(0.91, 0.92, 0.97, 1.0)
const MUTED := Color(0.55, 0.57, 0.66, 1.0)

var _root: Control
var _char_window: PanelWindow
var _inv_window: PanelWindow
var _windows: Array[PanelWindow] = []
var _is_open := false
var _slots: Array[Panel] = []
# Реальное содержимое сетки: {id, count}. Слоты _slots только рисуют его.
var _grid_items: Array[Dictionary] = []
var _hotbar: Node
var _hotbar_slots: Array[Panel] = []
var _weapon_slot_ui: HotbarSlot = null
var _active_hotbar := 0
var _inv_scroll: ScrollContainer
var _craft_scroll: ScrollContainer

# Состояние перетаскивания предмета по слотам инвентаря.
var _drag_index := -1
var _drag_item: Dictionary = {}
var _drag_source := ""          # "hotbar" | "inventory"
var _drag_offset := Vector2.ZERO
var _drag_icon: TextureRect

# --- Крафт ---
var _craft_cards: Array[Dictionary] = []
var _craft_status: Label
var _craft_overlay: Control
var _craft_confirm_label: Label
var _craft_confirm_info: Label
var _craft_pending: Dictionary = {}
var _craft_busy := false
var _craft_recipe_id: StringName = &""
var _craft_time_left := 0.0
var _craft_time_total := 0.0
var _craft_progress: ProgressBar
var _craft_status_timer := 0.0
var _craft_rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_craft_rng.randomize()
	_build()
	_ensure_grid_items()
	for i in _grid_items.size():
		_refresh_grid_slot(i)
	_bind_hotbar()
	_refresh_craft_cards()
	_root.visible = false
	var loc_node := get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_signal("locale_changed"):
		loc_node.connect("locale_changed", _on_locale_changed)


func _on_locale_changed(_locale: String) -> void:
	var was_open := _is_open
	if _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null
	_windows.clear()
	_slots.clear()
	_hotbar_slots.clear()
	_weapon_slot_ui = null
	_craft_cards.clear()
	_build()
	for i in _grid_items.size():
		_refresh_grid_slot(i)
	_sync_weapon_slot()
	if _hotbar != null:
		_apply_hotbar_selection(_hotbar.get_selected())
		for i in _hotbar_slots.size():
			_sync_hotbar_slot(i)
	_refresh_craft_cards()
	_root.visible = was_open
	if was_open:
		_place_windows()

## Тикает прогресс крафта. Работает и при закрытом инвентаре, чтобы
## начатое создание не пропадало.
func _process(delta: float) -> void:
	if _craft_busy:
		_craft_time_left -= delta
		if _craft_progress != null:
			_craft_progress.value = 100.0 * clampf(
				1.0 - _craft_time_left / maxf(_craft_time_total, 0.001), 0.0, 1.0)
		if _craft_time_left <= 0.0:
			_finish_craft()

	if _craft_status_timer > 0.0:
		_craft_status_timer -= delta
		if _craft_status_timer <= 0.0 and _craft_status != null:
			_craft_status.text = ""


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func is_open() -> bool:
	return _is_open

func open() -> void:
	if _is_open:
		return
	# Станции и инвентарь одновременно не показываем.
	var parent := get_parent()
	if parent != null:
		for ui_name in ["WorkbenchUI", "SawmillUI", "GrindstoneUI", "ChestUI", "FurnaceUI", "SwordAssemblyUI", "WorldsUI"]:
			var ui := parent.get_node_or_null(ui_name)
			if ui != null and ui.has_method("is_open") and ui.is_open() and ui.has_method("close"):
				ui.close()
	_is_open = true
	_root.visible = true
	_place_windows()
	_refresh_craft_cards()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# В окне есть тот же ряд слотов — HUD на время прячем.
	_set_hotbar_hud_visible(false)

func close() -> void:
	if _craft_overlay != null:
		_craft_overlay.visible = false
	_craft_pending = {}
	if not _is_open:
		_root.visible = false
		_set_hotbar_hud_visible(true)
		return
	_is_open = false
	_root.visible = false
	for window in _windows:
		window.dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_hotbar_hud_visible(true)

func toggle() -> void:
	if _is_open:
		close()
	else:
		open()

## Ручки окон — на случай, если понадобится дёргать их извне (тесты, туториал).
func get_character_window() -> Control:
	return _char_window.node

func get_inventory_window() -> Control:
	return _inv_window.node

## Положить иконку в слот сетки (на будущее, когда появятся предметы).
func set_slot(index: int, icon: Texture2D, count: int = 0) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index]
	var tex := slot.get_node_or_null("Icon") as TextureRect
	if tex == null:
		tex = TextureRect.new()
		tex.name = "Icon"
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.offset_left = 8.0
		tex.offset_top = 8.0
		tex.offset_right = -8.0
		tex.offset_bottom = -8.0
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(tex)
	tex.texture = icon

	var lbl := slot.get_node("Count") as Label
	lbl.text = str(count) if count > 0 else ""
	lbl.visible = count > 0

func clear_slot(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index]
	var tex := slot.get_node_or_null("Icon") as TextureRect
	if tex != null:
		tex.texture = null
	var lbl := slot.get_node("Count") as Label
	lbl.text = ""
	lbl.visible = false


# ---------------------------------------------------------------------------
# Хранилище сетки (переполнение хотбара)
# ---------------------------------------------------------------------------

## Кладёт предмет в сетку. Возвращает остаток, который не поместился.
func add_item_to_grid(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	_ensure_grid_items()
	if not ItemDB.has(item_id) or amount <= 0:
		return amount

	var clean_meta := meta.duplicate(true) if meta != null else {}
	var cap := ItemDB.max_stack(item_id)
	var left := amount

	# 1. Докладываем в существующий стек (только при совпадающих meta).
	if cap > 1:
		for i in _grid_items.size():
			if left <= 0:
				break
			if _grid_items[i].get("id", &"") != item_id:
				continue
			var slot_meta: Dictionary = _grid_items[i].get("meta", {}) if _grid_items[i].get("meta") is Dictionary else {}
			if slot_meta != clean_meta:
				continue
			var current := int(_grid_items[i].get("count", 0))
			if current >= cap:
				continue
			var add := mini(left, cap - current)
			_grid_items[i]["count"] = current + add
			_refresh_grid_slot(i)
			left -= add

	# 2. Занимаем пустые слоты.
	for i in _grid_items.size():
		if left <= 0:
			break
		if _grid_items[i].get("id", &"") != &"":
			continue
		var add := mini(left, cap)
		_grid_items[i] = {"id": item_id, "count": add, "meta": clean_meta.duplicate(true)}
		_refresh_grid_slot(i)
		left -= add

	_refresh_craft_cards()
	return left

## Содержимое слота сетки (копия).
func get_grid_item(index: int) -> Dictionary:
	_ensure_grid_items()
	if index < 0 or index >= _grid_items.size():
		return {"id": &"", "count": 0, "meta": {}}
	return _grid_items[index].duplicate(true)

## Количество слотов в сетке инвентаря.
func get_grid_size() -> int:
	_ensure_grid_items()
	return _grid_items.size()

## Записать предмет в конкретный слот сетки (используется окном сундука и станками).
func set_grid_item(index: int, item_id: StringName, count: int, meta: Dictionary = {}) -> void:
	_ensure_grid_items()
	if index < 0 or index >= _grid_items.size():
		return
	if item_id == &"" or count <= 0:
		_grid_items[index] = {"id": &"", "count": 0, "meta": {}}
	else:
		var clean_meta := meta.duplicate(true) if meta != null else {}
		_grid_items[index] = {
			"id": item_id,
			"count": mini(count, ItemDB.max_stack(item_id)),
			"meta": clean_meta,
		}
	_refresh_grid_slot(index)
	_refresh_craft_cards()

func _ensure_grid_items() -> void:
	var wanted := maxi(_slots.size(), GRID_COLUMNS * GRID_ROWS)
	while _grid_items.size() < wanted:
		_grid_items.append({"id": &"", "count": 0, "meta": {}})

func _refresh_grid_slot(index: int) -> void:
	if index < 0 or index >= _grid_items.size() or index >= _slots.size():
		return
	var item := _grid_items[index]
	var item_id: StringName = item.get("id", &"")
	var count := int(item.get("count", 0))
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	var icon := ItemDB.icon_for(item_id, meta)
	var slot := _slots[index] as HotbarSlot
	if icon == null or count <= 0:
		slot.clear_item()
		slot.tooltip_text = ""
	else:
		slot.set_item(icon, count, meta)
		slot.tooltip_text = ItemDB.tooltip_for(item_id, meta)

## Сохранить содержимое сетки инвентаря в массив (для сохранения между мирами).
func get_save_data() -> Array:
	var data := []
	for i in _grid_items.size():
		var item := _grid_items[i]
		var entry := {"id": String(item.get("id", &"")), "count": int(item.get("count", 0))}
		var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
		if not m.is_empty():
			entry["meta"] = m.duplicate(true)
		data.append(entry)
	return data

## Загрузить содержимое сетки инвентаря из массива (после смены мира).
func load_save_data(data: Array) -> void:
	if data == null or not data is Array:
		return
	_ensure_grid_items()
	for i in _grid_items.size():
		if i < data.size():
			var item = data[i]
			var id = StringName(item.get("id", &""))
			var count = int(item.get("count", 0))
			var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
			if id != &"" and count > 0:
				_grid_items[i] = {"id": id, "count": count, "meta": m.duplicate(true)}
			else:
				_grid_items[i] = {"id": &"", "count": 0, "meta": {}}
			_refresh_grid_slot(i)
	_refresh_craft_cards()

## Полностью очищает сетку инвентаря (команда /delinv).
func clear_all() -> void:
	_ensure_grid_items()
	for i in _grid_items.size():
		_grid_items[i] = {"id": &"", "count": 0, "meta": {}}
		_refresh_grid_slot(i)
	_refresh_craft_cards()

## Очистить слот сетки без обновления _grid_items (используется при перетаскивании).
func _clear_grid_slot(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index] as HotbarSlot
	slot.clear_item()
	slot.tooltip_text = ""
	if index < _grid_items.size():
		_grid_items[index] = {"id": &"", "count": 0, "meta": {}}

## Пытается сложить два стека одного предмета.
## Возвращает {"merged": итоговое_количество, "remainder": что_не_поместилось}
## Если предметы разные, нестакаемые или с разными meta — возвращает пустой словарь (для swap).
func _try_merge_items(a: Dictionary, b: Dictionary) -> Dictionary:
	var id_a := StringName(a.get("id", &""))
	var id_b := StringName(b.get("id", &""))
	if id_a == &"" or id_b == &"" or id_a != id_b:
		return {}
	var cap := ItemDB.max_stack(id_a)
	if cap <= 1:
		return {}
	var meta_a: Dictionary = a.get("meta", {}) if a.get("meta") is Dictionary else {}
	var meta_b: Dictionary = b.get("meta", {}) if b.get("meta") is Dictionary else {}
	if meta_a != meta_b:
		return {}
	var total := int(a.get("count", 0)) + int(b.get("count", 0))
	if total <= cap:
		return {"merged": total, "remainder": 0}
	return {"merged": cap, "remainder": total - cap}


# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Открытый чат забирает ввод: Tab, Esc и мышь не должны трогать инвентарь,
	# пока игрок печатает команду.
	if _chat_open():
		return
	# Перетаскивание окон: события ловим здесь, чтобы окно не отставало,
	# даже когда курсор уходит за его пределы.
	if _is_open and event is InputEventMouseMotion:
		for window in _windows:
			if not window.dragging:
				continue
			window.node.position += (event as InputEventMouseMotion).relative
			window.moved = true
			_clamp_window(window)
			get_viewport().set_input_as_handled()
			return

	# Колесико мыши — скролл инвентаря
	if _is_open and event is InputEventMouseButton and not _is_craft_confirm_open():
		var mb_wheel := event as InputEventMouseButton
		match mb_wheel.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if _craft_scroll != null \
					and _craft_scroll.get_global_rect().has_point(mb_wheel.position):
					_craft_scroll.scroll_vertical -= 40
					get_viewport().set_input_as_handled()
				elif _inv_scroll != null:
					_inv_scroll.scroll_vertical -= 60
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if _craft_scroll != null \
					and _craft_scroll.get_global_rect().has_point(mb_wheel.position):
					_craft_scroll.scroll_vertical += 40
					get_viewport().set_input_as_handled()
				elif _inv_scroll != null:
					_inv_scroll.scroll_vertical += 60
					get_viewport().set_input_as_handled()

	# Переносим иконку перетаскивания за курсором.
	if _is_open and event is InputEventMouseMotion and _drag_index >= 0:
		_drag_icon.position = event.position - _drag_offset
		get_viewport().set_input_as_handled()
		return

	# Начало перетаскивания при нажатии ЛКМ на слоте (проверяем все слоты
	# через get_global_rect, чтобы не зависеть от того, какой слот получил событие).
	if _is_open and event is InputEventMouseButton and not _is_craft_confirm_open():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and _drag_index < 0:
			var rmb_item_id: StringName = &""
			var g_idx := _find_slot_under_cursor(mb.position)
			if g_idx >= 0:
				var gi := get_grid_item(g_idx)
				if int(gi.get("count", 0)) > 0:
					rmb_item_id = StringName(gi.get("id", &""))
			if rmb_item_id == &"":
				var hb_i := _find_hotbar_slot_under_cursor(mb.position)
				if hb_i < 0 and _hotbar != null:
					hb_i = _hotbar.find_slot_under_cursor(mb.position)
				if hb_i >= 0 and _hotbar != null:
					var hi: Dictionary = _hotbar.get_item(hb_i)
					if int(hi.get("count", 0)) > 0:
						rmb_item_id = StringName(hi.get("id", &""))
			if rmb_item_id == &"sword_hilt" or rmb_item_id == &"tool_handle":
				var parent := get_parent()
				if parent != null:
					var asm_ui := parent.get_node_or_null("SwordAssemblyUI")
					if asm_ui != null and asm_ui.has_method("open"):
						asm_ui.call("open", "tool" if rmb_item_id == &"tool_handle" else "sword")
						get_viewport().set_input_as_handled()
						return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _drag_index < 0:
			# Проверяем слоты сетки инвентаря (используем screen_position для консистентности с event.position).
			var grid_index := _find_slot_under_cursor(mb.position)
			if grid_index >= 0:
				var item := get_grid_item(grid_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "inventory"
					_drag_index = grid_index
					_drag_item = item.duplicate(true)
					_drag_offset = mb.position - _slots[grid_index].get_screen_position()
					if not _is_creative_active():
						_clear_grid_slot(grid_index)
					var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
					_drag_icon.texture = ItemDB.icon_for(item.get("id", &""), m)
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = _slots[grid_index].get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return
			# Оружейный слот в окне инвентаря
			if _is_over_weapon_slot(mb.position) and _hotbar != null and _hotbar.has_weapon():
				var w_item: Dictionary = _hotbar.get_weapon_item()
				_drag_source = "weapon"
				_drag_index = 0
				_drag_item = w_item.duplicate(true)
				_drag_offset = mb.position - _weapon_slot_ui.get_screen_position()
				_hotbar.clear_weapon_item()
				var wm: Dictionary = w_item.get("meta", {}) if w_item.get("meta") is Dictionary else {}
				_drag_icon.texture = ItemDB.icon_for(StringName(w_item.get("id", &"")), wm)
				_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
				_drag_icon.position = _weapon_slot_ui.get_screen_position()
				_drag_icon.visible = true
				get_viewport().set_input_as_handled()
				return
			# Проверяем слоты хотбара в окне инвентаря
			var hotbar_index := _find_hotbar_slot_under_cursor(mb.position)
			if hotbar_index >= 0:
				var item: Dictionary = _hotbar.get_item(hotbar_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "hotbar"
					_drag_index = hotbar_index
					_drag_item = item.duplicate(true)
					_drag_offset = mb.position - _hotbar_slots[hotbar_index].get_screen_position()
					_hotbar.clear_item(hotbar_index)
					var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
					_drag_icon.texture = ItemDB.icon_for(item.get("id", &""), m)
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = _hotbar_slots[hotbar_index].get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return
			# Проверяем слоты HUD-хотбара (справа на экране)
			var hud_hotbar_index: int = _hotbar.find_slot_under_cursor(mb.position)
			if hud_hotbar_index >= 0:
				var item: Dictionary = _hotbar.get_item(hud_hotbar_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "hotbar"
					_drag_index = hud_hotbar_index
					_drag_item = item.duplicate(true)
					var hud_slot: HotbarSlot = _hotbar._slots[hud_hotbar_index] as HotbarSlot
					_drag_offset = mb.position - hud_slot.get_screen_position()
					_hotbar.clear_item(hud_hotbar_index)
					var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
					_drag_icon.texture = ItemDB.icon_for(item.get("id", &""), m)
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = hud_slot.get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return

	# Завершение перетаскивания при отпускании ЛКМ (обрабатываем здесь,
	# т.к. нужно проверить все возможные целевые слоты через get_global_rect).
	if _is_open and event is InputEventMouseButton and not _is_craft_confirm_open():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _drag_index >= 0:
			var grid_target := _find_slot_under_cursor(mb.position)
			var hotbar_target := _find_hotbar_slot_under_cursor(mb.position)
			var hud_hotbar_target: int = _hotbar.find_slot_under_cursor(mb.position)
			var drag_id := StringName(_drag_item.get("id", &""))
			var drag_count := int(_drag_item.get("count", 0))
			var drag_meta: Dictionary = _drag_item.get("meta", {}) if _drag_item.get("meta") is Dictionary else {}

			var weapon_over := _is_over_weapon_slot(mb.position)
			if weapon_over or _drag_source == "weapon":
				var hb_any := hotbar_target if hotbar_target >= 0 else hud_hotbar_target
				_handle_weapon_drop(mb.position, grid_target, hb_any)
			elif _drag_source == "inventory":
				var hb_idx := hotbar_target if hotbar_target >= 0 else hud_hotbar_target
				if _is_creative_active():
					if hb_idx >= 0:
						_hotbar.set_item(hb_idx, drag_id, drag_count, drag_meta)
					_refresh_grid_slot(_drag_index)
				elif hb_idx >= 0:
					var target: Dictionary = _hotbar.get_item(hb_idx)
					var merge := _try_merge_items(_drag_item, target)
					if not merge.is_empty():
						var merged := int(merge.get("merged", drag_count))
						var remainder := int(merge.get("remainder", 0))
						_hotbar.set_item(hb_idx, drag_id, merged, drag_meta)
						_grid_items[_drag_index] = {"id": drag_id, "count": remainder, "meta": drag_meta.duplicate(true)} if remainder > 0 else {"id": &"", "count": 0, "meta": {}}
					else:
						_hotbar.set_item(hb_idx, drag_id, drag_count, drag_meta)
						var t_id := StringName(target.get("id", &""))
						var t_cnt := int(target.get("count", 0))
						var t_meta: Dictionary = target.get("meta", {}) if target.get("meta") is Dictionary else {}
						_grid_items[_drag_index] = {"id": t_id, "count": t_cnt, "meta": t_meta.duplicate(true)} if (t_id != &"" and t_cnt > 0) else {"id": &"", "count": 0, "meta": {}}
					_refresh_grid_slot(_drag_index)
				elif grid_target >= 0 and grid_target != _drag_index:
					var target_item := get_grid_item(grid_target)
					var merge := _try_merge_items(_drag_item, target_item)
					if not merge.is_empty():
						var merged := int(merge.get("merged", drag_count))
						var remainder := int(merge.get("remainder", 0))
						_grid_items[_drag_index] = {"id": drag_id, "count": remainder, "meta": drag_meta.duplicate(true)} if remainder > 0 else {"id": &"", "count": 0, "meta": {}}
						_grid_items[grid_target] = {"id": drag_id, "count": merged, "meta": drag_meta.duplicate(true)}
					else:
						_grid_items[_drag_index] = target_item.duplicate(true)
						_grid_items[grid_target] = _drag_item.duplicate(true)
					_refresh_grid_slot(_drag_index)
					_refresh_grid_slot(grid_target)
				else:
					_grid_items[_drag_index] = _drag_item.duplicate(true)
					_refresh_grid_slot(_drag_index)

			elif _drag_source == "hotbar":
				var hb_idx := hotbar_target if hotbar_target >= 0 else hud_hotbar_target
				if grid_target >= 0:
					var target: Dictionary = get_grid_item(grid_target)
					var merge := _try_merge_items(_drag_item, target)
					if not merge.is_empty():
						var merged := int(merge.get("merged", drag_count))
						var remainder := int(merge.get("remainder", 0))
						_grid_items[grid_target] = {"id": drag_id, "count": merged, "meta": drag_meta.duplicate(true)}
						if remainder > 0:
							_hotbar.set_item(_drag_index, drag_id, remainder, drag_meta)
						else:
							_hotbar.clear_item(_drag_index)
					else:
						_grid_items[grid_target] = {"id": drag_id, "count": drag_count, "meta": drag_meta.duplicate(true)}
						var t_id := StringName(target.get("id", &""))
						var t_cnt := int(target.get("count", 0))
						var t_meta: Dictionary = target.get("meta", {}) if target.get("meta") is Dictionary else {}
						if t_id != &"" and t_cnt > 0:
							_hotbar.set_item(_drag_index, t_id, t_cnt, t_meta)
						else:
							_hotbar.clear_item(_drag_index)
					_refresh_grid_slot(grid_target)
				elif hb_idx >= 0 and hb_idx != _drag_index:
					var target_item: Dictionary = _hotbar.get_item(hb_idx)
					var merge := _try_merge_items(_drag_item, target_item)
					if not merge.is_empty():
						var merged := int(merge.get("merged", drag_count))
						var remainder := int(merge.get("remainder", 0))
						_hotbar.set_item(hb_idx, drag_id, merged, drag_meta)
						if remainder > 0:
							_hotbar.set_item(_drag_index, drag_id, remainder, drag_meta)
						else:
							_hotbar.clear_item(_drag_index)
					else:
						var t_id := StringName(target_item.get("id", &""))
						var t_cnt := int(target_item.get("count", 0))
						var t_meta: Dictionary = target_item.get("meta", {}) if target_item.get("meta") is Dictionary else {}
						if t_id != &"" and t_cnt > 0:
							_hotbar.set_item(_drag_index, t_id, t_cnt, t_meta)
						else:
							_hotbar.clear_item(_drag_index)
						_hotbar.set_item(hb_idx, drag_id, drag_count, drag_meta)
				else:
					_hotbar.set_item(_drag_index, drag_id, drag_count, drag_meta)

			_drag_index = -1
			_drag_source = ""
			_drag_item = {}
			_drag_icon.visible = false
			_drag_icon.texture = null
			_refresh_craft_cards()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_TAB:
			toggle()
			get_viewport().set_input_as_handled()
			return

	if _is_open and event.is_action_pressed("ui_cancel"):
		if _is_craft_confirm_open():
			_cancel_craft_confirm()
		else:
			close()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for window in _windows:
			window.dragging = false

## Открыт ли чат (автозагрузка /root/Chat).
func _chat_open() -> bool:
	var chat := get_node_or_null("/root/Chat")
	return chat != null and chat.has_method("is_open") and chat.is_open()


# ---------------------------------------------------------------------------
# Построение UI
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.38)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_char_window = PanelWindow.new()
	_char_window.home_offset = Vector2.ZERO
	_make_window_node(_char_window, "CharacterWindow", CHAR_WINDOW_SIZE)
	_build_character_content(_char_window)
	_windows.append(_char_window)

	_inv_window = PanelWindow.new()
	_inv_window.home_offset = Vector2(CHAR_WINDOW_SIZE.x + WINDOW_GAP, 0.0)
	_make_window_node(_inv_window, "InventoryWindow", INV_WINDOW_SIZE)
	_build_inventory_content(_inv_window)
	_windows.append(_inv_window)

	_root.resized.connect(_on_root_resized)
	_place_windows()

	# Иконка, которая следует за курсором при перетаскивании предмета.
	_drag_icon = TextureRect.new()
	_drag_icon.name = "DragIcon"
	_drag_icon.visible = false
	_drag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(_drag_icon)


func _build_character_content(w: PanelWindow) -> void:
	var col := VBoxContainer.new()
	col.name = "Content"
	col.add_theme_constant_override("separation", 0)
	w.node.add_child(col)

	col.add_child(_make_header(Loc.t("inventory.character_title"), w))

	var margin := _make_margin(14)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(margin)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	margin.add_child(body)

	# Пустая область под превью персонажа.
	var preview := Panel.new()
	preview.custom_minimum_size = Vector2(0.0, 140.0)
	preview.add_theme_stylebox_override("panel", _box(DARK_BG, PANEL_BORDER, 4, 1))
	body.add_child(preview)

	# --- Крафт: карточки рецептов из crafting_db.gd ---
	var craft_label := Label.new()
	craft_label.text = Loc.t("inventory.craft_section")
	craft_label.add_theme_font_size_override("font_size", 12)
	craft_label.add_theme_color_override("font_color", MUTED)
	body.add_child(craft_label)

	# Список в скролле: рецептов может быть сколько угодно, окно не растянется.
	var craft_scroll := ScrollContainer.new()
	craft_scroll.name = "CraftScroll"
	craft_scroll.custom_minimum_size = Vector2(0.0, 82.0)
	craft_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	craft_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(craft_scroll)
	_craft_scroll = craft_scroll

	var craft_list := VBoxContainer.new()
	craft_list.name = "CraftList"
	craft_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft_list.add_theme_constant_override("separation", 6)
	craft_scroll.add_child(craft_list)
	_build_craft_cards(craft_list)

	_craft_status = Label.new()
	_craft_status.name = "CraftStatus"
	_craft_status.custom_minimum_size = Vector2(0.0, 18.0)
	_craft_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_craft_status.add_theme_font_size_override("font_size", 12)
	_craft_status.add_theme_color_override("font_color", MUTED)
	_craft_status.text = ""
	body.add_child(_craft_status)

	var equip_label := Label.new()
	equip_label.text = Loc.t("inventory.equip_section")
	equip_label.add_theme_font_size_override("font_size", 12)
	equip_label.add_theme_color_override("font_color", MUTED)
	body.add_child(equip_label)

	# Те же 5 слотов, что и в HUD справа: выбор общий.
	var equip_row := HBoxContainer.new()
	equip_row.name = "HotbarRow"
	equip_row.add_theme_constant_override("separation", HOTBAR_GAP)
	body.add_child(equip_row)
	for i in HOTBAR_SLOTS:
		var slot := HotbarSlot.new()
		slot.name = "HotbarSlot%d" % i
		slot.configure(i, HOTBAR_SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.tooltip_text = Loc.t("hud.slot_tooltip", {"num": i + 1})
		slot.gui_input.connect(func(event: InputEvent): _on_hotbar_slot_gui_input(i, event))
		equip_row.add_child(slot)
		_hotbar_slots.append(slot)

	# Оружейный слот [F] — только оружие, отдельно от слотов 1–5.
	var wsep := VSeparator.new()
	equip_row.add_child(wsep)
	_weapon_slot_ui = HotbarSlot.new()
	_weapon_slot_ui.name = "WeaponSlot"
	_weapon_slot_ui.configure(HOTBAR_SLOTS, HOTBAR_SLOT_SIZE)
	_weapon_slot_ui.set_slot_label("F")
	_weapon_slot_ui.set_weapon_slot_mode(true, false)
	_weapon_slot_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_slot_ui.tooltip_text = Loc.t("hud.weapon_slot_tooltip")
	equip_row.add_child(_weapon_slot_ui)

	_build_craft_confirm_overlay(w)


# ---------------------------------------------------------------------------
# Крафт: карточки, подтверждение, процесс
# ---------------------------------------------------------------------------

func _build_craft_cards(parent: Control) -> void:
	for recipe in CraftingDB.inventory_recipes():
		parent.add_child(_make_craft_card(recipe))


func _make_craft_card(recipe: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0.0, 78.0)
	card.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 5, 1))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 7)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	margin.add_child(col)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)

	# Фон иконки: серый, а при достатке ресурсов — чуть зелёный.
	var icon_bg := Panel.new()
	icon_bg.custom_minimum_size = Vector2(50.0, 50.0)
	icon_bg.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 4, 1))
	row.add_child(icon_bg)

	var icon := TextureRect.new()
	icon.texture = ItemDB.icon(StringName(recipe.get("result", &"")))
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4.0
	icon.offset_top = 4.0
	icon.offset_right = -4.0
	icon.offset_bottom = -4.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_bg.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)

	var name_label := Label.new()
	name_label.text = ItemDB.display_name(StringName(recipe.get("result", &"")))
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", TEXT)
	info.add_child(name_label)

	var ingredients_label := Label.new()
	ingredients_label.add_theme_font_size_override("font_size", 11)
	ingredients_label.add_theme_color_override("font_color", MUTED)
	ingredients_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(ingredients_label)

	var chance_label := Label.new()
	chance_label.add_theme_font_size_override("font_size", 10)
	chance_label.add_theme_color_override("font_color", MUTED)
	var chance := int(round(float(recipe.get("success_chance", 1.0)) * 100.0))
	chance_label.text = Loc.t("craft.chance_time", {
		"chance": chance,
		"time": "%.1f" % float(recipe.get("craft_time", 1.0)),
	})
	info.add_child(chance_label)

	var button := Button.new()
	button.text = Loc.t("craft.create_btn")
	button.custom_minimum_size = Vector2(92.0, 34.0)
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(_on_craft_button_pressed.bind(recipe))
	row.add_child(button)

	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0.0, 5.0)
	progress.show_percentage = false
	progress.max_value = 100.0
	progress.value = 0.0
	progress.visible = false
	col.add_child(progress)

	_craft_cards.append({
		"id": recipe.get("id", &""),
		"recipe": recipe,
		"panel": card,
		"icon_bg": icon_bg,
		"ingredients": ingredients_label,
		"button": button,
		"progress": progress,
	})
	return card


## Перерисовывает доступность всех рецептов: серый фон — не хватает
## ресурсов, зелёный — можно создавать.
func _refresh_craft_cards() -> void:
	_craft_progress = null
	for card in _craft_cards:
		var recipe: Dictionary = card.get("recipe", {})
		var recipe_id: StringName = recipe.get("id", &"")
		var can_craft := _can_craft(recipe)
		var active := _craft_busy and _craft_recipe_id == recipe_id

		var panel := card.get("panel") as PanelContainer
		var icon_bg := card.get("icon_bg") as Panel
		var button := card.get("button") as Button
		var progress := card.get("progress") as ProgressBar

		var bg := Color(0.11, 0.19, 0.13, 1.0) if can_craft else SLOT_BG
		var border := Color(0.32, 0.68, 0.38, 1.0) if can_craft else SLOT_BORDER
		panel.add_theme_stylebox_override("panel", _box(bg, border, 5, 1))

		var icon_bg_color := Color(0.15, 0.33, 0.18, 1.0) if can_craft \
			else Color(0.16, 0.16, 0.19, 1.0)
		var icon_border := Color(0.36, 0.75, 0.42, 1.0) if can_craft else SLOT_BORDER
		icon_bg.add_theme_stylebox_override("panel", _box(icon_bg_color, icon_border, 4, 1))

		button.disabled = _craft_busy or not can_craft
		button.text = Loc.t("craft.creating_btn") if active else Loc.t("craft.create_btn")

		var ingredients_label := card.get("ingredients") as Label
		if ingredients_label != null:
			ingredients_label.text = _ingredients_text(recipe)

		progress.visible = active
		if active:
			_craft_progress = progress
			progress.value = 100.0 * clampf(
				1.0 - _craft_time_left / maxf(_craft_time_total, 0.001), 0.0, 1.0)


func _ingredients_text(recipe: Dictionary) -> String:
	var text := ""
	var ingredients: Dictionary = recipe.get("ingredients", {})
	for key in ingredients:
		var item_id := StringName(key)
		if not text.is_empty():
			text += " · "
		text += "%s %d/%d" % [
			ItemDB.display_name(item_id),
			_count_item(item_id),
			int(ingredients[key]),
		]
	return text


func _can_craft(recipe: Dictionary) -> bool:
	var ingredients: Dictionary = recipe.get("ingredients", {})
	for key in ingredients:
		if _count_item(StringName(key)) < int(ingredients[key]):
			return false
	return true


## Сколько предмета есть во всём инвентаре: хотбар + сетка.
func _count_item(item_id: StringName) -> int:
	var total := 0
	if _hotbar != null:
		for i in _hotbar_slots.size():
			var item: Dictionary = _hotbar.get_item(i)
			if StringName(item.get("id", &"")) == item_id:
				total += int(item.get("count", 0))
	_ensure_grid_items()
	for item in _grid_items:
		if StringName(item.get("id", &"")) == item_id:
			total += int(item.get("count", 0))
	return total


## Публичный счётчик для других интерфейсов (например, верстака).
func count_item(item_id: StringName) -> int:
	return _count_item(item_id)


## Публичное списание для других интерфейсов. Возвращает true при успехе.
func consume_item(item_id: StringName, amount: int) -> bool:
	return _consume_item(item_id, amount)


## Тратит предмет из хотбара, затем из сетки. Возвращает true при успехе.
func _consume_item(item_id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	if _count_item(item_id) < amount:
		return false
	var left := amount

	if _hotbar != null:
		for i in _hotbar_slots.size():
			if left <= 0:
				break
			var item: Dictionary = _hotbar.get_item(i)
			if StringName(item.get("id", &"")) != item_id:
				continue
			var count := int(item.get("count", 0))
			var take := mini(left, count)
			var new_count := count - take
			if new_count <= 0:
				_hotbar.clear_item(i)
			else:
				var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
				_hotbar.set_item(i, item_id, new_count, m)
			left -= take

	_ensure_grid_items()
	for i in _grid_items.size():
		if left <= 0:
			break
		var item := _grid_items[i]
		if StringName(item.get("id", &"")) != item_id:
			continue
		var count := int(item.get("count", 0))
		var take := mini(left, count)
		var new_count := count - take
		if new_count <= 0:
			_grid_items[i] = {"id": &"", "count": 0, "meta": {}}
		else:
			var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
			_grid_items[i] = {"id": item_id, "count": new_count, "meta": m.duplicate(true)}
		_refresh_grid_slot(i)
		left -= take

	_refresh_craft_cards()
	return left <= 0


func _grant_item(item_id: StringName, amount: int) -> void:
	var meta := ItemDB.init_durability_meta(item_id)
	if _hotbar != null and _hotbar.has_method("add_item"):
		_hotbar.add_item(item_id, amount, meta)
	else:
		add_item_to_grid(item_id, amount, meta)


func _on_craft_button_pressed(recipe: Dictionary) -> void:
	if _craft_busy:
		return
	if not _can_craft(recipe):
		_set_craft_status(Loc.t("common.not_enough_resources"), Color(1.0, 0.55, 0.40))
		return
	_show_craft_confirm(recipe)


func _build_craft_confirm_overlay(w: PanelWindow) -> void:
	_craft_overlay = Control.new()
	_craft_overlay.name = "CraftConfirm"
	_craft_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_craft_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_craft_overlay.visible = false
	w.node.add_child(_craft_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.02, 0.68)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_craft_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_craft_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(330.0, 0.0)
	panel.add_theme_stylebox_override("panel", _box(PANEL_BG, Color(0.34, 0.42, 0.60), 6, 1))
	center.add_child(panel)

	var margin := _make_margin(16)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var title := Label.new()
	title.text = Loc.t("common.confirm_title")
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", MUTED)
	col.add_child(title)

	_craft_confirm_label = Label.new()
	_craft_confirm_label.add_theme_font_size_override("font_size", 16)
	_craft_confirm_label.add_theme_color_override("font_color", TEXT)
	_craft_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_craft_confirm_label)

	_craft_confirm_info = Label.new()
	_craft_confirm_info.add_theme_font_size_override("font_size", 12)
	_craft_confirm_info.add_theme_color_override("font_color", MUTED)
	_craft_confirm_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_craft_confirm_info)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(buttons)

	var cancel := Button.new()
	cancel.text = Loc.t("common.cancel")
	cancel.custom_minimum_size = Vector2(96.0, 34.0)
	cancel.pressed.connect(_cancel_craft_confirm)
	buttons.add_child(cancel)

	var ok := Button.new()
	ok.text = Loc.t("craft.create_btn")
	ok.custom_minimum_size = Vector2(96.0, 34.0)
	ok.add_theme_stylebox_override("normal",
		_box(Color(0.14, 0.30, 0.18), Color(0.36, 0.72, 0.42), 4, 1))
	ok.add_theme_stylebox_override("hover",
		_box(Color(0.17, 0.38, 0.22), Color(0.45, 0.85, 0.50), 4, 1))
	ok.add_theme_stylebox_override("pressed",
		_box(Color(0.11, 0.24, 0.14), Color(0.30, 0.60, 0.36), 4, 1))
	ok.pressed.connect(_confirm_craft)
	buttons.add_child(ok)


func _is_craft_confirm_open() -> bool:
	return _craft_overlay != null and _craft_overlay.visible


func _show_craft_confirm(recipe: Dictionary) -> void:
	_craft_pending = recipe
	var result_id := StringName(recipe.get("result", &""))
	var chance := int(round(float(recipe.get("success_chance", 1.0)) * 100.0))
	_craft_confirm_label.text = Loc.t("craft.confirm_question", {"item": ItemDB.display_name(result_id)})
	_craft_confirm_info.text = Loc.t("craft.confirm_details", {
		"ingredients": _ingredients_text(recipe),
		"chance": chance,
	})
	_craft_overlay.visible = true
	_craft_overlay.move_to_front()


func _cancel_craft_confirm() -> void:
	_craft_pending = {}
	if _craft_overlay != null:
		_craft_overlay.visible = false


func _confirm_craft() -> void:
	if _craft_pending.is_empty():
		return
	var recipe := _craft_pending
	_craft_pending = {}
	if _craft_overlay != null:
		_craft_overlay.visible = false
	_start_craft(recipe)


func _start_craft(recipe: Dictionary) -> void:
	if _craft_busy:
		return
	if not _can_craft(recipe):
		_set_craft_status(Loc.t("common.not_enough_resources"), Color(1.0, 0.55, 0.40))
		return

	var ingredients: Dictionary = recipe.get("ingredients", {})
	for key in ingredients:
		_consume_item(StringName(key), int(ingredients[key]))

	_craft_busy = true
	_craft_recipe_id = recipe.get("id", &"")
	_craft_time_total = maxf(0.1, float(recipe.get("craft_time", 1.0)))
	_craft_time_left = _craft_time_total
	_set_craft_status(Loc.t("craft.creating_status"), MUTED)
	_refresh_craft_cards()


func _finish_craft() -> void:
	var recipe := CraftingDB.find(_craft_recipe_id)
	_craft_busy = false
	_craft_progress = null
	_craft_time_left = 0.0
	_craft_recipe_id = &""

	if recipe.is_empty():
		_refresh_craft_cards()
		return

	var chance := clampf(float(recipe.get("success_chance", 1.0)), 0.0, 1.0)
	if _craft_rng.randf() < chance:
		var result_id := StringName(recipe.get("result", &""))
		var amount := int(recipe.get("amount", 1))
		_grant_item(result_id, amount)
		_set_craft_status(Loc.t("craft.success_status", {"item": ItemDB.display_name(result_id)}),
			Color(0.45, 0.95, 0.50))
	else:
		_set_craft_status(Loc.t("craft.fail_status"), Color(1.0, 0.42, 0.38))

	_refresh_craft_cards()


func _set_craft_status(text: String, color: Color) -> void:
	if _craft_status == null:
		return
	_craft_status.text = text
	_craft_status.add_theme_color_override("font_color", color)
	_craft_status_timer = 4.0


func _build_inventory_content(w: PanelWindow) -> void:
	var col := VBoxContainer.new()
	col.name = "Content"
	col.add_theme_constant_override("separation", 0)
	w.node.add_child(col)

	col.add_child(_make_header(Loc.t("inventory.inventory_title"), w))

	var margin := _make_margin(14)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(margin)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)

	var search := LineEdit.new()
	search.placeholder_text = Loc.t("inventory.search_placeholder")
	search.custom_minimum_size = Vector2(0.0, 38.0)
	search.add_theme_font_size_override("font_size", 15)
	search.add_theme_color_override("font_color", TEXT)
	search.add_theme_color_override("font_placeholder_color", MUTED)
	var normal_style := _box(Color(0.05, 0.05, 0.07), Color(0.20, 0.21, 0.27), 4, 1)
	normal_style.content_margin_left = 12.0
	normal_style.content_margin_right = 12.0
	search.add_theme_stylebox_override("normal", normal_style)
	var focus_style := _box(Color(0.06, 0.06, 0.09), Color(0.38, 0.40, 0.60), 4, 1)
	focus_style.content_margin_left = 12.0
	focus_style.content_margin_right = 12.0
	search.add_theme_stylebox_override("focus", focus_style)
	body.add_child(search)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inv_scroll = scroll
	body.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	for i in GRID_COLUMNS * GRID_ROWS:
		var slot := _make_slot(SLOT_SIZE)
		slot.gui_input.connect(func(event: InputEvent): _on_slot_gui_input(slot, i, event))
		grid.add_child(slot)
		_slots.append(slot)

	var hint := Label.new()
	hint.text = Loc.t("inventory.footer_hint")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(hint)


# ---------------------------------------------------------------------------
# Окна: раскладка, перетаскивание, закрепление
# ---------------------------------------------------------------------------

## Свободное место под пару окон; каждое окно смещается от него на home_offset.
func _layout_origin() -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	var total := Vector2(
		CHAR_WINDOW_SIZE.x + WINDOW_GAP + INV_WINDOW_SIZE.x,
		maxf(CHAR_WINDOW_SIZE.y, INV_WINDOW_SIZE.y))
	return ((viewport_size - total) * 0.5).round()

func _home_position(w: PanelWindow) -> Vector2:
	return _layout_origin() + w.home_offset

func _place_window(w: PanelWindow) -> void:
	if w.moved:
		_clamp_window(w)
	else:
		w.node.position = _home_position(w)

func _place_windows() -> void:
	if _char_window == null or _inv_window == null:
		return
	for window in _windows:
		_place_window(window)

func _clamp_window(w: PanelWindow) -> void:
	# Не даём утащить окно так, чтобы за него нельзя было взяться снова.
	var viewport_size := get_viewport().get_visible_rect().size
	var keep_visible := 120.0
	w.node.position.x = clampf(w.node.position.x,
		keep_visible - w.size.x, viewport_size.x - keep_visible)
	w.node.position.y = clampf(w.node.position.y,
		0.0, viewport_size.y - 56.0)

func _on_root_resized() -> void:
	_place_windows()

func _on_header_gui_input(event: InputEvent, w: PanelWindow) -> void:
	if w.locked:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# Окна двигаются независимо, поэтому могут перекрываться —
				# схваченное окно поднимаем наверх.
				w.node.move_to_front()
			w.dragging = mb.pressed
			get_viewport().set_input_as_handled()

func _toggle_lock(w: PanelWindow) -> void:
	w.locked = not w.locked
	w.dragging = false
	if w.locked:
		# «Бек» окна: возвращаем именно это окно на его место и фиксируем.
		w.moved = false
		w.node.position = _home_position(w)
	if w.lock_glyph != null:
		w.lock_glyph.locked = w.locked
	if w.lock_button != null:
		w.lock_button.tooltip_text = Loc.t("inventory.unlock_tooltip") if w.locked else Loc.t("inventory.lock_tooltip")


# ---------------------------------------------------------------------------
# Хотбар: тот же ряд, что и HUD справа
# ---------------------------------------------------------------------------

## Находит HUD-хотбар рядом (Character/Hotbar) и подписывается на его сигналы.
func _bind_hotbar() -> void:
	var parent := get_parent()
	_hotbar = parent.get_node_or_null("Hotbar") if parent != null else null
	if _hotbar == null:
		_apply_hotbar_selection(0)
		return
	_hotbar.slot_selected.connect(_apply_hotbar_selection)
	_hotbar.slot_changed.connect(_sync_hotbar_slot)
	if _hotbar.has_signal("weapon_changed"):
		_hotbar.weapon_changed.connect(_sync_weapon_slot)
	_sync_weapon_slot()
	_apply_hotbar_selection(_hotbar.get_selected())
	for i in _hotbar_slots.size():
		_sync_hotbar_slot(i)

func _sync_weapon_slot() -> void:
	if _weapon_slot_ui == null or _hotbar == null or not _hotbar.has_method("get_weapon_item"):
		return
	var w: Dictionary = _hotbar.get_weapon_item()
	var wid := StringName(w.get("id", &""))
	var wm: Dictionary = w.get("meta", {}) if w.get("meta") is Dictionary else {}
	_weapon_slot_ui.set_weapon_slot_mode(true, _hotbar.is_combat_mode())
	if wid == &"":
		_weapon_slot_ui.clear_item()
		_weapon_slot_ui.tooltip_text = Loc.t("hud.weapon_slot_tooltip")
	else:
		_weapon_slot_ui.set_item(ItemDB.icon_for(wid, wm), 1, wm)
		_weapon_slot_ui.tooltip_text = ItemDB.tooltip_for(wid, wm)
	_refresh_craft_cards()


func _is_over_weapon_slot(pos: Vector2) -> bool:
	if _weapon_slot_ui == null:
		return false
	return Rect2(_weapon_slot_ui.get_screen_position(), _weapon_slot_ui.size).has_point(pos)


func _is_creative_active() -> bool:
	var p := get_parent()
	if p == null:
		return false
	var ci := p.get_node_or_null("CreativeInventory")
	return ci != null and ci.has_method("is_active") and ci.is_active()


## Возвращает перетаскиваемый предмет на исходный слот.
func _return_drag_to_source() -> void:
	var did := StringName(_drag_item.get("id", &""))
	var dcount := int(_drag_item.get("count", 0))
	var dmeta: Dictionary = _drag_item.get("meta", {}) if _drag_item.get("meta") is Dictionary else {}
	match _drag_source:
		"inventory":
			_grid_items[_drag_index] = _drag_item.duplicate(true)
			_refresh_grid_slot(_drag_index)
		"hotbar":
			_hotbar.set_item(_drag_index, did, dcount, dmeta)
		"weapon":
			_hotbar.set_weapon_item(did, 1, dmeta)


## Отпускание предмета на оружейный слот / с оружейного слота. Принимает только оружие.
func _handle_weapon_drop(pos: Vector2, grid_target: int, hb_target: int) -> void:
	var did := StringName(_drag_item.get("id", &""))
	var dmeta: Dictionary = _drag_item.get("meta", {}) if _drag_item.get("meta") is Dictionary else {}
	if _is_over_weapon_slot(pos):
		if not ItemDB.is_weapon_item(did):
			_set_craft_status(Loc.t("inventory.weapon_only_status"), Color(1.0, 0.55, 0.40))
			_return_drag_to_source()
			return
		if _drag_source == "weapon":
			_return_drag_to_source()
			return
		var old: Dictionary = _hotbar.get_weapon_item()
		_hotbar.set_weapon_item(did, 1, dmeta)
		var old_id := StringName(old.get("id", &""))
		var old_meta: Dictionary = old.get("meta", {}) if old.get("meta") is Dictionary else {}
		if _drag_source == "inventory":
			if old_id != &"":
				_grid_items[_drag_index] = {"id": old_id, "count": 1, "meta": old_meta.duplicate(true)}
			else:
				_grid_items[_drag_index] = {"id": &"", "count": 0, "meta": {}}
			_refresh_grid_slot(_drag_index)
		elif _drag_source == "hotbar":
			if old_id != &"":
				_hotbar.set_item(_drag_index, old_id, 1, old_meta)
			else:
				_hotbar.clear_item(_drag_index)
		return
	if grid_target >= 0:
		var t := get_grid_item(grid_target)
		var tid := StringName(t.get("id", &""))
		if tid == &"" or int(t.get("count", 0)) <= 0:
			_grid_items[grid_target] = {"id": did, "count": 1, "meta": dmeta.duplicate(true)}
			_refresh_grid_slot(grid_target)
			return
		if ItemDB.is_weapon_item(tid):
			var tm: Dictionary = t.get("meta", {}) if t.get("meta") is Dictionary else {}
			_grid_items[grid_target] = {"id": did, "count": 1, "meta": dmeta.duplicate(true)}
			_refresh_grid_slot(grid_target)
			_hotbar.set_weapon_item(tid, 1, tm)
			return
	elif hb_target >= 0:
		var ht: Dictionary = _hotbar.get_item(hb_target)
		var hid := StringName(ht.get("id", &""))
		if hid == &"" or int(ht.get("count", 0)) <= 0:
			_hotbar.set_item(hb_target, did, 1, dmeta)
			return
		if ItemDB.is_weapon_item(hid):
			var hm: Dictionary = ht.get("meta", {}) if ht.get("meta") is Dictionary else {}
			_hotbar.set_item(hb_target, did, 1, dmeta)
			_hotbar.set_weapon_item(hid, 1, hm)
			return
	_return_drag_to_source()


func _set_hotbar_hud_visible(value: bool) -> void:
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(value)

func _on_hotbar_slot_gui_input(index: int, event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		_select_hotbar(index)
		# Не блокируем событие — drag начинается в _input() через get_global_rect()

func _select_hotbar(index: int) -> void:
	if _hotbar != null and _hotbar.has_method("select"):
		_hotbar.select(index)
		return
	_apply_hotbar_selection(index)

func _apply_hotbar_selection(index: int) -> void:
	_active_hotbar = index
	for i in _hotbar_slots.size():
		_hotbar_slots[i].set_active(i == index)

func _sync_hotbar_slot(index: int) -> void:
	if _hotbar == null or index < 0 or index >= _hotbar_slots.size():
		return
	var data: Dictionary = _hotbar.get_item(index)
	var item_id: StringName = data.get("id", &"")
	var meta: Dictionary = data.get("meta", {}) if data.get("meta") is Dictionary else {}
	var icon: Texture2D = ItemDB.icon_for(item_id, meta) if item_id != &"" else null
	if icon == null:
		_hotbar_slots[index].clear_item()
		_hotbar_slots[index].tooltip_text = Loc.t("hud.slot_tooltip", {"num": index + 1})
	else:
		_hotbar_slots[index].set_item(icon, int(data.get("count", 0)), meta)
		_hotbar_slots[index].tooltip_text = ItemDB.tooltip_for(item_id, meta)
	# Любое изменение хотбара (добыча, трата, выдача) влияет на доступность крафта.
	_refresh_craft_cards()


# ---------------------------------------------------------------------------
# Мелкие строители
# ---------------------------------------------------------------------------

func _make_window_node(w: PanelWindow, node_name: String, window_size: Vector2) -> void:
	w.size = window_size

	var panel := PanelContainer.new()
	panel.name = node_name
	panel.custom_minimum_size = window_size
	panel.size = window_size

	var style := _box(PANEL_BG, PANEL_BORDER, 6, 1)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0.0, 4.0)
	panel.add_theme_stylebox_override("panel", style)

	_root.add_child(panel)
	w.node = panel


func _make_header(title: String, w: PanelWindow) -> Control:
	var header := Control.new()
	header.name = "Header"
	header.custom_minimum_size = Vector2(0.0, 54.0)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.gui_input.connect(func(event: InputEvent): _on_header_gui_input(event, w))

	var bg := TextureRect.new()
	bg.texture = _header_gradient()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(bg)

	var label := Label.new()
	label.text = title
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 16.0
	label.offset_right = -96.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.35))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(label)

	w.lock_button = _make_header_button(-86.0)
	w.lock_button.tooltip_text = Loc.t("inventory.lock_tooltip")
	w.lock_button.pressed.connect(_toggle_lock.bind(w))
	w.lock_glyph = _LockGlyph.new()
	w.lock_glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.lock_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w.lock_button.add_child(w.lock_glyph)
	header.add_child(w.lock_button)

	var close_button := _make_header_button(-44.0)
	close_button.text = "×"
	close_button.add_theme_font_size_override("font_size", 24)
	close_button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.85))
	close_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	close_button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 0.55))
	close_button.pressed.connect(close)
	header.add_child(close_button)

	return header


func _make_header_button(left_offset: float) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = left_offset
	button.offset_top = 10.0
	button.offset_right = left_offset + 36.0
	button.offset_bottom = 46.0
	return button


func _make_margin(value: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", value)
	margin.add_theme_constant_override("margin_right", value)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", value)
	return margin


func _make_slot(size: float) -> HotbarSlot:
	var slot := HotbarSlot.new()
	slot.name = "GridSlot"
	slot.configure(0, size)
	slot.set_slot_label("")
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	return slot


func _on_slot_hover(slot: Panel, hovered: bool) -> void:
	var style := slot.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return
	style.border_color = SLOT_BORDER_HOVER if hovered else SLOT_BORDER
	slot.queue_redraw()

## Нажатие на слот сетки — drag начинается в _input через get_global_rect.
func _on_slot_gui_input(slot: HotbarSlot, index: int, event: InputEvent) -> void:
	if not _is_open:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		pass  # Drag обрабатывается в _input()

## Находит индекс слота сетки под заданной позицией курсора (экранные координаты).
func _find_slot_under_cursor(screen_pos: Vector2) -> int:
	for i in _slots.size():
		var slot: HotbarSlot = _slots[i] as HotbarSlot
		var rect := Rect2(slot.get_screen_position(), slot.size)
		if rect.has_point(screen_pos):
			return i
	return -1

## Находит индекс слота хотбара в окне инвентаря под курсором.
func _find_hotbar_slot_under_cursor(screen_pos: Vector2) -> int:
	for i in _hotbar_slots.size():
		var slot: HotbarSlot = _hotbar_slots[i] as HotbarSlot
		var rect := Rect2(slot.get_screen_position(), slot.size)
		if rect.has_point(screen_pos):
			return i
	return -1


func _box(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


func _header_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.14, 0.22, 0.52),
		Color(0.40, 0.18, 0.50),
		Color(0.62, 0.12, 0.20),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 0.0)
	return texture


# ---------------------------------------------------------------------------
# Иконка замочка (рисуем сами, чтобы не зависеть от шрифтов)
# ---------------------------------------------------------------------------

class _LockGlyph:
	extends Control

	var locked := false:
		set(value):
			locked = value
			queue_redraw()

	func _draw() -> void:
		var color := Color(0.62, 0.72, 1.0, 0.95) if locked else Color(1.0, 1.0, 1.0, 0.55)
		var cx := size.x * 0.5
		var top := size.y * 0.5 - 7.0
		draw_arc(Vector2(cx, top), 4.5, PI, TAU, 18, color, 1.7, true)
		var body := Rect2(cx - 6.0, top, 12.0, 10.0)
		draw_rect(body, Color(color.r, color.g, color.b, 0.16), true)
		draw_rect(body, color, false, 1.4)
		draw_circle(Vector2(cx, top + 4.5), 1.5, color)


## Состояние одного окна: узел, шапка, замочек и флаги перетаскивания.
class PanelWindow:
	var node: PanelContainer
	var lock_button: Button
	var lock_glyph: _LockGlyph
	var size := Vector2.ZERO
	var home_offset := Vector2.ZERO
	var dragging := false
	var locked := false
	var moved := false
