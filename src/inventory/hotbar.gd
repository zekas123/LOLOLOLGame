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
signal weapon_changed()

const SLOT_COUNT := 5
const SLOT_SIZE := 64.0
const SLOT_GAP := 8
const MARGIN := 24.0

const HotbarSlot := preload("res://src/inventory/hotbar_slot.gd")
const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")
const WorldDB := preload("res://src/core/world_db.gd")

var _selected := 0
var _hud_root: Control
var _column: VBoxContainer
var _slots: Array[Panel] = []
var _items: Array[Dictionary] = []
# Оружейный слот [F]: отдельный от слотов 1–5, принимает только оружие.
var _weapon_item: Dictionary = {"id": &"", "count": 0, "meta": {}}
var _weapon_slot: HotbarSlot = null
var _combat_mode := false
var _last_wheel_time := 0.0
# Некоторые мыши шлют несколько событий колеса на один щелчок. Гасим дребезг.
const WHEEL_COOLDOWN := 0.06

func _ready() -> void:
	# Работаем всегда — HUD не должен зависеть от паузы.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5

	for i in SLOT_COUNT:
		_items.append({"id": &"", "icon": null, "count": 0, "meta": {}})

	_build_hud()
	_apply_selection_visuals()
	var loc_node := get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_signal("locale_changed"):
		loc_node.connect("locale_changed", func(_l: String): _update_world_button_text())

	# Стартовый набор инструментов: без них блоки не ломаются.
	add_item(&"pickaxe", 1)
	add_item(&"shovel", 1)
	add_item(&"axe", 1)
	# Все станки сразу в наличии:
	add_item(&"workbench", 1)
	add_item(&"sawmill", 1)
	add_item(&"grindstone", 1)
	add_item(&"chest", 1)
	# Ресурсы под крафт печи:
	add_item(&"stone", 4)
	add_item(&"boards", 4)
	add_item(&"coal", 4)
	# Тестовый набор под печь:
	add_item(&"furnace", 1)
	add_item(&"iron", 20)
	add_item(&"coal", 20)


# ---------------------------------------------------------------------------
# Публичное API
# ---------------------------------------------------------------------------

func get_selected() -> int:
	return _selected

## Содержимое оружейного слота (копия).
func get_weapon_item() -> Dictionary:
	return _weapon_item.duplicate(true)

func has_weapon() -> bool:
	return StringName(_weapon_item.get("id", &"")) != &"" and int(_weapon_item.get("count", 0)) > 0

## Кладёт оружие в оружейный слот. Не оружие — игнорируется (возвращает false).
func set_weapon_item(item_id: StringName, count: int = 1, meta: Dictionary = {}) -> bool:
	if not ItemDB.is_weapon_item(item_id) or count <= 0:
		return false
	var clean_meta := meta.duplicate(true) if meta != null else {}
	_weapon_item = {"id": item_id, "count": 1, "meta": clean_meta}
	_refresh_weapon_slot()
	weapon_changed.emit()
	return true

func clear_weapon_item() -> void:
	_weapon_item = {"id": &"", "count": 0, "meta": {}}
	_refresh_weapon_slot()
	weapon_changed.emit()

## Подсветка оружейного слота, когда включён боевой режим.
func set_combat_mode(value: bool) -> void:
	_combat_mode = value
	_refresh_weapon_slot()
	_apply_selection_visuals()

func is_combat_mode() -> bool:
	return _combat_mode

func _refresh_weapon_slot() -> void:
	if _weapon_slot == null:
		return
	_weapon_slot.set_weapon_slot_mode(true, _combat_mode)
	var wid := StringName(_weapon_item.get("id", &""))
	if wid == &"" or int(_weapon_item.get("count", 0)) <= 0:
		_weapon_slot.clear_item()
	else:
		var wm: Dictionary = _weapon_item.get("meta", {})
		_weapon_slot.set_item(ItemDB.icon_for(wid, wm), 1, wm)

## id предмета в активном слоте (пустая строка, если слот пуст).
func get_selected_id() -> StringName:
	return StringName(_items[_selected].get("id", &""))

func get_selected_meta() -> Dictionary:
	var m = _items[_selected].get("meta", {})
	return (m as Dictionary).duplicate(true) if m is Dictionary else {}

func get_selected_item() -> Dictionary:
	return get_item(_selected)

func select(index: int) -> void:
	var wanted := clampi(index, 0, SLOT_COUNT - 1)
	if wanted == _selected:
		_apply_selection_visuals()
		return
	_selected = wanted
	_apply_selection_visuals()
	slot_selected.emit(_selected)

func set_item(index: int, item_id: StringName, count: int = 1, meta: Dictionary = {}) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	if not ItemDB.has(item_id) or count <= 0:
		clear_item(index)
		return
	var clean_meta := meta.duplicate(true) if meta != null else {}
	var icon := ItemDB.icon_for(item_id, clean_meta)
	_items[index] = {"id": item_id, "icon": icon, "count": count, "meta": clean_meta}
	_slots[index].set_item(icon, count, clean_meta)
	slot_changed.emit(index)

func clear_item(index: int) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	_items[index] = {"id": &"", "icon": null, "count": 0, "meta": {}}
	_slots[index].clear_item()
	slot_changed.emit(index)

## Добавить предмет по id. Сначала заполняет хотбар, затем — сетку инвентаря.
## Возвращает true, если удалось положить хотя бы часть.
func add_item(item_id: StringName, amount: int = 1, meta: Dictionary = {}) -> bool:
	if not ItemDB.has(item_id) or amount <= 0:
		return false
	return add_item_leftover(item_id, amount, meta) < amount

## То же, но возвращает точный остаток, который не поместился.
func add_item_leftover(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	if not ItemDB.has(item_id) or amount <= 0:
		return amount

	var left := _add_to_hotbar(item_id, amount, meta)
	if left > 0:
		left = _add_to_inventory_grid(item_id, left, meta)
	return left

## Возвращает остаток, который не поместился в хотбар.
func _add_to_hotbar(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	var clean_meta := meta.duplicate(true) if meta != null else {}
	var icon := ItemDB.icon_for(item_id, clean_meta)
	var cap := ItemDB.max_stack(item_id)
	var left := amount

	# 1. Докладываем в существующий стек того же предмета (только при совпадающих meta).
	if cap > 1:
		for i in SLOT_COUNT:
			if left <= 0:
				break
			if _items[i].id != item_id:
				continue
			var slot_meta: Dictionary = _items[i].get("meta", {}) if _items[i].get("meta") is Dictionary else {}
			if slot_meta != clean_meta:
				continue
			var current: int = _items[i].count
			if current >= cap:
				continue
			var add := mini(left, cap - current)
			_items[i] = {"id": item_id, "icon": icon, "count": current + add, "meta": clean_meta.duplicate(true)}
			_slots[i].set_item(icon, current + add, clean_meta)
			slot_changed.emit(i)
			left -= add

	# 2. Кладём в первый пустой слот.
	for i in SLOT_COUNT:
		if left <= 0:
			break
		if _items[i].id != &"":
			continue
		var add := mini(left, cap)
		var slot_meta := clean_meta.duplicate(true)
		_items[i] = {"id": item_id, "icon": icon, "count": add, "meta": slot_meta}
		_slots[i].set_item(icon, add, slot_meta)
		slot_changed.emit(i)
		left -= add

	return left

## Остаток уходит в сетку инвентаря (если она есть рядом).
func _add_to_inventory_grid(item_id: StringName, amount: int, meta: Dictionary = {}) -> int:
	var parent := get_parent()
	if parent == null:
		return amount
	var inventory := parent.get_node_or_null("Inventory")
	if inventory == null or not inventory.has_method("add_item_to_grid"):
		return amount
	return inventory.add_item_to_grid(item_id, amount, meta)

func get_item(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {"id": &"", "icon": null, "count": 0, "meta": {}}
	# Возвращаем глубокую копию, чтобы внешний код не мог модифицировать внутреннее состояние
	return _items[index].duplicate(true)

func set_hud_visible(value: bool) -> void:
	if _hud_root != null:
		_hud_root.visible = value

func is_hud_visible() -> bool:
	return _hud_root != null and _hud_root.visible


# ---------------------------------------------------------------------------
# Ввод: 1–5
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Открытый чат забирает ввод: цифры, M и колесо не должны переключать
	# слоты, пока игрок печатает команду.
	if _chat_open():
		return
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

## Открыт ли чат (автозагрузка /root/Chat).
func _chat_open() -> bool:
	var chat := get_node_or_null("/root/Chat")
	return chat != null and chat.has_method("is_open") and chat.is_open()


## Находит узел по имени на заданной сцене (рекурсивно).
func _find_node_by_name(node: Node, name: String) -> Node:
	if node == null:
		return null
	if node.name == name:
		return node
	for child in node.get_children():
		var found := _find_node_by_name(child, name)
		if found != null:
			return found
	return null

## Сохраняет хотбар и инвентарь в user://inventory_save.json (перед сменой мира).
func save_inventory_to_file() -> void:
	var hotbar_data := []
	for i in SLOT_COUNT:
		var item := _items[i]
		var entry := {"id": String(item.id), "count": item.count}
		var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
		if not m.is_empty():
			entry["meta"] = m.duplicate(true)
		hotbar_data.append(entry)

	var inv_data := []
	var inv_node := _find_node_by_name(get_tree().current_scene, "Inventory")
	if inv_node != null and inv_node.has_method("get_save_data"):
		inv_data = inv_node.get_save_data()

	var weapon_data := {"id": String(_weapon_item.get("id", &"")), "count": int(_weapon_item.get("count", 0))}
	var wmeta: Dictionary = _weapon_item.get("meta", {})
	if not wmeta.is_empty():
		weapon_data["meta"] = wmeta.duplicate(true)
	var data := {"hotbar": hotbar_data, "inventory": inv_data, "weapon": weapon_data}
	var file = FileAccess.open("user://inventory_save.json", FileAccess.WRITE)
	file.store_line(JSON.stringify(data))
	file.close()
	print("[Inv] сохранено в user://inventory_save.json")

## Загружает хотбар и инвентарь из user://inventory_save.json (после смены мира).
func load_inventory_from_save() -> void:
	var file = FileAccess.open("user://inventory_save.json", FileAccess.READ)
	if file == null:
		# Сохранения ещё нет — гарантируем все станки и стартовый набор.
		ensure_item(&"workbench", 1)
		ensure_item(&"sawmill", 1)
		ensure_item(&"grindstone", 1)
		ensure_item(&"chest", 1)
		ensure_item(&"furnace", 1)
		ensure_item(&"iron", 20)
		ensure_item(&"coal", 20)
		return
	var json_str = file.get_line()
	file.close()
	var parsed = JSON.parse_string(json_str)
	if parsed == null or not parsed is Dictionary:
		return
	var data = parsed

	var hotbar_data = data.get("hotbar", [])
	if hotbar_data is Array:
		for i in SLOT_COUNT:
			if i < hotbar_data.size():
				var item = hotbar_data[i]
				var id = StringName(item.get("id", &""))
				var count = int(item.get("count", 0))
				var m: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
				if id != &"" and count > 0:
					set_item(i, id, count, m)
				else:
					clear_item(i)

	var weapon_saved = data.get("weapon", {})
	if weapon_saved is Dictionary:
		var w_id := StringName(weapon_saved.get("id", &""))
		var w_meta: Dictionary = weapon_saved.get("meta", {}) if weapon_saved.get("meta") is Dictionary else {}
		if w_id != &"" and int(weapon_saved.get("count", 0)) > 0:
			set_weapon_item(w_id, 1, w_meta)
		else:
			clear_weapon_item()

	var inv_data = data.get("inventory", [])
	if inv_data is Array:
		var inv_node := _find_node_by_name(get_tree().current_scene, "Inventory")
		if inv_node != null and inv_node.has_method("load_save_data"):
			inv_node.load_save_data(inv_data)

	# Верстак должен быть всегда: если в сохранении его не было — выдаём.
	ensure_item(&"workbench", 1)
	ensure_item(&"sawmill", 1)
	ensure_item(&"grindstone", 1)
	ensure_item(&"chest", 1)
	ensure_item(&"furnace", 1)
	ensure_item(&"iron", 20)
	ensure_item(&"coal", 20)

## Есть ли предмет в хотбаре или в сетке инвентаря.
func has_item(item_id: StringName) -> bool:
	for i in SLOT_COUNT:
		if StringName(_items[i].get("id", &"")) == item_id \
				and int(_items[i].get("count", 0)) > 0:
			return true
	var parent := get_parent()
	if parent == null:
		return false
	var inventory := parent.get_node_or_null("Inventory")
	if inventory != null and inventory.has_method("get_save_data"):
		for entry in inventory.get_save_data():
			if StringName(entry.get("id", &"")) == item_id \
					and int(entry.get("count", 0)) > 0:
				return true
	return false

## Выдаёт предмет, только если его ещё нет ни в хотбаре, ни в инвентаре.
func ensure_item(item_id: StringName, amount: int = 1) -> void:
	if has_item(item_id):
		return
	add_item(item_id, amount)


## Полностью очищает хотбар, оружейный слот и сетку инвентаря (команда /delinv).
func clear_all() -> void:
	for i in SLOT_COUNT:
		clear_item(i)
	if StringName(_weapon_item.get("id", &"")) != &"" \
			or int(_weapon_item.get("count", 0)) > 0:
		clear_weapon_item()
	var parent := get_parent()
	if parent != null:
		var inventory := parent.get_node_or_null("Inventory")
		if inventory != null and inventory.has_method("clear_all"):
			inventory.clear_all()


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "HotbarHUD"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_hud_root)

	_column = VBoxContainer.new()
	_column.name = "Slots"
	_column.add_theme_constant_override("separation", SLOT_GAP)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_column)

	_weapon_slot = HotbarSlot.new()
	_weapon_slot.name = "WeaponSlot"
	_weapon_slot.configure(SLOT_COUNT, SLOT_SIZE)
	_weapon_slot.set_slot_label("F")
	_weapon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_weapon_slot)
	_refresh_weapon_slot()

	for i in SLOT_COUNT:
		var slot := HotbarSlot.new()
		slot.name = "Slot%d" % i
		slot.configure(i, SLOT_SIZE)
		# HUD не должен перехватывать клики: мышь в игре захвачена.
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_column.add_child(slot)
		_slots.append(slot)

	# Кнопка планшета миров (открывается также на клавишу Ё).
	_world_button = Button.new()
	_world_button.name = "WorldPresetButton"
	_world_button.size = Vector2(180, 34)
	_world_button.position = Vector2(20.0, 20.0)
	_world_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_world_button.pressed.connect(_on_world_switch_pressed)
	_hud_root.add_child(_world_button)

	_update_world_button_text()

	# Полоска HP игрока (под кнопкой миров)
	var hp_bg := PanelContainer.new()
	hp_bg.name = "HPPanel"
	hp_bg.position = Vector2(20.0, 62.0)
	hp_bg.size = Vector2(180.0, 22.0)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_style := StyleBoxFlat.new()
	hp_style.bg_color = Color(0.08, 0.085, 0.11, 0.92)
	hp_style.border_color = Color(0.24, 0.25, 0.32, 1.0)
	hp_style.set_border_width_all(1)
	hp_style.set_corner_radius_all(4)
	hp_bg.add_theme_stylebox_override("panel", hp_style)
	_hud_root.add_child(hp_bg)

	_hp_bar = ProgressBar.new()
	_hp_bar.name = "HPBar"
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill_s := StyleBoxFlat.new()
	fill_s.bg_color = Color(0.78, 0.22, 0.22, 0.95)
	fill_s.set_corner_radius_all(3)
	_hp_bar.add_theme_stylebox_override("fill", fill_s)
	var bg_s := StyleBoxFlat.new()
	bg_s.bg_color = Color(0.12, 0.06, 0.07, 0.9)
	bg_s.set_corner_radius_all(3)
	_hp_bar.add_theme_stylebox_override("background", bg_s)
	hp_bg.add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.text = "HP 100 / 100"
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.add_theme_font_size_override("font_size", 11)
	_hp_label.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98))
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.add_child(_hp_label)

	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_layout)
	_layout.call_deferred()

var _world_button: Button
var _hp_bar: ProgressBar = null
var _hp_label: Label = null


func set_hp_display(cur_hp: int, max_hp: int) -> void:
	if _hp_bar != null:
		_hp_bar.max_value = float(maxi(1, max_hp))
		_hp_bar.value = float(clampi(cur_hp, 0, max_hp))
	if _hp_label != null:
		_hp_label.text = "HP %d / %d" % [maxi(0, cur_hp), maxi(1, max_hp)]

## Открывает планшет выбора и сброса миров (WorldsUI).
func _on_world_switch_pressed() -> void:
	var parent := get_parent()
	if parent != null:
		var worlds_ui := parent.get_node_or_null("WorldsUI")
		if worlds_ui != null and worlds_ui.has_method("toggle"):
			worlds_ui.toggle()
			return

## Обновляет текст кнопки под текущую сцену.
func _update_world_button_text() -> void:
	if _world_button == null:
		return
	var cur_scene := get_tree().current_scene
	var cur_path := cur_scene.scene_file_path if cur_scene != null else ""
	var w := WorldDB.find_by_scene(cur_path)
	var w_name := WorldDB.display_name(w) if not w.is_empty() else Loc.t("hud.world_start")
	_world_button.text = Loc.t("hud.world_button", {"world": w_name})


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

## Находит индекс слота хотбара (HUD) под заданной экранной позицией курсора.
func find_slot_under_cursor(screen_pos: Vector2) -> int:
	for i in _slots.size():
		var slot: HotbarSlot = _slots[i] as HotbarSlot
		var rect := Rect2(slot.get_screen_position(), slot.size)
		if rect.has_point(screen_pos):
			return i
	return -1
