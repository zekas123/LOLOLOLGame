"""Slice Sword.fbx into wooden hilt + stone blade blank + 4 chipped stone blade quality grades,
export game-ready GLBs, and render transparent inventory icons + preview sheet.

Convention (matching make_hand_tools.py -> Godot HeldItemRenderer):
  - Origin (0, 0, 0) is the palm grip center on the hilt.
  - Blade/shaft axis is +Z in Blender -> +Y in Godot.
  - Cutting edges are along -Y / +Y in Blender -> +Z / -Z in Godot (aligned with knuckles).
  - Scaled by 0.46 so full sword is ~1.06m (~143 game units at TOOL_WORLD_SCALE=135).

Usage:
  blender -b --factory-startup --python make_sword_parts.py -- <sword_fbx> <models_out_dir> <icons_out_dir> [preview_png]
"""
import math
import os
import shutil
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
src_fbx = argv[0]
models_dir = argv[1]
icons_dir = argv[2]
preview_png = argv[3] if len(argv) > 3 else ""

os.makedirs(models_dir, exist_ok=True)
os.makedirs(icons_dir, exist_ok=True)

SWORD_SCALE = 0.46


def make_mat(name, rgba, roughness=0.88, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    m.diffuse_color = rgba
    return m


def load_normalized_sword():
    """Import Sword.fbx, rotate 90 deg around Z (so cutting edges lie on +-Y), and scale by SWORD_SCALE."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src_fbx)
    sword = next(o for o in bpy.data.objects if o.type == "MESH")
    for o in list(bpy.data.objects):
        if o != sword:
            bpy.data.objects.remove(o, do_unlink=True)

    xf = Matrix.Scale(SWORD_SCALE, 4) @ Matrix.Rotation(math.radians(90.0), 4, "Z") @ sword.matrix_world
    sword.matrix_world = Matrix.Identity(4)
    sword.data.transform(xf)
    for poly in sword.data.polygons:
        poly.use_smooth = False
    return sword


def export_glb(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for poly in obj.data.polygons:
        poly.use_smooth = False
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
    )
    print("EXPORTED", path)


def extract_part_by_materials(sword, keep_mat_names, new_name):
    mesh_copy = sword.data.copy()
    bm = bmesh.new()
    bm.from_mesh(mesh_copy)
    mat_names = [m.name if m else "" for m in mesh_copy.materials]
    to_del = [f for f in bm.faces if mat_names[f.material_index] not in keep_mat_names]
    bmesh.ops.delete(bm, geom=to_del, context="FACES")
    # Remove unused verts
    loose_v = [v for v in bm.verts if not v.link_faces]
    if loose_v:
        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh_copy)
    bm.free()
    for p in mesh_copy.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(new_name, mesh_copy)
    bpy.context.collection.objects.link(obj)
    return obj


def build_hilt(out_path):
    sword = load_normalized_sword()
    hilt = extract_part_by_materials(sword, {"LightWood", "DarkWood", "DarkSteel"}, "SwordHilt")
    bpy.data.objects.remove(sword, do_unlink=True)

    # Replace materials with rich Sawmill-carved woods (grip, dark wrap, hardwood guard/pommel)
    mat_grip = make_mat("HiltLightWood", (0.64, 0.40, 0.19, 1.0), roughness=0.85)
    mat_wrap = make_mat("HiltDarkWood", (0.34, 0.20, 0.11, 1.0), roughness=0.90)
    mat_guard = make_mat("HiltHardwood", (0.46, 0.28, 0.15, 1.0), roughness=0.84)

    old_names = [m.name if m else "" for m in hilt.data.materials]
    hilt.data.materials.clear()
    hilt.data.materials.append(mat_grip)   # 0
    hilt.data.materials.append(mat_wrap)   # 1
    hilt.data.materials.append(mat_guard)  # 2

    remap = {"LightWood": 0, "DarkWood": 1, "DarkSteel": 2}
    for p in hilt.data.polygons:
        oname = old_names[p.material_index] if p.material_index < len(old_names) else "Hardwood"
        p.material_index = remap.get(oname, 2)

    export_glb(hilt, out_path)


def add_stone_tang(bm, core_mat_idx=0):
    """Add a solid stone tang at the bottom of the blade (z = 0.08..0.165) and cap open blade base."""
    # Cap any open boundary loop at bottom of blade first
    boundary_edges = [e for e in bm.edges if e.is_boundary]
    if boundary_edges:
        res = bmesh.ops.contextual_create(bm, geom=boundary_edges)
        for f in res.get("faces", []):
            f.material_index = core_mat_idx

    # Add rectangular stone tang block that tucks neatly inside the hilt crossguard
    ret = bmesh.ops.create_cube(
        bm,
        size=1.0,
        matrix=Matrix.Translation((0.0, 0.0, 0.125)) @ Matrix.Diagonal((0.009, 0.036, 0.085, 1.0)),
    )
    for v in ret["verts"]:
        for f in v.link_faces:
            f.material_index = core_mat_idx
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def make_wedge_cutter(name, y_side, z_pos, depth, height, rot_x_deg=0.0, mat_idx=0):
    """Create a sharp triangular 3D wedge prism to carve a chip/notch out of the blade edge."""
    bm = bmesh.new()
    # Blade cutting edges sit near y = +-0.058 (after 0.46 scale: 0.127 * 0.46 = 0.0584).
    # Build a triangular wedge in Y-Z extruded across X (-0.06 .. +0.06).
    y_outer = y_side * 0.085
    y_inner = y_side * (0.058 - depth)
    hw_x = 0.055
    pts_2d = [
        (y_outer, z_pos + height * 0.62),
        (y_outer, z_pos - height * 0.62),
        (y_inner, z_pos),
    ]
    v_neg = [bm.verts.new(Vector((-hw_x, y, z))) for (y, z) in pts_2d]
    v_pos = [bm.verts.new(Vector((hw_x, y, z))) for (y, z) in pts_2d]
    bm.faces.new(v_neg)
    bm.faces.new(list(reversed(v_pos)))
    for i in range(3):
        inext = (i + 1) % 3
        bm.faces.new((v_neg[i], v_pos[i], v_pos[inext], v_neg[inext]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    for p in m.polygons:
        p.material_index = mat_idx
    obj = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(obj)
    if abs(rot_x_deg) > 0.01:
        obj.rotation_euler = Euler((math.radians(rot_x_deg), 0.0, 0.0), "XYZ")
    return obj


def apply_boolean_cutters(target_obj, cutters):
    for cutter in cutters:
        mod = target_obj.modifiers.new(name="Chip", type="BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = cutter
        bpy.context.view_layer.objects.active = target_obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(cutter, do_unlink=True)
    for p in target_obj.data.polygons:
        p.use_smooth = False


def build_stone_blade_blank(out_path):
    """Unsharpened thick rough gray stone blank crafted on Workbench."""
    sword = load_normalized_sword()
    blade = extract_part_by_materials(sword, {"Steel", "LightSteel"}, "StoneBladeBlank")
    bpy.data.objects.remove(sword, do_unlink=True)

    mat_rough = make_mat("RoughStoneBlank", (0.37, 0.37, 0.39, 1.0), roughness=0.96, metallic=0.0)
    blade.data.materials.clear()
    blade.data.materials.append(mat_rough)
    for p in blade.data.polygons:
        p.material_index = 0

    bm = bmesh.new()
    bm.from_mesh(blade.data)
    add_stone_tang(bm, 0)

    # Thicken X (flat), blunt edges & shorten/round tip, add chiseled stone lumpiness
    for i, v in enumerate(bm.verts):
        v.co.x *= 2.5
        v.co.y *= 0.88
        if v.co.z > 0.76:
            v.co.z = 0.76 + (v.co.z - 0.76) * 0.35
        # Deterministic rough flint facets
        wobble_y = 0.0045 * math.sin(v.co.z * 31.0 + v.co.x * 40.0)
        wobble_x = 0.0028 * math.cos(v.co.z * 27.0 + v.co.y * 35.0)
        v.co.y += wobble_y
        v.co.x += wobble_x

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(blade.data)
    bm.free()
    export_glb(blade, out_path)


def build_stone_blade_grade(grade, out_path):
    """Build sharpened stone blade grade 1..4:
      grade 1 (quality 1..30): 7 deep chips + snapped broken tip, dull dark stone
      grade 2 (quality 31..65): 4 medium chips, medium gray stone
      grade 3 (quality 66..92): 1 small nick, crisp gray stone
      grade 4 (quality 93..100): 0 chips, razor-clean flint with pale polished bevel
    """
    sword = load_normalized_sword()
    blade = extract_part_by_materials(sword, {"Steel", "LightSteel"}, f"StoneBladeG{grade}")
    bpy.data.objects.remove(sword, do_unlink=True)

    palettes = {
        1: ((0.35, 0.35, 0.37, 1.0), (0.43, 0.43, 0.45, 1.0), 0.94),
        2: ((0.39, 0.40, 0.42, 1.0), (0.50, 0.51, 0.54, 1.0), 0.90),
        3: ((0.42, 0.43, 0.46, 1.0), (0.57, 0.59, 0.62, 1.0), 0.84),
        4: ((0.45, 0.47, 0.50, 1.0), (0.68, 0.71, 0.75, 1.0), 0.74),
    }
    core_col, edge_col, rough = palettes[grade]

    old_names = [m.name if m else "" for m in blade.data.materials]
    mat_core = make_mat(f"StoneCoreG{grade}", core_col, roughness=rough, metallic=0.0)
    mat_edge = make_mat(f"StoneEdgeG{grade}", edge_col, roughness=max(0.65, rough - 0.08), metallic=0.02)
    blade.data.materials.clear()
    blade.data.materials.append(mat_core)  # 0
    blade.data.materials.append(mat_edge)  # 1

    for p in blade.data.polygons:
        oname = old_names[p.material_index] if p.material_index < len(old_names) else "Steel"
        p.material_index = 1 if oname == "LightSteel" else 0

    bm = bmesh.new()
    bm.from_mesh(blade.data)
    # First heal any built-in notches from Sword.fbx along the main blade body (z = 0.165..0.735)
    # so grade 4 (93..100) is truly 100% chip-free and lower grades show purely quality-driven chips!
    for v in bm.verts:
        if 0.165 <= v.co.z <= 0.735 and abs(v.co.y) > 0.014:
            sign_y = 1.0 if v.co.y >= 0.0 else -1.0
            if abs(v.co.x) < 0.0025:
                v.co.y = sign_y * max(abs(v.co.y), 0.0575)
            else:
                v.co.y = sign_y * max(abs(v.co.y), 0.0415)
    add_stone_tang(bm, 0)
    # Stone blades are slightly chunkier in X than steel (1.45x) so chips read super clearly in 3D
    for v in bm.verts:
        v.co.x *= 1.45
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(blade.data)
    bm.free()

    cutters = []
    if grade == 1:
        # Heavy chips along both edges (-Y and +Y, Z range ~0.18..0.85) + diagonal broken tip!
        specs = [
            (-1.0, 0.25, 0.024, 0.048),
            ( 1.0, 0.31, 0.021, 0.042),
            (-1.0, 0.42, 0.028, 0.056),
            ( 1.0, 0.50, 0.025, 0.052),
            (-1.0, 0.60, 0.022, 0.045),
            ( 1.0, 0.68, 0.027, 0.054),
            (-1.0, 0.76, 0.022, 0.040),
        ]
        for idx, (side, zp, dep, h) in enumerate(specs):
            cutters.append(make_wedge_cutter(f"Cut1_{idx}", side, zp, dep, h))
        # Diagonal broken tip cutter!
        bpy.ops.mesh.primitive_cube_add(size=0.22, location=(0.0, -0.02, 0.90))
        tip_cut = bpy.context.active_object
        tip_cut.rotation_euler = Euler((math.radians(26.0), 0.0, 0.0), "XYZ")
        cutters.append(tip_cut)
    elif grade == 2:
        specs = [
            (-1.0, 0.30, 0.018, 0.036),
            ( 1.0, 0.46, 0.020, 0.040),
            (-1.0, 0.62, 0.017, 0.034),
            ( 1.0, 0.74, 0.015, 0.030),
        ]
        for idx, (side, zp, dep, h) in enumerate(specs):
            cutters.append(make_wedge_cutter(f"Cut2_{idx}", side, zp, dep, h))
    elif grade == 3:
        cutters.append(make_wedge_cutter("Cut3_0", -1.0, 0.54, 0.012, 0.024))

    if cutters:
        apply_boolean_cutters(blade, cutters)

    export_glb(blade, out_path)


def render_icon_from_glbs(glb_paths, out_png, res=256, tilt_deg=-42.0):
    """Render a crisp diagonal RPG inventory icon from one or more GLBs."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for p in glb_paths:
        bpy.ops.import_scene.gltf(filepath=p)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.collection.objects.link(pivot)
    for o in meshes:
        if o.parent is None:
            o.parent = pivot
    # Use ZYX order: first Z=86 turns broadside to camera (-Y), then Y=-42 tilts diagonally in screen X-Z,
    # then X=-12 pitches face slightly up toward the key sun light!
    pivot.rotation_euler = Euler((math.radians(-12.0), math.radians(tilt_deg), math.radians(86.0)), "ZYX")

    bpy.context.view_layer.update()
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in meshes:
        for corner in o.bound_box:
            v = o.matrix_world @ Vector(corner)
            mins = Vector((min(mins.x, v.x), min(mins.y, v.y), min(mins.z, v.z)))
            maxs = Vector((max(maxs.x, v.x), max(maxs.y, v.y), max(maxs.z, v.z)))
    center = (mins + maxs) * 0.5
    span = max(maxs.x - mins.x, maxs.z - mins.z)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = span * 1.12
    cam = bpy.data.objects.new("cam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    cam.location = (center.x, center.y - span * 3.5, center.z + span * 0.12)
    direction = center - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # Soft world fill so dark wood & stone facets are bright and readable at 48x48
    world = bpy.data.worlds.new("IconWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.45, 0.46, 0.49, 1.0)
        bg.inputs[1].default_value = 1.1
    bpy.context.scene.world = world

    for lname, energy, rot in [("key", 3.4, (58, 0, -22)), ("fill", 1.8, (72, 0, 35)), ("rim", 1.4, (35, 0, 165))]:
        ld = bpy.data.lights.new(lname, "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new(lname, ld)
        bpy.context.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)

    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = res
    scn.render.resolution_y = res
    scn.render.film_transparent = True
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.render.filepath = out_png
    scn.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    print("ICON", out_png)


hilt_glb = os.path.join(models_dir, "sword_hilt.glb")
blank_glb = os.path.join(models_dir, "stone_blade_blank.glb")
grade_glbs = {g: os.path.join(models_dir, f"stone_blade_g{g}.glb") for g in (1, 2, 3, 4)}

build_hilt(hilt_glb)
build_stone_blade_blank(blank_glb)
for g in (1, 2, 3, 4):
    build_stone_blade_grade(g, grade_glbs[g])

# Render inventory icons
render_icon_from_glbs([hilt_glb], os.path.join(icons_dir, "sword_hilt.png"))
render_icon_from_glbs([blank_glb], os.path.join(icons_dir, "stone_blade_blank.png"))
for g in (1, 2, 3, 4):
    b_icon = os.path.join(icons_dir, f"stone_blade_g{g}.png")
    s_icon = os.path.join(icons_dir, f"stone_sword_g{g}.png")
    render_icon_from_glbs([grade_glbs[g]], b_icon)
    render_icon_from_glbs([hilt_glb, grade_glbs[g]], s_icon)

# Default icons for ItemDef (.tres)
shutil.copyfile(os.path.join(icons_dir, "stone_blade_g3.png"), os.path.join(icons_dir, "stone_blade.png"))
shutil.copyfile(os.path.join(icons_dir, "stone_sword_g3.png"), os.path.join(icons_dir, "stone_sword.png"))

# Optional contact sheet showing Hilt, Blank, and Assembled Swords G1..G4 side-by-side!
if preview_png:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lineup = [
        ([hilt_glb], -1.25),
        ([blank_glb], -0.75),
        ([hilt_glb, grade_glbs[1]], -0.25),
        ([hilt_glb, grade_glbs[2]], 0.25),
        ([hilt_glb, grade_glbs[3]], 0.75),
        ([hilt_glb, grade_glbs[4]], 1.25),
    ]
    for paths_list, xpos in lineup:
        grp = bpy.data.objects.new(f"grp_{xpos}", None)
        bpy.context.collection.objects.link(grp)
        for p in paths_list:
            bpy.ops.import_scene.gltf(filepath=p)
            for o in bpy.context.selected_objects:
                if o.parent is None:
                    o.parent = grp
        grp.location.x = xpos
        # Broadside facing camera (-Y): rotate 90 deg around Z!
        grp.rotation_euler = Euler((0.0, 0.0, math.radians(82.0)), "XYZ")

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 3.1
    cam = bpy.data.objects.new("cam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    cam.location = (0.0, -3.5, 0.36)
    cam.rotation_euler = (Vector((0.0, 0.0, 0.32)) - cam.location).to_track_quat("-Z", "Y").to_euler()

    for lname, energy, rot in [("key", 3.6, (50, 0, 25)), ("fill", 1.6, (60, 0, 205))]:
        ld = bpy.data.lights.new(lname, "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new(lname, ld)
        bpy.context.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)

    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 1400
    scn.render.resolution_y = 620
    scn.render.film_transparent = True
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.render.filepath = preview_png
    scn.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", preview_png)
