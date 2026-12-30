"""A one-piece tactical suit grown from the body's own surface.

Gear fitted on afterwards has to be made to match the body, and it sinks in wherever it does not. Here the suit IS
the body surface pushed outwards: it takes the same bone weights, so it bends exactly as he bends and cannot pass
through him. Vest, belt, knee pads and boots are raised from that surface with hard side walls, so they read as
separate stiff things; pouches are rigid boxes that follow one spot on the body.
"""
import bmesh
import bpy
from mathutils import Vector

BARE = ("Head", "Neck", "Hand")  # bones (and their children, such as fingers) whose skin stays uncovered
FEET = ("LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftToe_End", "RightToe_End")
TORSO = ("Spine", "Spine1", "Spine2", "LeftShoulder", "RightShoulder", "Hips")

COLOURS = {  # name: (colour, roughness)
    "suit": ((0.032, 0.036, 0.034), 0.88),
    "vest": ((0.055, 0.052, 0.038), 0.72),
    "webbing": ((0.012, 0.012, 0.011), 0.6),
    "boots": ((0.014, 0.011, 0.009), 0.45),
}


def _material(label):
    colour, rough = COLOURS[label]
    mat = bpy.data.materials.new(label)
    mat.use_nodes = True
    node = mat.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = (*colour, 1)
    node.inputs["Roughness"].default_value = rough
    return mat


def _top_bones(obj, bones):
    """For every vertex, the bone that moves it most."""
    names = {g.index: g.name.split(":")[-1] for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        best = max((g for g in v.groups if names[g.group] in bones), key=lambda g: g.weight, default=None)
        out.append(names[best.group] if best else "Head")
    return out


def _copy(source, name):
    obj = source.copy()
    obj.data = source.data.copy()
    obj.name = name
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _keep_faces(obj, wanted):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not wanted[f.index]], context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def _push(obj, distance):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    moves = [v.normal * distance for v in bm.verts]
    for v, move in zip(bm.verts, moves):
        v.co += move
    bm.to_mesh(obj.data)
    bm.free()


def _relax(obj, times):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(times):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(obj.data)
    bm.free()


def _cloth(obj, ease):
    """Cloth stands off the body by a different amount at each vertex, with a hem at every opening."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    base = [(v.co.copy(), v.normal.copy()) for v in bm.verts]
    hems = [e for e in bm.edges if e.is_boundary]
    for v, (co, normal) in zip(bm.verts, base):
        v.co = co + normal * ease[v.index]
    rim = bmesh.ops.extrude_edge_only(bm, edges=hems)["geom"]
    for v in [g for g in rim if isinstance(g, bmesh.types.BMVert)]:
        co, normal = min(base, key=lambda b: (b[0] - v.co).length_squared)
        v.co = co - normal * 0.002
    bm.to_mesh(obj.data)
    bm.free()


def _plate(source, name, material, lift, keep, low, high, sink=0.004):
    """A stiff raised panel: the chosen surface between two heights, pushed out, with walls down to the suit."""
    obj = _copy(source, name)
    _keep_faces(obj, keep)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for height, above in ((low, False), (high, True)):  # clean straight edges instead of the mesh's zigzag
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, height),
                               plane_no=(0, 0, 1), clear_outer=above, clear_inner=not above)
    for _ in range(10):  # a stiff panel does not follow the muscles under it
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    base = {v: (v.co.copy(), v.normal.copy()) for v in bm.verts}
    rim = [e for e in bm.edges if e.is_boundary]
    for v, (co, normal) in base.items():
        v.co = co + normal * lift
    walls = bmesh.ops.extrude_edge_only(bm, edges=rim)["geom"]
    new = [g for g in walls if isinstance(g, bmesh.types.BMVert)]
    for v in new:
        twin = min(base, key=lambda old: (old.co - v.co).length_squared)
        co, normal = base[twin]
        v.co = co + normal * sink
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj


def _pouch(source, name, material, at, size):
    """A rigid box lying on the surface nearest to `at`; all of it follows that one spot."""
    near = min(source.data.vertices, key=lambda v: (v.co - at).length_squared)
    out = Vector((near.normal.x, near.normal.y, 0.0)).normalized()
    side = Vector((0, 0, 1)).cross(out).normalized()
    centre = near.co + out * (size[1] * 0.5 + 0.022)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = centre + side * v.co.x * size[0] + out * v.co.y * size[1] + Vector((0, 0, v.co.z * size[2]))
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=2, affect="EDGES", profile=0.6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    weights = [(source.vertex_groups[g.group].name, g.weight) for g in near.groups]
    obj = _copy(source, name)  # keeps the armature modifier and the parent
    obj.data = mesh
    everything = list(range(len(mesh.vertices)))
    obj.vertex_groups.clear()  # the new mesh starts with no groups of its own
    for bone, weight in weights:
        obj.vertex_groups.new(name=bone).add(everything, weight, "REPLACE")
    return obj


def _join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    objects[0].name = name
    return objects[0]


def feet_vertices(obj, bones):
    return [v for v, top in zip(obj.data.vertices, _top_bones(obj, bones)) if top in FEET]


def _boots(source, foot, ground):
    """A closed shell around each foot (so no toes), bent by the weights of the skin beneath."""
    bm = bmesh.new()
    for side in (-1, 1):
        points = [v.co + v.normal * 0.014 for v in foot if v.co.x * side > 0]
        hull = bmesh.ops.convex_hull(bm, input=[bm.verts.new(p) for p in points])
        loose = [g for g in hull["geom_interior"] if isinstance(g, bmesh.types.BMVert) and g.is_valid]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=1, use_grid_fill=True)
    for v in bm.verts:
        v.co.z = max(v.co.z, ground)  # a flat sole
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Shoes")
    bm.to_mesh(mesh)
    bm.free()
    weights = [[(source.vertex_groups[g.group].name, g.weight)
                for g in min(foot, key=lambda f: (f.co - v.co).length_squared).groups] for v in mesh.vertices]
    obj = _copy(source, "Shoes")
    obj.data = mesh
    obj.vertex_groups.clear()
    groups = {}
    for i, pairs in enumerate(weights):
        for bone, weight in pairs:
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([i], weight, "REPLACE")
    return obj


def build(body, rig):
    """Adds the objects "Clothes" and "Shoes" and removes the skin they cover. `body` must be free of helper geometry."""
    bones = {b.name.split(":")[-1] for b in rig.data.bones}
    tops = _top_bones(body, bones)
    faces = [[tops[i] for i in p.vertices] for p in body.data.polygons]
    bare = [all(t.startswith(("Left" + BARE[2], "Right" + BARE[2], BARE[0], BARE[1])) for t in f) for f in faces]
    feet = [any(t in FEET for t in f) for f in faces]
    materials = {k: _material(k) for k in COLOURS}

    skin = _copy(body, "SkinSource")  # untouched surface to build from
    lowest = min(v.co.z for v in skin.data.vertices)
    tall = max(v.co.z for v in skin.data.vertices) - lowest
    level = lambda share: lowest + share * tall

    suit = _copy(skin, "Clothes")
    _keep_faces(suit, [not b and not f for b, f in zip(bare, feet)])
    _relax(suit, 4)
    loose = {"UpLeg": 0.017, "Leg": 0.014, "Arm": 0.012, "ForeArm": 0.009, "Spine": 0.011, "Spine1": 0.011, "Hips": 0.012}
    ease = []
    for top in _top_bones(suit, bones):
        ease.append(loose.get(top.removeprefix("Left").removeprefix("Right"), 0.009))
    _cloth(suit, ease)
    suit.data.materials.clear()
    suit.data.materials.append(materials["suit"])

    torso = [all(t in TORSO for t in f) for f in faces]
    legs = [any(t.endswith(("UpLeg", "Leg")) for t in f) for f in faces]
    trunk = [any(t in TORSO or t.endswith("UpLeg") for t in f) for f in faces]
    front = [p.normal.y < -0.3 for p in body.data.polygons]  # he faces -Y
    parts = [suit,
             _plate(skin, "vest", materials["vest"], 0.030, torso, level(0.625), level(0.805)),
             _plate(skin, "belt", materials["webbing"], 0.024, trunk, level(0.555), level(0.590)),
             _plate(skin, "knees", materials["webbing"], 0.022, [a and b for a, b in zip(legs, front)],
                    level(0.255), level(0.310))]
    for i, x in enumerate((-0.085, 0.0, 0.085)):
        parts.append(_pouch(skin, f"mag{i}", materials["webbing"], Vector((x, -0.4, level(0.66))), (0.065, 0.028, 0.11)))
    parts.append(_pouch(skin, "radio", materials["webbing"], Vector((0.10, -0.4, level(0.765))), (0.055, 0.032, 0.085)))
    for i, x in enumerate((-0.2, 0.2)):
        parts.append(_pouch(skin, f"hip{i}", materials["vest"], Vector((x, -0.02, level(0.565))), (0.10, 0.05, 0.10)))
    parts.append(_pouch(skin, "back", materials["vest"], Vector((0.0, 0.4, level(0.72))), (0.24, 0.06, 0.24)))
    clothes = _join(parts, "Clothes")

    boots = _boots(skin, feet_vertices(skin, bones), lowest)
    boots.data.materials.clear()
    boots.data.materials.append(materials["boots"])

    bpy.data.objects.remove(skin)
    # Skin well inside the suit is removed; one ring at neck and wrists stays so that no gap shows.
    covered = [all(not t.startswith(("LeftHand", "RightHand", "Head", "Neck")) for t in f) for f in faces]
    _keep_faces(body, [not c for c in covered])
    print("OUTFIT suit vertices", len(clothes.data.vertices), "boots", len(boots.data.vertices))
