extends CanvasLayer
## Инвентарь в духе CRMP-меню: слева персонаж и снаряжение, справа сетка слотов.
##
## Это ДВА независимых окна: «ПЕРСОНАЖ» и «ИНВЕНТАРЬ». Каждое таскается за
## свою шапку, у каждого свой замочек, который возвращает только это окно на
## его штатное место и фиксирует его.
##
## Игра при этом НЕ встаёт на паузу: персонаж продолжает бегать, просто мышь
## отпущена для UI.

const SLOT_SIZE := 86.0
const SLOT_GAP := 10
const GRID_COLUMNS := 6
const GRID_ROWS := 6
# Блок «СНАРЯЖЕНИЕ» он же хотбар: 5 слотов, как в HUD справа.
const HOTBAR_SLOTS := 5
const HOTBAR_SLOT_SIZE := 62.0
const HOTBAR_GAP := 8

const HotbarSlot := preload("res://hotbar_slot.gd")
const ItemDB := preload("res://item_db.gd")

const CHAR_WINDOW_SIZE := Vector2(380.0, 566.0)
const INV_WINDOW_SIZE := Vector2(620.0, 566.0)
const WINDOW_GAP := 16.0
# Суммарный габарит пары — только для расчёта стартовой раскладки.
const WINDOW_SIZE := Vector2(1016.0, 566.0)

# --- Палитра ---
const PANEL_BG := Color(0.075, 0.08, 0.10, 0.98)
const PANEL_BORDER := Color(0.20, 0.21, 0.27, 1.0)
const SLOT_BG := Color(0.10, 0.105, 0.13, 1.0)
const SLOT_BORDER := Color(0.24, 0.25, 0.32, 1.0)
const SLOT_BORDER_HOVER := Color(0.50, 0.55, 0.95, 1.0)
const DARK_BG := Color(0.05, 0.055, 0.07, 1.0)
const TEXT := Color(0.91, 0.92, 0.97, 1.0)
const MUTED := Color(0.55, 0.57, 0.66, 1.0)

var _root: Control
var _char_window: PanelWindow
var _inv_window: PanelWindow
var _windows: Array[PanelWindow] = []
var _is_open := false
var _slots: Array[Panel] = []
# Реальное содержимое сетки: {id, count}. Слоты _slots только рисуют его.
var _grid_items: Array[Dictionary] = []
var _hotbar: Node
var _hotbar_slots: Array[Panel] = []
var _active_hotbar := 0
var _inv_scroll: ScrollContainer

# Состояние перетаскивания предмета по слотам инвентаря.
var _drag_index := -1
var _drag_item: Dictionary = {}
var _drag_source := ""          # "hotbar" | "inventory"
var _drag_offset := Vector2.ZERO
var _drag_icon: TextureRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()
	_ensure_grid_items()
	for i in _grid_items.size():
		_refresh_grid_slot(i)
	_bind_hotbar()
	_root.visible = false


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func is_open() -> bool:
	return _is_open

func open() -> void:
	if _is_open:
		return
	_is_open = true
	_root.visible = true
	_place_windows()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# В окне есть тот же ряд слотов — HUD на время прячем.
	_set_hotbar_hud_visible(false)

func close() -> void:
	if not _is_open:
		_root.visible = false
		_set_hotbar_hud_visible(true)
		return
	_is_open = false
	_root.visible = false
	for window in _windows:
		window.dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_hotbar_hud_visible(true)

func toggle() -> void:
	if _is_open:
		close()
	else:
		open()

## Ручки окон — на случай, если понадобится дёргать их извне (тесты, туториал).
func get_character_window() -> Control:
	return _char_window.node

func get_inventory_window() -> Control:
	return _inv_window.node

## Положить иконку в слот сетки (на будущее, когда появятся предметы).
func set_slot(index: int, icon: Texture2D, count: int = 0) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index]
	var tex := slot.get_node_or_null("Icon") as TextureRect
	if tex == null:
		tex = TextureRect.new()
		tex.name = "Icon"
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.offset_left = 8.0
		tex.offset_top = 8.0
		tex.offset_right = -8.0
		tex.offset_bottom = -8.0
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(tex)
	tex.texture = icon

	var lbl := slot.get_node("Count") as Label
	lbl.text = str(count) if count > 0 else ""
	lbl.visible = count > 0

func clear_slot(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index]
	var tex := slot.get_node_or_null("Icon") as TextureRect
	if tex != null:
		tex.texture = null
	var lbl := slot.get_node("Count") as Label
	lbl.text = ""
	lbl.visible = false


# ---------------------------------------------------------------------------
# Хранилище сетки (переполнение хотбара)
# ---------------------------------------------------------------------------

## Кладёт предмет в сетку. Возвращает остаток, который не поместился.
func add_item_to_grid(item_id: StringName, amount: int) -> int:
	_ensure_grid_items()
	if not ItemDB.has(item_id) or amount <= 0:
		return amount

	var cap := ItemDB.max_stack(item_id)
	var left := amount

	# 1. Докладываем в существующий стек.
	for i in _grid_items.size():
		if left <= 0:
			break
		if _grid_items[i].get("id", &"") != item_id:
			continue
		var current := int(_grid_items[i].get("count", 0))
		if current >= cap:
			continue
		var add := mini(left, cap - current)
		_grid_items[i]["count"] = current + add
		_refresh_grid_slot(i)
		left -= add

	# 2. Занимаем пустые слоты.
	for i in _grid_items.size():
		if left <= 0:
			break
		if _grid_items[i].get("id", &"") != &"":
			continue
		var add := mini(left, cap)
		_grid_items[i] = {"id": item_id, "count": add}
		_refresh_grid_slot(i)
		left -= add

	return left

## Содержимое слота сетки (копия).
func get_grid_item(index: int) -> Dictionary:
	_ensure_grid_items()
	if index < 0 or index >= _grid_items.size():
		return {"id": &"", "count": 0}
	return _grid_items[index].duplicate()

func _ensure_grid_items() -> void:
	var wanted := maxi(_slots.size(), GRID_COLUMNS * GRID_ROWS)
	while _grid_items.size() < wanted:
		_grid_items.append({"id": &"", "count": 0})

func _refresh_grid_slot(index: int) -> void:
	if index < 0 or index >= _grid_items.size() or index >= _slots.size():
		return
	var item := _grid_items[index]
	var item_id: StringName = item.get("id", &"")
	var count := int(item.get("count", 0))
	var icon := ItemDB.icon(item_id)
	var slot := _slots[index] as HotbarSlot
	if icon == null or count <= 0:
		slot.clear_item()
	else:
		slot.set_item(icon, count)

## Сохранить содержимое сетки инвентаря в массив (для сохранения между мирами).
func get_save_data() -> Array:
	var data := []
	for i in _grid_items.size():
		var item := _grid_items[i]
		data.append({"id": String(item.get("id", &"")), "count": int(item.get("count", 0))})
	return data

## Загрузить содержимое сетки инвентаря из массива (после смены мира).
func load_save_data(data: Array) -> void:
	if data == null or not data is Array:
		return
	_ensure_grid_items()
	for i in _grid_items.size():
		if i < data.size():
			var item = data[i]
			var id = StringName(item.get("id", &""))
			var count = int(item.get("count", 0))
			if id != &"" and count > 0:
				_grid_items[i] = {"id": id, "count": count}
				_refresh_grid_slot(i)

## Очистить слот сетки без обновления _grid_items (используется при перетаскивании).
func _clear_grid_slot(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot := _slots[index] as HotbarSlot
	slot.clear_item()
	if index < _grid_items.size():
		_grid_items[index] = {"id": &"", "count": 0}


# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Перетаскивание окон: события ловим здесь, чтобы окно не отставало,
	# даже когда курсор уходит за его пределы.
	if _is_open and event is InputEventMouseMotion:
		for window in _windows:
			if not window.dragging:
				continue
			window.node.position += (event as InputEventMouseMotion).relative
			window.moved = true
			_clamp_window(window)
			get_viewport().set_input_as_handled()
			return

	# Колесико мыши — скролл инвентаря
	if _is_open and event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if _inv_scroll != null:
					_inv_scroll.scroll_vertical -= 60
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if _inv_scroll != null:
					_inv_scroll.scroll_vertical += 60
					get_viewport().set_input_as_handled()

	# Переносим иконку перетаскивания за курсором.
	if _is_open and event is InputEventMouseMotion and _drag_index >= 0:
		_drag_icon.position = event.position - _drag_offset
		get_viewport().set_input_as_handled()
		return

	# Начало перетаскивания при нажатии ЛКМ на слоте (проверяем все слоты
	# Начало перетаскивания при нажатии ЛКМ на слоте (проверяем все слоты
	# через get_global_rect, чтобы не зависеть от того, какой слот получил событие).
	if _is_open and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _drag_index < 0:
			# Проверяем слоты сетки инвентаря (используем screen_position для консистентности с event.position).
			var grid_index := _find_slot_under_cursor(mb.position)
			if grid_index >= 0:
				var item := get_grid_item(grid_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "inventory"
					_drag_index = grid_index
					_drag_item = item.duplicate()
					_drag_offset = mb.position - _slots[grid_index].get_screen_position()
					_clear_grid_slot(grid_index)
					_drag_icon.texture = ItemDB.icon(item.get("id", &""))
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = _slots[grid_index].get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return
			# Проверяем слоты хотбара в окне инвентаря
			var hotbar_index := _find_hotbar_slot_under_cursor(mb.position)
			if hotbar_index >= 0:
				var item: Dictionary = _hotbar.get_item(hotbar_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "hotbar"
					_drag_index = hotbar_index
					_drag_item = item.duplicate()
					_drag_offset = mb.position - _hotbar_slots[hotbar_index].get_screen_position()
					_hotbar.clear_item(hotbar_index)
					_drag_icon.texture = ItemDB.icon(item.get("id", &""))
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = _hotbar_slots[hotbar_index].get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return
			# Проверяем слоты HUD-хотбара (справа на экране)
			var hud_hotbar_index: int = _hotbar.find_slot_under_cursor(mb.position)
			if hud_hotbar_index >= 0:
				var item: Dictionary = _hotbar.get_item(hud_hotbar_index)
				if item.get("id", &"") != &"" and int(item.get("count", 0)) > 0:
					_drag_source = "hotbar"
					_drag_index = hud_hotbar_index
					_drag_item = item.duplicate()
					var hud_slot: HotbarSlot = _hotbar._slots[hud_hotbar_index] as HotbarSlot
					_drag_offset = mb.position - hud_slot.get_screen_position()
					_hotbar.clear_item(hud_hotbar_index)
					_drag_icon.texture = ItemDB.icon(item.get("id", &""))
					_drag_icon.custom_minimum_size = Vector2(36.0, 36.0)
					_drag_icon.position = hud_slot.get_screen_position()
					_drag_icon.visible = true
					get_viewport().set_input_as_handled()
					return

	# Завершение перетаскивания при отпускании ЛКМ (обрабатываем здесь,
	# т.к. нужно проверить все возможные целевые слоты через get_global_rect).
	if _is_open and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _drag_index >= 0:
			var grid_target := _find_slot_under_cursor(mb.position)
			var hotbar_target := _find_hotbar_slot_under_cursor(mb.position)
			var hud_hotbar_target: int = _hotbar.find_slot_under_cursor(mb.position)

			if _drag_source == "inventory":
				var drag_id := StringName(_drag_item.get("id", &""))
				var drag_count := int(_drag_item.get("count", 0))
				if hotbar_target >= 0:
					# Обмен между сеткой и хотбаром: предмет из сетки уходит в хотбар,
					# а из хотбара — обратно в сетку (ничего не пропадает).
					var target: Dictionary = _hotbar.get_item(hotbar_target)
					_hotbar.set_item(hotbar_target, drag_id, drag_count)
					_grid_items[_drag_index] = target
					_refresh_grid_slot(_drag_index)
				elif hud_hotbar_target >= 0:
					# Обмен между сеткой и HUD-хотбаром.
					var target: Dictionary = _hotbar.get_item(hud_hotbar_target)
					_hotbar.set_item(hud_hotbar_target, drag_id, drag_count)
					_grid_items[_drag_index] = target
					_refresh_grid_slot(_drag_index)
				elif grid_target >= 0 and grid_target != _drag_index:
					# Меняем предметы местами в сетке.
					var target_item := get_grid_item(grid_target)
					_grid_items[_drag_index] = target_item
					_grid_items[grid_target] = _drag_item.duplicate()
					_refresh_grid_slot(_drag_index)
					_refresh_grid_slot(grid_target)
				else:
					# Цель не найдена — возвращаем предмет на исходный слот сетки.
					_grid_items[_drag_index] = _drag_item.duplicate()
					_refresh_grid_slot(_drag_index)

			elif _drag_source == "hotbar":
				var drag_id := StringName(_drag_item.get("id", &""))
				var drag_count := int(_drag_item.get("count", 0))
				if grid_target >= 0:
					# Обмен между хотбаром и сеткой: предмет из хотбара уходит в сетку,
					# а из сетки — обратно в хотбар (ничего не пропадает).
					var target: Dictionary = get_grid_item(grid_target)
					_grid_items[grid_target] = _drag_item.duplicate()
					_refresh_grid_slot(grid_target)
					_hotbar.set_item(_drag_index, StringName(target.get("id", &"")), int(target.get("count", 0)))
				elif hotbar_target >= 0 and hotbar_target != _drag_index:
					# Меняем местами два слота хотбара в окне инвентаря.
					var target_item: Dictionary = _hotbar.get_item(hotbar_target)
					_hotbar.set_item(_drag_index, StringName(target_item.get("id", &"")), int(target_item.get("count", 0)))
					_hotbar.set_item(hotbar_target, drag_id, drag_count)
				elif hud_hotbar_target >= 0 and hud_hotbar_target != _drag_index:
					# Меняем местами два слота HUD-хотбара.
					var target_item: Dictionary = _hotbar.get_item(hud_hotbar_target)
					_hotbar.set_item(_drag_index, StringName(target_item.get("id", &"")), int(target_item.get("count", 0)))
					_hotbar.set_item(hud_hotbar_target, drag_id, drag_count)
				else:
					# Цель не найдена — возвращаем предмет на исходный слот хотбара.
					_hotbar.set_item(_drag_index, drag_id, drag_count)

			_drag_index = -1
			_drag_source = ""
			_drag_item = {}
			_drag_icon.visible = false
			_drag_icon.texture = null
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_TAB:
			toggle()
			get_viewport().set_input_as_handled()
			return

	if _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for window in _windows:
			window.dragging = false


# ---------------------------------------------------------------------------
# Построение UI
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.38)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_char_window = PanelWindow.new()
	_char_window.home_offset = Vector2.ZERO
	_make_window_node(_char_window, "CharacterWindow", CHAR_WINDOW_SIZE)
	_build_character_content(_char_window)
	_windows.append(_char_window)

	_inv_window = PanelWindow.new()
	_inv_window.home_offset = Vector2(CHAR_WINDOW_SIZE.x + WINDOW_GAP, 0.0)
	_make_window_node(_inv_window, "InventoryWindow", INV_WINDOW_SIZE)
	_build_inventory_content(_inv_window)
	_windows.append(_inv_window)

	_root.resized.connect(_on_root_resized)
	_place_windows()

	# Иконка, которая следует за курсором при перетаскивании предмета.
	_drag_icon = TextureRect.new()
	_drag_icon.name = "DragIcon"
	_drag_icon.visible = false
	_drag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(_drag_icon)


func _build_character_content(w: PanelWindow) -> void:
	var col := VBoxContainer.new()
	col.name = "Content"
	col.add_theme_constant_override("separation", 0)
	w.node.add_child(col)

	col.add_child(_make_header("ПЕРСОНАЖ", w))

	var margin := _make_margin(14)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(margin)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	margin.add_child(body)

	# Пустая область под превью персонажа.
	var preview := Panel.new()
	preview.custom_minimum_size = Vector2(0.0, 190.0)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.add_theme_stylebox_override("panel", _box(DARK_BG, PANEL_BORDER, 4, 1))
	body.add_child(preview)

	var equip_label := Label.new()
	equip_label.text = "СНАРЯЖЕНИЕ · ХОТБАР"
	equip_label.add_theme_font_size_override("font_size", 12)
	equip_label.add_theme_color_override("font_color", MUTED)
	body.add_child(equip_label)

	# Те же 5 слотов, что и в HUD справа: выбор общий.
	var equip_row := HBoxContainer.new()
	equip_row.name = "HotbarRow"
	equip_row.add_theme_constant_override("separation", HOTBAR_GAP)
	body.add_child(equip_row)
	for i in HOTBAR_SLOTS:
		var slot := HotbarSlot.new()
		slot.name = "HotbarSlot%d" % i
		slot.configure(i, HOTBAR_SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.tooltip_text = "Слот %d" % (i + 1)
		slot.gui_input.connect(_on_hotbar_slot_gui_input.bind(i))
		equip_row.add_child(slot)
		_hotbar_slots.append(slot)

	# Пустая область под будущее меню (дом, транспорт, настройки и т.п.).
	var menu := Panel.new()
	menu.custom_minimum_size = Vector2(0.0, 120.0)
	menu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_theme_stylebox_override("panel", _box(DARK_BG, PANEL_BORDER, 4, 1))
	body.add_child(menu)


func _build_inventory_content(w: PanelWindow) -> void:
	var col := VBoxContainer.new()
	col.name = "Content"
	col.add_theme_constant_override("separation", 0)
	w.node.add_child(col)

	col.add_child(_make_header("ИНВЕНТАРЬ", w))

	var margin := _make_margin(14)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(margin)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)

	var search := LineEdit.new()
	search.placeholder_text = "Поиск"
	search.custom_minimum_size = Vector2(0.0, 38.0)
	search.add_theme_font_size_override("font_size", 15)
	search.add_theme_color_override("font_color", TEXT)
	search.add_theme_color_override("font_placeholder_color", MUTED)
	var normal_style := _box(Color(0.05, 0.05, 0.07), Color(0.20, 0.21, 0.27), 4, 1)
	normal_style.content_margin_left = 12.0
	normal_style.content_margin_right = 12.0
	search.add_theme_stylebox_override("normal", normal_style)
	var focus_style := _box(Color(0.06, 0.06, 0.09), Color(0.38, 0.40, 0.60), 4, 1)
	focus_style.content_margin_left = 12.0
	focus_style.content_margin_right = 12.0
	search.add_theme_stylebox_override("focus", focus_style)
	body.add_child(search)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inv_scroll = scroll
	body.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", SLOT_GAP)
	grid.add_theme_constant_override("v_separation", SLOT_GAP)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	for i in GRID_COLUMNS * GRID_ROWS:
		var slot := _make_slot(SLOT_SIZE)
		slot.gui_input.connect(_on_slot_gui_input.bind(slot, i))
		grid.add_child(slot)
		_slots.append(slot)

	var hint := Label.new()
	hint.text = "TAB / ESC — закрыть · шапка — перетащить · замок — вернуть на место"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(hint)


# ---------------------------------------------------------------------------
# Окна: раскладка, перетаскивание, закрепление
# ---------------------------------------------------------------------------

## Свободное место под пару окон; каждое окно смещается от него на home_offset.
func _layout_origin() -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	var total := Vector2(
		CHAR_WINDOW_SIZE.x + WINDOW_GAP + INV_WINDOW_SIZE.x,
		maxf(CHAR_WINDOW_SIZE.y, INV_WINDOW_SIZE.y))
	return ((viewport_size - total) * 0.5).round()

func _home_position(w: PanelWindow) -> Vector2:
	return _layout_origin() + w.home_offset

func _place_window(w: PanelWindow) -> void:
	if w.moved:
		_clamp_window(w)
	else:
		w.node.position = _home_position(w)

func _place_windows() -> void:
	if _char_window == null or _inv_window == null:
		return
	for window in _windows:
		_place_window(window)

func _clamp_window(w: PanelWindow) -> void:
	# Не даём утащить окно так, чтобы за него нельзя было взяться снова.
	var viewport_size := get_viewport().get_visible_rect().size
	var keep_visible := 120.0
	w.node.position.x = clampf(w.node.position.x,
		keep_visible - w.size.x, viewport_size.x - keep_visible)
	w.node.position.y = clampf(w.node.position.y,
		0.0, viewport_size.y - 56.0)

func _on_root_resized() -> void:
	_place_windows()

func _on_header_gui_input(event: InputEvent, w: PanelWindow) -> void:
	if w.locked:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# Окна двигаются независимо, поэтому могут перекрываться —
				# схваченное окно поднимаем наверх.
				w.node.move_to_front()
			w.dragging = mb.pressed
			get_viewport().set_input_as_handled()

func _toggle_lock(w: PanelWindow) -> void:
	w.locked = not w.locked
	w.dragging = false
	if w.locked:
		# «Бек» окна: возвращаем именно это окно на его место и фиксируем.
		w.moved = false
		w.node.position = _home_position(w)
	if w.lock_glyph != null:
		w.lock_glyph.locked = w.locked
	if w.lock_button != null:
		w.lock_button.tooltip_text = "Открепить" if w.locked else "Закрепить и вернуть на место"


# ---------------------------------------------------------------------------
# Хотбар: тот же ряд, что и HUD справа
# ---------------------------------------------------------------------------

## Находит HUD-хотбар рядом (Character/Hotbar) и подписывается на его сигналы.
func _bind_hotbar() -> void:
	var parent := get_parent()
	_hotbar = parent.get_node_or_null("Hotbar") if parent != null else null
	if _hotbar == null:
		_apply_hotbar_selection(0)
		return
	_hotbar.slot_selected.connect(_apply_hotbar_selection)
	_hotbar.slot_changed.connect(_sync_hotbar_slot)
	_apply_hotbar_selection(_hotbar.get_selected())
	for i in _hotbar_slots.size():
		_sync_hotbar_slot(i)

func _set_hotbar_hud_visible(value: bool) -> void:
	if _hotbar != null and _hotbar.has_method("set_hud_visible"):
		_hotbar.set_hud_visible(value)

func _on_hotbar_slot_gui_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		_select_hotbar(index)
		# Не блокируем событие — drag начинается в _input() через get_global_rect()

func _select_hotbar(index: int) -> void:
	if _hotbar != null and _hotbar.has_method("select"):
		_hotbar.select(index)
		return
	_apply_hotbar_selection(index)

func _apply_hotbar_selection(index: int) -> void:
	_active_hotbar = index
	for i in _hotbar_slots.size():
		_hotbar_slots[i].set_active(i == index)

func _sync_hotbar_slot(index: int) -> void:
	if _hotbar == null or index < 0 or index >= _hotbar_slots.size():
		return
	var data: Dictionary = _hotbar.get_item(index)
	var icon: Texture2D = data.get("icon")
	var item_id: StringName = data.get("id", &"")
	if icon == null:
		_hotbar_slots[index].clear_item()
		_hotbar_slots[index].tooltip_text = "Слот %d" % (index + 1)
	else:
		_hotbar_slots[index].set_item(icon, int(data.get("count", 0)))
		_hotbar_slots[index].tooltip_text = ItemDB.display_name(item_id)


# ---------------------------------------------------------------------------
# Мелкие строители
# ---------------------------------------------------------------------------

func _make_window_node(w: PanelWindow, node_name: String, window_size: Vector2) -> void:
	w.size = window_size

	var panel := PanelContainer.new()
	panel.name = node_name
	panel.custom_minimum_size = window_size
	panel.size = window_size

	var style := _box(PANEL_BG, PANEL_BORDER, 6, 1)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0.0, 4.0)
	panel.add_theme_stylebox_override("panel", style)

	_root.add_child(panel)
	w.node = panel


func _make_header(title: String, w: PanelWindow) -> Control:
	var header := Control.new()
	header.name = "Header"
	header.custom_minimum_size = Vector2(0.0, 54.0)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.gui_input.connect(_on_header_gui_input.bind(w))

	var bg := TextureRect.new()
	bg.texture = _header_gradient()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(bg)

	var label := Label.new()
	label.text = title
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 16.0
	label.offset_right = -96.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.35))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(label)

	w.lock_button = _make_header_button(-86.0)
	w.lock_button.tooltip_text = "Закрепить и вернуть на место"
	w.lock_button.pressed.connect(_toggle_lock.bind(w))
	w.lock_glyph = _LockGlyph.new()
	w.lock_glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.lock_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w.lock_button.add_child(w.lock_glyph)
	header.add_child(w.lock_button)

	var close_button := _make_header_button(-44.0)
	close_button.text = "×"
	close_button.add_theme_font_size_override("font_size", 24)
	close_button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.85))
	close_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	close_button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 0.55))
	close_button.pressed.connect(close)
	header.add_child(close_button)

	return header


func _make_header_button(left_offset: float) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = left_offset
	button.offset_top = 10.0
	button.offset_right = left_offset + 36.0
	button.offset_bottom = 46.0
	return button


func _make_margin(value: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", value)
	margin.add_theme_constant_override("margin_right", value)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", value)
	return margin


func _make_slot(size: float) -> HotbarSlot:
	var slot := HotbarSlot.new()
	slot.name = "GridSlot"
	slot.configure(0, size)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	return slot


func _on_slot_hover(slot: Panel, hovered: bool) -> void:
	var style := slot.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return
	style.border_color = SLOT_BORDER_HOVER if hovered else SLOT_BORDER
	slot.queue_redraw()

## Нажатие на слот сетки — drag начинается в _input через get_global_rect.
func _on_slot_gui_input(slot: HotbarSlot, index: int, event: InputEvent) -> void:
	if not _is_open:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		pass  # Drag обрабатывается в _input()

## Находит индекс слота сетки под заданной позицией курсора (экранные координаты).
func _find_slot_under_cursor(screen_pos: Vector2) -> int:
	for i in _slots.size():
		var slot: HotbarSlot = _slots[i] as HotbarSlot
		var rect := Rect2(slot.get_screen_position(), slot.size)
		if rect.has_point(screen_pos):
			return i
	return -1

## Находит индекс слота хотбара в окне инвентаря под курсором.
func _find_hotbar_slot_under_cursor(screen_pos: Vector2) -> int:
	for i in _hotbar_slots.size():
		var slot: HotbarSlot = _hotbar_slots[i] as HotbarSlot
		var rect := Rect2(slot.get_screen_position(), slot.size)
		if rect.has_point(screen_pos):
			return i
	return -1


func _box(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


func _header_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.14, 0.22, 0.52),
		Color(0.40, 0.18, 0.50),
		Color(0.62, 0.12, 0.20),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 0.0)
	return texture


# ---------------------------------------------------------------------------
# Иконка замочка (рисуем сами, чтобы не зависеть от шрифтов)
# ---------------------------------------------------------------------------

class _LockGlyph:
	extends Control

	var locked := false:
		set(value):
			locked = value
			queue_redraw()

	func _draw() -> void:
		var color := Color(0.62, 0.72, 1.0, 0.95) if locked else Color(1.0, 1.0, 1.0, 0.55)
		var cx := size.x * 0.5
		var top := size.y * 0.5 - 7.0
		draw_arc(Vector2(cx, top), 4.5, PI, TAU, 18, color, 1.7, true)
		var body := Rect2(cx - 6.0, top, 12.0, 10.0)
		draw_rect(body, Color(color.r, color.g, color.b, 0.16), true)
		draw_rect(body, color, false, 1.4)
		draw_circle(Vector2(cx, top + 4.5), 1.5, color)


## Состояние одного окна: узел, шапка, замочек и флаги перетаскивания.
class PanelWindow:
	var node: PanelContainer
	var lock_button: Button
	var lock_glyph: _LockGlyph
	var size := Vector2.ZERO
	var home_offset := Vector2.ZERO
	var dragging := false
	var locked := false
	var moved := false
