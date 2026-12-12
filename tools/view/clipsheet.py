# Quick look at one animation clip: N frames in a row, cheap render (a few seconds each) so it can be reviewed fast.
#   python -I clipsheet.py <character.glb> <clip name or "list"> <frames> <out.png>
import bpy, sys, os, math, time
from mathutils import Vector
glb, clip, n, out = sys.argv[-4], sys.argv[-3], int(sys.argv[-2]), sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == "ARMATURE")
acts = sorted(bpy.data.actions, key=lambda a: a.name)
if clip == "list":
    for a in acts: print("CLIP", a.name, "frames %d-%d" % tuple(a.frame_range))
    sys.exit(0)
act = next(a for a in acts if a.name == clip)
rig.animation_data_create().action = act
f0, f1 = act.frame_range
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera")); scene.collection.objects.link(camera)
camera.data.lens = 50; scene.camera = camera
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); scene.collection.objects.link(sun)
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
world = bpy.data.worlds.new("world"); scene.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.4, 0.4, 0.42, 1)
scene.render.engine = "CYCLES"; scene.cycles.samples = 6; scene.cycles.use_denoising = False
scene.render.resolution_x, scene.render.resolution_y = 300, 420
tmp = os.path.dirname(os.path.abspath(out)); frames = []
t0 = time.time()
for i in range(n):
    scene.frame_set(int(f0 + (f1 - f0) * i / max(1, n - 1)))
    bpy.context.view_layer.update()
    hips = rig.matrix_world @ rig.pose.bones[("Hips" if "Hips" in rig.pose.bones else "pelvis")].head
    camera.location = Vector((hips.x + 1.8, hips.y - 3.4, 1.0)); 
    d = Vector((hips.x, hips.y, 0.95)) - camera.location
    camera.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    p = os.path.join(tmp, "_f%02d.png" % i); scene.render.filepath = p
    bpy.ops.render.render(write_still=True); frames.append(p)
print("RENDER SECONDS %.1f for %d frames" % (time.time() - t0, n))
import numpy as np
from PIL import Image
sheet = np.concatenate([np.array(Image.open(p).convert("RGB")) for p in frames], axis=1)
Image.fromarray(sheet).save(out)
for p in frames: os.remove(p)
