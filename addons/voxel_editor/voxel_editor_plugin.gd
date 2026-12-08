@tool
extends EditorPlugin
## Кисть для терраформирования воксельного террейна прямо в редакторе.
##
## В верхней панели появляются: кнопка «Кисть», режим, тип блока и радиус.
## ЛКМ — применить режим, зажать и вести — рисовать линией. ПКМ остаётся
## свободной для вращения камеры.
##
## Режимы:
##   Ставить    — добавить блоки шаром радиуса;
##   Убирать    — выкопать шар радиуса;
##   Выровнять  — сделать ровную площадку на высоте клика;
##   Сгладить   — усреднить высоты в круге (убрать ступеньки).
##
## Правки пишутся в свойство `edits` узла VoxelTerrain, поэтому сохраняются
## вместе со сценой (Ctrl+S) и остаются после перезапуска.

const BLOCK_NAMES := ["Трава", "Земля", "Камень", "Дерево", "Уголь", "Медь", "Железо", "Серебро", "Золото", "Рубин", "Изумруд", "Алмаз"]
const BLOCK_TYPES := [1, 2, 3, 4, 5, 13, 6, 11, 7, 9, 10, 8]
const MODE_NAMES := ["Ставить", "Убирать", "Выровнять", "Сгладить"]

const MODE_PLACE := 0
const MODE_REMOVE := 1
const MODE_FLATTEN := 2
const MODE_SMOOTH := 3

const PREVIEW_COLOR := Color(1.0, 0.85, 0.2, 0.22)

var _bar: HBoxContainer
var _brush_button: Button
var _mode_option: OptionButton
var _type_option: OptionButton
var _radius_spin: SpinBox
var _hint: Label

var _active := false
var _mode := MODE_PLACE
var _brush_type := 1  # трава
var _radius := 3

var _painting := false
var _last_paint_ms := 0
var _last_paint_point := Vector3(1e12, 1e12, 1e12)
var _stroke_terrain: Node = null
var _stroke_before: Dictionary = {}

var _preview: MeshInstance3D
var _preview_mat: StandardMaterial3D
var _last_preview_ms := 0


func _enter_tree() -> void:
	# Без этой строки редактор не передаёт плагину события 3D-окна,
	# и ЛКМ уходит в штатное выделение объектов рамкой.
	set_input_event_forwarding_always_enabled()

	_bar = HBoxContainer.new()
	_bar.name = "VoxelEditorBar"

	_brush_button = Button.new()
	_brush_button.text = "Кисть: ВЫКЛ"
	_brush_button.toggle_mode = true
	_brush_button.custom_minimum_size = Vector2(110, 0)
	_brush_button.tooltip_text = "Нажми один раз, чтобы включить кисть.\nЛКМ по земле применяет выбранный режим.\nЗажми и веди мышью, чтобы рисовать.\nПКМ остаётся для вращения камеры."
	_brush_button.toggled.connect(_on_brush_toggled)
	_bar.add_child(_brush_button)

	_mode_option = OptionButton.new()
	_mode_option.tooltip_text = "Что делает кисть"
	for i in MODE_NAMES.size():
		_mode_option.add_item(MODE_NAMES[i], i)
	_mode_option.selected = MODE_PLACE
	_mode_option.item_selected.connect(_on_mode_selected)
	_bar.add_child(_mode_option)

	_type_option = OptionButton.new()
	_type_option.tooltip_text = "Материал кисти (для «Ставить» и верхнего слоя)"
	for i in BLOCK_NAMES.size():
		_type_option.add_item(BLOCK_NAMES[i], i)
	_type_option.selected = 0  # трава
	_type_option.item_selected.connect(_on_type_selected)
	_bar.add_child(_type_option)

	var radius_label := Label.new()
	radius_label.text = "Радиус:"
	_bar.add_child(radius_label)

	_radius_spin = SpinBox.new()
	_radius_spin.min_value = 1
	_radius_spin.max_value = 24
	_radius_spin.step = 1
	_radius_spin.value = _radius
	_radius_spin.tooltip_text = "Радиус кисти в блоках"
	_radius_spin.value_changed.connect(_on_radius_changed)
	_bar.add_child(_radius_spin)

	_hint = Label.new()
	_hint.text = "ЛКМ по земле — рисовать"
	_hint.add_theme_color_override("font_color", Color(0.45, 1.0, 0.45))
	_hint.visible = false
	_bar.add_child(_hint)

	add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, _bar)


func _exit_tree() -> void:
	if _preview != null and is_instance_valid(_preview):
		_preview.queue_free()
		_preview = null
	if _bar != null:
		remove_control_from_container(EditorPlugin.CONTAINER_TOOLBAR, _bar)
		_bar.queue_free()
		_bar = null


func _on_brush_toggled(pressed: bool) -> void:
	_active = pressed
	if _brush_button != null:
		_brush_button.text = "Кисть: ВКЛ" if _active else "Кисть: ВЫКЛ"
		if _active:
			_brush_button.add_theme_color_override("font_color", Color(0.45, 1.0, 0.45))
			_brush_button.add_theme_color_override("font_pressed_color", Color(0.45, 1.0, 0.45))
			_brush_button.add_theme_color_override("font_hover_color", Color(0.6, 1.0, 0.6))
		else:
			_brush_button.remove_theme_color_override("font_color")
			_brush_button.remove_theme_color_override("font_pressed_color")
			_brush_button.remove_theme_color_override("font_hover_color")
	if _hint != null:
		_hint.visible = _active
	if not pressed:
		_painting = false
		_set_preview_visible(false)
		print("[VoxelEditor] Кисть выключена.")
	else:
		print("[VoxelEditor] Кисть включена. ЛКМ по террейну — рисовать, зажать и вести — линия.")


func _on_mode_selected(index: int) -> void:
	_mode = index


func _on_type_selected(index: int) -> void:
	if index >= 0 and index < BLOCK_TYPES.size():
		_brush_type = BLOCK_TYPES[index]


func _on_radius_changed(value: float) -> void:
	_radius = int(value)


# ---------------------------------------------------------------------------
# Ввод в 3D-вьюпорте
# ---------------------------------------------------------------------------

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _active:
		_set_preview_visible(false)
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_preview(camera, mm.position)
		if _painting:
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
				_end_stroke()
				return EditorPlugin.AFTER_GUI_INPUT_PASS
			_paint_at(camera, mm.position, false)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_painting = true
				_last_paint_ms = 0
				_last_paint_point = Vector3(1e12, 1e12, 1e12)
				_paint_at(camera, mb.position, true)
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			if _painting:
				_end_stroke()
				return EditorPlugin.AFTER_GUI_INPUT_STOP

	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _end_stroke() -> void:
	if not _painting:
		return
	_painting = false
	if _stroke_terrain != null and is_instance_valid(_stroke_terrain):
		var after: Dictionary = (_stroke_terrain.edits as Dictionary).duplicate()
		if after != _stroke_before:
			var ur = get_undo_redo()
			if ur != null:
				ur.create_action("Кисть террейна")
				ur.add_do_method(_stroke_terrain, "restore_edits", after)
				ur.add_undo_method(_stroke_terrain, "restore_edits", _stroke_before)
				ur.commit_action()
	_stroke_terrain = null
	_stroke_before = {}
	_mark_unsaved()


## Красит в точке экрана с троттлингом, чтобы перетаскивание не лагало.
func _paint_at(camera: Camera3D, screen_pos: Vector2, force: bool) -> void:
	var hit := _pick(camera, screen_pos)
	if hit.is_empty():
		return
	var point: Vector3 = hit["point"]
	var terrain = hit["terrain"]
	var vs: float = float(terrain.voxel_size)

	# Запоминаем состояние правок до штриха — для Ctrl+Z.
	if _stroke_terrain != terrain:
		_stroke_terrain = terrain
		_stroke_before = (terrain.edits as Dictionary).duplicate()

	if not force:
		var now := Time.get_ticks_msec()
		if now - _last_paint_ms < 45:
			return
		var min_step := maxf(vs * 0.25, float(_radius) * vs * 0.4)
		if _last_paint_point.distance_to(point) < min_step:
			return
		_last_paint_ms = now
		_last_paint_point = point

	var changed: bool = terrain.editor_paint_sphere(
		point, hit["normal"], _brush_type, _mode, float(_radius))
	if changed:
		_mark_unsaved()


# ---------------------------------------------------------------------------
# Подсветка кисти
# ---------------------------------------------------------------------------

func _update_preview(camera: Camera3D, screen_pos: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_preview_ms < 30:
		return
	_last_preview_ms = now

	var hit := _pick(camera, screen_pos)
	if hit.is_empty():
		_set_preview_visible(false)
		return

	_ensure_preview()
	if _preview == null or not is_instance_valid(_preview):
		return

	var terrain = hit["terrain"]
	var vs: float = float(terrain.voxel_size)
	_preview.global_position = hit["point"]
	_preview.scale = Vector3.ONE * (float(_radius) * vs)
	_set_preview_visible(true)


func _ensure_preview() -> void:
	if _preview != null and is_instance_valid(_preview):
		return

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12

	_preview_mat = StandardMaterial3D.new()
	_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_preview_mat.albedo_color = PREVIEW_COLOR
	_preview_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_preview = MeshInstance3D.new()
	_preview.name = "__VoxelBrushPreview"
	_preview.mesh = sphere
	_preview.material_override = _preview_mat
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.visible = false

	# Кладём в 3D-вьюпорт редактора, а не в сцену — не попадёт в сохранение.
	var vp: SubViewport = EditorInterface.get_editor_viewport_3d(0)
	if vp != null:
		vp.add_child(_preview)
	else:
		add_child(_preview)


func _set_preview_visible(value: bool) -> void:
	if _preview != null and is_instance_valid(_preview):
		_preview.visible = value


# ---------------------------------------------------------------------------
# Луч: сначала физика, потом запасной обход сетки вокселей
# ---------------------------------------------------------------------------

## Возвращает {terrain, point, normal} или {}.
func _pick(camera: Camera3D, screen_pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)

	var world_3d := camera.get_world_3d()
	if world_3d != null:
		var params := PhysicsRayQueryParameters3D.create(from, from + dir * 50000.0)
		params.collide_with_areas = false
		params.collide_with_bodies = true
		var hit := world_3d.direct_space_state.intersect_ray(params)
		if not hit.is_empty():
			var collider = hit.get("collider")
			if collider is Node:
				# Чанк террейна хранит ссылку на сам террейн в свойстве `terrain`.
				var terrain = collider.get("terrain")
				if terrain != null and terrain.has_method("editor_paint_sphere"):
					return {
						"terrain": terrain,
						"point": hit.get("position", Vector3.ZERO),
						"normal": hit.get("normal", Vector3.UP),
					}
			# Кликнули по дереву/персонажу — не рисуем сквозь них.
			return {}

	return _voxel_fallback(from, dir)


## Запасной луч: перебирает террейны в редактируемой сцене и возвращает
## ближайшее попадание по сетке вокселей.
func _voxel_fallback(from: Vector3, dir: Vector3) -> Dictionary:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return {}
	var terrains: Array = []
	_collect_terrains(root, terrains)

	var best := {}
	var best_dist := INF
	for t in terrains:
		var r: Dictionary = t.raycast_voxels(from, dir)
		if r.is_empty():
			continue
		var p: Vector3 = r.get("point", Vector3.ZERO)
		var d := from.distance_to(p)
		if d < best_dist:
			best_dist = d
			best = {
				"terrain": t,
				"point": p,
				"normal": r.get("normal", Vector3.UP),
			}
	return best


func _collect_terrains(node: Node, out: Array) -> void:
	if node.has_method("raycast_voxels"):
		out.append(node)
	for child in node.get_children():
		_collect_terrains(child, out)


func _mark_unsaved() -> void:
	if EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.mark_scene_as_unsaved()
