"""Convert a Mixamo FBX animation (Digging.fbx) into a lightweight animation-only GLB
compatible with character_rigged.glb's Armature/Skeleton3D in Godot 4.

Usage:
  blender -b --factory-startup --python extract_digging_anim.py -- <in_fbx> <out_glb> [anim_name]
"""
import sys
import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
in_fbx = argv[0]
out_glb = argv[1]
anim_name = argv[2] if len(argv) > 2 else "Digging"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=in_fbx)

arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
if arm is None:
    raise SystemExit("No ARMATURE found in " + in_fbx)

arm.name = "Armature"

# Remove any mesh objects from the FBX so the exported GLB contains ONLY the skeleton + animation
for obj in list(bpy.data.objects):
    if obj != arm:
        bpy.data.objects.remove(obj, do_unlink=True)

if not arm.animation_data or not arm.animation_data.action:
    if not bpy.data.actions:
        raise SystemExit("No Action found in " + in_fbx)
    if not arm.animation_data:
        arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions[0]

act = arm.animation_data.action
act.name = anim_name

# Push to a cleanly named NLA track so glTF exports the exact animation name 'Digging'
for tr in list(arm.animation_data.nla_tracks):
    arm.animation_data.nla_tracks.remove(tr)

track = arm.animation_data.nla_tracks.new()
track.name = anim_name
start_frame = int(round(act.frame_range[0]))
strip = track.strips.new(anim_name, start_frame, act)
strip.name = anim_name
arm.animation_data.action = None

bpy.ops.export_scene.gltf(
    filepath=out_glb,
    export_format="GLB",
    export_animations=True,
    export_animation_mode="NLA_TRACKS",
    export_nla_strips_merged_animation_name=anim_name,
)
print("EXPORTED_ANIM", out_glb, anim_name)
