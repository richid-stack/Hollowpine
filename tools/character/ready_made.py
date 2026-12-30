"""An already dressed, already rigged character (an .fbx with a Mixamo-named skeleton) in place of the generated one.

The file is given on the command line and is never stored in this repository: Mixamo's files may be used inside a
game but not passed on, so a character built this way belongs to private builds only.
"""
import bpy


def load(path):
    """Imports the file, applies its transforms so that it stands in metres with Z up, and returns (rig, meshes)."""
    bpy.ops.import_scene.fbx(filepath=path)
    scene = bpy.context.scene
    rigs = [o for o in scene.objects if o.type == "ARMATURE"]
    meshes = [o for o in scene.objects if o.type == "MESH"]
    if len(rigs) != 1 or not meshes:
        raise SystemExit(f"expected one skeleton and at least one mesh in {path}")
    rig = rigs[0]
    rig.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [rig, *meshes]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in meshes:
        for p in o.data.polygons:
            p.use_smooth = True
    for material in bpy.data.materials:  # the files arrive looking like wet plastic
        node = material.node_tree.nodes.get("Principled BSDF") if material.use_nodes else None
        if node is None:
            continue
        for name, value in (("Roughness", 0.78), ("Metallic", 0.0), ("Specular IOR Level", 0.25)):
            socket = node.inputs[name]
            for link in list(socket.links):
                material.node_tree.links.remove(link)
            socket.default_value = value
    return rig, meshes
