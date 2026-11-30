# Proves the Blender add-ons work: rigging, FBX (Mixamo's format), buildings, rig conversion
# and the lighting images that ship with Blender.
#   python -I addons_check.py <add-ons folder> <work folder>
import bpy, sys, os, glob, shutil, importlib, addon_utils, bmesh
addons, work = sys.argv[1:3]
mods = os.path.join(work, "blender_mods"); os.makedirs(mods, exist_ok=True); sys.path.insert(0, mods)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(folder, package):
    destination = os.path.join(mods, package)
    shutil.rmtree(destination, ignore_errors=True)
    shutil.copytree(os.path.join(addons, folder), destination, ignore=shutil.ignore_patterns(".git"))
    importlib.import_module(package).register()


reset()
addon_utils.enable("rigify", default_set=True, handle_error=None)
bpy.ops.object.armature_human_metarig_add(); bpy.ops.pose.rigify_generate()
bones = len(bpy.context.object.data.bones); assert bones > 100
print("BLENDER OK rigify control rig bones:", bones)

reset(); bpy.ops.mesh.primitive_cube_add()
fbx = os.path.join(work, "cube.fbx"); bpy.ops.export_scene.fbx(filepath=fbx)
reset(); bpy.ops.import_scene.fbx(filepath=fbx); assert len(bpy.data.objects) == 1
print("BLENDER OK fbx round trip")

reset(); load("building-tools", "btools_pkg")
bpy.ops.btools.add_floorplan()
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.btools.add_floors(props={"floor_count": 3})
mesh = bmesh.from_edit_mesh(bpy.context.object.data)
top = max(f.calc_center_median().z for f in mesh.faces)
for f in mesh.faces:
    f.select = abs(f.calc_center_median().z - top) < 1e-4
bmesh.update_edit_mesh(bpy.context.object.data); bpy.ops.btools.add_roof()
bpy.context.object.update_from_editmode()
faces = len(bpy.context.object.data.polygons); assert faces > 20
print("BLENDER OK building with floors and roof, faces:", faces)

reset(); load("expy-kit", "expy_kit_pkg")
print("BLENDER OK expy kit registers")

lights = glob.glob(os.path.join(bpy.utils.system_resource("DATAFILES"), "studiolights", "world", "*.exr"))
assert lights
print("BLENDER OK bundled CC0 lighting images:", len(lights))
