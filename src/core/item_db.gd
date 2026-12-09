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
static var _grade_icon_cache: Dictionary = {}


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

static func is_weapon_item(id: StringName) -> bool:
	return kind(id) == "weapon"


# ---------------------------------------------------------------------------
# Качество (1..100), визуальные ступени сколов (1..4) и урон оружия
# ---------------------------------------------------------------------------

## Возвращает ступень визуального состояния (1..4) по качеству 1..100:
##   1 (1..30)  — грубое, много глубоких сколов и обломанное остриё
##   2 (31..65) — среднее, заметные зазубрины
##   3 (66..92) — добротное, мелкая засечка
##   4 (93..100) — идеальное каменное лезвие без сколов
static func quality_grade(quality: int) -> int:
	var q := clampi(quality, 1, 100)
	if q >= 93:
		return 4
	if q >= 66:
		return 3
	if q >= 31:
		return 2
	return 1


static func quality_grade_name(quality: int) -> String:
	var g := quality_grade(quality)
	return Loc.t("quality.grade_%d" % g)


static func quality_color(quality: int) -> Color:
	match quality_grade(quality):
		4:
			return Color(1.0, 0.86, 0.32, 1.0)
		3:
			return Color(0.46, 0.88, 0.98, 1.0)
		2:
			return Color(0.84, 0.90, 0.52, 1.0)
		_:
			return Color(0.95, 0.52, 0.44, 1.0)


## Иконка предмета с учётом метаданных (`quality` -> иконка с нужным числом сколов).
static func icon_for(id: StringName, meta: Dictionary = {}) -> Texture2D:
	if not meta.is_empty() and meta.has("quality"):
		var q := int(meta.get("quality", 0))
		if q > 0 and (id == &"stone_blade" or id == &"stone_sword"):
			var g := quality_grade(q)
			var key := "%s_g%d" % [String(id), g]
			if _grade_icon_cache.has(key):
				return _grade_icon_cache[key]
			var path := "res://assets/items/%s.png" % key
			if ResourceLoader.exists(path):
				var tex := ResourceLoader.load(path) as Texture2D
				if tex != null:
					_grade_icon_cache[key] = tex
					return tex
	return icon(id)


## Расчёт урона оружия с учётом качества лезвия (для каменного меча: 8..22).
static func weapon_damage(id: StringName, meta: Dictionary = {}) -> int:
	var def = _item(id)
	var base := 12 if def == null else int(def.base_damage)
	if id == &"stone_sword":
		if meta.has("quality"):
			var q := clampi(int(meta.get("quality", 50)), 1, 100)
			return int(round(lerpf(8.0, 22.0, float(q - 1) / 99.0)))
		return 12
	if meta.has("quality"):
		var q := clampi(int(meta.get("quality", 50)), 1, 100)
		return maxi(1, int(round(float(base) * lerpf(0.68, 1.45, float(q - 1) / 99.0))))
	return base


static func display_name_for(id: StringName, meta: Dictionary = {}) -> String:
	var base := display_name(id)
	if not meta.is_empty() and meta.has("quality"):
		var q := clampi(int(meta.get("quality", 0)), 1, 100)
		return Loc.t("quality.named_item", {"item": base, "quality": q}, "%s [%d/100]" % [base, q])
	return base


static func tooltip_for(id: StringName, meta: Dictionary = {}) -> String:
	var base := display_name(id)
	var lines: Array[String] = [base]
	if not meta.is_empty() and meta.has("quality"):
		var q := clampi(int(meta.get("quality", 0)), 1, 100)
		var g_name := quality_grade_name(q)
		if is_weapon_item(id):
			var dmg := weapon_damage(id, meta)
			lines.append(Loc.t("quality.weapon_tooltip_short", {
				"quality": q,
				"grade": g_name,
				"damage": dmg,
			}, "Качество: %d/100 (%s)\nУрон: %d" % [q, g_name, dmg]))
		elif is_tool_item(id):
			var cd := tool_cooldown_for(id, meta)
			lines.append(Loc.t("quality.tool_tooltip_short", {
				"quality": q,
				"grade": g_name,
				"cd": "%.2f" % cd,
			}, "Качество: %d/100 (%s)\nПауза удара: %.2f с" % [q, g_name, cd]))
		else:
			lines.append(Loc.t("quality.blade_tooltip_short", {
				"quality": q,
				"grade": g_name,
			}, "Качество: %d/100 — %s" % [q, g_name]))
	if has_durability(id):
		var max_d := max_durability_for(id, meta)
		var cur_d := clampi(int(meta.get("durability", max_d)), 0, max_d)
		lines.append(Loc.t("quality.durability_line", {"cur": cur_d, "max": max_d}, "Прочность: %d / %d" % [cur_d, max_d]))
	return "\n".join(lines)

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

static func tool_cooldown_for(id: StringName, meta: Dictionary = {}) -> float:
	var base_cd := tool_cooldown(id)
	if meta.has("quality"):
		var q := clampi(int(meta.get("quality", 50)), 1, 100)
		# Q=1 -> 1.65x медленнее, Q=50 -> ~1.05x, Q=100 -> 0.45x быстрее (~3.7x разница).
		var mult := lerpf(1.65, 0.45, float(q - 1) / 99.0)
		return maxf(0.12, base_cd * mult)
	return base_cd

static func tool_dig_radius(id: StringName) -> float:
	var def = _item(id)
	if def == null or def.kind_string() != "tool":
		return 1.0
	return float(def.tool_dig_radius)

static func has_durability(id: StringName) -> bool:
	var def = _item(id)
	return def != null and int(def.max_durability) > 0

static func max_durability_for(id: StringName, meta: Dictionary = {}) -> int:
	var def = _item(id)
	if def == null or int(def.max_durability) <= 0:
		return 0
	if meta.has("max_durability"):
		return maxi(1, int(meta.get("max_durability", 1)))
	var base := int(def.max_durability)
	if meta.has("quality"):
		var q := clampi(int(meta.get("quality", 50)), 1, 100)
		# Q=1 -> 0.45x прочности, Q=100 -> 1.80x прочности (4x разница).
		return maxi(1, int(round(float(base) * lerpf(0.45, 1.80, float(q - 1) / 99.0))))
	return base

static func init_durability_meta(id: StringName, meta: Dictionary = {}) -> Dictionary:
	var out := meta.duplicate(true) if meta != null else {}
	if not has_durability(id):
		return out
	var max_d := max_durability_for(id, out)
	out["max_durability"] = max_d
	if not out.has("durability"):
		out["durability"] = max_d
	return out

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
