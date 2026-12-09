extends CharacterBody3D

# --- Движение и физика ---
const WALK_SPEED := 340.0        # Скорость обычной ходьбы персонажа (юнитов в секунду)
const RUN_SPEED := 620.0         # Скорость бега при зажатом Shift (юнитов в секунду)
const JUMP_VELOCITY := 820.0    # Начальный импульс прыжка вверх
const GRAVITY := 2600.0          # Сила гравитации, тянущая персонажа вниз в воздухе
const TURN_SMOOTH_WALK := 12.0   # Плавность дуги поворота при ходьбе
const TURN_SMOOTH_RUN := 8.5     # При беге радиус разворота шире (инерция)
const ACCELERATION := 2500.0     # Разгон
const FRICTION := 3000.0         # Торможение по инерции
const STEP_HEIGHT := 165.0       # Максимальная высота авто-шага (ступенька / склон)
const STEP_SLIDE_ITERATIONS := 4  # Итерации скольжения при проверке шага
const STEP_CAMERA_DECAY := 20.0   # Скорость сглаживания камеры после шага

# --- Камера в стиле Enshrouded ---
const MOUSE_SENSITIVITY := 0.003     # Чувствительность мыши
const MOUSE_SENSITIVITY_AIM := 0.0018 # В прицеле — точнее
const PITCH_MIN := -1.05             # Максимальный наклон вниз
const PITCH_MAX := 0.55              # Максимальный наклон вверх
const PITCH_DEFAULT := -0.2          # Стартовый наклон: камера чуть сверху

# Камера висит на "плече" и вращается вокруг головы (а не вокруг ног).
const CAM_PIVOT_HEIGHT := 120.0      # Уровень головы (центр тела = 0)
const CAM_SHOULDER_OFFSET := 85.0    # Смещение вправо — over-the-shoulder
const CAM_SHOULDER_AIM := 125.0      # В прицеле прижимаемся к плечу сильнее
const CAM_DISTANCE_DEFAULT := 480.0  # Дистанция по умолчанию
const CAM_DISTANCE_MIN := 220.0      # Ближний зум колесом
const CAM_DISTANCE_MAX := 900.0      # Дальний зум колесом
const CAM_DISTANCE_AIM := 330.0      # Дистанция в прицеле
const CAM_MIN_DISTANCE := 100.0      # Ближе не подтягиваем даже в стене
const CAM_RADIUS := 22.0             # Толщина "щупальца" камеры для коллизии
const CAM_ZOOM_STEP := 60.0          # Шаг зума колесом
const CAM_FOLLOW_SPEED := 16.0       # Плавность слежения пивота за телом
const CAM_SHRINK_SPEED := 45.0       # Быстро втягиваемся перед препятствием
const CAM_GROW_SPEED := 7.0          # Медленно выезжаем обратно
const CAM_SPRINT_DISTANCE := 40.0    # Небольшой отъезд при беге
const FOV_WALK := 70.0               # Обычный угол обзора
const FOV_RUN := 78.0                # Лёгкий эффект скорости при беге
const FOV_AIM := 55.0                # Сужение в прицеле
const FOV_SMOOTH := 8.0              # Плавность FOV
const AIM_SPEED := 240.0             # Скорость перемещения в прицеле
const TURN_SMOOTH_AIM := 18.0        # Поворот корпуса по камере в прицеле

# --- Взаимодействие и анимации ---
const RAY_LENGTH := 900.0       # Дальность луча взаимодействия от камеры
const ATTACK_SPEED := 2.0        # Множитель скорости проигрывания анимации удара
const DIG_SPEED := 3.0           # Множитель скорости копания лопатой (~1.6 сек за цикл)
const DIGGING_ANIM_PATH := "res://assets/character/digging_anim.glb"
const COMBAT_ANIMS_PATH := "res://assets/character/combat_anims.glb"
const COMBAT_HOLD_TIME := 0.28      # Удержание ЛКМ дольше — силовая атака
const COMBAT_ATTACK_SPEED := 1.35   # Множитель скорости анимаций ударов
const COMBAT_DRAW_SPEED := 1.5      # Доставание меча (анимация 1.53 с)
const COMBAT_SWORD_BACK_SCALE := 0.7
const AIR_ANIM_DELAY := 0.14        # Задержка до анимации падения, чтобы не дёргалось на стыках блоков
const COMBAT_LOOPED := ["combat_idle", "combat_run"]
const COMBAT_ATTACKS := [
	"combat_slash", "combat_slash_w", "combat_slash_d",
	"combat_jump_atk", "combat_hold_atk", "combat_draw",
]
# Рывок при атаке: [дистанция в юнитах, длительность в секундах]. Корневое движение Mixamo
# вырезано из анимаций, поэтому физический рывок делает тело (CharacterBody3D).
const COMBAT_LUNGES := {
	"combat_slash_w": [260.0, 0.5],
	"combat_slash_d": [230.0, 0.45],
	"combat_hold_atk": [320.0, 0.55],
	"combat_jump_atk": [400.0, 0.7],
}
const ANIM_PLAYBACK := {"Idle": 1.0, "Walking": 1.0, "Running": 1.22}

# --- Удар по дереву пустой рукой ---
const HAND_STICK_CHANCE := 0.1    # Шанс выбить палку за один удар рукой
const HAND_PUNCH_COOLDOWN := 0.45 # Пауза между ударами рукой

# --- Палка по камню ---
const STICK_PEBBLE_CHANCE := 0.1  # Шанс выбить камушек за удар палкой
const STICK_BREAK_CHANCE := 0.3   # Шанс, что палка сломается за удар
const STICK_HIT_COOLDOWN := 0.45  # Пауза между ударами палкой

# --- Воксели и предметы ---
# Типы совпадают с voxel_terrain.gd: 0 — воздух, дальше блоки.
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const WOOD := 4
const COAL := 5
const IRON := 6
const GOLD := 7
const DIAMOND := 8
const RUBY := 9
const EMERALD := 10
const SILVER := 11
const COPPER := 13

# Блоки из хотбара ставятся прямо в воксельный террейн (см. try_place),
# поэтому отдельных сцен блоков больше не нужно.

# Единый реестр предметов/инструментов.
const ItemDB := preload("res://src/core/item_db.gd")
const Loc := preload("res://src/core/loc.gd")
const CreativeInv := preload("res://src/player/creative_inv.gd")
const HeldItemRenderer := preload("res://src/player/held_item_renderer.gd")

@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer
@onready var camera_pivot: Node3D = $CameraPivot
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/RayCast3D
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var crosshair_dot: ColorRect = $CrosshairLayer/Dot
@onready var hotbar: CanvasLayer = $Hotbar
@onready var inventory: CanvasLayer = $Inventory
@onready var workbench_ui: CanvasLayer = $WorkbenchUI
@onready var sawmill_ui: CanvasLayer = $SawmillUI
@onready var grindstone_ui: CanvasLayer = $GrindstoneUI
@onready var chest_ui: CanvasLayer = $ChestUI
@onready var furnace_ui: CanvasLayer = $FurnaceUI
@onready var sword_assembly_ui: CanvasLayer = $SwordAssemblyUI
@onready var worlds_ui: CanvasLayer = $WorldsUI

var creative_inv: Node

# Множитель скорости — меняется командой /speed в чате.
var speed_multiplier := 1.0

var chop_cooldown := 0.0
var is_attacking := false
var target_yaw := PI
var target_zoom := CAM_DISTANCE_DEFAULT
var pitch := PITCH_DEFAULT
var current_distance := CAM_DISTANCE_DEFAULT
var is_aiming := false
# Вид от первого лица (V). В нём камера стоит в голове, а модель скрыта.
var first_person := false
# Дистанция третьего лица, к которой вернёмся после первого.
var _third_person_distance := CAM_DISTANCE_DEFAULT
# ПКМ держим, а не переключаем: прицел живёт, пока кнопка нажата.
var _rmb_held := false
# Вертикальный сдвиг при авто-шаге: тело поднимается сразу, а камера и
# модель плавно «догоняют» его (смещение в мировых единицах).
var _step_visual_offset := 0.0
var _model_base_position := Vector3.ZERO

# --- Постановка построек (верстак и т.п.) ---
const PLACE_MIN_PLAYER_DIST := 110.0 # Не ставим постройку в самого игрока
var _ghost: Node3D = null
var _ghost_item_id: StringName = &""
var _ghost_material: StandardMaterial3D = null
var _placement_result: Dictionary = {}
var _placement_shape := BoxShape3D.new()
var _placement_params := PhysicsShapeQueryParameters3D.new()
var _terrain_cache: Node3D = null
# Свой генератор для шанса палки: не зависит от других randf() в игре.
var _hand_rng := RandomNumberGenerator.new()

# Переиспользуемые объекты запроса для коллизии камеры (не создаём каждый кадр).
var _cam_probe_shape := SphereShape3D.new()
var _cam_probe_params := PhysicsShapeQueryParameters3D.new()

# --- Отображение активного предмета в руке (3-е и 1-е лицо) ---
const FP_BASE_POS := Vector3(17.0, -16.0, -27.0)
const FP_BASE_ROT_DEG := Vector3(14.0, -152.0, 8.0)
const FP_SCALE := 0.36
var _hand_attachment: BoneAttachment3D = null
var _hand_mount: Node3D = null
var _hand_default_basis := Basis.IDENTITY
var _skeleton: Skeleton3D = null
var _left_hand_bone := -1
var _fp_mount: Node3D = null
var _equipped_item_id: StringName = &"__uninitialized__"
var _equipped_item_meta: Dictionary = {}
var _fp_bob_phase := 0.0

# --- Боевой режим (оружейный слот [F]) ---
var combat_mode := false
var _sword_in_hand := false
var _back_attachment: BoneAttachment3D = null
var _back_mount: Node3D = null
var _lmb_down := false
var _lmb_hold_t := 0.0
var _lunge_dir := Vector3.ZERO
var _lunge_speed := 0.0
var _lunge_total := 0.0
var _lunge_time_left := 0.0
var _combat_state := ""
var _draw_token := 0
var _air_time := 0.0
var _is_moving_anim := false
var _swing_hit_targets: Array[Node] = []
var _swing_damage_mult := 1.0
var _swing_reach := 260.0

const MAX_HP := 100
var hp: int = MAX_HP
var _regen_delay := 0.0
var _regen_accum := 0.0
var _spawn_safe_pos := Vector3.ZERO
var _fp_equip_offset := 0.0
var _spear_thrust_timer := 0.0
const SPEAR_THRUST_DURATION := 0.36

func _ready() -> void:
	# Группа, по которой чат и другие системы находят игрока.
	add_to_group(&"player")
	floor_max_angle = deg_to_rad(58.0)
	_spawn_safe_pos = global_position
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.target_position = Vector3(0, 0, -RAY_LENGTH)
	_hand_rng.randomize()

	# Риг камеры: пивот на уровне головы. Сбрасываем масштаб 120, который
	# персонаж наследует от корня сцены, иначе все смещения камеры умножаются.
	camera_pivot.top_level = true
	camera_pivot.scale = Vector3.ONE
	camera_pivot.rotation = Vector3.ZERO
	camera_pivot.global_position = global_position + Vector3(0, CAM_PIVOT_HEIGHT, 0)

	_cam_probe_shape.radius = CAM_RADIUS
	_cam_probe_params.shape = _cam_probe_shape
	_cam_probe_params.collision_mask = 1
	_cam_probe_params.exclude = [get_rid()]

	pitch = PITCH_DEFAULT
	target_zoom = CAM_DISTANCE_DEFAULT
	current_distance = CAM_DISTANCE_DEFAULT
	camera.fov = FOV_WALK
	_apply_camera(CAM_SHOULDER_OFFSET)
	_model_base_position = model.position

	# Креатив-инвентарь (отдельный скрипт, легко убрать).
	creative_inv = CreativeInv.new()
	add_child(creative_inv)

	_setup_held_item_mounts()
	_setup_back_mount()
	if hotbar != null:
		if hotbar.has_signal("slot_selected"):
			hotbar.connect("slot_selected", func(_idx: int):
				if combat_mode:
					_exit_combat()
				_sync_held_item())
		if hotbar.has_signal("slot_changed"):
			hotbar.connect("slot_changed", func(_idx: int): _sync_held_item())
		if hotbar.has_signal("weapon_changed"):
			hotbar.connect("weapon_changed", _on_weapon_changed)
	_refresh_back_sword()
	_sync_held_item()

	for anim_name in ["Idle", "Walking", "Running"]:
		var a := anim.get_animation(anim_name)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR
	_load_digging_animation()
	_load_combat_animations()
	anim.play("Idle")
	anim.animation_finished.connect(_on_animation_finished)
	target_yaw = model.rotation.y

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Пока открыт чат, клавиши принадлежат полю ввода: не бежим, не прыгаем,
	# не целимся и не бьём, даже если игрок печатает W или пробел.
	var chat_open := _is_chat_open()
	# Прицел живёт, пока зажата ПКМ; открытый интерфейс его гасит.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_rmb_held = false
	is_aiming = _rmb_held \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and not _is_ui_open() \
		and not chat_open
	# В прицеле бег отключён: Shift не разгоняет и не включает анимацию бега.
	var running := Input.is_key_pressed(KEY_SHIFT) and not is_aiming and not chat_open

	# Заморозка движения, прыжка и поворотов, пока идёт анимация удара
	# или пока открыт чат. В боевом режиме во время атаки тело делает рывок.
	if combat_mode and _lmb_down and not is_attacking and not _is_ui_open():
		_lmb_hold_t += delta
		if _lmb_hold_t >= COMBAT_HOLD_TIME:
			_lmb_down = false
			_start_combat_attack("combat_hold_atk", 0.0)
	if combat_mode and _sword_in_hand and is_attacking:
		_process_sword_hit_window()
	if hp < MAX_HP:
		if _regen_delay > 0.0:
			_regen_delay -= delta
		else:
			_regen_accum += 4.0 * delta
			if _regen_accum >= 1.0:
				var heal := int(_regen_accum)
				_regen_accum -= float(heal)
				hp = mini(MAX_HP, hp + heal)
				if hotbar != null and hotbar.has_method("set_hp_display"):
					hotbar.call("set_hp_display", hp, MAX_HP)
	if is_attacking or chat_open:
		if _lunge_time_left > 0.0 and not chat_open:
			var k := _lunge_time_left / maxf(_lunge_total, 0.01)
			velocity.x = _lunge_dir.x * _lunge_speed * k
			velocity.z = _lunge_dir.z * _lunge_speed * k
			_lunge_time_left -= delta
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	else:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY

		var target_speed := (RUN_SPEED if running else WALK_SPEED) * speed_multiplier
		if is_aiming:
			target_speed = AIM_SPEED * speed_multiplier
		var direction := camera_pivot.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
		direction.y = 0.0
		direction = direction.normalized()

		var current_horizontal_speed := Vector2(velocity.x, velocity.z).length()

		if direction != Vector3.ZERO:
			target_yaw = atan2(direction.x, direction.z)

			if current_horizontal_speed < 50.0:
				model.rotation.y = target_yaw
			else:
				var angle_diff := absf(angle_difference(model.rotation.y, target_yaw))
				if running and angle_diff > PI * 0.75:
					velocity.x = move_toward(velocity.x, 0.0, FRICTION * 1.5 * delta)
					velocity.z = move_toward(velocity.z, 0.0, FRICTION * 1.5 * delta)

				var turn_smooth := TURN_SMOOTH_AIM if is_aiming else (TURN_SMOOTH_RUN if running else TURN_SMOOTH_WALK)
				model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_smooth * delta)

			var facing_dir := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
			var target_vel := facing_dir * target_speed

			velocity.x = move_toward(velocity.x, target_vel.x, ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, target_vel.z, ACCELERATION * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)

	var was_grounded := is_on_floor()
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var vertical_speed := velocity.y

	# Авто-шаг вверх (готовое решение на test_move, совместимое с Jolt).
	if not is_attacking:
		_stair_step_up(delta, horizontal)

	# Jolt корректнее отрабатывает ступеньки, если двигать горизонталь и
	# вертикаль отдельными вызовами move_and_slide.
	velocity = horizontal
	move_and_slide()
	horizontal = Vector3(velocity.x, 0.0, velocity.z)
	vertical_speed += velocity.y

	velocity = Vector3(0.0, vertical_speed, 0.0)
	move_and_slide()
	_stair_step_down(was_grounded)
	vertical_speed = velocity.y
	horizontal.x += velocity.x
	horizontal.z += velocity.z
	velocity = Vector3(horizontal.x, vertical_speed, horizontal.z)

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		_air_time = 0.0
	else:
		_air_time += delta
	# Гистерезис скорости движения, чтобы анимация не дёргалась у стены или при торможении.
	if _is_moving_anim:
		if horiz_speed < 20.0 or (input_dir.length_squared() < 0.01 and horiz_speed < 45.0):
			_is_moving_anim = false
	else:
		if horiz_speed > 55.0 and input_dir.length_squared() > 0.01:
			_is_moving_anim = true

	_update_camera(delta, running, horiz_speed)
	_update_animation(running)
	_sync_held_item()
	_update_two_handed_dig_grip()
	_update_held_viewmodel(delta, running, horiz_speed)

	# Прозрачный предпросмотр постройки в руке (верстак): зелёный — можно
	# ставить, красный — поверхность неровная или место занято.
	_update_placeable_preview()

	# Прицел: красный, только если текущим предметом реально можно
	# воздействовать на цель (правильный инструмент / блок в руке).
	var hovering_tree := false
	var hovering_terrain := false
	var hovering_structure := false
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var collider: Object = interaction_ray.get_collider()
		if collider != null:
			hovering_tree = collider.is_in_group("choppable_trees")
			hovering_terrain = collider.is_in_group("voxel_terrain")
			hovering_structure = collider.is_in_group("placed_structures")

	var active_id := _active_item_id()
	var can_act := false
	if hovering_structure:
		# Постройку можно забрать рукой или любым инструментом (если внутри нет вещей).
		var col: Object = interaction_ray.get_collider()
		can_act = col != null and col.has_method("get_pickup_item_id") \
			and (not col.has_method("is_empty") or bool(col.call("is_empty")))
	elif hovering_tree:
		# Дерево можно рубить топором или бить пустой рукой ради палки.
		can_act = active_id == &"" or (
			ItemDB.is_tool_item(active_id) and ItemDB.tool_chops_trees(active_id))
	elif hovering_terrain:
		if ItemDB.is_block_item(active_id):
			can_act = true
		elif ItemDB.is_placeable_item(active_id):
			can_act = bool(_placement_result.get("valid", false))
		elif ItemDB.is_tool_item(active_id):
			var hit_normal: Vector3 = interaction_ray.get_collision_normal()
			var hit_point: Vector3 = interaction_ray.get_collision_point()
			var voxel_type: int = interaction_ray.get_collider().get_voxel_type_at(hit_point, hit_normal)
			can_act = ItemDB.tool_can_mine_voxel(active_id, voxel_type)
	crosshair_dot.color = Color(1.0, 0.35, 0.35) if can_act else Color(1, 1, 1, 0.85)

	# Удержание ЛКМ: автоповтор для рубки дерева топором и для ударов рукой.
	# Копка террейна и постановка блоков — по одному нажатию (см. _input).
	chop_cooldown -= delta
	var lmb_held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if hovering_tree and lmb_held and not _is_ui_open() and chop_cooldown <= 0.0:
		var tool_id := _active_tool_id()
		if tool_id != &"" and ItemDB.tool_chops_trees(tool_id):
			_use_tool(tool_id)
			chop_cooldown = ItemDB.tool_cooldown_for(tool_id, _active_item_meta())
		elif _active_item_id() == &"":
			_punch_tree(interaction_ray.get_collider())
	elif hovering_terrain and lmb_held and not _is_ui_open() and chop_cooldown <= 0.0:
		var t_id := _active_tool_id()
		if t_id != &"":
			_use_tool(t_id)
			chop_cooldown = ItemDB.tool_cooldown_for(t_id, _active_item_meta())
		elif _active_item_id() == &"stick":
			var _hit_normal := interaction_ray.get_collision_normal()
			var _hit_point := interaction_ray.get_collision_point()
			var _voxel_type: int = interaction_ray.get_collider().get_voxel_type_at(_hit_point, _hit_normal)
			if _voxel_type == STONE:
				_hit_stone_with_stick(interaction_ray.get_collider())
	_spear_thrust_timer = maxf(0.0, _spear_thrust_timer - delta)

## Готовое решение шага вверх на test_move (адаптировано под Jolt).
## Проверяем траекторию «вверх → вперёд → вниз» и поднимаем тело по Y.
func _stair_step_up(delta: float, horizontal: Vector3) -> void:
	if not is_on_floor() or horizontal.length_squared() < 100.0:
		return

	var result := KinematicCollision3D.new()
	var sweep := global_transform

	# Впереди должно быть препятствие, иначе шаг не нужен.
	if not test_move(sweep, horizontal * delta, result, safe_margin):
		return

	var horizontal_remainder := result.get_remainder()

	# Поднимаемся вверх от места столкновения.
	sweep = sweep.translated(result.get_travel())
	var pre_sweep_y := sweep.origin.y
	sweep = _iterate_sweep(sweep, Vector3(0.0, STEP_HEIGHT, 0.0), result)

	var height_travelled := sweep.origin.y - pre_sweep_y
	if height_travelled <= 0.0:
		return

	# Двигаемся вперёд остатком горизонтального хода.
	sweep = _iterate_sweep(sweep, horizontal_remainder, result)

	# Опускаемся на поверхность ступеньки (не больше, чем поднялись).
	if not test_move(sweep, Vector3(0.0, -height_travelled, 0.0), result, safe_margin):
		return

	var floor_angle := result.get_normal().angle_to(Vector3.UP)
	if absf(floor_angle) > floor_max_angle:
		return

	sweep = sweep.translated(result.get_travel())
	var distance := sweep.origin.y - global_position.y
	global_position.y = sweep.origin.y
	# Тело поднялось сразу; камера и модель плавно «догонят» его.
	_step_visual_offset -= distance

## Скользящий свип по препятствиям (до STEP_SLIDE_ITERATIONS раз).
func _iterate_sweep(sweep: Transform3D, motion: Vector3, result: KinematicCollision3D) -> Transform3D:
	for i in STEP_SLIDE_ITERATIONS:
		var hit := test_move(sweep, motion, result, safe_margin)
		sweep = sweep.translated(result.get_travel())
		if not hit:
			break
		motion = motion.slide(result.get_normal())
	return sweep

## Плавный шаг вниз, чтобы не «висеть» в воздухе после схода со ступеньки.
func _stair_step_down(was_grounded: bool) -> void:
	if not was_grounded or velocity.y >= 0.0 or is_on_floor():
		return

	var result := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3(0.0, -STEP_HEIGHT, 0.0), result, safe_margin):
		return

	var previous_y := global_position.y
	global_transform = global_transform.translated(result.get_travel())
	apply_floor_snap()
	_step_visual_offset -= global_position.y - previous_y

func _update_camera(delta: float, running: bool, horiz_speed: float) -> void:
	# 1. Пивот мягко догоняет голову: камера плывёт за телом, а не приклеена.
	var desired_pivot := global_position + Vector3(0, CAM_PIVOT_HEIGHT, 0)
	var follow := clampf(CAM_FOLLOW_SPEED * delta, 0.0, 1.0)
	camera_pivot.global_position = camera_pivot.global_position.lerp(desired_pivot, follow)

	if first_person:
		_update_first_person_camera(delta, running, horiz_speed)
		return

	# 2. Целевая дистанция: зум колесом, прицел ближе, бег чуть дальше.
	var wanted := clampf(target_zoom, CAM_DISTANCE_MIN, CAM_DISTANCE_MAX)
	if is_aiming:
		wanted = minf(wanted, CAM_DISTANCE_AIM)
	elif running and horiz_speed > 100.0:
		wanted = minf(wanted + CAM_SPRINT_DISTANCE, CAM_DISTANCE_MAX)

	# 3. Коллизия: камера не проваливается в холм, деревья и землю.
	var arm := Basis(Vector3.RIGHT, pitch)
	var clear := _camera_clear_distance(arm, wanted)
	var desired := clampf(clear, CAM_MIN_DISTANCE, wanted)

	# 4. К препятствию втягиваемся быстро, обратно выезжаем плавно.
	var speed := CAM_SHRINK_SPEED if desired < current_distance else CAM_GROW_SPEED
	current_distance = lerpf(current_distance, desired, clampf(speed * delta, 0.0, 1.0))

	# 5. Ставим камеру на плечо и наклоняем по pitch.
	var shoulder := CAM_SHOULDER_AIM if is_aiming else CAM_SHOULDER_OFFSET
	_apply_camera(shoulder)

	# 5b. Плавно гасим вертикальный сдвиг после авто-шага: камера и модель
	# «догоняют» тело, не проваливаясь в блок (у тела масштаб 120).
	camera.position.y += _step_visual_offset
	var body_scale_y := global_transform.basis.get_scale().y
	if not is_zero_approx(body_scale_y):
		model.position.y = _model_base_position.y + _step_visual_offset / body_scale_y
	_step_visual_offset *= exp(-STEP_CAMERA_DECAY * delta)

	# 6. Если камера вжата в стену — прячем модель, чтобы она не закрывала обзор.
	model.visible = current_distance > 130.0

	# 7. FOV: бег расширяет, прицел сужает.
	var desired_fov := FOV_WALK
	if is_aiming:
		desired_fov = FOV_AIM
	elif running and horiz_speed > 100.0:
		desired_fov = FOV_RUN
	camera.fov = lerpf(camera.fov, desired_fov, clampf(FOV_SMOOTH * delta, 0.0, 1.0))

## Вид от первого лица: камера стоит в глазах, тело скрыто.
func _update_first_person_camera(delta: float, running: bool, horiz_speed: float) -> void:
	camera.position = Vector3.ZERO
	camera.rotation = Vector3(pitch, 0.0, 0.0)
	model.visible = false

	# Плавно гасим сдвиг после авто-шага, чтобы вид не дёргался.
	camera.position.y += _step_visual_offset
	_step_visual_offset *= exp(-STEP_CAMERA_DECAY * delta)

	# FOV: бег расширяет, прицел сужает.
	var desired_fov := FOV_WALK
	if is_aiming:
		desired_fov = FOV_AIM
	elif running and horiz_speed > 100.0:
		desired_fov = FOV_RUN
	camera.fov = lerpf(camera.fov, desired_fov, clampf(FOV_SMOOTH * delta, 0.0, 1.0))

## Переключает вид от первого лица и обратно, сохраняя зум третьего лица.
func _set_first_person(enabled: bool) -> void:
	if first_person == enabled:
		return
	first_person = enabled
	if first_person:
		_third_person_distance = current_distance
		model.visible = false
	else:
		current_distance = _third_person_distance
		model.visible = true
	_update_held_visibility()

func _apply_camera(shoulder: float) -> void:
	# Орбита вокруг пивота: камера смещена вправо и назад, смотрит параллельно
	# вектору "плечо — пивот", поэтому персонаж стоит слева от центра кадра.
	var arm := Basis(Vector3.RIGHT, pitch)
	camera.position = arm * Vector3(shoulder, 0.0, current_distance)
	camera.rotation = Vector3(pitch, 0.0, 0.0)

func _camera_clear_distance(arm: Basis, distance: float) -> float:
	# Sphere-cast от головы назад: если за спиной стена, возвращаем безопасную
	# дистанцию, чтобы камера не оказалась внутри геометрии.
	_cam_probe_params.transform = Transform3D(Basis.IDENTITY, camera_pivot.global_position)
	_cam_probe_params.motion = arm * Vector3(0.0, 0.0, distance)
	var result := get_world_3d().direct_space_state.cast_motion(_cam_probe_params)
	if result.size() == 2:
		return distance * result[0]
	return distance

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _is_ui_open():
			var sens := MOUSE_SENSITIVITY_AIM if is_aiming else MOUSE_SENSITIVITY
			camera_pivot.rotation.y -= event.relative.x * sens
			pitch = clampf(pitch - event.relative.y * sens, PITCH_MIN, PITCH_MAX)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# Открытый инвентарь забирает мышь себе: игровой ввод молчит.
		if _is_ui_open():
			_rmb_held = false
			_lmb_down = false
			return

		# Боевой режим: ЛКМ — удар мечом (клик) или силовая атака (удержание).
		if combat_mode and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				if mb.pressed:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				return
			if mb.pressed:
				if not is_attacking:
					_lmb_down = true
					_lmb_hold_t = 0.0
			elif _lmb_down:
				_lmb_down = false
				var side := 0.0
				var pick := _combat_pick_light_attack()
				if pick == "combat_slash_d":
					side = 1.0 if Input.is_action_pressed("move_right") else -1.0
				_start_combat_attack(pick, side)
			return

		if mb.button_index == MOUSE_BUTTON_RIGHT:
			# ПКМ по верстаку открывает его интерфейс, иначе — обычный прицел.
			if mb.pressed and _try_open_workbench():
				_rmb_held = false
				return
			# ПКМ по пилораме открывает её интерфейс.
			if mb.pressed and _try_open_sawmill():
				_rmb_held = false
				return
			# ПКМ по шлифовальному станку открывает его интерфейс.
			if mb.pressed and _try_open_grindstone():
				_rmb_held = false
				return
			# ПКМ по печи открывает окно плавки.
			if mb.pressed and _try_open_furnace():
				_rmb_held = false
				return
			# ПКМ по сундуку открывает окно хранилища.
			if mb.pressed and _try_open_chest():
				_rmb_held = false
				return
			# ПКМ с деревянной рукоятью меча в руке открывает окно выбора лезвия (сборка меча).
			if mb.pressed and _try_open_sword_assembly():
				_rmb_held = false
				return
			_rmb_held = mb.pressed
			return

		if not mb.pressed:
			return

		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					_handle_lmb()
			MOUSE_BUTTON_WHEEL_UP:
				# Зум только с Ctrl или в прицеле; обычное колесо — хотбар.
				if is_aiming or Input.is_key_pressed(KEY_CTRL):
					target_zoom = clampf(target_zoom - CAM_ZOOM_STEP, CAM_DISTANCE_MIN, CAM_DISTANCE_MAX)
			MOUSE_BUTTON_WHEEL_DOWN:
				if is_aiming or Input.is_key_pressed(KEY_CTRL):
					target_zoom = clampf(target_zoom + CAM_ZOOM_STEP, CAM_DISTANCE_MIN, CAM_DISTANCE_MAX)
		return

	if event.is_action_pressed("ui_cancel") and not _is_ui_open() \
			and not get_viewport().is_input_handled():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Alt — временно освобождает мышь для кликов по кнопкам интерфейса.
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.keycode == KEY_ALT:
			if key.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				if not _is_ui_open():
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif key.pressed and not key.echo and not _is_ui_open() and not _is_chat_open():
			# Ё (`) — открыть/закрыть планшет миров.
			if key.keycode == KEY_QUOTELEFT or key.physical_keycode == KEY_QUOTELEFT:
				if worlds_ui != null and worlds_ui.has_method("toggle"):
					worlds_ui.toggle()
				get_viewport().set_input_as_handled()
				return
			# F / 0 — включить или выключить боевой режим (оружие из слота [F]).
			if key.keycode == KEY_F or key.physical_keycode == KEY_F or key.keycode == KEY_0:
				_toggle_combat_mode()
				get_viewport().set_input_as_handled()
				return
			# Цифры 1–5 выходят из боя (слот переключает сам хотбар).
			if combat_mode and key.keycode >= KEY_1 and key.keycode <= KEY_5:
				_exit_combat()
			# K — тестовый инвентарь (креатив): все предметы из игры.
			if key.keycode == KEY_K or key.physical_keycode == KEY_K:
				if creative_inv != null and creative_inv.has_method("toggle"):
					creative_inv.toggle()
				get_viewport().set_input_as_handled()
				return
			# V — вид от первого лица и обратно. Физическая клавиша —
			# чтобы работало и на нелатинской раскладке.
			if key.keycode == KEY_V or key.physical_keycode == KEY_V:
				_set_first_person(not first_person)

func _update_animation(running: bool) -> void:
	if combat_mode:
		_update_combat_animation(running)
		return
	_combat_state = ""
	if is_attacking:
		anim.speed_scale = 1.0
		return
	var target := "Idle"
	if _is_moving_anim:
		target = "Running" if running else "Walking"
	var pb_speed: float = ANIM_PLAYBACK[target]
	if is_aiming and _is_moving_anim:
		pb_speed = 0.72
	if anim.current_animation != target:
		anim.play(target, 0.15, pb_speed)
	else:
		anim.speed_scale = pb_speed

func _play_attack(speed_mult: float = 1.0) -> void:
	is_attacking = true
	anim.speed_scale = 1.0
	anim.play("Attack", 0.1, ATTACK_SPEED * speed_mult)

func _play_dig(speed_mult: float = 1.0) -> void:
	if anim != null and anim.has_animation("Digging"):
		is_attacking = true
		anim.speed_scale = 1.0
		anim.play("Digging", 0.12, DIG_SPEED * speed_mult)
	else:
		_play_attack(speed_mult)

func _play_spear_thrust(speed_mult: float = 1.0) -> void:
	_spear_thrust_timer = SPEAR_THRUST_DURATION / clampf(speed_mult, 0.7, 2.0)
	if anim != null and anim.has_animation("combat_attack_step"):
		is_attacking = true
		anim.speed_scale = 1.0
		anim.play("combat_attack_step", 0.08, 1.4 * speed_mult)
	else:
		_play_attack(speed_mult)

func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Attack" or anim_name == "Digging":
		is_attacking = false
	elif String(anim_name) in COMBAT_ATTACKS:
		is_attacking = false
		_lunge_time_left = 0.0
		_combat_state = ""

## Использовать инструмент по цели под прицелом.
## Инструмент сам решает, что ему доступно: деревья (chops_trees) и/или
## конкретные типы вокселей (voxel_types). Всё описано в item_db.gd.
func _use_tool(tool_id: StringName) -> void:
	# Не даём прервать текущую анимацию удара новым кликом.
	if is_attacking or _is_ui_open():
		return
	if not ItemDB.is_tool_item(tool_id):
		return

	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return
	var target = interaction_ray.get_collider()
	if target == null:
		return
	var hit_point: Vector3 = interaction_ray.get_collision_point()

	var base_cd := ItemDB.tool_cooldown(tool_id)
	var actual_cd := ItemDB.tool_cooldown_for(tool_id, _active_item_meta())
	var swing_mult := clampf(base_cd / maxf(0.12, actual_cd), 0.65, 2.15)

	# Деревья: только инструмент с флагом chops_trees (топор).
	if target.is_in_group("choppable_trees"):
		if not ItemDB.tool_chops_trees(tool_id):
			return
		_face_point(hit_point)
		target.take_damage(ItemDB.tool_power(tool_id))
		if tool_id == &"stone_spear":
			_play_spear_thrust(swing_mult)
		else:
			_play_attack(swing_mult)
		_consume_tool_durability()
		return

	# Воксельный террейн: только разрешённые типы блоков.
	if target.is_in_group("voxel_terrain"):
		var hit_normal: Vector3 = interaction_ray.get_collision_normal()
		var voxel_type: int = target.get_voxel_type_at(hit_point, hit_normal)
		if voxel_type == AIR:
			return
		# Топор может рубить блоки дерева в террейне, даже если они не в
		# voxel_types инструмента (у топора voxel_types = []).
		var can_mine := ItemDB.tool_can_mine_voxel(tool_id, voxel_type)
		if not can_mine and ItemDB.tool_chops_trees(tool_id) and voxel_type == WOOD:
			can_mine = true
		if not can_mine:
			return
		_face_point(hit_point)
		var allowed := ItemDB.tool_voxel_types(tool_id)
		if ItemDB.tool_chops_trees(tool_id) and voxel_type == WOOD:
			allowed = [WOOD]
		var dig_r := ItemDB.tool_dig_radius(tool_id)
		target.dig_at(hit_point, hit_normal, allowed, dig_r)
		if tool_id == &"shovel":
			_play_dig(swing_mult)
		elif tool_id == &"stone_spear":
			_play_spear_thrust(swing_mult)
		else:
			_play_attack(swing_mult)
		_consume_tool_durability()

## Ставит блок заданного типа к грани, в которую смотрит игрок.
## Блок добавляется прямо в воксельный террейн, поэтому сглаживается
## Surface Nets так же, как обычная земля (никаких отдельных кубов).
## Возвращает true, если блок действительно появился (тогда предмет тратится).
func try_place(block_type: int) -> bool:
	if is_attacking or _is_ui_open():
		return false

	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null:
		return false
	# Ставить можно только в воксельный террейн (не в дерево/персонажа).
	if not target.is_in_group("voxel_terrain"):
		return false

	var hit_point: Vector3 = interaction_ray.get_collision_point()
	var hit_normal: Vector3 = interaction_ray.get_collision_normal()
	# Не разрешаем строить блок прямо внутри себя.
	if (hit_point + hit_normal * 18.0).distance_to(global_position) < 170.0:
		return false

	_face_point(hit_point)
	# Воксель встраивается в общий меш террейна и сглаживается вместе с ним.
	return target.place_at(hit_point, hit_normal, block_type)

# ---------------------------------------------------------------------------
# ЛКМ: универсальное действие — блок ставим, инструментом добываем
# ---------------------------------------------------------------------------

## Рука пустая — бьём дерево (шанс палки). Блок в руке — ставим. Инструмент — применяем.
func _handle_lmb() -> void:
	if _is_ui_open():
		return
	# Постройку (верстак) забираем до логики инструментов: сработает и с
	# пустой рукой, и с любым инструментом.
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		if target != null and target.is_in_group("placed_structures"):
			_pickup_structure(target)
			return
		# Пустой рукой можно ударить дерево и с шансом выбить палку.
		if target != null and target.is_in_group("choppable_trees") \
				and _active_item_id() == &"":
			_punch_tree(target)
			return
		# Падкой можно бить камень (шанс камушка, шанс поломки палки).
		if target != null and target.is_in_group("voxel_terrain") \
				and _active_item_id() == &"stick":
			var _hit_normal := interaction_ray.get_collision_normal()
			var _hit_point := interaction_ray.get_collision_point()
			var _voxel_type: int = target.get_voxel_type_at(_hit_point, _hit_normal)
			if _voxel_type == STONE:
				_hit_stone_with_stick(target)
				return
	var item_id := _active_item_id()
	if item_id == &"":
		return # без инструмента/блока ломать нечем
	if ItemDB.is_block_item(item_id):
		if try_place(ItemDB.block_type(item_id)):
			_consume_selected_item()
		return
	if ItemDB.is_placeable_item(item_id):
		if _try_place_placeable(item_id):
			_consume_selected_item()
		return
	if ItemDB.is_tool_item(item_id):
		if chop_cooldown <= 0.0:
			_use_tool(item_id)
			chop_cooldown = ItemDB.tool_cooldown_for(item_id, _active_item_meta())
		return
	# Предмет со своим скриптом (items/item_behavior.gd).
	var behavior := ItemDB.behavior(item_id)
	if behavior != null and behavior.has_method("on_use"):
		behavior.call("on_use", self, item_id)

## Удар по дереву пустой рукой. Дерево не ломается — только трясётся,
## а с шансом HAND_STICK_CHANCE из него падает палка прямо в инвентарь.
func _punch_tree(target: Object) -> bool:
	if target == null or not (target is Node):
		return false
	var node := target as Node
	if not node.is_in_group("choppable_trees"):
		return false
	if is_attacking or _is_ui_open() or chop_cooldown > 0.0:
		return false

	_face_point(interaction_ray.get_collision_point())
	_play_attack()
	chop_cooldown = HAND_PUNCH_COOLDOWN

	if _hand_rng.randf() < HAND_STICK_CHANCE:
		if hotbar != null and hotbar.has_method("add_item"):
			hotbar.add_item(&"stick", 1)
	return true

## Удар палкой по камню. С шансом STICK_PEBBLE_CHANCE выбивает камушек,
## с шансом STICK_BREAK_CHANCE палка ломается и исчезает из хотбара.
func _hit_stone_with_stick(target: Object) -> bool:
	if target == null or not (target is Node):
		return false
	if is_attacking or _is_ui_open() or chop_cooldown > 0.0:
		return false

	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var hit_normal := interaction_ray.get_collision_normal()
	var hit_point := interaction_ray.get_collision_point()
	var voxel_type: int = target.get_voxel_type_at(hit_point, hit_normal)
	if voxel_type != STONE:
		return false

	_face_point(hit_point)
	_play_attack()
	chop_cooldown = STICK_HIT_COOLDOWN

	# Шанс выбить камушек.
	if _hand_rng.randf() < STICK_PEBBLE_CHANCE:
		if hotbar != null and hotbar.has_method("add_item"):
			hotbar.add_item(&"pebble", 1)

	# Шанс поломки палки.
	if _hand_rng.randf() < STICK_BREAK_CHANCE:
		_consume_selected_item()

	return true

## Забирает установленную постройку обратно в инвентарь.
## Сначала выдаёт предмет и только потом удаляет объект: если инвентарь полон,
## верстак остаётся стоять.
func _pickup_structure(target: Object) -> bool:
	if target == null or not (target is Node):
		return false
	var node := target as Node
	if not node.is_in_group("placed_structures"):
		return false
	# Сундук с вещами не разбираем, чтобы не потерять содержимое.
	if node.has_method("is_empty") and not bool(node.call("is_empty")):
		return false
	if not node.has_method("get_pickup_item_id"):
		return false
	var item_id := StringName(node.call("get_pickup_item_id"))
	if item_id == &"" or not ItemDB.has(item_id):
		return false
	if hotbar == null or not hotbar.has_method("add_item"):
		return false
	if not hotbar.add_item(item_id, 1):
		return false

	var point: Vector3 = global_position
	if target is Node3D:
		point = (target as Node3D).global_position
	if interaction_ray != null and interaction_ray.is_colliding():
		point = interaction_ray.get_collision_point()
	_face_point(point)
	_play_attack()

	# Убираем из группы и отключаем коллизию сразу, чтобы повторный клик
	# в том же кадре не выдал второй предмет.
	node.remove_from_group("placed_structures")
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	node.queue_free()
	return true

## ПКМ по верстаку открывает интерфейс крафта. Возвращает true, если открыли.
func _try_open_workbench() -> bool:
	if workbench_ui == null or not workbench_ui.has_method("open"):
		return false
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("placed_structures"):
		return false
	if not target.has_method("get_station_id"):
		return false
	if StringName(target.call("get_station_id")) != &"workbench":
		return false
	workbench_ui.open()
	return true

## ПКМ по пилораме открывает интерфейс переработки бревен. Возвращает true, если открыли.
func _try_open_sawmill() -> bool:
	if sawmill_ui == null or not sawmill_ui.has_method("open"):
		return false
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("placed_structures"):
		return false
	if not target.has_method("get_station_id"):
		return false
	if StringName(target.call("get_station_id")) != &"sawmill":
		return false
	sawmill_ui.open()
	return true

## ПКМ по шлифовальному станку открывает интерфейс переработки камушков. Возвращает true, если открыли.
func _try_open_grindstone() -> bool:
	if grindstone_ui == null or not grindstone_ui.has_method("open"):
		return false
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("placed_structures"):
		return false
	if not target.has_method("get_station_id"):
		return false
	if StringName(target.call("get_station_id")) != &"grindstone":
		return false
	grindstone_ui.open(target)
	return true

## ПКМ по сундуку открывает окно хранилища. Возвращает true, если открыли.
func _try_open_chest() -> bool:
	if chest_ui == null or not chest_ui.has_method("open"):
		return false
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("placed_structures"):
		return false
	if not target.has_method("get_slot_count"):
		return false
	chest_ui.open(target)
	return true

## ПКМ по печи открывает окно плавки. Возвращает true, если открыли.
func _try_open_furnace() -> bool:
	if furnace_ui == null or not furnace_ui.has_method("open"):
		return false
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("placed_structures"):
		return false
	if not target.has_method("get_slot_count"):
		return false
	if not target.has_method("get_fuel_ratio"):
		return false
	furnace_ui.open(target)
	return true

## ПКМ с деревянной рукоятью меча или инструмента в руке открывает окно сборки.
func _try_open_sword_assembly() -> bool:
	var aid := _active_item_id()
	if aid != &"sword_hilt" and aid != &"tool_handle":
		return false
	if sword_assembly_ui == null or not sword_assembly_ui.has_method("open"):
		return false
	sword_assembly_ui.open("tool" if aid == &"tool_handle" else "sword")
	return true


## Тратит 1 единицу прочности активного инструмента (если у него задан max_durability).
func _consume_tool_durability() -> void:
	if creative_inv != null and creative_inv.has_method("is_active") and creative_inv.is_active():
		return
	if hotbar == null or not hotbar.has_method("get_item"):
		return
	var idx: int = hotbar.get_selected()
	var item: Dictionary = hotbar.get_item(idx)
	var item_id := StringName(item.get("id", &""))
	if item_id == &"" or not ItemDB.has_durability(item_id):
		return
	var meta: Dictionary = item.get("meta", {}) if item.get("meta") is Dictionary else {}
	meta = ItemDB.init_durability_meta(item_id, meta)
	var cur := int(meta.get("durability", 1)) - 1
	if cur <= 0:
		hotbar.clear_item(idx)
		print(Loc.t("hints.item_broke", {"item": ItemDB.display_name(item_id)}))
	else:
		meta["durability"] = cur
		hotbar.set_item(idx, item_id, int(item.get("count", 1)), meta)


## Тратит 1 единицу прочности оружия в слоте [F] при попадании по мобу.
func _consume_weapon_durability() -> void:
	if creative_inv != null and creative_inv.has_method("is_active") and creative_inv.is_active():
		return
	if hotbar == null or not hotbar.has_method("get_weapon_item"):
		return
	var w: Dictionary = hotbar.get_weapon_item()
	var wid := StringName(w.get("id", &""))
	if wid == &"" or not ItemDB.has_durability(wid):
		return
	var meta: Dictionary = w.get("meta", {}) if w.get("meta") is Dictionary else {}
	meta = ItemDB.init_durability_meta(wid, meta)
	var cur := int(meta.get("durability", 1)) - 1
	if cur <= 0:
		hotbar.clear_weapon_item()
		_exit_combat()
		print(Loc.t("hints.item_broke", {"item": ItemDB.display_name(wid)}))
	else:
		meta["durability"] = cur
		hotbar.set_weapon_item(wid, 1, meta)

## id предмета в активном слоте хотбара (пустая строка, если слот пуст). В боевом режиме всегда пусто:
## инструменты и постановка блоков в бою отключены.
func _active_item_id() -> StringName:
	if combat_mode:
		return &""
	if hotbar == null or not hotbar.has_method("get_item"):
		return &""
	var item: Dictionary = hotbar.get_item(hotbar.get_selected())
	if int(item.get("count", 0)) <= 0:
		return &""
	return StringName(item.get("id", &""))

func _active_item_meta() -> Dictionary:
	if combat_mode:
		return {}
	if hotbar == null or not hotbar.has_method("get_item"):
		return {}
	var item: Dictionary = hotbar.get_item(hotbar.get_selected())
	if int(item.get("count", 0)) <= 0:
		return {}
	var m = item.get("meta", {})
	return (m as Dictionary).duplicate(true) if m is Dictionary else {}

## id инструмента в активном слоте (пустая строка, если там не инструмент).
func _active_tool_id() -> StringName:
	var item_id := _active_item_id()
	if item_id != &"" and ItemDB.is_tool_item(item_id):
		return item_id
	return &""

## Тратит один предмет из активного слота после успешной постановки.
func _consume_selected_item() -> void:
	if creative_inv != null and creative_inv.has_method("is_active") and creative_inv.is_active():
		return
	if hotbar == null:
		return
	var index: int = hotbar.get_selected()
	var item: Dictionary = hotbar.get_item(index)
	var left := int(item.get("count", 0)) - 1
	if left <= 0:
		hotbar.clear_item(index)
	else:
		hotbar.set_item(index, StringName(item.get("id", &"")), left)


# ---------------------------------------------------------------------------
# Отображение предмета в правой руке (3-е лицо) и перед камерой (1-е лицо)
# ---------------------------------------------------------------------------

func _load_digging_animation() -> void:
	if anim == null or anim.has_animation("Digging"):
		return
	if not ResourceLoader.exists(DIGGING_ANIM_PATH):
		return
	var packed := ResourceLoader.load(DIGGING_ANIM_PATH) as PackedScene
	if packed == null:
		return
	var temp := packed.instantiate()
	if temp == null:
		return
	var src_ap := temp.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if src_ap != null:
		for aname in src_ap.get_animation_list():
			if aname == "RESET":
				continue
			var src_anim := src_ap.get_animation(aname)
			if src_anim != null:
				var copy := src_anim.duplicate() as Animation
				copy.loop_mode = Animation.LOOP_NONE
				var lib := anim.get_animation_library("")
				if lib != null and not lib.has_animation(&"Digging"):
					lib.add_animation(&"Digging", copy)
				break
	temp.free()


# ---------------------------------------------------------------------------
# Боевой режим: оружие на спине, доставание меча, атаки
# ---------------------------------------------------------------------------

func _load_combat_animations() -> void:
	if anim == null or not ResourceLoader.exists(COMBAT_ANIMS_PATH):
		return
	var packed := ResourceLoader.load(COMBAT_ANIMS_PATH) as PackedScene
	if packed == null:
		return
	var temp := packed.instantiate()
	if temp == null:
		return
	var src_ap := temp.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lib := anim.get_animation_library("")
	if src_ap != null and lib != null:
		for aname in src_ap.get_animation_list():
			if not String(aname).begins_with("combat_") or lib.has_animation(aname):
				continue
			var copy := src_ap.get_animation(aname).duplicate() as Animation
			copy.loop_mode = Animation.LOOP_LINEAR if String(aname) in COMBAT_LOOPED else Animation.LOOP_NONE
			lib.add_animation(aname, copy)
	temp.free()


## Меч в ножнах на спине: рукоять у низа спины слева, клинок находит наскось через правое плечо.
func _setup_back_mount() -> void:
	if _skeleton == null:
		return
	var bone_idx := _skeleton.find_bone("mixamorig_Spine2")
	if bone_idx < 0:
		return
	_back_attachment = BoneAttachment3D.new()
	_back_attachment.name = "BackAttachment"
	_back_attachment.bone_name = "mixamorig_Spine2"
	_skeleton.add_child(_back_attachment)

	# Пространство скелета рига: вверх = -Z, вперёд = +Y, левая сторона персонажа = +X.
	var rest := _skeleton.get_bone_global_rest(bone_idx)
	var flat_normal := Vector3(0.0, -1.0, 0.0)                     # плоскость клинка — наружу от спины
	var blade_dir := Vector3(-0.5, 0.0, -0.85).normalized()        # вверх и к правому плечу
	var edge_dir := flat_normal.cross(blade_dir).normalized()
	var sk_basis := Basis(flat_normal, blade_dir, edge_dir)
	var sk_offset := Vector3(40.0, -145.0, 90.0)                    # вынесен на спину, чтобы не врезался в тело
	var bone_world_scale := maxf(0.001, _back_attachment.global_transform.basis.get_scale().x)

	_back_mount = Node3D.new()
	_back_mount.name = "BackMount"
	_back_mount.position = rest.basis.inverse() * sk_offset
	_back_mount.basis = (rest.basis.inverse() * sk_basis).scaled(Vector3.ONE * (COMBAT_SWORD_BACK_SCALE / bone_world_scale))
	_back_attachment.add_child(_back_mount)


## Пересобирает меч на спине (со своими сколами по качеству). В руке — на спине ничего нет.
func _refresh_back_sword() -> void:
	if _back_mount == null:
		return
	for child in _back_mount.get_children():
		_back_mount.remove_child(child)
		child.queue_free()
	if hotbar == null or not hotbar.has_method("has_weapon") or not hotbar.has_weapon():
		return
	if combat_mode and _sword_in_hand:
		return
	var w: Dictionary = hotbar.get_weapon_item()
	var wm: Dictionary = w.get("meta", {}) if w.get("meta") is Dictionary else {}
	var node := HeldItemRenderer.build_held_node(StringName(w.get("id", &"")), false, wm)
	if node != null:
		_back_mount.add_child(node)


func _on_weapon_changed() -> void:
	if combat_mode and (hotbar == null or not hotbar.has_weapon()):
		_exit_combat()
	_refresh_back_sword()
	_sync_held_item()


func _toggle_combat_mode() -> void:
	if combat_mode:
		_exit_combat()
	else:
		_enter_combat()


func _enter_combat() -> void:
	if hotbar == null or not hotbar.has_method("has_weapon") or not hotbar.has_weapon():
		return
	if _is_ui_open() or is_attacking:
		return
	combat_mode = true
	_sword_in_hand = false
	_lmb_down = false
	_rmb_held = false
	_combat_state = "attack"
	_hide_placement_preview()
	hotbar.set_combat_mode(true)
	is_attacking = true
	anim.speed_scale = 1.0
	if anim.has_animation("combat_draw"):
		anim.play("combat_draw", 0.1, COMBAT_DRAW_SPEED)
		_draw_token += 1
		var token := _draw_token
		# Меч переходит со спины в руку примерно на 40% анимации доставания.
		get_tree().create_timer(0.4 / COMBAT_DRAW_SPEED * 1.5).timeout.connect(func():
			if combat_mode and token == _draw_token:
				_sword_in_hand = true
				_refresh_back_sword()
				_sync_held_item())
	else:
		is_attacking = false
		_sword_in_hand = true
		_refresh_back_sword()
	_sync_held_item()


func _exit_combat() -> void:
	if not combat_mode:
		return
	combat_mode = false
	_sword_in_hand = false
	_draw_token += 1
	_lmb_down = false
	_lunge_time_left = 0.0
	_combat_state = ""
	is_attacking = false
	if hotbar != null and hotbar.has_method("set_combat_mode"):
		hotbar.set_combat_mode(false)
	_refresh_back_sword()
	_sync_held_item()
	if anim != null:
		anim.speed_scale = 1.0
		anim.play("Idle", 0.15)


## Выбор обычного (не силового) удара по модификаторам.
func _combat_pick_light_attack() -> String:
	if not is_on_floor() or Input.is_action_pressed("jump"):
		return "combat_jump_atk"
	if Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
		return "combat_slash_d"
	if Input.is_action_pressed("move_forward"):
		return "combat_slash_w"
	return "combat_slash"


## Запускает атаку мечом. `side` (-1 влево, +1 вправо) нужен для диагонального удара.
func _start_combat_attack(attack_name: String, side: float) -> void:
	if not combat_mode or not _sword_in_hand or is_attacking or not anim.has_animation(attack_name):
		return
	# Разворачиваемся к точке прицела (куда смотрит камера).
	var fwd := -camera_pivot.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()
		target_yaw = atan2(fwd.x, fwd.z)
		model.rotation.y = target_yaw
	var facing := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
	var right := Vector3(-facing.z, 0.0, facing.x)

	_lunge_time_left = 0.0
	if COMBAT_LUNGES.has(attack_name):
		var spec: Array = COMBAT_LUNGES[attack_name]
		var dist := float(spec[0])
		var dur := float(spec[1])
		var dir := facing
		if attack_name == "combat_slash_d":
			dir = (facing * 0.55 + right * (0.85 * (side if side != 0.0 else 1.0))).normalized()
		_lunge_dir = dir
		_lunge_total = dur
		_lunge_time_left = dur
		_lunge_speed = 2.0 * dist / dur * speed_multiplier
	if attack_name == "combat_jump_atk" and is_on_floor():
		velocity.y = JUMP_VELOCITY * 0.9

	is_attacking = true
	_combat_state = "attack"
	_swing_hit_targets.clear()
	match attack_name:
		"combat_jump_atk":
			_swing_damage_mult = 1.80 # Самый сложный удар (прыжок с разбега)
			_swing_reach = 310.0
		"combat_hold_atk":
			_swing_damage_mult = 1.50 # Силовой выпад с удержанием ЛКМ
			_swing_reach = 305.0
		"combat_slash_d":
			_swing_damage_mult = 1.30 # Удар с разворотом/уходом (A/D + ЛКМ)
			_swing_reach = 280.0
		"combat_slash_w":
			_swing_damage_mult = 1.20 # Шаг-выпад вперёд (W + ЛКМ)
			_swing_reach = 275.0
		_:
			_swing_damage_mult = 1.00 # Стандартный удар
			_swing_reach = 255.0
	anim.speed_scale = 1.0
	anim.play(attack_name, 0.08, COMBAT_ATTACK_SPEED)


func _process_sword_hit_window() -> void:
	if anim == null or anim.current_animation == "combat_draw":
		return
	var len := maxf(0.01, anim.current_animation_length)
	var t := anim.current_animation_position / len
	if t < 0.22 or t > 0.72:
		return
	if hotbar == null or not hotbar.has_method("get_weapon_item"):
		return
	var w: Dictionary = hotbar.call("get_weapon_item")
	var wid := StringName(w.get("id", &""))
	if wid == &"":
		return
	var wmeta: Dictionary = w.get("meta", {}) if w.get("meta") is Dictionary else {}
	var dmg := maxi(1, int(round(float(ItemDB.weapon_damage(wid, wmeta)) * _swing_damage_mult)))
	var facing := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y)).normalized()

	for node in get_tree().get_nodes_in_group(&"mobs"):
		if not (node is Node3D) or node in _swing_hit_targets:
			continue
		var mob := node as Node3D
		var delta_pos := mob.global_position - global_position
		if absf(delta_pos.y) > 210.0:
			continue
		var flat := Vector3(delta_pos.x, 0.0, delta_pos.z)
		var dist := flat.length()
		if dist > _swing_reach:
			continue
		if dist > 110.0 and flat.normalized().dot(facing) < -0.15:
			continue
		_swing_hit_targets.append(mob)
		if mob.has_method("take_damage"):
			var kb := flat.normalized() if dist > 1.0 else facing
			mob.call("take_damage", dmg, kb)
		_consume_weapon_durability()


func take_damage(amount: int, knockback_dir: Vector3 = Vector3.ZERO) -> void:
	hp = maxi(0, hp - maxi(1, amount))
	_regen_delay = 4.5
	_regen_accum = 0.0
	if hotbar != null and hotbar.has_method("set_hp_display"):
		hotbar.call("set_hp_display", hp, MAX_HP)
	if knockback_dir.length_squared() > 0.001:
		var dir := knockback_dir
		dir.y = 0.0
		dir = dir.normalized()
		velocity.x += dir.x * 320.0
		velocity.z += dir.z * 320.0
	if hp <= 0:
		hp = MAX_HP
		if hotbar != null and hotbar.has_method("set_hp_display"):
			hotbar.call("set_hp_display", hp, MAX_HP)
		global_position = _spawn_safe_pos
		velocity = Vector3.ZERO


func _update_combat_animation(running: bool) -> void:
	if is_attacking:
		anim.speed_scale = 1.0
		return
	var state := "combat_idle"
	if _air_time >= AIR_ANIM_DELAY or (not is_on_floor() and velocity.y > 180.0):
		state = "combat_jump"
	elif _is_moving_anim:
		state = "combat_run"
	var pb_speed := 1.0
	if state == "combat_run":
		if is_aiming:
			pb_speed = 0.68
		elif running:
			pb_speed = 1.25
		else:
			pb_speed = 0.88
	if state == _combat_state and (anim.is_playing() or not (state in COMBAT_LOOPED)):
		anim.speed_scale = pb_speed
		return
	_combat_state = state
	if anim.has_animation(state):
		anim.play(state, 0.15, pb_speed)


func _setup_held_item_mounts() -> void:
	# 1. Крепление от 3-го лица на кость правой кисти Mixamo.
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	_skeleton = sk
	if sk != null:
		_left_hand_bone = sk.find_bone("mixamorig_LeftHand")
	if sk != null and sk.find_bone("mixamorig_RightHand") >= 0:
		_hand_attachment = BoneAttachment3D.new()
		_hand_attachment.name = "RightHandAttachment"
		_hand_attachment.bone_name = "mixamorig_RightHand"
		sk.add_child(_hand_attachment)

		_hand_mount = Node3D.new()
		_hand_mount.name = "HandMount"
		# Центр сжатой ладони в локальных координатах mixamorig_RightHand.
		_hand_mount.position = Vector3(3.0, 44.0, 10.5)
		# Ось рукояти (+Y предмета) -> вдоль большого/указательного пальца (+X кисти),
		# ударная кромка (+Z предмета) -> вперёд от костяшек (+Y кисти).
		var rot_basis := Basis(
			Vector3(0.0, 0.0, 1.0),
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 1.0, 0.0)
		) * Basis(Vector3.RIGHT, deg_to_rad(-18.0))
		var bone_world_scale := maxf(0.001, _hand_attachment.global_transform.basis.get_scale().x)
		_hand_default_basis = rot_basis.scaled(Vector3.ONE * (1.0 / bone_world_scale))
		_hand_mount.basis = _hand_default_basis
		_hand_attachment.add_child(_hand_mount)

	# 2. Крепление от 1-го лица (viewmodel на Camera3D).
	if camera != null:
		_fp_mount = Node3D.new()
		_fp_mount.name = "FirstPersonHeldMount"
		_fp_mount.position = FP_BASE_POS
		_fp_mount.rotation_degrees = FP_BASE_ROT_DEG
		_fp_mount.scale = Vector3.ONE * FP_SCALE
		_fp_mount.visible = false
		camera.add_child(_fp_mount)


func _sync_held_item() -> void:
	var item_id := _active_item_id()
	var item_meta := _active_item_meta()
	if combat_mode:
		item_id = &""
		item_meta = {}
		if _sword_in_hand and hotbar != null and hotbar.has_method("get_weapon_item"):
			var w: Dictionary = hotbar.get_weapon_item()
			item_id = StringName(w.get("id", &""))
			item_meta = w.get("meta", {}) if w.get("meta") is Dictionary else {}
	if item_id == _equipped_item_id and item_meta == _equipped_item_meta:
		_update_held_visibility()
		return
	_equipped_item_id = item_id
	_equipped_item_meta = item_meta.duplicate(true)
	_fp_equip_offset = -9.0

	if _hand_mount != null:
		for child in _hand_mount.get_children():
			_hand_mount.remove_child(child)
			child.queue_free()
		if item_id != &"":
			var node_3p := HeldItemRenderer.build_held_node(item_id, false, item_meta)
			if node_3p != null:
				_hand_mount.add_child(node_3p)

	if _fp_mount != null:
		for child in _fp_mount.get_children():
			_fp_mount.remove_child(child)
			child.queue_free()
		if item_id != &"":
			var node_1p := HeldItemRenderer.build_held_node(item_id, true, item_meta)
			if node_1p != null:
				_fp_mount.add_child(node_1p)

	_update_held_visibility()


func _update_two_handed_dig_grip() -> void:
	if _hand_mount == null or _hand_attachment == null:
		return
	var digging_now := is_attacking and anim != null and anim.current_animation == "Digging"
	if not digging_now or _skeleton == null or _left_hand_bone < 0:
		if _equipped_item_id == &"stone_spear":
			var thrust_t := 0.0
			if _spear_thrust_timer > 0.0:
				var p := 1.0 - (_spear_thrust_timer / SPEAR_THRUST_DURATION)
				thrust_t = sin(clampf((p - 0.15) / 0.65, 0.0, 1.0) * PI)
			_hand_mount.position = Vector3(3.0, 44.0 + 18.0 * thrust_t, 10.5)
			_hand_mount.basis = _hand_default_basis * Basis(Vector3.RIGHT, deg_to_rad(-48.0 - 34.0 * thrust_t))
		else:
			_hand_mount.position = Vector3(3.0, 44.0, 10.5)
			_hand_mount.basis = _hand_default_basis
		return

	_hand_mount.position = Vector3(3.0, 44.0, 10.5)
	var r_pos := _hand_mount.global_position
	var l_pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(_left_hand_bone)
	var l_pos := l_pose * Vector3(0.0, 40.0, 10.0)
	var diff := l_pos - r_pos
	if diff.length_squared() < 1.0:
		_hand_mount.basis = _hand_default_basis
		return

	var y_world := diff.normalized()
	var ref_z := _hand_attachment.global_transform.basis.y.normalized()
	if absf(y_world.dot(ref_z)) > 0.96:
		ref_z = _hand_attachment.global_transform.basis.z.normalized()
	var x_world := y_world.cross(ref_z).normalized()
	var z_world := x_world.cross(y_world).normalized()
	_hand_mount.global_transform = Transform3D(Basis(x_world, y_world, z_world), r_pos)


func _update_held_visibility() -> void:
	var has_item := _equipped_item_id != &"" and _equipped_item_id != &"__uninitialized__"
	if _hand_mount != null:
		_hand_mount.visible = has_item and not first_person
	if _fp_mount != null:
		_fp_mount.visible = has_item and first_person and not _is_ui_open()


func _update_held_viewmodel(delta: float, running: bool, horiz_speed: float) -> void:
	if _fp_mount == null:
		return
	_update_held_visibility()
	_fp_equip_offset = move_toward(_fp_equip_offset, 0.0, 65.0 * delta)

	if not _fp_mount.visible:
		return

	# Покачивание при ходьбе и беге.
	var bob_x := 0.0
	var bob_y := 0.0
	if is_on_floor() and horiz_speed > 25.0 and not is_attacking:
		var freq := 13.0 if running else 8.5
		var amp := 1.45 if running else 0.85
		_fp_bob_phase += delta * freq
		bob_x = cos(_fp_bob_phase * 0.5) * amp
		bob_y = -absf(sin(_fp_bob_phase * 0.5)) * amp * 0.9
	else:
		_fp_bob_phase = 0.0

	# Взмах инструментом/предметом при атаке или копке от 1-го лица.
	var base_pos_offset := Vector3.ZERO
	var base_rot_offset := Vector3.ZERO
	if _equipped_item_id == &"stone_spear":
		base_pos_offset = Vector3(1.5, -2.5, 4.0)
		base_rot_offset = Vector3(-42.0, 14.0, -8.0)

	var swing_pos := Vector3.ZERO
	var swing_rot := Vector3.ZERO
	if _equipped_item_id == &"stone_spear" and _spear_thrust_timer > 0.0:
		var sp := clampf(1.0 - (_spear_thrust_timer / SPEAR_THRUST_DURATION), 0.0, 1.0)
		var pullback := sin(clampf(sp / 0.25, 0.0, 1.0) * PI)
		var lunge := sin(clampf((sp - 0.18) / 0.55, 0.0, 1.0) * PI)
		swing_pos = Vector3(-5.0 * lunge + 1.5 * pullback, 2.5 * lunge - 1.5 * pullback, -28.0 * lunge + 9.0 * pullback)
		swing_rot = Vector3(-40.0 * lunge + 12.0 * pullback, 10.0 * lunge, 0.0)
	elif is_attacking and anim != null:
		var length := maxf(0.01, anim.current_animation_length)
		var t := clampf(anim.current_animation_position / length, 0.0, 1.0)
		if anim.current_animation == "Digging":
			# Втыкание лопаты вперёд-вниз, поддевание и отброс грунта.
			var plunge := sin(clampf(t / 0.45, 0.0, 1.0) * PI)
			var toss := sin(clampf((t - 0.35) / 0.55, 0.0, 1.0) * PI)
			swing_pos = Vector3(-4.0 * plunge + 5.5 * toss, -4.5 * plunge + 4.0 * toss, -8.5 * plunge - 2.0 * toss)
			swing_rot = Vector3(34.0 * plunge - 28.0 * toss, 12.0 * plunge - 24.0 * toss, -14.0 * plunge + 26.0 * toss)
		elif anim.current_animation == "Attack":
			var arc := sin(t * PI)
			var strike := sin(minf(1.0, t * 1.45) * PI)
			swing_pos = Vector3(-5.5 * strike, -3.5 * arc + 2.0 * sin(t * TAU), -5.0 * strike)
			swing_rot = Vector3(52.0 * strike, 18.0 * strike, -22.0 * arc)

	var target_pos := FP_BASE_POS + base_pos_offset + Vector3(bob_x, bob_y + _fp_equip_offset, 0.0) + swing_pos
	var target_rot := FP_BASE_ROT_DEG + base_rot_offset + swing_rot
	_fp_mount.position = _fp_mount.position.lerp(target_pos, clampf(22.0 * delta, 0.0, 1.0))
	_fp_mount.rotation_degrees = _fp_mount.rotation_degrees.lerp(target_rot, clampf(24.0 * delta, 0.0, 1.0))

# ---------------------------------------------------------------------------
# Постановка построек (верстак): прозрачный предпросмотр + проверка места
# ---------------------------------------------------------------------------

## Каждый кадр обновляет прозрачный предпросмотр постройки в руке.
func _update_placeable_preview() -> void:
	var item_id := _active_item_id()
	if item_id == &"" or not ItemDB.is_placeable_item(item_id) or _is_ui_open():
		_hide_placement_preview()
		return

	var ghost := _ensure_placement_ghost(item_id)
	if ghost == null:
		_placement_result = {}
		return

	var result := _compute_placement(item_id)
	_placement_result = result
	if result.is_empty():
		ghost.visible = false
		return

	ghost.visible = true
	ghost.global_position = result["position"]
	ghost.rotation.y = result["yaw"]

	var tint := Color(0.35, 1.0, 0.45, 0.38) # зелёный — можно ставить
	if not bool(result["valid"]):
		tint = Color(1.0, 0.28, 0.24, 0.42) # красный — нельзя
	_ghost_material.albedo_color = tint

## Создаёт (или переиспользует) полупрозрачную копию постройки без коллизии.
func _ensure_placement_ghost(item_id: StringName) -> Node3D:
	if is_instance_valid(_ghost) and _ghost_item_id == item_id:
		return _ghost
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_ghost_item_id = item_id

	var scene: PackedScene = ItemDB.placeable_scene(item_id)
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	node.name = "PlacementGhost"

	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	for n in node.find_children("*", "CollisionShape3D", true, false):
		(n as CollisionShape3D).disabled = true

	if _ghost_material == null:
		_ghost_material = StandardMaterial3D.new()
		_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost_material.albedo_color = Color(0.35, 1.0, 0.45, 0.38)
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.material_override = _ghost_material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	root.add_child(node)
	node.remove_from_group("placed_structures")
	if node is CollisionObject3D:
		var body_after := node as CollisionObject3D
		body_after.collision_layer = 0
		body_after.collision_mask = 0
	node.visible = false
	_ghost = node
	return node

func _hide_placement_preview() -> void:
	_placement_result = {}
	if is_instance_valid(_ghost):
		_ghost.visible = false

## Считает точку установки и проверяет, что поверхность идеально ровная,
## а место не занято деревьями/другими постройками.
func _compute_placement(item_id: StringName) -> Dictionary:
	if interaction_ray == null:
		return {}
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return {}
	var collider := interaction_ray.get_collider()
	if collider == null or not (collider is Node) \
			or not (collider as Node).is_in_group("voxel_terrain"):
		return {}

	# Только горизонтальная верхняя грань: в стену и в потолок не ставим.
	var normal: Vector3 = interaction_ray.get_collision_normal()
	if normal.y < 0.9:
		return {}

	var terrain := _get_terrain()
	if terrain == null:
		return {}

	var hit_point: Vector3 = interaction_ray.get_collision_point()
	var voxel: Vector3i = terrain.world_to_voxel(
		hit_point - normal * (terrain.voxel_size * 0.5))
	if not terrain.is_solid_voxel(voxel):
		return {}

	var base_pos: Vector3 = terrain.voxel_top_center_world(voxel)
	var size: Vector3 = ItemDB.placeable_size(item_id)
	var yaw := snappedf(model.rotation.y, PI * 0.5)
	var basis := Basis(Vector3.UP, yaw)
	var valid := true

	# 1. Все воксельные колонки под пятном должны быть одной высоты (с допуском на мелкой сетке:
	#    при детализации допустима разница в пределах одного «авторского» блока).
	var tolerance := int(terrain.placement_flat_tolerance) + (1 if int(terrain.placement_flat_tolerance) > 0 else 0)
	var max_top := voxel.y
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var corner_a: Vector3 = base_pos + basis * Vector3(-half_x, 0.0, -half_z)
	var corner_b: Vector3 = base_pos + basis * Vector3(half_x, 0.0, half_z)
	var v_min: Vector3i = terrain.world_to_voxel(corner_a)
	var v_max: Vector3i = terrain.world_to_voxel(corner_b)
	for cz in range(mini(v_min.z, v_max.z), maxi(v_min.z, v_max.z) + 1):
		for cx in range(mini(v_min.x, v_max.x), maxi(v_min.x, v_max.x) + 1):
			var col_top: int = terrain.column_top_y(cx, cz)
			if absi(col_top - voxel.y) > tolerance:
				valid = false
				break
			max_top = maxi(max_top, col_top)
		if not valid:
			break
	# Постройка стоит на самой высокой колонке пятна, чтобы не проваливаться в землю.
	if max_top != voxel.y:
		base_pos = terrain.voxel_top_center_world(Vector3i(voxel.x, max_top, voxel.z))

	# 2. Место не должно быть занято деревьями или другими постройками.
	if valid:
		_placement_shape.size = Vector3(size.x - 2.0, size.y - 4.0, size.z - 2.0)
		_placement_params.shape = _placement_shape
		_placement_params.transform = Transform3D(
			basis, base_pos + Vector3.UP * (size.y * 0.5 + 3.0))
		_placement_params.collision_mask = 1
		_placement_params.exclude = [get_rid()]
		var overlaps := get_world_3d().direct_space_state.intersect_shape(
			_placement_params, 8)
		if not overlaps.is_empty():
			valid = false

	# 3. Не ставим постройку внутрь самого игрока.
	if valid:
		var flat_dist := Vector2(
			base_pos.x - global_position.x,
			base_pos.z - global_position.z).length()
		if flat_dist < PLACE_MIN_PLAYER_DIST:
			valid = false

	return {
		"position": base_pos,
		"yaw": yaw,
		"valid": valid,
	}

## Устанавливает постройку в проверенную точку. Возвращает true при успехе.
func _try_place_placeable(item_id: StringName) -> bool:
	_update_placeable_preview()
	if not bool(_placement_result.get("valid", false)):
		return false

	var scene: PackedScene = ItemDB.placeable_scene(item_id)
	if scene == null:
		return false
	var node := scene.instantiate()
	if node == null:
		return false
	var root := get_tree().current_scene
	if root == null:
		return false
	root.add_child(node)
	if node is Node3D:
		(node as Node3D).global_position = _placement_result["position"]
		(node as Node3D).rotation.y = _placement_result["yaw"]
	return true

## Корень воксельного террейна текущего мира (кэшируется на одну сцену).
func _get_terrain() -> Node3D:
	if is_instance_valid(_terrain_cache) and _terrain_cache.is_inside_tree():
		return _terrain_cache
	_terrain_cache = null
	var scene := get_tree().current_scene
	if scene == null:
		return null
	_terrain_cache = scene.get_node_or_null("VoxelTerrain") as Node3D
	return _terrain_cache

## Открыт ли чат (автозагрузка /root/Chat). Чат — тоже интерфейс: пока он
## открыт, игровое управление молчит, иначе печать в нём дёргает персонажа.
func _is_chat_open() -> bool:
	var chat := get_node_or_null("/root/Chat")
	return chat != null and chat.has_method("is_open") and chat.is_open()

## Открыт ли какой-нибудь игровой интерфейс (чат, инвентарь или верстак). Пока
## открыт — копать, ставить и прицеливаться нельзя, но бегать можно.
func _is_ui_open() -> bool:
	if _is_chat_open():
		return true
	if inventory != null and inventory.has_method("is_open") and inventory.is_open():
		return true
	if workbench_ui != null and workbench_ui.has_method("is_open") and workbench_ui.is_open():
		return true
	if sawmill_ui != null and sawmill_ui.has_method("is_open") and sawmill_ui.is_open():
		return true
	if grindstone_ui != null and grindstone_ui.has_method("is_open") and grindstone_ui.is_open():
		return true
	if chest_ui != null and chest_ui.has_method("is_open") and chest_ui.is_open():
		return true
	if furnace_ui != null and furnace_ui.has_method("is_open") and furnace_ui.is_open():
		return true
	if sword_assembly_ui != null and sword_assembly_ui.has_method("is_open") and sword_assembly_ui.is_open():
		return true
	if worlds_ui != null and worlds_ui.has_method("is_open") and worlds_ui.is_open():
		return true
	return false

func _face_point(point: Vector3) -> void:
	# Поворачиваем персонажа лицом к точке удара перед анимацией.
	var to_point := point - global_position
	if Vector2(to_point.x, to_point.z).length_squared() > 0.001:
		target_yaw = atan2(to_point.x, to_point.z)
		model.rotation.y = target_yaw
