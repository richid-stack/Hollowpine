"""Turns motion capture clips (CMU, BVH) into clean game animations on our character.

Steps: read the recording, face it the same way as our character, cut one seamless
gait cycle, remove the forward travel (the game moves the character), copy the joint
rotations onto our skeleton and put the feet on the ground.
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

MOCAP_FPS = 120.0
MOCAP_SCALE = 0.056
FORWARD = Vector((0.0, -1.0, 0.0))  # the way our character faces in Blender
UP = Vector((0.0, 0.0, 1.0))

# our (Mixamo-named) bone <- CMU bone. Bones not listed simply follow their parent.
BONE_MAP = {
    "Hips": "Hips", "Spine": "LowerBack", "Spine1": "Spine", "Spine2": "Spine1",
    "Neck": "Neck1", "Head": "Head",
}
for side in ("Left", "Right"):
    for name in ("Shoulder", "Arm", "ForeArm", "UpLeg", "Leg", "Foot"):
        BONE_MAP[side + name] = side + name
# Limbs rest in different poses on the two skeletons, so their directions are matched.
ALIGNED = {side + name for side in ("Left", "Right") for name in ("Arm", "ForeArm", "UpLeg", "Leg")}
# Mixamo recordings (FBX) already use our bone names once the "mixamorig:" prefix is dropped, and, unlike CMU,
# they also move the hands and the toes. A hand or toe follows the correction made to the limb it hangs from.
MIXAMO_MAP = {name: name for name in (
    "Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
    *(side + part for side in ("Left", "Right") for part in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")))}
MIXAMO_FOLLOWS = {side + "Hand": side + "ForeArm" for side in ("Left", "Right")}
CYCLE_JOINTS = ("LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftHand", "RightHand", "Head")


def yaw_between(direction, target=FORWARD):
    """Rotation about the vertical axis that turns `direction` to face `target`."""
    a = math.atan2(direction.y, direction.x)
    b = math.atan2(target.y, target.x)
    return Quaternion(UP, b - a)


def clip_path(folder, name):
    """Where a recording is: "014/14_01" in the CMU folder, or "Jab_Cross.fbx" (a Mixamo clip) in its own folder."""
    import os
    if name.lower().endswith(".fbx"):
        return os.path.join(folder, name)
    return os.path.join(folder, "data", name + ".bvh")


class Clip:
    """One recording on its own skeleton: CMU (.bvh, 120 a second) or Mixamo (.fbx, 30 a second)."""

    def __init__(self, path):
        before = set(bpy.data.objects)
        if path.lower().endswith(".fbx"):
            bpy.ops.import_scene.fbx(filepath=path)
            made = set(bpy.data.objects) - before
            self.rig = next(o for o in made if o.type == "ARMATURE")
            self._extra = [o for o in made if o is not self.rig]
            for bone in self.rig.data.bones:
                bone.name = bone.name.removeprefix("mixamorig:")
            self.fps = float(bpy.context.scene.render.fps)
            self.bone_map, self.aligned, self.follows = MIXAMO_MAP, ALIGNED, MIXAMO_FOLLOWS
            first, last = (int(v) for v in self.rig.animation_data.action.frame_range)
            self.first, self.last = first, last
        else:
            bpy.ops.import_anim.bvh(filepath=path, global_scale=MOCAP_SCALE, use_fps_scale=False,
                                    update_scene_fps=False, update_scene_duration=False,
                                    axis_forward="-Z", axis_up="Y")
            self.rig = (set(bpy.data.objects) - before).pop()
            self._extra = []
            self.fps = MOCAP_FPS
            self.bone_map, self.aligned, self.follows = BONE_MAP, ALIGNED, {}
            first, last = (int(v) for v in self.rig.animation_data.action.frame_range)
            self.first, self.last = first + 1, last  # frame 1 is the converter's T-pose
        bpy.context.view_layer.update()
        mw = self.rig.matrix_world
        bones = self.rig.data.bones
        toes = sum(((mw @ bones[s + "ToeBase"].tail_local) - (mw @ bones[s + "Foot"].head_local)
                    for s in ("Left", "Right")), Vector())
        toes.z = 0.0
        self.face = yaw_between(toes)  # make the recording face the same way as our character
        self.rest_q = {b.name: self.face @ (mw @ b.matrix_local).to_quaternion() for b in bones}
        self.rest_head = {b.name: self.face @ (mw @ b.head_local) for b in bones}
        self.rest_dir = {b.name: self.face @ (mw.to_3x3() @ (b.tail_local - b.head_local)).normalized() for b in bones}
        self.leg = self.rest_head["Hips"].z - min(self.rest_head["LeftToeBase"].z, self.rest_head["RightToeBase"].z)
        self._cache = {}

    def pose(self, frame):
        """World joint positions and rotation changes from rest, at a (fractional) frame."""
        key = round(frame, 4)
        if key not in self._cache:
            whole = int(math.floor(frame))
            bpy.context.scene.frame_set(whole, subframe=frame - whole)
            mw = self.rig.matrix_world
            heads, deltas = {}, {}
            for pb in self.rig.pose.bones:
                heads[pb.name] = self.face @ (mw @ pb.head)
                q = self.face @ (mw @ pb.matrix).to_quaternion()
                deltas[pb.name] = q @ self.rest_q[pb.name].inverted()
            self._cache[key] = (heads, deltas)
        return self._cache[key]

    def features(self, turn):
        out = {}
        for f in range(self.first, self.last + 1):
            heads, _ = self.pose(f)
            hips = heads["Hips"]
            row = [turn @ (heads[j] - hips) for j in CYCLE_JOINTS]
            row.append(Vector((0.0, 0.0, hips.z)))
            out[f] = row
        return out

    def remove(self):
        action = self.rig.animation_data.action
        for extra in self._extra:
            bpy.data.objects.remove(extra)
        bpy.data.objects.remove(self.rig)
        bpy.data.actions.remove(action)


def distance(a, b):
    return sum((x - y).length_squared for x, y in zip(a, b))


def find_cycle(clip, features, lo, hi):
    """The pair of frames, one gait cycle apart, whose pose and motion match best."""
    best = None
    for a in range(clip.first + 1, clip.last - 1 - lo):
        for b in range(a + lo, min(a + hi, clip.last - 2) + 1):
            speed_a = [x - y for x, y in zip(features[a + 1], features[a - 1])]
            speed_b = [x - y for x, y in zip(features[b + 1], features[b - 1])]
            cost = distance(features[a], features[b]) + 100.0 * distance(speed_a, speed_b)
            if best is None or cost < best[0]:
                best = (cost, a, b)
    if best is None:
        raise RuntimeError(f"clip too short for a cycle of {lo}-{hi} frames")
    return best[1], best[2]


def posture(row):
    """How far a pose is from relaxed, upright standing (0 is ideal)."""
    joint = dict(zip(CYCLE_JOINTS, row))
    head = joint["Head"]
    lean = math.hypot(head.x, head.y)
    hands = sum(max(0.0, joint[s + "Hand"].z + 0.02) for s in ("Left", "Right"))
    reach = sum(math.hypot(joint[s + "Hand"].x, joint[s + "Hand"].y) for s in ("Left", "Right"))
    apart = joint["LeftFoot"] - joint["RightFoot"]
    stance = abs(math.hypot(apart.x, apart.y) - 0.25)
    level = abs(apart.z)
    return 3.0 * lean ** 2 + 4.0 * hands ** 2 + 0.5 * max(0.0, reach - 0.5) ** 2 + 3.0 * stance ** 2 + 6.0 * level ** 2


def find_still(clip, features, length):
    """A calm, upright stretch whose start and end look alike, for the idle loop."""
    moves = {f: distance(features[f], features[f - 1]) for f in range(clip.first + 1, clip.last + 1)}
    tall = max(row[-1].z for row in features.values())
    poor = {f: posture(row) + 4.0 * (tall - row[-1].z) ** 2 for f, row in features.items()}
    best = None
    for a in range(clip.first + 1, clip.last - length, 12):
        shape = sum(poor[f] for f in range(a, a + length, 12)) / len(range(a, a + length, 12))
        cost = shape + 0.4 * sum(moves[f] for f in range(a + 1, a + length)) + distance(features[a], features[a + length])
        if best is None or cost < best[0]:
            best = (cost, a)
    if best is None:
        raise RuntimeError("clip too short for the idle loop")
    print(f"IDLE choice: frame {best[1]}, score {best[0]:.3f}")
    return best[1], best[1] + length


def close_loop(samples):
    """Spreads the small mismatch between last and first sample over the whole loop."""
    n = len(samples) - 1
    first, last = samples[0], samples[n]
    fix_q = {}
    for bone, q in first["rot"].items():
        error = q @ last["rot"][bone].inverted()
        if error.w < 0:
            error.negate()
        fix_q[bone] = error
    fix_p = first["hips"] - last["hips"]
    for i, s in enumerate(samples):
        t = i / n
        for bone in s["rot"]:
            s["rot"][bone] = Quaternion().slerp(fix_q[bone], t) @ s["rot"][bone]
        s["hips"] = s["hips"] + fix_p * t


def planted_speed(clip, a, b):
    """The ground speed of a walk recorded on the spot: how fast the lower (planted) foot slides backwards."""
    speeds = []
    for f in range(a, b):
        now, then = clip.pose(f)[0], clip.pose(f + 1)[0]
        side = min(("Left", "Right"), key=lambda s: now[s + "ToeBase"].z + then[s + "ToeBase"].z)
        step = then[side + "ToeBase"] - now[side + "ToeBase"]
        speeds.append(-step.dot(FORWARD) * clip.fps)
    speeds.sort()
    return max(speeds[len(speeds) // 2], 0.1)


def extract(clip, spec, gait):
    """Returns (samples, real seconds per loop, ground speed in recording units per second)."""
    rest_turn = Quaternion()
    features = clip.features(rest_turn)
    if gait:
        # Judge poses with the walking direction pointing forward.
        travel = clip.pose(clip.last)[0]["Hips"] - clip.pose(clip.first)[0]["Hips"]
        if spec.get("loop"):  # a game clip that is already one seamless loop, travelling or walking on the spot
            a, b = clip.first, clip.last
        else:
            features = clip.features(yaw_between(Vector((travel.x, travel.y, 0.0))))
            lo, hi = (int(round(s * clip.fps)) for s in spec["cycle_seconds"])
            a, b = find_cycle(clip, features, lo, hi)
        move = clip.pose(b)[0]["Hips"] - clip.pose(a)[0]["Hips"]
        move.z = 0.0
        in_place = move.length < 0.3 * clip.leg
        turn = Quaternion() if in_place else yaw_between(move)
        if in_place:
            move = FORWARD * planted_speed(clip, a, b) * ((b - a) / clip.fps)
        count = 32
    else:
        length = int(spec["seconds"] * MOCAP_FPS)
        a, b = find_still(clip, features, length)
        move = Vector()
        look = Vector()
        for f in range(a, b + 1, 10):
            ahead = clip.pose(f)[1]["Hips"] @ FORWARD
            look += Vector((ahead.x, ahead.y, 0.0))
        turn = yaw_between(look)
        count = int(spec["seconds"] * 30)
    seconds = (b - a) / clip.fps
    start = clip.pose(a)[0]["Hips"].copy()
    drift = clip.pose(b)[0]["Hips"] - start
    drift.z = 0.0
    centre = Vector()
    if not gait:
        for i in range(count):
            centre += clip.pose(a + (b - a) * i / count)[0]["Hips"] - start
        centre /= count
        centre.z = 0.0
        drift = Vector()
    samples = []
    for i in range(count + 1):
        heads, deltas = clip.pose(a + (b - a) * i / count)
        p = heads["Hips"] - start - drift * (i / count) - centre
        p = turn @ Vector((p.x, p.y, 0.0))
        p.z = heads["Hips"].z
        rot = {name: turn @ d for name, d in deltas.items()}  # turn the whole pose to face forward
        left = turn @ (heads["LeftFoot"] - heads["Hips"])
        samples.append({"rot": rot, "hips": p, "left_foot_forward": left.dot(FORWARD)})
    close_loop(samples)
    if gait:
        # Start every gait at the same moment (left foot furthest forward) so they blend.
        body = samples[:-1]
        k = max(range(count), key=lambda i: body[i]["left_foot_forward"])
        body = body[k:] + body[:k]
        samples = body + [body[0]]
    speed = move.length / seconds if gait else 0.0
    return samples, seconds, speed


# finger: bend at each joint (degrees), share of the spread to close towards the middle finger
FINGERS = (("Thumb", (4, 8, 8), 0.4), ("Index", (8, 16, 10), 0.75), ("Middle", (11, 20, 12), 0.0),
           ("Ring", (14, 22, 14), 0.75), ("Pinky", (16, 24, 16), 0.75))


def relaxed_fingers(rig):
    """Local rotations that close and curl the fingers as a resting hand does."""
    bones = rig.data.bones
    out = {}

    def along(bone):
        return (bone.tail_local - bone.head_local).normalized()

    for side in ("Left", "Right"):
        hand = bones[side + "Hand"].head_local
        palm = (bones[side + "HandIndex1"].head_local - hand).cross(bones[side + "HandPinky1"].head_local - hand)
        palm.normalize()
        if palm.z > 0:
            palm.negate()
        for finger, angles, close in FINGERS:
            for joint, angle in enumerate(angles, 1):
                bone = bones.get(f"{side}Hand{finger}{joint}")
                if bone is None:
                    continue
                direction = along(bone)
                axis = direction.cross(palm)
                if axis.length < 1e-4:
                    continue
                turn = Quaternion(axis.normalized(), math.radians(angle))
                middle = bones.get(f"{side}Hand{'Index' if finger == 'Thumb' else 'Middle'}1")
                if joint == 1 and close and middle is not None:
                    gather = direction.rotation_difference(along(middle))
                    turn = turn @ Quaternion().slerp(gather, close)
                rest = bone.matrix_local.to_quaternion()
                out[bone.name] = rest.inverted() @ turn @ rest
    return out


def head_angles(rotations):
    """Average (turn, nod, tilt) of the head in degrees: 0 is level and straight ahead."""
    ahead = sum((q @ FORWARD for q in rotations), Vector()).normalized()
    up = sum((q @ UP for q in rotations), Vector()).normalized()
    return (math.degrees(math.atan2(ahead.x, -ahead.y)),
            math.degrees(math.asin(max(-1.0, min(1.0, ahead.z)))),
            math.degrees(math.atan2(up.x, up.z)))


def level_gaze(samples, pitch_goal, keep=0.2):
    """Rotations that stop the character staring at the floor, off to one side or askew.

    Recordings often have the performer watching their feet, looking at someone or holding
    their head on one side. This moves the average head direction to straight ahead and
    slightly down, and upright; the natural small movements stay in place.
    """
    heads = [s["rot"]["Head"] for s in samples]
    yaw, pitch, _ = head_angles(heads)
    turn = Quaternion(UP, math.radians(yaw * keep - yaw))
    lift = Quaternion((1.0, 0.0, 0.0), math.radians(pitch - pitch_goal))
    aim = lift @ turn
    tilt = head_angles([aim @ q for q in heads])[2]
    upright = Quaternion((0.0, 1.0, 0.0), math.radians(tilt * keep - tilt))
    return upright @ aim


def calm(samples, bones, keep):
    """Shrinks the movement of the given joints towards their average (keep 1 changes nothing)."""
    for bone in bones:
        first = samples[0]["rot"][bone]
        total = [0.0, 0.0, 0.0, 0.0]
        for s in samples:
            q = s["rot"][bone]
            sign = 1.0 if q.dot(first) >= 0 else -1.0
            total = [t + sign * c for t, c in zip(total, q)]
        mean = Quaternion(total).normalized()
        for s in samples:
            s["rot"][bone] = mean.slerp(s["rot"][bone], keep)


def bake(rig, clip, name, samples, arm_out_degrees, gaze_pitch=-4.0, level=True):
    """Writes the samples to a new action on our skeleton. Returns (action, scale).

    With level=False the head is left exactly as recorded (fighting looks at the opponent, not at the horizon).
    """
    bones = rig.data.bones
    order = sorted(bones, key=lambda b: len(b.parent_recursive))
    rest = {b.name: b.matrix_local.to_quaternion() for b in bones}
    align = {}
    for b in bones:
        a = Quaternion()
        source = clip.bone_map.get(b.name)
        if b.name in clip.aligned:
            a = (b.tail_local - b.head_local).normalized().rotation_difference(clip.rest_dir[source])
        align[b.name] = a
    for name, limb in clip.follows.items():  # a hand turns with the forearm it hangs from
        align[name] = align[limb]
    leg = bones["Hips"].head_local.z - min(bones["LeftToeBase"].head_local.z, bones["RightToeBase"].head_local.z)
    scale = leg / clip.leg
    fingers = relaxed_fingers(rig)
    gaze = level_gaze(samples, gaze_pitch) if level else Quaternion()
    # the neck takes half the correction, and is then straightened if it still leans sideways
    neck_share = Quaternion().slerp(gaze, 0.5)
    if level:
        lean = head_angles([neck_share @ s["rot"][clip.bone_map["Neck"]] for s in samples])[2]
        neck_share = Quaternion((0.0, 1.0, 0.0), math.radians(-0.8 * lean)) @ neck_share
        before = head_angles([s["rot"]["Head"] for s in samples])
        after = head_angles([gaze @ s["rot"]["Head"] for s in samples])
        print("HEAD %s turn/nod/tilt %.0f/%.0f/%.0f -> %.0f/%.0f/%.0f degrees" % (name, *before, *after))
    arm_out = {"Left": Quaternion((0.0, 1.0, 0.0), math.radians(-arm_out_degrees)),
               "Right": Quaternion((0.0, 1.0, 0.0), math.radians(arm_out_degrees))}
    rig.animation_data_create()
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data.action = action
    previous = {}
    for frame, s in enumerate(samples, 1):
        posed = {}
        for b in order:
            parent = b.parent.name if b.parent else None
            carried = posed[parent] @ rest[parent].inverted() @ rest[b.name] if parent else rest[b.name]
            source = clip.bone_map.get(b.name)
            if source:
                want = s["rot"][source] @ align[b.name] @ rest[b.name]
                for side in ("Left", "Right"):
                    if b.name in (side + "Arm", side + "ForeArm"):
                        want = arm_out[side] @ want
                if b.name == "Head":
                    want = gaze @ want
                elif b.name == "Neck":
                    want = neck_share @ want
            else:
                want = carried @ fingers.get(b.name, Quaternion())
            posed[b.name] = want
            local = carried.inverted() @ want
            if b.name in previous:
                local.make_compatible(previous[b.name])
            previous[b.name] = local
            pb = rig.pose.bones[b.name]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = local
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            if b.name == "Hips":
                target = Vector((b.head_local.x + s["hips"].x * scale, b.head_local.y + s["hips"].y * scale,
                                 s["hips"].z * scale))
                pb.location = rest["Hips"].inverted() @ (target - b.head_local)
                pb.keyframe_insert("location", frame=frame)
    return action, scale


FOOT_POINTS = ("LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase")


def foot_tracks(rig, frames):
    tracks = {n: [] for n in FOOT_POINTS}
    for f in range(1, frames + 1):
        bpy.context.scene.frame_set(f)
        for n in FOOT_POINTS:
            tracks[n].append(rig.pose.bones[n].head.copy())
    return tracks


def ground(rig, action, frames):
    """Lifts or lowers the whole animation so the lowest foot touches the floor."""
    rig.animation_data.action = action
    tracks = foot_tracks(rig, frames)
    lows = [min(tracks[n][i].z - rig.data.bones[n].head_local.z for n in FOOT_POINTS) for i in range(frames)]
    lows.sort()
    offset = -lows[len(lows) // 20]  # ignore the very lowest 5 percent
    rest = rig.data.bones["Hips"].matrix_local.to_quaternion()
    shift = rest.inverted() @ Vector((0.0, 0.0, offset))
    hips = rig.pose.bones["Hips"]
    for f in range(1, frames + 1):
        bpy.context.scene.frame_set(f)
        hips.location = hips.location + shift
        hips.keyframe_insert("location", frame=f)
    return offset


def foot_slide(rig, action, frames, seconds, speed):
    """Average speed (m/s) at which a planted foot skates over the floor. Lower is better."""
    rig.animation_data.action = action
    tracks = foot_tracks(rig, frames)
    dt = seconds / (frames - 1)
    errors = []
    for n in ("LeftToeBase", "RightToeBase"):
        low = min(p.z for p in tracks[n])
        for i in range(1, frames - 1):
            if tracks[n][i].z < low + 0.02:
                v = (tracks[n][i + 1] - tracks[n][i - 1]) / (2 * dt)
                # In place, a planted foot should travel backwards (+Y) at the ground speed.
                errors.append(math.hypot(v.x, v.y - speed))
    return sum(errors) / len(errors) if errors else 0.0
