extends CanvasLayer
## Окно сборки меча (открывается по ПКМ по «Деревянной рукояти меча» в руке или в инвентаре).
##
## Показывает все отшлифованные каменные лезвия (`stone_blade`) из хотбара и сетки инвентаря,
## отсортированные по убыванию качества (1..100), с иконкой сколов, ступенью качества и итоговым уроном.
## По клику «Вставить лезвие» списывает 1 рукоять + выбранное лезвие и собирает `stone_sword` с тем же качеством.

const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

const PANEL_BG := Color(0.075, 0.08, 0.10, 0.98)
const PANEL_BORDER := Color(0.26, 0.28, 0.36, 1.0)
const CARD_BG := Color(0.055, 0.06, 0.078, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const TEXT := Color(0.92, 0.93, 0.98, 1.0)
const MUTED := Color(0.56, 0.58, 0.68, 1.0)
const GOOD := Color(0.45, 0.94, 0.54, 1.0)
const WARN := Color(1.0, 0.75, 0.34, 1.0)

const TOOL_HEAD_TO_RESULT := {
	&"pickaxe_head": &"pickaxe",
	&"axe_head": &"axe",
	&"shovel_head": &"shovel",
}

var _root: Control = null
var _hotbar: Node = null
var _inventory: Node = null
var _is_open := false
var _mode := "sword" # "sword" (рукоять + лезвие) | "tool" (палка + наконечник)

var _header_icon: TextureRect = null
var _title_label: Label = null
var _sub_label: Label = null
var _hilt_label: Label = null
var _list_box: VBoxContainer = null
var _status_label: Label = null
var _hint_label: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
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
	_build()
	_root.visible = was_open
	if was_open:
		_refresh()


func is_open() -> bool:
	return _is_open


func open(mode: String = "sword") -> void:
	if _root == null:
		_build()
	_close_other_uis()
	_mode = mode if (mode == "tool" or mode == "sword") else "sword"
	_is_open = true
	if _status_label != null:
		_status_label.text = ""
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


# ---------------------------------------------------------------------------
# Логика поиска лезвий и сборки меча
# ---------------------------------------------------------------------------

func _wanted_part_ids() -> Dictionary:
	if _mode == "tool":
		return TOOL_HEAD_TO_RESULT
	return {&"stone_blade": &"stone_sword"}


func _handle_item_id() -> StringName:
	return &"tool_handle" if _mode == "tool" else &"sword_hilt"


## Возвращает отсортированный по убыванию качества список подходящих отшлифованных частей у игрока:
## [{"source": "hotbar"|"grid", "index": int, "id": StringName, "meta": Dictionary, "quality": int}]
func list_available_blades() -> Array[Dictionary]:
	var blades: Array[Dictionary] = []
	var wanted := _wanted_part_ids()
	var parent := get_parent()
	if _hotbar == null and parent != null:
		_hotbar = parent.get_node_or_null("Hotbar")
	if _inventory == null and parent != null:
		_inventory = parent.get_node_or_null("Inventory")

	if _hotbar != null and _hotbar.has_method("get_item"):
		for i in 5:
			var item: Dictionary = _hotbar.call("get_item", i)
			var id := StringName(item.get("id", &""))
			var cnt := int(item.get("count", 0))
			if wanted.has(id) and cnt > 0:
				var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
				var q := clampi(int(m.get("quality", 50)), 1, 100)
				blades.append({
					"source": "hotbar",
					"index": i,
					"id": id,
					"meta": m.duplicate(true),
					"quality": q,
				})

	if _inventory != null and _inventory.has_method("get_grid_size"):
		var g_size := int(_inventory.call("get_grid_size"))
		for i in g_size:
			var item: Dictionary = _inventory.call("get_grid_item", i)
			var id := StringName(item.get("id", &""))
			var cnt := int(item.get("count", 0))
			if wanted.has(id) and cnt > 0:
				var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
				var q := clampi(int(m.get("quality", 50)), 1, 100)
				blades.append({
					"source": "grid",
					"index": i,
					"id": id,
					"meta": m.duplicate(true),
					"quality": q,
				})

	blades.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("quality", 0)) > int(b.get("quality", 0))
	)
	return blades


func count_hilts() -> int:
	var hid := _handle_item_id()
	if _inventory != null and _inventory.has_method("count_item"):
		return int(_inventory.call("count_item", hid))
	var total := 0
	if _hotbar != null and _hotbar.has_method("get_item"):
		for i in 5:
			var item: Dictionary = _hotbar.call("get_item", i)
			if StringName(item.get("id", &"")) == hid:
				total += int(item.get("count", 0))
	return total


func _consume_one_hilt() -> bool:
	var hid := _handle_item_id()
	# Если рукоять/палка прямо сейчас в активном слоте хотбара — списываем в первую очередь оттуда.
	if _hotbar != null and _hotbar.has_method("get_selected") and _hotbar.has_method("get_item"):
		var sel := int(_hotbar.call("get_selected"))
		var sel_item: Dictionary = _hotbar.call("get_item", sel)
		if StringName(sel_item.get("id", &"")) == hid and int(sel_item.get("count", 0)) > 0:
			var rem := int(sel_item.get("count", 0)) - 1
			if rem > 0:
				var m: Dictionary = sel_item.get("meta", {}) if sel_item.get("meta") is Dictionary else {}
				_hotbar.call("set_item", sel, hid, rem, m)
			else:
				_hotbar.call("clear_item", sel)
			return true
	if _inventory != null and _inventory.has_method("consume_item"):
		return bool(_inventory.call("consume_item", hid, 1))
	return false


## Собирает меч (sword_hilt + stone_blade) или инструмент (tool_handle + head).
func assemble_blade(source: String, slot_index: int) -> Dictionary:
	var wanted := _wanted_part_ids()
	if count_hilts() <= 0:
		_set_status(Loc.t("assembly.no_stick" if _mode == "tool" else "assembly.no_hilt"), WARN)
		return {}

	var part_item: Dictionary = {}
	if source == "hotbar" and _hotbar != null:
		part_item = _hotbar.call("get_item", slot_index)
	elif source == "grid" and _inventory != null:
		part_item = _inventory.call("get_grid_item", slot_index)

	var part_id := StringName(part_item.get("id", &""))
	if not wanted.has(part_id) or int(part_item.get("count", 0)) <= 0:
		_refresh()
		return {}

	var part_meta: Dictionary = part_item.get("meta", {}) if part_item.get("meta") is Dictionary else {}
	var q := clampi(int(part_meta.get("quality", 50)), 1, 100)
	var result_id: StringName = wanted[part_id]

	# 1. Забираем выбранную отшлифованную часть из её слота
	if source == "hotbar":
		var rem := int(part_item.get("count", 0)) - 1
		if rem > 0:
			_hotbar.call("set_item", slot_index, part_id, rem, part_meta)
		else:
			_hotbar.call("clear_item", slot_index)
	else:
		var rem := int(part_item.get("count", 0)) - 1
		_inventory.call("set_grid_item", slot_index, part_id, rem, part_meta)

	# 2. Списываем 1 рукоять / палку
	if not _consume_one_hilt():
		if source == "hotbar":
			_hotbar.call("set_item", slot_index, part_id, 1, part_meta)
		else:
			_inventory.call("set_grid_item", slot_index, part_id, 1, part_meta)
		_set_status(Loc.t("assembly.no_stick" if _mode == "tool" else "assembly.no_hilt"), WARN)
		return {}

	# 3. Выдаём готовый предмет с качеством и прочностью!
	var out_meta := ItemDB.init_durability_meta(result_id, {"quality": q})
	var equipped_to_weapon_slot := false

	if _mode == "sword" and _hotbar != null and _hotbar.has_method("get_weapon_item") and _hotbar.has_method("set_weapon_item"):
		var w_cur: Dictionary = _hotbar.call("get_weapon_item")
		if StringName(w_cur.get("id", &"")) == &"" or int(w_cur.get("count", 0)) <= 0:
			_hotbar.call("set_weapon_item", result_id, 1, out_meta)
			equipped_to_weapon_slot = true

	if not equipped_to_weapon_slot and _hotbar != null and _hotbar.has_method("add_item_leftover"):
		var left := int(_hotbar.call("add_item_leftover", result_id, 1, out_meta))
		if left > 0 and _inventory != null and _inventory.has_method("add_item_to_grid"):
			_inventory.call("add_item_to_grid", result_id, left, out_meta)

	if equipped_to_weapon_slot:
		_set_status(Loc.t("assembly.assembled_equipped", {
			"sword": ItemDB.display_name(result_id),
			"quality": q,
		}), GOOD)
	elif _mode == "tool":
		_set_status(Loc.t("assembly.assembled_tool_ok", {
			"tool": ItemDB.display_name(result_id),
			"quality": q,
		}), GOOD)
	else:
		var dmg := ItemDB.weapon_damage(result_id, out_meta)
		_set_status(Loc.t("assembly.assembled_ok", {
			"sword": ItemDB.display_name(result_id),
			"quality": q,
			"damage": dmg,
		}), GOOD)

	_refresh()
	return {
		"id": result_id,
		"meta": out_meta,
		"equipped_weapon_slot": equipped_to_weapon_slot,
	}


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
	dim.color = Color(0.01, 0.01, 0.02, 0.62)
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
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	# Шапка
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)

	var icon_box := Panel.new()
	icon_box.custom_minimum_size = Vector2(44.0, 44.0)
	icon_box.add_theme_stylebox_override("panel", _box(CARD_BG, SLOT_BORDER, 6, 1))
	header.add_child(icon_box)

	_header_icon = TextureRect.new()
	_header_icon.texture = ItemDB.icon(&"sword_hilt")
	_header_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header_icon.offset_left = 4.0
	_header_icon.offset_top = 4.0
	_header_icon.offset_right = -4.0
	_header_icon.offset_bottom = -4.0
	_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(_header_icon)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	header.add_child(title_box)

	_title_label = Label.new()
	_title_label.text = Loc.t("assembly.title")
	_title_label.add_theme_font_size_override("font_size", 19)
	_title_label.add_theme_color_override("font_color", TEXT)
	title_box.add_child(_title_label)

	_sub_label = Label.new()
	_sub_label.text = Loc.t("assembly.subtitle")
	_sub_label.add_theme_font_size_override("font_size", 10)
	_sub_label.add_theme_color_override("font_color", MUTED)
	title_box.add_child(_sub_label)

	var close_top := Button.new()
	close_top.text = "×"
	close_top.custom_minimum_size = Vector2(34.0, 34.0)
	close_top.add_theme_font_size_override("font_size", 18)
	close_top.pressed.connect(close)
	header.add_child(close_top)

	_hilt_label = Label.new()
	_hilt_label.add_theme_font_size_override("font_size", 12)
	_hilt_label.add_theme_color_override("font_color", TEXT)
	col.add_child(_hilt_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500.0, 250.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", GOOD)
	col.add_child(_status_label)

	_hint_label = Label.new()
	_hint_label.text = Loc.t("assembly.hint")
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", MUTED)
	col.add_child(_hint_label)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(bottom)

	var close_btn := Button.new()
	close_btn.text = Loc.t("common.close")
	close_btn.custom_minimum_size = Vector2(110.0, 34.0)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(close)
	bottom.add_child(close_btn)


func _refresh() -> void:
	if _list_box == null:
		return
	for ch in _list_box.get_children():
		_list_box.remove_child(ch)
		ch.queue_free()

	if _header_icon != null:
		_header_icon.texture = ItemDB.icon(_handle_item_id())
	if _title_label != null:
		_title_label.text = Loc.t("assembly.tool_title" if _mode == "tool" else "assembly.title")
	if _sub_label != null:
		_sub_label.text = Loc.t("assembly.tool_subtitle" if _mode == "tool" else "assembly.subtitle")
	if _hint_label != null:
		_hint_label.text = Loc.t("assembly.tool_hint" if _mode == "tool" else "assembly.hint")

	var hilts := count_hilts()
	if _hilt_label != null:
		if hilts > 0:
			_hilt_label.text = Loc.t("assembly.stick_status" if _mode == "tool" else "assembly.hilt_status", {"count": hilts})
			_hilt_label.add_theme_color_override("font_color", TEXT)
		else:
			_hilt_label.text = Loc.t("assembly.no_stick" if _mode == "tool" else "assembly.no_hilt")
			_hilt_label.add_theme_color_override("font_color", WARN)

	var blades := list_available_blades()
	if blades.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", _box(CARD_BG, SLOT_BORDER, 6, 1))
		var em := MarginContainer.new()
		em.add_theme_constant_override("margin_left", 14)
		em.add_theme_constant_override("margin_right", 14)
		em.add_theme_constant_override("margin_top", 18)
		em.add_theme_constant_override("margin_bottom", 18)
		empty_card.add_child(em)
		var lbl := Label.new()
		lbl.text = Loc.t("assembly.empty_tools" if _mode == "tool" else "assembly.empty_blades")
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", MUTED)
		em.add_child(lbl)
		_list_box.add_child(empty_card)
		return

	for entry in blades:
		_list_box.add_child(_make_blade_card(entry, hilts > 0))


func _make_blade_card(entry: Dictionary, has_hilt: bool) -> PanelContainer:
	var part_id := StringName(entry.get("id", &"stone_blade"))
	var result_id: StringName = _wanted_part_ids().get(part_id, &"stone_sword")
	var q := int(entry.get("quality", 50))
	var q_col := ItemDB.quality_color(q)
	var g_name := ItemDB.quality_grade_name(q)
	var out_meta := ItemDB.init_durability_meta(result_id, {"quality": q})

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(CARD_BG, q_col.darkened(0.35), 6, 1))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	card.add_child(m)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	m.add_child(row)

	var icon_panel := Panel.new()
	icon_panel.custom_minimum_size = Vector2(54.0, 54.0)
	icon_panel.add_theme_stylebox_override("panel", _box(Color(0.09, 0.10, 0.13), q_col, 5, 1))
	row.add_child(icon_panel)

	var tex := TextureRect.new()
	tex.texture = ItemDB.icon_for(result_id, out_meta)
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.offset_left = 4.0
	tex.offset_top = 4.0
	tex.offset_right = -4.0
	tex.offset_bottom = -4.0
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_panel.add_child(tex)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var title := Label.new()
	title.text = Loc.t("assembly.blade_card_title", {
		"item": ItemDB.display_name(part_id),
		"quality": q,
	})
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", q_col)
	info.add_child(title)

	var sub := Label.new()
	if _mode == "tool":
		sub.text = Loc.t("assembly.tool_card_sub", {
			"grade": g_name,
			"cd": "%.2f" % ItemDB.tool_cooldown_for(result_id, out_meta),
			"dur": int(out_meta.get("max_durability", 65)),
		})
	else:
		sub.text = Loc.t("assembly.blade_card_sub", {
			"grade": g_name,
			"damage": ItemDB.weapon_damage(result_id, out_meta),
		})
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", TEXT)
	info.add_child(sub)

	var btn := Button.new()
	btn.text = Loc.t("assembly.assemble_tool_btn" if _mode == "tool" else "assembly.insert_btn")
	btn.custom_minimum_size = Vector2(132.0, 36.0)
	btn.add_theme_font_size_override("font_size", 12)
	btn.disabled = not has_hilt
	var src := String(entry.get("source", ""))
	var idx := int(entry.get("index", -1))
	btn.pressed.connect(func(): assemble_blade(src, idx))
	row.add_child(btn)

	return card


func _set_status(text: String, color: Color) -> void:
	if _status_label != null:
		_status_label.text = text
		_status_label.add_theme_color_override("font_color", color)


func _box(bg: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


func _close_other_uis() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in ["Inventory", "WorkbenchUI", "SawmillUI", "GrindstoneUI", "ChestUI", "FurnaceUI"]:
		var ui := parent.get_node_or_null(node_name)
		if ui != null and ui.has_method("is_open") and ui.is_open() and ui.has_method("close"):
			ui.close()
