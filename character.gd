extends CharacterBody3D

const WALK_SPEED := 340.0
const RUN_SPEED := 680.0
const JUMP_VELOCITY := 1250.0
const GRAVITY := 2600.0
const MOUSE_SENSITIVITY := 0.003
const PITCH_MIN := -1.2
const PITCH_MAX := 0.5
const ZOOM_MIN := 3.0
const ZOOM_MAX := 12.0
const CHOP_INTERVAL := 0.45
const RAY_LENGTH := 1500.0
const ATTACK_SPEED := 2.0
const ANIM_PLAYBACK := {"Idle": 1.0, "Walking": 1, "Running": 1}

const TURN_SPEED := 4.375 # Боковые повороты, радиан в секунду (+25%)
const TURN_SPEED_BACK := 5.6 # Разворот на 180°, радиан в секунду (+60%)
const ALIGN_EPSILON := 0.15 # Пока не развернулись (≈8.6°) — стоим на месте

@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer
@onready var camera_pivot: Node3D = $CameraPivot
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/RayCast3D
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var crosshair_dot: ColorRect = $CrosshairLayer/Dot

var chop_cooldown := 0.0
var is_attacking := false
var target_yaw := PI

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.target_position = Vector3(0, 0, -RAY_LENGTH)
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

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var running := Input.is_key_pressed(KEY_SHIFT)
	var speed := RUN_SPEED if running else WALK_SPEED

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Направление движения — относительно камеры (пивота), а не тела персонажа
	var direction := (camera_pivot.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if direction:
		# Сначала разворачиваемся в нужную сторону, идём только после этого
		target_yaw = atan2(direction.x, direction.z)

	# Спиной (180°) разворачиваемся быстрее, чем вбок (90°)
	var yaw_delta := absf(wrapf(target_yaw - model.rotation.y, -PI, PI))
	var turn_speed := TURN_SPEED_BACK if yaw_delta > PI * 0.66 else TURN_SPEED
	model.rotation.y = rotate_toward(model.rotation.y, target_yaw, turn_speed * delta)

	var aligned := absf(wrapf(target_yaw - model.rotation.y, -PI, PI)) <= ALIGN_EPSILON
	if direction and aligned:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		# Пока поворот не закончен — стоим, чтобы не «леветировать» боком
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()
	_update_animation(running)

	# Прицел: красный, когда наведён на ломаемое дерево
	var hovering_tree := false
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var collider: Object = interaction_ray.get_collider()
		hovering_tree = collider != null and collider.is_in_group("choppable_trees")
	crosshair_dot.color = Color(1.0, 0.35, 0.35) if hovering_tree else Color(1, 1, 1, 0.85)

	# Дерево ломается с интервалом, пока зажата ЛКМ и прицел наведён на него
	chop_cooldown -= delta
	var is_attacking_now := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if hovering_tree and is_attacking_now and chop_cooldown <= 0.0:
		try_chop()
		chop_cooldown = CHOP_INTERVAL

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Вращаем камеру вокруг персонажа, а не самого персонажа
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
				camera.position.z = clampf(camera.position.z - 0.5, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.position.z = clampf(camera.position.z + 0.5, ZOOM_MIN, ZOOM_MAX)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _update_animation(running: bool) -> void:
	if is_attacking:
		return
	var target := "Idle"
	if Vector2(velocity.x, velocity.z).length() > 10.0:
		target = "Running" if running else "Walking"
	if anim.current_animation != target:
		# Жёсткое переключение без смешивания: остановился — сразу Idle
		anim.play(target, 0.0, ANIM_PLAYBACK[target])

func _play_attack() -> void:
	is_attacking = true
	anim.play("Attack", 0.1, ATTACK_SPEED)

func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Attack":
		is_attacking = false

func try_chop(force: bool = false) -> void:
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		if target and target.is_in_group("choppable_trees"):
			target.take_damage(1)
			_play_attack()
	if force:
		chop_cooldown = CHOP_INTERVAL
