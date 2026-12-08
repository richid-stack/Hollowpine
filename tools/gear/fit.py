"""Fits licensed 3D models (a pistol, a vest, a helmet) to the character and writes them as GLB files the game loads.

Run with Blender's Python:  python -I fit.py <fit.json> <folder holding the models> <output folder>

Only this script and its numbers (fit.json) are in the public repository; the models come from a private library and the files
written here go into game/assets/, which is not committed.

For every entry of fit.json it opens the model, leaves out parts that are not wanted (a face mask, goggles), turns it, sizes it and
places it, adds the standard marker points of a gun, and writes <output>/<name>.glb. Everything is worked out in the game's own
axes: x to the character's left, y up, z forward (the way the character faces), in metres, in the resting skeleton, because the
game fixes clothing to a bone with that same resting pose. A gun is the exception: it is drawn with its muzzle towards -z and the
middle of its grip at the origin (see game/scripts/gun_model.gd).

Entry fields:
  source   path of the .glb under the models folder           drop    names (parts) to leave out
  turn     degrees about Blender's x, y, z, applied first, to bring the model upright and facing the way the game expects
  into     {"min": [x,y,z], "max": [x,y,z], "keep": "uniform_x" | "none", "align": {"y": "max"}}
           fits the model into that box (none: stretched to the box; uniform_x: the scale that makes it as wide as the box, and
           the other axes placed by "align": min, max or centre, default centre)
  grip     {"scale": 1.0, "pivot": [x,y,z]}   for guns: the size, and the point of the model (in its own axes before turning) that
           becomes the origin
  markers  {"Muzzle": [x,y,z], ...}  empty points for a gun, in metres from the origin, in the game's axes
"""
import json
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

SPEC, MODELS, OUT = sys.argv[-3], sys.argv[-2], sys.argv[-1]


def to_blender(v):
    """The game's axes (x, y up, z forward) to Blender's (x, y forward, z up), which is what the glTF exporter turns back."""
    return Vector((v[0], -v[2], v[1]))


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def bounds(matrix=Matrix.Identity(4)):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in meshes():
        for corner in o.bound_box:
            w = matrix @ (o.matrix_world @ Vector(corner))
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return lo, hi


def roots():
    return [o for o in bpy.context.scene.objects if o.parent is None]


def fit(name, entry):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, entry["source"]))
    for o in list(bpy.context.scene.objects):
        if any(part in o.name for part in entry.get("drop", [])):
            bpy.data.objects.remove(o, do_unlink=True)
    turn = Euler([math.radians(a) for a in entry.get("turn", [0, 0, 0])]).to_matrix().to_4x4()
    lo, hi = bounds(turn)
    size = hi - lo
    if "into" in entry:
        box = entry["into"]
        tlo, thi = to_blender(box["min"]), to_blender(box["max"])
        # to_blender flips the sign of z, so the box's low and high swap on the forward axis: take them in order again
        tlo, thi = Vector(map(min, tlo, thi)), Vector(map(max, tlo, thi))
        target = thi - tlo
        if box.get("keep", "none") == "uniform_x":
            scale = Vector((target.x / size.x,) * 3)
        else:
            scale = Vector((target.x / size.x, target.y / size.y, target.z / size.z))
        align = {"x": "centre", "y": "centre", "z": "centre"}
        align.update(box.get("align", {}))
        # the game's axes names in the entry; Blender's y is the game's z (reversed) and Blender's z is the game's y
        names = {"x": 0, "y": 2, "z": 1}
        place = Vector((0.0, 0.0, 0.0))
        for game_axis, how in align.items():
            axis = names[game_axis]
            mine_lo, mine_hi = lo[axis] * scale[axis], hi[axis] * scale[axis]
            if how == "min":
                place[axis] = tlo[axis] - mine_lo
            elif how == "max":
                place[axis] = thi[axis] - mine_hi
            else:
                place[axis] = (tlo[axis] + thi[axis]) / 2 - (mine_lo + mine_hi) / 2
        matrix = Matrix.Translation(place) @ Matrix.Diagonal((*scale, 1.0)) @ turn
    else:
        grip = entry["grip"]
        pivot = turn @ Vector(grip["pivot"])
        matrix = Matrix.Scale(grip["scale"], 4) @ Matrix.Translation(-pivot) @ turn
    for o in roots():
        o.matrix_world = matrix @ o.matrix_world
    bpy.context.view_layer.update()
    for marker, at in entry.get("markers", {}).items():
        empty = bpy.data.objects.new(marker, None)
        empty.empty_display_type = "PLAIN_AXES"
        empty.empty_display_size = 0.01
        empty.location = to_blender(at)
        bpy.context.scene.collection.objects.link(empty)
    lo, hi = bounds()
    print(f"FIT {name}: x {lo.x:.3f}..{hi.x:.3f}  y(up) {lo.z:.3f}..{hi.z:.3f}  z(forward) {-hi.y:.3f}..{-lo.y:.3f}")
    path = os.path.join(OUT, name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True)
    print(f"WROTE {path} {os.path.getsize(path) // 1024} KB")


for label, item in json.load(open(SPEC)).items():
    if label.startswith("_"):
        continue
    fit(label, item)
print("FIT OK")
