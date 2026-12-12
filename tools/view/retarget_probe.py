# Puts clips from the Quaternius library (CC0) onto our character in Blender and draws a picture sheet of each:
# front-right view on top, right-side view below, with the real pistol in the right hand.
#   python -I retarget_probe.py -- <hero.glb> <UAL1.glb> <pistol.glb|none> <out folder> <clip> [<clip> ...]
# The retarget copies what each bone does in the world (its turn away from the source's resting pose) onto our bone,
# after lining up the two resting poses (their arms rest differently: ours hang, theirs are held out).
import bpy, sys, os, math, time
from mathutils import Vector, Matrix
hero_glb, ual_glb, gun_glb, outdir = sys.argv[sys.argv.index("--") + 1:][:4]
clips = sys.argv[sys.argv.index("--") + 5:]
os.makedirs(outdir, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

def imp(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]

hero_objs = imp(hero_glb)
src_objs = imp(ual_glb)
hero = next(o for o in hero_objs if o.type == "ARMATURE")
src = next(o for o in src_objs if o.type == "ARMATURE")
for o in src_objs:
    o.hide_render = True   # (keep it in the viewport: hidden objects are not animated)
src_action_of = {a.name: a for a in bpy.data.actions if a.name in clips}

# bone pairs: ours -> theirs
PAIRS = [("Hips", "pelvis"), ("Spine", "spine_01"), ("Spine1", "spine_02"), ("Spine2", "spine_03"),
         ("Neck", "neck_01"), ("Head", "Head")]
for side, s in (("Left", "l"), ("Right", "r")):
    PAIRS += [(side + "Shoulder", "clavicle_" + s), (side + "Arm", "upperarm_" + s), (side + "ForeArm", "lowerarm_" + s),
              (side + "Hand", "hand_" + s), (side + "UpLeg", "thigh_" + s), (side + "Leg", "calf_" + s),
              (side + "Foot", "foot_" + s), (side + "ToeBase", "ball_" + s)]
    for fh, fs in (("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Pinky", "pinky"), ("Thumb", "thumb")):
        for k in (1, 2, 3):
            PAIRS.append((side + "Hand" + fh + str(k), fs + "_0" + str(k) + "_" + s))
PREFERRED = {"Hips": "Spine", "Spine2": "Neck", "LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1",
             "pelvis": "spine_01", "spine_03": "neck_01", "hand_l": "middle_01_l", "hand_r": "middle_01_r",
             "Spine": "Spine1", "spine_01": "spine_02"}

def bone_dir(rig, name):
    b = rig.data.bones[name]
    kids = list(b.children)
    pref = PREFERRED.get(name)
    if pref and pref in rig.data.bones:
        kids = [rig.data.bones[pref]]
    if len(kids) >= 1:
        k = kids[0]
        for c in kids:                      # the nearest child on the chain
            if c.name in (n for p in PAIRS for n in p): k = c; break
        v = k.head_local - b.head_local
    elif b.parent:
        v = b.head_local - b.parent.head_local
    else:
        v = b.tail_local - b.head_local
    return (rig.matrix_world.to_3x3() @ v).normalized()

rest_h = {b.name: hero.matrix_world @ b.matrix_local for b in hero.data.bones}
rest_s = {b.name: src.matrix_world @ b.matrix_local for b in src.data.bones}
ref_rot = {}                                   # our bone's resting turn, swung so it points where theirs does
for t, s in PAIRS:
    swing = bone_dir(hero, t).rotation_difference(bone_dir(src, s)).to_matrix()
    ref_rot[t] = swing @ rest_h[t].to_3x3()
scale = rest_h["Hips"].translation.z / rest_s["pelvis"].translation.z
print("HIP SCALE %.3f" % scale)
order = []                                     # parents first
def visit(b):
    order.append(b.name)
    for c in b.children: visit(c)
for b in hero.data.bones:
    if b.parent is None: visit(b)
tmap = dict(PAIRS)

def retarget(clip_name):
    sa = src_action_of[clip_name]
    src.animation_data_create().action = sa
    ha = bpy.data.actions.new("r_" + clip_name); ha.use_fake_user = True
    hero.animation_data_create().action = ha
    f0, f1 = (int(round(x)) for x in sa.frame_range)
    for f in range(f0, f1 + 1):
        scene.frame_set(f)
        M = {}
        for name in order:
            b = hero.data.bones[name]
            pb = hero.pose.bones[name]
            if b.parent:
                base = M[b.parent.name] @ (b.parent.matrix_local.inverted() @ b.matrix_local)
            else:
                base = b.matrix_local.copy()
            if name in tmap:
                sp = src.pose.bones[tmap[name]]
                D = (src.matrix_world @ sp.matrix).to_3x3() @ rest_s[tmap[name]].to_3x3().inverted()
                R = D @ ref_rot[name]
                pos = base.translation
                if name == "Hips":
                    sd = (src.matrix_world @ sp.matrix).translation - rest_s["pelvis"].translation
                    pos = rest_h["Hips"].translation + sd * scale
                want = Matrix.Translation(pos) @ R.to_4x4()
            else:
                want = base
            basis = base.inverted() @ want
            M[name] = want
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = basis.to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if name == "Hips":
                pb.location = basis.to_translation()
                pb.keyframe_insert("location", frame=f)
    return ha, f0, f1

# The pistol, held by the right hand. How it sits in the hand is worked out once, from the "aim" pose: the barrel
# lines up with the forearm, the top points up, and the middle of the palm is where the model's GripR marker is.
gun_root = None
if gun_glb != "none":
    objs = imp(gun_glb)
    gun_root = bpy.data.objects.new("gun_root", None); scene.collection.objects.link(gun_root)
    for o in objs:
        if o.parent is None: o.parent = gun_root
    calib = "Pistol_Aim_Neutral"
    src_action_of.setdefault(calib, bpy.data.actions[calib])
    ha, f0, f1 = retarget(calib)
    hero.animation_data.action = ha
    scene.frame_set((f0 + f1) // 2); bpy.context.view_layer.update()
    pbs = hero.pose.bones
    hand_w = hero.matrix_world @ pbs["RightHand"].matrix
    wrist = (hero.matrix_world @ pbs["RightHand"].head)
    fingers = (hero.matrix_world @ pbs["RightHandMiddle1"].head)
    elbow = (hero.matrix_world @ pbs["RightForeArm"].head)
    muzzle = (wrist - elbow).normalized()
    up = (Vector((0, 0, 1)) - muzzle * muzzle.z).normalized()
    Rg = Matrix((muzzle.cross(up), muzzle, up)).transposed()        # gun axes: X right, Y muzzle, Z top (Blender)
    palm = wrist + 0.55 * (fingers - wrist)
    GRIP_IN_GUN = Vector((0, -0.036, 0))                            # the game's GripR marker, in this axis system
    gun_world = Matrix.Translation(palm - Rg @ GRIP_IN_GUN) @ Rg.to_4x4()
    GUN_REL = hand_w.inverted() @ gun_world

cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera")); scene.collection.objects.link(cam)
cam.data.lens = 50; scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); scene.collection.objects.link(sun)
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
world = bpy.data.worlds.new("world"); scene.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.4, 0.4, 0.42, 1)
scene.render.engine = "CYCLES"; scene.cycles.samples = 6; scene.cycles.use_denoising = False
scene.render.resolution_x, scene.render.resolution_y = 380, 440
import numpy as np
from PIL import Image

def sheet(clip_name, n=int(os.environ.get("N", "6"))):
    ha, f0, f1 = retarget(clip_name)
    hero.animation_data.action = ha
    rows = []
    t0 = time.time()
    for view in os.environ.get("VIEWS", "front,side,close").split(","):
        frames = []
        for i in range(n):
            scene.frame_set(int(f0 + (f1 - f0) * i / max(1, n - 1)))
            bpy.context.view_layer.update()
            if gun_root:
                gun_root.matrix_world = (hero.matrix_world @ hero.pose.bones["RightHand"].matrix) @ GUN_REL
            hips = hero.matrix_world @ hero.pose.bones["Hips"].head
            if view == "front": cam.location = Vector((hips.x - 1.9, hips.y - 3.3, 1.0))
            elif view == "side": cam.location = Vector((hips.x - 3.6, hips.y, 1.05))
            elif view == "close": cam.location = Vector((hips.x - 1.1, hips.y - 1.5, 1.5))
            elif view == "gunside": cam.location = Vector((hips.x - 1.7, hips.y - 0.55, 1.45))
            elif view == "guntop": cam.location = Vector((hips.x - 0.45, hips.y - 0.55, 2.3))
            elif view == "gunfront": cam.location = Vector((hips.x - 0.35, hips.y - 2.0, 1.5))
            d = Vector((hips.x, hips.y - (0.25 if view == "close" else 0), 1.05 if view != "close" else 1.4)) - cam.location
            if view.startswith("gun"):
                cam.data.lens = 85
                d = (hero.matrix_world @ hero.pose.bones["RightHand"].head) - cam.location
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            p = os.path.join(outdir, "_f.png"); scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            frames.append(np.array(Image.open(p).convert("RGB")))
        rows.append(np.concatenate(frames, axis=1))
    Image.fromarray(np.concatenate(rows, axis=0)).save(os.path.join(outdir, clip_name + ".png"))
    print("SHEET", clip_name, "frames %d-%d" % (f0, f1), "%.1f s" % (time.time() - t0))

for c in clips: sheet(c)
print("RETARGET OK")
