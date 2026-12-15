"""Shared helpers for the gear tools (run inside Blender's Python): importing, posed meshes in world space, the body as a
surface to measure against, and how deep each gear vertex sits inside it."""
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

BONE_OF = {"vest": "Spine2", "plates": "Spine2", "helmet": "Head", "belt": "Hips", "holster": "Hips", "pouches": "Hips"}


def import_glb(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.context.scene.objects if o not in before]


def world_mesh(obj, depsgraph):
    """The posed mesh of an object in world space: vertex array, triangles."""
    ev = obj.evaluated_get(depsgraph)
    mesh = ev.to_mesh()
    mw = np.array(ev.matrix_world)
    co = np.empty(len(mesh.vertices) * 3, dtype=np.float64)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    verts = co @ mw[:3, :3].T + mw[:3, 3]
    mesh.calc_loop_triangles()
    tris = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int64)
    mesh.loop_triangles.foreach_get("vertices", tris)
    ev.to_mesh_clear()
    return verts, tris.reshape(-1, 3)


def body_tree(body_objs, depsgraph):
    all_v, all_t, base = [], [], 0
    for o in body_objs:
        v, t = world_mesh(o, depsgraph)
        all_v.append(v)
        all_t.append(t + base)
        base += len(v)
    v = np.concatenate(all_v)
    t = np.concatenate(all_t)
    return BVHTree.FromPolygons([tuple(x) for x in v], [tuple(x) for x in t])




def depth_of(tree, verts):
    """Signed distance of each point to the body surface in metres: negative when the point is inside the body."""
    depth = np.empty(len(verts))
    for i, p in enumerate(verts):
        v = Vector(p)
        hit = tree.find_nearest(v)
        if hit[0] is None:
            depth[i] = 9.0
            continue
        depth[i] = hit[3] if (v - hit[0]).dot(hit[1]) >= 0.0 else -hit[3]
    return depth


def load_scene(hero, gear_dir, names=None):
    """The hero (rig, body parts) and the gear models, in one scene: returns rig, body objects, {gear name: [objects]}."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hero_objs = import_glb(hero)
    rig = next(o for o in hero_objs if o.type == "ARMATURE")
    # the glTF importer adds a bone-shape sphere ("Icosphere") that is not part of the character: the body is what has a skin
    body = [o for o in hero_objs if o.type == "MESH" and len(o.vertex_groups) > 0]
    gear = {}
    suffix = os.environ.get("GEAR_SUFFIX", "")          # ".skin" measures the reshaped, skinned files
    for name in (names or BONE_OF):
        path = os.path.join(gear_dir, name + suffix + ".glb")
        if not os.path.exists(path):
            continue
        objs = import_glb(path)
        meshes = [o for o in objs if o.type == "MESH" and (not any(x.type == "ARMATURE" for x in objs) or any(m.type == "ARMATURE" for m in o.modifiers))]
        if any(o.type == "ARMATURE" for o in objs):
            # a skinned gear file brings its own copy of the skeleton: make the model follow the hero's skeleton instead (same bone names)
            for o in meshes:
                for m in o.modifiers:
                    if m.type == "ARMATURE":
                        m.object = rig
                world = o.matrix_world.copy()
                o.parent = None
                o.matrix_world = world
            for o in objs:
                if o not in meshes:
                    bpy.data.objects.remove(o, do_unlink=True)
        gear[name] = meshes
    return rig, body, gear


def set_rest(rig):
    """The skeleton in its resting (bind) pose, which is what the game's gear is made for. Taking the action off is not enough:
    the bones keep the last pose they had, so the rest pose has to be asked for."""
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()


def set_pose(rig, action, frame):
    rig.data.pose_position = "POSE"
    rig.animation_data_create()
    rig.animation_data.action = action
    bpy.context.scene.frame_set(frame)
    bpy.context.view_layer.update()


def body_for(name, body):
    """The body parts a piece of gear is measured against: hair is not one for a helmet (the game hides it under the helmet)."""
    return [o for o in body if not (name == "helmet" and o.name == "Hair")]


def is_skinned(objs):
    return any(m.type == "ARMATURE" for o in objs for m in o.modifiers)


class Surface:
    """The body at rest as one surface: world-space vertices, triangles, bone weights per vertex, and a BVH for nearest-point queries."""

    def __init__(self, body_objs, rig, depsgraph):
        bones = [b.name for b in rig.data.bones]
        self.bone_names = bones
        index = {n: i for i, n in enumerate(bones)}
        verts, tris, weights, base = [], [], [], 0
        for o in body_objs:
            v, t = world_mesh(o, depsgraph)
            w = np.zeros((len(v), len(bones)), dtype=np.float32)
            groups = {g.index: g.name for g in o.vertex_groups}
            for vi, vert in enumerate(o.data.vertices):
                for g in vert.groups:
                    name = groups.get(g.group)
                    if name in index:
                        w[vi, index[name]] = g.weight
            verts.append(v)
            tris.append(t + base)
            weights.append(w)
            base += len(v)
        self.verts = np.concatenate(verts)
        self.tris = np.concatenate(tris)
        self.weights = np.concatenate(weights)
        self.tree = BVHTree.FromPolygons([tuple(x) for x in self.verts], [tuple(x) for x in self.tris])

    def depth(self, points):
        """Signed distance of each point to the body: negative inside."""
        return depth_of(self.tree, points)

    def without(self, bone_names):
        """The same body with the skin that belongs to the given bones cut away (a triangle goes when two of its corners are mostly
        weighted to those bones). For a vest this is the body without the arms: the vest is worn on the torso, and where the arms
        hang is the business of the poses, not of the standing shape."""
        cut = np.zeros(len(self.bone_names), dtype=bool)
        for n in bone_names:
            if n in self.bone_names:
                cut[self.bone_names.index(n)] = True
        arm_vertex = cut[np.argmax(self.weights, axis=1)]
        keep = arm_vertex[self.tris].sum(axis=1) < 2
        other = object.__new__(Surface)
        other.bone_names = self.bone_names
        other.verts = self.verts
        other.weights = self.weights
        other.tris = self.tris[keep]
        other.tree = BVHTree.FromPolygons([tuple(x) for x in other.verts], [tuple(x) for x in other.tris])
        return other

    def query(self, points):
        """For each point: signed depth (negative inside), the nearest surface point, the surface normal there, and the weights there."""
        n = len(points)
        depth = np.empty(n)
        near = np.empty((n, 3))
        normal = np.empty((n, 3))
        face = np.empty(n, dtype=np.int64)
        for i, p in enumerate(points):
            v = Vector(p)
            hit = self.tree.find_nearest(v)
            if hit[0] is None:
                depth[i], near[i], normal[i], face[i] = 9.0, p, (0, 0, 1), 0
                continue
            near[i] = hit[0]
            normal[i] = hit[1]
            face[i] = hit[2]
            depth[i] = hit[3] if (v - hit[0]).dot(hit[1]) >= 0.0 else -hit[3]
        return depth, near, normal, face

    def weights_at(self, near, face):
        """Bone weights at nearest surface points, interpolated over the triangle they lie in."""
        out = np.zeros((len(near), len(self.bone_names)), dtype=np.float32)
        for i, (p, f) in enumerate(zip(near, face)):
            a, b, c = self.tris[f]
            va, vb, vc = self.verts[a], self.verts[b], self.verts[c]
            v0, v1, v2 = vb - va, vc - va, p - va
            d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
            d20, d21 = v2 @ v0, v2 @ v1
            den = d00 * d11 - d01 * d01
            if abs(den) < 1e-18:
                out[i] = self.weights[a]
                continue
            bv = (d11 * d20 - d01 * d21) / den
            bw = (d00 * d21 - d01 * d20) / den
            bu = 1.0 - bv - bw
            out[i] = bu * self.weights[a] + bv * self.weights[b] + bw * self.weights[c]
        return out


def join_into_one(objs, name):
    """One mesh object from several, with all the transforms applied (vertices in world space)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def edge_graph(mesh):
    """Row-normalised neighbour matrix of a mesh's vertices (a sparse matrix) for smoothing values over its surface."""
    import scipy.sparse as sp
    n = len(mesh.vertices)
    e = np.empty(len(mesh.edges) * 2, dtype=np.int64)
    mesh.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    rows = np.concatenate([e[:, 0], e[:, 1]])
    cols = np.concatenate([e[:, 1], e[:, 0]])
    a = sp.csr_matrix((np.ones(len(rows)), (rows, cols)), shape=(n, n))
    deg = np.asarray(a.sum(axis=1)).ravel()
    deg[deg == 0] = 1.0
    return sp.diags(1.0 / deg) @ a


def vertex_normals(verts, tris):
    """Area-weighted vertex normals of a triangle mesh."""
    a, b, c = verts[tris[:, 0]], verts[tris[:, 1]], verts[tris[:, 2]]
    fn = np.cross(b - a, c - a)
    out = np.zeros_like(verts)
    for k in range(3):
        np.add.at(out, tris[:, k], fn)
    n = np.linalg.norm(out, axis=1, keepdims=True)
    return out / np.maximum(n, 1e-12)


class PosedBody:
    """The body in one pose, for fast signed-distance queries: a nearest-vertex search tells which points can be close or inside,
    and only those go to the exact nearest-surface search."""

    def __init__(self, body_objs, depsgraph):
        from scipy.spatial import cKDTree
        verts, tris, base = [], [], 0
        for o in body_objs:
            v, t = world_mesh(o, depsgraph)
            verts.append(v)
            tris.append(t + base)
            base += len(v)
        self.verts = np.concatenate(verts)
        self.tris = np.concatenate(tris)
        self.normals = vertex_normals(self.verts, self.tris)
        self.kd = cKDTree(self.verts)
        self.bvh = BVHTree.FromPolygons([tuple(x) for x in self.verts], [tuple(x) for x in self.tris])

    def query(self, points, near=0.02):
        """Signed depth (negative inside) and the outward surface normal at the nearest surface point, for every point."""
        _, i = self.kd.query(points)
        depth = np.einsum("ij,ij->i", points - self.verts[i], self.normals[i])
        normal = self.normals[i].copy()
        for k in np.nonzero(depth < near)[0]:
            p = Vector(points[k])
            hit = self.bvh.find_nearest(p)
            if hit[0] is None:
                continue
            normal[k] = hit[1]
            depth[k] = hit[3] if (p - hit[0]).dot(hit[1]) >= 0.0 else -hit[3]
        return depth, normal


def skin_matrices(rig):
    """One 4x4 per bone: how the pose moves a point of the resting body (the matrix a skin deformation applies)."""
    w = rig.matrix_world
    return np.array([np.array(w @ pb.matrix @ pb.bone.matrix_local.inverted() @ w.inverted()) for pb in rig.pose.bones])


def top_influences(weights, k=4):
    """The k strongest bones per vertex (indices and normalised weights): what the game's skinning keeps."""
    idx = np.argsort(weights, axis=1)[:, -k:]
    wt = np.take_along_axis(weights, idx, axis=1)
    wt = wt / np.maximum(wt.sum(axis=1, keepdims=True), 1e-9)
    return idx, wt


def skin_points(v, idx, wt, mats):
    """Linear-blend skinning of points by the matrices; also returns the blended 3x3 so a move of the posed point can be taken back."""
    r = mats[:, :3, :3]
    t = mats[:, :3, 3]
    out = np.zeros_like(v)
    blend = np.zeros((len(v), 3, 3))
    for j in range(idx.shape[1]):
        rj = r[idx[:, j]]
        out += wt[:, j, None] * (np.einsum("nij,nj->ni", rj, v) + t[idx[:, j]])
        blend += wt[:, j, None, None] * rj
    return out, blend
