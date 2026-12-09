extends CharacterBody3D
class_name MobBase
## Базовый класс для всех мобов (Медная слизь, Каменный големик, Волк, Лесной грибок).
##
## Поддерживает:
##   - патруль вокруг точки спавна и гравитацию по воксельному террейну;
##   - агр (агрессивный или ответный) и преследование игрока;
##   - анимации Idle / Walk / Chase / Attack / Hit / Death;
##   - отбрасывание, вспышку при ударе, полоску HP над головой и дроп ресурсов.

const GRAVITY := 2400.0
const STEP_HEIGHT := 110.0

const Loc := preload("res://src/core/loc.gd")

@export var mob_id: StringName = &"mob"
@export var display_name_key: String = ""
@export var model_scene_path: String = ""
@export var model_scale: float = 40.0
@export var model_yaw_offset: float = 0.0
@export var collider_radius: float = 55.0
@export var collider_height: float = 110.0
@export var hp_bar_height: float = 145.0

@export var max_hp: int = 40
@export var attack_damage: int = 8
@export var attack_cooldown: float = 1.4
@export var attack_range: float = 175.0
@export var aggro_range: float = 800.0
@export var aggressive: bool = true
@export var walk_speed: float = 130.0
@export var chase_speed: float = 240.0

@export var anim_idle: String = "Idle"
@export var anim_walk: String = "Walk"
@export var anim_chase: String = "Walk"
@export var anim_attack: String = "Attack"
@export var anim_hit: String = ""
@export var anim_death: String = "Death"

## Массив словарей: [{"id": &"copper", "min": 1, "max": 2, "chance": 0.9}]
var drops: Array = []

var hp: int = 40
var _dead := false
var _aggro := false
var _attack_cd := 0.0
var _hit_stun := 0.0
var _wander_timer := 0.0
var _wander_dir := Vector3.ZERO
var _spawn_pos := Vector3.ZERO
var _rng := RandomNumberGenerator.new()

var _model_root: Node3D = null
var _anim: AnimationPlayer = null
var _hp_bar_root: Node3D = null
var _hp_fill: MeshInstance3D = null
var _name_label: Label3D = null
var _flash_mat: StandardMaterial3D = null
var _flash_timer := 0.0
var _meshes: Array[MeshInstance3D] = []
var _orig_overrides: Array[Material] = []


func _ready() -> void:
	add_to_group(&"mobs")
	collision_layer = 4
	collision_mask = 1
	hp = max_hp
	_spawn_pos = global_position
	_rng.randomize()

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = collider_radius
	cap.height = maxf(collider_height, collider_radius * 2.0 + 4.0)
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	_load_model()
	_build_overhead_ui()
	_update_hp_visual()


func _load_model() -> void:
	if model_scene_path.is_empty() or not ResourceLoader.exists(model_scene_path):
		return
	var packed := ResourceLoader.load(model_scene_path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_model_root.rotation.y = model_yaw_offset
	add_child(_model_root)

	inst.scale = Vector3.ONE * model_scale
	_model_root.add_child(inst)

	_collect_meshes(inst)
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for aname in _anim.get_animation_list():
			var a := _anim.get_animation(aname)
			if a != null and (aname == anim_idle or aname == anim_walk or aname == anim_chase):
				a.loop_mode = Animation.LOOP_LINEAR
			elif a != null and (aname == anim_death or aname == anim_attack or aname == anim_hit):
				a.loop_mode = Animation.LOOP_NONE
		if _anim.has_animation(anim_idle):
			_anim.play(anim_idle)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_meshes.append(mi)
		_orig_overrides.append(mi.material_override)
	for ch in node.get_children():
		_collect_meshes(ch)


func _build_overhead_ui() -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.name = "OverheadUI"
	_hp_bar_root.position = Vector3(0.0, hp_bar_height, 0.0)
	add_child(_hp_bar_root)

	_name_label = Label3D.new()
	_name_label.text = Loc.t(display_name_key) if not display_name_key.is_empty() else String(mob_id)
	_name_label.font_size = 24
	_name_label.pixel_size = 0.65
	_name_label.position = Vector3(0.0, 22.0, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.modulate = Color(0.95, 0.96, 0.99, 0.95)
	_name_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	_name_label.outline_size = 6
	_hp_bar_root.add_child(_name_label)

	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(96.0, 12.0)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.08, 0.09, 0.12, 0.85)
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.no_depth_test = true
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	var fill_mesh := QuadMesh.new()
	fill_mesh.size = Vector2(90.0, 8.0)
	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.albedo_color = Color(0.92, 0.28, 0.26, 0.96)
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.no_depth_test = true
	_hp_fill = MeshInstance3D.new()
	_hp_fill.mesh = fill_mesh
	_hp_fill.material_override = fill_mat
	_hp_fill.position = Vector3(0.0, 0.0, 0.2)
	_hp_bar_root.add_child(_hp_fill)


func _update_hp_visual() -> void:
	if _hp_fill == null:
		return
	var ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	_hp_fill.scale.x = maxf(0.001, ratio)
	_hp_fill.visible = hp > 0


func _physics_process(delta: float) -> void:
	if _dead:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 900.0 * delta)
		move_and_slide()
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_clear_hit_flash()

	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _hit_stun > 0.0:
		_hit_stun -= delta

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var player := _find_player()
	var dist_to_player := INF
	var to_player := Vector3.ZERO
	if player != null:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist_to_player = to_player.length()
		if _hp_bar_root != null:
			_hp_bar_root.visible = (hp < max_hp) or (dist_to_player < 950.0)
	elif _hp_bar_root != null:
		_hp_bar_root.visible = hp < max_hp

	if aggressive and dist_to_player <= aggro_range:
		_aggro = true
	elif _aggro and dist_to_player > aggro_range * 1.65:
		_aggro = false

	if _hit_stun > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 850.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 850.0 * delta)
	elif _aggro and player != null:
		var dir := to_player.normalized() if dist_to_player > 1.0 else Vector3.ZERO
		if dir != Vector3.ZERO and _model_root != null:
			_model_root.rotation.y = lerp_angle(_model_root.rotation.y, atan2(dir.x, dir.z) + model_yaw_offset, 10.0 * delta)

		if dist_to_player <= attack_range:
			velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 1400.0 * delta)
			if _attack_cd <= 0.0:
				_perform_attack(player)
			elif not _is_playing(anim_attack):
				_play_loop(anim_idle)
		else:
			velocity.x = move_toward(velocity.x, dir.x * chase_speed, 1200.0 * delta)
			velocity.z = move_toward(velocity.z, dir.z * chase_speed, 1200.0 * delta)
			_play_loop(anim_chase)
	else:
		_wander_timer -= delta
		if _wander_timer <= 0.0:
			if _wander_dir == Vector3.ZERO:
				var home_dir := _spawn_pos - global_position
				home_dir.y = 0.0
				if home_dir.length() > 700.0:
					_wander_dir = home_dir.normalized()
				else:
					var ang := _rng.randf_range(0.0, TAU)
					_wander_dir = Vector3(sin(ang), 0.0, cos(ang))
				_wander_timer = _rng.randf_range(1.6, 3.2)
			else:
				_wander_dir = Vector3.ZERO
				_wander_timer = _rng.randf_range(1.5, 3.5)

		if _wander_dir != Vector3.ZERO:
			velocity.x = move_toward(velocity.x, _wander_dir.x * walk_speed, 800.0 * delta)
			velocity.z = move_toward(velocity.z, _wander_dir.z * walk_speed, 800.0 * delta)
			if _model_root != null:
				_model_root.rotation.y = lerp_angle(_model_root.rotation.y, atan2(_wander_dir.x, _wander_dir.z) + model_yaw_offset, 7.0 * delta)
			_play_loop(anim_walk)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 900.0 * delta)
			_play_loop(anim_idle)

	# Лёгкий авто-шаг на 1 воксель, чтобы мобы не застревали на кочках
	if is_on_floor() and Vector2(velocity.x, velocity.z).length_squared() > 100.0:
		var probe := Vector3(velocity.x, 0.0, velocity.z) * delta
		if test_move(global_transform, probe):
			var up_xf := global_transform.translated(Vector3(0.0, STEP_HEIGHT, 0.0))
			if not test_move(up_xf, probe):
				global_position.y += STEP_HEIGHT * 0.55

	move_and_slide()


func _perform_attack(player: Node3D) -> void:
	_attack_cd = attack_cooldown
	if _anim != null and _anim.has_animation(anim_attack):
		_anim.play(anim_attack, 0.08)
	if player != null and player.has_method("take_damage"):
		var kb := player.global_position - global_position
		kb.y = 0.0
		player.call("take_damage", attack_damage, kb.normalized())


func take_damage(amount: int, knockback_dir: Vector3 = Vector3.ZERO) -> void:
	if _dead:
		return
	hp = maxi(0, hp - maxi(1, amount))
	_aggro = true
	_hit_stun = 0.28
	_update_hp_visual()
	_apply_hit_flash()

	if knockback_dir.length_squared() > 0.001:
		var dir := knockback_dir
		dir.y = 0.0
		dir = dir.normalized()
		velocity.x = dir.x * 420.0
		velocity.z = dir.z * 420.0
		if is_on_floor():
			velocity.y = 260.0

	if hp <= 0:
		_die()
		return

	if _anim != null and not anim_hit.is_empty() and _anim.has_animation(anim_hit):
		_anim.play(anim_hit, 0.05)


func _die() -> void:
	_dead = true
	collision_layer = 0
	if _hp_bar_root != null:
		_hp_bar_root.visible = false
	_grant_drops_to_player()
	if _anim != null and _anim.has_animation(anim_death):
		_anim.play(anim_death, 0.1)
		var len := maxf(0.4, _anim.get_animation(anim_death).length)
		get_tree().create_timer(len + 0.35).timeout.connect(queue_free)
	else:
		get_tree().create_timer(0.35).timeout.connect(queue_free)


func _grant_drops_to_player() -> void:
	var player := _find_player()
	if player == null:
		return
	var hb := player.get_node_or_null("Hotbar")
	if hb == null or not hb.has_method("add_item"):
		return
	for d in drops:
		var chance := float(d.get("chance", 1.0))
		if _rng.randf() <= chance:
			var lo := int(d.get("min", 1))
			var hi := int(d.get("max", lo))
			var amt := _rng.randi_range(lo, hi) if hi > lo else lo
			if amt > 0:
				hb.call("add_item", StringName(d.get("id", &"")), amt)


func _apply_hit_flash() -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color(1.0, 0.35, 0.30)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(0.95, 0.25, 0.20)
		_flash_mat.emission_energy_multiplier = 0.7
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.material_override = _flash_mat
	_flash_timer = 0.14


func _clear_hit_flash() -> void:
	for i in _meshes.size():
		if is_instance_valid(_meshes[i]):
			_meshes[i].material_override = _orig_overrides[i] if i < _orig_overrides.size() else null


func _is_playing(name: String) -> bool:
	return _anim != null and _anim.is_playing() and _anim.current_animation == name


func _play_loop(name: String) -> void:
	if _anim == null or name.is_empty() or not _anim.has_animation(name):
		return
	if _is_playing(anim_attack) or (not anim_hit.is_empty() and _is_playing(anim_hit)):
		return
	if _anim.current_animation != name:
		_anim.play(name, 0.15)


func _find_player() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(&"player") as Node3D
