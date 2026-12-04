"""Lists the strikes, kicks and big movements inside CMU recordings, so individual moves can be cut from them.

    python -I tools/character/combat_probe.py <mocap folder> 013/13_17 014/14_01 ...

For every recording it prints the moments where a hand or foot moves fast: the time in seconds,
which limb, how fast it goes (metres per second) and how far from the hips it reaches. These are the
candidates that combat.json windows are chosen from. Nothing here changes the game.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import motion  # noqa: E402

LIMBS = ("LeftHand", "RightHand", "LeftFoot", "RightFoot")
STEP = 4  # every fourth frame: 30 samples a second is plenty to find a punch


def peaks(values, floor, gap):
    """Indices of local maxima above `floor`, at least `gap` samples apart."""
    found = []
    for i in range(1, len(values) - 1):
        if values[i] >= floor and values[i] >= values[i - 1] and values[i] > values[i + 1]:
            if found and i - found[-1] < gap:
                if values[i] > values[found[-1]]:
                    found[-1] = i
            else:
                found.append(i)
    return found


def in_hip_frame(clip, frame, point):
    """A point relative to the hips, turned so the performer's hips face forward (-Y)."""
    heads, deltas = clip.pose(frame)
    ahead = deltas["Hips"] @ motion.FORWARD
    turn = motion.yaw_between(Vector((ahead.x, ahead.y, 0.0)))
    return turn @ (point - heads["Hips"])


def probe(folder, name):
    clip = motion.Clip(motion.clip_path(folder, name))
    step = max(1, round(clip.fps / 30))  # about 30 samples a second whatever the recording's speed
    frames = list(range(clip.first, clip.last + 1, step))
    track = {n: [] for n in LIMBS + ("Hips",)}
    for f in frames:
        heads, _ = clip.pose(f)
        for n in track:
            track[n].append(heads[n])
    dt = step / clip.fps
    print(f"\n== {name}: {(clip.last - clip.first) / clip.fps:.1f} s")
    rows = []
    for limb in LIMBS:
        rel = [track[limb][i] - track["Hips"][i] for i in range(len(frames))]
        speed = [(rel[i + 1] - rel[i - 1]).length / (2 * dt) if 0 < i < len(rel) - 1 else 0.0 for i in range(len(rel))]
        reach = [math.hypot(r.x, r.y) for r in rel]
        for i in peaks(speed, 2.2 if "Hand" in limb else 2.6, 5):
            # how the limb travelled in the quarter second before the peak, in the hips' own directions
            back = max(0, i - 7)
            now = in_hip_frame(clip, frames[i], track[limb][i])
            before = in_hip_frame(clip, frames[back], track[limb][back])
            move = now - before
            rows.append(((frames[i] - clip.first) / clip.fps, limb, speed[i], reach[i], rel[i].z,
                         -move.y, move.x, move.z))
    for t, limb, v, r, h, fwd, lat, up in sorted(rows):
        print(f"  t={t:6.2f}s  {limb:<10} speed {v:4.1f} m/s  reach {r:4.2f} m  height {h:+.2f} m"
              f"  path fwd {fwd:+.2f} left {lat:+.2f} up {up:+.2f}")
    clip.remove()


if __name__ == "__main__":
    folder = sys.argv[1]
    for n in sys.argv[2:]:
        probe(folder, n)
