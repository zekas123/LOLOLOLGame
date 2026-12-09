extends CanvasLayer
## Окно сундука: содержимое сундука и перенос вещей кликами.
##
## ЛКМ по слоту — перенести весь стак, ПКМ — одну штуку. Слоты сундука
## забирают предмет в инвентарь игрока, слоты игрока — кладут в сундук.

const HotbarSlot := preload("res://src/inventory/hotbar_slot.gd")
const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

const CHEST_SLOTS := 27
const CHEST_COLUMNS := 9
const CHEST_SLOT_SIZE := 52.0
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
var _chest_slots: Array = []
var _grid_slots: Array = []
var _hotbar_slots: Array = []
var _chest: Node = null
var _hotbar: Node = null
var _inventory: Node = null
var _is_open := false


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
	_chest_slots.clear()
	_grid_slots.clear()
	_hotbar_slots.clear()
	_build()
	_root.visible = was_open
	if was_open:
		_refresh()


func is_open() -> bool:
	return _is_open


func open(chest_node: Node) -> void:
	if chest_node == null or not chest_node.has_method("get_slot_count"):
		return
	if _is_open and _chest == chest_node:
		return
	_close_other_uis()
	_chest = chest_node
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
	_chest = null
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
	if _is_open and (not is_instance_valid(_chest) or not _chest.is_inside_tree()):
		close()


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
	title.text = Loc.t("chest.title")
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

	col.add_child(_section_label(Loc.t("chest.contents_section")))

	var chest_grid := GridContainer.new()
	chest_grid.columns = CHEST_COLUMNS
	chest_grid.add_theme_constant_override("h_separation", GAP)
	chest_grid.add_theme_constant_override("v_separation", GAP)
	col.add_child(chest_grid)
	for i in CHEST_SLOTS:
		var slot := _make_slot(i, CHEST_SLOT_SIZE, false)
		slot.gui_input.connect(_on_chest_slot_input.bind(i))
		chest_grid.add_child(slot)
		_chest_slots.append(slot)

	var hint := Label.new()
	hint.text = Loc.t("common.slot_transfer_hint")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)

	col.add_child(_section_label(Loc.t("chest.deposit_section")))

	var grid_count := 36
	if _inventory != null:
		grid_count = int(_inventory.call("get_grid_size"))

	var player_grid := GridContainer.new()
	player_grid.columns = GRID_COLUMNS
	player_grid.add_theme_constant_override("h_separation", GAP)
	player_grid.add_theme_constant_override("v_separation", GAP)
	col.add_child(player_grid)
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

	var take_all := Button.new()
	take_all.text = Loc.t("common.take_all")
	take_all.custom_minimum_size = Vector2(130.0, 34.0)
	take_all.add_theme_font_size_override("font_size", 13)
	take_all.pressed.connect(_take_all)
	buttons.add_child(take_all)

	var buttons_spacer := Control.new()
	buttons_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(buttons_spacer)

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

func _on_chest_slot_input(event: InputEvent, index: int) -> void:
	if not _is_open or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_withdraw(index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_withdraw(index, 1)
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
		_deposit(source, index, 0)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_deposit(source, index, 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _withdraw(index: int, limit: int) -> void:
	if _chest == null or _hotbar == null:
		return
	var item: Dictionary = _chest.call("get_slot", index)
	var item_id := StringName(item.get("id", &""))
	var count := int(item.get("count", 0))
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	if item_id == &"" or count <= 0:
		return
	if limit > 0:
		count = mini(limit, count)
	var left: int = int(_hotbar.call("add_item_leftover", item_id, count, meta))
	var moved := count - left
	if moved <= 0:
		return
	_chest.call("set_slot", index, item_id, int(item.get("count", 0)) - moved, meta)
	_refresh()


func _deposit(source: String, index: int, limit: int) -> void:
	if _chest == null:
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
	if limit > 0:
		count = mini(limit, count)
	var left: int = int(_chest.call("add_item", item_id, count, meta))
	var moved := count - left
	if moved <= 0:
		return
	var remaining := int(item.get("count", 0)) - moved
	if source == "grid":
		_inventory.call("set_grid_item", index, item_id, remaining, meta)
	elif remaining > 0:
		_hotbar.call("set_item", index, item_id, remaining, meta)
	else:
		_hotbar.call("clear_item", index)
	_refresh()


func _take_all() -> void:
	if _chest == null:
		return
	for i in int(_chest.call("get_slot_count")):
		_withdraw(i, 0)
	_refresh()


func _refresh() -> void:
	if _chest == null:
		return
	var chest_count := int(_chest.call("get_slot_count"))
	for i in _chest_slots.size():
		if i < chest_count:
			var chest_item: Dictionary = _chest.call("get_slot", i) as Dictionary
			_draw_slot(_chest_slots[i], chest_item)
		else:
			_chest_slots[i].clear_item()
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
		slot.tooltip_text = ""
		return
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	slot.set_item(ItemDB.icon_for(item_id, meta), count, meta)
	slot.tooltip_text = ItemDB.tooltip_for(item_id, meta)


func _close_other_uis() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in ["Inventory", "WorkbenchUI", "SawmillUI", "GrindstoneUI", "WorldsUI"]:
		var ui := parent.get_node_or_null(node_name)
		if ui != null and ui.has_method("is_open") and ui.is_open() \
				and ui.has_method("close"):
			ui.close()
