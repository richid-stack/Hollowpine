import bpy, bmesh, math, random, sys
from mathutils import Vector, noise, Matrix
out = sys.argv[1]; random.seed(11)
def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def obj(name, bm, mats):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    for m in mats: me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
    return o
def export(name):
    bpy.ops.export_scene.gltf(filepath=f"{out}/{name}.glb", export_format="GLB")
    tris = sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(name, "triangles:", tris)
for i in range(3):
    clear(); bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1)
    off = Vector((i*7.3, i*3.1, i*5.7))
    for v in bm.verts:
        p = v.co.copy()
        d = 0.55*noise.fractal(p*0.9+off, 1.0, 2.0, 4) + 0.12*noise.fractal(p*3.5+off, 0.8, 2.0, 4)
        cell = noise.voronoi(p*1.6+off)[0]
        v.co = p*(1+d*0.6 - 0.22*(cell[1]-cell[0]))
        v.co.z *= 0.68
    for f in bm.faces: f.smooth = True
    obj("rock", bm, ["rock"]); export(f"rock{i}")
def tube(bm, uv, rings, segs, mat):
    rows = []
    for c, r, v in rings:
        rows.append([bm.verts.new(c + Vector((math.cos(a)*r, math.sin(a)*r, 0))) for a in [2*math.pi*k/segs for k in range(segs)]])
    for j in range(len(rows)-1):
        for k in range(segs):
            f = bm.faces.new((rows[j][k], rows[j][(k+1)%segs], rows[j+1][(k+1)%segs], rows[j+1][k])); f.material_index = mat; f.smooth = True
            for loop, (uu, vv) in zip(f.loops, [(k, j), (k+1, j), (k+1, j+1), (k, j+1)]):
                loop[uv].uv = (uu/segs*2, rings[vv][2])
for i in range(3):
    clear(); bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    H = 9 + i*1.6
    tube(bm, uv, [(Vector((random.uniform(-.03,.03), random.uniform(-.03,.03), H*t)), 0.26*(1-t)**0.8+0.015 + (0.12 if t == 0 else 0), H*t/2) for t in [k/14 for k in range(15)]], 14, 0)
    n = 330
    for b in range(n):
        t = b/n; z = H*(0.16+0.84*t); length = (1-t)**0.75*2.7+0.45
        a = b*2.39996 + random.uniform(-.2, .2); droop = random.uniform(0.18, 0.42)*(1-t*0.7)
        d = Vector((math.cos(a), math.sin(a), 0)); side = Vector((-d.y, d.x, 0))
        roll = random.uniform(-1.1, 1.1); w = length*0.22
        pts = []
        for k in range(5):
            u = k/4
            c = Vector((0, 0, z)) + d*(length*u) + Vector((0, 0, -droop*length*math.sin(u*2.2)*0.55 + 0.12*length*u*u))
            s = (side + Vector((0, 0, math.sin(roll))))*w
            pts.append((bm.verts.new(c - s), bm.verts.new(c + Vector((0, 0, 0.07*w))), bm.verts.new(c + s), u))
        for k in range(4):
            p, q = pts[k], pts[k+1]
            for l, r, v0, v1 in ((0, 1, 0, .5), (1, 2, .5, 1)):
                f = bm.faces.new((p[l], q[l], q[r], p[r])); f.material_index = 1; f.smooth = True
                for loop, c in zip(f.loops, [(p[3], v0), (q[3], v0), (q[3], v1), (p[3], v1)]): loop[uv].uv = c
    obj("pine", bm, ["bark", "needles"]); export(f"pine{i}")
# fallen log
clear(); bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
tube(bm, uv, [(Vector((0.05*math.sin(k), 0.04*math.cos(k*1.7), k*0.35)), 0.34-0.005*k + 0.02*random.random(), k*0.35/1.5) for k in range(13)], 20, 0)
bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi/2, 3, "Y"))
obj("log", bm, ["bark"]); export("log")
