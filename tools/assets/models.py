"""Turns the downloaded Poly Haven models into yard props: one .glb per prop.

    python -I tools/assets/models.py <downloaded assets> <out dir> [--require]

For every entry of "models" in sources.json this opens the downloaded glTF in Blender, then
  - joins its parts into one mesh (choosing among several looks with "keep" / "drop", see below),
  - thins it to the triangle budget in "tris" when it has more (the game must run on weak graphics cards),
  - turns it by "rot" (degrees about X, then Y, then Z; a tyre is modelled standing up, the game lays it flat) and
    scales it by "scale" when the entry says so (real size otherwise),
  - stands it on the ground with its origin at the middle of its base (or, with "pivot": "origin", at the model's own origin) (Blender: Z up, the game's props all do this),
  - marks every material "photo_..." so the game keeps the model's own photo textures instead of its own paint,
and writes <out dir>/<name>.glb. A model that was not downloaded (a machine that cannot reach Poly Haven) is
skipped: the plain prop of the same name made by props.py stays. With --require a missing model stops the build.
"""
import glob
import json
import math
import os
import sys

import bpy  # must come first: it provides bmesh
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE, OUT = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
REQUIRE = "--require" in sys.argv


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def meshes_in_world():
    """Every mesh object of the open scene, freed from parents and cameras, lights and empties thrown away."""
    keep = []
    for obj in list(bpy.context.scene.objects):
        if obj.type == "MESH":
            world = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_world = world
            keep.append(obj)
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj)
    return keep


def make_prop(entry, folder):
    info = json.load(open(os.path.join(folder, "model.json")))
    reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, info["gltf"]))
    parts = meshes_in_world()
    names = [f"{o.name} [{', '.join(s.material.name for s in o.material_slots if s.material)}]" for o in parts]
    print(f"PARTS {entry['name']}: {names}")
    if entry.get("probe"):  # a big kit: only list what is in it (size and place of each part), make nothing
        for o in parts:
            lo = [min((o.matrix_world @ v.co)[i] for v in o.data.vertices) for i in range(3)]
            hi = [max((o.matrix_world @ v.co)[i] for v in o.data.vertices) for i in range(3)]
            print(f"  PART {entry['name']}/{o.name}: {sum(len(q.vertices) - 2 for q in o.data.polygons)} tris, "
                  f"from ({lo[0]:.2f}, {lo[1]:.2f}, {lo[2]:.2f}) to ({hi[0]:.2f}, {hi[1]:.2f}, {hi[2]:.2f})")
        return
    # Some models hold several looks side by side (a clean one and a rusty one): "keep" / "drop" choose by a word in a
    # part's name or in the name of one of its materials.
    def hits(obj, words):
        label = obj.name + " " + " ".join(s.material.name for s in obj.material_slots if s.material)
        return any(w in label for w in words)
    for obj in list(parts):
        if (entry.get("keep") and not hits(obj, entry["keep"])) or (entry.get("drop") and hits(obj, entry["drop"])):
            bpy.data.objects.remove(obj)
            parts.remove(obj)
    if not parts:
        raise RuntimeError(f"nothing left to export (keep {entry.get('keep')}, drop {entry.get('drop')}; parts were {names})")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if obj.data.shape_keys:  # a modifier cannot be applied to a mesh that has shape keys; the resting shape is what we want
        obj.shape_key_clear()
    before = triangles(obj)

    budget = entry.get("tris")
    if budget and before > budget:
        # Quads are split first so the count is in triangles, then the thinning keeps the shape and the texture coordinates.
        mod = obj.modifiers.new("thin", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.02, budget / before)
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    if entry.get("rot") or entry.get("scale"):
        rx, ry, rz = (math.radians(a) for a in entry.get("rot", [0.0, 0.0, 0.0]))
        obj.data.transform(Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")
                           @ Matrix.Scale(entry.get("scale", 1.0), 4))
    # stand it on the ground, origin at the middle of the base
    low = [min(v.co[i] for v in obj.data.vertices) for i in range(3)]
    high = [max(v.co[i] for v in obj.data.vertices) for i in range(3)]
    if entry.get("pivot") == "origin":  # lamp posts and the like: the model's own origin is the foot of the post, keep it
        obj.data.transform(Matrix.Translation((0.0, 0.0, -low[2])))
    else:
        obj.data.transform(Matrix.Translation(((-(low[0] + high[0]) / 2), -((low[1] + high[1]) / 2), -low[2])))
    obj.name = entry["name"]
    obj.data.name = entry["name"]
    for slot in obj.material_slots:
        if slot.material and not slot.material.name.startswith("photo_"):
            slot.material.name = "photo_" + slot.material.name
    obj.data.update()

    path = os.path.join(OUT, entry["name"] + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_tangents=True)
    size = [round(high[i] - low[i], 3) for i in range(3)]
    print(f"MODEL {entry['name']} = {entry['id']}: {before} -> {triangles(obj)} triangles, "
          f"size {size[0]} x {size[1]} x {size[2]} m, x {low[0]:.2f}..{high[0]:.2f}, y {low[1]:.2f}..{high[1]:.2f} (Blender axes), "
          f"{os.path.getsize(path) // 1024} KB, "
          f"materials {[s.material.name for s in obj.material_slots if s.material]}")


def main():
    entries = json.load(open(os.path.join(HERE, "sources.json"))).get("models", [])
    os.makedirs(OUT, exist_ok=True)
    made, failed = 0, []
    for entry in entries:
        folder = os.path.join(SOURCE, "models", entry["name"])
        if not os.path.isfile(os.path.join(folder, "model.json")):
            if REQUIRE:
                sys.exit(f"MODEL {entry['name']} ({entry['id']}) was not downloaded")
            print(f"MODEL {entry['name']}: not downloaded, the plain prop stays")
            continue
        try:
            make_prop(entry, folder)
            made += 1
        except Exception as e:  # one odd model must not hide the others
            print(f"MODEL {entry['name']} = {entry['id']} FAILED: {type(e).__name__}: {e}")
            failed.append(entry["name"])
    print(f"MODELS OK: {made} of {len(entries)} made" + (f"; FAILED: {', '.join(failed)}" if failed else ""))
    if failed and REQUIRE:
        sys.exit(1)


main()
