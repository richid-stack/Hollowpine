"""Renders pictures of the character so every build can be checked by eye."""
import math
import os
import subprocess

import bpy
from mathutils import Vector


def look(camera, at, direction, distance, lens):
    camera.data.lens = lens
    camera.location = at + direction.normalized() * distance
    camera.rotation_euler = (at - camera.location).to_track_quat("-Z", "Y").to_euler()


def render(rig, actions, info, folder):
    os.makedirs(folder, exist_ok=True)
    scene = bpy.context.scene
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    scene.collection.objects.link(sun)
    sun.data.energy = 3.0
    sun.data.color = (1.0, 0.92, 0.82)
    sun.rotation_euler = (math.radians(48), 0, math.radians(-35))
    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.32, 0.34, 0.38, 1)
    bpy.ops.mesh.primitive_plane_add(size=20)
    floor = bpy.context.object
    mat = bpy.data.materials.new("floor")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.12, 0.12, 1)
    floor.data.materials.append(mat)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.image_settings.file_format = "PNG"

    def shot(file, width, height):
        scene.render.resolution_x, scene.render.resolution_y = width, height
        scene.render.filepath = os.path.abspath(os.path.join(folder, file))
        bpy.ops.render.render(write_still=True)
        return scene.render.filepath

    def montage(files, out, columns):
        subprocess.run(["montage", *files, "-tile", f"{columns}x", "-geometry", "+3+3", "-background", "#202020",
                        "-quality", "90", os.path.join(folder, out)], check=True)
        for f in files:
            os.remove(f)

    # Standing, in the first idle frame.
    rig.animation_data.action = actions["idle"]
    scene.frame_set(1)
    head = rig.matrix_world @ rig.pose.bones["Head"].head
    middle = Vector((0, 0, 0.92))
    files = []
    for file, at, direction, distance, lens, width in (
            ("front.png", middle, (0, -1, 0.05), 4.3, 70, 420),
            ("quarter.png", middle, (0.75, -0.7, 0.12), 4.3, 70, 420),
            ("back.png", middle, (0.35, 0.94, 0.15), 4.3, 70, 420),
            ("face.png", head + Vector((0, 0, 0.06)), (0.3, -1, 0.02), 1.15, 85, 560)):
        look(camera, at, Vector(direction), distance, lens)
        files.append(shot(file, width, 700))
    montage(files, "character.jpg", 4)

    # Close-ups of the parts that give a computer character away: hair, face and hands.
    hand = rig.matrix_world @ rig.pose.bones["LeftHandMiddle1"].head
    files = []
    for file, at, direction, distance, lens in (
            ("face2.png", head + Vector((0, 0, 0.05)), (0.0, -1, 0.0), 0.8, 85),
            ("side.png", head + Vector((0, 0, 0.07)), (1.0, -0.08, 0.02), 0.85, 85),
            ("crown.png", head + Vector((0, 0, 0.08)), (0.55, 0.75, 0.45), 0.85, 85),
            ("hand.png", hand, (0.6, -0.75, 0.15), 0.62, 85)):
        look(camera, at, Vector(direction), distance, lens)
        files.append(shot(file, 460, 520))
    montage(files, "details.jpg", 4)

    # Each movement from the side, six moments of the loop.
    scene.cycles.samples = 8
    strips = []
    for label in ("walk", "jog", "sprint", "idle"):
        rig.animation_data.action = actions[label]
        end = int(actions[label].frame_range[1])
        files = []
        for i in range(6):
            scene.frame_set(1 + round((end - 1) * i / 6))
            look(camera, Vector((0, 0, 0.92)), Vector((1, -0.12, 0.04)), 4.3, 70)
            files.append(shot(f"{label}{i}.png", 260, 420))
        montage(files, f"anim_{label}.jpg", 6)
        strips.append(os.path.join(folder, f"anim_{label}.jpg"))
    subprocess.run(["montage", "-label", "%t", *strips, "-tile", "1x", "-geometry", "+0+4", "-background", "#202020",
                    "-fill", "white", "-quality", "88", os.path.join(folder, "animations.jpg")], check=True)
    for f in strips:
        os.remove(f)
    print("PREVIEWS OK", folder)
