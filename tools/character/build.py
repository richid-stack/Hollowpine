"""Builds the main character: body, skin, eyes, hair, clothes, skeleton and movement.

    python -I tools/character/build.py --mpfb <mpfb2 folder> --mocap <cmu folder>
        --assets <downloaded assets> --out <folder> [--previews <folder>]

Without the MakeHuman asset pack (for example in a workspace that cannot download it)
it builds a plain stand-in with flat colours, unless --require-assets is given.
"""
import argparse
import importlib
import json
import math
import os
import sys
import tempfile
import zipfile

import bpy
import bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import eyes as eye_colour  # noqa: E402  (our own modules next to this file)
import combat  # noqa: E402
import hair  # noqa: E402
import outfit
import ready_made  # noqa: E402
import motion  # noqa: E402
import ual_clips  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--mpfb", required=True)
ap.add_argument("--mocap", required=True)
ap.add_argument("--assets", required=True)
ap.add_argument("--out", required=True)
ap.add_argument("--previews", default="")
ap.add_argument("--combat", default=os.path.join(HERE, "combat.json"), help="list of fighting moves to cut")
ap.add_argument("--mixamo", default="", help="folder of Mixamo .fbx clips (private: never in the public repository)")
ap.add_argument("--combat-mixamo", default=os.path.join(HERE, "combat_mixamo.json"), help="moves cut from the Mixamo clips")
ap.add_argument("--move-previews", default="", help="folder for pictures of every fighting move")
ap.add_argument("--ual", default="", help="Quaternius UAL1.glb (default: looked for in --assets/quaternius_ual)")
ap.add_argument("--require-assets", action="store_true")
ap.add_argument("--blend", default="", help="folder for hero.blend: the finished character as a real Blender file (rig, skin, clothes, every clip)")
ap.add_argument("--outfit", default=os.environ.get("HOLLOWPINE_OUTFIT", ""), help="suit: a tactical suit grown from the body, in place of the casual clothes")
ap.add_argument("--body", default=os.environ.get("HOLLOWPINE_BODY", ""), help="a ready-made rigged .fbx character to use instead of the generated one (never committed)")
args = ap.parse_args()
hero = json.load(open(os.path.join(HERE, "hero.json")))
gaits = json.load(open(os.path.join(HERE, "locomotion.json")))
pack = os.path.join(args.assets, "makehuman_system")
dressed = os.path.isdir(os.path.join(pack, "clothes"))
if args.require_assets and not dressed:
    sys.exit("MakeHuman asset pack not found in " + pack)


def enable_mpfb(source):
    src = os.path.join(source, "src", "mpfb")
    archive = os.path.join(tempfile.mkdtemp(), "mpfb.zip")
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        for root, dirs, files in os.walk(src):
            dirs[:] = [d for d in dirs if d != "__pycache__"]
            for f in files:
                z.write(os.path.join(root, f), os.path.relpath(os.path.join(root, f), src))
    bpy.ops.preferences.addon_refresh()
    bpy.ops.extensions.package_install_files(filepath=archive, repo="user_default", enable_on_install=True)
    name = "bl_ext.user_default.mpfb"
    if name not in bpy.context.preferences.addons:
        bpy.ops.preferences.addon_enable(module=name)
    return name


name = enable_mpfb(args.mpfb)
HumanService = importlib.import_module(name + ".services.humanservice").HumanService
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
scene = bpy.context.scene
scene.render.fps = 30


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# ---------------------------------------------------------------- body and skeleton
def game_material(obj, mhmat, label):
    Wrapper = importlib.import_module(name + ".entities.nodemodel.v2.materials.nodewrappergameengine").NodeWrapperGameEngine
    MhMaterial = importlib.import_module(name + ".entities.material.mhmaterial").MhMaterial
    material = bpy.data.materials.new(label)
    material.use_nodes = True
    data = MhMaterial()
    data.populate_from_mhmat(mhmat)
    Wrapper.create_instance(material.node_tree, mhmat=data)
    obj.data.materials.clear()
    obj.data.materials.append(material)


def attach(kind, asset, part):
    path = os.path.join(pack, kind, asset, asset + ".mhclo")
    if not os.path.isfile(path):
        sys.exit("missing asset " + path)
    obj = HumanService.add_mhclo_asset(path, body, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
    obj.name = part  # the game picks materials by these names
    print("ATTACHED", kind, asset, "vertices", len(obj.data.vertices))
    return obj


if args.body:
    rig, _ = ready_made.load(args.body)
    rig.name = "Hero"
    dressed = True
    for bone in rig.data.bones:
        bone.name = bone.name.split(":")[-1]
else:
    body = HumanService.create_human(macro_detail_dict=hero["macro"])
    activate(body)
    if body.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    marks = hair.landmarks(body)
    rig = HumanService.add_builtin_rig(body, "mixamo")
    rig.name = "Hero"
    body.name = "Body"


    if dressed:
        HumanService.set_character_skin(os.path.join(pack, "skins", hero["skin"], hero["skin"] + ".mhmat"), body,
                                        skin_type="GAMEENGINE", material_instances=False)
        body.data.materials[0].name = "skin"
        eyes = attach("eyes", hero["eyes"], "Eyes")
        game_material(eyes, os.path.join(pack, "eyes", "materials", hero["eye_material"] + ".mhmat"), "eyes")
        eye_colour.deepen_iris(eyes.data.materials[0])
        for entry in hero["parts"]:
            kind, asset = entry.split("/")
            obj = attach(kind, asset, kind.capitalize())
            if obj.data.materials:
                obj.data.materials[0].name = kind
        for asset in [] if args.outfit == "suit" else hero["clothes"]:
            part = "Shoes" if asset.startswith("shoes") else "Clothes"
            obj = attach("clothes", asset, part)
            if obj.data.materials:
                obj.data.materials[0].name = part.lower()

    # Remove helper geometry and the skin hidden under clothes; keep only the skeleton binding.
    for obj in [o for o in scene.objects if o.type == "MESH"]:
        activate(obj)
        for m in list(obj.modifiers):
            if m.type == "MASK":
                bpy.ops.object.modifier_apply(modifier=m.name)
            elif m.type != "ARMATURE":
                obj.modifiers.remove(m)
        for p in obj.data.polygons:
            p.use_smooth = True

    if hero.get("haircut") == "crop":
        activate(body)
        hair.crop(body, marks)

    # Plain bone names ("mixamorig:Hips" -> "Hips"); vertex groups are renamed with them.
    for bone in rig.data.bones:
        bone.name = bone.name.split(":")[-1]

    if not dressed:
        # Remove anything the helper mask missed, then colour regions so movement is readable.
        keep = body.vertex_groups.get("body")
        if keep:
            bm = bmesh.new()
            bm.from_mesh(body.data)
            layer = bm.verts.layers.deform.active
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if keep.index not in v[layer]], context="VERTS")
            bm.to_mesh(body.data)
            bm.free()
        body.data.materials.clear()
        for label, colour, rough in (("skin", (0.09, 0.045, 0.03), 0.55), ("clothes", (0.03, 0.04, 0.035), 0.9),
                                     ("trousers", (0.015, 0.025, 0.05), 0.85), ("shoes", (0.01, 0.008, 0.006), 0.6)):
            mat = bpy.data.materials.new(label)
            mat.use_nodes = True
            node = mat.node_tree.nodes["Principled BSDF"]
            node.inputs["Base Color"].default_value = (*colour, 1)
            node.inputs["Roughness"].default_value = rough
            body.data.materials.append(mat)
        names = {g.index: g.name for g in body.vertex_groups}
        bones = {b.name for b in rig.data.bones}
        shirt = {"Spine", "Spine1", "Spine2", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm"}
        legs = {"Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"}
        feet = {"LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"}
        for p in body.data.polygons:
            weight = {}
            for vi in p.vertices:
                for g in body.data.vertices[vi].groups:
                    if names[g.group] in bones:
                        weight[names[g.group]] = weight.get(names[g.group], 0) + g.weight
            top = max(weight, key=weight.get) if weight else "Head"
            p.material_index = 1 if top in shirt else 2 if top in legs else 3 if top in feet else 0

    if args.outfit == "suit":
        outfit.build(body, rig)

meshes = [o for o in scene.objects if o.type == "MESH"]
unbound = [o.name for o in meshes if not any(m.type == "ARMATURE" for m in o.modifiers)]
if unbound:
    sys.exit(f"not attached to the skeleton: {unbound}")
corners = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
height = max(c.z for c in corners) - min(c.z for c in corners)
print(f"CHARACTER height {height:.2f} m, meshes {len(meshes)}, "
      f"vertices {sum(len(o.data.vertices) for o in meshes)}, bones {len(rig.data.bones)}")

# ---------------------------------------------------------------- movement
info = {}
actions = {}
# In private builds the walk and runs come from Mixamo's cleaner game loops instead (locomotion_mixamo.json).
if args.mixamo:
    for label, spec in json.load(open(os.path.join(HERE, "locomotion_mixamo.json"))).items():
        if os.path.exists(os.path.join(args.mixamo, spec["clip"])):
            gaits[label] = spec
for label, spec in gaits.items():
    clip = motion.Clip(motion.clip_path(args.mixamo if spec["clip"].endswith(".fbx") else args.mocap, spec["clip"]))
    gait = label != "idle"
    samples, seconds, source_speed = motion.extract(clip, spec, gait)
    if "head_motion" in spec:
        motion.calm(samples, ("Neck1", "Head"), spec["head_motion"])
    action, scale = motion.bake(rig, clip, label, samples, hero["arm_out_degrees"], spec.get("gaze_pitch", -4.0))
    clip.remove()
    frames = len(samples)
    lift = motion.ground(rig, action, frames)
    speed = source_speed * scale
    entry = {"seconds": round(seconds, 4), "speed": round(speed, 4), "frames": frames}
    if gait:
        entry["foot_slide"] = round(motion.foot_slide(rig, action, frames, seconds, speed), 3)
    info[label] = entry
    actions[label] = action
    print("ANIMATION", label, spec["clip"], entry, f"floor offset {lift:+.3f}")

# Every gait is stored one second long (30 frames) so the game can blend them in step.
for label, action in actions.items():
    if label == "idle":
        continue
    rig.animation_data.action = action
    count = info[label]["frames"]
    poses = []
    for f in range(31):
        t = 1 + (count - 1) * f / 30.0
        scene.frame_set(int(t), subframe=t - int(t))
        poses.append({pb.name: (pb.rotation_quaternion.copy(), pb.location.copy()) for pb in rig.pose.bones})
    action.use_fake_user = False
    old_name = action.name
    action.name = old_name + ".source"
    new = bpy.data.actions.new(old_name)
    new.use_fake_user = True
    rig.animation_data.action = new
    previous = {}
    for f, pose in enumerate(poses, 1):
        for pb in rig.pose.bones:
            q, loc = pose[pb.name]
            if pb.name in previous:
                q.make_compatible(previous[pb.name])
            previous[pb.name] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if pb.name == "Hips":
                pb.location = loc
                pb.keyframe_insert("location", frame=f)
    actions[label] = new
    bpy.data.actions.remove(action)

# ---------------------------------------------------------------- fighting moves
moves = json.load(open(args.combat))["moves"]
folders = {"cmu": args.mocap, "mixamo": args.mixamo}
# Every strike starts from, and returns to, the guard of the recording it is cut from.
guards = {"cmu": combat.reference_pose(folders, moves["guard"])}
if args.mixamo:
    # Mixamo clips are not in the public repository or its builds; with them, they replace the CMU moves of the same name.
    better = json.load(open(args.combat_mixamo))["moves"]
    for spec in better.values():
        spec["source"] = "mixamo"
    if "guard" in better:
        guards["mixamo"] = combat.reference_pose(folders, better["guard"])
    moves.update(better)
combat_info = {}
for label, spec in moves.items():
    action, entry = combat.build_move(rig, folders, label, spec, hero["arm_out_degrees"], guards[spec.get("source", "cmu")])
    actions[label] = action
    combat_info[label] = entry
# A boxer's stance is turned: the hips face about 40 degrees away from the opponent and the fists point at him. The
# strikes measure where their fist points (`aim`); the guard is turned by the typical amount, so that in guard the
# fists, shoulders and head face the opponent, and a strike has little further to turn.
stance = [e["aim"] for k, e in combat_info.items()
          if "aim" in e and moves[k].get("kind") == "strike" and moves[k].get("source", "cmu") == moves["guard"].get("source", "cmu")]
if stance:
    combat_info["guard"]["aim"] = round(sorted(stance)[len(stance) // 2], 1)
    print("STANCE turned", combat_info["guard"]["aim"], "degrees (strikes:", stance, ")")

# ---------------------------------------------------------------- recorded pistol clips (Quaternius, CC0)
ual = args.ual
if not ual:
    found = [os.path.join(r, f) for r, _, fs in os.walk(os.path.join(args.assets, "quaternius_ual")) for f in fs if f == "UAL1.glb"]
    ual = found[0] if found else ""
if ual and os.path.isfile(ual):
    ual_clips.add_to_character(rig, ual, actions)
else:
    print("ANIMATION pistol clips skipped: Quaternius library not found")

os.makedirs(args.out, exist_ok=True)
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
for label, action in actions.items():
    track = rig.animation_data.nla_tracks.new()
    track.name = label
    strip = track.strips.new(label, 1, action)
    if hasattr(strip, "action_slot") and strip.action_slot is None and action.slots:
        strip.action_slot = action.slots[0]
    track.mute = True
bpy.ops.object.select_all(action="DESELECT")
for o in [rig, *meshes]:
    o.select_set(True)
glb = os.path.abspath(os.path.join(args.out, "hero.glb"))
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="NLA_TRACKS", export_image_format="AUTO",
                          export_force_sampling=True, export_optimize_animation_size=False)
with open(os.path.join(args.out, "hero.json"), "w") as f:
    json.dump({"dressed": dressed, "height": round(height, 3), "animations": info, "combat": combat_info}, f)
print("EXPORT OK", glb, os.path.getsize(glb), "bytes", "dressed" if dressed else "stand-in")

if args.blend:
    # The same character as a Blender file to open and work in. Textures are packed into it so it opens anywhere; the
    # clips are on the rig's NLA tracks (one muted track per clip, named as in the game).
    os.makedirs(args.blend, exist_ok=True)
    blend = os.path.abspath(os.path.join(args.blend, "hero.blend"))
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True, copy=True)
    print("BLEND OK", blend, os.path.getsize(blend), "bytes")

if args.previews:
    import preview
    preview.render(rig, actions, info, args.previews)
if args.move_previews:
    import preview
    preview.render_moves(rig, actions, combat_info, args.move_previews)
