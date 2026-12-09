extends CanvasLayer
## Окно шлифовального станка:
##   Слот 0 («Сырьё») -> обработка (×1 или вся пачка) -> Слот 1 («Готово») / Слот 2 («Отбраковка»).
## Поддерживает быстрый перенос «↻ На след. тир» из слота «Готово» обратно в «Сырьё»,
## живой расчёт шансов, счётчик серии и полный доступ к инвентарю и хотбару игрока.

const HotbarSlot := preload("res://src/inventory/hotbar_slot.gd")
const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

const STATION_SLOTS := 3
const GRID_COLUMNS := 9
const GRID_SLOT_SIZE := 44.0
const HOTBAR_SLOTS := 5
const HOTBAR_SLOT_SIZE := 52.0
const STATION_SLOT_SIZE := 60.0
const GAP := 4

const PANEL_BG := Color(0.075, 0.08, 0.10, 0.98)
const PANEL_BORDER := Color(0.24, 0.26, 0.34, 1.0)
const CARD_BG := Color(0.055, 0.06, 0.078, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const TEXT := Color(0.92, 0.93, 0.98, 1.0)
const MUTED := Color(0.56, 0.58, 0.68, 1.0)
const GOOD := Color(0.45, 0.94, 0.54, 1.0)
const WARN := Color(1.0, 0.75, 0.34, 1.0)
const BAD := Color(1.0, 0.44, 0.38, 1.0)
const GOLD := Color(1.0, 0.86, 0.36, 1.0)

var _root: Control
var _station: Node = null
var _hotbar: Node = null
var _inventory: Node = null
var _is_open := false

var _station_slots: Array[HotbarSlot] = []
var _grid_slots: Array[HotbarSlot] = []
var _hotbar_slots: Array[HotbarSlot] = []

var _progress_bar: ProgressBar = null
var _state_label: Label = null
var _odds_label: Label = null
var _event_label: Label = null
var _stats_label: Label = null

var _btn_single: Button = null
var _btn_batch: Button = null
var _btn_promote: Button = null

var _last_seen_seq := -1
var _local_msg := ""
var _local_msg_color := MUTED
var _local_msg_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 11
	var parent := get_parent()
	if parent != null:
		_hotbar = parent.get_node_or_null("Hotbar")
		_inventory = parent.get_node_or_null("Inventory")
	_build()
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
	_station_slots.clear()
	_grid_slots.clear()
	_hotbar_slots.clear()
	_build()
	_root.visible = was_open
	if was_open:
		_refresh()


func is_open() -> bool:
	return _is_open


func open(station_node: Node = null) -> void:
	if station_node == null:
		return
	if _root == null:
		_build()
	if _is_open and _station == station_node:
		return
	_close_other_uis()
	_station = station_node
	_is_open = true
	_local_msg = ""
	_local_msg_timer = 0.0
	if _station.has_method("get_last_event"):
		var ev: Dictionary = _station.call("get_last_event")
		_last_seen_seq = int(ev.get("seq", 0))
	_root.visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(false)


func close() -> void:
	if not _is_open:
		if _root != null:
			_root.visible = false
		return
	_is_open = false
	_station = null
	if _root != null:
		_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(true)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _is_open:
		return
	if not is_instance_valid(_station) or not _station.is_inside_tree():
		close()
		return
	if _local_msg_timer > 0.0:
		_local_msg_timer = maxf(0.0, _local_msg_timer - delta)
	_refresh()


# ---------------------------------------------------------------------------
# Построение UI
# ---------------------------------------------------------------------------

func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.02, 0.58)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540.0, 0.0)
	panel.add_theme_stylebox_override("panel", _box(PANEL_BG, PANEL_BORDER, 9, 2))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	# --- Шапка ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)

	var icon_box := Panel.new()
	icon_box.custom_minimum_size = Vector2(42.0, 42.0)
	icon_box.add_theme_stylebox_override("panel", _box(CARD_BG, SLOT_BORDER, 6, 1))
	header.add_child(icon_box)

	var icon_tex := TextureRect.new()
	icon_tex.texture = ItemDB.icon(&"grindstone")
	icon_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_tex.offset_left = 4.0
	icon_tex.offset_top = 4.0
	icon_tex.offset_right = -4.0
	icon_tex.offset_bottom = -4.0
	icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(icon_tex)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var title := Label.new()
	title.text = Loc.t("grindstone.title")
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", TEXT)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = Loc.t("grindstone.subtitle")
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", MUTED)
	title_box.add_child(sub)

	var close_top := Button.new()
	close_top.text = "×"
	close_top.custom_minimum_size = Vector2(34.0, 34.0)
	close_top.add_theme_font_size_override("font_size", 18)
	close_top.pressed.connect(close)
	header.add_child(close_top)

	# --- Рабочая зона станка ---
	var work_card := PanelContainer.new()
	work_card.add_theme_stylebox_override("panel", _box(CARD_BG, SLOT_BORDER, 7, 1))
	col.add_child(work_card)

	var work_margin := MarginContainer.new()
	work_margin.add_theme_constant_override("margin_left", 14)
	work_margin.add_theme_constant_override("margin_right", 14)
	work_margin.add_theme_constant_override("margin_top", 10)
	work_margin.add_theme_constant_override("margin_bottom", 10)
	work_card.add_child(work_margin)

	var work_col := VBoxContainer.new()
	work_col.add_theme_constant_override("separation", 8)
	work_margin.add_child(work_col)

	var bench_row := HBoxContainer.new()
	bench_row.add_theme_constant_override("separation", 14)
	bench_row.alignment = BoxContainer.ALIGNMENT_CENTER
	work_col.add_child(bench_row)

	# Слот 0: Сырьё
	bench_row.add_child(_make_station_slot_cell(0, Loc.t("grindstone.slot_input"), TEXT))

	# Центральный блок: статус + прогресс + кнопки управления
	var mid_col := VBoxContainer.new()
	mid_col.custom_minimum_size = Vector2(230.0, 0.0)
	mid_col.add_theme_constant_override("separation", 6)
	mid_col.alignment = BoxContainer.ALIGNMENT_CENTER
	bench_row.add_child(mid_col)

	_state_label = Label.new()
	_state_label.text = Loc.t("grindstone.state_waiting")
	_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_state_label.add_theme_font_size_override("font_size", 12)
	_state_label.add_theme_color_override("font_color", TEXT)
	mid_col.add_child(_state_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(230.0, 14.0)
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.add_theme_stylebox_override("background",
		_box(Color(0.11, 0.12, 0.16, 1.0), Color(0.24, 0.26, 0.34, 1.0), 4, 1))
	_progress_bar.add_theme_stylebox_override("fill",
		_box(Color(0.32, 0.76, 0.46, 1.0), Color(0.46, 0.90, 0.58, 1.0), 4, 0))
	mid_col.add_child(_progress_bar)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_col.add_child(action_row)

	_btn_single = Button.new()
	_btn_single.text = Loc.t("grindstone.btn_single")
	_btn_single.tooltip_text = Loc.t("grindstone.btn_single_tip")
	_btn_single.custom_minimum_size = Vector2(54.0, 30.0)
	_btn_single.add_theme_font_size_override("font_size", 12)
	_btn_single.pressed.connect(_on_single_pressed)
	action_row.add_child(_btn_single)

	_btn_batch = Button.new()
	_btn_batch.text = Loc.t("grindstone.btn_batch")
	_btn_batch.tooltip_text = Loc.t("grindstone.btn_batch_tip")
	_btn_batch.custom_minimum_size = Vector2(120.0, 30.0)
	_btn_batch.add_theme_font_size_override("font_size", 12)
	_btn_batch.pressed.connect(_on_batch_pressed)
	action_row.add_child(_btn_batch)

	_btn_promote = Button.new()
	_btn_promote.text = Loc.t("grindstone.btn_promote")
	_btn_promote.tooltip_text = Loc.t("grindstone.btn_promote_tip")
	_btn_promote.custom_minimum_size = Vector2(180.0, 26.0)
	_btn_promote.add_theme_font_size_override("font_size", 11)
	_btn_promote.pressed.connect(_on_promote_pressed)
	mid_col.add_child(_btn_promote)

	# Слоты 1 и 2: Готово и Отбраковка
	bench_row.add_child(_make_station_slot_cell(1, Loc.t("grindstone.slot_output"), GOOD))
	bench_row.add_child(_make_station_slot_cell(2, Loc.t("grindstone.slot_scrap"), WARN))

	# Инфо по шансам / рецепту
	_odds_label = Label.new()
	_odds_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_odds_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_odds_label.add_theme_font_size_override("font_size", 11)
	_odds_label.add_theme_color_override("font_color", MUTED)
	work_col.add_child(_odds_label)

	# Строка результата и статистики серии
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	work_col.add_child(status_row)

	_event_label = Label.new()
	_event_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_label.add_theme_font_size_override("font_size", 12)
	_event_label.add_theme_color_override("font_color", MUTED)
	_event_label.clip_text = true
	status_row.add_child(_event_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats_label.add_theme_font_size_override("font_size", 11)
	_stats_label.add_theme_color_override("font_color", MUTED)
	status_row.add_child(_stats_label)

	var hint := Label.new()
	hint.text = Loc.t("grindstone.hint")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED)
	col.add_child(hint)

	col.add_child(_section_label(Loc.t("common.player_inventory")))

	var player_grid := GridContainer.new()
	player_grid.columns = GRID_COLUMNS
	player_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	player_grid.add_theme_constant_override("h_separation", GAP)
	player_grid.add_theme_constant_override("v_separation", GAP)
	col.add_child(player_grid)

	var grid_count := 36
	if _inventory != null and _inventory.has_method("get_grid_size"):
		grid_count = int(_inventory.call("get_grid_size"))
	for i in grid_count:
		var slot := _make_slot(i, GRID_SLOT_SIZE, false)
		slot.gui_input.connect(_on_player_slot_input.bind("grid", i))
		player_grid.add_child(slot)
		_grid_slots.append(slot)

	var hotbar_row := HBoxContainer.new()
	hotbar_row.add_theme_constant_override("separation", GAP)
	hotbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hotbar_row)
	for i in HOTBAR_SLOTS:
		var slot := _make_slot(i, HOTBAR_SLOT_SIZE, true)
		slot.gui_input.connect(_on_player_slot_input.bind("hotbar", i))
		hotbar_row.add_child(slot)
		_hotbar_slots.append(slot)

	# --- Нижние кнопки ---
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	col.add_child(buttons)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)

	var clear_btn := Button.new()
	clear_btn.text = Loc.t("common.take_all")
	clear_btn.custom_minimum_size = Vector2(130.0, 34.0)
	clear_btn.add_theme_font_size_override("font_size", 13)
	clear_btn.pressed.connect(_on_clear_pressed)
	buttons.add_child(clear_btn)

	var close_btn := Button.new()
	close_btn.text = Loc.t("common.close")
	close_btn.custom_minimum_size = Vector2(110.0, 34.0)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(close)
	buttons.add_child(close_btn)


func _make_station_slot_cell(index: int, caption: String, caption_color: Color) -> VBoxContainer:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 4)
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	var slot := _make_slot(index, STATION_SLOT_SIZE, false)
	slot.gui_input.connect(_on_station_slot_input.bind(index))
	cell.add_child(slot)
	_station_slots.append(slot)

	var lbl := Label.new()
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", caption_color)
	cell.add_child(lbl)
	return cell


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", MUTED)
	return label


func _make_slot(index: int, slot_size: float, show_number: bool) -> HotbarSlot:
	var slot := HotbarSlot.new()
	slot.name = "Slot%d" % index
	slot.configure(index, slot_size)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	if not show_number:
		var number := slot.get_node_or_null("Number")
		if number != null:
			number.visible = false
	return slot


func _box(bg: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


# ---------------------------------------------------------------------------
# Действия кнопок и перенос предметов
# ---------------------------------------------------------------------------

func _on_single_pressed() -> void:
	if _station == null:
		return
	var reason := String(_station.call("get_blocker_reason"))
	if not reason.is_empty():
		_show_local_msg(reason, WARN)
		return
	if not bool(_station.call("start_single")):
		_show_local_msg(Loc.t("grindstone.msg_put_input"), MUTED)


func _on_batch_pressed() -> void:
	if _station == null:
		return
	if bool(_station.call("is_auto_batch")):
		_station.call("stop_batch")
		_show_local_msg(Loc.t("grindstone.msg_batch_stopped"), MUTED)
		return
	var reason := String(_station.call("get_blocker_reason"))
	if not reason.is_empty():
		_show_local_msg(reason, WARN)
		return
	if not bool(_station.call("start_batch")):
		_show_local_msg(Loc.t("grindstone.msg_put_input"), MUTED)


func _on_promote_pressed() -> void:
	if _station == null:
		return
	var moved := int(_station.call("promote_output_to_input"))
	if moved <= 0:
		_show_local_msg(Loc.t("grindstone.msg_nothing_promote"), MUTED)


func _on_clear_pressed() -> void:
	if _station == null:
		return
	_station.call("clear_station", _hotbar, _inventory)
	_show_local_msg(Loc.t("grindstone.msg_cleared"), MUTED)


func _on_station_slot_input(event: InputEvent, index: int) -> void:
	if not _is_open or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_withdraw_from_station(index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_withdraw_from_station(index, 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _on_player_slot_input(event: InputEvent, source: String, index: int) -> void:
	if not _is_open or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_deposit_to_station(source, index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_deposit_to_station(source, index, 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _withdraw_from_station(index: int, limit: int) -> void:
	if _station == null or _hotbar == null:
		return
	var item: Dictionary = _station.call("get_slot", index)
	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	if item_id == &"" or count <= 0:
		return
	if limit > 0:
		count = mini(limit, count)

	var taken := int(_station.call("decrement_slot", index, count))
	if taken <= 0:
		return
	var leftover := int(_hotbar.call("add_item_leftover", item_id, taken, meta))
	if leftover > 0:
		_station.call("_add_to_slot", index, item_id, leftover, meta)


func _deposit_to_station(source: String, index: int, limit: int) -> void:
	if _station == null:
		return
	var item: Dictionary
	if source == "grid":
		if _inventory == null:
			return
		item = _inventory.call("get_grid_item", index) as Dictionary
	else:
		if _hotbar == null:
			return
		item = _hotbar.call("get_item", index) as Dictionary

	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	if item_id == &"" or count <= 0:
		return

	if not bool(_station.call("is_valid_input", item_id)):
		if item_id == &"copper_tier1":
			_show_local_msg(Loc.t("grindstone.msg_tier1_max", {"item": ItemDB.display_name(item_id)}), GOLD)
		elif item_id == &"copper_ingot":
			_show_local_msg(Loc.t("grindstone.msg_smelt_scrap_first", {"item": ItemDB.display_name(item_id)}), WARN)
		else:
			_show_local_msg(Loc.t("grindstone.msg_wrong_input"), MUTED)
		return

	if (item_id == &"stone_blade" or item_id == &"pickaxe_head" or item_id == &"axe_head" or item_id == &"shovel_head") and int(meta.get("quality", 0)) >= 100:
		_show_local_msg(Loc.t("grindstone.msg_blade_100_max"), GOLD)
		return

	var slot0: Dictionary = _station.call("get_slot", 0)
	var slot0_id := StringName(slot0.get("id", &""))
	var slot0_count := int(slot0.get("count", 0))
	var slot0_meta: Dictionary = slot0.get("meta", {}) if slot0.get("meta") is Dictionary else {}
	if slot0_id != &"" and slot0_count > 0 and (slot0_id != item_id or slot0_meta != meta or ItemDB.max_stack(item_id) <= 1):
		_show_local_msg(Loc.t("grindstone.msg_slot_busy"), WARN)
		return

	var to_move := mini(limit, count) if limit > 0 else count
	var left := int(_station.call("add_item_leftover", item_id, to_move, meta))
	var moved := to_move - left
	if moved <= 0:
		return

	var remaining := count - moved
	if source == "grid":
		_inventory.call("set_grid_item", index, item_id, remaining, meta)
	elif remaining > 0:
		_hotbar.call("set_item", index, item_id, remaining, meta)
	else:
		_hotbar.call("clear_item", index)


func _show_local_msg(text: String, color: Color) -> void:
	_local_msg = text
	_local_msg_color = color
	_local_msg_timer = 3.5


# ---------------------------------------------------------------------------
# Обновление отрисовки
# ---------------------------------------------------------------------------

func _refresh() -> void:
	if _station == null:
		return

	for i in _station_slots.size():
		var s_item: Dictionary = _station.call("get_slot", i)
		_draw_slot(_station_slots[i], s_item)

	if _inventory != null:
		for i in _grid_slots.size():
			var g_item: Dictionary = _inventory.call("get_grid_item", i)
			_draw_slot(_grid_slots[i], g_item)

	if _hotbar != null:
		for i in _hotbar_slots.size():
			var h_item: Dictionary = _hotbar.call("get_item", i)
			_draw_slot(_hotbar_slots[i], h_item)

	var working := bool(_station.call("is_working"))
	var auto_batch := bool(_station.call("is_auto_batch"))
	var prog := float(_station.call("get_progress"))
	var active_id := StringName(_station.call("get_active_input_id"))
	var active_meta: Dictionary = _station.call("get_active_input_meta") if _station.has_method("get_active_input_meta") else {}
	var slot0: Dictionary = _station.call("get_slot", 0)
	var in_id := StringName(slot0.get("id", &""))
	var in_count := int(slot0.get("count", 0))
	var in_meta: Dictionary = slot0.get("meta", {}) if slot0.get("meta") is Dictionary else {}
	var blocker := String(_station.call("get_blocker_reason"))
	var can_start := bool(_station.call("can_start"))

	if _progress_bar != null:
		_progress_bar.value = prog * 100.0

	if _state_label != null:
		if working and active_id != &"":
			var suffix := Loc.t("grindstone.mode_auto") if auto_batch else ""
			_state_label.text = Loc.t("grindstone.state_working", {
				"item": ItemDB.display_name_for(active_id, active_meta),
				"progress": int(prog * 100.0),
				"mode": suffix,
			})
			_state_label.add_theme_color_override("font_color", GOOD)
		elif not blocker.is_empty():
			_state_label.text = blocker
			_state_label.add_theme_color_override("font_color", WARN)
		elif in_id != &"" and in_count > 0:
			_state_label.text = Loc.t("grindstone.state_ready", {
				"item": ItemDB.display_name_for(in_id, in_meta),
				"count": in_count,
			})
			_state_label.add_theme_color_override("font_color", TEXT)
		else:
			_state_label.text = Loc.t("grindstone.state_waiting")
			_state_label.add_theme_color_override("font_color", MUTED)

	# Описание рецепта и шансов
	var preview_id := active_id if (working and active_id != &"") else in_id
	var preview_meta := active_meta if (working and active_id != &"") else in_meta
	if _odds_label != null:
		if preview_id != &"" and bool(_station.call("is_valid_input", preview_id)):
			var rec: Dictionary = _station.call("get_recipe_for", preview_id)
			var succ_id := StringName(rec.get("success_id", &""))
			var chance_pct := int(round(float(rec.get("chance", 1.0)) * 100.0))
			var t := "%.1f" % float(rec.get("time", 1.5))
			if preview_id == &"stone":
				_odds_label.text = Loc.t("grindstone.odds_stone", {
					"item": ItemDB.display_name(succ_id),
					"time": t,
				})
				_odds_label.add_theme_color_override("font_color", GOOD)
			elif preview_id == &"stone_blade_blank" or preview_id == &"pickaxe_head_blank" or preview_id == &"axe_head_blank" or preview_id == &"shovel_head_blank":
				var k_val := float(_station.call("get_blade_quality_exponent")) if _station.has_method("get_blade_quality_exponent") else 2.5
				_odds_label.text = Loc.t("grindstone.odds_blade_blank", {
					"target": ItemDB.display_name(succ_id),
					"exp": "%.1f" % k_val,
					"time": t,
				})
				_odds_label.add_theme_color_override("font_color", GOOD)
			elif preview_id == &"stone_blade" or preview_id == &"pickaxe_head" or preview_id == &"axe_head" or preview_id == &"shovel_head":
				var fail_pct := 100 - chance_pct
				var fail_id := StringName(rec.get("fail_id", &"pebble"))
				var cur_q := clampi(int(preview_meta.get("quality", 25)), 1, 100)
				_odds_label.text = Loc.t("grindstone.odds_blade_regrind", {
					"quality": cur_q,
					"chance": chance_pct,
					"fail": fail_pct,
					"scrap": ItemDB.display_name(fail_id),
					"time": t,
				})
				_odds_label.add_theme_color_override("font_color", WARN)
			else:
				var fail_pct := 100 - chance_pct
				var fail_id := StringName(rec.get("fail_id", &""))
				_odds_label.text = Loc.t("grindstone.odds_copper", {
					"target": ItemDB.display_name(succ_id),
					"chance": chance_pct,
					"fail": fail_pct,
					"scrap": ItemDB.display_name(fail_id),
					"time": t,
				})
				if chance_pct >= 70:
					_odds_label.add_theme_color_override("font_color", GOOD)
				elif chance_pct >= 50:
					_odds_label.add_theme_color_override("font_color", GOLD)
				else:
					_odds_label.add_theme_color_override("font_color", WARN)
		else:
			_odds_label.text = Loc.t("grindstone.odds_overview")
			_odds_label.add_theme_color_override("font_color", MUTED)

	# Кнопки управления
	if _btn_single != null:
		_btn_single.disabled = working or not can_start

	if _btn_batch != null:
		if auto_batch:
			_btn_batch.text = Loc.t("grindstone.btn_stop")
			_btn_batch.disabled = false
		else:
			_btn_batch.text = Loc.t("grindstone.btn_batch")
			_btn_batch.disabled = (not working and not can_start) or (working and in_count <= 0)

	if _btn_promote != null:
		var can_prom := bool(_station.call("can_promote_output"))
		_btn_promote.disabled = not can_prom

	# Лог последнего исхода + локальные подсказки
	var ev: Dictionary = _station.call("get_last_event")
	var seq := int(ev.get("seq", 0))
	if seq != _last_seen_seq:
		_last_seen_seq = seq
		_local_msg_timer = 0.0

	if _event_label != null:
		if _local_msg_timer > 0.0 and not _local_msg.is_empty():
			_event_label.text = _local_msg
			_event_label.add_theme_color_override("font_color", _local_msg_color)
		else:
			var ev_text := String(ev.get("text", ""))
			var ev_kind := String(ev.get("kind", "info"))
			_event_label.text = ev_text
			match ev_kind:
				"jackpot":
					_event_label.add_theme_color_override("font_color", GOLD)
				"success":
					_event_label.add_theme_color_override("font_color", GOOD)
				"fail":
					_event_label.add_theme_color_override("font_color", BAD)
				_:
					_event_label.add_theme_color_override("font_color", MUTED)

	if _stats_label != null:
		var st: Dictionary = _station.call("get_session_stats")
		var s_ok := int(st.get("success", 0))
		var s_fail := int(st.get("fail", 0))
		if s_ok + s_fail > 0:
			_stats_label.text = Loc.t("grindstone.series_stats", {"ok": s_ok, "fail": s_fail})
		else:
			_stats_label.text = ""


func _draw_slot(slot: HotbarSlot, item: Dictionary) -> void:
	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	if item_id == &"" or count <= 0:
		slot.clear_item()
		slot.tooltip_text = ""
		return
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	slot.set_item(ItemDB.icon_for(item_id, meta), count, meta)
	slot.tooltip_text = ItemDB.tooltip_for(item_id, meta)


func _close_other_uis() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in ["Inventory", "WorkbenchUI", "SawmillUI", "ChestUI", "FurnaceUI", "SwordAssemblyUI", "WorldsUI"]:
		var ui := parent.get_node_or_null(node_name)
		if ui != null and ui.has_method("is_open") and ui.is_open() \
				and ui.has_method("close"):
			ui.close()
