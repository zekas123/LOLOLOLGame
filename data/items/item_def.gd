@tool
class_name ItemDef
extends Resource
## Описание одного предмета.
##
## Один предмет = один файл ресурса `res://data/items/<id>.tres`. Файлы удобно
## создавать через плагин «Item Creator» или вручную:
## FileSystem → ПКМ → Create New → Resource → ItemDef.
##
## `id` должен совпадать с именем файла и быть уникальным. Игра обращается
## к предметам только через `item_db.gd`, так что этот класс — просто данные.

enum Kind {
	MATERIAL,   # ресурс без применения
	BLOCK,      # ставится как воксель в террейн
	TOOL,       # копает / рубит
	PLACEABLE,  # ставится отдельной 3D-сценой (верстак, пилорама…)
	WEAPON,     # боевое оружие для оружейного слота [F] / 0
}

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var kind: Kind = Kind.MATERIAL
## Сколько штук в одном слоте. Инструменты и постройки обычно 1 и 99.
@export_range(1, 9999, 1) var max_stack: int = 999

@export_group("Блок")
## Тип вокселя из voxel_terrain.gd: 1 GRASS, 2 DIRT, 3 STONE, 4 WOOD, 5+ руды.
@export_range(0, 32, 1) var block_type: int = 0

@export_group("Инструмент")
## Какие типы вокселей копает инструмент. Пусто — не копает.
@export var tool_voxel_types: Array[int] = []
@export var tool_chops_trees: bool = false
@export_range(1, 32, 1) var tool_power: int = 1
@export_range(0.05, 5.0, 0.05) var tool_cooldown: float = 0.45
## Радиус копки на мелкой сетке (detail >= 2): 0.65 = 1 блок (копьё), 1.0 = 2–6 блоков (камень), 1.3 = медь.
@export_range(0.4, 3.0, 0.05) var tool_dig_radius: float = 1.0

@export_group("Устанавливаемый объект")
## Исходная 3D-модель. Плагин использует её для сборки сцены постройки.
@export var model_3d: PackedScene
## Готовая сцена, которая появляется в мире. Если пусто — плагин соберёт её.
@export var placeable_scene: PackedScene
## Габариты для проверки свободного места.
@export var place_size: Vector3 = Vector3(100.0, 100.0, 100.0)
## Какой интерфейс открывать по ПКМ (workbench, sawmill, grindstone…).
@export var station_id: StringName = &""

@export_group("Оружие")
@export_range(1, 500, 1) var base_damage: int = 12

@export_group("Прочность")
## Базовая прочность инструмента/оружия (0 = не ломается). Масштабируется от качества (1..100).
@export_range(0, 2000, 1) var max_durability: int = 0

@export_group("Скрипт предмета")
## Необязательный обработчик: наследуй от res://data/items/item_behavior.gd.
@export var behavior: Script


## Строка вида "block" / "tool" / "material" / "placeable" / "weapon".
func kind_string() -> String:
	match kind:
		Kind.BLOCK:
			return "block"
		Kind.TOOL:
			return "tool"
		Kind.PLACEABLE:
			return "placeable"
		Kind.WEAPON:
			return "weapon"
	return "material"


## Старый формат словаря — для совместимости с ItemDB.get_def().
func to_legacy_dict() -> Dictionary:
	var data := {
		"name": display_name,
		"icon": icon,
		"kind": kind_string(),
		"max_stack": max_stack,
	}
	match kind:
		Kind.BLOCK:
			data["block_type"] = block_type
		Kind.TOOL:
			data["tool"] = {
				"voxel_types": tool_voxel_types.duplicate(),
				"chops_trees": tool_chops_trees,
				"power": tool_power,
				"cooldown": tool_cooldown,
				"dig_radius": tool_dig_radius,
			}
		Kind.PLACEABLE:
			data["scene"] = placeable_scene
			data["place_size"] = place_size
			data["station_id"] = station_id
	if behavior != null:
		data["behavior"] = behavior
	return data
