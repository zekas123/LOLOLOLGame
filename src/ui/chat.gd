extends CanvasLayer
## Внутриигровой чат с простыми командами.
##
## Открыть: Enter / T (пустое поле) или "/" (сразу со слэшем).
## Закрыть: Esc или Enter на пустом поле. Отправить: Enter.
##
## Почему чат не ломает управление:
##   * пока поле ввода в фокусе, мышь и клавиши забирает UI, а игровые
##     скрипты дополнительно проверяют Chat.is_open() (см. character.gd,
##     hotbar.gd, inventory.gd) — поэтому W/A/S/D, пробел, цифры и K
##     не срабатывают, пока ты печатаешь;
##   * чат не перехватывает события в _input, когда открыт — иначе LineEdit
##     не получил бы текст. Вместо этого он помечен как "открытый интерфейс"
##     и игровые обработчики молчат сами.
##
## Команды: /help, /gm, /give, /spawn, /tp, /pos, /speed, /delinv, /clear.

const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")

const PANEL_WIDTH := 640.0
const PANEL_HEIGHT := 220.0
const MARGIN := 24.0
const MAX_LINES := 200

const COLOR_SYSTEM := "#c9c3b6"
const COLOR_CHAT := "#f2f0ea"
const COLOR_COMMAND := "#8ab4f8"
const COLOR_OK := "#9ee493"
const COLOR_ERROR := "#ff8a80"

var _is_open := false
var _root: Control
var _panel: PanelContainer
var _log: RichTextLabel
var _line: LineEdit
var _lines: Array[String] = []
var _history: Array[String] = []
var _history_index := -1
var _welcome_shown := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128
	add_to_group(&"chat_ui")
	_build()
	_set_open(false)
	get_viewport().size_changed.connect(_layout)
	var loc_node := get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_signal("locale_changed"):
		loc_node.connect("locale_changed", func(_l: String):
			if _line != null:
				_line.placeholder_text = Loc.t("chat.placeholder"))


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func is_open() -> bool:
	return _is_open

func open_chat(prefix: String = "") -> void:
	if _is_open:
		return
	# Не открываемся поверх инвентаря/станции и во время загрузки мира.
	if get_tree().paused or _game_ui_open():
		return
	_set_open(true)
	_line.text = prefix
	_line.caret_column = _line.text.length()
	if not _welcome_shown:
		_welcome_shown = true
		_print_colored(COLOR_SYSTEM, Loc.t("chat.welcome"))

func close_chat() -> void:
	if not _is_open:
		return
	_set_open(false)

func toggle_chat() -> void:
	if _is_open:
		close_chat()
	else:
		open_chat()


# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	if _is_open:
		# Пока открыт, чат забирает Esc и стрелки истории. Весь остальной
		# текст уходит в LineEdit обычным путём — событие мы НЕ помечаем
		# обработанным, иначе поле ввода останется пустым.
		match key.keycode:
			KEY_ESCAPE:
				close_chat()
				get_viewport().set_input_as_handled()
			KEY_UP:
				_history_step(-1)
				get_viewport().set_input_as_handled()
			KEY_DOWN:
				_history_step(1)
				get_viewport().set_input_as_handled()
		return

	if get_viewport().is_input_handled():
		return
	if get_tree().paused or _game_ui_open():
		return

	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_T:
			open_chat()
			get_viewport().set_input_as_handled()
		KEY_SLASH:
			open_chat("/")
			get_viewport().set_input_as_handled()


func _history_step(direction: int) -> void:
	if _history.is_empty():
		return
	if _history_index < 0:
		_history_index = _history.size()
	_history_index = clampi(_history_index + direction, 0, _history.size())
	if _history_index >= _history.size():
		_line.text = ""
	else:
		_line.text = _history[_history_index]
	_line.caret_column = _line.text.length()


# ---------------------------------------------------------------------------
# Отправка и команды
# ---------------------------------------------------------------------------

func _on_text_submitted(text: String) -> void:
	var line := text.strip_edges()
	if line.is_empty():
		close_chat()
		return

	_history.append(line)
	_history_index = -1
	_line.text = ""

	if line.begins_with("/"):
		_print_colored(COLOR_COMMAND, "> " + line)
		_run_command(line.substr(1))
	else:
		_print_colored(COLOR_CHAT, Loc.t("chat.you_prefix", {"text": line}))


func _run_command(raw: String) -> void:
	var parts := raw.strip_edges().split(" ", false)
	if parts.is_empty():
		return
	var cmd := String(parts[0]).to_lower()
	var args: Array = Array(parts).slice(1)

	match cmd:
		"help", "?":
			_cmd_help()
		"gm", "creative", "creative_mode":
			_cmd_gm()
		"give", "item":
			_cmd_give(args)
		"spawn", "place":
			_cmd_spawn(args)
		"tp", "teleport":
			_cmd_tp(args)
		"pos", "where":
			_cmd_pos()
		"speed":
			_cmd_speed(args)
		"delinv", "clear_inv", "clearinv":
			_cmd_delinv()
		"lang", "locale":
			_cmd_lang(args)
		"clear", "cls":
			_clear_log()
		_:
			_error(Loc.t("chat.unknown_cmd", {"cmd": cmd}))


func _cmd_help() -> void:
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_header"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_gm"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_give"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_spawn"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_tp"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_pos"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_speed"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_delinv"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_lang"))
	_print_colored(COLOR_SYSTEM, Loc.t("chat.help_clear"))


func _cmd_gm() -> void:
	var player := _player()
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	var creative = player.get("creative_inv")
	if creative == null or not creative.has_method("toggle"):
		_error(Loc.t("chat.err_no_gm"))
		return
	creative.call("toggle")
	var active := false
	if creative.has_method("is_active"):
		active = bool(creative.call("is_active"))
	if active:
		_ok(Loc.t("chat.gm_on"))
	else:
		_system(Loc.t("chat.gm_off"))


func _cmd_give(args: Array) -> void:
	if args.is_empty():
		_error(Loc.t("chat.give_usage"))
		return
	var id := StringName(String(args[0]).to_lower())
	if not ItemDB.has(id):
		var hint := _suggest_ids(String(args[0]))
		var sim := Loc.t("chat.similar_suffix", {"list": hint}) if hint != "" else ""
		_error(Loc.t("chat.err_no_item", {"id": id, "similar": sim}))
		return
	var amount := 1
	if args.size() > 1 and String(args[1]).is_valid_int():
		amount = maxi(1, mini(int(args[1]), 9999))
	var player := _player()
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	var hotbar = player.get_node_or_null("Hotbar")
	if hotbar == null or not hotbar.has_method("add_item"):
		_error(Loc.t("chat.err_no_hotbar"))
		return
	hotbar.call("add_item", id, amount)
	_ok(Loc.t("chat.give_ok", {"item": ItemDB.display_name(id), "amount": amount}))


func _cmd_spawn(args: Array) -> void:
	if args.is_empty():
		_error(Loc.t("chat.spawn_usage"))
		return
	var id := StringName(String(args[0]).to_lower())
	if not ItemDB.has(id) or not ItemDB.is_placeable_item(id):
		var hint := _suggest_ids(String(args[0]))
		var sim := Loc.t("chat.similar_suffix", {"list": hint}) if hint != "" else ""
		_error(Loc.t("chat.err_not_placeable", {"id": id, "similar": sim}))
		return
	var scene := ItemDB.placeable_scene(id)
	if scene == null:
		_error(Loc.t("chat.err_no_scene", {"id": id}))
		return
	var player := _player() as Node3D
	var world := get_tree().current_scene
	if player == null or world == null:
		_error(Loc.t("chat.err_no_world"))
		return
	var node := scene.instantiate() as Node3D
	if node == null:
		_error(Loc.t("chat.err_instantiate", {"id": id}))
		return
	world.add_child(node)
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	var spot: Vector3 = player.global_position + forward.normalized() * 220.0
	node.global_position = spot
	node.rotation.y = player.rotation.y
	_ok(Loc.t("chat.spawn_ok", {"item": ItemDB.display_name(id)}))


func _cmd_tp(args: Array) -> void:
	var player := _player() as Node3D
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	if args.size() < 3:
		_cmd_pos()
		return
	for i in 3:
		if not String(args[i]).is_valid_float():
			_error(Loc.t("chat.tp_usage"))
			return
	var target := Vector3(float(args[0]), float(args[1]), float(args[2]))
	player.global_position = target
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	_ok(Loc.t("chat.tp_ok", {"pos": _fmt_vec(target)}))


func _cmd_pos() -> void:
	var player := _player() as Node3D
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	_system(Loc.t("chat.pos_ok", {"pos": _fmt_vec(player.global_position)}))


## Очищает весь инвентарь: хотбар, оружейный слот и сетку.
func _cmd_delinv() -> void:
	var player := _player()
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	var hotbar = player.get_node_or_null("Hotbar")
	if hotbar == null or not hotbar.has_method("clear_all"):
		_error(Loc.t("chat.err_no_hotbar"))
		return
	hotbar.call("clear_all")
	_ok(Loc.t("chat.delinv_ok"))


func _cmd_speed(args: Array) -> void:
	var player := _player()
	if player == null:
		_error(Loc.t("chat.err_no_player"))
		return
	var multiplier := 1.0
	if not args.is_empty():
		if not String(args[0]).is_valid_float():
			_error(Loc.t("chat.speed_usage"))
			return
		multiplier = clampf(float(args[0]), 0.1, 20.0)
	player.set("speed_multiplier", multiplier)
	_ok(Loc.t("chat.speed_ok", {"mult": "%.2f" % multiplier}))


func _cmd_lang(args: Array) -> void:
	var list_str := ", ".join(Loc.available_locales())
	if args.is_empty():
		_system(Loc.t("chat.lang_current", {
			"code": Loc.get_locale(),
			"name": Loc.get_locale_name(),
			"list": list_str,
		}))
		_system(Loc.t("chat.lang_external_dir", {"path": Loc.user_packs_global_dir()}))
		return

	var arg := String(args[0]).to_lower()
	if arg == "reload":
		Loc.reload_packs()
		_ok(Loc.t("chat.lang_reloaded", {"list": ", ".join(Loc.available_locales())}))
		return

	if Loc.set_locale(arg):
		_ok(Loc.t("chat.lang_switched", {
			"code": Loc.get_locale(),
			"name": Loc.get_locale_name(),
		}))
	else:
		_error(Loc.t("chat.lang_not_found", {"code": arg, "list": list_str}))


# ---------------------------------------------------------------------------
# Утилиты
# ---------------------------------------------------------------------------

func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


func _game_ui_open() -> bool:
	var player := _player()
	if player == null or not player.has_method("_is_ui_open"):
		return false
	return bool(player.call("_is_ui_open"))


func _suggest_ids(needle: String) -> String:
	var needle_lower := needle.to_lower()
	var found: Array[String] = []
	for item_id in ItemDB.all_ids():
		if String(item_id).contains(needle_lower):
			found.append(String(item_id))
		if found.size() >= 6:
			break
	return ", ".join(found)


func _fmt_vec(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


func _set_open(value: bool) -> void:
	_is_open = value
	if _panel != null:
		_panel.visible = value
	if value:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _line != null:
			_line.grab_focus()
	else:
		if _line != null:
			_line.release_focus()
		if _player() != null and not _other_ui_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _other_ui_open() -> bool:
	# _is_open уже false на этот момент, поэтому чат сам себя не считает.
	return _game_ui_open()


func _print_colored(color: String, text: String) -> void:
	_lines.append("[color=%s]%s[/color]" % [color, _escape(text)])
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
	if _log != null:
		_log.text = "\n".join(_lines)


func _system(text: String) -> void:
	_print_colored(COLOR_SYSTEM, text)


func _ok(text: String) -> void:
	_print_colored(COLOR_OK, text)


func _error(text: String) -> void:
	_print_colored(COLOR_ERROR, text)


func _clear_log() -> void:
	_lines.clear()
	if _log != null:
		_log.text = ""


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


# ---------------------------------------------------------------------------
# Построение интерфейса (как в inventory.gd — всё кодом)
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 0.0
	_panel.anchor_top = 1.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = MARGIN
	_panel.offset_top = -(MARGIN + PANEL_HEIGHT)
	_panel.offset_right = MARGIN + PANEL_WIDTH
	_panel.offset_bottom = -MARGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_root.add_child(_panel)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)

	_log = RichTextLabel.new()
	_log.name = "Log"
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.fit_content = false
	_log.custom_minimum_size = Vector2(0, PANEL_HEIGHT - 74)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.mouse_filter = Control.MOUSE_FILTER_PASS
	_log.add_theme_font_size_override("normal_font_size", 14)
	_log.add_theme_font_size_override("bold_font_size", 14)
	_log.add_theme_color_override("default_color", Color(0.95, 0.94, 0.9))
	_log.add_theme_constant_override("line_separation", 2)
	column.add_child(_log)

	_line = LineEdit.new()
	_line.name = "Input"
	_line.placeholder_text = Loc.t("chat.placeholder")
	_line.max_length = 256
	_line.add_theme_font_size_override("font_size", 15)
	_line.add_theme_color_override("font_color", Color(0.97, 0.96, 0.92))
	_line.add_theme_color_override("caret_color", Color(0.95, 0.95, 0.9))
	_line.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.4))
	_line.add_theme_stylebox_override("normal", _make_input_style(false))
	_line.add_theme_stylebox_override("focus", _make_input_style(true))
	_line.text_submitted.connect(_on_text_submitted)
	column.add_child(_line)

	_layout()


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.05, 0.06, 0.85)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	return sb


func _make_input_style(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45 if not focused else 0.6)
	sb.border_color = Color(1, 1, 1, 0.18 if not focused else 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _layout() -> void:
	if _panel == null:
		return
	var viewport_width := get_viewport().get_visible_rect().size.x
	var width: float = minf(PANEL_WIDTH, maxf(280.0, viewport_width - MARGIN * 2.0))
	_panel.offset_right = _panel.offset_left + width
