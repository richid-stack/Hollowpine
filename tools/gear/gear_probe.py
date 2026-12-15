"""Measures how worn gear sits on the body through the game's recorded animations (Blender's Python, no window).

  python -I gear_probe.py <hero.glb> <gear folder> [out.json]

For every gear model (vest, plates, helmet) it takes the way the game wears it today (the model fixed to one bone, rigid) or, when the
gear file has a skin, the way the skin moves it, and for a handful of frames from each recorded clip it measures every gear vertex
against the posed body (skin, jacket, trousers, shoes, hair): how far inside the body it is, or how far away.

Numbers are metres; "inside" means the gear vertex lies inside the body surface (the gear is sinking into the man).
The body is taken as the surface the nearest polygon's normal points out of, so a gear vertex behind that polygon is inside.
"""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gearlib as G

HERO, GEAR_DIR = sys.argv[1], sys.argv[2]
OUT = sys.argv[3] if len(sys.argv) > 3 else None
CLIPS = ["idle", "walk", "jog", "sprint", "jab", "cross", "heavy", "kick", "guard", "pistol_aim", "pistol_idle", "pistol_reload",
         "hit_body_heavy_1", "hit_head_heavy_1", "knockdown", "getup"]
FRAMES_PER_CLIP = 6


def main():
    rig, body, gear = G.load_scene(HERO, GEAR_DIR)
    print("BODY parts:", [(o.name, len(o.data.vertices)) for o in body])
    for name, objs in gear.items():
        print("GEAR %s: %d vertices, %s" % (name, sum(len(o.data.vertices) for o in objs),
                                            "skinned" if G.is_skinned(objs) else "rigid on %s" % G.BONE_OF[name]))
    G.set_rest(rig)
    dg = bpy.context.evaluated_depsgraph_get()
    rest_gear = {n: np.concatenate([G.world_mesh(o, dg)[0] for o in objs]) for n, objs in gear.items()}
    rest_matrix = {b: np.array(rig.matrix_world @ rig.data.bones[b].matrix_local) for b in set(G.BONE_OF.values())}
    results = {}
    actions = {a.name: a for a in bpy.data.actions}
    poses = [("rest", None, 0)]
    for clip in CLIPS:
        if clip in actions:
            f0, f1 = actions[clip].frame_range
            for i in range(FRAMES_PER_CLIP):
                poses.append((clip, actions[clip], int(round(f0 + (f1 - f0) * i / max(FRAMES_PER_CLIP - 1, 1)))))
    for clip, action, frame in poses:
        if action is None:
            G.set_rest(rig)
        else:
            G.set_pose(rig, action, frame)
        dg = bpy.context.evaluated_depsgraph_get()
        trees = {n: G.body_tree(G.body_for(n, body), dg) for n in gear}
        for name, objs in gear.items():
            if G.is_skinned(objs):
                verts = np.concatenate([G.world_mesh(o, dg)[0] for o in objs])
            else:
                bone = G.BONE_OF[name]
                posed = np.array(rig.matrix_world @ rig.pose.bones[bone].matrix)
                delta = np.eye(4) if action is None else posed @ np.linalg.inv(rest_matrix[bone])
                verts = rest_gear[name] @ delta[:3, :3].T + delta[:3, 3]
            depth = G.depth_of(trees[name], verts)
            inside = -depth[depth < 0.0]
            results.setdefault(name, {}).setdefault(clip, []).append({
                "frame": frame,
                "inside_2mm_pct": float(100.0 * np.mean(depth < -0.002)),
                "inside_1cm_pct": float(100.0 * np.mean(depth < -0.01)),
                "max_inside_mm": float(1000.0 * (inside.max() if len(inside) else 0.0)),
                "p95_inside_mm": float(1000.0 * (np.percentile(inside, 95) if len(inside) else 0.0)),
                "within_1cm_pct": float(100.0 * np.mean((depth >= 0.0) & (depth < 0.01))),
                "beyond_3cm_pct": float(100.0 * np.mean(depth > 0.03)),
            })
    summary = {}
    for name, clips in results.items():
        rows = [(c, r) for c, lst in clips.items() for r in lst]
        rest = next(r for c, r in rows if c == "rest")
        worst_row = max(rows, key=lambda cr: cr[1]["inside_2mm_pct"])
        deepest = max(rows, key=lambda cr: cr[1]["max_inside_mm"])
        mean_inside = float(np.mean([r["inside_2mm_pct"] for _, r in rows]))
        summary[name] = {"rest": rest, "mean_inside_2mm_pct": mean_inside,
                         "worst_pct": [worst_row[0], worst_row[1]["frame"], worst_row[1]["inside_2mm_pct"]],
                         "deepest_mm": [deepest[0], deepest[1]["frame"], deepest[1]["max_inside_mm"]]}
        print("GEARPROBE %-7s at rest: %.1f%% of the gear sits more than 2 mm inside the body (deepest %.1f mm, 95%% of the inside part within %.1f mm); %.1f%% is 3 cm or more away"
              % (name, rest["inside_2mm_pct"], rest["max_inside_mm"], rest["p95_inside_mm"], rest["beyond_3cm_pct"]))
        print("GEARPROBE %-7s through the clips: on average %.1f%% inside; worst frame %s #%d with %.1f%%; deepest %.1f mm in %s #%d"
              % (name, mean_inside, worst_row[0], worst_row[1]["frame"], worst_row[1]["inside_2mm_pct"], deepest[1]["max_inside_mm"], deepest[0], deepest[1]["frame"]))
    if OUT:
        json.dump({"summary": summary, "frames": results}, open(OUT, "w"), indent=1)


main()
