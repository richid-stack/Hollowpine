# Renders the first frame of an animated character from the front, for the pose check.
#   python -I render_frame.py <character.glb> <out.png>
import bpy, sys, os, math
from mathutils import Vector
glb, out = sys.argv[1:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene; scene.frame_set(1)
rig = next(o for o in scene.objects if o.type == "ARMATURE")
hips = rig.matrix_world @ rig.pose.bones["Hips"].head
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera")); scene.collection.objects.link(camera)
camera.location = Vector((hips.x, hips.y - 4.2, 1.1))
camera.rotation_euler = (math.radians(90), 0, 0); camera.data.lens = 60; scene.camera = camera
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); scene.collection.objects.link(sun)
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
world = bpy.data.worlds.new("world"); scene.world = world
world.color = (0.35, 0.35, 0.37)
if world.node_tree:
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.35, 0.37, 1)
scene.render.engine = "CYCLES"; scene.cycles.samples = 16
scene.render.resolution_x, scene.render.resolution_y = 480, 640
scene.render.filepath = os.path.abspath(out)
bpy.ops.render.render(write_still=True)
print("RENDER OK")
