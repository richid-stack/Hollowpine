import bpy
print("Blender", bpy.app.version_string, "objects:", [o.name for o in bpy.data.objects])
bpy.ops.mesh.primitive_monkey_add(location=(0, 0, 1))
print("added monkey, objects now:", [o.name for o in bpy.data.objects])
