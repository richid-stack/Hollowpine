class_name GripSolid
extends RefCounted
## A grid of distances to a gun's surface, negative inside, in the gun's own space.

var origin := Vector3.ZERO
var step := 0.0025
var nx := 0
var ny := 0
var nz := 0
var data := PackedFloat32Array()
var capsules: Array = []  ## [from, to, radius] in the gun's space: other things that are solid (the other hand's fingers)

func at(p: Vector3) -> float:
	var best := _grid(p)
	for c: Array in capsules:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t) - float(c[2]))
	return best

func _grid(p: Vector3) -> float:
	var f := (p - origin) / step
	var x := int(floorf(f.x))
	var y := int(floorf(f.y))
	var z := int(floorf(f.z))
	if x < 0 or y < 0 or z < 0 or x >= nx - 1 or y >= ny - 1 or z >= nz - 1:
		var c := Vector3(clampf(f.x, 0.0, nx - 1.0), clampf(f.y, 0.0, ny - 1.0), clampf(f.z, 0.0, nz - 1.0))
		return (f - c).length() * step + 0.03
	var tx := f.x - x
	var ty := f.y - y
	var tz := f.z - z
	var i := (z * ny + y) * nx + x
	var sxy := nx * ny
	var c00 := data[i] * (1.0 - tx) + data[i + 1] * tx
	var c10 := data[i + nx] * (1.0 - tx) + data[i + nx + 1] * tx
	var c01 := data[i + sxy] * (1.0 - tx) + data[i + sxy + 1] * tx
	var c11 := data[i + sxy + nx] * (1.0 - tx) + data[i + sxy + nx + 1] * tx
	return (c00 * (1.0 - ty) + c10 * ty) * (1.0 - tz) + (c01 * (1.0 - ty) + c11 * ty) * tz

## Builds it from triangles (three points each).
static func from_triangles(tris: PackedVector3Array, grid_step: float, pad: float) -> GripSolid:
	var s := GripSolid.new()
	s.step = grid_step
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for p in tris:
		lo = lo.min(p)
		hi = hi.max(p)
	s.origin = lo - Vector3(pad, pad, pad)
	var span := (hi - lo + Vector3(pad, pad, pad) * 2.0) / grid_step
	s.nx = int(ceilf(span.x)) + 1
	s.ny = int(ceilf(span.y)) + 1
	s.nz = int(ceilf(span.z)) + 1
	var n := s.nx * s.ny * s.nz
	var surface := PackedByteArray()
	surface.resize(n)
	# the surface, as voxels: sample every triangle at half-voxel spacing
	for t in range(0, tris.size() - 2, 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var longest := maxf((b - a).length(), maxf((c - a).length(), (c - b).length()))
		var k := maxi(1, int(ceilf(longest / (grid_step * 0.5))))
		for i in k + 1:
			for j in k + 1 - i:
				var p := a + (b - a) * (float(i) / k) + (c - a) * (float(j) / k)
				var q := (p - s.origin) / grid_step
				surface[(int(roundf(q.z)) * s.ny + int(roundf(q.y))) * s.nx + int(roundf(q.x))] = 1
	# distance from every voxel to the nearest surface voxel (exact, one axis at a time)
	var d2 := PackedFloat32Array()
	d2.resize(n)
	for i in n:
		d2[i] = 0.0 if surface[i] == 1 else 1e9
	var longest_axis := maxi(s.nx, maxi(s.ny, s.nz))
	var line := PackedFloat32Array()
	var out := PackedFloat32Array()
	var v := PackedInt32Array()
	var z := PackedFloat32Array()
	line.resize(longest_axis)
	out.resize(longest_axis)
	v.resize(longest_axis)
	z.resize(longest_axis + 1)
	for axis in 3:
		var m := [s.nx, s.ny, s.nz][axis] as int
		var stride := [1, s.nx, s.nx * s.ny][axis] as int
		var outer_a := [s.ny, s.nx, s.nx][axis] as int
		var outer_b := [s.nz, s.nz, s.ny][axis] as int
		var stride_a := [s.nx, 1, 1][axis] as int
		var stride_b := [s.nx * s.ny, s.nx * s.ny, s.nx][axis] as int
		for ob in outer_b:
			for oa in outer_a:
				var base := oa * stride_a + ob * stride_b
				for q in m:
					line[q] = d2[base + q * stride]
				_line_distance(line, m, out, v, z)
				for q in m:
					d2[base + q * stride] = out[q]
	# which voxels are outside: fill inwards from the edge of the grid, not crossing the surface
	var outside := PackedByteArray()
	outside.resize(n)
	var queue := PackedInt32Array()
	queue.resize(n)
	var head := 0
	var tail := 0
	for zz in s.nz:
		for yy in s.ny:
			for xx in s.nx:
				if xx == 0 or yy == 0 or zz == 0 or xx == s.nx - 1 or yy == s.ny - 1 or zz == s.nz - 1:
					var i := (zz * s.ny + yy) * s.nx + xx
					if surface[i] == 0 and outside[i] == 0:
						outside[i] = 1
						queue[tail] = i
						tail += 1
	var sxy := s.nx * s.ny
	while head < tail:
		var i := queue[head]
		head += 1
		var x := i % s.nx
		var y := (i / s.nx) % s.ny
		var zq := i / sxy
		for nb: int in [-1, 1, -s.nx, s.nx, -sxy, sxy]:
			var j: int = i + nb
			if j < 0 or j >= n:
				continue
			# do not wrap round the edges of a row or a layer
			if nb == -1 and x == 0 or nb == 1 and x == s.nx - 1 or nb == -s.nx and y == 0 or nb == s.nx and y == s.ny - 1:
				continue
			if nb == -sxy and zq == 0 or nb == sxy and zq == s.nz - 1:
				continue
			if surface[j] == 0 and outside[j] == 0:
				outside[j] = 1
				queue[tail] = j
				tail += 1
	s.data.resize(n)
	for i in n:
		var dist := maxf(sqrt(d2[i]) - 0.45, 0.0) * grid_step
		s.data[i] = dist if outside[i] == 1 else -dist
	return s

## One-axis step of the exact distance transform (Felzenszwalb and Huttenlocher).
static func _line_distance(f: PackedFloat32Array, m: int, d: PackedFloat32Array, v: PackedInt32Array, z: PackedFloat32Array) -> void:
	var k := 0
	v[0] = 0
	z[0] = -1e20
	z[1] = 1e20
	for q in range(1, m):
		var s := 0.0
		while true:
			var p := v[k]
			s = ((f[q] + float(q * q)) - (f[p] + float(p * p))) / float(2 * q - 2 * p)
			if s <= z[k]:
				k -= 1
			else:
				break
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = 1e20
	k = 0
	for q in m:
		while z[k + 1] < q:
			k += 1
		var dq := q - v[k]
		d[q] = float(dq * dq) + f[v[k]]


## The triangles of a gun model's meshes (the rail light's lens left out), in the gun's own space.
static func gun_triangles(gun: Node3D) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for node: Node in gun.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.name == "Lens":
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != gun and n != null:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for p in mi.mesh.get_faces():
			tris.append(xf * p)
	return tris


## The character's skin points that follow the hands, by bone name, each in its bone's own frame (so that a bone's pose
## moves them): the real skin, for working out what touches what.
static func hand_points(model: Node) -> Dictionary:
	var wanted := {}
	for side: String in ["Left", "Right"]:
		wanted[side + "Hand"] = true
		for finger: String in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			for j in [1, 2, 3]:
				wanted["%sHand%s%d" % [side, finger, j]] = true
	var points := {}
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.skin == null or mesh_node.name == "Hair":
			continue
		for surface in mesh_node.mesh.get_surface_count():
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(verts.size(), 1)
			for i in verts.size():
				var best := 0
				for k in per:
					if weights[i * per + k] > weights[i * per + best]:
						best = k
				if weights[i * per + best] < 0.5:
					continue
				var bind := bones[i * per + best]
				var bone_name := mesh_node.skin.get_bind_name(bind)
				if not wanted.has(bone_name):
					continue
				var list: PackedVector3Array = points.get(bone_name, PackedVector3Array())
				list.append(mesh_node.skin.get_bind_pose(bind) * verts[i])
				points[bone_name] = list
	return points
