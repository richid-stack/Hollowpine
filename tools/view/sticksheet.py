# Stick-figure look at any clip on any skeleton (FBX or GLB): N frames, front and side views, no mesh needed.
#   python -I sticksheet.py -- <file.fbx|glb> <clip name or "first"> <frames> <out.png>
import bpy, sys, os, math
from mathutils import Vector
from PIL import Image, ImageDraw
path, clip, n, out = sys.argv[-4], sys.argv[-3], int(sys.argv[-2]), sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
if path.lower().endswith(".fbx"): bpy.ops.import_scene.fbx(filepath=path)
else: bpy.ops.import_scene.gltf(filepath=path)
scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == "ARMATURE")
acts = sorted(bpy.data.actions, key=lambda a: a.name)
if clip == "list":
    for a in acts: print("CLIP", a.name, tuple(round(x) for x in a.frame_range))
    sys.exit(0)
if clip == "first" and rig.animation_data and rig.animation_data.action:
    act = rig.animation_data.action
else:
    act = acts[0] if clip == "first" else next(a for a in acts if a.name == clip)
    rig.animation_data_create().action = act
f0, f1 = act.frame_range
W, H = 190, 300
img = Image.new("RGB", (W * n, H * 2 + 18), (36, 36, 40)); d = ImageDraw.Draw(img)
# a scale for the whole figure from the first frame
scene.frame_set(int(f0)); bpy.context.view_layer.update()
pts = [rig.matrix_world @ b.head for b in rig.pose.bones]
top = max(p.z for p in pts); bot = min(p.z for p in pts); sc = (H - 30) / max(0.5, (top - bot) * 1.15)
if "--meters" in sys.argv or (top - bot) > 30: sc = (H - 30) / max(0.5, (top - bot) * 1.15)
trail = {}
for i in range(n):
    fr = int(round(f0 + (f1 - f0) * i / max(1, n - 1))); scene.frame_set(fr); bpy.context.view_layer.update()
    hips = rig.matrix_world @ rig.pose.bones[0].head
    for v, (ax, ay) in enumerate((("x", "z"), ("y", "z"))):
        ox = i * W + W / 2; oy = v * (H + 9) + H - 12
        for b in rig.pose.bones:
            h = rig.matrix_world @ b.head; t = rig.matrix_world @ b.tail
            nm = b.name.lower()
            left = ("left" in nm) or nm.endswith("_l") or nm.endswith(".l")
            right = ("right" in nm) or nm.endswith("_r") or nm.endswith(".r")
            col = (240, 170, 80) if left else (110, 200, 255) if right else (220, 220, 220)
            if "hand" in nm or "index" in nm or "thumb" in nm or "middle" in nm or "ring" in nm or "pinky" in nm:
                col = (255, 90, 90) if (left or right) else col
            def P(p):
                a = getattr(p, ax) - getattr(hips, ax); z = p.z - bot
                return (ox + a * sc, oy - z * sc)
            if (h - t).length > 1e-6: d.line([P(h), P(t)], fill=col, width=2)
d.text((4, H * 2 + 4), "%s  %s  frames %d-%d   top row: front, bottom row: side" % (os.path.basename(path)[:40], act.name[:30], f0, f1), fill=(200, 200, 200))
img.save(out); print("SHEET OK", out, "bones", len(rig.pose.bones), "frames", int(f0), int(f1), "height", round(top - bot, 2))
