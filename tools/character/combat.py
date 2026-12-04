"""Cuts single fighting moves out of CMU motion capture and puts them on our character.

A recording of a boxer holds dozens of punches one after another. For the game each punch, kick,
stumble or fall has to be its own clip, so this picks a stretch of time out of a recording (the windows
are listed in combat.json, chosen by looking at them), copies the joint rotations onto our skeleton, and
works out what the game needs to know about the move:

* the body's travel across the floor ("root motion"), kept apart from the pose so the game can move the
  character through walls and doors itself, which keeps the feet planted instead of skating;
* how far the hips turn during the move, handled the same way;
* for strikes: which hand or foot hits, when it hits and how far it reaches.
"""
import math

import bpy
from mathutils import Quaternion, Vector

import motion

FPS = 30
UP = motion.UP


def facing(clip, frame):
    """The direction the hips face at a frame, as an angle about the vertical (radians, counter-clockwise)."""
    ahead = clip.pose(frame)[1]["Hips"] @ motion.FORWARD
    return math.atan2(ahead.y, ahead.x)


def wrap(angle):
    return (angle + math.pi) % (2.0 * math.pi) - math.pi


def in_hips(clip, frame, name):
    """Where a joint is, measured from the hips and turned so the hips face forward (-Y)."""
    heads, deltas = clip.pose(frame)
    ahead = deltas["Hips"] @ motion.FORWARD
    turn = motion.yaw_between(Vector((ahead.x, ahead.y, 0.0)))
    return turn @ (heads[name] - heads["Hips"])


def guard_cost(clip, frame):
    """How far a pose is from a boxer's guard: hands up by the face, elbows in, feet apart."""
    hands = [in_hips(clip, frame, s + "Hand") for s in ("Left", "Right")]
    cost = 0.0
    for h in hands:
        cost += max(0.0, 0.32 - h.z) ** 2 + max(0.0, h.z - 0.75) ** 2          # about chest to chin height
        cost += max(0.0, 0.12 - -h.y) ** 2 + max(0.0, -h.y - 0.45) ** 2        # in front of the body, not stretched out
    feet = in_hips(clip, frame, "LeftFoot") - in_hips(clip, frame, "RightFoot")
    cost += 2.0 * max(0.0, 0.22 - math.hypot(feet.x, feet.y)) ** 2
    return cost


def find_guard(clip, length, lo, hi):
    """A stretch of `length` seconds inside [lo, hi] where the boxer holds a guard and bounces gently,
    with first and last poses alike so it can loop. Returns (from, to) in seconds."""
    step = 6
    first = clip.first + int(lo * clip.fps)
    last = min(clip.last, clip.first + int(hi * clip.fps))
    span = int(length * clip.fps)
    names = ("LeftHand", "RightHand", "LeftFoot", "RightFoot", "Head")
    frames = list(range(first, last - span, step))
    rows = {f: [in_hips(clip, f, n) for n in names] for f in range(first, last, step)}
    cost = {f: guard_cost(clip, f) for f in rows}
    best = None
    for a in frames:
        inside = [f for f in rows if a <= f <= a + span]
        shape = sum(cost[f] for f in inside) / len(inside)
        moving = sum(sum((x - y).length for x, y in zip(rows[inside[i]], rows[inside[i - 1]])) for i in range(1, len(inside)))
        b = a + span - (a + span - first) % step
        mismatch = sum((x - y).length_squared for x, y in zip(rows[a], rows.get(b, rows[inside[-1]])))
        total = 6.0 * shape + 0.25 * moving + 4.0 * mismatch
        if best is None or total < best[0]:
            best = (total, a)
    if best is None:
        raise RuntimeError("no guard found")
    t = (best[1] - clip.first) / clip.fps
    print(f"GUARD choice {t:.2f}-{t + length:.2f} s, score {best[0]:.3f}")
    return t, t + length


GUARD_JOINTS = ("LeftHand", "RightHand", "LeftForeArm", "RightForeArm", "LeftFoot", "RightFoot", "Head")


def pose_vector(clip, frame):
    return [in_hips(clip, frame, n) for n in GUARD_JOINTS]


def source_clip(folders, spec):
    """Opens the recording a move is cut from. `folders` says where each source lives: {"cmu": ..., "mixamo": ...}."""
    return motion.Clip(motion.clip_path(folders[spec.get("source", "cmu")], spec["clip"]))


def reference_pose(folders, spec):
    """The guard stance every strike should start from and return to, averaged over the guard loop."""
    clip = source_clip(folders, spec)
    a = clip.first + int(spec["from"] * clip.fps)
    b = clip.first + int(spec["to"] * clip.fps)
    rows = [pose_vector(clip, f) for f in range(a, b, 12)]
    clip.remove()
    return [sum((r[i] for r in rows), Vector()) / len(rows) for i in range(len(GUARD_JOINTS))]


def fit_window(clip, spec, reference):
    """Chooses where a move starts and ends: the moments, either side of the strike at spec["peak"],
    where the performer is closest to the guard stance, so the move blends in and out cleanly."""
    peak = spec["peak"]
    lo_b, hi_b = spec.get("before", [0.2, 0.5])
    lo_a, hi_a = spec.get("after", [0.2, 0.7])

    def best(seconds, penalty):
        found = None
        for t in seconds:
            frame = clip.first + int(round(t * clip.fps))
            v = pose_vector(clip, frame)
            cost = sum((x - y).length_squared for x, y in zip(v, reference)) + penalty(t)
            if found is None or cost < found[0]:
                found = (cost, t)
        return found

    steps = lambda lo, hi: [lo + i * 0.0333 for i in range(int((hi - lo) / 0.0333) + 1)]
    start = best([peak - d for d in steps(lo_b, hi_b)], lambda t: 0.6 * (peak - t - lo_b) ** 2)
    end = best([peak + d for d in steps(lo_a, hi_a)], lambda t: 0.6 * (t - peak - lo_a) ** 2)
    print(f"FIT {spec['clip']} peak {peak:.2f}: {start[1]:.2f}-{end[1]:.2f} s (starts {peak - start[1]:.2f} s "
          f"before the strike, ends {end[1] - peak:.2f} s after), guard distance {start[0]:.3f} / {end[0]:.3f}")
    spec["from"], spec["to"] = round(start[1], 3), round(end[1], 3)


def extract_move(clip, spec):
    """Samples (30 a second) for one move, with the root's path and turn kept separately.

    Returns (samples, seconds, root, yaw, world) where root is the hips' path over the floor and yaw is the
    hips' turn in radians, both measured from the first frame; `world` holds limb positions for contact timing.
    """
    if "search" in spec:
        spec["from"], spec["to"] = find_guard(clip, spec["length"], *spec["search"])
    t0, t1 = spec["from"], spec["to"]
    a = clip.first + int(round(t0 * clip.fps))
    b = min(clip.last, clip.first + int(round(t1 * clip.fps)))
    count = max(2, int(round((b - a) / clip.fps * FPS)))
    heading0 = facing(clip, a)
    to_forward = math.atan2(motion.FORWARD.y, motion.FORWARD.x)
    turn0 = Quaternion(UP, to_forward - heading0)
    start = clip.pose(a)[0]["Hips"].copy()
    samples, root, yaw, world = [], [], [], []
    for i in range(count + 1):
        frame = a + (b - a) * i / count
        heads, deltas = clip.pose(frame)
        turned = wrap(facing(clip, frame) - heading0) if spec.get("straighten", True) else 0.0
        level = Quaternion(UP, -turned)  # takes the hips' turn out of the pose; the game applies it instead
        p = turn0 @ Vector((heads["Hips"].x - start.x, heads["Hips"].y - start.y, 0.0))
        rot = {name: level @ turn0 @ d for name, d in deltas.items()}
        samples.append({"rot": rot, "hips": Vector((0.0, 0.0, heads["Hips"].z))})
        root.append(p)
        yaw.append(turned)
        limb = spec.get("limb")
        if limb:
            world.append((turn0 @ (heads[limb] - start), turn0 @ (heads["Hips"] - start)))
    return samples, (b - a) / clip.fps, root, yaw, world


def contact(world, seconds, scale, spec):
    """When and how far the striking limb hits: around its fastest moment, plus its best reach."""
    dt = seconds / (len(world) - 1)
    limb = [w[0] for w in world]
    speed = [0.0] * len(world)
    for i in range(1, len(world) - 1):
        speed[i] = (limb[i + 1] - limb[i - 1]).length / (2.0 * dt) * scale
    peak = max(range(len(world)), key=lambda i: speed[i])
    away = [math.hypot(w[0].x - w[1].x, w[0].y - w[1].y) for w in world]  # limb to hips, along the floor
    best = max(range(len(world)), key=lambda i: away[i])
    hit = spec.get("hit")
    if hit is None:
        # The stretch in which the fist or foot can meet the target: from when it is moving fast until it has
        # reached its furthest point and turns back (its speed drops to a small share of the peak).
        floor = 0.3 * speed[peak]
        first = peak
        while first > 1 and speed[first - 1] > floor:
            first -= 1
        last = peak
        while last < len(world) - 2 and speed[last + 1] > floor:
            last += 1
        hit = [max(0.0, (first - 1) * dt), min(seconds, (last + 1) * dt)]
    # How far from where the fighter started the limb gets while it can hit (the game positions the fighter by this)
    window = [i for i in range(len(world)) if hit[0] - 0.05 <= i * dt <= hit[1] + 0.16]
    far = max(window, key=lambda i: math.hypot(world[i][0].x, world[i][0].y), default=best)
    from_start = math.hypot(world[far][0].x, world[far][0].y)
    # which way, from where the fighter started, the limb is at its furthest (degrees to the left of straight ahead:
    # a jab is about 0, a hook swings in from the side); the game turns the fighter so that this points at the opponent
    aim = math.degrees(math.atan2(world[far][0].x, -world[far][0].y))
    return {
        "limb": spec["limb"],
        "reach_world": round(from_start * scale, 3),
        "aim": round(aim, 1),
        "hit": [round(hit[0], 3), round(hit[1], 3)],
        "peak_speed": round(speed[peak], 2),
        "reach": round(away[best] * scale, 3),
        "reach_at_hit": round(away[peak] * scale, 3),
        "height_at_hit": round(world[peak][0].z * scale, 3),
    }


def build_move(rig, folders, label, spec, arm_out_degrees, reference=None):
    """Bakes one move onto the rig. Returns (action, info for the game)."""
    clip = source_clip(folders, spec)
    if "peak" in spec:
        fit_window(clip, spec, reference)
    samples, seconds, root, yaw, world = extract_move(clip, spec)
    if spec.get("loop"):
        motion.close_loop(samples)
        root = [Vector((0.0, 0.0, 0.0))] * len(root)
        yaw = [0.0] * len(yaw)
    action, scale = motion.bake(rig, clip, label, samples, arm_out_degrees, level=False)
    clip.remove()
    frames = len(samples)
    lift = motion.ground(rig, action, frames)
    info = {
        "seconds": round(seconds, 4),
        "frames": frames,
        "loop": bool(spec.get("loop")),
        # model space: x to the character's left, z forward; the first sample is always zero
        "root": [[round(p.x * scale, 3), round(-p.y * scale, 3)] for p in root],
        "yaw": [round(math.degrees(y), 1) for y in yaw],
    }
    if spec.get("limb"):
        info.update(contact(world, seconds, scale, spec))
    for key in ("kind", "stage", "note", "speed"):
        if key in spec:
            info[key] = spec[key]
    travel = math.hypot(*info["root"][-1])
    print("MOVE", label, spec["clip"], f"{seconds:.2f}s travel {travel:.2f} m turn {info['yaw'][-1]:+.0f} deg",
          f"hit {info.get('hit')} reach {info.get('reach')}", f"floor offset {lift:+.3f}")
    return action, info
