"""Models the yard props in Blender and exports one .glb file per prop.

    python -I tools/assets/props.py <out dir>

Sizes are in metres (Blender: Z up, -Y is the front). Every face gets box-projected
texture coordinates in metres, so the game can show each surface at its true scale.
Material slot names ("paint", "wood", "brick"...) are what the game matches on.
"""
import math
import os
import random
import sys

import bpy  # must come first: it provides bmesh
import bmesh
from mathutils import Matrix, Vector

OUT = os.path.abspath(sys.argv[-1])
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
PREVIEW_COLOURS = {
    "paint": (0.12, 0.22, 0.3), "wood": (0.25, 0.16, 0.09), "brick": (0.3, 0.1, 0.07),
    "concrete": (0.35, 0.34, 0.32), "cladding": (0.3, 0.33, 0.35), "shutter": (0.1, 0.09, 0.08),
    "rusty": (0.25, 0.09, 0.04), "rust": (0.2, 0.08, 0.04), "steel": (0.35, 0.36, 0.37),
    "dark": (0.03, 0.03, 0.035), "rubber": (0.012, 0.012, 0.012), "glass": (0.02, 0.03, 0.04),
    "glass_lit": (0.9, 0.6, 0.25), "lamp": (1.0, 0.8, 0.5), "yellow": (0.7, 0.45, 0.02),
    "grass": (0.07, 0.12, 0.02), "far": (0.05, 0.055, 0.065), "grit": (0.13, 0.12, 0.1),
    "town_cream": (0.5, 0.43, 0.3), "town_ochre": (0.42, 0.22, 0.1), "town_grey": (0.26, 0.26, 0.28),
    "town_blue": (0.16, 0.24, 0.3), "town_brick": (0.28, 0.11, 0.08), "town_trim": (0.34, 0.32, 0.29),
    "town_glass": (0.02, 0.025, 0.035), "lamp_cold": (0.8, 0.9, 1.0),
    "glass_lit_cool": (0.5, 0.65, 0.9), "glass_lit_dim": (0.6, 0.3, 0.12),
}
for _wall in ("town_cream", "town_ochre", "town_grey", "town_blue", "town_brick"):  # the same walls for the night skyline, darker
    PREVIEW_COLOURS[_wall + "_n"] = tuple(c * 0.4 for c in PREVIEW_COLOURS[_wall])


def move(x=0.0, y=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0):
    """Placement matrix: position plus rotation in degrees."""
    rotation = (Matrix.Rotation(math.radians(rz), 4, "Z") @ Matrix.Rotation(math.radians(ry), 4, "Y")
                @ Matrix.Rotation(math.radians(rx), 4, "X"))
    return Matrix.Translation((x, y, z)) @ rotation


class Prop:
    def __init__(self, name, seed=1):
        self.name = name
        self.rng = random.Random(seed)
        self.verts, self.faces, self.uvs, self.slots, self.names, self.smooth = [], [], [], [], [], []

    def slot(self, material):
        if material not in self.names:
            self.names.append(material)
        return self.names.index(material)

    def add(self, bm, material, matrix=Matrix(), grain=None, shift=False, smooth=True):
        """Copies a bmesh into the prop. grain: axis along which wood grain should run."""
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.normal_update()
        bm.verts.index_update()
        index = self.slot(material)
        base = len(self.verts)
        local = [v.co.copy() for v in bm.verts]
        self.verts.extend(matrix @ c for c in local)
        ox, oy = (self.rng.random() * 3, self.rng.random() * 3) if shift else (0.0, 0.0)
        for face in bm.faces:
            n = face.normal
            axis = max(range(3), key=lambda i: abs(n[i]))
            u, v = {0: (1, 2), 1: (0, 2), 2: (0, 1)}[axis]
            if grain == v:
                u, v = v, u
            ids = [vert.index for vert in face.verts]
            self.faces.append([base + i for i in ids])
            self.uvs.append([(local[i][u] + ox, local[i][v] + oy) for i in ids])
            self.slots.append(index)
            self.smooth.append(smooth)
        bm.free()

    # ------------------------------------------------------------ shapes
    def box(self, material, size, at=(0, 0, 0), bevel=0.008, rot=(0, 0, 0), wood=False, matrix=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        b = min(bevel, min(size) * 0.4)
        if b > 0.0005:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=2, affect="EDGES", profile=0.7)
        grain = max(range(3), key=lambda i: size[i]) if wood else None
        m = matrix if matrix is not None else move(*at, *rot)
        self.add(bm, material, m, grain=grain, shift=wood)

    def cylinder(self, material, radius, length, at=(0, 0, 0), rot=(0, 0, 0), segments=16, top=None, bevel=0.0):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments, radius1=radius,
                              radius2=radius if top is None else top, depth=length)
        if bevel > 0:
            rims = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6]
            bmesh.ops.bevel(bm, geom=rims, offset=bevel, segments=2, affect="EDGES", profile=0.7)
        self.add(bm, material, move(*at, *rot))

    def rod(self, material, a, b, radius, segments=8):
        a, b = Vector(a), Vector(b)
        direction = b - a
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments, radius1=radius,
                              radius2=radius, depth=direction.length)
        turn = Vector((0, 0, 1)).rotation_difference(direction.normalized()).to_matrix().to_4x4()
        self.add(bm, material, Matrix.Translation((a + b) / 2) @ turn)

    def lathe(self, material, profile, segments=32, matrix=Matrix()):
        """Spins a list of (radius, height) points around the Z axis."""
        bm = bmesh.new()
        rings = []
        for r, z in profile:
            if r < 1e-6:
                rings.append([bm.verts.new((0, 0, z))])
            else:
                rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z))
                              for a in (i * math.tau / segments for i in range(segments))])
        for lower, upper in zip(rings, rings[1:]):
            for i in range(segments):
                j = (i + 1) % segments
                quad = [lower[i % len(lower)], lower[j % len(lower)], upper[j % len(upper)], upper[i % len(upper)]]
                unique = list(dict.fromkeys(quad))
                if len(unique) >= 3:
                    bm.faces.new(unique)
        self.add(bm, material, matrix)

    def torus(self, material, big, small, matrix=Matrix(), around=32, across=10, squash=1.0):
        bm = bmesh.new()
        rings = []
        for i in range(around):
            a = i * math.tau / around
            ring = []
            for j in range(across):
                b = j * math.tau / across
                r = big + small * math.cos(b)
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), small * squash * math.sin(b))))
            rings.append(ring)
        for i in range(around):
            p, q = rings[i], rings[(i + 1) % around]
            for j in range(across):
                k = (j + 1) % across
                bm.faces.new((p[j], q[j], q[k], p[k]))
        self.add(bm, material, matrix)

    def extrude(self, material, outline, length, matrix=Matrix(), bevel=0.012):
        """A closed (y, z) outline stretched along X, centred."""
        bm = bmesh.new()
        ends = [[bm.verts.new((x, y, z)) for y, z in outline] for x in (-length / 2, length / 2)]
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((ends[0][i], ends[0][j], ends[1][j], ends[1][i]))
        bm.faces.new(list(reversed(ends[0])))
        bm.faces.new(ends[1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.7)
        self.add(bm, material, matrix)

    def sheet(self, material, profile, place, outward, spans):
        """A corrugated sheet. profile: (along, depth) points; place(along, depth, h) -> point;
        spans(a0, a1) -> list of (h0, h1) pieces to build between two profile points."""
        bm = bmesh.new()
        made = {}

        def vert(a, d, h):
            key = (round(a, 4), round(d, 4), round(h, 4))
            if key not in made:
                made[key] = bm.verts.new(place(a, d, h))
            return made[key]

        for (a0, d0), (a1, d1) in zip(profile, profile[1:]):
            for h0, h1 in spans(a0, a1):
                face = bm.faces.new((vert(a0, d0, h0), vert(a1, d1, h0), vert(a1, d1, h1), vert(a0, d0, h1)))
                face.normal_update()
                if face.normal.dot(outward) < 0:
                    face.normal_flip()
        self.add(bm, material, smooth=False)

    def quad(self, material, corners):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(c) for c in corners])
        self.add(bm, material, smooth=False)

    # ------------------------------------------------------------ export
    def save(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for label in self.names:
            material = bpy.data.materials.get(label)
            if material is None:
                material = bpy.data.materials.new(label)
                material.use_nodes = True
                material.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (
                    *PREVIEW_COLOURS[label], 1)
            mesh.materials.append(material)
        uv = mesh.uv_layers.new(name="UVMap")
        for polygon, coords, slot, smooth in zip(mesh.polygons, self.uvs, self.slots, self.smooth):
            polygon.material_index = slot
            polygon.use_smooth = smooth
            for loop, coord in zip(polygon.loop_indices, coords):
                uv.data[loop].uv = coord
        mesh.set_sharp_from_angle(angle=math.radians(42))
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        path = os.path.join(OUT, self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_tangents=True)
        triangles = sum(len(p.vertices) - 2 for p in mesh.polygons)
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
        print(f"PROP {self.name}: {triangles} triangles, materials {self.names}")


def corrugation(start, end, depth, period=0.28):
    """Trapezoid wave from start to end, as (along, depth) points."""
    points = [(start, 0.0)]
    a = start
    while a < end - 1e-6:
        for step, d in ((0.32, 0.0), (0.18, -depth), (0.32, -depth), (0.18, 0.0)):
            a = min(a + period * step, end)
            points.append((a, d))
            if a >= end:
                break
    return points


# ---------------------------------------------------------------- the props
def container():
    p = Prop("container", 3)
    length, width, height = 6.06, 2.44, 2.59
    hl, hw = length / 2, width / 2
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("paint", (0.15, 0.12, height - 0.2), (sx * (hl - 0.075), sy * (hw - 0.06), height / 2), 0.012)
            for z in (0.06, height - 0.06):
                p.box("paint", (0.18, 0.165, 0.12), (sx * (hl - 0.085), sy * (hw - 0.078), z), 0.015)
                p.box("dark", (0.09, 0.004, 0.045), (sx * (hl - 0.085), sy * (hw + 0.005), z), 0.001)
    for sy in (-1, 1):
        p.box("paint", (length - 0.34, 0.1, 0.16), (0, sy * (hw - 0.05), 0.09), 0.012)
        p.box("paint", (length - 0.34, 0.07, 0.1), (0, sy * (hw - 0.04), height - 0.06), 0.01)
        for x in (-1.0, 1.0):  # fork pockets
            p.box("dark", (0.36, 0.006, 0.07), (x, sy * (hw + 0.001), 0.085), 0.002)
        p.sheet("paint", corrugation(-hl + 0.15, hl - 0.15, 0.036),
                lambda a, d, h, sy=sy: Vector((a, sy * (hw - 0.025 + d), h)), Y * sy,
                lambda a0, a1: [(0.16, height - 0.1)])
    for sx in (-1, 1):
        p.box("paint", (0.1, width - 0.3, 0.16), (sx * (hl - 0.05), 0, 0.09), 0.012)
        p.box("paint", (0.09, width - 0.3, 0.11), (sx * (hl - 0.05), 0, height - 0.065), 0.01)
    p.sheet("paint", corrugation(-hw + 0.12, hw - 0.12, 0.034),
            lambda a, d, h: Vector((-(hl - 0.03 + d), a, h)), -X, lambda a0, a1: [(0.16, height - 0.1)])
    p.sheet("paint", corrugation(-hl + 0.15, hl - 0.15, 0.02, 0.24),
            lambda a, d, h: Vector((a, h, height - 0.035 + d)), Z, lambda a0, a1: [(-hw + 0.07, hw - 0.07)])
    for side in (-1, 1):  # the two doors
        leaf = (width - 0.3) / 2
        y = side * leaf / 2
        p.box("paint", (0.035, leaf - 0.015, height - 0.28), (hl - 0.065, y, height / 2 + 0.02), 0.006)
        for z in (0.45, 0.95, 1.45, 1.95):
            p.box("paint", (0.03, leaf - 0.12, 0.2), (hl - 0.045, y, z), 0.012)
        for offset in (0.2, 0.74):
            ry = side * offset
            p.rod("steel", (hl - 0.012, ry, 0.1), (hl - 0.012, ry, height - 0.1), 0.019)
            for z in (0.12, 0.62, 1.7, height - 0.12):
                p.box("steel", (0.045, 0.085, 0.05), (hl - 0.025, ry, z), 0.006)
            p.box("steel", (0.02, 0.36, 0.035), (hl + 0.012, ry - side * 0.15, 1.12 + offset * 0.1), 0.006)
        for z in (0.35, 0.95, 1.65, 2.25):
            p.box("steel", (0.04, 0.05, 0.13), (hl - 0.04, side * (hw - 0.13), z), 0.008)
    p.box("wood", (length - 0.2, width - 0.16, 0.05), (0, 0, 0.14), 0.004, wood=True)
    p.save()


def drum():
    p = Prop("drum", 4)
    profile = [(0.0, 0.0), (0.27, 0.0), (0.292, 0.012), (0.293, 0.028), (0.283, 0.04), (0.283, 0.275),
               (0.297, 0.29), (0.299, 0.3), (0.297, 0.31), (0.283, 0.325), (0.283, 0.565), (0.297, 0.58),
               (0.299, 0.59), (0.297, 0.6), (0.283, 0.615), (0.283, 0.84), (0.293, 0.852), (0.292, 0.87),
               (0.282, 0.88), (0.272, 0.868), (0.27, 0.852), (0.0, 0.855)]
    p.lathe("paint", profile, 40)
    p.cylinder("steel", 0.034, 0.018, (0.17, 0.05, 0.863), segments=14, bevel=0.003)
    p.cylinder("steel", 0.022, 0.014, (-0.16, -0.08, 0.862), segments=12, bevel=0.002)
    p.save()


def pallet():
    p = Prop("pallet", 5)
    jitter = lambda s: p.rng.uniform(-s, s)
    for y, w in ((-0.328, 0.144), (-0.164, 0.1), (0.0, 0.144), (0.164, 0.1), (0.328, 0.144)):
        p.box("wood", (1.2 - abs(jitter(0.008)), w, 0.022), (jitter(0.004), y + jitter(0.004), 0.133), 0.003,
              (0, 0, jitter(0.35)), wood=True)
    for x in (-0.527, 0.0, 0.527):
        p.box("wood", (0.145, 0.8, 0.022), (x, 0, 0.111), 0.003, wood=True)
        for y in (-0.35, 0.0, 0.35):
            p.box("wood", (0.145, 0.1, 0.078), (x + jitter(0.003), y, 0.061), 0.005, wood=True)
    for y in (-0.35, 0.0, 0.35):
        p.box("wood", (1.2, 0.1, 0.022), (0, y, 0.011), 0.003, wood=True)
    for x in (-0.527, 0.0, 0.527):
        for y in (-0.33, 0.0, 0.33):
            for dx in (-0.03, 0.03):
                p.cylinder("rust", 0.0045, 0.002, (x + dx, y, 0.145), segments=8)
    p.save()


def crate():
    p = Prop("crate", 6)
    w, h = 1.0, 0.9
    p.box("wood", (w - 0.09, w - 0.09, h - 0.09), (0, 0, h / 2), 0.004, wood=True)
    for turn in (0, 90, 180, 270):
        face = Matrix.Rotation(math.radians(turn), 4, "Z")
        y = -w / 2 + 0.032
        for i in range(5):
            z = 0.11 + i * (h - 0.22) / 4
            p.box("wood", (w - 0.1, 0.022, (h - 0.2) / 5 - 0.008), matrix=face @ move(0, y + 0.012, z), bevel=0.003, wood=True)
        for z in (0.045, h - 0.045):
            p.box("wood", (w - 0.01, 0.028, 0.09), matrix=face @ move(0, y - 0.012, z), bevel=0.004, wood=True)
        for x in (-w / 2 + 0.06, w / 2 - 0.06):
            p.box("wood", (0.09, 0.028, h - 0.18), matrix=face @ move(x, y - 0.012, h / 2), bevel=0.004, wood=True)
        angle = math.degrees(math.atan2(h - 0.2, w - 0.22))
        p.box("wood", (math.hypot(w - 0.24, h - 0.22), 0.022, 0.08),
              matrix=face @ move(0, y - 0.008, h / 2, ry=-angle), bevel=0.003, wood=True)
        for x in (-w / 2 + 0.06, w / 2 - 0.06):
            for z in (0.045, h - 0.045):
                p.cylinder("rust", 0.007, 0.004, tuple(face @ Vector((x, y - 0.027, z))), (90, 0, turn), 8)
    for i in range(6):
        p.box("wood", (w - 0.02, w / 6 - 0.008, 0.024), (0, -w / 2 + (i + 0.5) * w / 6, h - 0.004), 0.003, wood=True)
    p.save()


def barrier():
    p = Prop("barrier", 7)
    outline = [(-0.3, 0.0), (-0.3, 0.09), (-0.17, 0.24), (-0.095, 0.82), (0.095, 0.82), (0.17, 0.24),
               (0.3, 0.09), (0.3, 0.0)]
    p.extrude("concrete", outline, 1.96, bevel=0.016)
    for x in (-0.55, 0.55):
        p.box("dark", (0.3, 0.61, 0.045), (x, 0, 0.03), 0.01)
        p.torus("rust", 0.05, 0.008, move(x, 0, 0.82, rx=90), 16, 6)
    p.save()


def lamp_post():
    p = Prop("lamp_post", 8)
    p.cylinder("steel", 0.17, 0.03, (0, 0, 0.015), segments=20, bevel=0.006)
    for a in range(4):
        p.cylinder("rust", 0.016, 0.04, (0.12 * math.cos(a * 1.571 + 0.78), 0.12 * math.sin(a * 1.571 + 0.78), 0.04), segments=8)
    p.cylinder("steel", 0.085, 4.9, (0, 0, 2.47), segments=16, top=0.052)
    p.box("dark", (0.012, 0.09, 0.3), (0.082, 0, 0.8), 0.004)
    path = [(0, 0, 4.9), (0.03, 0, 5.05), (0.14, 0, 5.14), (0.45, 0, 5.17), (0.75, 0, 5.16)]
    for a, b in zip(path, path[1:]):
        p.rod("steel", a, b, 0.038, 12)
    p.box("dark", (0.5, 0.24, 0.12), (0.95, 0, 5.15), 0.04, (0, 4, 0))
    p.box("lamp", (0.34, 0.16, 0.03), (0.97, 0, 5.082), 0.012, (0, 4, 0))
    p.save()


def wall():
    p = Prop("wall", 9)
    p.box("brick", (4.0, 0.24, 2.3), (0, 0, 1.25), 0.004)
    p.box("concrete", (4.0, 0.34, 0.22), (0, 0, 0.11), 0.02)
    for x in (-1.0, 1.0):
        p.box("concrete", (1.99, 0.34, 0.09), (x, 0, 2.445), 0.02)
    p.box("brick", (0.46, 0.46, 2.52), (2.0, 0, 1.26), 0.01)
    p.box("concrete", (0.56, 0.56, 0.12), (2.0, 0, 2.58), 0.025)
    for x in (-1.9, 0.0, 1.9):
        p.rod("rust", (x, 0, 2.48), (x, -0.12, 2.82), 0.012, 6)
    for i in range(15):  # coiled wire along the top
        x = -1.82 + i * 0.26
        p.torus("steel", 0.15, 0.0075, move(x, -0.05, 2.7, ry=90 + p.rng.uniform(-14, 14), rz=p.rng.uniform(-16, 16)), 18, 5)
    p.save()


def gate():
    p = Prop("gate", 10)
    for side in (-1, 1):
        centre = side * 1.5
        for z in (0.2, 1.1, 2.15):
            p.box("dark", (2.94, 0.06, 0.07), (centre, 0, z), 0.01)
        for x in (centre - 1.45, centre + 1.45):
            p.box("dark", (0.08, 0.08, 2.25), (x, 0, 1.2), 0.012)
        for i in range(1, 22):
            x = centre - 1.45 + i * 2.9 / 22
            p.rod("dark", (x, 0, 0.18), (x, 0, 2.38), 0.013)
            p.cylinder("dark", 0.022, 0.09, (x, 0, 2.42), segments=8, top=0.0)
        p.rod("dark", (centre - 1.42, 0.04, 0.22), (centre + 1.42, 0.04, 2.12), 0.016)
    for x in (-3.12, 3.12):
        p.box("brick", (0.5, 0.5, 2.7), (x, 0, 1.35), 0.012)
        p.box("concrete", (0.6, 0.6, 0.13), (x, 0, 2.76), 0.025)
    p.save()


def warehouse():
    p = Prop("warehouse", 11)
    width, depth, eaves, ridge = 22.0, 9.0, 6.4, 7.7
    hw, hd = width / 2, depth / 2
    openings = [(-6.2, -1.6, 0.0, 4.4), (2.8, 3.95, 0.0, 2.35)]
    windows = [(x, x + 1.5, 4.85, 5.75) for x in (-9.9, -7.6, 0.4, 2.7, 5.0, 7.3)]
    holes = openings + windows
    profile = corrugation(-hw, hw, 0.035, 0.26)
    cuts = sorted({v for h in holes for v in h[:2]})
    refined = [profile[0]]
    for (a0, d0), (a1, d1) in zip(profile, profile[1:]):
        for c in cuts:
            if a0 + 1e-4 < c < a1 - 1e-4:
                refined.append((c, d0 + (d1 - d0) * (c - a0) / (a1 - a0)))
        refined.append((a1, d1))

    def spans(a0, a1):
        mid = (a0 + a1) / 2
        pieces = [(0.5, eaves)]
        for x0, x1, z0, z1 in holes:
            if x0 < mid < x1:
                out = []
                for lo, hi in pieces:
                    if z0 > lo:
                        out.append((lo, min(hi, z0)))
                    if z1 < hi:
                        out.append((max(lo, z1), hi))
                pieces = out
        return [(lo, hi) for lo, hi in pieces if hi - lo > 0.01]

    p.sheet("cladding", refined, lambda a, d, h: Vector((a, -hd - d - 0.035, h)), -Y, spans)
    for y, n in ((hd, Y),):
        p.quad("cladding", [(hw, y, 0.5), (-hw, y, 0.5), (-hw, y, eaves), (hw, y, eaves)])
    for sx in (-1, 1):
        p.sheet("cladding", corrugation(-hd, hd, 0.035, 0.26),
                lambda a, d, h, sx=sx: Vector((sx * (hw + d), a, h)), X * sx, lambda a0, a1: [(0.5, eaves)])
        p.quad("cladding", [(sx * hw, -sx * hd, eaves), (sx * hw, sx * hd, eaves), (sx * hw, 0, ridge)])
    # plinth, interrupted at the doors
    edges = [-hw, -6.2, -1.6, 2.8, 3.95, hw]
    for x0, x1 in zip(edges[::2], edges[1::2]):
        p.box("concrete", (x1 - x0 + 0.04, 0.22, 0.52), ((x0 + x1) / 2, -hd - 0.01, 0.26), 0.02)
    for sx in (-1, 1):
        p.box("concrete", (0.22, depth + 0.1, 0.52), (sx * hw, 0, 0.26), 0.02)
        p.box("steel", (0.16, 0.16, eaves), (sx * (hw + 0.02), -hd - 0.04, eaves / 2), 0.02)
    # roller shutter
    x0, x1, _, top = openings[0]
    mid, span = (x0 + x1) / 2, x1 - x0
    z, i = 0.07, 0
    while z < top - 0.05:
        p.box("shutter", (span, 0.035, 0.1), (mid, -hd + 0.07 + (i % 2) * 0.012, z + 0.05), 0.014)
        z += 0.102
        i += 1
    p.box("steel", (span, 0.07, 0.09), (mid, -hd + 0.05, 0.05), 0.012)
    for x in (x0 - 0.06, x1 + 0.06):
        p.box("dark", (0.13, 0.18, top), (x, -hd - 0.01, top / 2), 0.014)
    p.box("dark", (span + 0.4, 0.34, 0.46), (mid, -hd - 0.1, top + 0.21), 0.03)
    for x in (x0 - 0.35, x1 + 0.35):  # guard posts beside the door
        p.cylinder("yellow", 0.09, 1.1, (x, -hd - 0.45, 0.55), segments=16, bevel=0.02)
    # personnel door and its light
    x0, x1, _, top = openings[1]
    mid = (x0 + x1) / 2
    p.box("paint", (x1 - x0, 0.06, top), (mid, -hd + 0.05, top / 2), 0.006)
    for z in (0.65, 1.65):
        p.box("paint", (0.8, 0.03, 0.6), (mid, -hd + 0.015, z), 0.012)
    p.rod("steel", (x1 - 0.2, -hd - 0.02, 1.08), (x1 - 0.07, -hd - 0.02, 1.08), 0.014)
    for x in (x0 - 0.04, x1 + 0.04):
        p.box("dark", (0.09, 0.14, top + 0.08), (x, -hd - 0.01, top / 2 + 0.04), 0.01)
    p.box("dark", (x1 - x0 + 0.18, 0.14, 0.09), (mid, -hd - 0.01, top + 0.04), 0.01)
    p.box("concrete", (1.5, 0.5, 0.1), (mid, -hd - 0.25, 0.05), 0.02)
    p.box("dark", (0.3, 0.2, 0.14), (mid, -hd - 0.14, top + 0.5), 0.04)
    p.box("lamp", (0.2, 0.12, 0.03), (mid, -hd - 0.15, top + 0.42), 0.01)
    # windows
    for n, (x0, x1, z0, z1) in enumerate(windows):
        mid, zm = (x0 + x1) / 2, (z0 + z1) / 2
        pane = "glass_lit" if n in (3,) else "glass"
        p.box(pane, (x1 - x0, 0.02, z1 - z0), (mid, -hd + 0.03, zm), 0.002)
        for x in (x0, mid, x1):
            p.box("dark", (0.07, 0.11, z1 - z0 + 0.07), (x, -hd - 0.02, zm), 0.008)
        for z in (z0, zm, z1):
            p.box("dark", (x1 - x0 + 0.07, 0.1, 0.06), (mid, -hd - 0.018, z), 0.008)
        p.box("concrete", (x1 - x0 + 0.25, 0.2, 0.08), (mid, -hd - 0.07, z0 - 0.06), 0.015)
    # roof, gutter and pipes
    slope = math.degrees(math.atan2(ridge - eaves, hd))
    length = math.hypot(ridge - eaves, hd) + 0.45
    for side in (-1, 1):
        centre_y = side * (hd + 0.4) / 2
        centre_z = (ridge + eaves) / 2 - 0.02
        p.box("rusty", (width + 0.7, length, 0.07), (0, centre_y, centre_z), 0.012, (-side * slope, 0, 0))
    p.box("steel", (width + 0.7, 0.3, 0.09), (0, 0, ridge + 0.05), 0.03)
    p.rod("dark", (-hw - 0.3, -hd - 0.42, eaves - 0.15), (hw + 0.3, -hd - 0.42, eaves - 0.15), 0.085, 14)
    for x in (-hw + 0.4, -0.5, hw - 0.4):
        p.rod("dark", (x, -hd - 0.42, eaves - 0.18), (x, -hd - 0.14, eaves - 0.55), 0.055, 10)
        p.rod("dark", (x, -hd - 0.14, eaves - 0.55), (x, -hd - 0.14, 0.35), 0.055, 10)
        for z in (1.2, 3.2, 5.0):
            p.box("steel", (0.17, 0.09, 0.04), (x, -hd - 0.1, z), 0.008)
    # conduit, junction box and vent
    p.rod("steel", (4.3, -hd - 0.09, 2.9), (10.4, -hd - 0.09, 2.9), 0.018)
    p.rod("steel", (4.3, -hd - 0.09, 2.9), (4.3, -hd - 0.09, 1.5), 0.018)
    p.box("steel", (0.45, 0.16, 0.6), (4.35, -hd - 0.12, 1.45), 0.025)
    p.box("dark", (0.9, 0.1, 0.55), (8.4, -hd - 0.08, 3.65), 0.02)
    for i in range(5):
        p.box("steel", (0.8, 0.05, 0.04), (8.4, -hd - 0.15, 3.47 + i * 0.09), 0.008, (35, 0, 0))
    p.save()


def tyre():
    p = Prop("tyre", 12)
    p.torus("rubber", 0.3, 0.115, move(0, 0, 0.105), 48, 16, squash=0.9)
    for i in range(36):
        a = i * 10.0
        r = math.radians(a)
        p.box("rubber", (0.028, 0.045, 0.15), (0.412 * math.cos(r), 0.412 * math.sin(r), 0.105), 0.008, (0, 0, a))
    for z in (0.2, 0.012):
        p.torus("rubber", 0.215, 0.012, move(0, 0, z), 40, 8)
    p.save()


def pipes():
    p = Prop("pipes", 13)
    r, length = 0.16, 3.2
    ring = [(r - 0.018, -length / 2), (r, -length / 2), (r, length / 2), (r - 0.018, length / 2), (r - 0.018, -length / 2)]
    for row, count in enumerate((4, 3, 2)):
        for i in range(count):
            y = (i - (count - 1) / 2) * (2 * r + 0.008)
            z = 0.08 + r + row * r * 1.75
            p.lathe("rust", ring, 24, move(p.rng.uniform(-0.12, 0.12), y, z, ry=90))
    for x in (-1.1, 1.1):
        p.box("wood", (0.12, 1.55, 0.08), (x, 0, 0.04), 0.008, wood=True)
        for y in (-0.72, 0.72):
            p.box("wood", (0.12, 0.1, 0.14), (x, y, 0.14), 0.008, wood=True)
    p.save()


def spool():
    p = Prop("spool", 14)
    r = 0.72
    for y in (-0.39, 0.39):
        p.cylinder("wood", r, 0.085, (0, y, r), (90, 0, 0), 40, bevel=0.012)
        outer = y + math.copysign(0.047, y)
        p.cylinder("rust", 0.14, 0.012, (0, outer, r), (90, 0, 0), 24, bevel=0.003)
        for i in range(8):
            a = i * math.tau / 8
            p.cylinder("rust", 0.018, 0.016, (0.52 * math.cos(a), outer, r + 0.52 * math.sin(a)), (90, 0, 0), 8)
    p.cylinder("wood", 0.32, 0.7, (0, 0, r), (90, 0, 0), 28)
    for i in range(9):
        p.torus("dark", 0.335 + 0.004 * (i % 2), 0.018, move(0, -0.26 + i * 0.04, r, rx=90), 36, 8)
    p.save()


def skip():
    p = Prop("skip", 15)
    bottom, top, low, high = (1.1, 0.74), (1.62, 0.86), 0.14, 1.34

    def corner(i, level, shrink=0.0):
        sx, sy = ((-1, -1), (1, -1), (1, 1), (-1, 1))[i]
        half, z = (bottom, low) if level == 0 else (top, high)
        return Vector((sx * (half[0] - shrink), sy * (half[1] - shrink), z + (shrink if level == 0 else 0)))

    for i in range(4):
        j = (i + 1) % 4
        p.quad("paint", [corner(i, 0), corner(j, 0), corner(j, 1), corner(i, 1)])
        p.quad("paint", [corner(j, 0, 0.05), corner(i, 0, 0.05), corner(i, 1, 0.05), corner(j, 1, 0.05)])
        p.rod("paint", corner(i, 1), corner(j, 1), 0.05, 10)
        p.rod("paint", corner(i, 0), corner(i, 1), 0.035, 8)
        for t in (0.33, 0.67):
            a = corner(i, 0).lerp(corner(j, 0), t)
            b = corner(i, 1).lerp(corner(j, 1), t)
            p.rod("paint", a, b, 0.032, 8)
    p.quad("paint", [corner(0, 0), corner(3, 0), corner(2, 0), corner(1, 0)])
    p.quad("rust", [corner(0, 0, 0.05), corner(1, 0, 0.05), corner(2, 0, 0.05), corner(3, 0, 0.05)])
    for x in (-0.8, 0.8):
        p.box("dark", (0.16, 1.4, 0.14), (x, 0, 0.07), 0.016)
    for sx in (-1, 1):
        p.cylinder("steel", 0.04, 0.24, (sx * 1.5, 0, 0.98), (0, 90, 0), 12, bevel=0.008)
    for i in range(14):  # scrap inside
        p.box("wood" if i % 3 else "rust", (p.rng.uniform(0.4, 1.3), p.rng.uniform(0.08, 0.16), 0.03),
              (p.rng.uniform(-0.6, 0.6), p.rng.uniform(-0.4, 0.4), p.rng.uniform(0.55, 0.9)), 0.004,
              (p.rng.uniform(-25, 25), p.rng.uniform(-30, 30), p.rng.uniform(0, 180)), wood=True)
    p.save()


def bollard():
    p = Prop("bollard", 16)
    p.cylinder("dark", 0.12, 0.025, (0, 0, 0.012), segments=18, bevel=0.005)
    p.lathe("yellow", [(0.075, 0.02), (0.075, 0.62)], 20)
    p.lathe("dark", [(0.075, 0.62), (0.075, 0.76)], 20)
    p.lathe("yellow", [(0.075, 0.76), (0.075, 0.9), (0.065, 0.935), (0.04, 0.955), (0.0, 0.962)], 20)
    p.save()


def pole():
    p = Prop("pole", 17)
    p.cylinder("wood", 0.15, 9.0, (0, 0, 4.5), segments=14, top=0.095)
    for z, w in ((8.75, 1.7), (8.25, 1.3)):
        p.box("wood", (w, 0.1, 0.1), (0, -0.1, z), 0.012, wood=True)
        for x in (-w / 2 + 0.08, -w / 4, w / 4, w / 2 - 0.08):
            p.cylinder("steel", 0.012, 0.09, (x, -0.1, z + 0.09), segments=8)
            p.cylinder("glass", 0.035, 0.07, (x, -0.1, z + 0.14), segments=10, bevel=0.012)
    p.rod("steel", (-0.5, -0.1, 8.7), (0.0, -0.12, 8.1), 0.012)
    p.rod("steel", (0.5, -0.1, 8.7), (0.0, -0.12, 8.1), 0.012)
    p.cylinder("steel", 0.24, 0.75, (0.3, 0, 7.2), segments=18, bevel=0.04)
    p.save()


def mast():
    """A floodlight mast, 11 m: tapered steel pole, ladder, a platform and six lamps looking along +X."""
    p = Prop("mast", 21)
    p.box("concrete", (0.9, 0.9, 0.22), (0, 0, 0.11), 0.02)
    p.cylinder("steel", 0.36, 0.035, (0, 0, 0.24), segments=8, bevel=0.008)
    for a in range(8):
        ang = a * math.tau / 8 + math.pi / 8
        p.cylinder("rust", 0.022, 0.05, (0.3 * math.cos(ang), 0.3 * math.sin(ang), 0.285), segments=6)
    p.cylinder("steel", 0.175, 10.5, (0, 0, 5.52), segments=8, top=0.088)
    p.box("dark", (0.012, 0.16, 0.42), (0.172, 0, 1.0), 0.004)  # inspection hatch
    # ladder on the back (-X), standing off from the tapering pole
    for y in (-0.16, 0.16):
        p.box("steel", (0.035, 0.035, 8.6), (-0.3, y, 5.1), 0.004)
    for i in range(29):
        p.box("steel", (0.03, 0.34, 0.025), (-0.3, 0.0, 1.0 + i * 0.28), 0.003)
    for z in (1.3, 3.3, 5.3, 7.3, 9.1):
        r = 0.175 - (0.175 - 0.088) * (z - 0.27) / 10.5
        p.box("steel", (0.3 - r, 0.05, 0.05), (-(0.3 + r) / 2, 0.16, z), 0.004)
        p.box("steel", (0.3 - r, 0.05, 0.05), (-(0.3 + r) / 2, -0.16, z), 0.004)
    # platform and rail
    p.box("steel", (1.5, 1.9, 0.05), (0.2, 0, 10.62), 0.01)
    p.box("dark", (1.46, 1.86, 0.02), (0.2, 0, 10.6), 0.004)
    for x, y in ((0.93, -0.92), (0.93, 0.92), (-0.53, -0.92), (-0.53, 0.92)):
        p.box("steel", (0.04, 0.04, 1.0), (x, y, 11.1), 0.004)
    for z in (11.1, 11.6):
        p.box("steel", (0.035, 1.84, 0.035), (0.93, 0, z), 0.003)
        p.box("steel", (0.035, 1.84, 0.035), (-0.53, 0, z), 0.003)
        for x in (0.93, -0.53):
            pass
    for y in (-0.92, 0.92):
        for z in (11.1, 11.6):
            p.box("steel", (1.46, 0.035, 0.035), (0.2, y, z), 0.003)
    # lamp frame on the front of the pole top, three across, two high
    p.box("steel", (0.08, 2.0, 0.07), (0.4, 0, 11.0), 0.006)
    p.box("steel", (0.08, 2.0, 0.07), (0.4, 0, 11.95), 0.006)
    for y in (-0.95, 0.0, 0.95):
        p.box("steel", (0.07, 0.07, 1.0), (0.4, y, 11.48), 0.006)
    for row, z in enumerate((11.3, 11.78)):
        for y in (-0.62, 0.0, 0.62):
            housing = move(0.62, y, z, 0, 18, 0)
            p.box("steel", (0.3, 0.52, 0.34), matrix=housing, bevel=0.035)
            p.box("dark", (0.04, 0.5, 0.32), matrix=housing @ move(0.16, 0, 0), bevel=0.01)
            p.box("lamp_cold", (0.012, 0.42, 0.25), matrix=housing @ move(0.182, 0, 0), bevel=0.004)
            p.box("steel", (0.08, 0.54, 0.04), matrix=housing @ move(0.2, 0, 0.19), bevel=0.006)  # visor
            p.rod("steel", (0.4, y, z), (0.52, y, z), 0.025)
    p.save()


def hut():
    """A guard cabin: a steel box on a concrete plinth, door and window on the +X side, air conditioner on -Y."""
    p = Prop("hut", 22)
    d, w, h, base = 2.5, 3.0, 2.45, 0.2
    p.box("concrete", (d + 0.5, w + 0.5, base), (0, 0, base / 2), 0.012)
    p.box("paint", (d, w, h), (0, 0, base + h / 2), 0.02)
    for y in (-1.2, -0.4, 0.4, 1.2):  # panel seams
        p.box("paint", (d + 0.03, 0.035, h - 0.1), (0, y, base + h / 2), 0.005)
    for z in (base + 0.12, base + h - 0.1):
        p.box("paint", (d + 0.05, w + 0.05, 0.12), (0, 0, z), 0.01)
    # roof: slight overhang and a drip edge
    p.box("steel", (d + 0.5, w + 0.5, 0.09), (0, 0, base + h + 0.045), 0.015)
    p.box("dark", (d + 0.52, w + 0.52, 0.025), (0, 0, base + h + 0.01), 0.004)
    p.box("steel", (0.5, 0.6, 0.18), (-0.6, 0.7, base + h + 0.18), 0.02)  # roof vent
    p.box("dark", (0.42, 0.52, 0.02), (-0.6, 0.7, base + h + 0.28), 0.004)
    front = d / 2
    # door
    p.box("steel", (0.07, 1.1, 2.2), (front + 0.01, -0.75, base + 1.15), 0.01)
    p.box("paint", (0.05, 0.96, 2.06), (front + 0.045, -0.75, base + 1.15), 0.01)
    p.box("glass", (0.02, 0.5, 0.55), (front + 0.075, -0.75, base + 1.55), 0.005)
    p.box("steel", (0.035, 0.28, 0.035), (front + 0.085, -0.4, base + 1.05), 0.006)  # handle
    # window with a sill
    p.box("steel", (0.08, 1.5, 1.0), (front + 0.01, 0.62, base + 1.45), 0.008)
    p.box("glass_lit", (0.03, 1.36, 0.86), (front + 0.045, 0.62, base + 1.45), 0.004)
    p.box("steel", (0.04, 0.03, 0.88), (front + 0.07, 0.62, base + 1.45), 0.003)
    for z in (1.17, 1.73):
        p.box("steel", (0.045, 1.36, 0.03), (front + 0.075, 0.62, base + z), 0.003)  # bars
    p.box("concrete", (0.16, 1.7, 0.05), (front + 0.1, 0.62, base + 0.93), 0.006)
    # step
    p.box("concrete", (0.6, 1.3, 0.2), (front + 0.45, -0.75, 0.1), 0.01)
    # lamp over the door
    p.box("dark", (0.18, 0.34, 0.1), (front + 0.17, -0.75, base + 2.3), 0.02)
    p.box("lamp", (0.14, 0.28, 0.02), (front + 0.17, -0.75, base + 2.24), 0.005)
    # air conditioner on the side
    p.box("steel", (0.28, 0.9, 0.55), (0.1, -w / 2 - 0.14, base + 1.9), 0.02)
    p.cylinder("dark", 0.2, 0.02, (0.1, -w / 2 - 0.29, base + 1.9), rot=(90, 0, 0), segments=18)
    for z in (-0.17, -0.06, 0.05, 0.16):
        p.box("dark", (0.24, 0.015, 0.02), (0.1, -w / 2 - 0.295, base + 1.9 + z), 0.002)
    p.rod("dark", (0.1, -w / 2 - 0.02, base + 1.65), (0.1, -w / 2 - 0.12, base + 1.6), 0.012)
    p.save()


def marker():
    """A police evidence marker: a yellow plastic tent, 18 cm tall, with a dark number bar on each side."""
    p = Prop("marker", 23)
    p.extrude("yellow", [(-0.095, 0.0), (0.095, 0.0), (0.03, 0.18), (-0.03, 0.18)], 0.2, bevel=0.004)
    for side in (-1, 1):
        tilt = math.degrees(math.atan2(0.065, 0.18))
        m = move(0.0, side * 0.0625, 0.09, side * tilt, 0, 0)
        p.box("dark", (0.012, 0.02, 0.07), matrix=m @ move(0.0, side * 0.0035, 0.0), bevel=0.001)
        p.box("dark", (0.04, 0.02, 0.012), matrix=m @ move(0.008, side * 0.0035, 0.03), bevel=0.001)
    p.save()


WINDOW_LIT = 0.06  # the share of windows that show a light; the night version of the skyline turns more of them on


def town_block(p, x, y, w, d, h, wall, detail):
    """One building of the town: x is its left edge, its front faces -Y."""
    rng = p.rng
    front, middle = y - d / 2, x + w / 2
    p.box(wall, (w, d, h), (middle, y, h / 2), 0.05)
    p.box("town_trim", (w + 0.3, d + 0.3, 0.2), (middle, y, h + 0.05), 0.0)
    p.box(wall, (w, 0.18, 0.6), (middle, front + 0.1, h + 0.4), 0.0)
    columns = max(1, int((w - 0.8) // 1.75))
    start = x + (w - columns * 1.75) / 2 + 0.875
    balconies = detail and rng.random() < 0.4
    for level in range(max(0, int((h - 1.4) // 2.8))):
        z = 1.9 + level * 2.8
        if detail:
            p.box("town_trim", (w + 0.1, 0.1, 0.1), (middle, front - 0.03, z - 0.95), 0.0)
        for column in range(columns):
            wx = start + column * 1.75
            if rng.random() < 0.07:
                continue
            pane = "town_glass"
            if rng.random() < WINDOW_LIT:  # at night the lit windows are not all the same: mostly warm, some cool, some dim
                pane = rng.choice(("glass_lit", "glass_lit", "glass_lit_dim", "glass_lit_cool")) if WINDOW_LIT > 0.1 else "glass_lit"
            if not detail:
                p.box(pane, (0.9, 0.05, 1.15), (wx, front - 0.02, z + 0.05), 0.0)
                continue
            p.box("town_trim", (1.06, 0.07, 1.36), (wx, front - 0.02, z + 0.05), 0.0)
            p.box(pane, (0.9, 0.04, 1.2), (wx, front - 0.06, z + 0.05), 0.0)
            p.box("town_trim", (0.05, 0.03, 1.2), (wx, front - 0.085, z + 0.05), 0.0)
            if balconies and level:
                p.box("town_trim", (1.6, 0.7, 0.1), (wx, front - 0.35, z - 0.66), 0.0)
                p.rod("dark", (wx - 0.78, front - 0.68, z + 0.3), (wx + 0.78, front - 0.68, z + 0.3), 0.025, 5)
                for i in range(7):
                    bx = wx - 0.78 + i * 0.26
                    p.rod("dark", (bx, front - 0.68, z - 0.62), (bx, front - 0.68, z + 0.3), 0.012, 4)
            elif rng.random() < 0.14:  # air conditioner under the window
                p.box("town_trim", (0.72, 0.32, 0.45), (wx + 0.12, front - 0.18, z - 0.84), 0.03)
    # on the roof: stair head, water tank on legs, aerials
    if rng.random() < 0.65:
        p.box(wall, (w * 0.4, d * 0.5, rng.uniform(1.0, 2.2)), (x + w * rng.uniform(0.28, 0.72), y, h + 0.8), 0.05)
    if detail and rng.random() < 0.7:
        tx, tz = x + w * rng.uniform(0.15, 0.85), h + rng.uniform(1.4, 2.4)
        for lx in (-0.45, 0.45):
            for ly in (-0.45, 0.45):
                p.rod("dark", (tx + lx, front + 0.9 + ly, h), (tx + lx, front + 0.9 + ly, tz), 0.05, 5)
        p.cylinder("dark", 0.7, 1.3, (tx, front + 0.9, tz + 0.65), segments=14, bevel=0.1)
    for _ in range(rng.randint(0, 2)):
        ax, top = x + rng.uniform(0.5, w - 0.5), h + rng.uniform(2.0, 4.2)
        p.rod("dark", (ax, front + 0.5, h), (ax, front + 0.5, top), 0.035, 5)
        for i in range(3):
            half = 0.5 - i * 0.12
            p.rod("dark", (ax - half, front + 0.5, top - i * 0.25), (ax + half, front + 0.5, top - i * 0.25), 0.018, 4)


def skyline(name="skyline", lit=0.06):
    global WINDOW_LIT
    WINDOW_LIT = lit
    p = Prop(name, 18)
    rng = p.rng
    night = "_n" if lit > 0.1 else ""
    walls = tuple(w + night for w in ("town_cream", "town_ochre", "town_grey", "town_blue", "town_brick", "town_cream"))
    x = -34.0
    while x < 34:  # the near row
        w, h, d = rng.uniform(5, 11), rng.uniform(4.5, 13), rng.uniform(5, 9)
        town_block(p, x, rng.uniform(-3, 3), w, d, h, rng.choice(walls), True)
        x += w + rng.uniform(0.3, 3.0)
    x = -38.0
    while x < 36:  # taller, plainer blocks behind, to give the town depth
        w, h = rng.uniform(5, 10), rng.uniform(9, 21)
        town_block(p, x, rng.uniform(15, 22), w, 6.0, h, rng.choice(walls), False)
        x += w + rng.uniform(2.0, 9.0)
    p.save()
    WINDOW_LIT = 0.06


def skyline_night():
    """The same town with a third of its windows lit (the rng is used the same way, so the buildings do not change)."""
    skyline("skyline_night", 0.34)


def crane():
    p = Prop("crane", 19)
    height, half = 32.0, 0.7
    legs = [(-half, -half), (half, -half), (half, half), (-half, half)]
    for x, y in legs:
        p.rod("far", (x, y, 0), (x, y, height), 0.09, 6)
    z, flip = 0.0, 0
    while z < height - 1.6:
        for i in range(4):
            a, b = legs[i], legs[(i + 1) % 4]
            p.rod("far", (*a, z + (1.6 if flip else 0)), (*b, z + (0 if flip else 1.6)), 0.05, 5)
            p.rod("far", (*a, z + 1.6), (*b, z + 1.6), 0.05, 5)
        z += 1.6
        flip ^= 1
    p.box("far", (1.9, 1.9, 1.3), (0, 0, height + 0.65), 0.1)
    p.rod("far", (0, 0, height + 1.3), (0, 0, height + 6.0), 0.12, 6)
    for x0, x1 in ((0.0, 24.0), (0.0, -9.0)):
        for y in (-0.4, 0.4):
            p.rod("far", (x0, y, height + 1.4), (x1, y, height + 1.4), 0.07, 5)
        p.rod("far", (x0, 0, height + 2.4), (x1, 0, height + 2.4), 0.07, 5)
        steps = int(abs(x1 - x0) / 1.4)
        for i in range(steps):
            a = x0 + (x1 - x0) * i / steps
            b = x0 + (x1 - x0) * (i + 1) / steps
            p.rod("far", (a, -0.4, height + 1.4), ((a + b) / 2, 0, height + 2.4), 0.04, 4)
            p.rod("far", ((a + b) / 2, 0, height + 2.4), (b, 0.4, height + 1.4), 0.04, 4)
        p.rod("far", (0, 0, height + 6.0), (x1 * 0.8, 0, height + 2.45), 0.04, 5)
    p.box("far", (2.6, 1.2, 1.1), (-8.2, 0, height + 0.8), 0.08)
    p.rod("far", (17.0, 0, height + 1.4), (17.0, 0, height - 9.0), 0.07, 5)
    p.box("far", (0.5, 0.5, 0.6), (17.0, 0, height - 9.2), 0.05)
    p.save()


def weed():
    p = Prop("weed", 20)
    rng = p.rng
    for _ in range(34):
        angle = rng.uniform(0, math.tau)
        out = Vector((math.cos(angle), math.sin(angle), 0))
        side = Vector((-out.y, out.x, 0))
        base = out * rng.uniform(0.0, 0.1)
        height, bend, width = rng.uniform(0.1, 0.34), rng.uniform(0.03, 0.16), rng.uniform(0.004, 0.009)
        points = [base + out * bend * t * t + Z * height * (t - 0.18 * t * t) for t in (0.0, 0.4, 0.75, 1.0)]
        for i in range(3):
            w0 = width * (1 - i / 3.2)
            w1 = width * (1 - (i + 1) / 3.05)
            p.quad("grass", [points[i] - side * w0, points[i] + side * w0, points[i + 1] + side * w1, points[i + 1] - side * w1])
    p.save()


def rubble():
    p = Prop("rubble", 21)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        v.co *= p.rng.uniform(0.65, 1.2)
        v.co.z *= 0.55
    p.add(bm, "grit", smooth=False)
    p.save()


def plank():
    p = Prop("plank", 22)
    p.box("wood", (1.4, 0.13, 0.032), (0, 0, 0.016), 0.005, wood=True)
    p.save()


def main():
    os.makedirs(OUT, exist_ok=True)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for build in (container, drum, pallet, crate, barrier, lamp_post, wall, gate, warehouse, tyre, pipes,
                  spool, skip, bollard, pole, mast, hut, marker, skyline, skyline_night, crane, weed, rubble, plank):
        build()
    print("PROPS OK")


main()
