# Builds a human, rigs it with the CMU skeleton, transfers the busiest five seconds of a
# motion capture clip onto it and exports an animated glTF.
#   python -I retarget.py <mpfb source dir> <clip.bvh> <out.glb>
import bpy, sys, os, math, importlib, mathutils, tempfile, zipfile
from mathutils import Vector
mpfb_src, clip, out = sys.argv[1:4]
pack = os.path.join(tempfile.mkdtemp(), "mpfb.zip")
with zipfile.ZipFile(pack, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(mpfb_src):
        dirs[:] = [d for d in dirs if d != "__pycache__"]
        for f in files:
            z.write(os.path.join(root, f), os.path.relpath(os.path.join(root, f), mpfb_src))
bpy.ops.preferences.addon_refresh()
bpy.ops.extensions.package_install_files(filepath=pack, repo="user_default", enable_on_install=True)
name = "bl_ext.user_default.mpfb"
if name not in bpy.context.preferences.addons: bpy.ops.preferences.addon_enable(module=name)
HS = importlib.import_module(name + ".services.humanservice").HumanService
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
macro = {"gender": 1.0, "age": 0.5, "muscle": 0.85, "weight": 0.62, "proportions": 0.6, "height": 0.75, "cupsize": 0.5, "firmness": 0.5, "race": {"asian": 0.33, "caucasian": 0.33, "african": 0.34}}
h = HS.create_human(macro_detail_dict=macro)
rig = HS.add_builtin_rig(h, "cmu_mb")
print("RIG bones:", len(rig.data.bones))
before = set(bpy.data.objects)
bpy.ops.import_anim.bvh(filepath=clip, global_scale=0.056, use_fps_scale=False, update_scene_fps=False, update_scene_duration=False, axis_forward="-Z", axis_up="Y")
src = (set(bpy.data.objects) - before).pop()
shared = [b.name for b in src.data.bones if b.name in rig.pose.bones]
print("MATCHED bones:", len(shared), "of", len(src.data.bones))

# --- bake body shape, remove helper geometry, dress the character
bpy.context.view_layer.objects.active = h; h.select_set(True)
if h.data.shape_keys: bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
body = h.vertex_groups["body"].index
import bmesh
bm = bmesh.new(); bm.from_mesh(h.data); layer = bm.verts.layers.deform.active
bmesh.ops.delete(bm, geom=[v for v in bm.verts if body not in v[layer]], context="VERTS")
bm.to_mesh(h.data); bm.free()
for m in [m for m in h.modifiers if m.type != "ARMATURE"]: h.modifiers.remove(m)
def mat(n, c, r):
    m = bpy.data.materials.new(n); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = r; return m
h.data.materials.clear()
for m in [mat("skin", (0.30, 0.16, 0.10), 0.55), mat("shirt", (0.016, 0.02, 0.014), 0.9), mat("trousers", (0.006, 0.01, 0.022), 0.85), mat("boots", (0.004, 0.003, 0.002), 0.7)]:
    h.data.materials.append(m)
bones = {b.name for b in rig.data.bones}
shirt = {"Spine", "Spine1", "LowerBack", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm"}
legs = {"Hips", "LHipJoint", "RHipJoint", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"}
feet = {"LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"}
gname = {g.index: g.name for g in h.vertex_groups}
for p in h.data.polygons:
    w = {}
    for vi in p.vertices:
        for g in h.data.vertices[vi].groups:
            if gname[g.group] in bones: w[gname[g.group]] = w.get(gname[g.group], 0) + g.weight
    top = max(w, key=w.get) if w else "Head"
    p.material_index = 1 if top in shirt else 2 if top in legs else 3 if top in feet else 0
    p.use_smooth = True
# --- retarget
sc = bpy.context.scene
F0, F1 = int(src.animation_data.action.frame_range[0]), int(src.animation_data.action.frame_range[1])
step = 4; N = 150
def wpos(pb): return src.matrix_world @ pb.head
speeds, prev = [], None
for f in range(F0, F1 + 1, step):
    sc.frame_set(f); cur = [wpos(src.pose.bones[n]) - wpos(src.pose.bones["Hips"]) for n in ("LeftHand", "RightHand", "LeftFoot", "RightFoot")]
    speeds.append(sum((a - b).length for a, b in zip(cur, prev)) if prev else 0); prev = cur
best = max(range(0, len(speeds) - N), key=lambda i: sum(speeds[i:i + N]))
print("WINDOW start frame", F0 + best * step, "of", F1)
limbs = {s + n for s in ("Left", "Right") for n in ("Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")}
order = sorted(rig.data.bones, key=lambda b: len(b.parent_recursive))
q = lambda m: m.to_quaternion()
sq = q(src.matrix_world)
rest = {b.name: q(b.matrix_local) for b in rig.data.bones}
align = {}
for b in rig.data.bones:
    a = mathutils.Quaternion()
    if b.name in limbs and b.name in src.data.bones:
        sb = src.data.bones[b.name]
        a = (b.tail_local - b.head_local).rotation_difference(sq @ (sb.tail_local - sb.head_local))
    align[b.name] = a
sc.frame_set(F0 + best * step)
hips0 = wpos(src.pose.bones["Hips"]).copy()
src_leg = abs((src.matrix_world @ src.data.bones["Hips"].head_local).z - min((src.matrix_world @ src.data.bones[n].head_local).z for n in ("LeftToeBase", "RightToeBase")))
dst_leg = rig.data.bones["Hips"].head_local.z - min(rig.data.bones[n].head_local.z for n in ("LeftToeBase", "RightToeBase"))
scale = dst_leg / src_leg
ground = 1e9
for i in range(N):
    sc.frame_set(F0 + (best + i) * step)
    ground = min(ground, *(wpos(src.pose.bones[n]).z for n in ("LeftToeBase", "RightToeBase")))
rig.animation_data_create(); act = bpy.data.actions.new("boxing"); rig.animation_data.action = act
for i in range(N):
    sc.frame_set(F0 + (best + i) * step)
    posed = {}
    for b in order:
        pb = rig.pose.bones[b.name]; pb.rotation_mode = "QUATERNION"
        parent_delta = posed[b.parent.name] @ rest[b.parent.name].inverted() if b.parent else mathutils.Quaternion()
        carried = parent_delta @ rest[b.name]
        if b.name in src.pose.bones:
            sb = src.pose.bones[b.name]
            delta = (sq @ q(sb.matrix)) @ (sq @ q(src.data.bones[b.name].matrix_local)).inverted()
            want = delta @ align[b.name] @ rest[b.name]
        else:
            want = carried
        posed[b.name] = want
        pb.rotation_quaternion = carried.inverted() @ want
        pb.keyframe_insert("rotation_quaternion", frame=i + 1)
        if b.name == "Hips":
            hp = wpos(src.pose.bones["Hips"])
            target = Vector(((hp.x - hips0.x) * scale, (hp.y - hips0.y) * scale, (hp.z - ground) * scale))
            pb.location = rest["Hips"].inverted() @ (target - b.head_local)
            pb.keyframe_insert("location", frame=i + 1)
bpy.data.objects.remove(src)
for a in list(bpy.data.actions):
    if a != act: bpy.data.actions.remove(a)
sc.frame_start, sc.frame_end = 1, N; sc.render.fps = 30
for o in bpy.data.objects: o.select_set(o in (h, rig))
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", use_selection=True, export_animations=True)
print("EXPORT OK frames:", N, "vertices:", len(h.data.vertices))
