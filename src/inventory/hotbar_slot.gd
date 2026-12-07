extends Panel
## Один слот хотбара: номер слота, иконка, количество и подсветка активного.
##
## Используется и в HUD (справа), и в окне инвентаря в блоке
## «СНАРЯЖЕНИЕ», чтобы оба места выглядели одинаково.

const BG := Color(0.10, 0.105, 0.13, 1.0)
const BORDER := Color(0.24, 0.25, 0.32, 1.0)
const BG_ACTIVE := Color(0.15, 0.17, 0.27, 1.0)
const BORDER_ACTIVE := Color(0.56, 0.63, 1.0, 1.0)
const NUMBER_COLOR := Color(0.52, 0.55, 0.66, 1.0)
const NUMBER_ACTIVE := Color(0.93, 0.95, 1.0, 1.0)

var index := 0
var active := false

var _icon: TextureRect
var _count: Label
var _number: Label


## Создаёт содержимое слота. Вызывается один раз после new().
func configure(slot_index: int, slot_size: float) -> void:
	index = slot_index
	custom_minimum_size = Vector2(slot_size, slot_size)

	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 8.0
	_icon.offset_top = 8.0
	_icon.offset_right = -8.0
	_icon.offset_bottom = -8.0
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_count = Label.new()
	_count.name = "Count"
	_count.text = ""
	_count.visible = false
	_count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_count.offset_left = -42.0
	_count.offset_top = -24.0
	_count.offset_right = -6.0
	_count.offset_bottom = -4.0
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.add_theme_font_size_override("font_size", 12)
	_count.add_theme_color_override("font_color", Color(0.85, 0.87, 0.95))
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)

	# Номер рисуем последним, чтобы он не пропадал под иконкой.
	_number = Label.new()
	_number.name = "Number"
	_number.text = str(slot_index + 1)
	_number.add_theme_font_size_override("font_size", 11)
	_number.add_theme_color_override("font_color", NUMBER_COLOR)
	_number.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	_number.add_theme_constant_override("shadow_offset_x", 1)
	_number.add_theme_constant_override("shadow_offset_y", 1)
	_number.position = Vector2(6.0, 3.0)
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_number)

	_apply_style()


func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	_apply_style()


func set_item(icon: Texture2D, amount: int = 0) -> void:
	if _icon == null:
		return
	_icon.texture = icon
	_set_amount(amount)


func clear_item() -> void:
	if _icon == null:
		return
	_icon.texture = null
	_set_amount(0)


func has_item() -> bool:
	return _icon != null and _icon.texture != null


func _set_amount(amount: int) -> void:
	var show_count := amount > 1
	_count.text = str(amount) if show_count else ""
	_count.visible = show_count


func _apply_style() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BG_ACTIVE if active else BG
	style.border_color = BORDER_ACTIVE if active else BORDER
	style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(4)
	style.anti_aliasing = true
	add_theme_stylebox_override("panel", style)

	if _number != null:
		_number.add_theme_color_override("font_color", NUMBER_ACTIVE if active else NUMBER_COLOR)