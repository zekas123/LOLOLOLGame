# -*- coding: utf-8 -*-
"""
Blender 5.2 script: recreate all models from C:\object\object1.png and object2.png
with textures, export each to models/ as GLB (for Godot), and render a sheet.
"""
import bpy
import os
import math
import sys

# Add Pillow path for Blender's embedded Python
PILLOW_PATH = r"C:\Users\yevhen.yevtushok\AppData\Roaming\Python\Python313\site-packages"
if PILLOW_PATH not in sys.path:
    sys.path.append(PILLOW_PATH)

from PIL import Image

# ==================== PATHS ====================
PROJECT_DIR = r"C:\Users\yevhen.yevtushok\Documents\Default Project"
MODELS_DIR = os.path.join(PROJECT_DIR, "models")
RENDER_DIR = os.path.join(PROJECT_DIR, "renders")
IMG1 = r"C:\object\object1.png"
IMG2 = r"C:\object\object2.png"

os.makedirs(MODELS_DIR, exist_ok=True)
os.makedirs(RENDER_DIR, exist_ok=True)

# ==================== HELPERS ====================

def clear_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for m in bpy.data.meshes:
        bpy.data.meshes.remove(m)
    for mat in bpy.data.materials:
        bpy.data.materials.remove(mat)
    for img in bpy.data.images:
        bpy.data.images.remove(img)


def new_material(name, img_path=None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    output = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (-300, 0)
    bsdf.inputs['Roughness'].default_value = 0.7
    if img_path and os.path.exists(img_path):
        img = bpy.data.images.load(img_path)
        tex_node = nodes.new(type='ShaderNodeTexImage')
        tex_node.location = (-700, 0)
        tex_node.image = img
        tex_node.interpolation = 'Closest'
        links.new(tex_node.outputs['Color'], bsdf.inputs['Base Color'])
        links.new(tex_node.outputs['Alpha'], bsdf.inputs['Alpha'])
    return mat


def create_box(name, size=(1,1,1), loc=(0,0,0), mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0]/2, size[1]/2, size[2]/2)
    if mat:
        obj.data.materials.append(mat)
    return obj


def create_cylinder(name, radius=0.5, depth=1.0, loc=(0,0,0), mat=None, vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc, vertices=vertices)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    return obj


def create_plane(name, size=(1,1), loc=(0,0,0), rot=(0,0,0), mat=None):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0]/2, size[1]/2, 1.0)
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    return obj


def join_objects(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
    return joined


def export_glb(obj, name):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(MODELS_DIR, f"{name}.glb")
    try:
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format='GLB',
        )
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=path)
    print(f"Exported: {path}")


def crop_and_save(img_path, box, out_path):
    img = Image.open(img_path).convert("RGBA")
    cropped = img.crop(box)
    cropped.save(out_path)
    return out_path


def get_grid_sprite(img_path, cols, rows, index, margin=0, spacing=0):
    img = Image.open(img_path)
    w, h = img.size
    cw = (w - margin * 2 - spacing * (cols - 1)) / cols
    ch = (h - margin * 2 - spacing * (rows - 1)) / rows
    col = index % cols
    row = index // cols
    x = margin + col * (cw + spacing)
    y = margin + row * (ch + spacing)
    return (int(x), int(y), int(x + cw), int(y + ch))


# ==================== CLEANUP ====================
clear_scene()

# Load source images to get sizes
img1_pil = Image.open(IMG1).convert("RGBA")
img2_pil = Image.open(IMG2).convert("RGBA")
W1, H1 = img1_pil.size
W2, H2 = img2_pil.size
print(f"object1.png: {W1}x{H1}")
print(f"object2.png: {W2}x{H2}")

# Temp dir for cropped sprites
TEX_DIR = os.path.join(PROJECT_DIR, "textures_cropped")
os.makedirs(TEX_DIR, exist_ok=True)

# ==================== OBJECT 1: CHARACTERS ====================
char_objects = []

def make_3d_char(name, sprite_index, cols=9, rows=4):
    box = get_grid_sprite(IMG1, cols, rows, sprite_index)
    tex_path = os.path.join(TEX_DIR, f"{name}.png")
    crop_and_save(IMG1, box, tex_path)
    mat = new_material(f"mat_{name}", tex_path)
    
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0,0,0))
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (0.45, 0.9, 0.15)
    obj.data.materials.append(mat)
    
    # UV unwrap
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=66, island_margin=0.02)
    bpy.ops.object.mode_set(mode='OBJECT')
    
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
    
    char_objects.append(obj)
    export_glb(obj, name)
    return obj

char_list = [
    (0, "human_idle_front"),
    (1, "human_idle_side"),
    (2, "human_back"),
    (3, "human_side_profile"),
    (4, "human_crouch_walk_1"),
    (5, "human_crouch_walk_2"),
    (6, "human_run_1"),
    (7, "human_run_2"),
    (8, "human_shooting_rifle"),
    (9, "human_shooting_muzzle"),
    (10, "human_hurt_1"),
    (11, "human_hurt_2"),
    (12, "human_hurt_3"),
    (13, "human_dead_prone"),
    (14, "human_dead_side"),
    (15, "medic_front"),
    (16, "medic_back"),
    (17, "human_spare"),
    (18, "zombie_front"),
    (19, "zombie_side"),
    (20, "zombie_back"),
    (21, "zombie_walk"),
    (22, "zombie_reach"),
    (23, "zombie_crawler"),
    (24, "zombie_hooded"),
    (25, "zombie_survivor"),
    (26, "zombie_soldier"),
    (27, "sheep_front"),
    (28, "sheep_grazing_1"),
    (29, "sheep_back_1"),
    (30, "sheep_side"),
    (31, "sheep_grazing_2"),
    (32, "sheep_sleeping"),
    (33, "sheep_alert"),
]

for idx, name in char_list:
    try:
        make_3d_char(name, idx)
    except Exception as e:
        print(f"Error creating {name}: {e}")

print(f"Created {len(char_objects)} character models")

# ==================== OBJECT 2: ENVIRONMENT ====================
env_objects = []

def make_env_box(name, size, loc, tex_box=None, mat_name=None):
    obj = create_box(name, size=size, loc=loc)
    if tex_box:
        tex_path = os.path.join(TEX_DIR, f"{name}.png")
        crop_and_save(IMG2, tex_box, tex_path)
        mat = new_material(mat_name or f"mat_{name}", tex_path)
        obj.data.materials.append(mat)
    env_objects.append(obj)
    return obj

def make_env_cyl(name, radius, depth, loc, tex_box=None, mat_name=None):
    obj = create_cylinder(name, radius=radius, depth=depth, loc=loc)
    if tex_box:
        tex_path = os.path.join(TEX_DIR, f"{name}.png")
        crop_and_save(IMG2, tex_box, tex_path)
        mat = new_material(mat_name or f"mat_{name}", tex_path)
        obj.data.materials.append(mat)
    env_objects.append(obj)
    return obj

# --- Row 1: Shelter + container + crates + barrels + workbench ---
shelter_parts = []
roof = create_box("shelter_roof", size=(4.0, 0.2, 2.2), loc=(0, 1.6, 1.0))
shelter_parts.append(roof)
for px in (-1.6, 1.6):
    post = create_box(f"shelter_post_{px}", size=(0.2, 0.2, 1.6), loc=(px, 0, 0.8))
    shelter_parts.append(post)
wall = create_box("shelter_wall", size=(3.6, 0.1, 1.2), loc=(0, 1.5, 0.6))
shelter_parts.append(wall)
floor = create_box("shelter_floor", size=(3.2, 1.8, 0.1), loc=(0, 0.7, 0.05))
shelter_parts.append(floor)
shelter = join_objects(shelter_parts, "shelter_with_crates")
env_objects.append(shelter)
export_glb(shelter, "shelter_with_crates")

container = create_box("shipping_container", size=(3.0, 0.2, 1.6), loc=(2.2, 0.8, 0.8))
mat_container = new_material("mat_shipping_container")
container.data.materials.append(mat_container)
container.data.materials[0].node_tree.nodes["Principled BSDF"].inputs['Base Color'].default_value = (0.2, 0.35, 0.55, 1)
env_objects.append(container)
export_glb(container, "shipping_container")

crate_large = create_box("crate_large", size=(1.0, 1.0, 1.0), loc=(0.5, -1.5, 0.5))
box = (int(W2*0.43), int(H2*0.08), int(W2*0.51), int(H2*0.19))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "crate_large.png"))
mat = new_material("mat_crate_large", tex_path)
crate_large.data.materials.append(mat)
env_objects.append(crate_large)
export_glb(crate_large, "crate_large")

crate_small = create_box("crate_small", size=(0.5, 0.5, 0.5), loc=(1.8, -1.5, 0.25))
box = (int(W2*0.53), int(H2*0.08), int(W2*0.59), int(H2*0.17))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "crate_small.png"))
mat = new_material("mat_crate_small", tex_path)
crate_small.data.materials.append(mat)
env_objects.append(crate_small)
export_glb(crate_small, "crate_small")

pallet = create_box("pallet", size=(1.2, 0.8, 0.15), loc=(2.6, -1.3, 0.075))
box = (int(W2*0.59), int(H2*0.08), int(W2*0.69), int(H2*0.18))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "pallet.png"))
mat = new_material("mat_pallet", tex_path)
pallet.data.materials.append(mat)
env_objects.append(pallet)
export_glb(pallet, "pallet")

barrel1 = make_env_cyl("barrel_1", 0.35, 0.7, (3.3, -1.2, 0.35),
    tex_box=(int(W2*0.70), int(H2*0.08), int(W2*0.75), int(H2*0.18)))
barrel2 = make_env_cyl("barrel_2", 0.32, 0.65, (3.8, -1.1, 0.325),
    tex_box=(int(W2*0.755), int(H2*0.08), int(W2*0.80), int(H2*0.18)))
jerrycan = create_box("jerrycan", size=(0.25, 0.15, 0.4), loc=(4.2, -1.0, 0.2))
box = (int(W2*0.81), int(H2*0.08), int(W2*0.845), int(H2*0.16))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "jerrycan.png"))
mat = new_material("mat_jerrycan", tex_path)
jerrycan.data.materials.append(mat)
env_objects.append(jerrycan)
export_glb(jerrycan, "jerrycan")

wb_parts = []
wb_top = create_box("wb_top", size=(1.6, 0.6, 0.1), loc=(5.1, 0.25, 0.9))
wb_parts.append(wb_top)
wb_leg1 = create_box("wb_leg1", size=(0.1, 0.1, 0.9), loc=(4.35, -0.05, 0.45))
wb_parts.append(wb_leg1)
wb_leg2 = create_box("wb_leg2", size=(0.1, 0.1, 0.9), loc=(5.85, -0.05, 0.45))
wb_parts.append(wb_leg2)
wb_leg3 = create_box("wb_leg3", size=(0.1, 0.1, 0.9), loc=(4.35, 0.55, 0.45))
wb_parts.append(wb_leg3)
wb_leg4 = create_box("wb_leg4", size=(0.1, 0.1, 0.9), loc=(5.85, 0.55, 0.45))
wb_parts.append(wb_leg4)
workbench = join_objects(wb_parts, "workbench")
box = (int(W2*0.85), int(H2*0.05), int(W2*0.985), int(H2*0.18))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "workbench.png"))
mat = new_material("mat_workbench", tex_path)
workbench.data.materials.append(mat)
env_objects.append(workbench)
export_glb(workbench, "workbench")

# --- Row 2: Fences, gate, lantern, stall, well, watchtower, outhouse ---
fence1 = create_box("fence_3rail", size=(2.2, 0.1, 0.8), loc=(0, -3.2, 0.4))
box = (int(W2*0.02), int(H2*0.33), int(W2*0.12), int(H2*0.44))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "fence_3rail.png"))
mat = new_material("mat_fence_3rail", tex_path)
fence1.data.materials.append(mat)
env_objects.append(fence1)
export_glb(fence1, "fence_3rail")

fence2 = create_box("fence_2rail", size=(2.2, 0.1, 0.7), loc=(2.6, -3.2, 0.35))
box = (int(W2*0.15), int(H2*0.33), int(W2*0.26), int(H2*0.44))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "fence_2rail.png"))
mat = new_material("mat_fence_2rail", tex_path)
fence2.data.materials.append(mat)
env_objects.append(fence2)
export_glb(fence2, "fence_2rail")

gate = create_box("gate", size=(1.6, 0.1, 1.4), loc=(5.2, -3.2, 0.7))
box = (int(W2*0.29), int(H2*0.32), int(W2*0.42), int(H2*0.45))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "gate.png"))
mat = new_material("mat_gate", tex_path)
gate.data.materials.append(mat)
env_objects.append(gate)
export_glb(gate, "gate")

lantern_parts = []
post = create_box("lantern_post", size=(0.12, 0.12, 1.8), loc=(0, -5.0, 0.9))
lantern_parts.append(post)
arm = create_box("lantern_arm", size=(0.4, 0.08, 0.12), loc=(0.2, -5.0, 1.9))
lantern_parts.append(arm)
lamp = create_box("lantern_lamp", size=(0.18, 0.18, 0.22), loc=(0.4, -5.0, 2.0))
lantern_parts.append(lamp)
lantern = join_objects(lantern_parts, "lantern_post")
box = (int(W2*0.46), int(H2*0.27), int(W2*0.52), int(H2*0.36))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "lantern.png"))
mat = new_material("mat_lantern", tex_path)
lantern.data.materials.append(mat)
env_objects.append(lantern)
export_glb(lantern, "lantern_post")

stall_parts = []
stall_roof = create_box("stall_roof", size=(1.6, 0.1, 1.0), loc=(1.8, -4.8, 1.4))
stall_parts.append(stall_roof)
stall_post1 = create_box("stall_post1", size=(0.12, 0.12, 1.3), loc=(1.1, -4.3, 0.65))
stall_parts.append(stall_post1)
stall_post2 = create_box("stall_post2", size=(0.12, 0.12, 1.3), loc=(2.5, -4.3, 0.65))
stall_parts.append(stall_post2)
stall_post3 = create_box("stall_post3", size=(0.12, 0.12, 1.3), loc=(1.1, -5.3, 0.65))
stall_parts.append(stall_post3)
stall_post4 = create_box("stall_post4", size=(0.12, 0.12, 1.3), loc=(2.5, -5.3, 0.65))
stall_parts.append(stall_post4)
stall_crate = create_box("stall_crate", size=(0.5, 0.4, 0.4), loc=(1.8, -4.8, 0.2))
stall_parts.append(stall_crate)
stall_barrel = create_cylinder("stall_barrel", radius=0.22, depth=0.4, loc=(2.2, -4.8, 0.2))
stall_parts.append(stall_barrel)
stall = join_objects(stall_parts, "market_stall")
box = (int(W2*0.55), int(H2*0.26), int(W2*0.67), int(H2*0.37))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "market_stall.png"))
mat = new_material("mat_market_stall", tex_path)
stall.data.materials.append(mat)
env_objects.append(stall)
export_glb(stall, "market_stall")

well_parts = []
well_wall = create_cylinder("well_wall", radius=0.55, depth=0.6, loc=(3.2, -4.8, 0.3))
well_parts.append(well_wall)
well_posts = create_box("well_posts", size=(0.8, 0.8, 0.9), loc=(3.2, -4.8, 0.9))
well_parts.append(well_posts)
well_roof = create_box("well_roof", size=(1.0, 1.0, 0.15), loc=(3.2, -4.8, 1.55))
well_parts.append(well_roof)
well = join_objects(well_parts, "well")
box = (int(W2*0.69), int(H2*0.27), int(W2*0.79), int(H2*0.38))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "well.png"))
mat = new_material("mat_well", tex_path)
well.data.materials.append(mat)
env_objects.append(well)
export_glb(well, "well")

tower_parts = []
tower_base = create_box("tower_base", size=(0.9, 0.9, 1.6), loc=(5.0, -4.8, 0.8))
tower_parts.append(tower_base)
tower_platform = create_box("tower_platform", size=(1.1, 1.1, 0.15), loc=(5.0, -4.8, 2.55))
tower_parts.append(tower_platform)
tower_roof = create_box("tower_roof", size=(1.0, 1.0, 0.5), loc=(5.0, -4.8, 2.95))
tower_parts.append(tower_roof)
tower_ladder = create_box("tower_ladder", size=(0.1, 0.3, 2.2), loc=(4.6, -4.8, 1.0))
tower_parts.append(tower_ladder)
watchtower = join_objects(tower_parts, "watchtower")
box = (int(W2*0.82), int(H2*0.25), int(W2*0.92), int(H2*0.39))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "watchtower.png"))
mat = new_material("mat_watchtower", tex_path)
watchtower.data.materials.append(mat)
env_objects.append(watchtower)
export_glb(watchtower, "watchtower")

outhouse_parts = []
oh_walls = create_box("outhouse_walls", size=(0.8, 0.8, 1.7), loc=(6.2, -4.8, 0.85))
outhouse_parts.append(oh_walls)
oh_roof = create_box("outhouse_roof", size=(1.0, 1.0, 0.15), loc=(6.2, -4.8, 1.95))
outhouse_parts.append(oh_roof)
oh_door = create_box("outhouse_door", size=(0.5, 0.05, 1.2), loc=(6.2, -4.45, 0.85))
outhouse_parts.append(oh_door)
outhouse = join_objects(outhouse_parts, "outhouse")
box = (int(W2*0.925), int(H2*0.27), int(W2*0.995), int(H2*0.38))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "outhouse.png"))
mat = new_material("mat_outhouse", tex_path)
outhouse.data.materials.append(mat)
env_objects.append(outhouse)
export_glb(outhouse, "outhouse")

# --- Row 3: Barrels, chests, planks, sandbags, cart, wagon ---
barrel_single = make_env_cyl("barrel_single", 0.35, 0.7, (0, -6.4, 0.35),
    tex_box=(int(W2*0.03), int(H2*0.50), int(W2*0.07), int(H2*0.60)))
db_parts = []
db1 = create_cylinder("db1", radius=0.32, depth=0.65, loc=(-0.5, -7.2, 0.325))
db_parts.append(db1)
db2 = create_cylinder("db2", radius=0.32, depth=0.65, loc=(-0.1, -7.2, 0.325))
db_parts.append(db2)
double_barrels = join_objects(db_parts, "double_barrels")
box = (int(W2*0.09), int(H2*0.50), int(W2*0.15), int(H2*0.60))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "double_barrels.png"))
mat = new_material("mat_double_barrels", tex_path)
double_barrels.data.materials.append(mat)
env_objects.append(double_barrels)
export_glb(double_barrels, "double_barrels")

metal_chest = create_box("metal_chest", size=(0.9, 0.5, 0.5), loc=(0.4, -6.5, 0.25))
box = (int(W2*0.18), int(H2*0.50), int(W2*0.25), int(H2*0.59))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "metal_chest.png"))
mat = new_material("mat_metal_chest", tex_path)
metal_chest.data.materials.append(mat)
env_objects.append(metal_chest)
export_glb(metal_chest, "metal_chest")

wood_chest = create_box("wood_chest", size=(1.0, 0.55, 0.55), loc=(1.6, -6.5, 0.275))
box = (int(W2*0.27), int(H2*0.50), int(W2*0.35), int(H2*0.60))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "wood_chest.png"))
mat = new_material("mat_wood_chest", tex_path)
wood_chest.data.materials.append(mat)
env_objects.append(wood_chest)
export_glb(wood_chest, "wood_chest")

planks = create_box("planks_stack", size=(1.1, 0.7, 0.25), loc=(3.0, -6.5, 0.125))
box = (int(W2*0.39), int(H2*0.50), int(W2*0.49), int(H2*0.61))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "planks_stack.png"))
mat = new_material("mat_planks_stack", tex_path)
planks.data.materials.append(mat)
env_objects.append(planks)
export_glb(planks, "planks_stack")

sb_parts = []
positions = [(-0.3,-6.9,0.2), (0.0,-6.9,0.2), (0.3,-6.9,0.2),
             (-0.15,-6.75,0.5), (0.15,-6.75,0.5),
             (0.0,-6.6,0.8)]
for i, p in enumerate(positions):
    sb = create_box(f"sandbag_{i}", size=(0.35, 0.25, 0.35), loc=p)
    sb_parts.append(sb)
sandbags = join_objects(sb_parts, "sandbags")
box = (int(W2*0.51), int(H2*0.50), int(W2*0.60), int(H2*0.61))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "sandbags.png"))
mat = new_material("mat_sandbags", tex_path)
sandbags.data.materials.append(mat)
env_objects.append(sandbags)
export_glb(sandbags, "sandbags")

cart_parts = []
cart_bed = create_box("cart_bed", size=(1.1, 0.45, 0.35), loc=(4.2, -6.5, 0.45))
cart_parts.append(cart_bed)
cart_handle = create_box("cart_handle", size=(0.1, 1.4, 0.08), loc=(4.2, -7.4, 0.6))
cart_parts.append(cart_handle)
wheel1 = create_cylinder("cart_wheel1", radius=0.28, depth=0.1, loc=(3.85, -6.5, 0.35))
cart_parts.append(wheel1)
wheel2 = create_cylinder("cart_wheel2", radius=0.28, depth=0.1, loc=(4.55, -6.5, 0.35))
cart_parts.append(wheel2)
handcart = join_objects(cart_parts, "handcart")
box = (int(W2*0.63), int(H2*0.50), int(W2*0.82), int(H2*0.61))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "handcart.png"))
mat = new_material("mat_handcart", tex_path)
handcart.data.materials.append(mat)
env_objects.append(handcart)
export_glb(handcart, "handcart")

wagon_parts = []
wagon_bed = create_box("wagon_bed", size=(1.6, 0.6, 0.4), loc=(6.2, -6.4, 0.5))
wagon_parts.append(wagon_bed)
wagon_cover = create_box("wagon_cover", size=(1.5, 0.55, 0.7), loc=(6.2, -6.4, 1.15))
wagon_parts.append(wagon_cover)
wagon_wheel1 = create_cylinder("wagon_wheel1", radius=0.35, depth=0.12, loc=(5.6, -6.4, 0.4))
wagon_parts.append(wagon_wheel1)
wagon_wheel2 = create_cylinder("wagon_wheel2", radius=0.35, depth=0.12, loc=(6.8, -6.4, 0.4))
wagon_parts.append(wagon_wheel2)
wagon_wheel3 = create_cylinder("wagon_wheel3", radius=0.35, depth=0.12, loc=(5.6, -6.0, 0.4))
wagon_parts.append(wagon_wheel3)
wagon_wheel4 = create_cylinder("wagon_wheel4", radius=0.35, depth=0.12, loc=(6.8, -6.0, 0.4))
wagon_parts.append(wagon_wheel4)
covered_wagon = join_objects(wagon_parts, "covered_wagon")
box = (int(W2*0.85), int(H2*0.50), int(W2*0.99), int(H2*0.62))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "covered_wagon.png"))
mat = new_material("mat_covered_wagon", tex_path)
covered_wagon.data.materials.append(mat)
env_objects.append(covered_wagon)
export_glb(covered_wagon, "covered_wagon")

# --- Row 4: Trees, grass, rocks, dead tree ---
def make_tree(name, trunk_radius, trunk_depth, trunk_loc, leaves_size, leaves_loc, tex_box):
    parts = []
    trunk = create_cylinder(f"{name}_trunk", radius=trunk_radius, depth=trunk_depth, loc=trunk_loc)
    parts.append(trunk)
    leaves = create_box(f"{name}_leaves", size=leaves_size, loc=leaves_loc)
    parts.append(leaves)
    tree = join_objects(parts, name)
    tex_path = crop_and_save(IMG2, tex_box, os.path.join(TEX_DIR, f"{name}.png"))
    mat = new_material(f"mat_{name}", tex_path)
    tree.data.materials.append(mat)
    env_objects.append(tree)
    export_glb(tree, name)
    return tree

make_tree("tree_large_1", 0.18, 1.4, (-3.0, -8.6, 0.7), (1.2, 1.2, 1.0), (-3.0, -8.6, 1.8),
    (int(W2*0.02), int(H2*0.63), int(W2*0.11), int(H2*0.76)))
make_tree("tree_large_2", 0.18, 1.4, (-1.5, -8.6, 0.7), (1.2, 1.2, 1.0), (-1.5, -8.6, 1.8),
    (int(W2*0.12), int(H2*0.63), int(W2*0.20), int(H2*0.76)))
make_tree("tree_medium", 0.14, 1.1, (0.2, -8.6, 0.55), (0.9, 0.9, 0.8), (0.2, -8.6, 1.4),
    (int(W2*0.22), int(H2*0.65), int(W2*0.29), int(H2*0.76)))
make_tree("tree_small", 0.12, 0.9, (1.6, -8.6, 0.45), (0.7, 0.7, 0.6), (1.6, -8.6, 1.1),
    (int(W2*0.31), int(H2*0.65), int(W2*0.37), int(H2*0.75)))
tree5 = create_box("tree_tiny", size=(0.5, 0.5, 0.6), loc=(2.6, -8.6, 0.4))
box = (int(W2*0.38), int(H2*0.65), int(W2*0.42), int(H2*0.74))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "tree_tiny.png"))
mat = new_material("mat_tree_tiny", tex_path)
tree5.data.materials.append(mat)
env_objects.append(tree5)
export_glb(tree5, "tree_tiny")

grass_parts = []
for i, p in enumerate([(4.2,-8.6,0.15),(4.6,-8.6,0.15),(5.0,-8.6,0.15),(4.4,-8.4,0.15),(4.8,-8.4,0.15)]):
    g = create_box(f"grass_{i}", size=(0.18, 0.35, 0.3), loc=p)
    grass_parts.append(g)
grass = join_objects(grass_parts, "grass_tufts")
box = (int(W2*0.43), int(H2*0.63), int(W2*0.51), int(H2*0.76))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "grass_tufts.png"))
mat = new_material("mat_grass_tufts", tex_path)
grass.data.materials.append(mat)
env_objects.append(grass)
export_glb(grass, "grass_tufts")

grass2_parts = []
for i, p in enumerate([(5.4,-8.6,0.15),(5.8,-8.6,0.15),(6.2,-8.6,0.15),(5.6,-8.4,0.15),(6.0,-8.4,0.15)]):
    g = create_box(f"grass2_{i}", size=(0.18, 0.35, 0.3), loc=p)
    grass2_parts.append(g)
grass2 = join_objects(grass2_parts, "grass_tufts_2")
box = (int(W2*0.53), int(H2*0.63), int(W2*0.61), int(H2*0.76))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "grass_tufts_2.png"))
mat = new_material("mat_grass_tufts_2", tex_path)
grass2.data.materials.append(mat)
env_objects.append(grass2)
export_glb(grass2, "grass_tufts_2")

rock_parts = []
for i, p in enumerate([(6.5,-8.6,0.2),(7.0,-8.5,0.2),(7.6,-8.4,0.18),(8.1,-8.5,0.2),(8.6,-8.55,0.22)]):
    r = create_box(f"rock_{i}", size=(0.25, 0.25, 0.2), loc=p)
    rock_parts.append(r)
rocks = join_objects(rock_parts, "rocks_scatter")
box = (int(W2*0.63), int(H2*0.63), int(W2*0.86), int(H2*0.74))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "rocks_scatter.png"))
mat = new_material("mat_rocks_scatter", tex_path)
rocks.data.materials.append(mat)
env_objects.append(rocks)
export_glb(rocks, "rocks_scatter")

dead_tree_parts = []
dead_trunk = create_box("dead_trunk", size=(0.2, 0.2, 2.0), loc=(9.2, -8.6, 1.0))
dead_tree_parts.append(dead_trunk)
for i, (px, py, pz, sx, sy, sz) in enumerate([
    (9.0,-8.4,1.6,0.5,0.5,0.2),(9.4,-8.4,1.7,0.5,0.5,0.2),
    (8.8,-8.9,1.5,0.4,0.4,0.2),(9.6,-8.9,1.6,0.4,0.4,0.2),
    (9.2,-9.2,1.4,0.35,0.35,0.2)]):
    b = create_box(f"dead_branch_{i}", size=(sx,sy,sz), loc=(px,py,pz))
    dead_tree_parts.append(b)
dead_tree = join_objects(dead_tree_parts, "dead_tree")
box = (int(W2*0.89), int(H2*0.63), int(W2*0.98), int(H2*0.75))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "dead_tree.png"))
mat = new_material("mat_dead_tree", tex_path)
dead_tree.data.materials.append(mat)
env_objects.append(dead_tree)
export_glb(dead_tree, "dead_tree")

# --- Row 5: Rock piles, bushes, road, signpost, small rock ---
def make_rock_pile(name, positions, tex_box, loc_offset=(0,0,0)):
    parts = []
    for i, (px, py, pz, sx, sy, sz) in enumerate(positions):
        b = create_box(f"{name}_{i}", size=(sx,sy,sz), loc=(px+loc_offset[0], py+loc_offset[1], pz+loc_offset[2]))
        parts.append(b)
    pile = join_objects(parts, name)
    tex_path = crop_and_save(IMG2, tex_box, os.path.join(TEX_DIR, f"{name}.png"))
    mat = new_material(f"mat_{name}", tex_path)
    pile.data.materials.append(mat)
    env_objects.append(pile)
    export_glb(pile, name)
    return pile

make_rock_pile("rock_pile_1", [
    (-3.0,-9.6,0.15,0.6,0.6,0.4),(-2.5,-9.5,0.18,0.5,0.5,0.35),
    (-2.0,-9.6,0.15,0.55,0.45,0.3),(-2.7,-9.85,0.12,0.4,0.35,0.25),
    (-2.2,-9.95,0.1,0.3,0.3,0.2)],
    (int(W2*0.02), int(H2*0.84), int(W2*0.10), int(H2*0.94)))

make_rock_pile("rock_pile_2", [
    (-1.2,-9.7,0.2,0.7,0.55,0.4),(-0.7,-9.55,0.18,0.6,0.45,0.35),
    (-0.2,-9.75,0.15,0.5,0.4,0.3),(0.4,-9.6,0.18,0.45,0.35,0.3),
    (0.7,-9.85,0.12,0.35,0.3,0.25)],
    (int(W2*0.115), int(H2*0.84), int(W2*0.19), int(H2*0.94)))

bush = create_box("bush", size=(0.7, 0.7, 0.45), loc=(0.55, -9.6, 0.225))
box = (int(W2*0.25), int(H2*0.85), int(W2*0.31), int(H2*0.94))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "bush.png"))
mat = new_material("mat_bush", tex_path)
bush.data.materials.append(mat)
env_objects.append(bush)
export_glb(bush, "bush")

plants_parts = []
for i, p in enumerate([(1.2,-9.8,0.12),(1.5,-9.7,0.12),(1.8,-9.85,0.12),(2.2,-9.7,0.12),(2.5,-9.9,0.12)]):
    b = create_box(f"plant_{i}", size=(0.12, 0.18, 0.2), loc=p)
    plants_parts.append(b)
plants = join_objects(plants_parts, "small_plants")
box = (int(W2*0.33), int(H2*0.86), int(W2*0.39), int(H2*0.94))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "small_plants.png"))
mat = new_material("mat_small_plants", tex_path)
plants.data.materials.append(mat)
env_objects.append(plants)
export_glb(plants, "small_plants")

sr_parts = []
for i, p in enumerate([(3.3,-9.9,0.1),(3.7,-9.75,0.12),(4.1,-9.85,0.1),(4.5,-9.7,0.12),(4.9,-9.95,0.08)]):
    b = create_box(f"smallrock_{i}", size=(0.15, 0.15, 0.1), loc=p)
    sr_parts.append(b)
small_rocks = join_objects(sr_parts, "small_rocks")
box = (int(W2*0.40), int(H2*0.86), int(W2*0.455), int(H2*0.93))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "small_rocks.png"))
mat = new_material("mat_small_rocks", tex_path)
small_rocks.data.materials.append(mat)
env_objects.append(small_rocks)
export_glb(small_rocks, "small_rocks")

bush2 = create_box("bush_2", size=(0.5, 0.5, 0.35), loc=(4.65, -9.6, 0.175))
box = (int(W2*0.46), int(H2*0.86), int(W2*0.505), int(H2*0.94))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "bush_2.png"))
mat = new_material("mat_bush_2", tex_path)
bush2.data.materials.append(mat)
env_objects.append(bush2)
export_glb(bush2, "bush_2")

tg_parts = []
for i, p in enumerate([(5.2,-9.9,0.1),(5.6,-9.85,0.1)]):
    b = create_box(f"tinygrass_{i}", size=(0.08, 0.15, 0.15), loc=p)
    tg_parts.append(b)
tiny_grass = join_objects(tg_parts, "tiny_grass")
box = (int(W2*0.52), int(H2*0.86), int(W2*0.55), int(H2*0.93))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "tiny_grass.png"))
mat = new_material("mat_tiny_grass", tex_path)
tiny_grass.data.materials.append(mat)
env_objects.append(tiny_grass)
export_glb(tiny_grass, "tiny_grass")

tg2_parts = []
for i, p in enumerate([(5.9,-9.9,0.1),(6.3,-9.85,0.1),(6.6,-9.95,0.1)]):
    b = create_box(f"tinygrass2_{i}", size=(0.08, 0.15, 0.15), loc=p)
    tg2_parts.append(b)
tiny_grass2 = join_objects(tg2_parts, "tiny_grass_2")
box = (int(W2*0.56), int(H2*0.86), int(W2*0.60), int(H2*0.93))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "tiny_grass_2.png"))
mat = new_material("mat_tiny_grass_2", tex_path)
tiny_grass2.data.materials.append(mat)
env_objects.append(tiny_grass2)
export_glb(tiny_grass2, "tiny_grass_2")

road = create_box("dirt_road", size=(8.0, 4.0, 0.1), loc=(3.0, -10.3, 0.05))
box = (int(W2*0.37), int(H2*0.77), int(W2*0.85), int(H2*0.92))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "dirt_road.png"))
mat = new_material("mat_dirt_road", tex_path)
road.data.materials.append(mat)
env_objects.append(road)
export_glb(road, "dirt_road")

sign_parts = []
sign_post = create_box("sign_post", size=(0.1, 0.1, 1.5), loc=(8.0, -8.6, 0.75))
sign_parts.append(sign_post)
sign1 = create_box("sign1", size=(0.5, 0.12, 0.05), loc=(8.0, -8.05, 1.6))
sign_parts.append(sign1)
sign2 = create_box("sign2", size=(0.5, 0.12, 0.05), loc=(8.0, -7.9, 1.6))
sign_parts.append(sign2)
signpost = join_objects(sign_parts, "signpost")
box = (int(W2*0.855), int(H2*0.86), int(W2*0.91), int(H2*0.93))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "signpost.png"))
mat = new_material("mat_signpost", tex_path)
signpost.data.materials.append(mat)
env_objects.append(signpost)
export_glb(signpost, "signpost")

large_rock = create_box("large_rock", size=(0.7, 0.6, 0.45), loc=(9.4, -9.6, 0.225))
box = (int(W2*0.92), int(H2*0.87), int(W2*0.995), int(H2*0.95))
tex_path = crop_and_save(IMG2, box, os.path.join(TEX_DIR, "large_rock.png"))
mat = new_material("mat_large_rock", tex_path)
large_rock.data.materials.append(mat)
env_objects.append(large_rock)
export_glb(large_rock, "large_rock")

print(f"Created {len(env_objects)} environment models")
print(f"Total models: {len(char_objects) + len(env_objects)}")

# ==================== RENDER SHEET ====================
# Do NOT clear_scene() here — env_objects and char_objects still reference live objects.
# Rearrange all existing objects into a sheet layout.

render_objects = list(char_objects) + list(env_objects)

char_per_row = 9
char_spacing = 1.6
for i, obj in enumerate(char_objects):
    row = i // char_per_row
    col = i % char_per_row
    obj.location = ((col - 4) * char_spacing, (row - 2) * 2.2, 0)
    obj.rotation_euler = (0, 0, 0)
    obj.scale = (1, 1, 1)

env_per_row = 8
env_spacing = 2.2
env_start = len(char_objects)
for i, obj in enumerate(env_objects):
    row = i // env_per_row
    col = i % env_per_row
    obj.location = ((col - 3.5) * env_spacing, (env_start // env_per_row + 6 + row) * 2.6, 0)
    obj.rotation_euler = (0, 0, 0)
    obj.scale = (1, 1, 1)

# Camera
bpy.ops.object.camera_add(location=(0, -45, 22))
cam = bpy.context.active_object
cam.rotation_euler = (math.radians(80), 0, 0)
bpy.context.scene.camera = cam

# Lighting
bpy.ops.object.light_add(type='SUN', location=(10, -20, 25))
sun = bpy.context.active_object
sun.data.energy = 8
bpy.ops.object.light_add(type='AREA', location=(-10, -20, 20))
area = bpy.context.active_object
area.data.energy = 150
area.data.size = 8

# Render settings
bpy.context.scene.render.engine = 'BLENDER_EEVEE'
bpy.context.scene.render.resolution_x = 2048
bpy.context.scene.render.resolution_y = 1536
bpy.context.scene.render.resolution_percentage = 100
bpy.context.scene.render.filepath = os.path.join(RENDER_DIR, "models_sheet.png")
bpy.context.scene.render.image_settings.file_format = 'PNG'
bpy.context.scene.render.image_settings.color_mode = 'RGBA'
bpy.context.scene.render.film_transparent = True

bpy.ops.render.render(write_still=True)
print(f"Render saved: {bpy.context.scene.render.filepath}")

print("DONE! All models exported to:", MODELS_DIR)
print("Render saved to:", RENDER_DIR)