class_name CarBody
extends RefCounted
## The shape of a saloon car made from code: a painted shell drawn from its side view, dark glass, lamps and, for a
## car that is only parked, wheels. The front points to +Z, the ground is at y = 0.

const MODEL := "res://assets/city/car.glb"  ## an artist-made saloon, present only in private builds
const HALF := 0.9  ## half the width


static func make(colour: Color, with_wheels: bool) -> Node3D:
	var root := Node3D.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.metallic = 0.55
	paint.roughness = 0.34
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.6
	paint.clearcoat_roughness = 0.12
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.015, 0.02, 0.025)
	glass.metallic = 0.3
	glass.roughness = 0.06
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.012, 0.012, 0.012)
	black.roughness = 0.7
	# side view, (length, height): lower body with wheel arches, then the glass house and the roof
	var lower := PackedVector2Array([Vector2(2.25, 0.42), Vector2(2.28, 0.72), Vector2(2.12, 0.88), Vector2(1.0, 1.02),
		Vector2(-1.5, 1.08), Vector2(-2.2, 1.0), Vector2(-2.28, 0.6), Vector2(-2.2, 0.36), Vector2(-1.83, 0.34),
		Vector2(-1.68, 0.68), Vector2(-1.38, 0.79), Vector2(-1.08, 0.68), Vector2(-0.93, 0.34), Vector2(0.93, 0.34),
		Vector2(1.08, 0.68), Vector2(1.38, 0.79), Vector2(1.68, 0.68), Vector2(1.83, 0.34), Vector2(2.14, 0.34)])
	_slab(root, lower, HALF, paint)
	_slab(root, PackedVector2Array([Vector2(1.02, 1.0), Vector2(0.42, 1.45), Vector2(-0.95, 1.47), Vector2(-1.62, 1.06)]), HALF - 0.09, glass)
	_slab(root, PackedVector2Array([Vector2(0.48, 1.42), Vector2(0.3, 1.52), Vector2(-0.85, 1.54), Vector2(-1.02, 1.44)]), HALF - 0.08, paint)
	for z: float in [-0.25, -1.0, 0.55]:  # door pillars
		for side: float in [-1.0, 1.0]:
			_cube(root, Vector3(0.03, 0.45, 0.07), Vector3(side * (HALF - 0.085), 1.24, z), paint)
	for side: float in [-1.0, 1.0]:
		_cube(root, Vector3(0.22, 0.13, 0.12), Vector3(side * (HALF + 0.09), 1.08, 0.92), paint)  # mirrors
		_cube(root, Vector3(0.012, 0.6, 0.012), Vector3(side * (HALF + 0.004), 0.72, 0.22), black)  # door seams
		_cube(root, Vector3(0.012, 0.6, 0.012), Vector3(side * (HALF + 0.004), 0.72, -0.82), black)
		_cube(root, Vector3(0.03, 0.035, 0.18), Vector3(side * (HALF + 0.012), 0.92, -0.05), black)  # handles
		_cube(root, Vector3(0.42, 0.13, 0.06), Vector3(side * 0.6, 0.74, 2.27), _lamp(Color(1.0, 0.95, 0.82), 2.5))
		_cube(root, Vector3(0.4, 0.14, 0.06), Vector3(side * 0.62, 0.86, -2.25), _lamp(Color(0.8, 0.02, 0.01), 1.2))
	_cube(root, Vector3(0.7, 0.22, 0.05), Vector3(0.0, 0.62, 2.29), black)  # grille
	_cube(root, Vector3(1.84, 0.2, 0.2), Vector3(0.0, 0.43, 2.19), black)  # bumpers
	_cube(root, Vector3(1.84, 0.2, 0.2), Vector3(0.0, 0.43, -2.19), black)
	_cube(root, Vector3(0.52, 0.12, 0.02), Vector3(0.0, 0.5, -2.3), _lamp(Color(0.75, 0.6, 0.05), 0.15))  # plate
	if with_wheels:
		for x: float in [-0.8, 0.8]:
			for z: float in [-1.38, 1.38]:
				var one := wheel()
				one.position = Vector3(x, 0.34, z)
				root.add_child(one)
	return root


static func wheel() -> Node3D:
	var root := Node3D.new()
	for part: Array in [[0.34, 0.24, Color(0.01, 0.01, 0.01), 0.9, 0.0], [0.23, 0.25, Color(0.45, 0.45, 0.47), 0.35, 0.8], [0.07, 0.27, Color(0.05, 0.05, 0.05), 0.5, 0.5]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[0]
		mesh.height = part[1]
		mesh.radial_segments = 28
		var m := StandardMaterial3D.new()
		m.albedo_color = part[2]
		m.roughness = part[3]
		m.metallic = part[4]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = m
		node.rotation.z = PI / 2.0
		root.add_child(node)
	for k in 5:  # spokes, so the turning shows
		for x: float in [-0.128, 0.128]:
			var spoke := _cube(root, Vector3(0.01, 0.2, 0.05), Vector3(x, 0.0, 0.0), null)
			spoke.rotation.x = TAU * k / 5.0
			spoke.position = Vector3(x, 0.0, 0.0) + Basis(Vector3.RIGHT, TAU * k / 5.0) * Vector3(0.0, 0.11, 0.0)
	return root


static func _lamp(colour: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m


static func _cube(root: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	root.add_child(node)
	return node


## The side view pushed out to both sides, its long edges rounded in a little.
static func _slab(root: Node3D, profile: PackedVector2Array, half: float, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector2.ZERO
	for p in profile:
		centre += p / profile.size()
	var rings: Array = []
	for layer: Array in [[-half, 0.05], [-half + 0.09, 0.0], [half - 0.09, 0.0], [half, 0.05]]:
		var ring: Array[Vector3] = []
		for p in profile:
			var q := p + (centre - p).normalized() * float(layer[1])
			ring.append(Vector3(float(layer[0]), q.y, q.x))
		rings.append(ring)
	var triangles := Geometry2D.triangulate_polygon(profile)
	for cap: Array in [[0, Vector3.LEFT], [3, Vector3.RIGHT]]:
		for i in range(0, triangles.size(), 3):
			var a: Vector3 = rings[cap[0]][triangles[i]]
			var b: Vector3 = rings[cap[0]][triangles[i + 1]]
			var c: Vector3 = rings[cap[0]][triangles[i + 2]]
			_triangle(tool, a, b, c, cap[1])
	var turning := 1.0 if Geometry2D.is_polygon_clockwise(profile) else -1.0
	for r in rings.size() - 1:
		for i in profile.size():
			var j := (i + 1) % profile.size()
			var edge := profile[j] - profile[i]
			var normal := Vector3(0.0, edge.x, -edge.y).normalized() * -turning
			_triangle(tool, rings[r][i], rings[r][j], rings[r + 1][j], normal)
			_triangle(tool, rings[r][i], rings[r + 1][j], rings[r + 1][i], normal)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	root.add_child(node)


## A triangle facing `outward`, whichever way round its corners were given.
static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var face := (c - a).cross(b - a)  # Godot's front faces wind clockwise
	if face.length() < 1e-7:
		return
	if face.dot(outward) < 0.0:
		var t := b
		b = c
		c = t
		face = -face
	for p: Vector3 in [a, b, c]:
		tool.set_normal(face.normalized())
		tool.add_vertex(p)
