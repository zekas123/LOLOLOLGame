extends CharacterBody3D

const SPEED := 900.0
const JUMP_VELOCITY := 900.0
const GRAVITY := 2600.0
const MOUSE_SENSITIVITY := 0.003
const PITCH_MIN := -1.2
const PITCH_MAX := 0.5
const ZOOM_MIN := 1.5
const ZOOM_MAX := 6.0
const CHOP_INTERVAL := 0.45
const RAY_LENGTH := 500.0

@onready var interaction_ray: RayCast3D = $Camera3D/RayCast3D
@onready var camera: Camera3D = $Camera3D
@onready var crosshair_dot: ColorRect = $CrosshairLayer/Dot

var chop_cooldown := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.target_position = Vector3(0, 0, -RAY_LENGTH)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED * delta)
		velocity.z = move_toward(velocity.z, 0.0, SPEED * delta)

	move_and_slide()

	# Прицел: красный, когда наведён на ломаемое дерево
	var hovering_tree := false
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var collider: Object = interaction_ray.get_collider()
		hovering_tree = collider != null and collider.is_in_group("choppable_trees")
	crosshair_dot.color = Color(1.0, 0.35, 0.35) if hovering_tree else Color(1, 1, 1, 0.85)

	# Дерево ломается с интервалом, пока зажата ЛКМ и прицел наведён на него
	chop_cooldown -= delta
	var is_attacking := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if hovering_tree and is_attacking and chop_cooldown <= 0.0:
		try_chop()
		chop_cooldown = CHOP_INTERVAL

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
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

func try_chop(force: bool = false) -> void:
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		if target and target.is_in_group("choppable_trees"):
			target.take_damage(1)
	if force:
		chop_cooldown = CHOP_INTERVAL
