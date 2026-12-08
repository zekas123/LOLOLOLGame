"""Generate low-poly 3D hand-held tool models matching LOLOLOLGame's art style.

Coordinate convention (Blender -> glTF -> Godot):
  - Origin (0, 0, 0) is the exact palm grip center on the handle.
  - Shaft axis is +Z in Blender -> +Y in Godot (head at +Y, pommel at -Y).
  - Striking edge / front face is -Y in Blender -> +Z in Godot.

Usage:
  blender -b --factory-startup --python make_hand_tools.py -- <out_dir> [preview_png]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out_dir = argv[0] if argv else "assets/models/tools"
preview_png = argv[1] if len(argv) > 1 else ""
os.makedirs(out_dir, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, roughness=0.88, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    m.diffuse_color = rgba
    return m


def new_obj(name, bm, mat):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def add_lofted_tube(bm, points, radii_x, radii_y, sides=7, cap_ends=True, twist_seed=0.0):
    """Build a faceted low-poly tube along 3D spine points."""
    rings = []
    n = len(points)
    for i, p in enumerate(points):
        if i == 0:
            tangent = (points[1] - points[0]).normalized()
        elif i == n - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[i + 1] - points[i - 1]).normalized()

        ref = Vector((1, 0, 0)) if abs(tangent.x) < 0.85 else Vector((0, 1, 0))
        side = tangent.cross(ref).normalized()
        binorm = side.cross(tangent).normalized()

        rx = radii_x[i]
        ry = radii_y[i]
        ring = []
        for s in range(sides):
            ang = (2.0 * math.pi * s / sides) + twist_seed * i
            # Subtle deterministic organic facet jitter
            jitter = 1.0 + 0.05 * math.sin(i * 2.3 + s * 1.9)
            offset = (side * (math.cos(ang) * rx) + binorm * (math.sin(ang) * ry)) * jitter
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return rings


def add_knot(bm, pos, direction, radius=0.014, length=0.028):
    d = direction.normalized()
    p0 = pos - d * 0.006
    p1 = pos + d * length
    add_lofted_tube(bm, [p0, p1], [radius, radius * 0.55], [radius, radius * 0.55], sides=5)


def export_joined_glb(name, objects, out_path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    for poly in joined.data.polygons:
        poly.use_smooth = False
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
    )
    print("EXPORTED", out_path)
    return joined


def build_pickaxe(out_path):
    reset_scene()
    mat_wood = make_mat("Wood", (0.62, 0.37, 0.17, 1.0), roughness=0.86)
    mat_wrap = make_mat("LeatherWrap", (0.34, 0.21, 0.12, 1.0), roughness=0.92)
    mat_stone = make_mat("StoneHead", (0.50, 0.44, 0.39, 1.0), roughness=0.90)

    # 1. Handle (z from -0.22 to +0.58, grip at 0.0)
    bm_wood = bmesh.new()
    zs = [-0.22, -0.11, 0.0, 0.14, 0.28, 0.42, 0.54, 0.59]
    pts = [Vector((0.0, 0.014 * math.sin(z * 5.2), z)) for z in zs]
    rx = [0.029, 0.026, 0.025, 0.026, 0.027, 0.029, 0.027, 0.024]
    ry = [0.032, 0.029, 0.028, 0.029, 0.030, 0.032, 0.029, 0.026]
    add_lofted_tube(bm_wood, pts, rx, ry, sides=7, twist_seed=0.06)
    add_knot(bm_wood, Vector((0.02, 0.01, -0.09)), Vector((0.8, 0.4, 0.3)), 0.011, 0.018)
    add_knot(bm_wood, Vector((-0.02, -0.01, 0.21)), Vector((-0.8, -0.3, 0.3)), 0.011, 0.018)
    o_wood = new_obj("Handle", bm_wood, mat_wood)

    # 2. Leather bindings under head
    bm_wrap = bmesh.new()
    for wz in (0.39, 0.43):
        add_lofted_tube(
            bm_wrap,
            [Vector((0, 0, wz - 0.015)), Vector((0, 0, wz + 0.015))],
            [0.034, 0.034],
            [0.036, 0.036],
            sides=7,
        )
    o_wrap = new_obj("Wrap", bm_wrap, mat_wrap)

    # 3. Stone pickaxe head (socket at z=0.50, prongs curving along -Y and +Y)
    bm_stone = bmesh.new()
    # Center collar block
    bmesh.ops.create_cube(bm_stone, size=1.0, matrix=Matrix.Translation((0, 0, 0.50)) @ Matrix.Diagonal((0.088, 0.115, 0.105, 1.0)))
    bmesh.ops.bevel(bm_stone, geom=list(bm_stone.edges), offset=0.014, segments=1, affect="EDGES")

    # Front prong (-Y -> Godot +Z) and Back prong (+Y -> Godot -Z)
    for sign in (-1.0, 1.0):
        prong_pts = [
            Vector((0.0, sign * 0.045, 0.505)),
            Vector((0.0, sign * 0.145, 0.495)),
            Vector((0.0, sign * 0.255, 0.455)),
            Vector((0.0, sign * 0.345, 0.388)),
        ]
        prx = [0.036, 0.030, 0.020, 0.005]
        pry = [0.046, 0.038, 0.025, 0.006]
        add_lofted_tube(bm_stone, prong_pts, prx, pry, sides=6, twist_seed=0.0)
    o_stone = new_obj("Head", bm_stone, mat_stone)

    export_joined_glb("Pickaxe", [o_wood, o_wrap, o_stone], out_path)


def build_axe(out_path):
    reset_scene()
    mat_wood = make_mat("Wood", (0.63, 0.38, 0.17, 1.0), roughness=0.86)
    mat_wrap = make_mat("LeatherWrap", (0.33, 0.20, 0.12, 1.0), roughness=0.92)
    mat_stone = make_mat("StoneBlade", (0.52, 0.46, 0.40, 1.0), roughness=0.88)
    mat_edge = make_mat("StoneEdge", (0.64, 0.58, 0.51, 1.0), roughness=0.82)

    # 1. Curved handle
    bm_wood = bmesh.new()
    zs = [-0.20, -0.10, 0.0, 0.12, 0.25, 0.38, 0.50, 0.56]
    pts = [Vector((0.0, -0.018 * math.sin(z * 5.6), z)) for z in zs]
    rx = [0.031, 0.026, 0.025, 0.026, 0.027, 0.029, 0.028, 0.024]
    ry = [0.036, 0.030, 0.029, 0.030, 0.032, 0.034, 0.031, 0.027]
    add_lofted_tube(bm_wood, pts, rx, ry, sides=7, twist_seed=0.04)
    add_knot(bm_wood, Vector((0.02, -0.01, 0.15)), Vector((0.7, -0.4, 0.3)), 0.011, 0.017)
    o_wood = new_obj("Handle", bm_wood, mat_wood)

    # 2. Leather wrap
    bm_wrap = bmesh.new()
    add_lofted_tube(
        bm_wrap,
        [Vector((0, 0.01, 0.37)), Vector((0, 0.01, 0.415))],
        [0.034, 0.035],
        [0.038, 0.039],
        sides=7,
    )
    o_wrap = new_obj("Wrap", bm_wrap, mat_wrap)

    # 3. Chiseled stone axe head (poll toward +Y, flared blade toward -Y)
    bm_head = bmesh.new()
    # Cross-section stations from back poll (+Y) to blade bevel (-Y)
    # Each station: (y, z_center, z_half_height, x_half_thickness)
    stations = [
        (0.070, 0.485, 0.046, 0.034),
        (0.015, 0.485, 0.052, 0.040),
        (-0.050, 0.480, 0.062, 0.032),
        (-0.135, 0.465, 0.092, 0.022),
        (-0.205, 0.448, 0.128, 0.012),
    ]
    rings = []
    for y, zc, zh, xh in stations:
        # 6-vertex hexagonal cross section in X-Z plane
        ring = [
            bm_head.verts.new(Vector((0.0, y, zc + zh))),
            bm_head.verts.new(Vector((xh, y, zc + zh * 0.52))),
            bm_head.verts.new(Vector((xh, y, zc - zh * 0.52))),
            bm_head.verts.new(Vector((0.0, y, zc - zh))),
            bm_head.verts.new(Vector((-xh, y, zc - zh * 0.52))),
            bm_head.verts.new(Vector((-xh, y, zc + zh * 0.52))),
        ]
        rings.append(ring)

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(6):
            sn = (s + 1) % 6
            bm_head.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm_head.faces.new(list(reversed(rings[0])))
    bm_head.faces.new(rings[-1])
    o_head = new_obj("Head", bm_head, mat_stone)

    # 4. Sharpened lighter stone cutting edge cap along front (-Y)
    bm_edge = bmesh.new()
    r_base = [
        bm_edge.verts.new(Vector((0.0, -0.202, 0.448 + 0.126))),
        bm_edge.verts.new(Vector((0.012, -0.202, 0.448 + 0.064))),
        bm_edge.verts.new(Vector((0.012, -0.202, 0.448 - 0.064))),
        bm_edge.verts.new(Vector((0.0, -0.202, 0.448 - 0.126))),
        bm_edge.verts.new(Vector((-0.012, -0.202, 0.448 - 0.064))),
        bm_edge.verts.new(Vector((-0.012, -0.202, 0.448 + 0.064))),
    ]
    r_tip = [
        bm_edge.verts.new(Vector((0.0, -0.240, 0.445 + 0.134))),
        bm_edge.verts.new(Vector((0.002, -0.250, 0.445 + 0.066))),
        bm_edge.verts.new(Vector((0.002, -0.250, 0.445 - 0.066))),
        bm_edge.verts.new(Vector((0.0, -0.236, 0.445 - 0.134))),
        bm_edge.verts.new(Vector((-0.002, -0.250, 0.445 - 0.066))),
        bm_edge.verts.new(Vector((-0.002, -0.250, 0.445 + 0.066))),
    ]
    for s in range(6):
        sn = (s + 1) % 6
        bm_edge.faces.new((r_base[s], r_base[sn], r_tip[sn], r_tip[s]))
    bm_edge.faces.new(list(reversed(r_base)))
    bm_edge.faces.new(r_tip)
    o_edge = new_obj("BladeEdge", bm_edge, mat_edge)

    export_joined_glb("Axe", [o_wood, o_wrap, o_head, o_edge], out_path)


def build_shovel(out_path):
    reset_scene()
    mat_wood = make_mat("Wood", (0.63, 0.38, 0.17, 1.0), roughness=0.86)
    mat_stone = make_mat("StoneSpade", (0.53, 0.47, 0.41, 1.0), roughness=0.87)

    # Origin (0,0,0) sits right on the D-handle crossbar for RightHand, while the
    # wooden shaft extends to z=+0.66m (passing straight through LeftHand in Digging!)
    # and the stone spade blade extends from z=+0.66m to +0.98m.
    bm_wood = bmesh.new()
    # D-grip crossbar at z=0.0 (RightHand grip!) + side arms meeting shaft at z=+0.12
    add_lofted_tube(
        bm_wood,
        [Vector((-0.072, 0.0, 0.0)), Vector((0.072, 0.0, 0.0))],
        [0.020, 0.020], [0.020, 0.020], sides=6,
    )
    add_lofted_tube(
        bm_wood,
        [Vector((-0.065, 0.0, 0.0)), Vector((0.0, 0.0, 0.12))],
        [0.019, 0.021], [0.019, 0.021], sides=6,
    )
    add_lofted_tube(
        bm_wood,
        [Vector((0.065, 0.0, 0.0)), Vector((0.0, 0.0, 0.12))],
        [0.019, 0.021], [0.019, 0.021], sides=6,
    )

    zs = [0.11, 0.24, 0.38, 0.52, 0.66]
    pts = [Vector((0.0, 0.0, z)) for z in zs]
    rx = [0.025, 0.024, 0.024, 0.025, 0.026]
    ry = [0.026, 0.025, 0.025, 0.026, 0.027]
    add_lofted_tube(bm_wood, pts, rx, ry, sides=7)
    add_knot(bm_wood, Vector((0.02, 0.01, 0.38)), Vector((0.8, 0.3, 0.3)), 0.010, 0.016)
    o_wood = new_obj("Shaft", bm_wood, mat_wood)

    # 2. Stone socket collar + pointed concave spade blade (z = 0.64 .. 0.98)
    bm_stone = bmesh.new()
    add_lofted_tube(
        bm_stone,
        [Vector((0, 0, 0.63)), Vector((0, 0.005, 0.71)), Vector((0, 0.002, 0.83))],
        [0.034, 0.032, 0.016],
        [0.034, 0.030, 0.018],
        sides=7,
    )

    # Concave pointed spade scoop (hollow scoop faces +Y -> upward when scooping dirt!)
    scoop_rows = [
        # (z, half_width, edge_y, center_y, thickness)
        (0.69, 0.090, 0.020, -0.006, 0.016),
        (0.79, 0.104, 0.026, -0.008, 0.015),
        (0.89, 0.078, 0.018, -0.005, 0.012),
        (0.98, 0.010, 0.006, 0.004, 0.006),
    ]
    rings = []
    for z, hw, ey, cy, th in scoop_rows:
        ring = [
            bm_stone.verts.new(Vector((-hw, ey - th * 0.5, z))),
            bm_stone.verts.new(Vector((0.0, cy - th * 0.5, z))),
            bm_stone.verts.new(Vector((hw, ey - th * 0.5, z))),
            bm_stone.verts.new(Vector((hw, ey + th * 0.5, z))),
            bm_stone.verts.new(Vector((0.0, cy + th * 0.5, z))),
            bm_stone.verts.new(Vector((-hw, ey + th * 0.5, z))),
        ]
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(6):
            sn = (s + 1) % 6
            bm_stone.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm_stone.faces.new(list(reversed(rings[0])))
    bm_stone.faces.new(rings[-1])
    o_stone = new_obj("Spade", bm_stone, mat_stone)

    export_joined_glb("Shovel", [o_wood, o_stone], out_path)


def build_stick(out_path):
    reset_scene()
    mat_bark = make_mat("Bark", (0.48, 0.33, 0.20, 1.0), roughness=0.92)
    mat_cut = make_mat("CutWood", (0.82, 0.66, 0.42, 1.0), roughness=0.84)

    bm_bark = bmesh.new()
    pts = [
        Vector((0.00, 0.00, -0.20)),
        Vector((0.012, -0.010, -0.08)),
        Vector((0.00, 0.00, 0.00)),
        Vector((-0.018, 0.014, 0.13)),
        Vector((0.010, 0.022, 0.27)),
        Vector((0.028, 0.005, 0.40)),
        Vector((0.016, -0.012, 0.50)),
    ]
    rx = [0.024, 0.023, 0.022, 0.021, 0.019, 0.017, 0.014]
    ry = [0.025, 0.023, 0.022, 0.021, 0.019, 0.017, 0.014]
    add_lofted_tube(bm_bark, pts, rx, ry, sides=6, twist_seed=0.14)

    # Side twigs
    add_lofted_tube(
        bm_bark,
        [Vector((-0.012, 0.01, 0.11)), Vector((-0.048, 0.025, 0.16))],
        [0.012, 0.007], [0.012, 0.007], sides=5,
    )
    add_lofted_tube(
        bm_bark,
        [Vector((0.022, 0.005, 0.36)), Vector((0.062, -0.02, 0.44)), Vector((0.075, -0.03, 0.49))],
        [0.011, 0.008, 0.005], [0.011, 0.008, 0.005], sides=5,
    )
    o_bark = new_obj("StickBark", bm_bark, mat_bark)

    # Pale cut tips
    bm_cut = bmesh.new()
    add_lofted_tube(
        bm_cut,
        [Vector((0.0, 0.0, -0.205)), Vector((0.0, 0.0, -0.198))],
        [0.021, 0.021], [0.021, 0.021], sides=6,
    )
    add_lofted_tube(
        bm_cut,
        [Vector((-0.046, 0.024, 0.158)), Vector((-0.052, 0.027, 0.165))],
        [0.006, 0.006], [0.006, 0.006], sides=5,
    )
    o_cut = new_obj("StickCuts", bm_cut, mat_cut)

    export_joined_glb("Stick", [o_bark, o_cut], out_path)


paths = {
    "pickaxe": os.path.join(out_dir, "pickaxe.glb"),
    "axe": os.path.join(out_dir, "axe.glb"),
    "shovel": os.path.join(out_dir, "shovel.glb"),
    "stick": os.path.join(out_dir, "stick.glb"),
}

build_pickaxe(paths["pickaxe"])
build_axe(paths["axe"])
build_shovel(paths["shovel"])
build_stick(paths["stick"])

if preview_png:
    reset_scene()
    xs = [-0.75, -0.25, 0.25, 0.75]
    for (k, p), x in zip(paths.items(), xs):
        bpy.ops.import_scene.gltf(filepath=p)
        for o in bpy.context.selected_objects:
            if o.parent is None:
                o.location.x += x
                o.rotation_euler = Euler((0.15, 0.0, 1.25), "XYZ")

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.1
    cam = bpy.data.objects.new("cam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    cam.location = (0.0, -3.0, 0.55)
    direction = Vector((0.0, 0.0, 0.18)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    for name, energy, rot in [("key", 3.5, (50, 0, 30)), ("fill", 1.5, (60, 0, 210))]:
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)

    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 1024
    scn.render.resolution_y = 512
    scn.render.film_transparent = True
    scn.render.image_settings.file_format = "PNG"
    scn.render.image_settings.color_mode = "RGBA"
    scn.render.filepath = preview_png
    scn.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", preview_png)
