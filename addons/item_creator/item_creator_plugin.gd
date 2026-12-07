@tool
extends EditorPlugin
## «Item Creator» — мастер создания предметов.
##
## Правая панель редактора → вкладка «Item Creator». Заполняешь форму:
##   • id, название, описание;
##   • иконку (Texture2D);
##   • тип: материал / блок / инструмент / устанавливаемый;
##   • для блока — тип вокселя;
##   • для инструмента — какие воксели копает, рубит ли деревья, сила;
##   • для устанавливаемого — 3D-модель, масштаб, габариты, id станции;
##   • для материала — можно сразу сгенерировать скрипт-заготовку.
##
## По кнопке «Создать предмет» плагин:
##   1. сохраняет `res://data/items/<id>.tres`;
##   2. для устанавливаемого собирает `<Name>.tscn` из модели
##      (StaticBody3D + PlacedStructure + коллизия);
##   3. при необходимости пишет `items/behaviors/<id>_behavior.gd`;
##   4. обновляет манифест `items/item_paths.txt`.
##
## Игре не нужен перезапуск: `item_db.gd` читает .tres при старте.

const ITEMS_DIR := "res://data/items"

const ItemDefScript := preload("res://data/items/item_def.gd")
const Core := preload("res://addons/item_creator/item_creator_core.gd")

var _dock: VBoxContainer
var _status: Label

var _id_edit: LineEdit
var _name_edit: LineEdit
var _desc_edit: LineEdit
var _icon_picker: EditorResourcePicker
var _kind_option: OptionButton
var _stack_spin: SpinBox

var _block_group: VBoxContainer
var _block_type_spin: SpinBox

var _tool_group: VBoxContainer
var _voxel_types_edit: LineEdit
var _chops_check: CheckBox
var _power_spin: SpinBox
var _cooldown_spin: SpinBox

var _place_group: VBoxContainer
var _model_picker: EditorResourcePicker
var _model_scale_spin: SpinBox
var _model_y_spin: SpinBox
var _place_x: SpinBox
var _place_y: SpinBox
var _place_z: SpinBox
var _station_edit: LineEdit

var _behavior_group: VBoxContainer
var _behavior_check: CheckBox
var _behavior_picker: EditorResourcePicker

func _enter_tree() -> void:
	if _dock != null:
		return
	_build_dock()

func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null

# ---------------------------------------------------------------------------
# Интерфейс
# ---------------------------------------------------------------------------

func _build_dock() -> void:
	_dock = VBoxContainer.new()
	_dock.name = "ItemCreator"
	_dock.custom_minimum_size = Vector2(330, 0)
	_dock.add_theme_constant_override("separation", 6)

	var title := Label.new()
	title.text = "Новый предмет"
	title.add_theme_font_size_override("font_size", 16)
	_dock.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dock.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 4)
	scroll.add_child(form)

	_id_edit = LineEdit.new()
	_id_edit.placeholder_text = "furnace (a-z, 0-9, _)"
	_add_field("id", _id_edit, form)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Печь"
	_add_field("Название", _name_edit, form)

	_desc_edit = LineEdit.new()
	_desc_edit.placeholder_text = "необязательно"
	_add_field("Описание", _desc_edit, form)

	_icon_picker = EditorResourcePicker.new()
	_icon_picker.base_type = "Texture2D"
	_icon_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field("Иконка для слота", _icon_picker, form)

	_kind_option = OptionButton.new()
	_kind_option.add_item("Материал", ItemDefScript.Kind.MATERIAL)
	_kind_option.add_item("Блок (ставится в террейн)", ItemDefScript.Kind.BLOCK)
	_kind_option.add_item("Инструмент", ItemDefScript.Kind.TOOL)
	_kind_option.add_item("Устанавливаемый объект", ItemDefScript.Kind.PLACEABLE)
	_kind_option.select(0)
	_kind_option.item_selected.connect(_on_kind_changed)
	_add_field("Тип", _kind_option, form)

	_stack_spin = _spin(1, 9999, 1, 999)
	_add_field("Максимум в слоте", _stack_spin, form)

	# --- Блок ---
	_block_group = _make_group("Блок", form)
	_block_type_spin = _spin(0, 32, 1, 3)
	_add_field("Тип вокселя (1 трава, 2 земля, 3 камень, 4 дерево)", _block_type_spin, _block_group)

	# --- Инструмент ---
	_tool_group = _make_group("Инструмент", form)
	_voxel_types_edit = LineEdit.new()
	_voxel_types_edit.placeholder_text = "например: 3, 5, 6"
	_add_field("Типы вокселей (через запятую)", _voxel_types_edit, _tool_group)
	_chops_check = CheckBox.new()
	_chops_check.text = "Рубит деревья"
	_tool_group.add_child(_chops_check)
	_power_spin = _spin(1, 32, 1, 1)
	_add_field("Сила удара", _power_spin, _tool_group)
	_cooldown_spin = _spin(0.05, 5.0, 0.05, 0.45)
	_add_field("Пауза между ударами, сек", _cooldown_spin, _tool_group)

	# --- Устанавливаемый ---
	_place_group = _make_group("Устанавливаемый объект", form)
	_model_picker = EditorResourcePicker.new()
	_model_picker.base_type = "PackedScene"
	_model_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field("3D-модель (.glb / .tscn)", _model_picker, _place_group)
	_model_scale_spin = _spin(0.01, 100000.0, 1.0, 350.0)
	_add_field("Масштаб модели", _model_scale_spin, _place_group)
	_model_y_spin = _spin(-10000.0, 10000.0, 1.0, 0.0)
	_add_field("Смещение модели по Y", _model_y_spin, _place_group)

	var size_row := HBoxContainer.new()
	_place_x = _spin(1, 10000, 1, 100)
	_place_y = _spin(1, 10000, 1, 100)
	_place_z = _spin(1, 10000, 1, 100)
	size_row.add_child(_place_x)
	size_row.add_child(_place_y)
	size_row.add_child(_place_z)
	_add_field("Габариты X / Y / Z", size_row, _place_group)

	_station_edit = LineEdit.new()
	_station_edit.placeholder_text = "workbench / sawmill / grindstone"
	_add_field("id станции для ПКМ (необязательно)", _station_edit, _place_group)

	# --- Скрипт предмета ---
	_behavior_group = _make_group("Скрипт предмета", form)
	_behavior_check = CheckBox.new()
	_behavior_check.text = "Создать заготовку скрипта"
	_behavior_group.add_child(_behavior_check)
	_behavior_picker = EditorResourcePicker.new()
	_behavior_picker.base_type = "Script"
	_behavior_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_field("…или выбери готовый скрипт", _behavior_picker, _behavior_group)

	# --- Кнопки ---
	var buttons := HBoxContainer.new()
	var create_button := Button.new()
	create_button.text = "Создать предмет"
	create_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_button.pressed.connect(_on_create_pressed)
	buttons.add_child(create_button)

	var refresh_button := Button.new()
	refresh_button.text = "Обновить"
	refresh_button.tooltip_text = "Пересобрать список items/item_paths.txt"
	refresh_button.pressed.connect(_on_refresh_pressed)
	buttons.add_child(refresh_button)
	_dock.add_child(buttons)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Заполни поля и нажми «Создать предмет»."
	_dock.add_child(_status)

	_on_kind_changed(0)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)

func _add_field(text: String, control: Control, parent: Control) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82))
	parent.add_child(label)
	parent.add_child(control)

func _make_group(title: String, parent: Control) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = "— %s —" % title
	label.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
	group.add_child(label)
	parent.add_child(group)
	return group

func _spin(min_value: float, max_value: float, step: float, value: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = value
	spin.allow_greater = true
	return spin

func _on_kind_changed(_index: int) -> void:
	if _block_group == null:
		return
	var kind := _kind_option.get_selected_id()
	_block_group.visible = kind == ItemDefScript.Kind.BLOCK
	_tool_group.visible = kind == ItemDefScript.Kind.TOOL
	_place_group.visible = kind == ItemDefScript.Kind.PLACEABLE
	_behavior_group.visible = kind == ItemDefScript.Kind.MATERIAL

# ---------------------------------------------------------------------------
# Создание
# ---------------------------------------------------------------------------

func _on_create_pressed() -> void:
	var id := _id_edit.text.strip_edges().to_lower().replace(" ", "_")
	if not Core.is_valid_id(id):
		_set_status("id: только латиница a-z, цифры и «_».", true)
		return
	if FileAccess.file_exists("%s/%s.tres" % [ITEMS_DIR, id]):
		_set_status("Предмет «%s» уже существует: items/%s.tres" % [id, id], true)
		return

	var icon: Resource = _icon_picker.edited_resource
	if icon == null or not (icon is Texture2D):
		_set_status("Выбери иконку (Texture2D).", true)
		return

	var kind: int = _kind_option.get_selected_id()
	var model: Resource = _model_picker.edited_resource
	if kind == ItemDefScript.Kind.PLACEABLE and model == null:
		_set_status("Для устанавливаемого предмета нужна 3D-модель.", true)
		return

	var def = ItemDefScript.new()
	def.set("id", StringName(id))
	var display := _name_edit.text.strip_edges()
	def.set("display_name", display if not display.is_empty() else id)
	def.set("description", _desc_edit.text.strip_edges())
	def.set("icon", icon)
	def.set("kind", kind)
	def.set("max_stack", int(_stack_spin.value))
	def.set("block_type", int(_block_type_spin.value))

	var voxels: Array[int] = []
	for part in _voxel_types_edit.text.split(",", false):
		var piece := part.strip_edges()
		if piece.is_valid_int():
			voxels.append(int(piece))
	def.set("tool_voxel_types", voxels)
	def.set("tool_chops_trees", _chops_check.button_pressed)
	def.set("tool_power", int(_power_spin.value))
	def.set("tool_cooldown", float(_cooldown_spin.value))

	var scene_path := ""
	if kind == ItemDefScript.Kind.PLACEABLE:
		var built := Core.build_placeable_scene(
			id,
			model as PackedScene,
			StringName(_station_edit.text.strip_edges()),
			float(_model_scale_spin.value),
			float(_model_y_spin.value),
			Vector3(_place_x.value, _place_y.value, _place_z.value))
		if built.is_empty():
			_set_status("Не удалось собрать сцену постройки.", true)
			return
		scene_path = String(built.get("path", ""))
		def.set("placeable_scene", built.get("scene"))
		def.set("model_3d", model)
		def.set("place_size", Vector3(_place_x.value, _place_y.value, _place_z.value))
		def.set("station_id", StringName(_station_edit.text.strip_edges()))

	var behavior_note := ""
	if kind == ItemDefScript.Kind.MATERIAL:
		var picked: Resource = _behavior_picker.edited_resource
		if picked is Script:
			def.set("behavior", picked)
		elif _behavior_check.button_pressed:
			var made := Core.write_behavior_template(id)
			if made == null:
				behavior_note = " (скрипт не создался)"
			else:
				def.set("behavior", made)
				behavior_note = " + items/behaviors/%s_behavior.gd" % id

	var item_path := "%s/%s.tres" % [ITEMS_DIR, id]
	var err := ResourceSaver.save(def, item_path)
	if err != OK:
		_set_status("Ошибка сохранения %s: %d" % [item_path, err], true)
		return

	Core.refresh_manifest()
	EditorInterface.get_resource_filesystem().scan()

	var extra := ""
	if not scene_path.is_empty():
		extra = "\nСцена постройки: %s" % scene_path
	_set_status("Готово: %s%s%s" % [item_path, behavior_note, extra], false)

func _on_refresh_pressed() -> void:
	Core.refresh_manifest()
	EditorInterface.get_resource_filesystem().scan()
	_set_status("Список предметов обновлён.", false)

func _set_status(text: String, is_error: bool) -> void:
	if _status == null:
		return
	_status.text = text
	var color := Color(1.0, 0.45, 0.4) if is_error else Color(0.45, 1.0, 0.55)
	_status.add_theme_color_override("font_color", color)
