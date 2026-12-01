"""A close-cropped haircut: colour painted into the scalp texture plus thin layers of stubble.

The hairstyles in the free asset pack look like wigs in close-up, so the cut is built
here instead: a soft hairline worked out from the eyes and ears, paint on the skin
underneath, and three very thin shells whose speckled texture reads as short hair.
"""
import math

import bmesh
import bpy
import numpy as np

# degrees round the head from the nose -> height of the hairline above the eyes (metres)
HAIRLINE = ((0, 0.071), (20, 0.069), (40, 0.060), (55, 0.043), (64, 0.034), (70, 0.008), (76, 0.003),
            (82, 0.034), (96, 0.040), (110, 0.024), (126, -0.020), (146, -0.044), (180, -0.052))
SHELLS = ((0.0010, 0.30), (0.0022, 0.46), (0.0034, 0.62))  # height above skin, how sparse
HAIR_SRGB = np.array((0.075, 0.055, 0.045), np.float32)


def landmarks(body):
    """Call before the helper geometry is removed: where the eyes sit."""
    group = body.vertex_groups["joint-l-eye"].index
    points = [v.co for v in body.data.vertices if any(g.group == group for g in v.groups)]
    centre = sum(points[1:], points[0].copy()) / len(points)
    return {"eye_y": centre.y, "eye_z": centre.z}


def weight(x, y, z, marks):
    """1 where hair grows, 0 on bare skin, soft along the hairline. Works on numpy arrays."""
    angle = np.degrees(np.arctan2(np.abs(x), -(y - (marks["eye_y"] + 0.075))))
    line = np.interp(angle, [a for a, _ in HAIRLINE], [h for _, h in HAIRLINE])
    t = np.clip((z - marks["eye_z"] - line + 0.006) / 0.012, 0.0, 1.0)
    return t * t * (3 - 2 * t) * (np.abs(x) < 0.14)


def speckle(size, seed):
    """Fine grain, 0..1, evenly spread: one value per hair-sized dot."""
    rng = np.random.default_rng(seed)
    a = rng.random((size, size), np.float32)
    a = a * 0.5 + (np.roll(a, 1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 0) + np.roll(a, -1, 1)) * 0.125
    order = np.argsort(a, axis=None)
    out = np.empty(a.size, np.float32)
    out[order] = np.linspace(0.0, 1.0, a.size, dtype=np.float32)
    return out.reshape(a.shape)


def triangles(mesh, near):
    """Corner positions and texture coordinates of every triangle that carries hair."""
    mesh.calc_loop_triangles()
    uv = mesh.uv_layers.active.data
    for tri in mesh.loop_triangles:
        if any(v in near for v in tri.vertices):
            yield (np.array([mesh.vertices[v].co for v in tri.vertices], np.float64),
                   np.array([uv[i].uv for i in tri.loops], np.float64))


def hair_mask(mesh, near, marks, width, height):
    """The hair weight painted into texture space (row 0 is the bottom, as Blender stores it)."""
    mask = np.zeros((height, width), np.float32)
    for points, coords in triangles(mesh, near):
        p = coords * (width, height) - 0.5
        lo = np.maximum(np.floor(p.min(0) - 2).astype(int), 0)
        hi = np.minimum(np.ceil(p.max(0) + 2).astype(int), (width - 1, height - 1))
        if (hi < lo).any():
            continue
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        e1, e2 = p[1] - p[0], p[2] - p[0]
        area = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(area) < 1e-9:
            continue
        dx, dy = xs - p[0, 0], ys - p[0, 1]
        b1 = (dx * e2[1] - dy * e2[0]) / area
        b2 = (e1[0] * dy - e1[1] * dx) / area
        b0 = 1 - b1 - b2
        slack = -1.5 / max(math.sqrt(abs(area)), 1.0)  # bleed over seams by about a pixel
        inside = (b0 > slack) & (b1 > slack) & (b2 > slack)
        if not inside.any():
            continue
        world = (b0[..., None] * points[0] + b1[..., None] * points[1] + b2[..., None] * points[2])
        w = weight(world[..., 0], world[..., 1], world[..., 2], marks).astype(np.float32)
        region = mask[lo[1]: hi[1] + 1, lo[0]: hi[0] + 1]
        np.maximum(region, np.where(inside, w, 0.0), out=region)
    return mask


def skin_image(material):
    """The texture feeding the skin's colour, if the material has one."""
    shader = next((n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if shader is None:
        return None
    waiting = [link.from_node for link in shader.inputs["Base Color"].links]
    while waiting:
        node = waiting.pop(0)
        if node.type == "TEX_IMAGE" and node.image:
            return node.image
        waiting.extend(link.from_node for socket in node.inputs for link in socket.links)
    return None


def paint_scalp(body, near, marks):
    material = body.data.materials[0] if body.data.materials else None
    image = skin_image(material) if material and material.node_tree else None
    if image is None:
        print("HAIR no skin texture to paint")
        return
    width, height = image.size
    pixels = np.empty(width * height * 4, np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(height, width, 4)
    mask = hair_mask(body.data, near, marks, width, height)
    ys, xs = np.nonzero(mask > 0.001)
    rng = np.random.default_rng(5)
    grain = speckle(max(width, height), 8)[ys, xs]
    strength = mask[ys, xs] * (0.62 + 0.36 * grain)
    colour = HAIR_SRGB[None, :] * (0.55 + rng.random(len(ys), np.float32)[:, None] * 0.9)
    pixels[ys, xs, :3] = pixels[ys, xs, :3] * (1 - strength[:, None]) + colour * strength[:, None]
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    print(f"HAIR painted {len(ys)} scalp pixels on {image.name} ({width}x{height})")


def stubble_image(body, near, marks, size=2048):
    mask = hair_mask(body.data, near, marks, size, size)
    grain = speckle(size, 21)
    shade = speckle(size, 34)
    pixels = np.zeros((size, size, 4), np.float32)
    pixels[..., :3] = HAIR_SRGB[None, None, :] * (0.5 + shade[..., None])
    pixels[..., 3] = grain * mask
    image = bpy.data.images.new("stubble", size, size, alpha=True)
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    return image


def shell_material(label, image, cutoff):
    material = bpy.data.materials.new(label)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    # "alpha greater than cutoff", written as math nodes, exports to glTF as a cut-out material
    compare = nodes.new("ShaderNodeMath")
    compare.operation = "GREATER_THAN"
    compare.inputs[1].default_value = cutoff
    links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    links.new(texture.outputs["Alpha"], compare.inputs[0])
    links.new(compare.outputs[0], shader.inputs["Alpha"])
    shader.inputs["Roughness"].default_value = 0.75
    shader.inputs["Specular IOR Level"].default_value = 0.2
    return material


def crop(body, marks):
    """Adds the haircut. Returns the new "Hair" object (bound to the same skeleton)."""
    mesh = body.data
    ears = body.vertex_groups.get("ears")
    ear_vertices = set()
    if ears:
        ear_vertices = {v.index for v in mesh.vertices if any(g.group == ears.index and g.weight > 0.5 for g in v.groups)}
    co = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    w = weight(co[:, 0], co[:, 1], co[:, 2], marks)
    w[list(ear_vertices)] = 0.0
    near = set(np.nonzero(w > 0.02)[0].tolist())
    if len(near) < 100:
        raise RuntimeError(f"hairline found only {len(near)} scalp vertices")
    stubble = stubble_image(body, near, marks)
    shells = []
    for number, (lift, cutoff) in enumerate(SHELLS, 1):
        obj = body.copy()
        obj.data = mesh.copy()
        bpy.context.scene.collection.objects.link(obj)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        bm.normal_update()
        for vertex in bm.verts:
            vertex.co += vertex.normal * lift * float(min(w[vertex.index] * 1.5, 1.0))
        # Keep every face the hairline touches; the texture's transparency draws the soft edge.
        doomed = [f for f in bm.faces if not any(v.index in near for v in f.verts)]
        bmesh.ops.delete(bm, geom=doomed, context="FACES")
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.materials.clear()
        obj.data.materials.append(shell_material(f"hair_{number}", stubble, cutoff))
        for polygon in obj.data.polygons:
            polygon.material_index = 0
        shells.append(obj)
    paint_scalp(body, near, marks)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in shells:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = shells[0]
    bpy.ops.object.join()
    shells[0].name = "Hair"
    print(f"HAIR {len(near)} scalp vertices, {len(shells[0].data.polygons)} stubble faces")
    return shells[0]
