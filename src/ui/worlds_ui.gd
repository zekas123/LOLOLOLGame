extends CanvasLayer
## Планшет / Атлас миров (открывается на `ё` / `` ` ``).
##
## Позволяет переключаться между мирами из `WorldDB` и сбрасывать дополнительные миры
## (с генерацией нового `noise_seed` и перестройкой ресурсов/леса).

const WorldDB := preload("res://src/core/world_db.gd")
const Loc := preload("res://src/core/loc.gd")

const BEZEL_BG := Color(0.055, 0.06, 0.075, 0.99)
const BEZEL_BORDER := Color(0.24, 0.27, 0.36, 1.0)
const SCREEN_BG := Color(0.075, 0.082, 0.105, 1.0)
const CARD_BG := Color(0.055, 0.06, 0.08, 1.0)
const CARD_ACTIVE_BG := Color(0.085, 0.11, 0.155, 1.0)
const BORDER_MUTED := Color(0.21, 0.23, 0.30, 1.0)
const TEXT := Color(0.92, 0.94, 0.98, 1.0)
const MUTED := Color(0.56, 0.60, 0.70, 1.0)
const WARN := Color(1.0, 0.68, 0.32, 1.0)
const DANGER := Color(0.96, 0.42, 0.38, 1.0)

var _root: Control = null
var _list_box: VBoxContainer = null
var _current_label: Label = null
var _status_label: Label = null
var _confirm_overlay: Control = null
var _confirm_text: Label = null
var _pending_reset_id: StringName = &""
var _is_open := false
var _hotbar: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 13
	var parent := get_parent()
	if parent != null:
		_hotbar = parent.get_node_or_null("Hotbar")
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


func open() -> void:
	if _root == null:
		_build()
	_close_other_uis()
	_is_open = true
	_pending_reset_id = &""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if _status_label != null:
		_status_label.text = ""
	_root.visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(false)


func close() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	_pending_reset_id = &""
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


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if _chat_open():
		return
	if event.is_action_pressed("ui_cancel"):
		if _confirm_overlay != null and _confirm_overlay.visible:
			_cancel_reset()
		else:
			close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_QUOTELEFT or k.physical_keycode == KEY_QUOTELEFT):
			close()
			get_viewport().set_input_as_handled()


func _chat_open() -> bool:
	var chat := get_node_or_null("/root/Chat")
	return chat != null and chat.has_method("is_open") and chat.is_open()


# ---------------------------------------------------------------------------
# Построение планшета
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
	dim.color = Color(0.01, 0.012, 0.02, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	# Внешняя рамка планшета
	var tablet := PanelContainer.new()
	tablet.custom_minimum_size = Vector2(720.0, 520.0)
	var tablet_style := _box(BEZEL_BG, BEZEL_BORDER, 16, 3)
	tablet_style.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	tablet_style.shadow_size = 18
	tablet_style.shadow_offset = Vector2(0.0, 6.0)
	tablet.add_theme_stylebox_override("panel", tablet_style)
	center.add_child(tablet)

	var bezel_margin := MarginContainer.new()
	bezel_margin.add_theme_constant_override("margin_left", 14)
	bezel_margin.add_theme_constant_override("margin_right", 14)
	bezel_margin.add_theme_constant_override("margin_top", 12)
	bezel_margin.add_theme_constant_override("margin_bottom", 12)
	tablet.add_child(bezel_margin)

	# Внутренний экран планшета
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", _box(SCREEN_BG, Color(0.16, 0.18, 0.25), 10, 1))
	bezel_margin.add_child(screen)

	var scr_margin := MarginContainer.new()
	scr_margin.add_theme_constant_override("margin_left", 18)
	scr_margin.add_theme_constant_override("margin_right", 18)
	scr_margin.add_theme_constant_override("margin_top", 14)
	scr_margin.add_theme_constant_override("margin_bottom", 14)
	screen.add_child(scr_margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	scr_margin.add_child(col)

	# Верхняя строка планшета (статус-бар)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)

	var key_badge := PanelContainer.new()
	key_badge.add_theme_stylebox_override("panel", _box(Color(0.12, 0.15, 0.23), Color(0.38, 0.54, 0.88), 5, 1))
	var kb_lbl := Label.new()
	kb_lbl.text = " Ё "
	kb_lbl.add_theme_font_size_override("font_size", 13)
	kb_lbl.add_theme_color_override("font_color", Color(0.68, 0.82, 1.0))
	key_badge.add_child(kb_lbl)
	header.add_child(key_badge)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)

	var title := Label.new()
	title.text = Loc.t("worlds.title")
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", TEXT)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = Loc.t("worlds.subtitle")
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", MUTED)
	title_box.add_child(sub)

	_current_label = Label.new()
	_current_label.add_theme_font_size_override("font_size", 12)
	_current_label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	header.add_child(_current_label)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(34.0, 34.0)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# Разделитель
	var sep := HSeparator.new()
	col.add_child(sep)

	# Прокручиваемый список миров (с запасом на новые миры в будущем)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(650.0, 340.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 9)
	scroll.add_child(_list_box)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.45, 0.94, 0.54))
	col.add_child(_status_label)

	var footer := Label.new()
	footer.text = Loc.t("worlds.footer_hint")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", MUTED)
	col.add_child(footer)

	_build_confirm_overlay(screen)


func _build_confirm_overlay(parent: Control) -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.name = "ResetConfirm"
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	parent.add_child(_confirm_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400.0, 0.0)
	panel.add_theme_stylebox_override("panel", _box(SCREEN_BG, Color(0.75, 0.40, 0.34), 8, 2))
	center.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	m.add_child(col)

	var title := Label.new()
	title.text = Loc.t("worlds.reset_confirm_title")
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", DANGER)
	col.add_child(title)

	_confirm_text = Label.new()
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text.add_theme_font_size_override("font_size", 13)
	_confirm_text.add_theme_color_override("font_color", TEXT)
	col.add_child(_confirm_text)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)

	var cancel := Button.new()
	cancel.text = Loc.t("common.cancel")
	cancel.custom_minimum_size = Vector2(100.0, 34.0)
	cancel.pressed.connect(_cancel_reset)
	btns.add_child(cancel)

	var ok := Button.new()
	ok.text = Loc.t("worlds.reset_confirm_btn")
	ok.custom_minimum_size = Vector2(130.0, 34.0)
	ok.add_theme_stylebox_override("normal", _box(Color(0.32, 0.12, 0.12), Color(0.80, 0.34, 0.30), 4, 1))
	ok.add_theme_stylebox_override("hover", _box(Color(0.42, 0.16, 0.16), Color(0.94, 0.44, 0.38), 4, 1))
	ok.pressed.connect(_confirm_reset)
	btns.add_child(ok)


func _refresh() -> void:
	if _list_box == null:
		return
	for ch in _list_box.get_children():
		_list_box.remove_child(ch)
		ch.queue_free()

	var cur_scene_path := _current_scene_path()
	var cur_world := WorldDB.find_by_scene(cur_scene_path)
	if _current_label != null:
		var cname := WorldDB.display_name(cur_world) if not cur_world.is_empty() else "?"
		_current_label.text = Loc.t("worlds.current_badge", {"world": cname})

	for w in WorldDB.all():
		_list_box.add_child(_make_world_card(w, cur_scene_path))


func _make_world_card(w: Dictionary, cur_scene_path: String) -> PanelContainer:
	var wid := StringName(w.get("id", &""))
	var scene_path := String(w.get("scene", ""))
	var is_here := (scene_path == cur_scene_path)
	var accent: Color = w.get("accent", Color(0.45, 0.70, 0.95))
	var resettable := bool(w.get("resettable", false))
	var cur_seed := WorldDB.get_seed(wid)

	var card := PanelContainer.new()
	var bg := CARD_ACTIVE_BG if is_here else CARD_BG
	var border := accent if is_here else BORDER_MUTED
	card.add_theme_stylebox_override("panel", _box(bg, border, 7, 2 if is_here else 1))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	card.add_child(m)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	m.add_child(row)

	# Цветная полоска / эмблема мира
	var emblem := Panel.new()
	emblem.custom_minimum_size = Vector2(10.0, 62.0)
	emblem.add_theme_stylebox_override("panel", _box(accent, accent.lightened(0.2), 4, 0))
	row.add_child(emblem)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	row.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 8)
	info.add_child(top_line)

	var name_lbl := Label.new()
	name_lbl.text = WorldDB.display_name(w)
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", TEXT)
	top_line.add_child(name_lbl)

	var tag_panel := PanelContainer.new()
	tag_panel.add_theme_stylebox_override("panel", _box(accent.darkened(0.75), accent.darkened(0.2), 4, 1))
	var tag_lbl := Label.new()
	tag_lbl.text = " %s " % WorldDB.tag_text(w)
	tag_lbl.add_theme_font_size_override("font_size", 10)
	tag_lbl.add_theme_color_override("font_color", accent.lightened(0.25))
	tag_panel.add_child(tag_lbl)
	top_line.add_child(tag_panel)

	var desc_lbl := Label.new()
	desc_lbl.text = WorldDB.desc_text(w)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", MUTED)
	info.add_child(desc_lbl)

	var meta_lbl := Label.new()
	meta_lbl.text = "%s  ·  Seed #%d" % [WorldDB.resources_text(w), cur_seed]
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", Color(0.74, 0.78, 0.88))
	info.add_child(meta_lbl)

	# Правая колонка кнопок
	var actions := VBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 6)
	row.add_child(actions)

	var go_btn := Button.new()
	go_btn.custom_minimum_size = Vector2(138.0, 32.0)
	go_btn.add_theme_font_size_override("font_size", 12)
	if is_here:
		go_btn.text = Loc.t("worlds.here_btn")
		go_btn.disabled = true
	else:
		go_btn.text = Loc.t("worlds.travel_btn")
		go_btn.add_theme_stylebox_override("normal", _box(Color(0.13, 0.24, 0.36), accent, 5, 1))
		go_btn.add_theme_stylebox_override("hover", _box(Color(0.18, 0.32, 0.48), accent.lightened(0.2), 5, 1))
		go_btn.pressed.connect(func(): travel_to_world(wid))
	actions.add_child(go_btn)

	if resettable:
		var reset_btn := Button.new()
		reset_btn.text = Loc.t("worlds.reset_btn")
		reset_btn.custom_minimum_size = Vector2(138.0, 26.0)
		reset_btn.add_theme_font_size_override("font_size", 11)
		reset_btn.add_theme_color_override("font_color", WARN)
		reset_btn.pressed.connect(func(): _ask_reset(wid))
		actions.add_child(reset_btn)
	else:
		var lock_lbl := Label.new()
		lock_lbl.text = Loc.t("worlds.protected_label")
		lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_lbl.add_theme_font_size_override("font_size", 10)
		lock_lbl.add_theme_color_override("font_color", MUTED)
		actions.add_child(lock_lbl)

	return card


# ---------------------------------------------------------------------------
# Переход и сброс миров
# ---------------------------------------------------------------------------

func travel_to_world(world_id: StringName) -> void:
	var w := WorldDB.find(world_id)
	if w.is_empty():
		return
	var target_path := String(w.get("scene", ""))
	if target_path.is_empty():
		return
	close()
	var scene := get_tree().current_scene
	var loading := _find_loading_screen(scene)
	if loading != null:
		loading.show()
	get_tree().paused = true
	if _hotbar != null and _hotbar.has_method("save_inventory_to_file"):
		_hotbar.save_inventory_to_file()
	await get_tree().create_timer(0.35).timeout
	get_tree().change_scene_to_file(target_path)


func _ask_reset(world_id: StringName) -> void:
	var w := WorldDB.find(world_id)
	if w.is_empty() or not bool(w.get("resettable", false)):
		return
	_pending_reset_id = world_id
	if _confirm_text != null:
		_confirm_text.text = Loc.t("worlds.reset_confirm_body", {"world": WorldDB.display_name(w)})
	if _confirm_overlay != null:
		_confirm_overlay.visible = true
		_confirm_overlay.move_to_front()


func _cancel_reset() -> void:
	_pending_reset_id = &""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false


func _confirm_reset() -> void:
	var wid := _pending_reset_id
	_pending_reset_id = &""
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	if wid == &"":
		return
	var new_seed := WorldDB.reset_world(wid)
	if new_seed < 0:
		return
	var w := WorldDB.find(wid)
	var cur_path := _current_scene_path()
	if String(w.get("scene", "")) == cur_path:
		travel_to_world(wid)
		return
	if _status_label != null:
		_status_label.text = Loc.t("worlds.reset_done", {
			"world": WorldDB.display_name(w),
			"seed": new_seed,
		})
	_refresh()


func _current_scene_path() -> String:
	var sc := get_tree().current_scene
	if sc == null:
		return ""
	return sc.scene_file_path


func _find_loading_screen(scene: Node) -> Node:
	if scene == null:
		return null
	if scene.name == "LoadingScreen":
		return scene
	for child in scene.get_children():
		var found := _find_loading_screen(child)
		if found != null:
			return found
	return null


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
	for node_name in ["Inventory", "WorkbenchUI", "SawmillUI", "GrindstoneUI", "ChestUI", "FurnaceUI", "SwordAssemblyUI"]:
		var ui := parent.get_node_or_null(node_name)
		if ui != null and ui.has_method("is_open") and ui.is_open() and ui.has_method("close"):
			ui.close()
