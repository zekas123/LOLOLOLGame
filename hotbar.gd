extends CanvasLayer
## Активный хотбар из 5 слотов.
##
## Здесь живут состояние и данные слотов. HUD рисуется вертикальной колонбой
## у правого края экрана и виден во время игры; окно инвентаря показывает те
## же слоты в блоке «СНАРЯЖЕНИЕ» и синхронизируется через сигналы.
##
## Выбор слота: клавиши 1–5 или клик по слоту в инвентаре.

signal slot_selected(index: int)
signal slot_changed(index: int)

const SLOT_COUNT := 5
const SLOT_SIZE := 64.0
const SLOT_GAP := 8
const MARGIN := 24.0

const HotbarSlot := preload("res://hotbar_slot.gd")

# Текстуры предметов.
const DIRT_TEX := preload("res://assets/items/earn.png")
const STONE_TEX := preload("res://assets/items/stone.png")
const WOOD_TEX := preload("res://assets/items/wood.png")

var _selected := 0
var _hud_root: Control
var _column: VBoxContainer
var _slots: Array[Panel] = []
var _items: Array[Dictionary] = []
var _last_wheel_time := 0.0
# Некоторые мыши шлют несколько событий колеса на один щелчок. Гасим дребезг.
const WHEEL_COOLDOWN := 0.06

func _ready() -> void:
	# Работаем всегда — HUD не должен зависеть от паузы.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5

	for i in SLOT_COUNT:
		_items.append({"icon": null, "count": 0})

	_build_hud()
	_apply_selection_visuals()


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func get_selected() -> int:
	return _selected

func select(index: int) -> void:
	var wanted := clampi(index, 0, SLOT_COUNT - 1)
	if wanted == _selected:
		_apply_selection_visuals()
		return
	_selected = wanted
	_apply_selection_visuals()
	slot_selected.emit(_selected)

func set_item(index: int, icon: Texture2D, count: int = 1) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	_items[index] = {"icon": icon, "count": count}
	_slots[index].set_item(icon, count)
	slot_changed.emit(index)

func clear_item(index: int) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	_items[index] = {"icon": null, "count": 0}
	_slots[index].clear_item()
	slot_changed.emit(index)

## Добавить предмет: ищет слот с таким же item (по текстуре) или первый пустой.
## Возвращает true, если удалось добавить.
func add_item(icon: Texture2D, amount: int = 1) -> bool:
	if icon == null or amount <= 0:
		return false
	# Сначала ищем слот с тем же предметом.
	for i in SLOT_COUNT:
		var item := _items[i]
		if item.icon == icon:
			var new_count: int = item.count + amount
			_items[i] = {"icon": icon, "count": new_count}
			_slots[i].set_item(icon, new_count)
			slot_changed.emit(i)
			return true
	# Ищем пустой слот.
	for i in SLOT_COUNT:
		if _items[i].icon == null:
			_items[i] = {"icon": icon, "count": amount}
			_slots[i].set_item(icon, amount)
			slot_changed.emit(i)
			return true
	# Инвентарь полон — выкидываем на землю можно сделать позже.
	return false

func get_item(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {"icon": null, "count": 0}
	# Возвращаем копию, чтобы внешний код не мог модифицировать внутреннее состояние
	return _items[index].duplicate()

func set_hud_visible(value: bool) -> void:
	if _hud_root != null:
		_hud_root.visible = value

func is_hud_visible() -> bool:
	return _hud_root != null and _hud_root.visible


# ---------------------------------------------------------------------------
# Ввод: 1–5
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Колесико мыши — переключение слотов хотбара (как в Minecraft)
	if event is InputEventMouseButton:
		# Если инвентарь открыт — не перехватываем колесико, даём скроллиться инвентарю
		if _inventory_open():
			return
		# Ctrl+колесо и колесо в прицеле — это зум камеры, слот не трогаем.
		if Input.is_key_pressed(KEY_CTRL) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			return
		# Защита от дребезга: игнорируем события колесика, которые идут слишком часто
		# (многие мыши генерируют несколько событий за один физический щелчок)
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var now := Time.get_ticks_msec() / 1000.0
			if now - _last_wheel_time < WHEEL_COOLDOWN:
				return
			_last_wheel_time = now
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				select((_selected + SLOT_COUNT - 1) % SLOT_COUNT)
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				select((_selected + 1) % SLOT_COUNT)
				get_viewport().set_input_as_handled()
				return

	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	var index := -1
	match key.keycode:
		KEY_1: index = 0
		KEY_2: index = 1
		KEY_3: index = 2
		KEY_4: index = 3
		KEY_5: index = 4
	if index < 0:
		return
	# Пока открыт инвентарь, цифры принадлежат интерфейсу (поле поиска).
	if _inventory_open():
		return
	select(index)


func _inventory_open() -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	var inventory := parent.get_node_or_null("Inventory")
	return inventory != null and inventory.is_open()


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "HotbarHUD"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	_column = VBoxContainer.new()
	_column.name = "Slots"
	_column.add_theme_constant_override("separation", SLOT_GAP)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_column)

	for i in SLOT_COUNT:
		var slot := HotbarSlot.new()
		slot.name = "Slot%d" % i
		slot.configure(i, SLOT_SIZE)
		# HUD не должен перехватывать клики: мышь в игре захвачена.
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_column.add_child(slot)
		_slots.append(slot)

	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_layout)
	_layout.call_deferred()


func _layout() -> void:
	if _column == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var wanted := _column.get_combined_minimum_size()
	_column.size = wanted
	# Колонка у правого края, по центру по вертикали.
	_column.position = Vector2(
		viewport_size.x - wanted.x - MARGIN,
		(viewport_size.y - wanted.y) * 0.5).round()


func _apply_selection_visuals() -> void:
	for i in _slots.size():
		_slots[i].set_active(i == _selected)