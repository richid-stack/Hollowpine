"""A picture of how worn gear sits on the body: the body drawn as a ghost, the gear coloured by how deep each point is in it.

  python -I gear_sheet.py <hero.glb> <gear folder> <out.png> [clip frame]

Red: inside the body by more than 2 mm.  Orange: inside by up to 2 mm.  Green: outside by up to 1.5 cm (the gear lies on the body).
Cyan: 1.5 to 3 cm away.  Blue: more than 3 cm away.  Four views (front, front-left, left, back), at rest or at one frame of a clip.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gearlib as G

HERO, GEAR_DIR, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
CLIP = sys.argv[4] if len(sys.argv) > 4 else None
FRAME = int(sys.argv[5]) if len(sys.argv) > 5 else 0
ITEMS = os.environ.get("GEAR_ITEMS", "vest,helmet").split(",")

rig, body, gear = G.load_scene(HERO, GEAR_DIR, ITEMS)
action = next((a for a in bpy.data.actions if a.name == CLIP), None) if CLIP else None
if action is None:
    G.set_rest(rig)
else:
    G.set_pose(rig, action, FRAME)
dg = bpy.context.evaluated_depsgraph_get()

# the body as a ghost
ghost = bpy.data.materials.new("ghost")
ghost.use_nodes = True
bsdf = ghost.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (0.8, 0.8, 0.82, 1)
bsdf.inputs["Alpha"].default_value = 0.28
for o in body:
    o.data.materials.clear()
    o.data.materials.append(ghost)

# the gear, moved the way the game moves it and coloured by depth
for name, objs in gear.items():
    if not G.is_skinned(objs) and action is not None:
        bone = G.BONE_OF[name]
        rest = np.array(rig.matrix_world @ rig.data.bones[bone].matrix_local)
        posed = np.array(rig.matrix_world @ rig.pose.bones[bone].matrix)
        delta = Matrix(posed @ np.linalg.inv(rest))
        for o in objs:
            o.matrix_world = delta @ o.matrix_world
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    palette = [(1, 0.05, 0.05), (1, 0.55, 0.05), (0.1, 0.8, 0.2), (0.1, 0.8, 0.9), (0.2, 0.3, 1)]
    for o in objs:
        verts, _ = G.world_mesh(o, dg)
        depth = G.depth_of(G.body_tree(G.body_for(name, body), dg), verts)
        cls = np.select([depth < -0.002, depth < 0.0, depth < 0.015, depth < 0.03], [0, 1, 2, 3], 4)
        attr = o.data.color_attributes.new("depth", "FLOAT_COLOR", "POINT")
        flat = np.array([palette[c] + (1.0,) for c in cls], dtype=np.float32).ravel()
        attr.data.foreach_set("color", flat)
        mat = bpy.data.materials.new("depth_" + o.name)
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        src = nt.nodes.new("ShaderNodeAttribute")
        src.attribute_name = "depth"
        emit = nt.nodes.new("ShaderNodeEmission")
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(src.outputs["Color"], emit.inputs["Color"])
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        o.data.materials.clear()
        o.data.materials.append(mat)
    depth_all = np.concatenate([G.depth_of(G.body_tree(G.body_for(name, body), dg), G.world_mesh(o, dg)[0]) for o in objs])
    print("SHEET %s: %.1f%% inside by more than 2 mm, %.1f%% away by more than 3 cm" %
          (name, 100.0 * np.mean(depth_all < -0.002), 100.0 * np.mean(depth_all > 0.03)))

scene = bpy.context.scene
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.12, 0.12, 0.13, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
scene.collection.objects.link(sun)
sun.data.energy = 2.5
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
cam.data.lens = 70
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.cycles.max_bounces = 6
scene.cycles.transparent_max_bounces = 12
scene.render.resolution_x, scene.render.resolution_y = 420, 560
centre = Vector((0.0, 0.0, 1.32 if "helmet" not in ITEMS or len(ITEMS) > 1 else 1.7))
if len(ITEMS) == 1 and ITEMS[0] == "helmet":
    centre = Vector((0.0, 0.0, 1.68))
frames = []
for i, angle in enumerate([0, 40, 90, 180]):
    a = math.radians(angle)
    cam.location = centre + Vector((math.sin(a) * 3.6, -math.cos(a) * 3.6, 0.0))
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = (math.radians(55), 0, a + math.radians(20))
    path = os.path.splitext(os.path.abspath(OUT))[0] + "_v%d.png" % i
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    frames.append(path)
from PIL import Image
sheet = np.concatenate([np.array(Image.open(p).convert("RGB")) for p in frames], axis=1)
Image.fromarray(sheet).save(OUT)
for p in frames:
    os.remove(p)
print("WROTE", OUT)
