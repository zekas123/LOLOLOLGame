@tool
extends RefCounted
## Чистая логика «Item Creator» без зависимости от UI редактора.
##
## Отдельный модуль нужен, чтобы сборку сцены постройки, манифест и шаблон
## скрипта можно было проверить headless-тестом, не открывая редактор.
## Плагин `item_creator_plugin.gd` только собирает форму и вызывает эти методы.

const ITEMS_DIR := "res://data/items"
const BEHAVIOR_DIR := "res://data/items/behaviors"
const MANIFEST_FILE := "res://data/items/item_paths.txt"
const PLACED_SCRIPT_PATH := "res://src/core/placed_structure.gd"
const SCENE_DIR := "res://src/stations/generated"


static func is_valid_id(text: String) -> bool:
	if text.is_empty():
		return false
	for i in text.length():
		var c := text[i]
		var ok := (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_"
		if not ok:
			return false
	return true


static func pascal_case(id: String) -> String:
	var out := ""
	for part in id.split("_", false):
		out += part.substr(0, 1).to_upper() + part.substr(1)
	return out


## Пересобирает items/item_paths.txt из всех .tres в items/.
static func refresh_manifest() -> void:
	var dir := DirAccess.open(ITEMS_DIR)
	if dir == null:
		return
	var lines := PackedStringArray()
	for file_name in dir.get_files():
		if file_name.ends_with(".tres"):
			lines.append("%s/%s" % [ITEMS_DIR, file_name])
	var file := FileAccess.open(MANIFEST_FILE, FileAccess.WRITE)
	if file == null:
		return
	file.store_string("\n".join(lines))
	file.close()


## Собирает сцену постройки из 3D-модели: StaticBody3D + PlacedStructure +
## Model + CollisionShape3D. Возвращает {"path": String, "scene": PackedScene}
## или {} при ошибке.
static func build_placeable_scene(
		id: String,
		model: PackedScene,
		station_id: StringName,
		model_scale: float,
		model_y: float,
		place_size: Vector3) -> Dictionary:
	if model == null:
		return {}

	var base := pascal_case(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCENE_DIR))
	var path := "%s/%s.tscn" % [SCENE_DIR, base]
	var suffix := 0
	while FileAccess.file_exists(path):
		suffix += 1
		path = "%s/%sItem%s.tscn" % [SCENE_DIR, base, "" if suffix == 1 else str(suffix)]

	var root := StaticBody3D.new()
	root.name = base
	root.set_script(load(PLACED_SCRIPT_PATH))
	root.set("pickup_item_id", StringName(id))
	root.set("station_id", station_id)
	root.collision_layer = 1
	root.collision_mask = 0

	var instance := model.instantiate()
	if instance == null:
		root.free()
		return {}
	instance.name = "Model"
	if instance is Node3D:
		var model3d := instance as Node3D
		model3d.scale = Vector3.ONE * model_scale
		model3d.position = Vector3(0.0, model_y, 0.0)
	root.add_child(instance)
	instance.owner = root

	var shape := BoxShape3D.new()
	shape.size = place_size
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	collision.position = Vector3(0.0, place_size.y * 0.5, 0.0)
	root.add_child(collision)
	collision.owner = root

	var packed := PackedScene.new()
	var pack_err := packed.pack(root)
	root.free()
	if pack_err != OK:
		return {}

	var save_err := ResourceSaver.save(packed, path)
	if save_err != OK:
		return {}
	# Чтобы .tres предмета ссылался на сцену путём, а не встраивал её копию.
	packed.take_over_path(path)
	return {"path": path, "scene": packed}


## Пишет заготовку скрипта предмета в items/behaviors/<id>_behavior.gd.
## Возвращает Script или null. Скан файловой системы делает вызывающий.
static func write_behavior_template(id: String) -> Script:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BEHAVIOR_DIR))
	var path := "%s/%s_behavior.gd" % [BEHAVIOR_DIR, id]
	if FileAccess.file_exists(path):
		return load(path) as Script
	var lines := [
		"extends \"res://data/items/item_behavior.gd\"",
		"## Скрипт предмета `%s`." % id,
		"## Вызывается по ЛКМ из character.gd, когда предмет в руке.",
		"",
		"func on_use(_character: Node, _item_id: StringName) -> bool:",
		"\t# TODO: логика предмета.",
		"\treturn false",
		"",
	]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return null
	file.store_string("\n".join(lines))
	file.close()
	return load(path) as Script
