extends CharacterBody3D

# --- Движение и физика ---
const WALK_SPEED := 340.0        # Скорость обычной ходьбы персонажа (юнитов в секунду)
const RUN_SPEED := 680.0         # Скорость бега при зажатом Shift (юнитов в секунду)
const JUMP_VELOCITY := 750.0    # Начальный импульс прыжка вверх
const GRAVITY := 2600.0          # Сила гравитации, тянущая персонажа вниз в воздухе
const TURN_SMOOTH_WALK := 12.0   # Плавность дуги поворота при ходьбе
const TURN_SMOOTH_RUN := 8.5     # При беге радиус разворота шире (инерция)
const ACCELERATION := 2500.0     # Разгон
const FRICTION := 3000.0         # Торможение по инерции
const STEP_HEIGHT := 40.0        # Авто-ступенька: чуть выше вокселя (36), чтобы персонаж сам заходил на блок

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
const CHOP_INTERVAL := 0.45      # Задержка между ударами по дереву при зажатой ЛКМ
const RAY_LENGTH := 900.0       # Дальность луча взаимодействия от камеры
const ATTACK_SPEED := 2.0        # Множитель скорости проигрывания анимации удара
const ANIM_PLAYBACK := {"Idle": 1.0, "Walking": 1.0, "Running": 1.0}

# --- Воксели и предметы ---
# Типы совпадают с voxel_terrain.gd: 0 — воздух, дальше блоки.
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3

# Иконки предметов. По ним определяем, что именно держит игрок.
const EARTH_TEX := preload("res://assets/items/earn.png")
const STONE_TEX := preload("res://assets/items/stone.png")
const WOOD_TEX := preload("res://assets/items/wood.png")

@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer
@onready var camera_pivot: Node3D = $CameraPivot
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/RayCast3D
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var crosshair_dot: ColorRect = $CrosshairLayer/Dot
@onready var hotbar: CanvasLayer = $Hotbar
@onready var inventory: CanvasLayer = $Inventory

var chop_cooldown := 0.0
var is_attacking := false
var target_yaw := PI
var target_zoom := CAM_DISTANCE_DEFAULT
var pitch := PITCH_DEFAULT
var current_distance := CAM_DISTANCE_DEFAULT
var is_aiming := false
# ПКМ держим, а не переключаем: прицел живёт, пока кнопка нажата.
var _rmb_held := false

# Переиспользуемые объекты запроса для коллизии камеры (не создаём каждый кадр).
var _cam_probe_shape := SphereShape3D.new()
var _cam_probe_params := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.target_position = Vector3(0, 0, -RAY_LENGTH)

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

	for anim_name in ["Idle", "Walking", "Running"]:
		var a := anim.get_animation(anim_name)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR
	anim.play("Idle")
	anim.animation_finished.connect(_on_animation_finished)
	target_yaw = model.rotation.y

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var running := Input.is_key_pressed(KEY_SHIFT)
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Прицел живёт, пока зажата ПКМ; открытый интерфейс его гасит.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_rmb_held = false
	is_aiming = _rmb_held \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and not _is_ui_open()

	# Заморозка движения, прыжка и поворотов, пока идёт анимация удара
	if is_attacking:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY

		var target_speed := RUN_SPEED if running else WALK_SPEED
		if is_aiming:
			target_speed = AIM_SPEED
		var direction := camera_pivot.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
		direction.y = 0.0
		direction = direction.normalized()

		var current_horizontal_speed := Vector2(velocity.x, velocity.z).length()

		if is_aiming:
			# В прицеле (как в Enshrouded): корпус смотрит по камере,
			# а WASD двигает персонажа стрейфом, не разворачивая его.
			target_yaw = camera_pivot.rotation.y + PI
			model.rotation.y = lerp_angle(model.rotation.y, target_yaw, TURN_SMOOTH_AIM * delta)
			var aim_vel := direction * target_speed
			velocity.x = move_toward(velocity.x, aim_vel.x, ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, aim_vel.z, ACCELERATION * delta)
		elif direction != Vector3.ZERO:
			target_yaw = atan2(direction.x, direction.z)

			if current_horizontal_speed < 50.0:
				model.rotation.y = target_yaw
			else:
				var angle_diff := absf(angle_difference(model.rotation.y, target_yaw))
				if running and angle_diff > PI * 0.75:
					velocity.x = move_toward(velocity.x, 0.0, FRICTION * 1.5 * delta)
					velocity.z = move_toward(velocity.z, 0.0, FRICTION * 1.5 * delta)

				var turn_smooth := TURN_SMOOTH_RUN if running else TURN_SMOOTH_WALK
				model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_smooth * delta)

			var facing_dir := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
			var target_vel := facing_dir * target_speed

			velocity.x = move_toward(velocity.x, target_vel.x, ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, target_vel.z, ACCELERATION * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)

	if not is_attacking:
		_try_step_up(delta)
	move_and_slide()
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_update_camera(delta, running, horiz_speed)
	_update_animation(running)

	# Прицел: красный, когда наведён на ломаемое дерево или воксельный террейн
	var hovering_tree := false
	var hovering_terrain := false
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var collider: Object = interaction_ray.get_collider()
		if collider != null:
			hovering_tree = collider.is_in_group("choppable_trees")
			hovering_terrain = collider.is_in_group("voxel_terrain")
	crosshair_dot.color = Color(1.0, 0.35, 0.35) if (hovering_tree or hovering_terrain) else Color(1, 1, 1, 0.85)

	# Удержание ЛКМ: автоматически рубим только деревья. Копка террейна и
	# постановка блоков срабатывают по одному нажатию (см. _input).
	chop_cooldown -= delta
	var lmb_held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if hovering_tree and lmb_held and not _is_ui_open() and chop_cooldown <= 0.0:
		try_chop()
		chop_cooldown = CHOP_INTERVAL

func _try_step_up(delta: float) -> void:
	# Автоматически заходим на низкую ступеньку (один воксель), вместо того
	# чтобы упираться в неё. Работает только на земле и при движении.
	if not is_on_floor():
		return

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length_squared() < 100.0:
		return

	var motion := horizontal * delta
	if not test_move(global_transform, motion):
		return # впереди свободно — ступенька не нужна

	var up := Vector3.UP * STEP_HEIGHT
	if test_move(global_transform, up):
		return # над головой нет места

	# Если на высоте ступеньки путь тоже перекрыт — препятствие выше,
	# значит его нужно перепрыгивать обычным прыжком.
	if test_move(global_transform.translated(up), motion):
		return

	global_position += up

func _update_camera(delta: float, running: bool, horiz_speed: float) -> void:
	# 1. Пивот мягко догоняет голову: камера плывёт за телом, а не приклеена.
	var desired_pivot := global_position + Vector3(0, CAM_PIVOT_HEIGHT, 0)
	var follow := clampf(CAM_FOLLOW_SPEED * delta, 0.0, 1.0)
	camera_pivot.global_position = camera_pivot.global_position.lerp(desired_pivot, follow)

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

	# 6. Если камера вжата в стену — прячем модель, чтобы она не закрывала обзор.
	model.visible = current_distance > 130.0

	# 7. FOV: бег расширяет, прицел сужает.
	var desired_fov := FOV_WALK
	if is_aiming:
		desired_fov = FOV_AIM
	elif running and horiz_speed > 100.0:
		desired_fov = FOV_RUN
	camera.fov = lerpf(camera.fov, desired_fov, clampf(FOV_SMOOTH * delta, 0.0, 1.0))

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
			return

		if mb.button_index == MOUSE_BUTTON_RIGHT:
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

	if event.is_action_pressed("ui_cancel") and not _is_ui_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _update_animation(running: bool) -> void:
	if is_attacking:
		return
	var target := "Idle"
	if Vector2(velocity.x, velocity.z).length() > 30.0:
		target = "Running" if running else "Walking"
	if anim.current_animation != target:
		anim.play(target, 0.15, ANIM_PLAYBACK[target])

func _play_attack() -> void:
	is_attacking = true
	anim.play("Attack", 0.1, ATTACK_SPEED)

func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Attack":
		is_attacking = false

func try_chop(force: bool = false) -> void:
	# Не даём прервать текущую анимацию удара новым кликом
	if is_attacking or _is_ui_open():
		return

	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		var hit_point: Vector3 = interaction_ray.get_collision_point()

		# Воксельный террейн: выбиваем блок из холма.
		if target and target.is_in_group("voxel_terrain"):
			var hit_normal: Vector3 = interaction_ray.get_collision_normal()
			_face_point(hit_point)
			target.dig_at(hit_point, hit_normal)
			_play_attack()

		# Дерево: наносим урон.
		elif target and target.is_in_group("choppable_trees"):
			_face_point(hit_point)
			target.take_damage(1)
			_play_attack()
	if force:
		chop_cooldown = CHOP_INTERVAL

## Ставит блок заданного типа к грани, в которую смотрит игрок.
## Возвращает true, если блок действительно появился (тогда предмет тратится).
func try_place(block_type: int) -> bool:
	if is_attacking or _is_ui_open():
		return false

	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return false
	var target = interaction_ray.get_collider()
	if target == null or not target.is_in_group("voxel_terrain"):
		return false

	var hit_point: Vector3 = interaction_ray.get_collision_point()
	var hit_normal: Vector3 = interaction_ray.get_collision_normal()
	# Не разрешаем строить блок прямо внутри себя.
	if (hit_point + hit_normal * 18.0).distance_to(global_position) < 170.0:
		return false

	_face_point(hit_point)
	# Постановка блока не проигрывает анимацию удара — строим без замаха.
	return target.place_at(hit_point, hit_normal, block_type)

# ---------------------------------------------------------------------------
# ЛКМ: универсальное действие — поставить блок или копать/рубить
# ---------------------------------------------------------------------------

## Если в активном слоте лежит блок — ставим его, иначе копаем/рубим.
func _handle_lmb() -> void:
	if _is_ui_open():
		return
	var block_type := _active_block_type()
	if block_type == AIR:
		try_chop(true)
		return
	if try_place(block_type):
		_consume_selected_item()

## Тип блока в активном слоте хотбара или AIR, если слот пуст/не блок.
func _active_block_type() -> int:
	if hotbar == null or not hotbar.has_method("get_item"):
		return AIR
	var item: Dictionary = hotbar.get_item(hotbar.get_selected())
	var icon: Texture2D = item.get("icon")
	if icon == null or int(item.get("count", 0)) <= 0:
		return AIR
	return _block_type_for_item(icon)

## Соответствие иконки предмета типу вокселя.
func _block_type_for_item(icon: Texture2D) -> int:
	if icon == EARTH_TEX:
		return DIRT
	if icon == STONE_TEX:
		return STONE
	if icon == WOOD_TEX:
		return GRASS
	return AIR

## Тратит один предмет из активного слота после успешной постановки.
func _consume_selected_item() -> void:
	if hotbar == null:
		return
	var index: int = hotbar.get_selected()
	var item: Dictionary = hotbar.get_item(index)
	var left := int(item.get("count", 0)) - 1
	if left <= 0:
		hotbar.clear_item(index)
	else:
		hotbar.set_item(index, item.get("icon"), left)

## Открыт ли какой-нибудь игровой интерфейс (инвентарь). Пока открыт —
## копать, ставить и прицеливаться нельзя, но бегать можно.
func _is_ui_open() -> bool:
	if inventory == null:
		return false
	return inventory.has_method("is_open") and inventory.is_open()

func _face_point(point: Vector3) -> void:
	# Поворачиваем персонажа лицом к точке удара перед анимацией.
	var to_point := point - global_position
	if Vector2(to_point.x, to_point.z).length_squared() > 0.001:
		target_yaw = atan2(to_point.x, to_point.z)
		model.rotation.y = target_yaw
