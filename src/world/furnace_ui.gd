extends CanvasLayer
## Окно печи: 3 слота (топливо, руда, результат), шкала энергии, прогресс плавки, кнопка очистки.
## ЛКМ по слоту — перенести стак, ПКМ — одну штуку. В слот результата нельзя класть вручную.

const HotbarSlot := preload("res://src/inventory/hotbar_slot.gd")
const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

const PEACH_SLOTS := 3
const GRID_COLUMNS := 9
const GRID_SLOT_SIZE := 44.0
const HOTBAR_SLOTS := 5
const HOTBAR_SLOT_SIZE := 52.0
const GAP := 4

const PANEL_BG := Color(0.075, 0.08, 0.10, 0.98)
const PANEL_BORDER := Color(0.20, 0.21, 0.27, 1.0)
const SLOT_BG := Color(0.10, 0.105, 0.13, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const TEXT := Color(0.91, 0.92, 0.97, 1.0)
const MUTED := Color(0.55, 0.57, 0.66, 1.0)

var _root: Control
var _furnace: Node = null
var _hotbar: Node = null
var _inventory: Node = null
var _is_open := false
var _fuel_slots: Array = []
var _grid_slots: Array = []
var _hotbar_slots: Array = []
var _energy_bar: ProgressBar = null
var _smelt_bar: ProgressBar = null
var _fuel_label: Label = null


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
	_fuel_slots.clear()
	_grid_slots.clear()
	_hotbar_slots.clear()
	_build()
	_root.visible = was_open
	if was_open:
		_refresh()


func is_open() -> bool:
	return _is_open


func open(furnace_node: Node) -> void:
	if furnace_node == null or not furnace_node.has_method("get_slot_count"):
		return
	if _is_open and _furnace == furnace_node:
		return
	_close_other_uis()
	_furnace = furnace_node
	_is_open = true
	_root.visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(false)


func close() -> void:
	if not _is_open:
		_root.visible = false
		return
	_is_open = false
	_furnace = null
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


func _process(_delta: float) -> void:
	if _is_open and (not is_instance_valid(_furnace) or not _furnace.is_inside_tree()):
		close()
	if _is_open and _furnace != null:
		# Полное обновление UI каждый кадр — все слоты и шкалы.
		_refresh()
		if _furnace.has_method("get_fuel_ratio") and _energy_bar != null:
			_energy_bar.value = float(_furnace.call("get_fuel_ratio")) * 100.0
		if _furnace.has_method("get_smelt_progress") and _smelt_bar != null:
			_smelt_bar.value = float(_furnace.call("get_smelt_progress")) * 100.0
		if _fuel_label != null and _furnace.has_method("is_smelting") and _furnace.has_method("get_fuel_ratio") and _furnace.has_method("get_smelt_progress"):
			var ratio := float(_furnace.call("get_fuel_ratio"))
			var smelt := float(_furnace.call("get_smelt_progress"))
			var state := Loc.t("furnace.state_burning") if _furnace.call("is_smelting") else Loc.t("furnace.state_ready")
			if _furnace.has_method("get_status_hint"):
				state = String(_furnace.call("get_status_hint"))
			_fuel_label.text = Loc.t("furnace.status_line", {
				"energy": int(ratio * 100),
				"smelt": int(smelt * 100),
				"state": state,
			})


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.02, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(PANEL_BG, PANEL_BORDER, 8, 2))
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

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)

	var title := Label.new()
	title.text = Loc.t("furnace.title")
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", TEXT)
	header.add_child(title)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)

	var close_top := Button.new()
	close_top.text = Loc.t("common.close")
	close_top.add_theme_font_size_override("font_size", 13)
	close_top.pressed.connect(close)
	header.add_child(close_top)

	# --- Печь: 3 слота + шкалы ---
	var furnace_box := VBoxContainer.new()
	furnace_box.add_theme_constant_override("separation", 6)
	col.add_child(furnace_box)

	var slots_row := HBoxContainer.new()
	slots_row.add_theme_constant_override("separation", GAP)
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	furnace_box.add_child(slots_row)

	var slot_labels := [
		Loc.t("furnace.slot_fuel"),
		Loc.t("furnace.slot_ore"),
		Loc.t("furnace.slot_result"),
	]
	for i in PEACH_SLOTS:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		var slot := _make_slot(i, 56.0, false)
		slot.gui_input.connect(_on_furnace_slot_input.bind(i))
		cell.add_child(slot)
		_fuel_slots.append(slot)
		var lbl := Label.new()
		lbl.text = slot_labels[i]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", MUTED)
		cell.add_child(lbl)
		slots_row.add_child(cell)

	# Шкала энергии.
	var energy_hb := HBoxContainer.new()
	energy_hb.add_theme_constant_override("separation", 8)
	energy_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	furnace_box.add_child(energy_hb)

	var energy_label := Label.new()
	energy_label.text = Loc.t("furnace.energy_label")
	energy_label.add_theme_font_size_override("font_size", 12)
	energy_label.add_theme_color_override("font_color", MUTED)
	energy_hb.add_child(energy_label)

	var energy_bar_bg := ColorRect.new()
	energy_bar_bg.custom_minimum_size = Vector2(200.0, 16.0)
	energy_bar_bg.add_theme_stylebox_override("panel", _box(Color(0.2, 0.15, 0.1), Color(0.5, 0.4, 0.3), 4, 1))
	energy_hb.add_child(energy_bar_bg)

	_energy_bar = ProgressBar.new()
	_energy_bar.custom_minimum_size = Vector2(200.0, 16.0)
	_energy_bar.max_value = 100.0
	_energy_bar.value = 0.0
	_energy_bar.show_percentage = false
	energy_hb.add_child(_energy_bar)

	# Шкала плавки.
	var smelt_hb := HBoxContainer.new()
	smelt_hb.add_theme_constant_override("separation", 8)
	smelt_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	furnace_box.add_child(smelt_hb)

	var smelt_label := Label.new()
	smelt_label.text = Loc.t("furnace.smelt_label")
	smelt_label.add_theme_font_size_override("font_size", 12)
	smelt_label.add_theme_color_override("font_color", MUTED)
	smelt_hb.add_child(smelt_label)

	var smelt_bar_bg := ColorRect.new()
	smelt_bar_bg.custom_minimum_size = Vector2(200.0, 16.0)
	smelt_bar_bg.add_theme_stylebox_override("panel", _box(Color(0.15, 0.2, 0.1), Color(0.4, 0.5, 0.4), 4, 1))
	smelt_hb.add_child(smelt_bar_bg)

	_smelt_bar = ProgressBar.new()
	_smelt_bar.custom_minimum_size = Vector2(200.0, 16.0)
	_smelt_bar.max_value = 100.0
	_smelt_bar.value = 0.0
	_smelt_bar.show_percentage = false
	smelt_hb.add_child(_smelt_bar)

	_fuel_label = Label.new()
	_fuel_label.text = Loc.t("furnace.state_ready")
	_fuel_label.add_theme_font_size_override("font_size", 12)
	_fuel_label.add_theme_color_override("font_color", TEXT)
	furnace_box.add_child(_fuel_label)

	var hint := Label.new()
	hint.text = Loc.t("furnace.hint")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)

	col.add_child(_section_label(Loc.t("common.player_inventory")))

	var player_grid := GridContainer.new()
	player_grid.columns = GRID_COLUMNS
	player_grid.add_theme_constant_override("h_separation", GAP)
	player_grid.add_theme_constant_override("v_separation", GAP)
	col.add_child(player_grid)

	var grid_count := 36
	if _inventory != null:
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

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	col.add_child(buttons)

	var buttons_spacer := Control.new()
	buttons_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(buttons_spacer)

	var clear_button := Button.new()
	clear_button.text = Loc.t("furnace.clear_btn")
	clear_button.custom_minimum_size = Vector2(130.0, 34.0)
	clear_button.add_theme_font_size_override("font_size", 13)
	clear_button.pressed.connect(_clear_furnace)
	buttons.add_child(clear_button)

	var close_button := Button.new()
	close_button.text = Loc.t("common.close")
	close_button.custom_minimum_size = Vector2(110.0, 34.0)
	close_button.add_theme_font_size_override("font_size", 13)
	close_button.pressed.connect(close)
	buttons.add_child(close_button)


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
# Перенос предметов
# ---------------------------------------------------------------------------

func _on_furnace_slot_input(event: InputEvent, index: int) -> void:
	if not _is_open or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_withdraw_from_furnace(index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_withdraw_from_furnace(index, 1)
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
		_deposit_to_furnace(source, index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_deposit_to_furnace(source, index, 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _withdraw_from_furnace(index: int, limit: int) -> void:
	if _furnace == null or _hotbar == null:
		return
	if index == 2 and _furnace.has_method("withdraw_result"):
		_furnace.call("withdraw_result", limit, _hotbar, _inventory)
		return
	var item: Dictionary = _furnace.call("get_slot", index)
	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	if item_id == &"" or count <= 0:
		return
	if limit > 0:
		count = mini(limit, count)

	# Забираем из печи (работает и со слотом результата).
	var taken := int(_furnace.call("decrement_slot", index, count))
	if taken <= 0:
		return

	# Пытаемся положить в хотбар. Что не влезло — возвращаем обратно в печь.
	var leftover := int(_hotbar.call("add_item_leftover", item_id, taken))
	if leftover > 0:
		_furnace.call("_add_to_slot", index, item_id, leftover)


func _deposit_to_furnace(source: String, index: int, limit: int) -> void:
	if _furnace == null:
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
	if item_id == &"" or count <= 0:
		return
	if limit > 0:
		count = mini(limit, count)
	var left: int = int(_furnace.call("add_item_leftover", item_id, count))
	var moved := count - left
	if moved <= 0:
		return
	var remaining := int(item.get("count", 0)) - moved
	if source == "grid":
		_inventory.call("set_grid_item", index, item_id, remaining)
	elif remaining > 0:
		_hotbar.call("set_item", index, item_id, remaining)
	else:
		_hotbar.call("clear_item", index)


func _clear_furnace() -> void:
	if _furnace == null:
		return
	_furnace.call("clear_furnace", _hotbar, _inventory)


func _refresh() -> void:
	if _furnace == null:
		return
	for i in _fuel_slots.size():
		if i < PEACH_SLOTS:
			var slot_item: Dictionary = _furnace.call("get_slot", i) as Dictionary
			_draw_slot(_fuel_slots[i], slot_item)
		else:
			_fuel_slots[i].clear_item()
	if _inventory != null:
		for i in _grid_slots.size():
			var grid_item: Dictionary = _inventory.call("get_grid_item", i) as Dictionary
			_draw_slot(_grid_slots[i], grid_item)
	if _hotbar != null:
		for i in _hotbar_slots.size():
			var hotbar_item: Dictionary = _hotbar.call("get_item", i) as Dictionary
			_draw_slot(_hotbar_slots[i], hotbar_item)


func _draw_slot(slot: HotbarSlot, item: Dictionary) -> void:
	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	if item_id == &"" or count <= 0:
		slot.clear_item()
		return
	slot.set_item(ItemDB.icon(item_id), count)


func _close_other_uis() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in ["Inventory", "WorkbenchUI", "SawmillUI", "GrindstoneUI", "ChestUI"]:
		var ui := parent.get_node_or_null(node_name)
		if ui != null and ui.has_method("is_open") and ui.is_open() \
				and ui.has_method("close"):
			ui.close()
