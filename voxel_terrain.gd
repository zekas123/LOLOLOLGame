extends Node3D
## Разрушаемый воксельный террейн в low-poly стиле.
##
## Воксели хранятся как один плоский массив (PackedByteArray). Поверхность
## строится не кубами, а алгоритмом Surface Nets: по сетке занятости вокселей
## находится сглаженная изоповерхность, а грани шейдятся плоско (flat shading) —
## получается low-poly рельеф, который при этом можно копать.
##
## Каждая колонка 16x16 вокселей — отдельный чанк (StaticBody3D с ArrayMesh
## и ConcavePolygonShape3D). При копании перестраиваются только затронутые чанки.

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const WOOD := 4

# 8 углов ячейки Surface Nets (в воксельных единицах).
const CORNER_POS := [
	Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1),
]
# 12 рёбер куба: пары индексов углов.
const EDGE_CORNERS := [
	[0, 1], [2, 3], [4, 5], [6, 7],
	[0, 2], [1, 3], [4, 6], [5, 7],
	[0, 4], [1, 5], [2, 6], [3, 7],
]

# Холмы в мировых координатах (X, Z) относительно центра террейна.
# height_cells — высота в вокселях поверх базовой поверхности.
const HILLS := [
	{"center": Vector2(-420.0, -420.0), "radius": 720.0, "height_cells": 13.0},
	{"center": Vector2(620.0, 380.0), "radius": 320.0, "height_cells": 4.0},
]

@export_group("Сетка")
## Размер одного вокселя в юнитах мира. Персонаж в проекте ~240 юнитов высотой.
@export var voxel_size: float = 36.0
@export_range(8, 256) var world_size_x: int = 80
@export_range(8, 256) var world_size_z: int = 80
@export_range(4, 128) var world_height: int = 24
@export_range(4, 64) var chunk_size: int = 16

@export_group("Генерация")
@export var noise_seed: int = 1337
@export var base_height_cells: int = 2
@export var noise_amplitude_cells: float = 0.45
@export var noise_frequency: float = 0.0012

@export_group("Разрушение")
## Радиус копа в вокселях. 1.2 убирает 7 блоков (центр + соседи по осям).
@export var dig_radius_voxels: float = 1.2

@export_group("Цвета")
@export var grass_color := Color(0.30, 0.60, 0.20)
@export var dirt_color := Color(0.36, 0.24, 0.14)
@export var stone_color := Color(0.44, 0.44, 0.46)

var _voxels := PackedByteArray()
var _stride_y := 0
var _stride_z := 0
var _chunks: Dictionary = {}
var _chunk_script: Script = preload("res://voxel_chunk.gd")
var _materials: Dictionary = {}  # тип вокселя -> StandardMaterial3D
var _surfaces: Dictionary = {}   # тип вокселя -> {verts, norms, cols, idx, faces}

var _grass_tex: Texture2D
var _dirt_tex: Texture2D
var _stone_tex: Texture2D
var _wood_tex: Texture2D

func _ready() -> void:
	# Загружаем текстуры блоков из texture/earth/ и создаём материалы.
	_grass_tex = preload("res://assets/textures/grass.png")
	_dirt_tex = preload("res://assets/textures/earth.png")
	_stone_tex = preload("res://assets/textures/stone.png")
	_wood_tex = preload("res://assets/textures/wood.png")

	_materials = {
		GRASS: _make_material(_grass_tex),
		DIRT: _make_material(_dirt_tex),
		STONE: _make_material(_stone_tex),
		WOOD: _make_material(_wood_tex),
	}

	var t0 := Time.get_ticks_msec()
	_generate_world()
	_create_chunks()
	print("[VoxelTerrain] чанков: %d, вокселей: %d, генерация: %d мс" % [
		_chunks.size(), _voxels.size(), Time.get_ticks_msec() - t0
	])

func _make_material(tex: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture = tex
	mat.roughness = 0.95
	mat.metallic = 0.0
	return mat

# ---------------------------------------------------------------------------
# Генерация
# ---------------------------------------------------------------------------

func _generate_world() -> void:
	var dx := world_size_x + 2
	var dy := world_height + 2
	var dz := world_size_z + 2
	_stride_y = dx
	_stride_z = dx * dy
	_voxels = PackedByteArray()
	_voxels.resize(_stride_z * dz)

	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = noise_frequency
	noise.fractal_octaves = 2

	var half_x := world_size_x * 0.5
	var half_z := world_size_z * 0.5

	for z in world_size_z:
		var wz := (z - half_z + 0.5) * voxel_size
		for x in world_size_x:
			var wx := (x - half_x + 0.5) * voxel_size
			var h := float(base_height_cells)
			h += noise.get_noise_2d(wx, wz) * noise_amplitude_cells

			for hill in HILLS:
				var d: float = Vector2(wx, wz).distance_to(hill.center)
				if d < hill.radius:
					var t: float = 1.0 - d / hill.radius
					t = t * t * (3.0 - 2.0 * t) # smoothstep — плавные склоны
					h += hill.height_cells * t

			var top := clampi(int(round(h)), 1, world_height - 1)
			for y in top:
				var type := STONE
				if y == top - 1:
					type = GRASS
				elif y >= top - 3:
					type = DIRT
				_voxels[(x + 1) + _stride_y * (y + 1) + _stride_z * (z + 1)] = type

func _create_chunks() -> void:
	var count_x := int(ceil(float(world_size_x) / chunk_size))
	var count_z := int(ceil(float(world_size_z) / chunk_size))
	for cz in count_z:
		for cx in count_x:
			var chunk = _chunk_script.new()
			chunk.name = "Chunk_%d_%d" % [cx, cz]
			chunk.position = Vector3(
				(cx * chunk_size - world_size_x * 0.5) * voxel_size,
				0.0,
				(cz * chunk_size - world_size_z * 0.5) * voxel_size)
			chunk.setup(self, Vector2i(cx, cz), _materials)
			add_child(chunk)
			_chunks[Vector2i(cx, cz)] = chunk
			chunk.rebuild()

# ---------------------------------------------------------------------------
# Low-poly поверхность (Surface Nets)
# ---------------------------------------------------------------------------

func build_chunk_arrays(coord: Vector2i) -> Dictionary:
	self._surfaces = {}

	var base_x := coord.x * chunk_size
	var base_z := coord.y * chunk_size
	var end_x := mini(base_x + chunk_size, world_size_x)
	var end_z := mini(base_z + chunk_size, world_size_z)

	# 1. Вершины ячеек (нужен запас в 1 ячейку для квадов на границе чанка,
	#    а по краям мира ячейка -1 замыкает стенку, чтобы не было дырки).
	var cells := {}
	var min_cx := base_x - 1
	var max_cx := mini(end_x - 1, world_size_x - 1)
	var min_cz := base_z - 1
	var max_cz := mini(end_z - 1, world_size_z - 1)
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			for cy in range(-1, world_height):
				var vert = _surface_vertex(cx, cy, cz, base_x, base_z)
				if vert != null:
					cells[Vector3i(cx, cy, cz)] = vert

	# 2. Квады по рёбрам, где меняется "твёрдый/воздух".
	# Каждое ребро обрабатывается ровно один раз — чанком, которому оно принадлежит.
	var vox := _voxels
	var sy := _stride_y
	var sz := _stride_z
	var h := world_height

	for z in range(base_z, end_z):
		for x in range(base_x, end_x):
			for y in h:
				var i := (x + 1) + sy * (y + 1) + sz * (z + 1)
				var s0 := vox[i] != AIR

				# Ребро по X.
				if s0 != (vox[i + 1] != AIR):
					var c00 = _cell(cells, x, y - 1, z - 1)
					var c10 = _cell(cells, x, y, z - 1)
					var c11 = _cell(cells, x, y, z)
					var c01 = _cell(cells, x, y - 1, z)
					if c00 != null and c10 != null and c11 != null and c01 != null:
						var quad := [c00, c10, c11, c01]
						if s0:
							quad = [c00, c01, c11, c10]
						var btype := int(c00[2]) if c00.size() > 2 else STONE
						_emit_quad(self._surfaces, btype, quad,
							Vector3(1, 0, 0) if s0 else Vector3(-1, 0, 0))

				# Ребро по Y.
				if s0 != (vox[i + sy] != AIR):
					var c00 = _cell(cells, x - 1, y, z - 1)
					var c10 = _cell(cells, x, y, z - 1)
					var c11 = _cell(cells, x, y, z)
					var c01 = _cell(cells, x - 1, y, z)
					if c00 != null and c10 != null and c11 != null and c01 != null:
						var quad := [c00, c10, c11, c01]
						if not s0:
							quad = [c00, c01, c11, c10]
						var btype := int(c00[2]) if c00.size() > 2 else STONE
						_emit_quad(self._surfaces, btype, quad,
							Vector3(0, 1, 0) if s0 else Vector3(0, -1, 0))

				# Ребро по Z.
				if s0 != (vox[i + sz] != AIR):
					var c00 = _cell(cells, x - 1, y - 1, z)
					var c10 = _cell(cells, x, y - 1, z)
					var c11 = _cell(cells, x, y, z)
					var c01 = _cell(cells, x - 1, y, z)
					if c00 != null and c10 != null and c11 != null and c01 != null:
						var quad := [c00, c10, c11, c01]
						if s0:
							quad = [c00, c01, c11, c10]
						var btype := int(c00[2]) if c00.size() > 2 else STONE
						_emit_quad(self._surfaces, btype, quad,
							Vector3(0, 0, 1) if s0 else Vector3(0, 0, -1))

	# Конвертируем обычные Array в Packed для ArrayMesh.
	var packed := {}
	for type in self._surfaces.keys():
		var s := self._surfaces[type] as Dictionary
		packed[type] = {
			"vertices": PackedVector3Array(s["verts"]),
			"normals": PackedVector3Array(s["norms"]),
			"colors": PackedColorArray(s["cols"]),
			"indices": PackedInt32Array(s["idx"]),
			"faces": PackedVector3Array(s["faces"]),
		}
	return packed

## Вершина ячейки Surface Nets: среднее точек пересечения рёбер куба.
## Возвращает [позиция в локальных координатах чанка, цвет] или null.
func _surface_vertex(cx: int, cy: int, cz: int, base_x: int, base_z: int):
	var vox := _voxels
	var sy := _stride_y
	var sz := _stride_z
	var i0 := (cx + 1) + sy * (cy + 1) + sz * (cz + 1)

	# Битовая маска твёрдых углов (8 бит).
	var mask := 0
	if vox[i0] != AIR: mask |= 1
	if vox[i0 + 1] != AIR: mask |= 2
	if vox[i0 + sy] != AIR: mask |= 4
	if vox[i0 + 1 + sy] != AIR: mask |= 8
	if vox[i0 + sz] != AIR: mask |= 16
	if vox[i0 + 1 + sz] != AIR: mask |= 32
	if vox[i0 + sy + sz] != AIR: mask |= 64
	if vox[i0 + 1 + sy + sz] != AIR: mask |= 128
	if mask == 0 or mask == 255:
		return null

	var sum := Vector3.ZERO
	var count := 0
	for ec in EDGE_CORNERS:
		var a: int = ec[0]
		var b: int = ec[1]
		if ((mask >> a) & 1) != ((mask >> b) & 1):
			sum += (CORNER_POS[a] + CORNER_POS[b]) * 0.5
			count += 1

	var avg: Vector3 = sum / float(count)

	# Смещение на полвокселя: выборки трактуются как центры блоков.
	var pos := Vector3(
		(cx + avg.x - base_x + 0.5) * voxel_size,
		(cy + avg.y + 0.5) * voxel_size,
		(cz + avg.z - base_z + 0.5) * voxel_size)

	# Цвет берём у самого верхнего твёрдого угла: трава сверху, земля/камень ниже.
	var type := STONE
	if mask & 128:
		type = vox[i0 + 1 + sy + sz]
	elif mask & 64:
		type = vox[i0 + sy + sz]
	elif mask & 8:
		type = vox[i0 + 1 + sy]
	elif mask & 4:
		type = vox[i0 + sy]
	elif mask & 32:
		type = vox[i0 + 1 + sz]
	elif mask & 16:
		type = vox[i0 + sz]
	elif mask & 2:
		type = vox[i0 + 1]
	else:
		type = vox[i0]

	var base := stone_color
	if type == GRASS:
		base = grass_color
	elif type == DIRT:
		base = dirt_color
	var tint := _voxel_tint(cx, cy, cz)
	return [pos, Color(base.r * tint, base.g * tint, base.b * tint, 1.0), type]

func _cell(cells: Dictionary, cx: int, cy: int, cz: int):
	return cells.get(Vector3i(cx, cy, cz))

## Собирает квад из 4 ячеек. Каждый треугольник ориентируем отдельно:
## скрученный квад иначе дал бы грань, смотрящую внутрь, и дырку в меше.
func _emit_quad(
	surfaces: Dictionary,
	type: int,
	quad: Array,
	expected: Vector3
) -> void:
	var surf := _get_or_create_surface(surfaces, type)
	_emit_triangle(surf, quad[0], quad[1], quad[2], expected)
	_emit_triangle(surf, quad[0], quad[2], quad[3], expected)

func _get_or_create_surface(surfaces: Dictionary, type: int) -> Dictionary:
	if not surfaces.has(type):
		surfaces[type] = {
			"verts": [],
			"norms": [],
			"cols": [],
			"idx": [],
			"faces": [],
		}
	return surfaces[type]

func _emit_triangle(
	surf: Dictionary,
	p0: Array,
	p1: Array,
	p2: Array,
	expected: Vector3
) -> void:
	var a: Vector3 = p0[0]
	var b: Vector3 = p1[0]
	var c: Vector3 = p2[0]
	var col_a: Color = p0[1]
	var col_b: Color = p1[1]
	var col_c: Color = p2[1]

	var cross := (c - a).cross(b - a)
	if cross.length_squared() < 0.0001:
		return # вырожденный треугольник: нормаль не определена, пикселей нет

	if cross.dot(expected) < 0.0:
		# Разворачиваем обход треугольника, чтобы он смотрел наружу.
		var tmp_p := b
		b = c
		c = tmp_p
		var tmp_c := col_b
		col_b = col_c
		col_c = tmp_c
		cross = -cross

	var n := cross.normalized()
	surf["verts"].append(a)
	surf["norms"].append(n)
	surf["cols"].append(col_a)
	surf["verts"].append(b)
	surf["norms"].append(n)
	surf["cols"].append(col_b)
	surf["verts"].append(c)
	surf["norms"].append(n)
	surf["cols"].append(col_c)
	var start := int(surf["verts"].size()) - 3
	for k in 3:
		var idx := start + k
		surf["idx"].append(idx)
		surf["faces"].append(surf["verts"][idx])

func _voxel_tint(x: int, y: int, z: int) -> float:
	# Дешёвый детерминированный шум, чтобы грани не были одного цвета.
	var n := x * 374761393 + y * 668265263 + z * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return 0.95 + float(absi(n) % 1000) * 0.0001

# ---------------------------------------------------------------------------
# Взаимодействие (вызывается из voxel_chunk.gd / character.gd)
# ---------------------------------------------------------------------------

## Ломает воксели вокруг точки попадания.
## allowed_types — какие типы вокселей разрешено убирать (пустой массив = любые).
## Возвращает словарь {тип вокселя: количество} — что именно выпало.
func dig_at(world_point: Vector3, world_normal: Vector3, allowed_types: Array = []) -> Dictionary:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	# Сдвигаемся внутрь блока, в который попал луч.
	var center := _to_voxel(local_point - local_normal * voxel_size * 0.5)

	var dirty := {}
	var loot := {}
	var r := dig_radius_voxels
	var r2 := r * r
	var reach := int(ceil(r))
	for dy in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				if dx * dx + dy * dy + dz * dz > r2:
					continue
				var v := center + Vector3i(dx, dy, dz)
				var type := _clear_voxel(v, allowed_types)
				if type != AIR:
					loot[type] = int(loot.get(type, 0)) + 1
					_mark_dirty(dirty, v)

	_rebuild_dirty(dirty)
	_give_loot(loot)
	return loot

## Тип вокселя, в который попал бы удар (без изменения мира).
func get_voxel_type_at(world_point: Vector3, world_normal: Vector3) -> int:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var v := _to_voxel(local_point - local_normal * voxel_size * 0.5)
	if not _in_bounds(v):
		return AIR
	return _voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)]

## Ставит блок заданного типа к внешней стороне грани, в которую попал луч.
func place_at(world_point: Vector3, world_normal: Vector3, block_type: int = GRASS) -> bool:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var v := _to_voxel(local_point + local_normal * voxel_size * 0.5)
	if not _set_voxel(v, block_type):
		return false

	var dirty := {}
	_mark_dirty(dirty, v)
	_rebuild_dirty(dirty)
	return true

## Отдаёт добычу в хотбар игрока. Земля и трава считаются «землёй».
func _give_loot(loot: Dictionary) -> void:
	if loot.is_empty():
		return
	var hotbar := _find_hotbar(get_tree().root)
	if hotbar == null or not hotbar.has_method("add_item"):
		return

	var earth := int(loot.get(GRASS, 0)) + int(loot.get(DIRT, 0))
	if earth > 0:
		hotbar.add_item(&"earth", earth)
	var stone := int(loot.get(STONE, 0))
	if stone > 0:
		hotbar.add_item(&"stone", stone)
	var wood := int(loot.get(WOOD, 0))
	if wood > 0:
		hotbar.add_item(&"wood", wood)

## Ищет HUD-хотбар по всему дереву сцены (он может быть где угодно).
func _find_hotbar(node: Node) -> Node:
	if node == null:
		return null
	if node.name == "Hotbar" and node.has_method("add_item"):
		return node
	for child in node.get_children():
		var found := _find_hotbar(child)
		if found != null:
			return found
	return null

## Проверка для тестов/отладки: есть ли блок в мировых координатах.
func is_solid_world(world_point: Vector3) -> bool:
	var v := _to_voxel(to_local(world_point))
	if not _in_bounds(v):
		return false
	return _voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)] != AIR

# ---------------------------------------------------------------------------
# Внутренние утилиты
# ---------------------------------------------------------------------------

func _to_voxel(local_point: Vector3) -> Vector3i:
	return Vector3i(
		floori(local_point.x / voxel_size + world_size_x * 0.5),
		floori(local_point.y / voxel_size),
		floori(local_point.z / voxel_size + world_size_z * 0.5))

func _in_bounds(v: Vector3i) -> bool:
	return v.x >= 0 and v.x < world_size_x \
		and v.y >= 0 and v.y < world_height \
		and v.z >= 0 and v.z < world_size_z

## Убирает воксель, если его тип разрешён инструментом.
## Возвращает тип убранного вокселя или AIR, если убирать было нечего.
func _clear_voxel(v: Vector3i, allowed_types: Array = []) -> int:
	if not _in_bounds(v):
		return AIR
	var i := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
	var type := _voxels[i]
	if type == AIR:
		return AIR
	if not allowed_types.is_empty() and type not in allowed_types:
		return AIR
	_voxels[i] = AIR
	return type

func _set_voxel(v: Vector3i, type: int) -> bool:
	if not _in_bounds(v):
		return false
	var i := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
	if _voxels[i] != AIR:
		return false
	_voxels[i] = type
	return true

func _mark_dirty(dirty: Dictionary, v: Vector3i) -> void:
	# Пересобираем свой чанк; соседний — только если блок лежал на его границе.
	var cx := int(v.x / chunk_size)
	var cz := int(v.z / chunk_size)
	_add_dirty(dirty, Vector2i(cx, cz))

	var lx := v.x - cx * chunk_size
	var lz := v.z - cz * chunk_size
	if lx == 0:
		_add_dirty(dirty, Vector2i(cx - 1, cz))
	elif lx == chunk_size - 1:
		_add_dirty(dirty, Vector2i(cx + 1, cz))
	if lz == 0:
		_add_dirty(dirty, Vector2i(cx, cz - 1))
	elif lz == chunk_size - 1:
		_add_dirty(dirty, Vector2i(cx, cz + 1))

func _add_dirty(dirty: Dictionary, key: Vector2i) -> void:
	if _chunks.has(key):
		dirty[key] = true

func _rebuild_dirty(dirty: Dictionary) -> void:
	for key in dirty:
		var chunk = _chunks.get(key)
		if chunk != null:
			chunk.rebuild()
