"""Puts recorded clips from the Quaternius Universal Animation Library (CC0) onto our character.

Used by build.py (to add the pistol clips to hero.glb) and by tools/view/retarget_probe.py (to look at them).

How it works, in plain words: both skeletons are standing in a resting pose, but they rest differently (theirs hold the
arms straight out, ours let them hang). For every bone we line our resting pose up with theirs (turn each of our bones so it
points where theirs points), and then, for every frame, we give our bone the same turn in the world that their bone makes.
The hips are moved by the same amount, scaled by how tall each character is.
"""
import bpy
from mathutils import Matrix

CLIPS = {   # our clip name -> clip name in the Quaternius library
    "pistol_idle": "Pistol_Idle_Loop",
    "pistol_aim": "Pistol_Aim_Neutral",
    "pistol_aim_up": "Pistol_Aim_Up",
    "pistol_aim_down": "Pistol_Aim_Down",
    "pistol_shoot": "Pistol_Shoot",
    "pistol_reload": "Pistol_Reload",
}

PAIRS = [("Hips", "pelvis"), ("Spine", "spine_01"), ("Spine1", "spine_02"), ("Spine2", "spine_03"),
         ("Neck", "neck_01"), ("Head", "Head")]
for _side, _s in (("Left", "l"), ("Right", "r")):
    PAIRS += [(_side + "Shoulder", "clavicle_" + _s), (_side + "Arm", "upperarm_" + _s),
              (_side + "ForeArm", "lowerarm_" + _s), (_side + "Hand", "hand_" + _s),
              (_side + "UpLeg", "thigh_" + _s), (_side + "Leg", "calf_" + _s),
              (_side + "Foot", "foot_" + _s), (_side + "ToeBase", "ball_" + _s)]
    for _fh, _fs in (("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Pinky", "pinky"), ("Thumb", "thumb")):
        for _k in (1, 2, 3):
            PAIRS.append((_side + "Hand" + _fh + str(_k), _fs + "_0" + str(_k) + "_" + _s))
PREFERRED = {"Hips": "Spine", "Spine2": "Neck", "LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1",
             "pelvis": "spine_01", "spine_03": "neck_01", "hand_l": "middle_01_l", "hand_r": "middle_01_r",
             "Spine": "Spine1", "spine_01": "spine_02"}
_MAPPED = {n for pair in PAIRS for n in pair}


def import_library(glb_path):
    """Imports the library file; returns (its skeleton object, list of everything it brought in)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    objs = [o for o in bpy.data.objects if o not in before]
    return next(o for o in objs if o.type == "ARMATURE"), objs


class Retargeter:
    def __init__(self, hero, src):
        self.hero, self.src = hero, src
        if any(abs(a - b) > 1e-4 for ra, rb in zip(hero.matrix_world, Matrix.Identity(4)) for a, b in zip(ra, rb)):
            raise RuntimeError("the character's skeleton object must sit at the origin, unturned and unscaled")
        self.tmap = dict(PAIRS)
        self.rest_h = {b.name: hero.matrix_world @ b.matrix_local for b in hero.data.bones}
        self.rest_s = {b.name: src.matrix_world @ b.matrix_local for b in src.data.bones}
        self.ref_rot = {}
        for t, s in PAIRS:
            swing = self._dir(hero, t).rotation_difference(self._dir(src, s)).to_matrix()
            self.ref_rot[t] = swing @ self.rest_h[t].to_3x3()
        self.scale = self.rest_h["Hips"].translation.z / self.rest_s["pelvis"].translation.z
        self.order = []
        def visit(b):
            self.order.append(b.name)
            for c in b.children:
                visit(c)
        for b in hero.data.bones:
            if b.parent is None:
                visit(b)

    @staticmethod
    def _dir(rig, name):
        b = rig.data.bones[name]
        kids = list(b.children)
        pref = PREFERRED.get(name)
        if pref and pref in rig.data.bones:
            kids = [rig.data.bones[pref]]
        if kids:
            k = next((c for c in kids if c.name in _MAPPED), kids[0])
            v = k.head_local - b.head_local
        elif b.parent:
            v = b.head_local - b.parent.head_local
        else:
            v = b.tail_local - b.head_local
        return (rig.matrix_world.to_3x3() @ v).normalized()

    def run(self, name, src_action, scene=None, first_frame=1):
        """Makes a new action `name` on our skeleton that does what `src_action` does on theirs."""
        scene = scene or bpy.context.scene
        hero, src = self.hero, self.src
        src.animation_data_create().action = src_action
        new = bpy.data.actions.new(name)
        new.use_fake_user = True
        hero.animation_data_create().action = new
        f0, f1 = (int(round(x)) for x in src_action.frame_range)
        previous = {}
        for f in range(f0, f1 + 1):
            scene.frame_set(f)
            key = f - f0 + first_frame
            world = {}
            for bname in self.order:
                b = hero.data.bones[bname]
                pb = hero.pose.bones[bname]
                base = world[b.parent.name] @ (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local.copy()
                if bname in self.tmap:
                    sname = self.tmap[bname]
                    sp = src.pose.bones[sname]
                    turn = (src.matrix_world @ sp.matrix).to_3x3() @ self.rest_s[sname].to_3x3().inverted()
                    rot = turn @ self.ref_rot[bname]
                    pos = base.translation
                    if bname == "Hips":
                        moved = (src.matrix_world @ sp.matrix).translation - self.rest_s["pelvis"].translation
                        pos = self.rest_h["Hips"].translation + moved * self.scale
                    want = Matrix.Translation(pos) @ rot.to_4x4()
                else:
                    want = base
                basis = base.inverted() @ want
                world[bname] = want
                pb.rotation_mode = "QUATERNION"
                q = basis.to_quaternion()
                if bname in previous:
                    q.make_compatible(previous[bname])     # neighbouring frames turn the short way round
                previous[bname] = q
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=key)
                if bname == "Hips":
                    pb.location = basis.to_translation()
                    pb.keyframe_insert("location", frame=key)
        return new, (f0, f1)

    def library_action(self, library_name):
        return bpy.data.actions[library_name]


def add_to_character(rig, glb_path, actions, scene=None):
    """Adds every clip in CLIPS to `actions` (a dict name -> action) and removes the library from the scene."""
    src, objs = import_library(glb_path)
    rt = Retargeter(rig, src)
    for ours, theirs in CLIPS.items():
        new, (f0, f1) = rt.run(ours, bpy.data.actions[theirs], scene)
        actions[ours] = new
        print("ANIMATION", ours, "from", theirs, "frames %d" % (f1 - f0 + 1), "hip scale %.3f" % rt.scale)
    # take the library out again so it is not exported with the character
    src.animation_data.action = None
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    for theirs in CLIPS.values():
        if theirs in bpy.data.actions:
            bpy.data.actions.remove(bpy.data.actions[theirs])
    return actions
