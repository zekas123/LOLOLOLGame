@tool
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
##
## Типы вокселей: 0 — воздух, 1 — трава, 2 — земля, 3 — камень, 4 — дерево,
## 5..11 — руды (уголь, железо, золото, алмаз, рубин, изумруд, серебро),
## 12 — бедрок (несокрушимый пол на дне мира).

## Излучается, когда террейн полностью сгенерирован и все чанки построены.
signal build_done

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const WOOD := 4
# Руды. Живут только внутри камня, добываются киркой.
const COAL := 5
const IRON := 6
const GOLD := 7
const DIAMOND := 8
const RUBY := 9
const EMERALD := 10
const SILVER := 11
## Несокрушимый пол на дне мира. Добыть его нельзя, он держит игрока
## внутри мира и не даёт провалиться в пустоту.
const BEDROCK := 12
const COPPER := 13

## Все типы руд — удобно для проверок и настроек инструментов.
const ORE_TYPES := [COAL, COPPER, IRON, GOLD, DIAMOND, RUBY, EMERALD, SILVER]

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
	{"center": Vector2(-3500.0, -2600.0), "radius": 4200.0, "height_cells": 9.0},
	{"center": Vector2(4000.0, 1800.0), "radius": 3200.0, "height_cells": 7.0},
	{"center": Vector2(800.0, -4600.0), "radius": 2600.0, "height_cells": 5.0},
]

@export_group("Сетка")
## Размер одного вокселя в юнитах мира. Персонаж в проекте 240 юнитов высотой,
## поэтому блок 100 — примерно по пояс (как в Minecraft).
@export var voxel_size: float = 100.0
@export_range(8, 512) var world_size_x: int = 192
@export_range(8, 512) var world_size_z: int = 192
@export_range(4, 256) var world_height: int = 80
@export_range(4, 64) var chunk_size: int = 16

@export_group("Генерация")
@export var noise_seed: int = 1337
@export var base_height_cells: int = 3
@export var noise_amplitude_cells: float = 3.5
@export var noise_frequency: float = 0.0003
## Плоский мир как «суперплоский» в Minecraft: ровная трава без холмов и гор.
@export var flat_world: bool = false
## Высота плоского мира в вокселях (верхний слой — трава).
@export_range(2, 256) var flat_height_cells: int = 16
## Толщина несокрушимого бедрока на дне мира (0 — без бедрока).
@export_range(0, 32) var bedrock_layers: int = 0

@export_group("Границы мира")
## Невидимые стены по периметру мира: игрок не может выйти за край
## и упасть в пустоту, даже если прокопает боковую стену.
@export var world_borders: bool = true
## Отступ стен внутрь мира в вокселях. Если стена стоит ровно по кромке,
## игрок прижимается к ней, камера упирается в стену и near-plane
## проваливается в тонкую внешнюю оболочку меша — видно руды внутри.
## Небольшой отступ не даёт подойти к кромке вплотную.
@export_range(0, 16) var border_inset_cells: int = 3

@export_group("Горы")
## Частота маски: где вообще будут горы (меньше = крупнее регионы).
@export var mountain_mask_frequency: float = 0.00012
## Порог маски: ниже — равнина, выше — горы. Больше = гор меньше.
@export_range(-1.0, 1.0) var mountain_mask_threshold: float = 0.2
## Максимальная высота гор в вокселях.
@export var mountain_height_cells: float = 55.0
## Частота хребтового шума: форма склонов и пиков.
@export var mountain_frequency: float = 0.00022
## Острота пиков: больше = острее.
@export var mountain_roughness: float = 1.2

@export_group("Детализация")
## Во сколько раз мельче делить каждый «авторский» блок: 1 — как раньше (блок 100 юнитов),
## 2 — блок 50, 3 — блок ~33. Размеры мира, высоты гор, глубины руд и радиус копки
## пересчитываются автоматически, так что мир остаётся тем же по размеру, но гладче.
## В редакторе всегда работает как 1 (кисть и `edits` живут в авторской сетке).
@export_range(1, 3) var detail_level: int = 2
## Физический размер жил руд относительно прежнего (меньше = мельче залежи).
@export_range(0.3, 1.5, 0.05) var ore_vein_size_scale: float = 0.8
## Во сколько раз больше жил (компенсирует их меньший размер).
@export_range(0.3, 3.0, 0.05) var ore_density_scale: float = 1.4

@export_group("Разрушение")
## Радиус копа в вокселях. 1.2 убирает 7 блоков (центр + соседи по осям).
@export var dig_radius_voxels: float = 1.2

@export_group("Цвета")
@export var grass_color := Color(0.30, 0.60, 0.20)
@export var dirt_color := Color(0.36, 0.24, 0.14)
@export var stone_color := Color(0.44, 0.44, 0.46)
@export var wood_color := Color(0.55, 0.35, 0.20)
@export var coal_color := Color(0.14, 0.14, 0.17)
@export var copper_color := Color(0.85, 0.43, 0.22)
@export var iron_color := Color(0.78, 0.55, 0.33)
@export var gold_color := Color(0.96, 0.78, 0.18)
@export var diamond_color := Color(0.35, 0.86, 0.96)
@export var ruby_color := Color(0.86, 0.14, 0.20)
@export var emerald_color := Color(0.18, 0.86, 0.44)
@export var silver_color := Color(0.86, 0.88, 0.92)
@export var bedrock_color := Color(0.12, 0.12, 0.14)

@export_group("Руды")
## Сколько жил каждого типа пытаться разместить в мире.
@export var ore_veins_coal: int = 320
@export var ore_veins_copper: int = 290
@export var ore_veins_iron: int = 260
@export var ore_veins_silver: int = 130
@export var ore_veins_gold: int = 120
@export var ore_veins_ruby: int = 90
@export var ore_veins_emerald: int = 80
@export var ore_veins_diamond: int = 55

## Пресеты миров — чтобы не править каждый параметр вручную.
## Обычный — холмы и горы как сейчас.
## Плоский — суперплоский мир (ровная трава, без гор).
## Шахта — тонкий слой земли под землёй, много руд близко к поверхности.
## Горы — почти вся поверхность — высокие горы.
enum WorldPreset { NORMAL, FLAT, MINING, MOUNTAINS }
const WORLD_PRESET_NAMES := ["Обычный", "Плоский", "Шахта", "Горы"]

@export_group("Пресеты миров")
@export var world_preset: WorldPreset = WorldPreset.NORMAL
## Кнопка в инспекторе: применить выбранный пресет к параметрам террейна.
## После этого нажми «Перегенерировать террейн», чтобы увидеть результат.
@export_tool_button("Применить пресет мира") var _apply_preset_button = _apply_world_preset

## Настраивает все параметры под выбранный пресет. Можно менять в инспекторе
## и нажимать кнопку — не нужно править project.godot и переключать сцены.
func _apply_world_preset() -> void:
	match world_preset:
		WorldPreset.NORMAL:
			flat_world = false
			bedrock_layers = 0
			world_size_x = 192
			world_size_z = 192
			world_height = 80
			flat_height_cells = 16
			noise_seed = 1337
			base_height_cells = 3
			noise_amplitude_cells = 3.5
			mountain_mask_frequency = 0.00012
			mountain_mask_threshold = 0.2
			mountain_height_cells = 55.0
			mountain_frequency = 0.00022
			mountain_roughness = 1.2
			ore_veins_coal = 320
			ore_veins_copper = 290
			ore_veins_iron = 260
			ore_veins_silver = 130
			ore_veins_gold = 120
			ore_veins_ruby = 90
			ore_veins_emerald = 80
			ore_veins_diamond = 55
		WorldPreset.FLAT:
			flat_world = true
			bedrock_layers = 0
			world_size_x = 192
			world_size_z = 192
			world_height = 80
			flat_height_cells = 16
			noise_seed = 1337
			base_height_cells = 3
			noise_amplitude_cells = 0.0
			mountain_mask_frequency = 0.00012
			mountain_mask_threshold = 1.0
			mountain_height_cells = 0.0
			ore_veins_coal = 160
			ore_veins_copper = 145
			ore_veins_iron = 130
			ore_veins_silver = 65
			ore_veins_gold = 60
			ore_veins_ruby = 45
			ore_veins_emerald = 40
			ore_veins_diamond = 28
		WorldPreset.MINING:
			flat_world = true
			world_size_x = 224
			world_size_z = 224
			world_height = 112
			flat_height_cells = 96
			bedrock_layers = 4
			noise_seed = 777
			base_height_cells = 2
			noise_amplitude_cells = 0.0
			mountain_mask_frequency = 0.00012
			mountain_mask_threshold = 1.0
			mountain_height_cells = 0.0
			# Руды по всей глубине шахты.
			ore_veins_coal = 1600
			ore_veins_copper = 1450
			ore_veins_iron = 1300
			ore_veins_silver = 650
			ore_veins_gold = 600
			ore_veins_ruby = 450
			ore_veins_emerald = 400
			ore_veins_diamond = 275
		WorldPreset.MOUNTAINS:
			flat_world = false
			bedrock_layers = 0
			world_size_x = 192
			world_size_z = 192
			world_height = 80
			flat_height_cells = 16
			noise_seed = 4242
			base_height_cells = 5
			noise_amplitude_cells = 6.0
			mountain_mask_frequency = 0.00008
			mountain_mask_threshold = -0.1
			mountain_height_cells = 70.0
			mountain_frequency = 0.00018
			mountain_roughness = 1.4
			ore_veins_coal = 200
			ore_veins_copper = 190
			ore_veins_iron = 180
			ore_veins_silver = 100
			ore_veins_gold = 80
			ore_veins_ruby = 60
			ore_veins_emerald = 50
			ore_veins_diamond = 30

@export_group("Редактор")
## Кнопка в инспекторе: пересобрать террейн после изменения параметров выше.
@export_tool_button("Перегенерировать террейн") var _regenerate_button = _build_all
## Правки, сделанные кистью в редакторе. Сохраняются вместе со сценой.
## Ключ — координата вокселя (Vector3i), значение — тип (0 = воздух).
@export var edits: Dictionary = {}
## Кнопка в инспекторе: стереть все правки и вернуть процедурный террейн.
@export_tool_button("Очистить правки") var _clear_edits_button = clear_edits

var _voxels := PackedByteArray()
var _base_voxels := PackedByteArray()

## Текущий коэффициент детализации (1 в редакторе, `detail_level` в игре).
var _k := 1
## Допуск неровности площадки под постройки в вокселях (на мелкой сетке ослабляется).
var placement_flat_tolerance := 0
## Исходные (авторские) параметры сетки, чтобы пересчёт был идемпотентным.
var _auth: Dictionary = {}
## Кэш колонок: индекс верхнего вокселя (-1 если пусто) и длина сплошного столба от дна.
## С его помощью сканируем только «живые» ячейки у поверхности, а не весь объём.
var _col_top := PackedInt32Array()
var _col_run := PackedInt32Array()
## Накопитель дроба добычи: при мелких вокселях 1 предмет = k³ вокселей.
var _loot_carry: Dictionary = {}

# Многопоточная генерация.
var _mutex := Mutex.new()
var _gp: Dictionary = {}
var _gen_rows: Array = []
var _n_hills: FastNoiseLite
var _n_mask: FastNoiseLite
var _n_ridge: FastNoiseLite
var _chunk_coords: Array[Vector2i] = []
var _chunk_results: Array = []
var _active_task_id: int = -1


func _exit_tree() -> void:
	if _active_task_id >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_active_task_id)
		_active_task_id = -1
## Флаг: террейн полностью сгенерирован (чтобы корень сцены знал, когда скрыть загрузку).
var _build_completed := false
var _stride_y := 0
var _stride_z := 0
var _chunks: Dictionary = {}
var _chunk_script: Script = preload("res://src/voxel/voxel_chunk.gd")
var _material: StandardMaterial3D

func _ready() -> void:
	# Откладываем генерацию на следующий кадр, чтобы WorldRoot успел
	# показать экран загрузки перед подъезжанием зависания на генерацию.
	call_deferred("_build_all")

## Пересчитывает «авторские» параметры под `detail_level` (только в игре).
func _apply_detail() -> void:
	if Engine.is_editor_hint():
		_k = 1
		placement_flat_tolerance = 0
		return
	if _auth.is_empty():
		_auth = {
			"voxel_size": voxel_size,
			"world_size_x": world_size_x,
			"world_size_z": world_size_z,
			"world_height": world_height,
			"base_height_cells": base_height_cells,
			"noise_amplitude_cells": noise_amplitude_cells,
			"flat_height_cells": flat_height_cells,
			"bedrock_layers": bedrock_layers,
			"border_inset_cells": border_inset_cells,
			"mountain_height_cells": mountain_height_cells,
			"dig_radius_voxels": dig_radius_voxels,
		}
	_k = clampi(detail_level, 1, 3)
	var k := float(_k)
	voxel_size = float(_auth["voxel_size"]) / k
	world_size_x = int(_auth["world_size_x"]) * _k
	world_size_z = int(_auth["world_size_z"]) * _k
	world_height = int(_auth["world_height"]) * _k
	base_height_cells = int(_auth["base_height_cells"]) * _k
	noise_amplitude_cells = float(_auth["noise_amplitude_cells"]) * k
	flat_height_cells = int(_auth["flat_height_cells"]) * _k
	bedrock_layers = int(_auth["bedrock_layers"]) * _k
	border_inset_cells = int(_auth["border_inset_cells"]) * _k
	mountain_height_cells = float(_auth["mountain_height_cells"]) * k
	# Мелкое точечное копание (не масштабируем радиус на k, чтобы не вырывать огромные ямы).
	dig_radius_voxels = 1.0 if _k >= 2 else float(_auth["dig_radius_voxels"])
	placement_flat_tolerance = _k - 1


## Строит (или перестраивает) весь террейн. Работает и в игре, и в редакторе.
## В игре генерация и сборка мешей идут в потоках и отдают кадры, чтобы
## экран загрузки не зависал. В редакторе всё выполняется синхронно.
func _build_all() -> void:
	# Отложенный вызов мог прийти уже после закрытия/перезагрузки сцены.
	if not is_inside_tree():
		return
	_build_completed = false
	_apply_detail()

	# Один материал для всего террейна — плоские вершинные цвета без текстур.
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.95
	_material.metallic = 0.0

	_clear_chunks()
	_clear_borders()
	_loot_carry.clear()
	var t0 := Time.get_ticks_msec()
	await _generate_world()
	if not is_inside_tree():
		return
	_apply_edits()
	var t1 := Time.get_ticks_msec()
	await _create_chunks()
	if not is_inside_tree():
		return
	_create_borders()
	# Деревья и прочие объекты с tree_snap.gd переезжают на новую высоту рельефа.
	get_tree().call_group("terrain_snap", "_snap")
	if not Engine.is_editor_hint():
		print("[VoxelTerrain] detail x%d, чанков: %d, вокселей: %d, мир: %d мс, меши: %d мс" % [
			_k, _chunks.size(), _voxels.size(), t1 - t0, Time.get_ticks_msec() - t1
		])
	build_done.emit()
	_build_completed = true


## Возвращает true, если террейн уже полностью сгенерирован (чанки построены).
func is_build_completed() -> bool:
	return _build_completed

## Убирает ранее созданные чанки, чтобы при пересборке не было дублей.
func _clear_chunks() -> void:
	for child in get_children():
		if child.name.begins_with("Chunk_"):
			remove_child(child)
			child.free()
	_chunks.clear()

## Убирает невидимые стены границ мира перед пересборкой.
func _clear_borders() -> void:
	for child in get_children():
		if child.name.begins_with("WorldBorder_"):
			remove_child(child)
			child.free()

## Невидимые стены по периметру мира. Террейн снаружи выглядит как
## отвесная скала, но если игрок прокопает её сбоку, стены не дадут
## выйти за край и упасть в пустоту. Высота с запасом — над миром
## нельзя перепрыгнуть даже с построенной башни.
func _create_borders() -> void:
	# В редакторе стены не нужны: они невидимы, но мешают кисти и засоряют
	# дерево сцены. В игре создаются всегда.
	if Engine.is_editor_hint() or not world_borders:
		return

	var half_x := world_size_x * voxel_size * 0.5
	var half_z := world_size_z * voxel_size * 0.5
	var thickness := voxel_size * 2.0
	# Отступ внутрь: у самой кромки камера вжимается в стену и сквозь
	# near-plane видит руды внутри террейна. Сдвигаем стены внутрь, чтобы
	# игрок (а значит и камера) не мог подойти к кромке вплотную.
	var inset := float(border_inset_cells) * voxel_size
	var inner_x := maxf(voxel_size, half_x - inset)
	var inner_z := maxf(voxel_size, half_z - inset)
	var bottom := -voxel_size * 10.0
	var top := world_height * voxel_size + voxel_size * 30.0
	var height := top - bottom
	var center_y := (top + bottom) * 0.5
	var span_x := world_size_x * voxel_size + thickness * 2.0
	var span_z := world_size_z * voxel_size + thickness * 2.0

	_add_border("WorldBorder_XNeg",
		Vector3(thickness, height, span_z),
		Vector3(-inner_x - thickness * 0.5, center_y, 0.0))
	_add_border("WorldBorder_XPos",
		Vector3(thickness, height, span_z),
		Vector3(inner_x + thickness * 0.5, center_y, 0.0))
	_add_border("WorldBorder_ZNeg",
		Vector3(span_x, height, thickness),
		Vector3(0.0, center_y, -inner_z - thickness * 0.5))
	_add_border("WorldBorder_ZPos",
		Vector3(span_x, height, thickness),
		Vector3(0.0, center_y, inner_z + thickness * 0.5))

## Создаёт одну невидимую стену-коллайдер.
func _add_border(border_name: String, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = border_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)

# ---------------------------------------------------------------------------
# Генерация
# ---------------------------------------------------------------------------

## Запускает набор задач в пуле потоков. В игре отдаёт кадры, пока потоки работают.
func _run_group(task: Callable, count: int) -> void:
	if count <= 0:
		return
	var tid := WorkerThreadPool.add_group_task(task, count, -1, true, "voxel_terrain")
	_active_task_id = tid
	if not Engine.is_editor_hint() and is_inside_tree():
		while not WorkerThreadPool.is_group_task_completed(tid):
			if not is_inside_tree():
				break
			await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(tid)
	if _active_task_id == tid:
		_active_task_id = -1


func _generate_world() -> void:
	var dx := world_size_x + 2
	var dy := world_height + 2
	var dz := world_size_z + 2
	_stride_y = dx
	_stride_z = dx * dy

	# Мягкие волны равнины.
	_n_hills = FastNoiseLite.new()
	_n_hills.seed = noise_seed
	_n_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_hills.frequency = noise_frequency
	_n_hills.fractal_octaves = 3

	# Маска: в каких регионах мира вообще поднимаются горы.
	_n_mask = FastNoiseLite.new()
	_n_mask.seed = noise_seed + 101
	_n_mask.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_mask.frequency = mountain_mask_frequency
	_n_mask.fractal_octaves = 2

	# Хребтовый шум: форма склонов и пиков.
	_n_ridge = FastNoiseLite.new()
	_n_ridge.seed = noise_seed + 202
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ridge.frequency = mountain_frequency
	_n_ridge.fractal_octaves = 4

	# Бедрок не должен занимать весь мир, даже при маленькой высоте.
	var layers := mini(bedrock_layers, world_height - 2)
	var min_top := maxi(1, layers + 1)
	var dirt_depth := 3 * _k
	var grass_depth := _k

	# Нижняя граница поверхности: всё ниже неё — сплошной камень, его заливаем шаблоном
	# целыми строками (быстро), а поштучно пишем только верхние слои колонок.
	var lowest: int
	if flat_world:
		lowest = clampi(flat_height_cells, min_top, world_height - 1)
	else:
		lowest = clampi(floori(float(base_height_cells) - noise_amplitude_cells) - 2, min_top, world_height - 1)
	var bulk := clampi(lowest - dirt_depth - 1, layers, world_height)

	var row_air := PackedByteArray()
	row_air.resize(dx)
	var row_bed := row_air.duplicate()
	row_bed.fill(BEDROCK)
	row_bed[0] = AIR
	row_bed[dx - 1] = AIR
	var row_stone := row_air.duplicate()
	row_stone.fill(STONE)
	row_stone[0] = AIR
	row_stone[dx - 1] = AIR

	var tpl := PackedByteArray()
	tpl.append_array(row_air) # y = -1 (отступ)
	for _y in layers:
		tpl.append_array(row_bed)
	for _y in range(layers, bulk):
		tpl.append_array(row_stone)
	for _y in range(bulk, world_height + 1):
		tpl.append_array(row_air)

	_gp = {
		"dx": dx,
		"tpl": tpl,
		"bulk": bulk,
		"min_top": min_top,
		"dirt_depth": dirt_depth,
		"grass_depth": grass_depth,
		"half_x": world_size_x * 0.5,
		"half_z": world_size_z * 0.5,
		"rocky_height": base_height_cells + 12 * _k,
	}
	_gen_rows = []
	_gen_rows.resize(world_size_z)
	await _run_group(_gen_row_task, world_size_z)
	if not is_inside_tree():
		return

	# Сборка: z-срезы лежат в массиве подряд, по краям — воздушные срезы-отступы.
	var air_slice := PackedByteArray()
	air_slice.resize(dx * dy)
	_voxels = PackedByteArray()
	_voxels.append_array(air_slice)
	var cw := world_size_x + 2
	_col_top = PackedInt32Array()
	_col_top.resize(cw * dz)
	_col_top.fill(-1)
	_col_run = PackedInt32Array()
	_col_run.resize(cw * dz)
	_col_run.fill(0)
	for z in world_size_z:
		var row: Dictionary = _gen_rows[z]
		_voxels.append_array(row["slice"])
		var tops: PackedInt32Array = row["tops"]
		var ci := 1 + (z + 1) * cw
		for x in world_size_x:
			_col_top[ci + x] = tops[x] - 1
			_col_run[ci + x] = tops[x]
	_voxels.append_array(air_slice)
	_gen_rows = []

	# Руды: жилы внутри камня, глубина отсчитывается от поверхности колонки.
	_generate_ores()

	# Копия «чистого» процедурного мира: нужна для Undo/Redo кисти в редакторе.
	if Engine.is_editor_hint():
		_base_voxels = _voxels.duplicate()


## Задача потока: генерирует один z-срез (ряд колонок) в собственном массиве.
func _gen_row_task(z: int) -> void:
	var p := _gp
	var dx: int = p["dx"]
	var bulk: int = p["bulk"]
	var min_top: int = p["min_top"]
	var dirt_depth: int = p["dirt_depth"]
	var grass_depth: int = p["grass_depth"]
	var half_x: float = p["half_x"]
	var half_z: float = p["half_z"]
	var rocky_height: int = p["rocky_height"]

	var slice: PackedByteArray = (p["tpl"] as PackedByteArray).duplicate()
	var tops := PackedInt32Array()
	tops.resize(world_size_x)
	var wz := (z - half_z + 0.5) * voxel_size

	for x in world_size_x:
		var wx := (x - half_x + 0.5) * voxel_size
		var h := float(base_height_cells)
		if flat_world:
			h = float(flat_height_cells)
		else:
			h += _n_hills.get_noise_2d(wx, wz) * noise_amplitude_cells

			# Отдельные крупные холмы (высота задана в авторских блоках).
			for hill in HILLS:
				var d: float = Vector2(wx, wz).distance_to(hill.center)
				if d < hill.radius:
					var t: float = 1.0 - d / hill.radius
					t = t * t * (3.0 - 2.0 * t) # smoothstep — плавные склоны
					h += hill.height_cells * float(_k) * t

			# Горы: маска решает где, хребтовый шум — насколько высоко.
			var mask: float = _n_mask.get_noise_2d(wx, wz)
			var m := smoothstep(mountain_mask_threshold, mountain_mask_threshold + 0.3, mask)
			if m > 0.0:
				var ridge: float = 1.0 - absf(_n_ridge.get_noise_2d(wx, wz))
				ridge = pow(ridge, mountain_roughness)
				h += m * mountain_height_cells * ridge

		var top := clampi(int(round(h)), min_top, world_height - 1)
		tops[x] = top
		var col := x + 1
		if top < bulk:
			# Редкий случай: поверхность ниже шаблонного камня — срезаем лишнее.
			for y in range(top, bulk):
				slice[col + dx * (y + 1)] = AIR
			continue
		var rocky := not flat_world and top > rocky_height
		if rocky:
			for y in range(bulk, top):
				slice[col + dx * (y + 1)] = STONE
		else:
			var dirt_start := maxi(bulk, top - dirt_depth)
			var grass_start := maxi(bulk, top - grass_depth)
			for y in range(bulk, dirt_start):
				slice[col + dx * (y + 1)] = STONE
			for y in range(dirt_start, grass_start):
				slice[col + dx * (y + 1)] = DIRT
			for y in range(grass_start, top):
				slice[col + dx * (y + 1)] = GRASS

	_mutex.lock()
	_gen_rows[z] = {"slice": slice, "tops": tops}
	_mutex.unlock()


## Размещает жилы руд в камне. Глубина считается от поверхности колонки:
## уголь ближе к траве, алмаз — глубоко. В плоских мирах диапазон
## растягивается на всю доступную глубину, чтобы руды были по всей шахте.
func _generate_ores() -> void:
	var rng := RandomNumberGenerator.new()
	# В игре — новый случайный узор руд при каждом создании/перезапуске мира.
	# В редакторе оставляем детерминированный, чтобы пересборка сцены не
	# «перетасовывала» руды под курсором.
	if Engine.is_editor_hint():
		rng.seed = noise_seed
	else:
		rng.randomize()
	for def in _ore_defs():
		var type: int = def["type"]
		var count: int = def["count"]
		var depth_min: int = def["depth_min"]
		var depth_max: int = def["depth_max"]
		var radius: float = def["radius"]
		for i in count:
			var x := rng.randi_range(0, world_size_x - 1)
			var z := rng.randi_range(0, world_size_z - 1)
			var top := _column_top(x, z)
			if top < 4 * _k:
				continue # в этой колонке ещё нет камня
			var depth := rng.randi_range(depth_min, maxi(depth_min, depth_max))
			var cy := top - depth
			if cy < 0:
				continue
			# Немного растягиваем жилу по вертикали — так она читается как жила.
			var ry := radius * 1.5
			var ri := int(ceil(radius))
			var rj := int(ceil(ry))
			var r2 := radius * radius
			for dy in range(-rj, rj + 1):
				for dz in range(-ri, ri + 1):
					for dx in range(-ri, ri + 1):
						if float(dy * dy) / (ry * ry) + float(dx * dx + dz * dz) / r2 > 1.0:
							continue
						_place_ore(Vector3i(x + dx, cy + dy, z + dz), type)

## Ставит руду, только если там уже камень (не трогает траву/землю/воздух).
func _place_ore(v: Vector3i, type: int) -> void:
	if not _in_bounds(v):
		return
	var idx := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
	if _voxels[idx] == STONE:
		_voxels[idx] = type

## Верхний твёрдый воксель колонки или -1 (из кэша колонок).
func _column_top(x: int, z: int) -> int:
	return _col_top[(x + 1) + (z + 1) * (world_size_x + 2)]

## Описание одной жилы. Глубины и радиус заданы в авторских блоках и масштабируются
## под `detail_level`; физический размер жил дополнительно меняет `ore_vein_size_scale`.
func _od(type: int, count: int, dmin: int, dmax_lit: int, radius: float, dmax_flat: int = -1) -> Dictionary:
	var dmax := dmax_lit * _k
	if dmax_flat >= 0:
		dmax = maxi(dmax_lit * _k, dmax_flat)
	return {
		"type": type,
		"count": int(round(float(count) * ore_density_scale)),
		"depth_min": dmin * _k,
		"depth_max": dmax,
		"radius": radius * float(_k) * ore_vein_size_scale,
	}

## Параметры жил: тип, сколько попыток, глубина от поверхности, радиус.
## В плоском мире глубина масштабируется под его реальную высоту: иначе
## в глубокой шахте руды кучковались бы только у поверхности.
func _ore_defs() -> Array:
	if flat_world:
		var span := maxi(6 * _k, mini(flat_height_cells, world_height) - bedrock_layers - 2 * _k)
		return [
			_od(COAL, ore_veins_coal, 3, 4, 1.7, int(span * 0.20)),
			_od(COPPER, ore_veins_copper, 4, 5, 1.65, int(span * 0.28)),
			_od(IRON, ore_veins_iron, 5, 6, 1.6, int(span * 0.32)),
			_od(SILVER, ore_veins_silver, 9, 10, 1.4, int(span * 0.48)),
			_od(GOLD, ore_veins_gold, 13, 14, 1.5, int(span * 0.62)),
			_od(RUBY, ore_veins_ruby, 17, 18, 1.3, int(span * 0.76)),
			_od(EMERALD, ore_veins_emerald, 21, 22, 1.3, int(span * 0.88)),
			_od(DIAMOND, ore_veins_diamond, 28, 29, 1.2, int(span * 0.98)),
		]
	return [
		_od(COAL, ore_veins_coal, 4, 9, 1.7),
		_od(COPPER, ore_veins_copper, 4, 11, 1.65),
		_od(IRON, ore_veins_iron, 5, 12, 1.6),
		_od(SILVER, ore_veins_silver, 7, 15, 1.4),
		_od(GOLD, ore_veins_gold, 8, 18, 1.5),
		_od(RUBY, ore_veins_ruby, 10, 22, 1.3),
		_od(EMERALD, ore_veins_emerald, 11, 24, 1.3),
		_od(DIAMOND, ore_veins_diamond, 14, 30, 1.2),
	]

func _mesh_chunk_task(i: int) -> void:
	var data := build_chunk_arrays(_chunk_coords[i])
	_mutex.lock()
	_chunk_results[i] = data
	_mutex.unlock()


func _create_chunks() -> void:
	var count_x := int(ceil(float(world_size_x) / chunk_size))
	var count_z := int(ceil(float(world_size_z) / chunk_size))
	var list: Array = []
	_chunk_coords = []
	for cz in count_z:
		for cx in count_x:
			var chunk = _chunk_script.new()
			chunk.name = "Chunk_%d_%d" % [cx, cz]
			chunk.position = Vector3(
				(cx * chunk_size - world_size_x * 0.5) * voxel_size,
				0.0,
				(cz * chunk_size - world_size_z * 0.5) * voxel_size)
			chunk.setup(self, Vector2i(cx, cz), _material)
			add_child(chunk)
			_chunks[Vector2i(cx, cz)] = chunk
			list.append(chunk)
			_chunk_coords.append(Vector2i(cx, cz))

	if Engine.is_editor_hint():
		for chunk in list:
			chunk.rebuild()
		return

	# Игра: меши считаем в потоках, на главном потоке только применяем пачками по кадрам.
	_chunk_results = []
	_chunk_results.resize(list.size())
	await _run_group(_mesh_chunk_task, list.size())
	if not is_inside_tree():
		return
	for i in list.size():
		list[i].apply_data(_chunk_results[i])
		_chunk_results[i] = null
		if i % 16 == 15:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	_chunk_results = []

## Применяет сохранённые правки поверх процедурной генерации.
## Правки заданы в авторской сетке; при детализации каждый авторский воксель
## разворачивается в куб k×k×k мелких вокселей.
func _apply_edits() -> void:
	var cols := {}
	for key in edits:
		var v: Vector3i = key
		var t := int(edits[key])
		if _k == 1:
			if not _in_bounds(v):
				continue
			_voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)] = t
			cols[Vector2i(v.x, v.z)] = true
			continue
		var b := v * _k
		for dz in _k:
			for dy in _k:
				for dx in _k:
					var f := b + Vector3i(dx, dy, dz)
					if not _in_bounds(f):
						continue
					_voxels[(f.x + 1) + _stride_y * (f.y + 1) + _stride_z * (f.z + 1)] = t
		cols[Vector2i(v.x, v.z)] = true
	for c in cols:
		var cv: Vector2i = c
		for dz in _k:
			for dx in _k:
				_refresh_column(cv.x * _k + dx, cv.y * _k + dz)

## Пересчитывает кэш колонки (верх и сплошной столб от дна) после изменения вокселей.
func _refresh_column(x: int, z: int) -> void:
	if x < 0 or x >= world_size_x or z < 0 or z >= world_size_z:
		return
	var base := (x + 1) + _stride_z * (z + 1)
	var top := -1
	var y := world_height - 1
	while y >= 0:
		if _voxels[base + _stride_y * (y + 1)] != AIR:
			top = y
			break
		y -= 1
	var run := 0
	while run < world_height and _voxels[base + _stride_y * (run + 1)] != AIR:
		run += 1
	var ci := (x + 1) + (z + 1) * (world_size_x + 2)
	_col_top[ci] = top
	_col_run[ci] = run

## Стирает все правки и пересобирает процедурный террейн (кнопка в инспекторе).
func clear_edits() -> void:
	edits.clear()
	_build_all()
	if Engine.is_editor_hint():
		var ei: Object = Engine.get_singleton("EditorInterface")
		if ei != null and ei.has_method("mark_scene_as_unsaved"):
			ei.mark_scene_as_unsaved()

## Режимы кисти редактора.
enum BrushMode { PLACE, REMOVE, FLATTEN, SMOOTH }

## Восстанавливает снимок правок (для Undo/Redo кисти). Пересобирает только
## затронутые чанки, поэтому работает быстро.
func restore_edits(snapshot: Dictionary) -> void:
	if _base_voxels.size() != _voxels.size():
		edits = snapshot.duplicate()
		_build_all()
		return
	var keys := {}
	for k in edits:
		keys[k] = true
	for k in snapshot:
		keys[k] = true
	var dirty := {}
	for k in keys:
		var v: Vector3i = k
		if not _in_bounds(v):
			continue
		var old_value = edits.get(k, null)
		var new_value = snapshot.get(k, null)
		if old_value == new_value:
			continue
		var idx := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
		if new_value == null:
			edits.erase(k)
			_voxels[idx] = _base_voxels[idx]
		else:
			edits[k] = new_value
			_voxels[idx] = int(new_value)
		_mark_dirty(dirty, v)
	_rebuild_dirty(dirty)

## Кисть редактора: ставит или убирает ОДИН воксель и запоминает правку.
## Вызывается из addons/voxel_editor/voxel_editor_plugin.gd.
func editor_paint(world_point: Vector3, world_normal: Vector3, block_type: int, remove: bool) -> void:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var v: Vector3i
	if remove:
		v = _to_voxel(local_point - local_normal * voxel_size * 0.5)
	else:
		v = _to_voxel(local_point + local_normal * voxel_size * 0.5)
	if not _in_bounds(v):
		return
	var idx := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
	var new_type: int = AIR if remove else block_type
	if _voxels[idx] == new_type:
		return
	_voxels[idx] = new_type
	edits[v] = new_type
	var dirty := {}
	_mark_dirty(dirty, v)
	_rebuild_dirty(dirty)

## Кисть с радиусом и режимами (для редакторного плагина).
## mode: 0 — ставить, 1 — убирать, 2 — выровнять по высоте клика,
## 3 — сгладить. Возвращает true, если хоть один воксель изменился.
func editor_paint_sphere(world_point: Vector3, world_normal: Vector3, block_type: int, mode: int, radius_voxels: float) -> bool:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var center := _to_voxel(local_point + local_normal * voxel_size * 0.5)
	var r := maxf(radius_voxels, 0.5)
	var dirty := {}

	if mode == BrushMode.FLATTEN:
		_flatten_area(center, r, block_type, dirty)
	elif mode == BrushMode.SMOOTH:
		_smooth_area(center, r, block_type, dirty)
	else:
		var new_type: int = AIR if mode == BrushMode.REMOVE else block_type
		var ri := int(ceil(r))
		var r2 := r * r
		for dy in range(-ri, ri + 1):
			for dz in range(-ri, ri + 1):
				for dx in range(-ri, ri + 1):
					if dx * dx + dy * dy + dz * dz > r2:
						continue
					_set_edit(center + Vector3i(dx, dy, dz), new_type, dirty)

	_rebuild_dirty(dirty)
	return not dirty.is_empty()

## Выравнивает колонки в круге под высоту центра клика.
func _flatten_area(center: Vector3i, radius: float, block_type: int, dirty: Dictionary) -> void:
	var ri := int(ceil(radius))
	var r2 := radius * radius
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz > r2:
				continue
			var x := center.x + dx
			var z := center.z + dz
			if x < 0 or x >= world_size_x or z < 0 or z >= world_size_z:
				continue
			_set_column_top(x, z, center.y, block_type, dirty)

## Сглаживает рельеф: подтягивает все колонки круга к средней высоте.
func _smooth_area(center: Vector3i, radius: float, block_type: int, dirty: Dictionary) -> void:
	var ri := int(ceil(radius))
	var r2 := radius * radius
	var sum := 0
	var count := 0
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz > r2:
				continue
			var x := center.x + dx
			var z := center.z + dz
			if x < 0 or x >= world_size_x or z < 0 or z >= world_size_z:
				continue
			var top := _top_y(x, z)
			if top >= 0:
				sum += top
				count += 1
	if count == 0:
		return
	var avg := int(round(float(sum) / float(count)))
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz > r2:
				continue
			var x := center.x + dx
			var z := center.z + dz
			if x < 0 or x >= world_size_x or z < 0 or z >= world_size_z:
				continue
			_set_column_top(x, z, avg, block_type, dirty)

## Поднимает/опускает колонку до нужной высоты (target — индекс верхнего вокселя).
func _set_column_top(x: int, z: int, target: int, block_type: int, dirty: Dictionary) -> void:
	target = clampi(target, 0, world_height - 1)
	var cur := _top_y(x, z)
	if cur < target:
		for y in range(cur + 1, target + 1):
			var t := block_type
			if y < target:
				t = DIRT if y >= target - 3 else STONE
			_set_edit(Vector3i(x, y, z), t, dirty)
	elif cur > target:
		for y in range(target + 1, cur + 1):
			_set_edit(Vector3i(x, y, z), AIR, dirty)
	elif cur >= 0:
		# Высота та же — просто перекрашиваем верхний слой.
		_set_edit(Vector3i(x, cur, z), block_type, dirty)

## Верхний твёрдый воксель колонки или -1, если колонка пустая.
func _top_y(x: int, z: int) -> int:
	for y in range(world_height - 1, -1, -1):
		var idx := (x + 1) + _stride_y * (y + 1) + _stride_z * (z + 1)
		if _voxels[idx] != AIR:
			return y
	return -1

## Меняет один воксель и запоминает правку (для кисти редактора).
func _set_edit(v: Vector3i, type: int, dirty: Dictionary) -> void:
	if not _in_bounds(v):
		return
	var idx := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
	if _voxels[idx] == type:
		return
	_voxels[idx] = type
	edits[v] = type
	_mark_dirty(dirty, v)

# ---------------------------------------------------------------------------
# Low-poly поверхность (Surface Nets)
# ---------------------------------------------------------------------------

func build_chunk_arrays(coord: Vector2i) -> Dictionary:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()

	var base_x := coord.x * chunk_size
	var base_z := coord.y * chunk_size
	var end_x := mini(base_x + chunk_size, world_size_x)
	var end_z := mini(base_z + chunk_size, world_size_z)

	# 1. Вершины ячеек (нужен запас в 1 ячейку для квадов на границе чанка,
	#    а по краям мира ячейка -1 замыкает стенку, чтобы не было дырки).
	#    Сканируем только вертикальный диапазон, где ячейка может быть «смешанной»:
	#    ниже сплошного столба и выше верха колонок ячейки заведомо пустые/полные.
	var cells := {}
	var min_cx := base_x - 1
	var max_cx := mini(end_x - 1, world_size_x - 1)
	var min_cz := base_z - 1
	var max_cz := mini(end_z - 1, world_size_z - 1)
	var cw := world_size_x + 2
	var col_top := _col_top
	var col_run := _col_run
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var ci := (cx + 1) + (cz + 1) * cw
			var hi := maxi(maxi(col_top[ci], col_top[ci + 1]), maxi(col_top[ci + cw], col_top[ci + cw + 1]))
			var lo := maxi(-1, mini(mini(col_run[ci], col_run[ci + 1]), mini(col_run[ci + cw], col_run[ci + cw + 1])) - 1)
			hi = mini(hi, world_height - 1)
			for cy in range(lo, hi + 1):
				var vert = _surface_vertex(cx, cy, cz, base_x, base_z)
				if vert != null:
					cells[Vector3i(cx, cy, cz)] = vert

	# 2. Квады по рёбрам, где меняется "твёрдый/воздух".
	# Каждое ребро обрабатывается ровно один раз — чанком, которому оно принадлежит.
	var vox := _voxels
	var sy := _stride_y
	var sz := _stride_z

	for z in range(base_z, end_z):
		for x in range(base_x, end_x):
			var ci := (x + 1) + (z + 1) * cw
			var y0 := maxi(0, mini(col_run[ci], mini(col_run[ci + 1], col_run[ci + cw])) - 1)
			var y1 := mini(world_height - 1, maxi(col_top[ci], maxi(col_top[ci + 1], col_top[ci + cw])))
			for y in range(y0, y1 + 1):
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
						_emit_quad(verts, normals, colors, indices, faces, quad,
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
						_emit_quad(verts, normals, colors, indices, faces, quad,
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
						_emit_quad(verts, normals, colors, indices, faces, quad,
							Vector3(0, 0, 1) if s0 else Vector3(0, 0, -1))

	return {
		"vertices": verts,
		"normals": normals,
		"colors": colors,
		"indices": indices,
		"faces": faces,
	}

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
	elif type == WOOD:
		base = wood_color
	elif type == COAL:
		base = stone_color.lerp(coal_color, 0.85)
	elif type == COPPER:
		base = stone_color.lerp(copper_color, 0.85)
	elif type == IRON:
		base = stone_color.lerp(iron_color, 0.8)
	elif type == GOLD:
		base = stone_color.lerp(gold_color, 0.85)
	elif type == DIAMOND:
		base = stone_color.lerp(diamond_color, 0.85)
	elif type == RUBY:
		base = stone_color.lerp(ruby_color, 0.85)
	elif type == EMERALD:
		base = stone_color.lerp(emerald_color, 0.85)
	elif type == SILVER:
		base = stone_color.lerp(silver_color, 0.8)
	elif type == BEDROCK:
		base = bedrock_color
	var tint := _voxel_tint(cx, cy, cz)
	return [pos, Color(base.r * tint, base.g * tint, base.b * tint, 1.0)]

func _cell(cells: Dictionary, cx: int, cy: int, cz: int):
	return cells.get(Vector3i(cx, cy, cz))

## Собирает квад из 4 ячеек. Каждый треугольник ориентируем отдельно:
## скрученный квад иначе дал бы грань, смотрящую внутрь, и дырку в меше.
func _emit_quad(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	indices: PackedInt32Array,
	faces: PackedVector3Array,
	quad: Array,
	expected: Vector3
) -> void:
	_emit_triangle(verts, normals, colors, indices, faces, quad[0], quad[1], quad[2], expected)
	_emit_triangle(verts, normals, colors, indices, faces, quad[0], quad[2], quad[3], expected)

func _emit_triangle(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	indices: PackedInt32Array,
	faces: PackedVector3Array,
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
	var start := verts.size()
	verts.append(a)
	normals.append(n)
	colors.append(col_a)
	verts.append(b)
	normals.append(n)
	colors.append(col_b)
	verts.append(c)
	normals.append(n)
	colors.append(col_c)
	for k in 3:
		var idx := start + k
		indices.append(idx)
		faces.append(verts[idx])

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
func dig_at(world_point: Vector3, world_normal: Vector3, allowed_types: Array = [], custom_radius: float = -1.0) -> Dictionary:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var center := _find_hit_voxel(local_point, local_normal)
	if not _in_bounds(center):
		return {}

	var dirty := {}
	var loot := {}
	var r := dig_radius_voxels if custom_radius <= 0.0 else (custom_radius if _k >= 2 else custom_radius * float(_k))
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
	var items := _normalize_loot(loot)
	_give_loot(items)
	return items

## Переводит добычу из вокселей в предметы: 1 предмет = k³ мелких вокселей.
## Дробные остатки копятся между ударами, чтобы ничего не терялось.
func _normalize_loot(loot: Dictionary) -> Dictionary:
	if _k <= 1:
		return loot
	var k3 := float(_k * _k * _k)
	var out := {}
	for type in loot:
		var carry: float = float(_loot_carry.get(type, 0.0)) + float(loot[type]) / k3
		var whole := floori(carry + 0.0001)
		_loot_carry[type] = carry - float(whole)
		if whole > 0:
			out[type] = whole
	return out

## Тип вокселя, в который попал бы удар (без изменения мира).
func get_voxel_type_at(world_point: Vector3, world_normal: Vector3) -> int:
	var local_point := to_local(world_point)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var v := _find_hit_voxel(local_point, local_normal)
	if not _in_bounds(v):
		return AIR
	return _voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)]


## Находит ближайший не-AIR воксель под лучом на сглаженной поверхности Surface Nets.
func _find_hit_voxel(local_point: Vector3, local_normal: Vector3) -> Vector3i:
	var probe := local_point - local_normal * voxel_size * 0.5
	var v := _to_voxel(probe)
	if _in_bounds(v) and _voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)] != AIR:
		return v
	var v_deep := _to_voxel(local_point - local_normal * voxel_size * 1.1)
	if _in_bounds(v_deep) and _voxels[(v_deep.x + 1) + _stride_y * (v_deep.y + 1) + _stride_z * (v_deep.z + 1)] != AIR:
		return v_deep
	var best := v
	var best_d2 := INF
	for dy in range(-1, 2):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c := v + Vector3i(dx, dy, dz)
				if not _in_bounds(c):
					continue
				if _voxels[(c.x + 1) + _stride_y * (c.y + 1) + _stride_z * (c.z + 1)] == AIR:
					continue
				var c_local := Vector3(
					(float(c.x) + 0.5 - float(world_size_x) * 0.5) * voxel_size,
					(float(c.y) + 0.5) * voxel_size,
					(float(c.z) + 0.5 - float(world_size_z) * 0.5) * voxel_size
				)
				var d2 := c_local.distance_squared_to(probe)
				if d2 < best_d2:
					best_d2 = d2
					best = c
	return best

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

	# Руды: каждая — отдельный материал.
	var ore_drops := {
		COAL: &"coal",
		COPPER: &"copper",
		IRON: &"iron",
		GOLD: &"gold",
		DIAMOND: &"diamond",
		RUBY: &"ruby",
		EMERALD: &"emerald",
		SILVER: &"silver",
	}
	for ore_type in ore_drops:
		var amount := int(loot.get(ore_type, 0))
		if amount > 0:
			hotbar.add_item(ore_drops[ore_type], amount)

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

## Переводит точку мира в индекс вокселя (может быть вне границ).
func world_to_voxel(world_point: Vector3) -> Vector3i:
	return _to_voxel(to_local(world_point))

## Твёрдый ли воксель с данным индексом (с учётом границ мира).
func is_solid_voxel(v: Vector3i) -> bool:
	if not _in_bounds(v):
		return false
	return _voxels[(v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)] != AIR

## Индекс верхнего твёрдого вокселя колонки (или -1, если колонка пустая).
func column_top_y(x: int, z: int) -> int:
	if x < 0 or x >= world_size_x or z < 0 or z >= world_size_z:
		return -1
	return _top_y(x, z)

## Мировая точка в центре верхней грани вокселя — сюда ставится объект.
func voxel_top_center_world(v: Vector3i) -> Vector3:
	var local := Vector3(
		(v.x + 0.5 - world_size_x * 0.5) * voxel_size,
		(v.y + 1) * voxel_size,
		(v.z + 0.5 - world_size_z * 0.5) * voxel_size)
	return to_global(local)

## Запасной луч по сетке вокселей для редакторной кисти.
## Нужен, если физический луч в редакторе не отвечает. Возвращает
## {point: Vector3, normal: Vector3} в мировых координатах или {}.
func raycast_voxels(world_from: Vector3, world_dir: Vector3, max_dist: float = 20000.0) -> Dictionary:
	var local_from := to_local(world_from)
	var local_dir := (global_transform.basis.inverse() * world_dir).normalized()
	var step := voxel_size * 0.25
	var prev := local_from
	var t := 0.0
	while t < max_dist:
		t += step
		var p := local_from + local_dir * t
		var v := _to_voxel(p)
		if _in_bounds(v):
			var idx := (v.x + 1) + _stride_y * (v.y + 1) + _stride_z * (v.z + 1)
			if _voxels[idx] != AIR:
				var pv := _to_voxel(prev)
				var n := -local_dir
				if v.x != pv.x:
					n = Vector3(signi(v.x - pv.x), 0, 0)
				elif v.y != pv.y:
					n = Vector3(0, signi(v.y - pv.y), 0)
				elif v.z != pv.z:
					n = Vector3(0, 0, signi(v.z - pv.z))
				return {
					"point": global_transform * p,
					"normal": (global_transform.basis * n).normalized(),
				}
		prev = p
	return {}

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
	if type == BEDROCK:
		return AIR # бедрок не добывается никаким инструментом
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
	_refresh_column(v.x, v.z)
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
