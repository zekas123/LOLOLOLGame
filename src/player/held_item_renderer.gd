extends RefCounted
## Универсальный строитель 3D-представления предмета в руке (от 3-го и 1-го лица).
##
## Масштаб выходного узла — в мировых единицах игры (1 блок = 100, рост игрока = 240),
## а точка (0, 0, 0) соответствует центру хвата ладони.
##
## 4 уровня отрисовки:
##   1. Если у предмета задан `model_3d` (.glb инструмента и т.п.) — честная 3D-модель.
##   2. Если это воксельный блок (`kind == "block"`) — скошенный low-poly мини-блок цвета террейна.
##   3. Если это постройка (`kind == "placeable"`) — аккуратная миниатюра её 3D-мешей без коллизии.
##   4. Для всех остальных ресурсов/слитков/руд — объёмный 3D-спрайт с выдавленной по контуру
##      толщиной из PNG-иконки (чёткое лицо + сплошной 3D-обод по силуэту альфа-канала).

const ItemDB := preload("res://src/core/item_db.gd")

const TOOL_WORLD_SCALE := 135.0      # 1 м в Blender -> 135 юнитов мира (~110 длина кирки/топора)
const BLOCK_HAND_SIZE := 28.0        # Габарит мини-блока в ладони
const PLACEABLE_MAX_SIZE := 38.0     # Макс. габарит миниатюры постройки в ладони
const ICON_HAND_SIZE := 36.0         # Габарит выдавленного 3D-предмета
const ICON_THICKNESS := 5.5          # Толщина 3D-выдавливания иконки
const ICON_RIM_RES := 48             # Разрешение сетки обхода контура для боковых граней
const ALPHA_THRESHOLD := 0.32

# Цвета воксельных блоков (совпадают с палитрой VoxelTerrain).
const BLOCK_COLORS := {
	1: Color(0.30, 0.60, 0.20), # GRASS
	2: Color(0.36, 0.24, 0.14), # DIRT
	3: Color(0.44, 0.44, 0.46), # STONE
	4: Color(0.55, 0.35, 0.20), # WOOD
	5: Color(0.18, 0.18, 0.22), # COAL
	6: Color(0.78, 0.55, 0.33), # IRON
	7: Color(0.96, 0.78, 0.18), # GOLD
	8: Color(0.35, 0.86, 0.96), # DIAMOND
	9: Color(0.86, 0.14, 0.20), # RUBY
	10: Color(0.18, 0.86, 0.44), # EMERALD
	11: Color(0.86, 0.88, 0.92), # SILVER
	13: Color(0.85, 0.43, 0.22), # COPPER
}

static var _extruded_cache: Dictionary = {} # StringName -> Node3D prototype / ArrayMesh
static var _block_mesh_cache: Dictionary = {} # int -> ArrayMesh
static var _weapon_scene_cache: Dictionary = {} # String -> PackedScene


static func _load_weapon_scene(res_path: String) -> PackedScene:
	if _weapon_scene_cache.has(res_path):
		return _weapon_scene_cache[res_path]
	if not ResourceLoader.exists(res_path):
		return null
	var sc := ResourceLoader.load(res_path) as PackedScene
	if sc != null:
		_weapon_scene_cache[res_path] = sc
	return sc


## Собирает готовый Node3D для заданного `item_id` (или null, если слот пуст).
## `for_first_person = true` отключает отбрасывание теней от viewmodel на самого игрока.
static func build_held_node(item_id: StringName, for_first_person: bool = false, meta: Dictionary = {}) -> Node3D:
	if item_id == &"" or not ItemDB.has(item_id):
		return null

	var holder := Node3D.new()
	holder.name = "Held_" + String(item_id)

	# 0. Модульная 3D-сборка каменного меча и каменных лезвий с реальными 3D-сколами по качеству!
	if item_id == &"stone_sword":
		var q := clampi(int(meta.get("quality", 75)), 1, 100)
		var grade := ItemDB.quality_grade(q)
		var hilt_sc := _load_weapon_scene("res://assets/models/weapons/sword_hilt.glb")
		var blade_sc := _load_weapon_scene("res://assets/models/weapons/stone_blade_g%d.glb" % grade)
		var added := 0
		var parts: Array[PackedScene] = [hilt_sc, blade_sc]
		for part_sc in parts:
			if part_sc == null:
				continue
			var inst: Node = part_sc.instantiate()
			if inst is Node3D:
				var part := inst as Node3D
				_strip_physics_and_scripts(part)
				part.scale = Vector3.ONE * TOOL_WORLD_SCALE
				holder.add_child(part)
				added += 1
			elif inst != null:
				inst.free()
		if added > 0:
			if for_first_person:
				_disable_shadows_recursive(holder)
			return holder

	if item_id == &"stone_blade":
		var q := clampi(int(meta.get("quality", 75)), 1, 100)
		var grade := ItemDB.quality_grade(q)
		var blade_sc := _load_weapon_scene("res://assets/models/weapons/stone_blade_g%d.glb" % grade)
		if blade_sc != null:
			var inst := blade_sc.instantiate()
			if inst is Node3D:
				var part := inst as Node3D
				_strip_physics_and_scripts(part)
				part.scale = Vector3.ONE * TOOL_WORLD_SCALE
				# Смещаем хвостовик лезвия вниз в ладонь, т.к. рукояти ещё нет.
				part.position = Vector3(0.0, -19.0, 0.0)
				holder.add_child(part)
				if for_first_person:
					_disable_shadows_recursive(holder)
				return holder
			elif inst != null:
				inst.free()

	# 1. Устанавливаемая постройка (верстак, печь, сундук, пилорама, точило…) —
	# проверяем ДО `model_3d`, т.к. у построек из Item Creator в `model_3d` лежит полноразмерное здание.
	if ItemDB.is_placeable_item(item_id):
		var pscene := ItemDB.placeable_scene(item_id)
		if pscene == null:
			pscene = ItemDB.model_3d(item_id)
		var mini := _build_placeable_miniature(pscene)
		if mini != null:
			holder.add_child(mini)
			if for_first_person:
				_disable_shadows_recursive(holder)
			return holder

	# 2. Воксельный блок (земля, камень, дерево…).
	if ItemDB.is_block_item(item_id):
		var btype := ItemDB.block_type(item_id)
		var mi := MeshInstance3D.new()
		mi.mesh = _get_beveled_block_mesh(btype)
		# Чуть смещаем от центра кулака в сторону ладони, чтобы не резало запястье.
		mi.position = Vector3(4.0, 8.0, 6.0)
		mi.rotation_degrees = Vector3(12.0, 25.0, -8.0)
		holder.add_child(mi)
		if for_first_person:
			_disable_shadows_recursive(holder)
		return holder

	# 3. Явная 3D-модель инструмента или ресурса (`ItemDef.model_3d`).
	var custom_scene := ItemDB.model_3d(item_id)
	if custom_scene != null:
		var inst := custom_scene.instantiate()
		if inst is Node3D:
			var model := inst as Node3D
			_strip_physics_and_scripts(model)
			model.scale = Vector3.ONE * TOOL_WORLD_SCALE
			if item_id == &"stone_blade_blank":
				model.position = Vector3(0.0, -19.0, 0.0)
			holder.add_child(model)
			if for_first_person:
				_disable_shadows_recursive(holder)
			return holder
		if inst != null:
			inst.free()

	# 4. Ресурсы, слитки, руды и любые предметы с 2D-иконкой — 3D-выдавленный спрайт.
	var tex := ItemDB.icon_for(item_id, meta)
	if tex != null:
		var ext := _build_extruded_icon_node(item_id, tex)
		if ext != null:
			holder.add_child(ext)
			if for_first_person:
				_disable_shadows_recursive(holder)
			return holder

	holder.free()
	return null


# ---------------------------------------------------------------------------
# Уровень 2: Скошенный low-poly мини-блок
# ---------------------------------------------------------------------------

static func _get_beveled_block_mesh(block_type: int) -> ArrayMesh:
	if _block_mesh_cache.has(block_type):
		return _block_mesh_cache[block_type]

	var base_col: Color = BLOCK_COLORS.get(block_type, Color(0.5, 0.5, 0.52))
	var top_col := base_col.lightened(0.08)
	if block_type == 1 or block_type == 2:
		# У блока земли лёгкая травянистая шапка сверху, как у террейна.
		top_col = Color(0.32, 0.58, 0.22) if block_type == 1 else base_col.lightened(0.06)

	var box := BoxMesh.new()
	box.size = Vector3.ONE * BLOCK_HAND_SIZE

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.94
	mat.metallic = 0.0

	var h := BLOCK_HAND_SIZE * 0.5
	var b := BLOCK_HAND_SIZE * 0.08 # фаска на гранях для приятного low-poly блика
	var ih := h - b

	# 6 основных граней со слегка скошенным профилем за счёт оттенков граней
	_add_flat_quad(st, Vector3(-ih, h, -ih), Vector3(ih, h, -ih), Vector3(ih, h, ih), Vector3(-ih, h, ih), top_col)
	_add_flat_quad(st, Vector3(-ih, -h, ih), Vector3(ih, -h, ih), Vector3(ih, -h, -ih), Vector3(-ih, -h, -ih), base_col.darkened(0.22))
	_add_flat_quad(st, Vector3(-ih, -ih, h), Vector3(-ih, ih, h), Vector3(ih, ih, h), Vector3(ih, -ih, h), base_col)
	_add_flat_quad(st, Vector3(ih, -ih, -h), Vector3(ih, ih, -h), Vector3(-ih, ih, -h), Vector3(-ih, -ih, -h), base_col.darkened(0.08))
	_add_flat_quad(st, Vector3(h, -ih, ih), Vector3(h, ih, ih), Vector3(h, ih, -ih), Vector3(h, -ih, -ih), base_col.lightened(0.04))
	_add_flat_quad(st, Vector3(-h, -ih, -ih), Vector3(-h, ih, -ih), Vector3(-h, ih, ih), Vector3(-h, -ih, ih), base_col.darkened(0.14))

	# Замыкаем фаски простым полноценным кубом чуть меньшего размера внутри, чтобы не было щелей,
	# либо строим чистый фасеточный куб без щелей:
	st.clear()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_flat_quad(st, Vector3(-h, h, -h), Vector3(h, h, -h), Vector3(h, h, h), Vector3(-h, h, h), top_col)
	_add_flat_quad(st, Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(h, -h, -h), Vector3(-h, -h, -h), base_col.darkened(0.24))
	_add_flat_quad(st, Vector3(-h, -h, h), Vector3(-h, h, h), Vector3(h, h, h), Vector3(h, -h, h), base_col)
	_add_flat_quad(st, Vector3(h, -h, -h), Vector3(h, h, -h), Vector3(-h, h, -h), Vector3(-h, -h, -h), base_col.darkened(0.10))
	_add_flat_quad(st, Vector3(h, -h, h), Vector3(h, h, h), Vector3(h, h, -h), Vector3(h, -h, -h), base_col.lightened(0.05))
	_add_flat_quad(st, Vector3(-h, -h, -h), Vector3(-h, h, -h), Vector3(-h, h, h), Vector3(-h, -h, h), base_col.darkened(0.16))

	st.set_material(mat)
	var mesh := st.commit()
	_block_mesh_cache[block_type] = mesh
	return mesh


static func _add_flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.001:
		n = Vector3.UP
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(c)

	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(c)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(d)


# ---------------------------------------------------------------------------
# Уровень 3: Миниатюра устанавливаемой постройки
# ---------------------------------------------------------------------------

static func _build_placeable_miniature(pscene: PackedScene) -> Node3D:
	if pscene == null:
		return null
	var raw := pscene.instantiate()
	if raw == null:
		return null

	var pivot := Node3D.new()
	pivot.name = "PlaceableMini"

	var visual_copy := Node3D.new()
	pivot.add_child(visual_copy)

	var bounds := {"has": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_extract_meshes_recursive(raw, Transform3D.IDENTITY, visual_copy, bounds)
	raw.free()

	if not bool(bounds["has"]):
		pivot.free()
		return null

	var bmin: Vector3 = bounds["min"]
	var bmax: Vector3 = bounds["max"]
	var size := bmax - bmin
	var max_dim := maxf(maxf(size.x, size.y), maxf(size.z, 0.001))
	var scale_factor := PLACEABLE_MAX_SIZE / max_dim
	var center := (bmin + bmax) * 0.5

	visual_copy.scale = Vector3.ONE * scale_factor
	visual_copy.position = -center * scale_factor + Vector3(3.0, 10.0, 7.0)
	return pivot


static func _extract_meshes_recursive(node: Node, acc_xf: Transform3D, out_parent: Node3D, bounds: Dictionary) -> void:
	var cur_xf := acc_xf
	if node is Node3D:
		cur_xf = acc_xf * (node as Node3D).transform

	if node is MeshInstance3D:
		var src := node as MeshInstance3D
		if src.mesh != null:
			var copy := MeshInstance3D.new()
			copy.mesh = src.mesh
			copy.transform = cur_xf
			copy.material_override = src.material_override
			for s_idx in src.get_surface_override_material_count():
				var sm := src.get_surface_override_material(s_idx)
				if sm != null:
					copy.set_surface_override_material(s_idx, sm)
			out_parent.add_child(copy)

			var aabb := src.mesh.get_aabb()
			for corner_idx in 8:
				var pt := cur_xf * aabb.get_endpoint(corner_idx)
				if not bool(bounds["has"]):
					bounds["min"] = pt
					bounds["max"] = pt
					bounds["has"] = true
				else:
					bounds["min"] = (bounds["min"] as Vector3).min(pt)
					bounds["max"] = (bounds["max"] as Vector3).max(pt)

	for child in node.get_children():
		_extract_meshes_recursive(child, cur_xf, out_parent, bounds)


# ---------------------------------------------------------------------------
# Уровень 4: Выдавленный в 3D объёмный спрайт из PNG-иконки
# ---------------------------------------------------------------------------

static func _build_extruded_icon_node(item_id: StringName, tex: Texture2D) -> Node3D:
	var mesh: ArrayMesh = _extruded_cache.get(item_id, null)
	if mesh == null:
		mesh = _create_extruded_icon_mesh(tex)
		if mesh != null:
			_extruded_cache[item_id] = mesh
	if mesh == null:
		return null

	var wrap := Node3D.new()
	wrap.name = "ExtrudedIcon"
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# Удобный хват в ладони: предмет выступает вперёд-вверх из кулака.
	mi.position = Vector3(2.0, 12.0, 5.0)
	mi.rotation_degrees = Vector3(0.0, 90.0, -25.0)
	wrap.add_child(mi)
	return wrap


static func _create_extruded_icon_mesh(tex: Texture2D) -> ArrayMesh:
	if tex == null:
		return null

	var hz := ICON_THICKNESS * 0.5
	var hs := ICON_HAND_SIZE * 0.5
	var array_mesh := ArrayMesh.new()

	# Поверхность 0: чёткие передняя и задняя пластины в полном разрешении текстуры.
	var st_face := SurfaceTool.new()
	st_face.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Передняя грань (+Z), UV: (0,0) верх-лево -> (-hs, +hs), (1,1) низ-право -> (+hs, -hs)
	_add_uv_quad(
		st_face,
		Vector3(-hs, hs, hz), Vector2(0, 0),
		Vector3(hs, hs, hz), Vector2(1, 0),
		Vector3(hs, -hs, hz), Vector2(1, 1),
		Vector3(-hs, -hs, hz), Vector2(0, 1),
		Vector3(0, 0, 1)
	)
	# Задняя грань (-Z)
	_add_uv_quad(
		st_face,
		Vector3(hs, hs, -hz), Vector2(1, 0),
		Vector3(-hs, hs, -hz), Vector2(0, 0),
		Vector3(-hs, -hs, -hz), Vector2(0, 1),
		Vector3(hs, -hs, -hz), Vector2(1, 1),
		Vector3(0, 0, -1)
	)

	var mat_face := StandardMaterial3D.new()
	mat_face.albedo_texture = tex
	mat_face.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat_face.alpha_scissor_threshold = ALPHA_THRESHOLD
	mat_face.roughness = 0.78
	mat_face.metallic = 0.08
	mat_face.cull_mode = BaseMaterial3D.CULL_BACK
	st_face.set_material(mat_face)
	st_face.commit(array_mesh)

	# Поверхность 1: объёмный 3D-обод по контуру непрозрачных пикселей.
	var img := tex.get_image()
	if img != null:
		var work := img.duplicate() as Image
		if work.is_compressed():
			work.decompress()
		work.resize(ICON_RIM_RES, ICON_RIM_RES, Image.INTERPOLATE_BILINEAR)

		var st_rim := SurfaceTool.new()
		st_rim.begin(Mesh.PRIMITIVE_TRIANGLES)
		var step := ICON_HAND_SIZE / float(ICON_RIM_RES)
		var rim_quads := 0

		for py in ICON_RIM_RES:
			for px in ICON_RIM_RES:
				var c := work.get_pixel(px, py)
				if c.a < ALPHA_THRESHOLD:
					continue
				var edge_col := Color(c.r * 0.86, c.g * 0.86, c.b * 0.86, 1.0)
				var x0 := -hs + float(px) * step
				var x1 := x0 + step
				var y_top := hs - float(py) * step
				var y_bot := y_top - step

				# Левая грань пикселя
				if px == 0 or work.get_pixel(px - 1, py).a < ALPHA_THRESHOLD:
					_add_flat_quad(
						st_rim,
						Vector3(x0, y_top, -hz), Vector3(x0, y_top, hz),
						Vector3(x0, y_bot, hz), Vector3(x0, y_bot, -hz),
						edge_col.darkened(0.08)
					)
					rim_quads += 1
				# Правая грань пикселя
				if px == ICON_RIM_RES - 1 or work.get_pixel(px + 1, py).a < ALPHA_THRESHOLD:
					_add_flat_quad(
						st_rim,
						Vector3(x1, y_top, hz), Vector3(x1, y_top, -hz),
						Vector3(x1, y_bot, -hz), Vector3(x1, y_bot, hz),
						edge_col.lightened(0.04)
					)
					rim_quads += 1
				# Верхняя грань пикселя
				if py == 0 or work.get_pixel(px, py - 1).a < ALPHA_THRESHOLD:
					_add_flat_quad(
						st_rim,
						Vector3(x0, y_top, -hz), Vector3(x1, y_top, -hz),
						Vector3(x1, y_top, hz), Vector3(x0, y_top, hz),
						edge_col.lightened(0.10)
					)
					rim_quads += 1
				# Нижняя грань пикселя
				if py == ICON_RIM_RES - 1 or work.get_pixel(px, py + 1).a < ALPHA_THRESHOLD:
					_add_flat_quad(
						st_rim,
						Vector3(x0, y_bot, hz), Vector3(x1, y_bot, hz),
						Vector3(x1, y_bot, -hz), Vector3(x0, y_bot, -hz),
						edge_col.darkened(0.18)
					)
					rim_quads += 1

		if rim_quads > 0:
			var mat_rim := StandardMaterial3D.new()
			mat_rim.vertex_color_use_as_albedo = true
			mat_rim.vertex_color_is_srgb = true
			mat_rim.roughness = 0.82
			mat_rim.metallic = 0.08
			st_rim.set_material(mat_rim)
			st_rim.commit(array_mesh)

	return array_mesh


static func _add_uv_quad(
	st: SurfaceTool,
	a: Vector3, uva: Vector2,
	b: Vector3, uvb: Vector2,
	c: Vector3, uvc: Vector2,
	d: Vector3, uvd: Vector2,
	n: Vector3
) -> void:
	st.set_normal(n)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(uvc)
	st.add_vertex(c)

	st.set_normal(n)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_normal(n)
	st.set_uv(uvd)
	st.add_vertex(d)


# ---------------------------------------------------------------------------
# Вспомогательная зачистка физики/теней
# ---------------------------------------------------------------------------

static func _strip_physics_and_scripts(node: Node) -> void:
	node.set_script(null)
	for child in node.get_children():
		if child is CollisionShape3D or child is CollisionPolygon3D or child is PhysicsBody3D or child is Area3D:
			node.remove_child(child)
			child.free()
		else:
			_strip_physics_and_scripts(child)


static func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)
