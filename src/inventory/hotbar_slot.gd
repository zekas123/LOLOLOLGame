extends Panel
## Один слот хотбара: номер слота, иконка, количество и подсветка активного.
##
## Используется и в HUD (справа), и в окне инвентаря в блоке
## «СНАРЯЖЕНИЕ», чтобы оба места выглядели одинаково.

const BG := Color(0.10, 0.105, 0.13, 1.0)
const BORDER := Color(0.24, 0.25, 0.32, 1.0)
const BG_ACTIVE := Color(0.15, 0.17, 0.27, 1.0)
const BORDER_ACTIVE := Color(0.56, 0.63, 1.0, 1.0)
const BG_WEAPON := Color(0.13, 0.105, 0.095, 1.0)
const BORDER_WEAPON := Color(0.46, 0.34, 0.24, 1.0)
const BG_COMBAT := Color(0.26, 0.12, 0.10, 1.0)
const BORDER_COMBAT := Color(1.0, 0.56, 0.26, 1.0)
const NUMBER_COLOR := Color(0.52, 0.55, 0.66, 1.0)
const NUMBER_ACTIVE := Color(0.93, 0.95, 1.0, 1.0)
const NUMBER_COMBAT := Color(1.0, 0.84, 0.46, 1.0)

var index := 0
var active := false
var is_weapon_slot := false
var combat_active := false

var _icon: TextureRect
var _count: Label
var _number: Label
var _quality_badge: Label
var _dur_bg: ColorRect
var _dur_fill: ColorRect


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

	_quality_badge = Label.new()
	_quality_badge.name = "QualityBadge"
	_quality_badge.text = ""
	_quality_badge.visible = false
	_quality_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quality_badge.offset_left = -40.0
	_quality_badge.offset_top = 3.0
	_quality_badge.offset_right = -5.0
	_quality_badge.offset_bottom = 19.0
	_quality_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quality_badge.add_theme_font_size_override("font_size", 10)
	_quality_badge.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_quality_badge.add_theme_constant_override("shadow_offset_x", 1)
	_quality_badge.add_theme_constant_override("shadow_offset_y", 1)
	_quality_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quality_badge)

	_dur_bg = ColorRect.new()
	_dur_bg.name = "DurabilityBg"
	_dur_bg.color = Color(0.05, 0.05, 0.07, 0.88)
	_dur_bg.visible = false
	_dur_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dur_bg.offset_left = 6.0
	_dur_bg.offset_right = -6.0
	_dur_bg.offset_top = -7.0
	_dur_bg.offset_bottom = -3.0
	_dur_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dur_bg)

	_dur_fill = ColorRect.new()
	_dur_fill.name = "DurabilityFill"
	_dur_fill.color = Color(0.35, 0.90, 0.45, 1.0)
	_dur_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dur_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dur_bg.add_child(_dur_fill)

	_apply_style()


func set_slot_label(label_text: String) -> void:
	if _number != null:
		_number.text = label_text
		_number.visible = not label_text.is_empty()


func set_weapon_slot_mode(weapon_mode: bool, is_combat_on: bool = false) -> void:
	is_weapon_slot = weapon_mode
	combat_active = is_combat_on
	_apply_style()


func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	_apply_style()


func set_item(icon: Texture2D, amount: int = 0, meta: Dictionary = {}) -> void:
	if _icon == null:
		return
	_icon.texture = icon
	_set_amount(amount)
	_set_meta(meta)


func clear_item() -> void:
	if _icon == null:
		return
	_icon.texture = null
	_set_amount(0)
	_set_meta({})


func has_item() -> bool:
	return _icon != null and _icon.texture != null


func _set_amount(amount: int) -> void:
	var show_count := amount > 1
	_count.text = str(amount) if show_count else ""
	_count.visible = show_count


func _set_meta(meta: Dictionary) -> void:
	if _dur_bg != null and _dur_fill != null:
		if not meta.is_empty() and meta.has("durability") and meta.has("max_durability"):
			var max_d := maxi(1, int(meta.get("max_durability", 1)))
			var cur_d := clampi(int(meta.get("durability", max_d)), 0, max_d)
			var ratio := clampf(float(cur_d) / float(max_d), 0.0, 1.0)
			_dur_bg.visible = true
			_dur_fill.anchor_right = ratio
			if ratio > 0.5:
				_dur_fill.color = Color(0.35, 0.90, 0.45, 1.0)
			elif ratio > 0.25:
				_dur_fill.color = Color(0.95, 0.78, 0.28, 1.0)
			else:
				_dur_fill.color = Color(0.95, 0.32, 0.28, 1.0)
		else:
			_dur_bg.visible = false
	if _quality_badge == null:
		return
	if meta.is_empty() or not meta.has("quality"):
		_quality_badge.text = ""
		_quality_badge.visible = false
		return
	var q := clampi(int(meta.get("quality", 0)), 1, 100)
	_quality_badge.text = ("★%d" % q) if q >= 93 else str(q)
	var col := Color(0.95, 0.52, 0.44)
	if q >= 93:
		col = Color(1.0, 0.86, 0.32)
	elif q >= 66:
		col = Color(0.46, 0.88, 0.98)
	elif q >= 31:
		col = Color(0.84, 0.90, 0.52)
	_quality_badge.add_theme_color_override("font_color", col)
	_quality_badge.visible = true


func _apply_style() -> void:
	var style := StyleBoxFlat.new()
	if is_weapon_slot:
		style.bg_color = BG_COMBAT if combat_active else BG_WEAPON
		style.border_color = BORDER_COMBAT if combat_active else BORDER_WEAPON
		style.set_border_width_all(2 if combat_active else 1)
	else:
		style.bg_color = BG_ACTIVE if active else BG
		style.border_color = BORDER_ACTIVE if active else BORDER
		style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(4)
	style.anti_aliasing = true
	add_theme_stylebox_override("panel", style)

	if _number != null:
		if is_weapon_slot:
			_number.add_theme_color_override("font_color", NUMBER_COMBAT if combat_active else Color(0.86, 0.68, 0.48))
		else:
			_number.add_theme_color_override("font_color", NUMBER_ACTIVE if active else NUMBER_COLOR)