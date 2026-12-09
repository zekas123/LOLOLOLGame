extends RefCounted
## Единый реестр миров игры и менеджер их сидов/сброса.
##
## Чтобы добавить новый мир в будущем, достаточно:
##   1. Создать `.tscn` с корнем `WorldRoot.gd` + `VoxelTerrain` + `Character` + `LoadingScreen`.
##   2. Добавить одну запись в массив `WORLDS` ниже (и ключи локализации в `ru.json`).
##   3. Меню миров на `ё` (`WorldsUI`) подхватит его автоматически.

const Loc := preload("res://src/core/loc.gd")
const STATE_PATH := "user://worlds_state.json"

const WORLDS := [
	{
		"id": &"start",
		"scene": "res://worlds/start.tscn",
		"name_key": "worlds.list.start.name",
		"tag_key": "worlds.list.start.tag",
		"desc_key": "worlds.list.start.desc",
		"resources_key": "worlds.list.start.resources",
		"accent": Color(0.36, 0.72, 0.98),
		"default_seed": 1337,
		"resettable": false,
		"procedural_trees": false,
		"tree_count": 0,
	},
	{
		"id": &"copper_mine",
		"scene": "res://worlds/copper_mine.tscn",
		"name_key": "worlds.list.copper_mine.name",
		"tag_key": "worlds.list.copper_mine.tag",
		"desc_key": "worlds.list.copper_mine.desc",
		"resources_key": "worlds.list.copper_mine.resources",
		"accent": Color(0.94, 0.54, 0.24),
		"default_seed": 2026,
		"resettable": true,
		"procedural_trees": false,
		"tree_count": 0,
		"procedural_rocks": false,
		"rock_count": 0,
		"mobs": [
			{"id": &"copper_slime", "count": 10},
			{"id": &"goleling", "count": 5},
		],
	},
	{
		"id": &"forest",
		"scene": "res://worlds/forest.tscn",
		"name_key": "worlds.list.forest.name",
		"tag_key": "worlds.list.forest.tag",
		"desc_key": "worlds.list.forest.desc",
		"resources_key": "worlds.list.forest.resources",
		"accent": Color(0.34, 0.84, 0.44),
		"default_seed": 7711,
		"resettable": true,
		"procedural_trees": true,
		"tree_count": 85,
		"procedural_rocks": false,
		"rock_count": 0,
		"mobs": [
			{"id": &"wolf", "count": 6},
			{"id": &"mushnub", "count": 10},
		],
	},
	{
		"id": &"mining",
		"scene": "res://worlds/mining.tscn",
		"name_key": "worlds.list.mining.name",
		"tag_key": "worlds.list.mining.tag",
		"desc_key": "worlds.list.mining.desc",
		"resources_key": "worlds.list.mining.resources",
		"accent": Color(0.72, 0.56, 0.98),
		"default_seed": 1337,
		"resettable": true,
		"procedural_trees": false,
		"tree_count": 0,
	},
]

static var _state_loaded := false
static var _world_seeds: Dictionary = {} # String(id) -> int


static func all() -> Array:
	return WORLDS


static func find(world_id: StringName) -> Dictionary:
	for w in WORLDS:
		if StringName(w.get("id", &"")) == world_id:
			return w
	return {}


static func find_by_scene(scene_path: String) -> Dictionary:
	if scene_path.is_empty():
		return {}
	for w in WORLDS:
		if String(w.get("scene", "")) == scene_path:
			return w
	return {}


static func display_name(w: Dictionary) -> String:
	return Loc.t(String(w.get("name_key", "")), {}, String(w.get("id", "")))


static func tag_text(w: Dictionary) -> String:
	return Loc.t(String(w.get("tag_key", "")))


static func desc_text(w: Dictionary) -> String:
	return Loc.t(String(w.get("desc_key", "")))


static func resources_text(w: Dictionary) -> String:
	return Loc.t(String(w.get("resources_key", "")))


static func _ensure_state_loaded() -> void:
	if _state_loaded:
		return
	_state_loaded = true
	_world_seeds.clear()
	if not FileAccess.file_exists(STATE_PATH):
		return
	var f := FileAccess.open(STATE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		var seeds = parsed.get("seeds", {})
		if seeds is Dictionary:
			for k in seeds.keys():
				_world_seeds[String(k)] = int(seeds[k])


static func _save_state() -> void:
	var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"seeds": _world_seeds}, "\t"))
	f.close()


static func get_seed(world_id: StringName) -> int:
	_ensure_state_loaded()
	var key := String(world_id)
	if _world_seeds.has(key):
		return int(_world_seeds[key])
	var w := find(world_id)
	return int(w.get("default_seed", 1337))


## Сбрасывает дополнительный мир: генерирует новый случайный seed и сохраняет состояние.
## Не сбрасываемые миры (например, Главная база) возвращают -1.
static func reset_world(world_id: StringName) -> int:
	var w := find(world_id)
	if w.is_empty() or not bool(w.get("resettable", false)):
		return -1
	_ensure_state_loaded()
	var old_seed := get_seed(world_id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var next_seed := rng.randi_range(1000, 999999)
	if next_seed == old_seed:
		next_seed += 1
	_world_seeds[String(world_id)] = next_seed
	_save_state()
	return next_seed
