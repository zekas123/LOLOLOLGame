"""Batch-convert all 10 Mixamo Sword & Shield combat FBX animations into one compact,
in-place, animation-only GLB (`assets/character/combat_anims.glb`) compatible with
`character_rigged.glb` in Godot 4.

- Strips all FBX meshes (keeps only `Armature` with `mixamorig:*` bones).
- Locks horizontal root-motion drift (`mixamorig:Hips` location[0] and location[2]) to frame-0
  so visual mesh never detaches from `CharacterBody3D` Jolt collision capsule (vertical
  location[1] is preserved for jumps, crouches, and attack dips).
- Reverses `Sword And Shield Crouching ctrl.fbx` so `combat_crouch` transitions smoothly
  from standing -> crouched guard (and `play_backwards` stands back up).
- Synthesizes `combat_idle` from the final sword-ready stance of `Withdrawing Sword.fbx`.

Usage:
  blender -b --factory-startup --python extract_combat_anims.py -- <fbx_dir> <out_glb>
"""
import os
import sys
import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
fbx_dir = argv[0]
out_glb = argv[1]

os.makedirs(os.path.dirname(out_glb), exist_ok=True)

CLIPS = [
    ("Withdrawing Sword.fbx", "combat_draw", False),
    ("Sword And Shield Run.fbx", "combat_run", False),
    ("Sword And Shield Jump.fbx", "combat_jump", False),
    ("Sword And Shield Crouching ctrl.fbx", "combat_crouch", True),
    ("Sword And Shield Slash atk.fbx", "combat_slash", False),
    ("Sword And Shield Slash w +atk.fbx", "combat_slash_w", False),
    ("Sword And Shield d + Attack.fbx", "combat_slash_d", False),
    ("Sword And Shield Slash ctrl + atk.fbx", "combat_slash_ctrl", False),
    ("Sword And Shield Attack W + spase+ atk.fbx", "combat_jump_atk", False),
    ("Sword And Shield hold Attack.fbx", "combat_hold_atk", False),
]


def get_action_fcurves(act):
    legacy = getattr(act, "fcurves", None)
    if legacy is not None:
        return legacy
    for layer in act.layers:
        for strip in layer.strips:
            for cbag in strip.channelbags:
                return cbag.fcurves
    return []


def clean_action_inplace(act, reverse_frames=False):
    fcurves = get_action_fcurves(act)
    f_start, f_end = float(act.frame_range[0]), float(act.frame_range[1])

    if reverse_frames:
        for fc in fcurves:
            pts = [(f_start + f_end - kp.co.x, kp.co.y) for kp in fc.keyframe_points]
            pts.sort(key=lambda item: item[0])
            for kp, (nx, ny) in zip(fc.keyframe_points, pts):
                kp.co.x = nx
                kp.co.y = ny
                kp.interpolation = "LINEAR"
            fc.update()

    # Zero horizontal drift on mixamorig:Hips (array_index 0 = X, 2 = Z; keep 1 = vertical Y!)
    for fc in fcurves:
        if 'pose.bones["mixamorig:Hips"].location' in fc.data_path and fc.array_index in (0, 2):
            if len(fc.keyframe_points) > 0:
                base_val = 0.0
                for kp in fc.keyframe_points:
                    kp.co.y = base_val
                fc.update()


def make_idle_from_end_pose(draw_action, idle_name="combat_idle"):
    """Create a subtle breathing 36-frame (1.2s @ 30fps) combat ready stance from end of combat_draw."""
    idle_act = draw_action.copy()
    idle_act.name = idle_name
    fcurves = get_action_fcurves(idle_act)
    end_frame = float(draw_action.frame_range[1])

    for fc in fcurves:
        end_val = fc.evaluate(end_frame)
        is_spine_pitch = ('Spine1' in fc.data_path or 'Spine2' in fc.data_path) and "rotation_quaternion" in fc.data_path and fc.array_index == 1
        is_hips_y = 'pose.bones["mixamorig:Hips"].location' in fc.data_path and fc.array_index == 1
        # Replace keyframes with 3 clean loopable breathing keyframes at frames 1, 19, 37
        while len(fc.keyframe_points) > 0:
            fc.keyframe_points.remove(fc.keyframe_points[-1])
        mid_val = end_val
        if is_spine_pitch:
            mid_val = end_val + 0.012
        elif is_hips_y:
            mid_val = end_val - 0.55
        for fr, val in ((1.0, end_val), (19.0, mid_val), (37.0, end_val)):
            kp = fc.keyframe_points.insert(fr, val)
            kp.interpolation = "BEZIER"
        fc.update()
    return idle_act


bpy.ops.wm.read_factory_settings(use_empty=True)

master_arm = None
collected_actions = []

for filename, anim_name, rev in CLIPS:
    path = os.path.join(fbx_dir, filename)
    if not os.path.isfile(path):
        raise SystemExit("Missing FBX: " + path)

    before_objs = set(bpy.data.objects)
    before_acts = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=path)
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    new_acts = [a for a in bpy.data.actions if a not in before_acts]

    arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
    if arm is None:
        raise SystemExit("No ARMATURE in " + path)

    act = arm.animation_data.action if (arm.animation_data and arm.animation_data.action) else (new_acts[0] if new_acts else None)
    if act is None:
        raise SystemExit("No Action in " + path)

    act.name = anim_name
    act.use_fake_user = True
    clean_action_inplace(act, reverse_frames=rev)
    collected_actions.append((anim_name, act))
    print(f"LOADED {anim_name} <- {filename} frames={tuple(act.frame_range)} rev={rev}")

    if anim_name == "combat_draw":
        idle_act = make_idle_from_end_pose(act, "combat_idle")
        idle_act.use_fake_user = True
        collected_actions.append(("combat_idle", idle_act))
        print("SYNTHESIZED combat_idle from combat_draw end pose")

    if master_arm is None:
        master_arm = arm
        master_arm.name = "Armature"
        for o in new_objs:
            if o != master_arm:
                bpy.data.objects.remove(o, do_unlink=True)
    else:
        for o in new_objs:
            bpy.data.objects.remove(o, do_unlink=True)

# Attach all actions as independent NLA tracks on master_arm so glTF exports all 11 animations!
if not master_arm.animation_data:
    master_arm.animation_data_create()
master_arm.animation_data.action = None
for tr in list(master_arm.animation_data.nla_tracks):
    master_arm.animation_data.nla_tracks.remove(tr)

for anim_name, act in collected_actions:
    # Ensure action slot targets master_arm in Blender 5.x slotted actions
    track = master_arm.animation_data.nla_tracks.new()
    track.name = anim_name
    start_f = max(1, int(round(act.frame_range[0])))
    strip = track.strips.new(anim_name, start_f, act)
    strip.name = anim_name
    if hasattr(act, "slots") and len(act.slots) > 0 and hasattr(strip, "action_slot"):
        strip.action_slot = act.slots[0]
    track.mute = False

bpy.ops.export_scene.gltf(
    filepath=out_glb,
    export_format="GLB",
    export_animations=True,
    export_animation_mode="ACTIONS",
)
print("EXPORTED_COMBAT_GLB", out_glb, "count=", len(collected_actions))
