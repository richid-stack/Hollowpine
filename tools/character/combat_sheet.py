"""Draws stick-figure sheets of a stretch of a CMU recording, to judge a move before it is cut.

    python -I tools/character/combat_sheet.py <mocap folder> <out folder> <clip>:<from s>:<to s> ...

Each sheet shows the performer from the side and from above, as figures drawn over each other in time
order (dark first, bright last), with the paths of the hands and feet. The performer is turned to face the
right-hand side of the picture at the start. A development aid: nothing here is used in the game.
"""
import math
import os
import sys

import bpy
from mathutils import Vector
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import motion  # noqa: E402

PX = 150  # pixels per metre
TRACE = {"LeftHand": (255, 150, 90), "RightHand": (90, 200, 255), "LeftFoot": (255, 210, 90), "RightFoot": (120, 255, 150)}


def sheet(folder, out, spec):
    name, t0, t1 = spec.split(":")
    t0, t1 = float(t0), float(t1)
    clip = motion.Clip(os.path.join(folder, "data", name + ".bvh"))
    first = clip.first + int(t0 * motion.MOCAP_FPS)
    last = min(clip.last, clip.first + int(t1 * motion.MOCAP_FPS))
    ahead = clip.pose(first)[1]["Hips"] @ motion.FORWARD
    turn = motion.yaw_between(Vector((ahead.x, ahead.y, 0.0)), Vector((1.0, 0.0, 0.0)))
    origin = clip.pose(first)[0]["Hips"].copy()
    origin.z = 0.0
    figures = []
    count = 9
    for i in range(count):
        heads, _ = clip.pose(first + (last - first) * i / (count - 1))
        figures.append({b: turn @ (p - origin) for b, p in heads.items()})
    paths = {n: [turn @ (clip.pose(f)[0][n] - origin) for f in range(first, last + 1, 4)] for n in TRACE}
    parents = {b.name: (b.parent.name if b.parent else None) for b in clip.rig.data.bones}
    xs = [p.x for fig in figures for p in fig.values()]
    ys = [p.y for fig in figures for p in fig.values()]
    left, right = min(xs) - 0.5, max(xs) + 0.5
    width = int((right - left) * PX)
    panels = []
    for view in ("side", "top"):
        if view == "side":
            top, bottom = 1.9, -0.1
            h = int((top - bottom) * PX)
            to_px = lambda p: ((p.x - left) * PX, (top - p.z) * PX)
        else:
            lo, hi = min(ys) - 0.5, max(ys) + 0.5
            h = int((hi - lo) * PX)
            to_px = lambda p: ((p.x - left) * PX, (hi - p.y) * PX)
        img = Image.new("RGB", (width, h), (24, 24, 26))
        d = ImageDraw.Draw(img)
        if view == "side":
            d.line([(0, to_px(Vector((0, 0, 0)))[1])] * 2 + [(width, to_px(Vector((0, 0, 0)))[1])], fill=(70, 70, 70))
        for n, pts in paths.items():
            d.line([to_px(p) for p in pts], fill=TRACE[n], width=2)
        for i, fig in enumerate(figures):
            shade = int(60 + 195 * i / (count - 1))
            for b, p in fig.items():
                q = parents[b]
                if q is not None:
                    d.line([to_px(fig[q]), to_px(p)], fill=(shade, shade, shade), width=2)
            x, y = to_px(fig["Head"])
            d.ellipse([x - 6, y - 6, x + 6, y + 6], outline=(shade, shade, shade))
        panels.append(img)
    out_img = Image.new("RGB", (width, sum(p.height for p in panels) + 4), (0, 0, 0))
    y = 0
    for p in panels:
        out_img.paste(p, (0, y))
        y += p.height + 4
    path = os.path.join(out, name.replace("/", "_") + f"_{t0:g}-{t1:g}.png")
    out_img.save(path)
    print("SHEET", path)
    clip.remove()


if __name__ == "__main__":
    os.makedirs(sys.argv[2], exist_ok=True)
    for s in sys.argv[3:]:
        sheet(sys.argv[1], sys.argv[2], s)
