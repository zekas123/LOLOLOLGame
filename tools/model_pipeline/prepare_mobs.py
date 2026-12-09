"""Prepare clean, self-contained mob GLBs for Godot 4:
  - copper_slime.glb (Slime by Quaternius, 'Body' recolored to copper ore metallic)
  - goleling.glb     (Goleling by Quaternius)
  - wolf.glb         (Wolf by Quaternius)
  - mushnub.glb      (Mushnub by Quaternius)

Strips stray Quaternius 'Icosphere' helper meshes and packs all textures/buffers into GLB.
"""
import os
import bpy

OUT_DIR = r"C:\Users\zekas\Desktop\LOLOLOLGame-main\assets\mobs"
SRC_DIR = r"C:\Users\zekas\Desktop\LOLOLOLGame-main\потом_from_AI"
os.makedirs(OUT_DIR, exist_ok=True)

MOBS = [
    ("copper_slime.glb", os.path.join(SRC_DIR, "Slime by Quaternius - LyjSUKHKnh.glb"), True),
    ("goleling.glb", os.path.join(SRC_DIR, "Flying", "glTF", "Goleling.gltf"), False),
    ("wolf.glb", os.path.join(SRC_DIR, "Wolf by Quaternius - P1gU3Qkr9r.glb"), False),
    ("mushnub.glb", os.path.join(SRC_DIR, "Blob", "glTF", "Mushnub.gltf"), False),
]


def prepare_mob(out_name, src_path, recolor_copper=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)

    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.startswith("Icosphere"):
            bpy.data.objects.remove(obj, do_unlink=True)

    if recolor_copper:
        for mat in bpy.data.materials:
            if "Body" in mat.name and mat.use_nodes:
                bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
                if bsdf:
                    # Remove any texture link on Base Color if present and set rich copper hue
                    for link in list(mat.node_tree.links):
                        if link.to_socket == bsdf.inputs["Base Color"]:
                            mat.node_tree.links.remove(link)
                    bsdf.inputs["Base Color"].default_value = (0.85, 0.43, 0.22, 1.0)
                    bsdf.inputs["Metallic"].default_value = 0.25
                    bsdf.inputs["Roughness"].default_value = 0.36
                    mat.diffuse_color = (0.85, 0.43, 0.22, 1.0)

    bpy.context.view_layer.update()
    dims = []
    for o in bpy.data.objects:
        if o.type == "MESH":
            dims.append((o.name, tuple(round(x, 3) for x in o.dimensions)))

    out_path = os.path.join(OUT_DIR, out_name)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_animations=True,
    )
    print(f"EXPORTED {out_name} dims={dims} actions={len(bpy.data.actions)}")


for out_name, src_path, recolor in MOBS:
    prepare_mob(out_name, src_path, recolor)
