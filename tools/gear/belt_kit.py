"""Models the belt, the holster and the magazine pouches from code, to this body and this pistol (Blender's Python, no window).

  python -I belt_kit.py <hero.glb> <pistol.glb> <output folder>

Writes belt.glb, holster.glb and pouches.glb (game axes, resting pose) for skin_fit.py to finish (clearance from the body, skin weights).
Nothing is taken from a library: the shapes are built from the measured body and the pistol itself.

  * The belt follows the body's cross-section at the waist: a ray is cast at the body from every direction at belt height, the distances
    are smoothed so the belt is a clean loop that is never inside the body, and a strap of that width and thickness is swept round
    it, with a buckle and four keepers.
  * The holster is a cup round the pistol where the game holds it (aim_pose.gd: HOLSTER_AT, muzzle down, top forward): for every
    few millimetres along the barrel the outline of the pistol is taken, the cup is that outline plus a little play and the
    thickness of the leather, so the pistol really fits; it has a rolled mouth, a retention strap with a snap over the rear of the slide
    and a paddle that lies on the belt.
  * Each magazine pouch is a box with a flap, a snap and a pull tab, standing on the belt at the left front (for the left hand's reload).
All numbers are in metres. The game's axes: x to the man's left, y up, z the way he faces.
"""
import math
import os
import sys

import bpy
import bmesh
import numpy as np
import trimesh
from mathutils import Vector
from scipy.spatial import ConvexHull

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gearlib as G

HERO, PISTOL, OUT = sys.argv[-3], sys.argv[-2], sys.argv[-1]

BELT_Y = 1.03            # height of the middle of the belt
BELT_W = 0.045           # its width
BELT_T = 0.0046          # its thickness
HOLSTER_AT = np.array([-0.205, -0.03, 0.0])      # from aim_pose.gd: where the pistol's origin is, from the hips bone
HOLSTER_DIR = np.array([0.0, -1.0, 0.1])        # the way the muzzle points
PLAY = 0.0016            # space between the pistol and the leather
LEATHER = 0.0036         # thickness of the holster's wall
BLACK = (0.022, 0.022, 0.024)
OLIVE = (0.075, 0.08, 0.06)


# --- small helpers -------------------------------------------------------------------------------------------------------------------

def to_blender(p):
    p = np.asarray(p, dtype=float)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], axis=-1)


def to_game(p):
    p = np.asarray(p, dtype=float)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1)


def material(name, colour, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def make_object(name, verts_game, faces, mat):
    """An object from game-axes vertices and faces (index lists)."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in to_blender(verts_game)], [], [list(map(int, f)) for f in faces])
    mesh.update()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(mat)
    return obj


def box(centre, axes, size, mat, name, bevel=0.0015, segments=2):
    """A bevelled box: centre, three unit axes (the box's x, y, z in the game's axes), size along each."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        p = Vector(v.co)
        v.co = (p.x * size[0], p.y * size[1], p.z * size[2])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, affect="EDGES")
    verts = np.array([[v.co.x, v.co.y, v.co.z] for v in bm.verts])
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    a = np.array(axes, dtype=float)
    world = np.asarray(centre) + verts @ a
    return make_object(name, world, faces, mat)


def sweep(rings, closed, mat, name):
    """A tube or strap from rings of points (each ring the same number of points); closed: the last ring joins the first."""
    rings = np.asarray(rings)
    count, per = rings.shape[0], rings.shape[1]
    verts = rings.reshape(-1, 3)
    faces = []
    span = count if closed else count - 1
    for i in range(span):
        j = (i + 1) % count
        for k in range(per):
            k2 = (k + 1) % per
            faces.append([i * per + k, i * per + k2, j * per + k2, j * per + k])
    if not closed:
        faces.append([k for k in range(per)][::-1])
        faces.append([(count - 1) * per + k for k in range(per)])
    return make_object(name, verts, faces, mat)


def smooth_periodic(values, sigma):
    n = len(values)
    reach = int(sigma * 3) + 1
    k = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    k /= k.sum()
    padded = np.concatenate([values[-reach:], values, values[:reach]])
    return np.convolve(padded, k, mode="valid")


# --- the body ------------------------------------------------------------------------------------------------------------------------

def torso_tree(body, rig, dg):
    """The body without its arms and hands (they hang at the belt in the resting pose and would be hit by the rays)."""
    from mathutils.bvhtree import BVHTree
    surface = G.Surface(body, rig, dg)
    arm = np.zeros(len(surface.bone_names), dtype=bool)
    for i, name in enumerate(surface.bone_names):
        b = rig.data.bones[name]
        arm[i] = any(a.name.endswith("Shoulder") for a in b.parent_recursive)
    dominant = surface.weights.argmax(axis=1)
    keep = ~arm[dominant]
    tris = surface.tris[keep[surface.tris].all(axis=1)]
    return BVHTree.FromPolygons([tuple(v) for v in surface.verts], [tuple(t) for t in tris])


def body_radii(tree, y, centre, n):
    """How far the body's surface is from the vertical axis through `centre`, in n directions, at height y (None: nothing hit)."""
    out = np.full(n, np.nan)
    for j in range(n):
        a = 2.0 * math.pi * j / n
        d = np.array([math.sin(a), 0.0, math.cos(a)])
        origin = np.array([centre[0], y, centre[1]]) + d * 0.7
        hit = tree.ray_cast(Vector(to_blender(origin)), Vector(to_blender(-d)), 1.4)
        if hit[0] is not None:
            p = to_game(np.array(hit[0]))
            out[j] = (p[0] - centre[0]) * d[0] + (p[2] - centre[1]) * d[2]
    return out


def waist_loop(tree, y, n=144):
    """The loop the belt follows at height y: the axis (x, z), and for each direction the distance of a smooth loop that clears the body."""
    centre = np.array([0.0, 0.03])
    for _ in range(3):
        r = body_radii(tree, y, centre, n)
        front, back = r[0], r[n // 2]
        centre[1] += (front - back) / 2.0
    r = body_radii(tree, y + 0.02, centre, n)
    r = np.fmax(r, body_radii(tree, y, centre, n))
    r = np.fmax(r, body_radii(tree, y - 0.02, centre, n))
    r = np.where(np.isnan(r), np.nanmedian(r), r)
    widest = np.max([np.roll(r, k) for k in range(-4, 5)], axis=0)
    return centre, smooth_periodic(widest, 3.0)


# --- the belt ------------------------------------------------------------------------------------------------------------------------

def profile(width, thick, c):
    """Cross-section of a strap: (outwards, up) pairs, a rectangle with chamfered corners."""
    h = width / 2.0
    return [(0, -h + c), (c, -h), (thick - c, -h), (thick, -h + c), (thick, h - c), (thick - c, h), (c, h), (0, h - c)]


def ring_frame(centre, radius, a):
    d = np.array([math.sin(a), 0.0, math.cos(a)])
    return np.array([centre[0], 0.0, centre[1]]) + d * radius, d


def strap(centre, radii, y, width, thick, offset, a0, a1, steps, closed, mat, name, lift=0.0):
    n = len(radii)
    prof = profile(width, thick, min(0.0012, thick / 3.0))
    rings = []
    for s in range(steps + (0 if closed else 1)):
        a = a0 + (a1 - a0) * s / steps
        j = (a / (2.0 * math.pi)) * n
        r0, r1 = radii[int(math.floor(j)) % n], radii[(int(math.floor(j)) + 1) % n]
        radius = r0 + (r1 - r0) * (j - math.floor(j)) + offset
        base, d = ring_frame(centre, radius, a)
        rings.append([base + d * o + np.array([0.0, y + lift + u, 0.0]) for o, u in prof])
    return sweep(rings, closed, mat, name)


def build_belt(centre, radii, mats):
    parts = [strap(centre, radii, BELT_Y, BELT_W, BELT_T, 0.0, 0.0, 2.0 * math.pi, 288, True, mats["belt"], "belt_strap")]
    n = len(radii)
    # four keepers, small loops that hold the free end flat
    for deg in (-150.0, -38.0, 38.0, 150.0):
        a = math.radians(deg)
        parts.append(strap(centre, radii, BELT_Y, BELT_W + 0.0036, BELT_T + 0.004, -0.0018, a - 0.045, a + 0.045, 6, False, mats["belt"], "keeper"))
    # the buckle at the front: a frame, its centre bar and a small tab
    j = 0
    r = radii[j] + BELT_T
    base, d = ring_frame(centre, r, 0.0)
    t = np.array([1.0, 0.0, 0.0])
    up = np.array([0.0, 1.0, 0.0])
    axes = [t, up, d]
    at = base + np.array([0.0, BELT_Y, 0.0])
    parts.append(box(at + d * 0.0032, axes, (0.064, 0.05, 0.0065), mats["metal"], "buckle_frame", 0.0014))
    parts.append(box(at + d * 0.0069, axes, (0.045, 0.034, 0.0022), mats["belt"], "buckle_face", 0.0008))
    parts.append(box(at + d * 0.0072, axes, (0.0075, 0.056, 0.005), mats["metal"], "buckle_bar", 0.0012))
    return parts


# --- the holster ---------------------------------------------------------------------------------------------------------------------

def holster_frame(hips):
    """Local pistol axes to the body's axes, as aim_pose.gd places the holstered gun (Basis.looking_at(down, forward))."""
    z = -HOLSTER_DIR / np.linalg.norm(HOLSTER_DIR)
    up = np.array([0.0, 0.0, 1.0])
    x = np.cross(up, z)
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    return np.stack([x, y, z]), hips + HOLSTER_AT          # rows are the local axes in body space


def outline(points_xy, centre, angles):
    """Distance from `centre` to the convex outline of the points, in each of the directions."""
    hull = ConvexHull(points_xy)
    poly = points_xy[hull.vertices]
    out = np.zeros(len(angles))
    for i, a in enumerate(angles):
        d = np.array([math.cos(a), math.sin(a)])
        best = 0.0
        for k in range(len(poly)):
            p, q = poly[k], poly[(k + 1) % len(poly)]
            e = q - p
            den = d[0] * e[1] - d[1] * e[0]
            if abs(den) < 1e-12:
                continue
            w = p - centre
            s = (w[0] * e[1] - w[1] * e[0]) / den
            u = (w[0] * d[1] - w[1] * d[0]) / den
            if s > 0.0 and -1e-9 <= u <= 1.0 + 1e-9:
                best = max(best, s)
        out[i] = best
    return out


def build_holster(pistol_points, hips, belt, mats):
    axes, origin = holster_frame(hips)

    def body(p):
        return origin + np.asarray(p) @ axes

    z_toe = pistol_points[:, 2].min() - 0.002
    # the mouth: where the belt's lower edge is, but never past the back of the trigger guard
    mouth_y = belt["y"] - BELT_W / 2.0 - 0.012
    z_mouth = (mouth_y - origin[1]) / axes[2][1]
    z_mouth = min(z_mouth, 0.03)
    print("BELTKIT holster: pistol z from %.3f to %.3f, mouth at z %.3f (height %.3f, belt %.3f)" % (z_toe, pistol_points[:, 2].max(), z_mouth, body([0, 0, z_mouth])[1], belt["y"]))
    # the light a man carries on the rail makes the front of the holster wider: its shape is added to the points
    light = np.array([[x, y, z] for x in (-0.017, 0.017) for y in (0.002, 0.04) for z in (-0.13, -0.075)])
    pts = np.concatenate([pistol_points, light])
    sides = 28
    angles = 2.0 * math.pi * np.arange(sides) / sides
    slices = np.arange(z_toe, z_mouth + 1e-6, 0.004)
    radii, centres = [], []
    for z in slices:
        band = pts[np.abs(pts[:, 2] - z) < 0.0045][:, :2]
        if len(band) < 6:
            band = pts[np.abs(pts[:, 2] - z) < 0.012][:, :2]
        centre = (band.min(axis=0) + band.max(axis=0)) / 2.0
        centres.append(centre)
        radii.append(outline(band, centre, angles))
    radii = np.array(radii)
    centres = np.array(centres)
    for _ in range(2):                                       # smooth along the length so the leather has no steps
        radii[1:-1] = 0.25 * radii[:-2] + 0.5 * radii[1:-1] + 0.25 * radii[2:]
        centres[1:-1] = 0.25 * centres[:-2] + 0.5 * centres[1:-1] + 0.25 * centres[2:]
    flare = np.clip((slices - (z_mouth - 0.01)) / 0.01, 0.0, 1.0) * 0.0022
    inner = radii + PLAY + flare[:, None]
    outer = inner + LEATHER

    def ring(i, r):
        return [np.array([centres[i][0] + r[i][k] * math.cos(a), centres[i][1] + r[i][k] * math.sin(a), slices[i]]) for k, a in enumerate(angles)]

    def cap(i, r):
        """A rounded end: a few rings that close in to a point beyond the toe."""
        out = []
        for scale, back in ((0.93, 0.0015), (0.78, 0.0035), (0.55, 0.0052), (0.28, 0.0064), (0.0, 0.0068)):
            out.append([np.array([centres[i][0] + r[i][k] * math.cos(a) * scale, centres[i][1] + r[i][k] * math.sin(a) * scale, slices[i] - back])
                        for k, a in enumerate(angles)])
        return out

    outer_rings = [[body(p) for p in ring(i, outer)] for i in range(len(slices))]
    inner_rings = [[body(p) for p in ring(i, inner)] for i in range(len(slices))]
    toe_outer = [[body(p) for p in c] for c in cap(0, outer)]
    toe_inner = [[body(p) for p in c] for c in cap(0, inner)]
    # one closed cup: the outside from the point of the toe to the mouth, over the rim, and the inside back down to the toe
    rings = [r for r in reversed(toe_outer)] + outer_rings + [r for r in reversed(inner_rings)] + toe_inner
    parts = [sweep(rings, False, mats["leather"], "holster_cup")]

    # the retention strap: a band across the top of the gun just above the mouth, from one side of the cup to the other, with a snap
    strap_z = z_mouth + 0.013
    band = pts[np.abs(pts[:, 2] - strap_z) < 0.006][:, :2]
    if len(band) >= 6:
        c = (band.min(axis=0) + band.max(axis=0)) / 2.0
        r = outline(band, c, angles) + PLAY + 0.002
        arc = [k for k, a in enumerate(angles) if math.radians(40) <= a <= math.radians(150)]
        rings_strap = []
        for k in arc:
            def at(extra, dz):
                return body([c[0] + (r[k] + extra) * math.cos(angles[k]), c[1] + (r[k] + extra) * math.sin(angles[k]), strap_z + dz])
            rings_strap.append([at(0.0, -0.008), at(0.0, 0.008), at(0.003, 0.008), at(0.003, -0.008)])
        parts.append(sweep(rings_strap, False, mats["leather"], "retention_strap"))
        k = arc[len(arc) // 4]
        stud = body([c[0] + (r[k] + 0.0045) * math.cos(angles[k]), c[1] + (r[k] + 0.0045) * math.sin(angles[k]), strap_z])
        normal = body([math.cos(angles[k]), math.sin(angles[k]), 0.0]) - body([0, 0, 0])
        normal /= np.linalg.norm(normal)
        side = axes[2]
        third = np.cross(normal, side)
        parts.append(box(stud, [third, side, normal], (0.011, 0.011, 0.0034), mats["metal"], "snap", 0.0012))

    # the paddle: a leather plate on the belt's outer face, from above the belt down past the mouth
    centre, radii = belt["centre"], belt["radii"]
    holster_angle = math.atan2(origin[0] - centre[0], origin[2] - centre[1])
    half = 0.034 / max(float(np.mean(radii)), 0.1)
    top = belt["y"] + BELT_W / 2.0 + 0.006
    bottom = mouth_y - 0.045
    plate = []
    for s in range(9):
        a = holster_angle - half + 2.0 * half * s / 8.0
        j = (a / (2.0 * math.pi)) * len(radii)
        r = radii[int(math.floor(j)) % len(radii)] + BELT_T + 0.0016
        base, d = ring_frame(centre, r, a)
        plate.append([base + d * o + np.array([0.0, y, 0.0]) for o, y in ((0.0, bottom), (0.0, top), (0.0034, top), (0.0034, bottom))])
    parts.append(sweep(plate, False, mats["leather"], "holster_paddle"))
    print("BELTKIT holster: cup centre %s, paddle at angle %.0f deg, belt radius there %.3f" % (body([0, 0, 0]).round(3), math.degrees(holster_angle), radii[int(holster_angle / (2 * math.pi) * len(radii)) % len(radii)]))
    return parts


# --- the magazine pouches ------------------------------------------------------------------------------------------------------------

def build_pouches(belt, mats):
    centre, radii = belt["centre"], belt["radii"]
    parts = []
    for deg in (33.0, 56.0):
        a = math.radians(deg)
        j = (a / (2.0 * math.pi)) * len(radii)
        r = radii[int(math.floor(j)) % len(radii)] + BELT_T + 0.0015
        base, d = ring_frame(centre, r, a)
        t = np.array([math.cos(a), 0.0, -math.sin(a)])
        up = np.array([0.0, 1.0, 0.0])
        axes = [t, up, d]
        y0 = belt["y"] + 0.002
        w, h, dep = 0.041, 0.098, 0.03
        at = base + np.array([0.0, y0, 0.0]) + d * (dep / 2.0)
        parts.append(box(at, axes, (w, h, dep), mats["nylon"], "pouch_body", 0.004, 3))
        flap_h = 0.046
        at_flap = base + np.array([0.0, y0 + h / 2.0 - flap_h / 2.0 + 0.002, 0.0]) + d * (dep + 0.0018)
        parts.append(box(at_flap, axes, (w + 0.003, flap_h, 0.0055), mats["nylon"], "pouch_flap", 0.0024, 3))
        # an elastic strap and its pull tab hang off the flap
        parts.append(box(at_flap + up * (-flap_h / 2.0 - 0.006) + d * 0.002, axes, (0.015, 0.024, 0.0038), mats["tab"], "pull_tab", 0.0014, 2))
        parts.append(box(at_flap + up * (-flap_h / 2.0 + 0.012) + d * 0.0038, [t, up, d], (0.011, 0.011, 0.003), mats["metal"], "pouch_snap", 0.0011, 2))
        # a webbing loop across the top of the back, where the pouch stands on the belt
        parts.append(box(base + np.array([0.0, y0 + h / 2.0 - 0.006, 0.0]) + d * 0.0008, axes, (w + 0.006, 0.014, 0.0022), mats["nylon"], "pouch_loop", 0.0008, 2))
    return parts


# --- run -----------------------------------------------------------------------------------------------------------------------------

def finish(parts, name, out):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("BELTKIT wrote %s: %d vertices" % (path, len(obj.data.vertices)))
    bpy.data.objects.remove(obj, do_unlink=True)


def main():
    rig, body, _ = G.load_scene(HERO, "/nonexistent", [])
    G.set_rest(rig)
    dg = bpy.context.evaluated_depsgraph_get()
    tree = torso_tree(body, rig, dg)
    hips = to_game(np.array((rig.matrix_world @ rig.pose.bones["Hips"].head)))
    print("BELTKIT hips bone at", hips.round(3))
    centre, radii = waist_loop(tree, BELT_Y)
    print("BELTKIT waist: axis x %.3f z %.3f, radius %.3f..%.3f (front %.3f, side %.3f, back %.3f)" % (
        centre[0], centre[1], radii.min(), radii.max(), radii[0], radii[len(radii) // 4], radii[len(radii) // 2]))
    belt = {"centre": centre, "radii": radii, "y": BELT_Y}
    scene = trimesh.load(PISTOL, force="scene")
    gun = np.asarray(scene.dump(concatenate=True).vertices, dtype=float)
    print("BELTKIT pistol: %d vertices, x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f" % ((len(gun),) + tuple(v for k in range(3) for v in (gun[:, k].min(), gun[:, k].max()))))
    mats = {"belt": material("belt", BLACK, 0.55), "leather": material("leather", (0.03, 0.026, 0.024), 0.42),
            "metal": material("metal", (0.2, 0.2, 0.21), 0.35, 1.0), "nylon": material("nylon", OLIVE, 0.92),
            "tab": material("tab", (0.02, 0.02, 0.022), 0.8)}
    finish(build_belt(centre, radii, mats), "belt", OUT)
    finish(build_holster(gun, hips, belt, mats), "holster", OUT)
    finish(build_pouches(belt, mats), "pouches", OUT)
    print("BELTKIT OK")


main()
