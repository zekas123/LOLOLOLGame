extends CanvasLayer
## Интерфейс пилорамы. Открывается ПКМ по установленной пилораме.
##
## Здесь перерабатываются бревна в палки и доски. Рецепты берутся из
## crafting_db.gd по полю station = &"sawmill".

const ItemDB := preload("res://src/core/item_db.gd")
const CraftingDB := preload("res://src/core/crafting_db.gd")
const Loc := preload("res://src/core/loc.gd")

const PANEL_BG := Color(0.075, 0.08, 0.10, 0.99)
const PANEL_BORDER := Color(0.28, 0.30, 0.38, 1.0)
const SLOT_BG := Color(0.10, 0.105, 0.13, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const DARK_BG := Color(0.05, 0.055, 0.07, 1.0)
const TEXT := Color(0.91, 0.92, 0.97, 1.0)
const MUTED := Color(0.55, 0.57, 0.66, 1.0)
const GOOD := Color(0.45, 0.95, 0.50, 1.0)
const BAD := Color(1.0, 0.42, 0.38, 1.0)
const WARN := Color(1.0, 0.72, 0.35, 1.0)

var _root: Control
var _is_open := false
var _inventory: Node
var _hotbar: Node

var _cards: Array[Dictionary] = []
var _status: Label
var _overlay: Control
var _confirm_label: Label
var _confirm_info: Label
var _pending: Dictionary = {}
var _busy := false
var _recipe_id: StringName = &""
var _time_left := 0.0
var _time_total := 0.0
var _progress: ProgressBar
var _status_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 11
	_rng.randomize()
	var parent := get_parent()
	_inventory = parent.get_node_or_null("Inventory") if parent != null else null
	_hotbar = parent.get_node_or_null("Hotbar") if parent != null else null
	_build()
	_refresh_cards()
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
	_cards.clear()
	_build()
	_refresh_cards()
	_root.visible = was_open


func _process(delta: float) -> void:
	# Если игрок открыл обычный инвентарь — пилораму закрываем.
	if _is_open and _inventory != null and _inventory.has_method("is_open") \
			and _inventory.is_open():
		_hide_for_other_ui()

	if _busy:
		_time_left -= delta
		if _progress != null:
			_progress.value = 100.0 * clampf(
				1.0 - _time_left / maxf(_time_total, 0.001), 0.0, 1.0)
		if _time_left <= 0.0:
			_finish_craft()

	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0 and _status != null:
			_status.text = ""


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func is_open() -> bool:
	return _is_open


func open() -> void:
	if _is_open:
		return
	if _inventory != null and _inventory.has_method("is_open") and _inventory.is_open():
		_inventory.close()
	_is_open = true
	_root.visible = true
	_refresh_cards()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_hud_visible(false)


func close() -> void:
	if _overlay != null:
		_overlay.visible = false
	_pending = {}
	if not _is_open:
		_root.visible = false
		return
	_is_open = false
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_hud_visible(true)


func _hide_for_other_ui() -> void:
	_is_open = false
	_root.visible = false
	if _overlay != null:
		_overlay.visible = false
	_pending = {}


func _set_hud_visible(value: bool) -> void:
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(value)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		if _is_confirm_open():
			_cancel_confirm()
		else:
			close()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Построение интерфейса
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(590.0, 0.0)
	panel.add_theme_stylebox_override("panel", _box(PANEL_BG, PANEL_BORDER, 8, 1))
	center.add_child(panel)

	var margin := _make_margin(18)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# --- Шапка ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)

	var icon_bg := Panel.new()
	icon_bg.custom_minimum_size = Vector2(54.0, 54.0)
	icon_bg.add_theme_stylebox_override("panel", _box(DARK_BG, SLOT_BORDER, 6, 1))
	header.add_child(icon_bg)

	var icon := TextureRect.new()
	icon.texture = ItemDB.icon(&"sawmill")
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 5.0
	icon.offset_top = 5.0
	icon.offset_right = -5.0
	icon.offset_bottom = -5.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_bg.add_child(icon)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 1)
	header.add_child(titles)

	var title := Label.new()
	title.text = Loc.t("sawmill.title")
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", TEXT)
	titles.add_child(title)

	var subtitle := Label.new()
	subtitle.text = Loc.t("sawmill.subtitle")
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", MUTED)
	titles.add_child(subtitle)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(38.0, 38.0)
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# --- Список рецептов ---
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 330.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	for recipe in CraftingDB.sawmill_recipes():
		list.add_child(_make_card(recipe))

	_status = Label.new()
	_status.custom_minimum_size = Vector2(0.0, 20.0)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", MUTED)
	col.add_child(_status)

	var footer := Label.new()
	footer.text = Loc.t("common.esc_to_close")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.42, 0.44, 0.52, 1.0))
	col.add_child(footer)

	_build_confirm_overlay()


func _make_card(recipe: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0.0, 98.0)
	card.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 6, 1))

	var margin := _make_margin(10)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)

	var icon_bg := Panel.new()
	icon_bg.custom_minimum_size = Vector2(56.0, 56.0)
	icon_bg.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 5, 1))
	row.add_child(icon_bg)

	var icon := TextureRect.new()
	icon.texture = ItemDB.icon(StringName(recipe.get("result", &"")))
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 5.0
	icon.offset_top = 5.0
	icon.offset_right = -5.0
	icon.offset_bottom = -5.0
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
	name_label.add_theme_font_size_override("font_size", 17)
	name_label.add_theme_color_override("font_color", TEXT)
	info.add_child(name_label)

	var ingredients_label := Label.new()
	ingredients_label.add_theme_font_size_override("font_size", 12)
	ingredients_label.add_theme_color_override("font_color", MUTED)
	ingredients_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(ingredients_label)

	var result_id := StringName(recipe.get("result", &""))
	var craft_t := "%.1f" % float(recipe.get("craft_time", 2.0))
	var yield_text := ""
	if result_id == &"stick":
		yield_text = Loc.t("sawmill.yield_sticks", {"time": craft_t})
	elif result_id == &"boards":
		yield_text = Loc.t("sawmill.yield_boards", {"time": craft_t})
	else:
		yield_text = Loc.t("sawmill.yield_default", {"time": craft_t})
	var yield_label := Label.new()
	yield_label.add_theme_font_size_override("font_size", 11)
	yield_label.add_theme_color_override("font_color", WARN)
	yield_label.text = yield_text
	info.add_child(yield_label)

	var button := Button.new()
	button.text = Loc.t("sawmill.process_btn")
	button.custom_minimum_size = Vector2(104.0, 40.0)
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(_on_craft_pressed.bind(recipe))
	row.add_child(button)

	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0.0, 6.0)
	progress.show_percentage = false
	progress.max_value = 100.0
	progress.value = 0.0
	progress.visible = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.36, 0.78, 0.44, 1.0)
	fill.set_corner_radius_all(3)
	progress.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.075, 0.09, 1.0)
	bg.set_corner_radius_all(3)
	progress.add_theme_stylebox_override("background", bg)
	col.add_child(progress)

	_cards.append({
		"id": recipe.get("id", &""),
		"recipe": recipe,
		"panel": card,
		"icon_bg": icon_bg,
		"ingredients": ingredients_label,
		"button": button,
		"progress": progress,
	})
	return card


func _build_confirm_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "Confirm"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	_root.add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390.0, 0.0)
	panel.add_theme_stylebox_override("panel",
		_box(PANEL_BG, Color(0.34, 0.42, 0.60), 7, 1))
	center.add_child(panel)

	var margin := _make_margin(18)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var title := Label.new()
	title.text = Loc.t("common.confirm_title")
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", MUTED)
	col.add_child(title)

	_confirm_label = Label.new()
	_confirm_label.add_theme_font_size_override("font_size", 18)
	_confirm_label.add_theme_color_override("font_color", TEXT)
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_confirm_label)

	_confirm_info = Label.new()
	_confirm_info.add_theme_font_size_override("font_size", 12)
	_confirm_info.add_theme_color_override("font_color", MUTED)
	_confirm_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_confirm_info)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(buttons)

	var cancel := Button.new()
	cancel.text = Loc.t("common.cancel")
	cancel.custom_minimum_size = Vector2(100.0, 36.0)
	cancel.pressed.connect(_cancel_confirm)
	buttons.add_child(cancel)

	var ok := Button.new()
	ok.text = Loc.t("sawmill.process_btn")
	ok.custom_minimum_size = Vector2(100.0, 36.0)
	ok.add_theme_stylebox_override("normal",
		_box(Color(0.14, 0.30, 0.18), Color(0.36, 0.72, 0.42), 4, 1))
	ok.add_theme_stylebox_override("hover",
		_box(Color(0.17, 0.38, 0.22), Color(0.45, 0.85, 0.50), 4, 1))
	ok.add_theme_stylebox_override("pressed",
		_box(Color(0.11, 0.24, 0.14), Color(0.30, 0.60, 0.36), 4, 1))
	ok.pressed.connect(_confirm_craft)
	buttons.add_child(ok)


# ---------------------------------------------------------------------------
# Крафт
# ---------------------------------------------------------------------------

func _refresh_cards() -> void:
	_progress = null
	for card in _cards:
		var recipe: Dictionary = card.get("recipe", {})
		var recipe_id: StringName = recipe.get("id", &"")
		var can_craft := _can_craft(recipe)
		var active := _busy and _recipe_id == recipe_id

		var panel := card.get("panel") as PanelContainer
		var icon_bg := card.get("icon_bg") as Panel
		var button := card.get("button") as Button
		var progress := card.get("progress") as ProgressBar

		var bg := Color(0.11, 0.19, 0.13, 1.0) if can_craft else SLOT_BG
		var border := Color(0.32, 0.68, 0.38, 1.0) if can_craft else SLOT_BORDER
		panel.add_theme_stylebox_override("panel", _box(bg, border, 6, 1))

		var icon_bg_color := Color(0.15, 0.33, 0.18, 1.0) if can_craft \
			else Color(0.16, 0.16, 0.19, 1.0)
		var icon_border := Color(0.36, 0.75, 0.42, 1.0) if can_craft else SLOT_BORDER
		icon_bg.add_theme_stylebox_override("panel", _box(icon_bg_color, icon_border, 5, 1))

		button.disabled = _busy or not can_craft
		button.text = Loc.t("sawmill.processing_btn") if active else Loc.t("sawmill.process_btn")

		var ingredients_label := card.get("ingredients") as Label
		if ingredients_label != null:
			ingredients_label.text = _ingredients_text(recipe)

		progress.visible = active
		if active:
			_progress = progress
			progress.value = 100.0 * clampf(
				1.0 - _time_left / maxf(_time_total, 0.001), 0.0, 1.0)


func _on_craft_pressed(recipe: Dictionary) -> void:
	if _busy:
		return
	if not _can_craft(recipe):
		_set_status(Loc.t("common.not_enough_resources"), BAD)
		return
	_show_confirm(recipe)


func _show_confirm(recipe: Dictionary) -> void:
	_pending = recipe
	var result_id := StringName(recipe.get("result", &""))
	_confirm_label.text = Loc.t("sawmill.confirm_question", {"item": ItemDB.display_name(result_id)})
	var yield_text := ""
	if result_id == &"stick":
		yield_text = Loc.t("sawmill.confirm_yield_sticks")
	elif result_id == &"boards":
		yield_text = Loc.t("sawmill.confirm_yield_boards")
	else:
		yield_text = Loc.t("sawmill.confirm_yield_default")
	_confirm_info.text = Loc.t("sawmill.confirm_details", {
		"ingredients": _ingredients_text(recipe),
		"yield": yield_text,
		"time": "%.1f" % float(recipe.get("craft_time", 2.0)),
	})
	_overlay.visible = true
	_overlay.move_to_front()


func _is_confirm_open() -> bool:
	return _overlay != null and _overlay.visible


func _cancel_confirm() -> void:
	_pending = {}
	if _overlay != null:
		_overlay.visible = false


func _confirm_craft() -> void:
	if _pending.is_empty():
		return
	var recipe := _pending
	_pending = {}
	if _overlay != null:
		_overlay.visible = false
	_start_craft(recipe)


func _start_craft(recipe: Dictionary) -> void:
	if _busy:
		return
	if not _can_craft(recipe):
		_set_status(Loc.t("common.not_enough_resources"), BAD)
		return

	var ingredients: Dictionary = recipe.get("ingredients", {})
	for key in ingredients:
		if not _consume_item(StringName(key), int(ingredients[key])):
			_set_status(Loc.t("common.not_enough_resources"), BAD)
			_refresh_cards()
			return

	_busy = true
	_recipe_id = recipe.get("id", &"")
	_time_total = maxf(0.1, float(recipe.get("craft_time", 1.0)))
	_time_left = _time_total
	_set_status(Loc.t("sawmill.processing_status"), MUTED)
	_refresh_cards()


func _finish_craft() -> void:
	var recipe := CraftingDB.find(_recipe_id)
	_busy = false
	_progress = null
	_time_left = 0.0
	_recipe_id = &""

	if recipe.is_empty():
		_refresh_cards()
		return

	var chance := clampf(float(recipe.get("success_chance", 1.0)), 0.0, 1.0)
	if _rng.randf() < chance:
		var result_id := StringName(recipe.get("result", &""))
		var amount := int(recipe.get("amount", 1))
		if result_id == &"stick":
			amount = randi_range(2, 5)
		elif result_id == &"boards":
			amount = randi_range(0, 3)
		if amount > 0:
			_grant_item(result_id, amount)
			_set_status(Loc.t("sawmill.done_status", {
				"item": ItemDB.display_name(result_id),
				"amount": amount,
			}), GOOD)
		else:
			_set_status(Loc.t("sawmill.empty_boards_status"), WARN)
	else:
		_set_status(Loc.t("craft.fail_status"), BAD)

	_refresh_cards()


func _can_craft(recipe: Dictionary) -> bool:
	var ingredients: Dictionary = recipe.get("ingredients", {})
	for key in ingredients:
		if _count_item(StringName(key)) < int(ingredients[key]):
			return false
	return true


func _count_item(item_id: StringName) -> int:
	if _inventory != null and _inventory.has_method("count_item"):
		return int(_inventory.count_item(item_id))
	var total := 0
	if _hotbar != null:
		for i in 5:
			var item: Dictionary = _hotbar.get_item(i)
			if StringName(item.get("id", &"")) == item_id:
				total += int(item.get("count", 0))
	return total


func _consume_item(item_id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	if _inventory != null and _inventory.has_method("consume_item"):
		return bool(_inventory.consume_item(item_id, amount))
	if _hotbar == null:
		return false
	if _count_item(item_id) < amount:
		return false
	var left := amount
	for i in 5:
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
			_hotbar.set_item(i, StringName(item.get("id", &"")), new_count)
		left -= take
	return left <= 0


func _grant_item(item_id: StringName, amount: int) -> void:
	if _hotbar != null and _hotbar.has_method("add_item"):
		_hotbar.add_item(item_id, amount)
	elif _inventory != null and _inventory.has_method("add_item_to_grid"):
		_inventory.add_item_to_grid(item_id, amount)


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


func _set_status(text: String, color: Color) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_timer = 4.0


func _chance_color(chance: float) -> Color:
	if chance >= 0.8:
		return GOOD
	if chance >= 0.6:
		return WARN
	return BAD


# ---------------------------------------------------------------------------
# Мелкие строители
# ---------------------------------------------------------------------------

func _box(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


func _make_margin(value: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", value)
	margin.add_theme_constant_override("margin_right", value)
	margin.add_theme_constant_override("margin_top", value)
	margin.add_theme_constant_override("margin_bottom", value)
	return margin
