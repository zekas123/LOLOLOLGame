extends RefCounted
## Единый реестр предметов.
##
## Сами данные лежат в `res://data/items/*.tres` (ресурсы `ItemDef`). Этот класс
## только собирает их в словарь и отдаёт удобные методы. Весь остальной код
## (хотбар, инвентарь, копание, постановка) работает через него и ничего не
## знает о формате хранения — так что новый предмет не требует правок в игре.
##
## Как добавить предмет:
##   1. Открой плагин «Item Creator» на правой панели редактора.
##   2. Заполни поля и нажми «Создать предмет».
##   3. Всё. Файл `items/<id>.tres` появится сам, игра подхватит его при старте.
##
## Вручную: FileSystem → ПКМ → Create New → Resource → ItemDef,
## сохранить как `res://data/items/<id>.tres`.
##
## Поля ресурса описаны в `items/item_def.gd`.

const ItemDefScript := preload("res://data/items/item_def.gd")
const Loc := preload("res://src/core/loc.gd")
const ITEMS_DIR := "res://data/items"
const MANIFEST_PATH := "res://data/items/item_paths.txt"
const DEFAULT_MAX_STACK := 999

## id (StringName) -> ItemDef. Заполняется лениво при первом обращении.
static var ITEMS: Dictionary = {}
static var _loaded := false


# ---------------------------------------------------------------------------
# Загрузка реестра
# ---------------------------------------------------------------------------

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path in _item_paths():
		var res: Resource = ResourceLoader.load(path)
		if res == null:
			push_warning("[ItemDB] не удалось загрузить %s" % path)
			continue
		if not (res is ItemDefScript):
			push_warning("[ItemDB] %s — не ItemDef" % path)
			continue
		var item_id: StringName = StringName(res.get("id"))
		if item_id == &"":
			push_warning("[ItemDB] у %s пустой id" % path)
			continue
		ITEMS[item_id] = res


## Список путей к .tres. Сначала пробуем просканировать папку, потом
## используем манифест (на случай упакованного экспорта).
static func _item_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	var dir := DirAccess.open(ITEMS_DIR)
	if dir != null:
		for file_name in dir.get_files():
			if file_name.ends_with(".tres"):
				paths.append("%s/%s" % [ITEMS_DIR, file_name])
	if not paths.is_empty():
		return paths

	var manifest := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if manifest != null:
		while not manifest.eof_reached():
			var line := manifest.get_line().strip_edges()
			if not line.is_empty():
				paths.append(line)
		manifest.close()
	return paths


static func _item(id: StringName):
	_ensure_loaded()
	return ITEMS.get(id, null)


# ---------------------------------------------------------------------------
# Общие свойства
# ---------------------------------------------------------------------------

static func has(id: StringName) -> bool:
	return _item(id) != null

## Старый словарный формат (для отладки и совместимости).
static func get_def(id: StringName) -> Dictionary:
	var def = _item(id)
	if def == null:
		return {}
	return def.to_legacy_dict()

static func icon(id: StringName) -> Texture2D:
	var def = _item(id)
	if def == null:
		return null
	return def.icon

static func display_name(id: StringName) -> String:
	var def = _item(id)
	var fallback := str(id) if def == null else String(def.display_name)
	var key := "items.%s.name" % String(id)
	if Loc.has_key(key):
		return Loc.t(key, {}, fallback)
	return fallback

static func description(id: StringName) -> String:
	var def = _item(id)
	var fallback := "" if def == null else String(def.description)
	var key := "items.%s.desc" % String(id)
	if Loc.has_key(key):
		var val := Loc.t(key)
		if not val.is_empty():
			return val
	return fallback

static func kind(id: StringName) -> String:
	var def = _item(id)
	if def == null:
		return ""
	return def.kind_string()

static func max_stack(id: StringName) -> int:
	var def = _item(id)
	if def == null:
		return DEFAULT_MAX_STACK
	return def.max_stack

static func is_block_item(id: StringName) -> bool:
	return kind(id) == "block"

static func is_tool_item(id: StringName) -> bool:
	return kind(id) == "tool"

static func is_placeable_item(id: StringName) -> bool:
	return kind(id) == "placeable"

## Все зарегистрированные id.
static func all_ids() -> Array[StringName]:
	_ensure_loaded()
	var ids: Array[StringName] = []
	for key in ITEMS.keys():
		ids.append(key)
	return ids


# ---------------------------------------------------------------------------
# Постройки
# ---------------------------------------------------------------------------

## Сцена, которую нужно создать при установке предмета (или null).
static func placeable_scene(id: StringName) -> PackedScene:
	var def = _item(id)
	if def == null:
		return null
	return def.placeable_scene

## Габариты устанавливаемого объекта в юнитах мира.
static func placeable_size(id: StringName) -> Vector3:
	var def = _item(id)
	if def == null:
		return Vector3(100.0, 100.0, 100.0)
	return def.place_size

## Интерфейс, который открывается по ПКМ (может быть пустым).
static func station_id(id: StringName) -> StringName:
	var def = _item(id)
	if def == null:
		return &""
	return def.station_id

## Исходная 3D-модель предмета (для отображения в руке в будущем).
static func model_3d(id: StringName) -> PackedScene:
	var def = _item(id)
	if def == null:
		return null
	return def.model_3d


# ---------------------------------------------------------------------------
# Блоки
# ---------------------------------------------------------------------------

static func block_type(id: StringName) -> int:
	var def = _item(id)
	if def == null:
		return 0
	return def.block_type


# ---------------------------------------------------------------------------
# Инструменты
# ---------------------------------------------------------------------------

static func tool_data(id: StringName) -> Dictionary:
	var def = _item(id)
	if def == null or def.kind_string() != "tool":
		return {}
	return {
		"voxel_types": def.tool_voxel_types.duplicate(),
		"chops_trees": def.tool_chops_trees,
		"power": def.tool_power,
		"cooldown": def.tool_cooldown,
	}

## Какие типы вокселей копает инструмент (копия массива).
static func tool_voxel_types(id: StringName) -> Array:
	var types: Array = tool_data(id).get("voxel_types", [])
	return types.duplicate()

static func tool_chops_trees(id: StringName) -> bool:
	return bool(tool_data(id).get("chops_trees", false))

static func tool_power(id: StringName) -> int:
	return int(tool_data(id).get("power", 1))

static func tool_cooldown(id: StringName) -> float:
	return float(tool_data(id).get("cooldown", 0.45))

## Может ли инструмент копать данный тип вокселя.
static func tool_can_mine_voxel(id: StringName, voxel_type: int) -> bool:
	if not is_tool_item(id):
		return false
	return voxel_type in tool_voxel_types(id)


# ---------------------------------------------------------------------------
# Скрипт предмета
# ---------------------------------------------------------------------------

## Создаёт новый экземпляр обработчика предмета (или null).
static func behavior(id: StringName) -> Object:
	var def = _item(id)
	if def == null or def.behavior == null:
		return null
	return def.behavior.new()
