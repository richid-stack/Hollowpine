# Puts clips from the Quaternius library (CC0) onto our character in Blender and draws a picture sheet of each clip:
# one row per view, with the real pistol in the right hand. Uses tools/character/ual_clips.py, the same code the build uses.
#   python -I retarget_probe.py -- <hero.glb> <UAL1.glb> <pistol.glb|none> <out folder> <clip> [<clip> ...]
# Environment: N = pictures per row (6), VIEWS = front,side,close,gunside,guntop,gunfront
import bpy, sys, os, math, time
from mathutils import Vector, Matrix
import numpy as np
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, "..", "character"))
import ual_clips

args = sys.argv[sys.argv.index("--") + 1:]
hero_glb, ual_glb, gun_glb, outdir = args[:4]
clips = args[4:]
os.makedirs(outdir, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

def imp(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]

hero = next(o for o in imp(hero_glb) if o.type == "ARMATURE")
src, src_objs = ual_clips.import_library(ual_glb)
for o in src_objs:
    o.hide_render = True          # (keep it in the viewport: hidden objects are not animated)
rt = ual_clips.Retargeter(hero, src)
print("HIP SCALE %.3f" % rt.scale)

def retarget(clip_name):
    new, (f0, f1) = rt.run("r_" + clip_name, bpy.data.actions[clip_name], scene, first_frame=0)
    return new, 0, f1 - f0

# The pistol, held by the right hand. How it sits in the hand is worked out once, from the "aim" pose: the barrel
# lines up with the forearm, the top points up, and the middle of the palm is where the model's GripR marker is.
gun_root = None
if gun_glb != "none":
    objs = imp(gun_glb)
    gun_root = bpy.data.objects.new("gun_root", None); scene.collection.objects.link(gun_root)
    for o in objs:
        if o.parent is None: o.parent = gun_root
    ha, f0, f1 = retarget("Pistol_Aim_Neutral")
    hero.animation_data.action = ha
    scene.frame_set((f0 + f1) // 2); bpy.context.view_layer.update()
    pbs = hero.pose.bones
    hand_w = hero.matrix_world @ pbs["RightHand"].matrix
    wrist = hero.matrix_world @ pbs["RightHand"].head
    fingers = hero.matrix_world @ pbs["RightHandMiddle1"].head
    elbow = hero.matrix_world @ pbs["RightForeArm"].head
    muzzle = (wrist - elbow).normalized()
    up = (Vector((0, 0, 1)) - muzzle * muzzle.z).normalized()
    Rg = Matrix((muzzle.cross(up), muzzle, up)).transposed()        # gun axes: X right, Y muzzle, Z top (Blender)
    palm = wrist + 0.55 * (fingers - wrist)
    GRIP_IN_GUN = Vector((0, -0.016, 0.03))                          # the game's GripR marker, nudged to sit in the palm
    GUN_REL = hand_w.inverted() @ (Matrix.Translation(palm - Rg @ GRIP_IN_GUN) @ Rg.to_4x4())

cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera")); scene.collection.objects.link(cam)
cam.data.lens = 50; scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); scene.collection.objects.link(sun)
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
world = bpy.data.worlds.new("world"); scene.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.4, 0.4, 0.42, 1)
scene.render.engine = "CYCLES"; scene.cycles.samples = 6; scene.cycles.use_denoising = False
scene.render.resolution_x, scene.render.resolution_y = 380, 440

def place_camera(view, hips):
    cam.data.lens = 50
    if view == "front": cam.location = Vector((hips.x - 1.9, hips.y - 3.3, 1.0))
    elif view == "side": cam.location = Vector((hips.x - 3.6, hips.y, 1.05))
    elif view == "close": cam.location = Vector((hips.x - 1.1, hips.y - 1.5, 1.5))
    elif view == "gunside": cam.location = Vector((hips.x - 1.7, hips.y - 0.55, 1.45))
    elif view == "guntop": cam.location = Vector((hips.x - 0.45, hips.y - 0.55, 2.3))
    elif view == "gunfront": cam.location = Vector((hips.x - 0.35, hips.y - 2.0, 1.5))
    aim = Vector((hips.x, hips.y - (0.25 if view == "close" else 0), 1.4 if view == "close" else 1.05))
    if view.startswith("gun"):
        cam.data.lens = 85
        aim = hero.matrix_world @ hero.pose.bones["RightHand"].head
    cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()

def sheet(clip_name, n=int(os.environ.get("N", "6"))):
    ha, f0, f1 = retarget(clip_name)
    hero.animation_data.action = ha
    rows, t0 = [], time.time()
    for view in os.environ.get("VIEWS", "front,side,close").split(","):
        frames = []
        for i in range(n):
            scene.frame_set(int(f0 + (f1 - f0) * i / max(1, n - 1)))
            bpy.context.view_layer.update()
            if gun_root:
                gun_root.matrix_world = (hero.matrix_world @ hero.pose.bones["RightHand"].matrix) @ GUN_REL
            place_camera(view, hero.matrix_world @ hero.pose.bones["Hips"].head)
            p = os.path.join(outdir, "_f.png"); scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            frames.append(np.array(Image.open(p).convert("RGB")))
        rows.append(np.concatenate(frames, axis=1))
    Image.fromarray(np.concatenate(rows, axis=0)).save(os.path.join(outdir, clip_name + ".png"))
    print("SHEET", clip_name, "frames %d-%d" % (f0, f1), "%.1f s" % (time.time() - t0))

for c in clips: sheet(c)
print("RETARGET OK")
