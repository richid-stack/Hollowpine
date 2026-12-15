"""Shapes worn gear to the character's body and skins it to the same skeleton (Blender's Python, no window).

  python -I skin_fit.py <hero.glb> <folder with the box-fitted gear> <output folder>      (env GEAR_ITEMS=vest,helmet limits the pieces)

Input: the gear models fit.py wrote (a vest, plates, a helmet, already sized into a box around the body).
Output: <output>/<name>.skin.glb, the same model reshaped to sit on this body and skinned to the hero's skeleton (same bone names),
so in the game it bends with the spine, shoulders and neck instead of being a stiff shell fixed to one bone.

Steps for every piece (the numbers are printed as SKINFIT lines):
  1. Shape to the body. A smooth deformation by height (width, depth and shift for a few bands from the waist up) is searched so that
     nothing is left inside the body and the cloth lies close along it (the clearance is `margin`).
  2. Push out what is still inside. Each vertex still inside gets pushed out along the surface it is in, the push is spread to the
     neighbouring vertices so the cloth keeps its shape, and this repeats until nothing is inside.
  3. Skin. Every vertex takes the bone weights of the nearest bit of the body (each weight is moved up to the nearest bone that
     piece is allowed to follow: a vest follows the spine and shoulder bones, not the swinging arm), smoothed along the surface.
  4. Write the skinned model.
Everything is in metres, in Blender's axes (x sideways, y depth with the face towards -y, z up).
"""
import json
import os
import sys

import bpy
import numpy as np
from scipy.optimize import minimize

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gearlib as G

HERO, IN_DIR, OUT_DIR = sys.argv[-3], sys.argv[-2], sys.argv[-1]
ONLY = [n for n in os.environ.get("GEAR_ITEMS", "").split(",") if n] or None   # GEAR_ITEMS=vest,helmet limits the pieces

SPEC = {
    # margin: how far (m) the gear's inner side is kept from the body; bands: control heights of the shaping;
    # follow: bones the piece may follow (weights on any other bone go to its nearest ancestor in this list);
    # arm_to: bone that takes the weights of the arm bones (a vest follows the torso, not the swinging arm);
    # ignore: body parts left out of the fit (hair is hidden under a helmet in the game);
    # drop_parts: boxes (game axes); a loose piece of the model whose centre lies in one is left out
    "vest": {"margin": 0.004, "bands": 6, "follow": ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"], "ignore": [],
             "arm_to": "Spine2", "torso_rest": True},
    "plates": {"margin": 0.004, "bands": 6, "follow": ["Spine", "Spine1", "Spine2", "Neck"], "ignore": [], "arm_to": "Spine2",
               "torso_rest": True},
    "helmet": {"margin": 0.003, "bands": 4, "follow": ["Neck", "Head"], "ignore": ["Hair"],
               # the goggles, their strap and the microphone boom: separate loose pieces whose centre lies in front of the face
               # (game axes: x sideways, y up, z forward), below the helmet's front rail
               "drop_parts": [{"min": [-0.3, 1.5, 0.115], "max": [0.3, 1.8, 0.4]}]},
    # the belt kit is modelled to the body by belt_kit.py, so it is not reshaped here: only pushed clear of the body and skinned
    "belt": {"margin": 0.003, "bands": 4, "follow": ["Hips", "Spine"], "ignore": [], "shape": False, "arm_to": "Spine"},
    "holster": {"margin": 0.002, "bands": 4, "follow": ["Hips"], "ignore": [], "shape": False, "poses": False},
    "pouches": {"margin": 0.003, "bands": 4, "follow": ["Hips", "Spine"], "ignore": [], "shape": False, "arm_to": "Spine"},
}
HUG = 0.02          # gear closer than this to the body is pulled towards it (the rest is left alone)
SAMPLES = 1500      # vertices used in the search for the shaping
TRAIN_CLIPS = ["idle", "walk", "jog", "sprint", "jab", "cross", "kick", "guard", "pistol_aim", "pistol_idle"]
# the clips left out are the ones where a limb really goes through the gear's place (the hand into a magazine pouch in the reload, the
# whole body thrown about in the hits and the fall): forcing the vest clear of those would bend it out of shape for all the others
TRAIN_AT = [0.1, 0.5, 0.9]   # which frames of each clip (the check afterwards looks at other frames: 0, 0.2 ... 1)
CACHE = {}          # shaped result per input mesh (the vest and the plates are the same mesh)


def drop_parts(objs, boxes):
    """Leaves out the loose pieces of the model (goggles, a microphone) whose centre lies in one of the boxes; returns the objects left."""
    kept = []
    for obj in objs:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        before = set(bpy.context.scene.objects)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="LOOSE")
        bpy.ops.object.mode_set(mode="OBJECT")
        parts = [obj] + [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
        gone = 0
        for part in parts:
            co = np.array([np.array(part.matrix_world @ v.co) for v in part.data.vertices]).mean(axis=0)
            game = (co[0], co[2], -co[1])          # Blender's axes to the game's: x, up, forward
            if any(all(b["min"][k] <= game[k] <= b["max"][k] for k in range(3)) for b in boxes):
                bpy.data.objects.remove(part, do_unlink=True)
                gone += 1
            else:
                kept.append(part)
        print("SKINFIT   left out %d of %d loose pieces" % (gone, len(parts)))
    return kept


class Piece:
    """One gear model joined into a single mesh whose vertices are in world space."""

    def __init__(self, objs, name):
        self.obj = G.join_into_one(objs, name)
        self.mesh = self.obj.data
        n = len(self.mesh.vertices)
        co = np.empty(n * 3)
        self.mesh.vertices.foreach_get("co", co)
        self.verts = co.reshape(-1, 3)
        self.adj = G.edge_graph(self.mesh)

    def set_verts(self, v):
        self.verts = v
        self.mesh.vertices.foreach_set("co", v.ravel())
        self.mesh.update()


SCALE_RANGE = (0.5, 2.0)      # wide on purpose: a tight cap made the search lift the whole vest 43 cm off the body to escape it


def bands_transform(p, v, lo, hi, centre, k):
    """Width, depth and shift per height band, interpolated by height; p = sx[k], sz[k], tx[k], ty[k], then a lift."""
    sx, sy, tx, ty = np.clip(p[0:k], SCALE_RANGE[0], SCALE_RANGE[1]), np.clip(p[k:2 * k], SCALE_RANGE[0], SCALE_RANGE[1]), \
        p[2 * k:3 * k], p[3 * k:4 * k]      # a band may not be stretched into a distortion (the shoulder edge once tore at 1.5 x)
    u = np.clip((v[:, 2] - lo) / max(hi - lo, 1e-6), 0.0, 1.0) * (k - 1)
    i = np.minimum(u.astype(int), k - 2)
    f = u - i

    def at(a):
        return a[i] * (1 - f) + a[i + 1] * f

    out = v.copy()
    out[:, 0] = centre[0] + (v[:, 0] - centre[0]) * at(sx) + at(tx)
    out[:, 1] = centre[1] + (v[:, 1] - centre[1]) * at(sy) + at(ty)
    out[:, 2] = v[:, 2] + p[4 * k]
    return out


def shape_to_body(surface, piece, margin, k):
    """Step 1: search the band shaping that leaves the least inside the body while hugging it."""
    v0 = piece.verts
    lo, hi = v0[:, 2].min(), v0[:, 2].max()
    centre = (v0.min(0) + v0.max(0)) / 2.0
    rng = np.random.default_rng(7)
    sample = v0[rng.choice(len(v0), size=min(SAMPLES, len(v0)), replace=False)]
    start = np.concatenate([np.ones(k), np.ones(k), np.zeros(k), np.zeros(k), [0.0]])

    def cost(p):
        v = bands_transform(p, sample, lo, hi, centre, k)
        d = surface.depth(v)
        pen = np.maximum(margin - d, 0.0) * 100.0                      # cm inside the clearance
        hug = np.minimum(np.maximum(d - margin, 0.0), HUG) * 100.0     # cm of air between gear and body, when close
        s = np.concatenate([p[0:k], p[k:2 * k]])
        t = np.concatenate([p[2 * k:3 * k], p[3 * k:4 * k]]) * 100.0
        reg = 0.4 * np.sum(((s - 1.0) * 10.0) ** 2) + 0.02 * np.sum(t ** 2) + 0.05 * (p[4 * k] * 100.0) ** 2
        rough = 0.8 * (np.sum(np.diff(p[0:k], 2) ** 2) + np.sum(np.diff(p[k:2 * k], 2) ** 2)) * 100.0 \
            + 0.02 * (np.sum(np.diff(p[2 * k:3 * k], 2) ** 2) + np.sum(np.diff(p[3 * k:4 * k], 2) ** 2)) * 1e4
        return 100.0 * np.mean(pen ** 2) + 1.0 * np.mean(hug ** 2) + reg + rough

    before = cost(start)
    res = minimize(cost, start, method="Powell", options={"maxfev": 4000, "xtol": 1e-3, "ftol": 1e-6})
    print("SKINFIT   shaping search: cost %.3f -> %.3f in %d tries" % (before, res.fun, res.nfev))
    p = res.x
    print("SKINFIT   width x%s  depth x%s  sideways %s mm  forward %s mm  lift %.1f mm" % (
        np.round(p[0:k], 2), np.round(p[k:2 * k], 2), np.round(p[2 * k:3 * k] * 1000).astype(int),
        np.round(-p[3 * k:4 * k] * 1000).astype(int), p[4 * k] * 1000))
    return bands_transform(p, v0, lo, hi, centre, k)


def push_out(surface, piece, verts, margin, rounds=80):
    """Step 2: move what is still inside the body out along the body's surface, and spread the move so the cloth keeps its shape."""
    shift = np.zeros_like(verts)
    for r in range(rounds):
        d, near, normal, face = surface.query(verts + shift)
        need = np.maximum(margin - d, 0.0)
        if r % 10 == 0 or need.max() < 0.0005:
            print("SKINFIT   push round %2d: %.2f%% of the vertices inside the clearance, deepest %.1f mm"
                  % (r, 100.0 * np.mean(need > 0.0005), 1000.0 * need.max()))
        if need.max() < 0.0005:
            break
        move = (need * 1.25)[:, None] * normal
        shift += move
        for _ in range(2):                                   # spread to the neighbours so the cloth stays smooth
            shift = 0.6 * shift + 0.4 * (piece.adj @ shift)
    for _ in range(10):                                      # finish: a plain push for the few that are still inside
        d, near, normal, face = surface.query(verts + shift)
        need = np.maximum(margin - d, 0.0)
        if need.max() < 0.0005:
            break
        shift += (need * 1.1)[:, None] * normal
    return verts + shift


def collect_poses(rig, body_parts, clips, fractions):
    """The training poses: the resting pose and a few frames of every clip, each as the posed body plus the skin matrices."""
    poses = []
    G.set_rest(rig)
    poses.append(("rest", G.PosedBody(body_parts, bpy.context.evaluated_depsgraph_get()), G.skin_matrices(rig)))
    actions = {a.name: a for a in bpy.data.actions}
    for clip in clips:
        if clip not in actions:
            continue
        f0, f1 = actions[clip].frame_range
        for f in fractions:
            frame = int(round(f0 + (f1 - f0) * f))
            G.set_pose(rig, actions[clip], frame)
            poses.append(("%s#%d" % (clip, frame), G.PosedBody(body_parts, bpy.context.evaluated_depsgraph_get()), G.skin_matrices(rig)))
    G.set_rest(rig)
    return poses


def smooth_solve(adj, target, hold, smooth):
    """The smoothest move of the vertices that still reaches the wanted moves: minimises smooth * |Laplacian of the move|^2 + the weighted
    distance to the wanted moves (hold: how firmly each vertex is held to its wanted move)."""
    import scipy.sparse as sp
    import scipy.sparse.linalg as sla
    n = adj.shape[0]
    lap = sp.identity(n, format="csr") - adj
    a = (smooth * (lap.T @ lap) + sp.diags(hold)).tocsc()
    lu = sla.splu(a)
    return np.stack([lu.solve(hold * target[:, k]) for k in range(3)], axis=1)


def resolve_in_poses(piece, verts, weights, poses, margin, surface=None, rest_margin=0.003, thin=False, rounds=30, reach=0.05, smooth=2.0):
    """Step 4: the shape is only right if it is clear of the body in every pose. For each pose the gear is skinned, what is inside the
    body is found, and the push needed is taken back to the resting shape (through the skin's own blend of rotations). The strongest
    demand over the poses wins for each vertex; the moves are made as smooth as possible over the cloth (so it is pushed out in broad
    swells, not torn into spikes) and capped (`reach`: how far a vertex may end up from where the rest fit put it).

    The resting body comes first: a pose may squeeze the gear towards the body (it frees the arms), but after every round whatever
    sank into the resting body is lifted out again to its clearance. A pose the gear cannot clear then stays partly unsolved (an
    arm through a vest in a guard) and is left to be measured, not bought with a vest that sinks into the man at rest."""
    idx, wt = G.top_influences(weights)
    shift = np.zeros_like(verts)
    for r in range(rounds):
        cur = verts + shift
        best = np.zeros(len(cur))
        move = np.zeros_like(cur)
        worst = ("", 0.0)
        inside_any = np.zeros(len(cur), dtype=bool)
        for label, body, mats in poses:
            posed, blend = G.skin_points(cur, idx, wt, mats)
            depth, normal = body.query(posed)
            need = np.maximum(margin - depth, 0.0)
            inside_any |= need > 0.002
            if need.max() > worst[1]:
                worst = (label, need.max())
            take = need > best
            if take.any():
                push = need[take, None] * normal[take]
                move[take] = np.linalg.solve(blend[take], push[..., None])[..., 0]     # the same push, in the resting shape
                best[take] = need[take]
        share = 100.0 * np.mean(inside_any)
        print("SKINFIT   poses round %2d: %.2f%% of the vertices inside in some pose, deepest %.1f mm (%s)" % (r, share, 1000.0 * worst[1], worst[0]))
        if share < 0.25 and worst[1] < 0.006:
            break
        if surface is not None and thin:
            # gear worn on the torso is cleared of an arm by being made thinner there, towards the torso, not by being pushed out
            # along the arm's surface (which, for a pouch the arm has swung through, can mean out and further over the arm)
            d_rest, _, n_rest, _ = surface.query(cur)
            amount = np.minimum(best, np.maximum(d_rest - rest_margin, 0.0))
            move = np.where((best > 0.0)[:, None], -n_rest * amount[:, None], 0.0)
        length = np.linalg.norm(move, axis=1, keepdims=True)
        move = move * np.minimum(1.0, 0.015 / np.maximum(length, 1e-9))              # at most 1.5 cm a round
        wanted = shift + 1.3 * move
        hold = np.where(best > 0.0, 1.0, 0.03)
        shift = smooth_solve(piece.adj, wanted, hold, smooth)
        length = np.linalg.norm(shift, axis=1, keepdims=True)
        shift = shift * np.minimum(1.0, reach / np.maximum(length, 1e-9))
        if surface is not None:
            for _ in range(3):                                                         # what sank into the resting body is lifted out
                d_rest, _, n_rest, _ = surface.query(verts + shift)
                lift = np.maximum(rest_margin - d_rest, 0.0)
                if lift.max() < 0.0005:
                    break
                shift = shift + lift[:, None] * n_rest
    return verts + shift


def relax_spikes(piece, orig, verts, surface, margin, ratio=3.0, slack=0.012, rounds=30):
    """Step 5: the fit may leave thin pieces (a shoulder strap an arm has swung through) torn into a spike: a few vertices pushed
    far while their neighbours stay. Wherever an edge has become more than `ratio` times its old length (plus `slack`), the move of
    the vertices round it is blended with the average move of their neighbours, round after round, and what sank into the resting
    body in doing so is lifted out again. The cloth keeps its shape, the spike goes."""
    ends = np.empty(len(piece.mesh.edges) * 2, dtype=np.int64)
    piece.mesh.edges.foreach_get("vertices", ends)
    ends = ends.reshape(-1, 2)
    old = np.linalg.norm(orig[ends[:, 0]] - orig[ends[:, 1]], axis=1)
    shift = verts - orig
    out = verts
    for r in range(rounds):
        new = np.linalg.norm(out[ends[:, 0]] - out[ends[:, 1]], axis=1)
        torn = new > ratio * old + slack
        if not torn.any():
            break
        hit = np.zeros(len(out))
        hit[ends[torn].ravel()] = 1.0
        hit = np.minimum(hit + piece.adj @ hit, 1.0)[:, None]                     # the torn vertices and their neighbours
        shift = (1.0 - 0.6 * hit) * shift + 0.6 * hit * (piece.adj @ shift)
        out = orig + shift
        for _ in range(3):
            d, _, n, _ = surface.query(out)
            lift = np.maximum(margin - d, 0.0)
            if lift.max() < 0.0005:
                break
            out = out + lift[:, None] * n
            shift = out - orig
    print("SKINFIT   spikes: %d torn edges left after %d relaxing rounds (longest %.1f mm, was %.1f mm before the fit)"
          % (int(np.sum(np.linalg.norm(out[ends[:, 0]] - out[ends[:, 1]], axis=1) > ratio * old + slack)), r + 1,
             1000.0 * np.linalg.norm(out[ends[:, 0]] - out[ends[:, 1]], axis=1).max(), 1000.0 * old.max()))
    return out


def skin(surface, piece, follow, rig, arm_to=None):
    """Step 3: bone weights from the nearest bit of the body, moved onto the bones this piece may follow, smoothed on the surface."""
    d, near, normal, face = surface.query(piece.verts)
    w = surface.weights_at(near, face)                       # (vertices, bones)
    names = surface.bone_names
    allowed = {n for n in follow}
    target = np.zeros(len(names), dtype=np.int64)
    for i, n in enumerate(names):
        b = rig.data.bones[n]
        if arm_to and b.parent is not None and b.parent.name.endswith("Shoulder") and n not in allowed:
            target[i] = names.index(arm_to)          # the arm and the hand: the torso takes their weights
            continue
        if arm_to and any(a.name.endswith("Shoulder") for a in b.parent_recursive) and n not in allowed:
            target[i] = names.index(arm_to)
            continue
        while b is not None and b.name not in allowed:
            b = b.parent
        target[i] = names.index(b.name) if b is not None else names.index(follow[0])
    moved = np.zeros_like(w)
    for i in range(len(names)):
        moved[:, target[i]] += w[:, i]
    for _ in range(4):                                       # smooth over the gear's own surface
        moved = 0.5 * moved + 0.5 * (piece.adj @ moved)
    out = np.zeros_like(moved)
    for row in range(len(moved)):                            # at most four bones a vertex (what the game's skinning takes)
        top = np.argsort(moved[row])[-4:]
        out[row, top] = moved[row, top]
    total = out.sum(axis=1, keepdims=True)
    out = np.where(total > 1e-6, out / np.maximum(total, 1e-6), 0.0)
    for row in np.where(total[:, 0] <= 1e-6)[0]:
        out[row, names.index(follow[0])] = 1.0
    return out, names


def write_skinned(piece, weights, names, rig, path):
    obj = piece.obj
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    groups = {n: obj.vertex_groups.new(name=n) for n in names}
    for vi in range(len(weights)):
        for bi in np.nonzero(weights[vi] > 1e-4)[0]:
            groups[names[bi]].add([vi], float(weights[vi, bi]), "REPLACE")
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_skins=True,
                              export_animations=False, export_apply=False, export_yup=True)
    print("SKINFIT   wrote %s (%d KB)" % (path, os.path.getsize(path) // 1024))


def main():
    for name, spec in SPEC.items():
        if ONLY and name not in ONLY:
            continue
        src = os.path.join(IN_DIR, name + ".glb")
        if not os.path.exists(src):
            print("SKINFIT %s: %s missing, skipped" % (name, src))
            continue
        rig, body, gear = G.load_scene(HERO, IN_DIR, [name])
        G.set_rest(rig)
        dg = bpy.context.evaluated_depsgraph_get()
        target = [o for o in body if o.name not in spec["ignore"]]
        surface = G.Surface(target, rig, dg)
        shape_on = surface
        if spec.get("arm_to") and spec.get("torso_rest"):
            arms = [b.name for b in rig.data.bones if any(a.name.endswith("Shoulder") for a in b.parent_recursive)]
            shape_on = surface.without(arms)
            print("SKINFIT   standing shape taken against the torso only (%d of %d triangles; the arms are left to the poses)"
                  % (len(shape_on.tris), len(surface.tris)))
        piece = Piece(drop_parts(gear[name], spec["drop_parts"]) if spec.get("drop_parts") else gear[name], name)
        orig = piece.verts.copy()
        print("SKINFIT %s: %d vertices" % (name, len(piece.verts)))

        def report(label, v):
            d = surface.depth(v)
            print("SKINFIT   %-22s %5.1f%% inside by more than 2 mm, deepest %5.1f mm, %5.1f%% within 1 cm, %5.1f%% beyond 3 cm"
                  % (label, 100.0 * np.mean(d < -0.002), -1000.0 * min(d.min(), 0.0), 100.0 * np.mean((d >= 0) & (d < 0.01)),
                     100.0 * np.mean(d > 0.03)))

        key = (piece.verts.tobytes(), spec["margin"], spec["bands"], tuple(spec["ignore"]), bool(spec.get("torso_rest")))
        report("as boxed", piece.verts)
        if key in CACHE:
            shaped = CACHE[key]
            print("SKINFIT   (same mesh as an earlier piece: shaping reused)")
        else:
            shaped = shape_to_body(shape_on, piece, spec["margin"], spec["bands"]) if spec.get("shape", True) else piece.verts.copy()
            report("after shaping", shaped)
            shaped = push_out(shape_on, piece, shaped, spec["margin"])
            CACHE[key] = shaped
        report("after pushing out", shaped)
        piece.set_verts(shaped)
        weights, names = skin(surface, piece, spec["follow"], rig, spec.get("arm_to"))
        if os.environ.get("GEAR_POSES", "1") != "0" and spec.get("poses", True):
            poses = collect_poses(rig, target, TRAIN_CLIPS, TRAIN_AT)
            print("SKINFIT   %d training poses" % len(poses))
            shaped = resolve_in_poses(piece, shaped, weights, poses, spec.get("pose_margin", 0.003), shape_on, spec["margin"], spec.get("thin", False))
            report("after the poses", shaped)
            shaped = relax_spikes(piece, orig, shaped, shape_on, spec["margin"])
            report("after relaxing spikes", shaped)
            piece.set_verts(shaped)
        edge = np.empty(len(piece.mesh.edges) * 2, dtype=np.int64)
        piece.mesh.edges.foreach_get("vertices", edge)
        edge = edge.reshape(-1, 2)
        old = np.linalg.norm(orig[edge[:, 0]] - orig[edge[:, 1]], axis=1)
        new = np.linalg.norm(shaped[edge[:, 0]] - shaped[edge[:, 1]], axis=1)
        change = 1000.0 * np.abs(new - old)
        print("SKINFIT   cloth stretched or squashed: typical edge %.1f mm, changed by %.2f mm (median), %.1f mm (99%% of edges), %.1f mm at most; "
              "largest move of a vertex %.1f cm" % (1000.0 * np.median(old), np.median(change), np.percentile(change, 99), change.max(),
                                                   100.0 * np.linalg.norm(shaped - orig, axis=1).max()))
        used = np.sum(weights > 1e-4, axis=0)
        print("SKINFIT   skin: " + ", ".join("%s %d" % (names[i], used[i]) for i in np.argsort(-used)[:8] if used[i]))
        write_skinned(piece, weights, names, rig, os.path.join(OUT_DIR, name + ".skin.glb"))
    print("SKINFIT OK")


main()
