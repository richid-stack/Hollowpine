# Prepares the street models kept in the private library (CC BY, see CREDITS.md) for the private build only.
# Their folder is read, never committed; the results go to game/assets/city/, which is not committed either.
#   $PY tools/city_private.py <folder the library packs were unzipped into>
import sys, pathlib, shutil
import bpy, bmesh, mathutils

SOURCE = pathlib.Path(sys.argv[-1])
OUT = pathlib.Path(__file__).resolve().parents[1] / "game/assets/city"
OUT.mkdir(parents=True, exist_ok=True)


def find(model_id, required=True):
    found = sorted(SOURCE.rglob(model_id + "*/*.glb"))
    if not found:
        if required:
            sys.exit("missing in the private library: " + model_id)
        return None
    return found[0]


def car():
    """The Corolla (front at Blender -Y): its four wheels, one mesh per material in the file, are cut apart and each
    gets its own node at its hub, so the game can turn and steer them."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(find("sf-36f95ef")))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        world = o.matrix_world.copy()
        o.parent = None
        o.data = o.data.copy()
        o.data.transform(world)
        o.matrix_world = mathutils.Matrix.Identity(4)
    for o in [o for o in bpy.context.scene.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o)
    corners = {}
    for o in [o for o in meshes if "_wheels_" in o.name]:
        for name, sx, sy in (("fl", 1, -1), ("fr", -1, -1), ("rl", 1, 1), ("rr", -1, 1)):
            part = o.copy()
            part.data = o.data.copy()
            bm = bmesh.new()
            bm.from_mesh(part.data)
            drop = [f for f in bm.faces if f.calc_center_median().x * sx < 0 or f.calc_center_median().y * sy < 0]
            bmesh.ops.delete(bm, geom=drop, context="FACES")
            bm.to_mesh(part.data)
            left = len(bm.faces)
            bm.free()
            if left:
                bpy.context.scene.collection.objects.link(part)
                corners.setdefault(name, []).append(part)
            else:
                bpy.data.objects.remove(part)
        bpy.data.objects.remove(o)
    for name, parts in corners.items():
        bpy.ops.object.select_all(action="DESELECT")
        for p in parts:
            p.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        wheel = bpy.context.view_layer.objects.active
        pts = [v.co for v in wheel.data.vertices]
        hub = mathutils.Vector([(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in range(3)])
        wheel.data.transform(mathutils.Matrix.Translation(-hub))
        wheel.location = hub
        wheel.name = "wheel_" + name
        print("CITY wheel", name, [round(c, 3) for c in hub])
    bpy.ops.export_scene.gltf(filepath=str(OUT / "car.glb"), export_format="GLB")


def main():
    car()
    # used as they are: the game scales each to its real height
    for model_id, name, required in (("sf-917c18d", "palm_tall", True), ("sf-39052ea", "palm_bushy", True),
                                     ("sf-13b1a28", "power_pole", True)):
        path = find(model_id, required)
        if path:
            shutil.copy(path, OUT / (name + ".glb"))
    print("CITY models ready in", OUT)


main()
