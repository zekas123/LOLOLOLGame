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

# --- Камера в стиле SA:MP ---
const MOUSE_SENSITIVITY := 0.003 # Чувствительность мыши при вращении камеры
const PITCH_MIN := -1.1          # Минимальный угол наклона камеры вниз (≈ -63°)
const PITCH_MAX := 0.65          # Максимальный угол подъёма камеры вверх (≈ +37°)
const ZOOM_MIN := 3.0            # Минимальное расстояние от камеры до персонажа
const ZOOM_MAX := 12.0           # Максимальное расстояние от камеры до персонажа
const CAM_FOLLOW_SPEED := 14.0   # Плавность следования камеры за персонажем (инерция GTA)
const CAM_AUTO_ALIGN := 1.4      # Скорость авто-подруливания камеры за спину при беге вбок
const CAM_MOUSE_IDLE_TIME := 0.8 # Сколько секунд после движения мыши камера НЕ подруливает сама
const FOV_WALK := 70.0           # Угол обзора при стоянии и ходьбе
const FOV_RUN := 82.0            # Расширенный угол обзора при спринте (эффект скорости)
const FOV_SMOOTH := 6.0          # Плавность изменения FOV
const CAM_HEIGHT_OFFSET := 60.0 # Высота точки привязки камеры (уровень плеч/головы; подстрой под масштаб модели!)
const CAM_SHOULDER_OFFSET := 0.35 # Лёгкое смещение камеры вправо, как в GTA (0.0 — строго по центру)

# --- Взаимодействие и анимации ---
const CHOP_INTERVAL := 0.45      # Задержка между ударами по дереву при зажатой ЛКМ
const RAY_LENGTH := 900.0       # Дальность луча взаимодействия от камеры
const ATTACK_SPEED := 2.0        # Множитель скорости проигрывания анимации удара
const ANIM_PLAYBACK := {"Idle": 1.0, "Walking": 1.0, "Running": 1.0}

@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer
@onready var camera_pivot: Node3D = $CameraPivot
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/RayCast3D
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var crosshair_dot: ColorRect = $CrosshairLayer/Dot

var chop_cooldown := 0.0
var is_attacking := false
var target_yaw := PI
var target_zoom := 6.0
var mouse_idle_timer := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.target_position = Vector3(0, 0, -RAY_LENGTH)

	# Отвязываем пивот камеры от жёсткого наследования трансформаций тела,
	# чтобы камера могла плавно отставать и догонять персонажа, как в SA:MP
	camera_pivot.top_level = true
	camera_pivot.global_position = global_position + Vector3(0, CAM_HEIGHT_OFFSET, 0)
	target_zoom = camera.position.z
	camera.position.x = CAM_SHOULDER_OFFSET
	camera.fov = FOV_WALK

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

	# Заморозка движения, прыжка и поворотов, пока идёт анимация удара
	if is_attacking:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY

		var target_speed := RUN_SPEED if running else WALK_SPEED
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

				var turn_smooth := TURN_SMOOTH_RUN if running else TURN_SMOOTH_WALK
				model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_smooth * delta)

			var facing_dir := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
			var target_vel := facing_dir * target_speed

			velocity.x = move_toward(velocity.x, target_vel.x, ACCELERATION * delta)
			velocity.z = move_toward(velocity.z, target_vel.z, ACCELERATION * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
			velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)

	move_and_slide()
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_update_camera(delta, running, input_dir, horiz_speed)
	_update_animation(running)

	# Прицел: красный, когда наведён на ломаемое дерево
	var hovering_tree := false
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var collider: Object = interaction_ray.get_collider()
		hovering_tree = collider != null and collider.is_in_group("choppable_trees")
	crosshair_dot.color = Color(1.0, 0.35, 0.35) if hovering_tree else Color(1, 1, 1, 0.85)

	# Рубка дерева
	chop_cooldown -= delta
	var is_attacking_now := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if hovering_tree and is_attacking_now and chop_cooldown <= 0.0:
		try_chop()
		chop_cooldown = CHOP_INTERVAL

func _update_camera(delta: float, running: bool, input_dir: Vector2, horiz_speed: float) -> void:
	# 1. Плавное следование за точкой на уровне плеч/головы (эффект инерции GTA)
	var desired_pivot_pos := global_position + Vector3(0, CAM_HEIGHT_OFFSET, 0)
	camera_pivot.global_position = camera_pivot.global_position.lerp(desired_pivot_pos, CAM_FOLLOW_SPEED * delta)

	# 2. Авто-подруливание камеры за спину при движении вбок, если игрок не трогает мышь
	mouse_idle_timer += delta
	if mouse_idle_timer >= CAM_MOUSE_IDLE_TIME and horiz_speed > 50.0 and absf(input_dir.x) > 0.1:
		# В Godot камера смотрит по -Z, а модель у тебя по +Z, поэтому за спину = model.rotation.y + PI
		var behind_yaw := model.rotation.y + PI
		camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, behind_yaw, CAM_AUTO_ALIGN * delta)

	# 3. Плавный зум колёсиком + небольшой отъезд при спринте
	var sprint_zoom_bonus := 1.2 if (running and horiz_speed > 100.0) else 0.0
	var desired_z := clampf(target_zoom + sprint_zoom_bonus, ZOOM_MIN, ZOOM_MAX)
	camera.position.z = lerpf(camera.position.z, desired_z, 10.0 * delta)

	# 4. Динамический FOV при беге (создаёт ощущение скорости как в SA:MP)
	var desired_fov := FOV_RUN if (running and horiz_speed > 100.0) else FOV_WALK
	camera.fov = lerpf(camera.fov, desired_fov, FOV_SMOOTH * delta)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_idle_timer = 0.0 # Сбрасываем таймер: игрок сам крутит камеру
		camera_pivot.rotation.y -= event.relative.x * MOUSE_SENSITIVITY
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * MOUSE_SENSITIVITY, PITCH_MIN, PITCH_MAX)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					try_chop(true)
			MOUSE_BUTTON_WHEEL_UP:
				target_zoom = clampf(target_zoom - 0.8, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_WHEEL_DOWN:
				target_zoom = clampf(target_zoom + 0.8, ZOOM_MIN, ZOOM_MAX)
	elif event.is_action_pressed("ui_cancel"):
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
	if is_attacking:
		return

	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		if target and target.is_in_group("choppable_trees"):
			# Поворачиваем персонажа лицом к дереву перед ударом
			var to_tree: Vector3 = target.global_position - global_position
			if Vector2(to_tree.x, to_tree.z).length_squared() > 0.001:
				target_yaw = atan2(to_tree.x, to_tree.z)
				model.rotation.y = target_yaw

			target.take_damage(1)
			_play_attack()
	if force:
		chop_cooldown = CHOP_INTERVAL
