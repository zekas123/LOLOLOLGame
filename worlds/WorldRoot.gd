extends Node3D

const Loc := preload("res://src/core/loc.gd")

## Управляет загрузочным экраном и паузой при старте мира и переключении сцен.
@onready var loading: Node = $LoadingScreen
@onready var terrain: Node3D = $VoxelTerrain

func _ready() -> void:
	if Engine.is_editor_hint():
		if loading != null:
			loading.hide()
		return

	# Показываем загрузку и ставим игру на паузу.
	if loading != null:
		var lbl := loading.get_node_or_null("Panel/Label") as Label
		if lbl != null:
			lbl.text = Loc.t("loading.title")
		loading.show()
	get_tree().paused = true
	# Ждём 1 секунду, чтобы игрок увидел экран загрузки перед генерацией.
	await get_tree().create_timer(1.0).timeout

	# Ждём завершения генерации террейна.
	if terrain != null:
		terrain.build_done.connect(_on_build_done)
		# Если террейн уже сгенерирован (например, в редакторе после пересборки),
		# скрываем загрузку сразу.
		if terrain.is_build_completed():
			_on_build_done()
	else:
		_on_build_done()

## Находит узел по имени на текущей сцене (рекурсивно).
func _find_node(node: Node, name: String) -> Node:
	if node == null:
		return null
	if node.name == name:
		return node
	for child in node.get_children():
		var found := _find_node(child, name)
		if found != null:
			return found
	return null

## Вызывается, когда террейн полностью сгенерирован (чанки построены).
func _on_build_done() -> void:
	# Восстанавливаем инвентарь после смены мира.
	var hotbar = _find_node(get_tree().current_scene, "Hotbar")
	if hotbar != null and hotbar.has_method("load_inventory_from_save"):
		hotbar.load_inventory_from_save()

	if loading != null:
		loading.hide()
	get_tree().paused = false
