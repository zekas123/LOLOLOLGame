extends Node3D

const Loc := preload("res://src/core/loc.gd")
const WorldDB := preload("res://src/core/world_db.gd")
const MobFactory := preload("res://src/mobs/mob_factory.gd")
const TREE_SCENE := preload("res://assets/world/tree/mdvl_farm_apple_tree_01.glb")
const TREE_BODY_SCRIPT := preload("res://src/world/static_body_3d.gd")
const TREE_SNAP_SCRIPT := preload("res://src/world/tree_snap.gd")

## Управляет загрузочным экраном, сидом доп. миров, процедурным лесом и паузой при переключении сцен.
@onready var loading: Node = $LoadingScreen
@onready var terrain: Node3D = $VoxelTerrain

var _world_def: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		if loading != null:
			loading.hide()
		return

	_world_def = WorldDB.find_by_scene(scene_file_path)
	if terrain != null and not _world_def.is_empty():
		var wid := StringName(_world_def.get("id", &""))
		terrain.noise_seed = WorldDB.get_seed(wid)

	# Показываем загрузку и ставим игру на паузу.
	if loading != null:
		var lbl := loading.get_node_or_null("Panel/Label") as Label
		if lbl != null:
			lbl.text = Loc.t("loading.title")
		loading.show()
	get_tree().paused = true
	await get_tree().create_timer(0.55).timeout

	# Ждём завершения генерации террейна.
	if terrain != null:
		terrain.build_done.connect(_on_build_done)
		if terrain.is_build_completed():
			_on_build_done()
	else:
		_on_build_done()


## Находит узел по имени на текущей сцене (рекурсивно).
func _find_node(node: Node, target_name: String) -> Node:
	if node == null:
		return null
	if node.name == target_name:
		return node
	for child in node.get_children():
		var found := _find_node(child, target_name)
		if found != null:
			return found
	return null


## Вызывается, когда террейн полностью сгенерирован (чанки построены).
func _on_build_done() -> void:
	if bool(_world_def.get("procedural_trees", false)):
		_spawn_procedural_trees(int(_world_def.get("tree_count", 80)))
	if bool(_world_def.get("procedural_rocks", false)):
		_spawn_procedural_rocks(int(_world_def.get("rock_count", 45)))
	var mob_list: Array = _world_def.get("mobs", [])
	if not mob_list.is_empty():
		_spawn_world_mobs(mob_list)
	_snap_player_to_surface()

	# Восстанавливаем инвентарь после смены мира.
	var hotbar := _find_node(get_tree().current_scene, "Hotbar")
	if hotbar != null and hotbar.has_method("load_inventory_from_save"):
		hotbar.load_inventory_from_save()

	if loading != null:
		loading.hide()
	get_tree().paused = false


func _snap_player_to_surface() -> void:
	if terrain == null or not terrain.has_method("is_solid_world"):
		return
	var player := _find_node(self, "Character") as Node3D
	if player == null:
		return
	var vs := float(terrain.voxel_size)
	var x := player.global_position.x
	var z := player.global_position.z
	for y in range(int(terrain.world_height) - 1, -1, -1):
		if terrain.is_solid_world(Vector3(x, (y + 0.5) * vs, z)):
			var surface_y := float(y + 1) * vs
			if player.global_position.y < surface_y + 140.0:
				player.global_position.y = surface_y + 220.0
			return


func _spawn_procedural_trees(count: int) -> void:
	if terrain == null or count <= 0:
		return
	var old := get_node_or_null("ProceduralTrees")
	if old != null:
		remove_child(old)
		old.queue_free()

	var container := Node3D.new()
	container.name = "ProceduralTrees"
	add_child(container)

	var vs := float(terrain.voxel_size)
	var inset := float(int(terrain.border_inset_cells) + 5) * vs
	var half_x := float(terrain.world_size_x) * 0.5 * vs - inset
	var half_z := float(terrain.world_size_z) * 0.5 * vs - inset
	if half_x <= 200.0 or half_z <= 200.0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain.noise_seed) ^ 0x5F3759DF

	var placed: Array[Vector2] = []
	var min_spacing_sq := 620.0 * 620.0
	var spawn_clear_sq := 520.0 * 520.0
	var attempts := count * 6
	var idx := 0

	while placed.size() < count and attempts > 0:
		attempts -= 1
		var x := rng.randf_range(-half_x, half_x)
		var z := rng.randf_range(-half_z, half_z)
		var p2 := Vector2(x, z)
		if p2.length_squared() < spawn_clear_sq:
			continue
		var too_close := false
		for prev in placed:
			if p2.distance_squared_to(prev) < min_spacing_sq:
				too_close = true
				break
		if too_close:
			continue

		var surface_y := _find_surface_y(x, z)
		if surface_y < 0.0:
			continue

		placed.append(p2)
		var tree_node := TREE_SCENE.instantiate() as Node3D
		if tree_node == null:
			continue
		idx += 1
		tree_node.name = "ForestTree_%d" % idx
		var s := rng.randf_range(275.0, 345.0)
		tree_node.scale = Vector3.ONE * s
		tree_node.rotation.y = rng.randf_range(0.0, TAU)
		tree_node.position = Vector3(x, surface_y, z)
		tree_node.set_script(TREE_SNAP_SCRIPT)

		var body := StaticBody3D.new()
		body.position = Vector3(0.0, 1.1, 0.0)
		body.set_script(TREE_BODY_SCRIPT)
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.height = 2.5
		cyl.radius = 0.26
		col.shape = cyl
		body.add_child(col)
		tree_node.add_child(body)

		container.add_child(tree_node)


func _find_surface_y(x: float, z: float) -> float:
	var vs := float(terrain.voxel_size)
	for y in range(int(terrain.world_height) - 1, -1, -1):
		if terrain.is_solid_world(Vector3(x, (y + 0.5) * vs, z)):
			return float(y + 1) * vs
	return -1.0


## Процедурные low-poly скалы и валуны для Медной шахты (чтобы не выглядела пустой плоскостью).
func _spawn_procedural_rocks(count: int) -> void:
	if terrain == null or count <= 0:
		return
	var old := get_node_or_null("ProceduralRocks")
	if old != null:
		remove_child(old)
		old.queue_free()

	var container := Node3D.new()
	container.name = "ProceduralRocks"
	add_child(container)

	var vs := float(terrain.voxel_size)
	var inset := float(int(terrain.border_inset_cells) + 6) * vs
	var half_x := float(terrain.world_size_x) * 0.5 * vs - inset
	var half_z := float(terrain.world_size_z) * 0.5 * vs - inset
	if half_x <= 200.0 or half_z <= 200.0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain.noise_seed) ^ 0x27D4EB2D

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.41, 0.42, 0.45)
	stone_mat.roughness = 0.94

	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.84, 0.44, 0.22)
	copper_mat.roughness = 0.72
	copper_mat.metallic = 0.25

	var rock_mesh := BoxMesh.new()
	rock_mesh.size = Vector3(1.0, 1.0, 1.0)

	var placed: Array[Vector2] = []
	var attempts := count * 6
	while placed.size() < count and attempts > 0:
		attempts -= 1
		var x := rng.randf_range(-half_x, half_x)
		var z := rng.randf_range(-half_z, half_z)
		var p2 := Vector2(x, z)
		if p2.length() < 480.0:
			continue
		var too_close := false
		for prev in placed:
			if p2.distance_to(prev) < 680.0:
				too_close = true
				break
		if too_close:
			continue
		var sy := _find_surface_y(x, z)
		if sy < 0.0:
			continue
		placed.append(p2)

		var cluster := StaticBody3D.new()
		cluster.position = Vector3(x, sy, z)
		cluster.rotation.y = rng.randf_range(0.0, TAU)
		container.add_child(cluster)

		# 2–4 угловатые глыбы в кластере
		var pieces := rng.randi_range(2, 4)
		for p_idx in pieces:
			var w := rng.randf_range(140.0, 320.0) if p_idx == 0 else rng.randf_range(80.0, 190.0)
			var h := rng.randf_range(160.0, 420.0) if p_idx == 0 else rng.randf_range(80.0, 220.0)
			var d := rng.randf_range(140.0, 300.0) if p_idx == 0 else rng.randf_range(80.0, 180.0)
			var off := Vector3.ZERO if p_idx == 0 else Vector3(rng.randf_range(-160.0, 160.0), 0.0, rng.randf_range(-160.0, 160.0))

			var mi := MeshInstance3D.new()
			mi.mesh = rock_mesh
			mi.scale = Vector3(w, h, d)
			mi.position = off + Vector3(0.0, h * 0.42, 0.0)
			mi.rotation = Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.0, TAU), rng.randf_range(-0.18, 0.18))
			mi.material_override = copper_mat if (p_idx > 0 and rng.randf() < 0.35) else stone_mat
			cluster.add_child(mi)

			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(w, h, d)
			col.shape = box
			col.position = mi.position
			col.rotation = mi.rotation
			cluster.add_child(col)


## Спавнит мобов мира на безопасном расстоянии от точки появления игрока.
func _spawn_world_mobs(mob_list: Array) -> void:
	if terrain == null:
		return
	var old := get_node_or_null("WorldMobs")
	if old != null:
		remove_child(old)
		old.queue_free()

	var container := Node3D.new()
	container.name = "WorldMobs"
	add_child(container)

	var vs := float(terrain.voxel_size)
	var inset := float(int(terrain.border_inset_cells) + 6) * vs
	var half_x := float(terrain.world_size_x) * 0.5 * vs - inset
	var half_z := float(terrain.world_size_z) * 0.5 * vs - inset
	if half_x <= 300.0 or half_z <= 300.0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain.noise_seed) ^ 0x9E3779B9

	for spec in mob_list:
		var mid := StringName(spec.get("id", &""))
		var cnt := int(spec.get("count", 0))
		for _i in cnt:
			for _try in 12:
				var x := rng.randf_range(-half_x, half_x)
				var z := rng.randf_range(-half_z, half_z)
				if Vector2(x, z).length() < 650.0:
					continue
				var sy := _find_surface_y(x, z)
				if sy < 0.0:
					continue
				var mob := MobFactory.spawn(mid)
				if mob != null:
					mob.position = Vector3(x, sy + 20.0, z)
					container.add_child(mob)
				break
