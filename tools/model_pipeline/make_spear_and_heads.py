"""Generate stone_spear.glb + icon, plus stone tool head blank & sharpened icons.

Usage:
  blender -b --factory-startup --python make_spear_and_heads.py -- <spear_glb> <tools_dir> <icons_dir>
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
spear_src = argv[0]
tools_dir = argv[1]
icons_dir = argv[2]

os.makedirs(tools_dir, exist_ok=True)
os.makedirs(icons_dir, exist_ok=True)


def make_mat(name, rgba, roughness=0.88, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    m.diffuse_color = rgba
    return m


def build_stone_spear(out_glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=spear_src)
    spear = next(o for o in bpy.data.objects if o.type == "MESH")
    for o in list(bpy.data.objects):
        if o != spear:
            bpy.data.objects.remove(o, do_unlink=True)

    # Apply world matrix & uniform scale first, then align longest axis strictly along +Z with grip at (0,0,0).
    scale_f = 0.165
    xf = Matrix.Scale(scale_f, 4) @ spear.matrix_world
    spear.matrix_world = Matrix.Identity(4)
    spear.data.transform(xf)

    pts = [v.co.copy() for v in spear.data.vertices]
    spans = [
        max(p.x for p in pts) - min(p.x for p in pts),
        max(p.y for p in pts) - min(p.y for p in pts),
        max(p.z for p in pts) - min(p.z for p in pts),
    ]
    long_ax = max(range(3), key=lambda i: spans[i])
    if long_ax == 0:
        spear.data.transform(Matrix.Rotation(math.radians(-90.0), 4, "Y"))
    elif long_ax == 1:
        spear.data.transform(Matrix.Rotation(math.radians(90.0), 4, "X"))

    # Ensure the wider spearhead tip is at +Z (compare radial spread near max_z vs min_z).
    pts = [v.co.copy() for v in spear.data.vertices]
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    span_z = max_z - min_z
    lo_r = max((math.hypot(p.x, p.y) for p in pts if p.z < min_z + 0.25 * span_z), default=0.0)
    hi_r = max((math.hypot(p.x, p.y) for p in pts if p.z > max_z - 0.25 * span_z), default=0.0)
    if lo_r > hi_r:
        spear.data.transform(Matrix.Rotation(math.radians(180.0), 4, "X"))

    # Center X/Y on (0,0) and place grip (0,0,0) ~34% from butt end so spear extends forward (+Z).
    pts = [v.co.copy() for v in spear.data.vertices]
    cx = 0.5 * (min(p.x for p in pts) + max(p.x for p in pts))
    cy = 0.5 * (min(p.y for p in pts) + max(p.y for p in pts))
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    grip_z = min_z + 0.34 * (max_z - min_z)
    spear.data.transform(Matrix.Translation((-cx, -cy, -grip_z)))

    mat_dark = make_mat("SpearDarkWood", (0.34, 0.20, 0.11, 1.0), roughness=0.90)
    mat_light = make_mat("SpearLightWood", (0.60, 0.37, 0.18, 1.0), roughness=0.86)
    mat_stone = make_mat("SpearStoneCore", (0.40, 0.41, 0.44, 1.0), roughness=0.92)
    mat_edge = make_mat("SpearStoneEdge", (0.58, 0.60, 0.65, 1.0), roughness=0.78)

    old_names = [m.name if m else "" for m in spear.data.materials]
    spear.data.materials.clear()
    for m in (mat_dark, mat_light, mat_stone, mat_edge):
        spear.data.materials.append(m)
    remap = {"DarkWood": 0, "LightWood": 1, "Steel": 2, "LightSteel": 3}
    for p in spear.data.polygons:
        oname = old_names[p.material_index] if p.material_index < len(old_names) else "Steel"
        p.material_index = remap.get(oname, 2)
        p.use_smooth = False

    bpy.ops.object.select_all(action="DESELECT")
    spear.select_set(True)
    bpy.context.view_layer.objects.active = spear
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_apply=True)
    print("EXPORTED", out_glb)


def render_glb_icon(glb_path, out_png, rot_euler_deg=(-10, -42, 85), mat_override_rgba=None, flatten_z_keep_min=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]

    if flatten_z_keep_min is not None:
        # Keep non-wood head faces (or upper faces above z threshold) for intact tool heads!
        for o in meshes:
            mat_names = [m.name if m else "" for m in o.data.materials]
            bm = bmesh.new()
            bm.from_mesh(o.data)
            del_f = []
            for f in bm.faces:
                mn = mat_names[f.material_index] if f.material_index < len(mat_names) else ""
                if "Wood" in mn or "Handle" in mn or "Shaft" in mn:
                    del_f.append(f)
                elif not ("Stone" in mn or "Head" in mn or "Metal" in mn or "Blade" in mn) and f.calc_center_median().z < flatten_z_keep_min:
                    del_f.append(f)
            if del_f:
                bmesh.ops.delete(bm, geom=del_f, context="FACES")
            loose_v = [v for v in bm.verts if not v.link_faces]
            if loose_v:
                bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
            bm.to_mesh(o.data)
            bm.free()

    if mat_override_rgba is not None:
        rough_mat = make_mat("BlankStone", mat_override_rgba, roughness=0.96)
        rough_mat.use_backface_culling = False
        for o in meshes:
            o.data.materials.clear()
            o.data.materials.append(rough_mat)
            for p in o.data.polygons:
                p.material_index = 0

    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.collection.objects.link(pivot)
    for o in meshes:
        if o.parent is None:
            o.parent = pivot
    pivot.rotation_euler = Euler([math.radians(a) for a in rot_euler_deg], "ZYX")
    bpy.context.view_layer.update()

    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in meshes:
        for corner in o.bound_box:
            v = o.matrix_world @ Vector(corner)
            mins = Vector((min(mins.x, v.x), min(mins.y, v.y), min(mins.z, v.z)))
            maxs = Vector((max(maxs.x, v.x), max(maxs.y, v.y), max(maxs.z, v.z)))
    center = (mins + maxs) * 0.5
    span = max(maxs.x - mins.x, maxs.z - mins.z, 0.05)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = span * 1.15
    cam = bpy.data.objects.new("cam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    cam.location = (center.x, center.y - span * 3.5, center.z + span * 0.1)
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

    world = bpy.data.worlds.new("W")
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
    scn.render.resolution_x = 256
    scn.render.resolution_y = 256
    scn.render.film_transparent = True
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.render.filepath = out_png
    scn.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    print("ICON", out_png)


def build_tool_handle(out_glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()

    # Main wooden shaft along Z (-0.22 .. +0.55), slight flare near head socket (+Z)
    rings = [
        (-0.22, 0.024, 0),
        (-0.18, 0.028, 0),
        (-0.08, 0.025, 1),
        (0.08, 0.025, 1),
        (0.12, 0.024, 0),
        (0.45, 0.026, 0),
        (0.55, 0.032, 0),
    ]
    segs = 8
    prev_verts = None
    for z, rad, mat_idx in rings:
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            v = bm.verts.new((rad * math.cos(ang), rad * math.sin(ang), z))
            ring.append(v)
        if prev_verts is not None:
            for s in range(segs):
                sn = (s + 1) % segs
                f = bm.faces.new((prev_verts[s], prev_verts[sn], ring[sn], ring[s]))
                f.material_index = mat_idx
        else:
            f = bm.faces.new(list(reversed(ring)))
            f.material_index = mat_idx
        prev_verts = ring
    f_top = bm.faces.new(prev_verts)
    f_top.material_index = 0

    mesh = bpy.data.meshes.new("ToolHandleMesh")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = False

    obj = bpy.data.objects.new("ToolHandle", mesh)
    bpy.context.collection.objects.link(obj)

    mat_wood = make_mat("HandleWood", (0.48, 0.30, 0.15, 1.0), roughness=0.88)
    mat_wrap = make_mat("HandleGrip", (0.24, 0.14, 0.09, 1.0), roughness=0.92)
    obj.data.materials.append(mat_wood)
    obj.data.materials.append(mat_wrap)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_apply=True)
    print("EXPORTED", out_glb)


spear_out = os.path.join(tools_dir, "stone_spear.glb")
build_stone_spear(spear_out)
render_glb_icon(spear_out, os.path.join(icons_dir, "stone_spear.png"), rot_euler_deg=(-12, -42, 85))

handle_out = os.path.join(tools_dir, "tool_handle.glb")
build_tool_handle(handle_out)
render_glb_icon(handle_out, os.path.join(icons_dir, "tool_handle.png"), rot_euler_deg=(-14, -40, 40))

# Render blank & sharpened head icons from existing tool GLBs
for tname, zcut, erot in [
    ("pickaxe", 0.56, (-14, -34, 15)),
    ("axe", 0.52, (-14, -34, 15)),
    ("shovel", 0.52, (32, -28, 12)),
]:
    src = os.path.join(tools_dir, f"{tname}.glb")
    if os.path.isfile(src):
        render_glb_icon(src, os.path.join(icons_dir, f"{tname}_head_blank.png"),
                        rot_euler_deg=erot, mat_override_rgba=(0.35, 0.36, 0.38, 1.0), flatten_z_keep_min=zcut)
        render_glb_icon(src, os.path.join(icons_dir, f"{tname}_head.png"),
                        rot_euler_deg=erot, mat_override_rgba=(0.56, 0.58, 0.62, 1.0), flatten_z_keep_min=zcut)
