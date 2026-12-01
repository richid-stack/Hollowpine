class_name Yard
extends Node3D
## Lays out the test area: a walled industrial yard with a warehouse, containers and clutter.
## The play area runs from x -20 to 20 and z -24 (north) to 24 (south).

const PROPS := "res://assets/props/%s.glb"
const SPAWN := Vector3(0.0, 0.02, 12.0)

const RED := Color(0.27, 0.055, 0.035)
const TEAL := Color(0.035, 0.15, 0.17)
const OCHRE := Color(0.42, 0.22, 0.03)
const BLUE := Color(0.045, 0.085, 0.2)
const SAGE := Color(0.13, 0.19, 0.13)
const GREY := Color(0.24, 0.24, 0.23)

var _meshes: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 77
	_ground()
	_boundary()
	_warehouse()
	_containers()
	_clutter()
	_lamps()
	_distance()
	_ground_cover()


func mesh_of(prop: String) -> Mesh:
	if not _meshes.has(prop):
		var scene: Node = (load(PROPS % prop) as PackedScene).instantiate()
		var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh := found.mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, Materials.named(mesh.surface_get_material(i).resource_name))
		scene.free()
		_meshes[prop] = mesh
	return _meshes[prop]


## Puts one prop in the yard. rot is in degrees; solid props block the player.
func place(prop: String, at: Vector3, yaw := 0.0, tint := Color(0, 0, 0, 0), tilt := Vector2.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_of(prop)
	node.position = at
	node.rotation_degrees = Vector3(tilt.x, yaw, tilt.y)
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	if tint.a > 0.0:
		node.set_instance_shader_parameter("instance_tint", tint)
	add_child(node)
	_make_solid(node, prop)
	return node


func _make_solid(node: MeshInstance3D, prop: String) -> void:
	match prop:
		"container", "pallet", "crate", "barrier", "skip", "pipes", "spool", "gate", "plank":
			if prop == "plank":
				return
			var bounds := node.mesh.get_aabb()
			_box(node, bounds.size, bounds.get_center())
		"wall":
			_box(node, Vector3(4.5, 2.9, 0.5), Vector3(0.0, 1.45, 0.0))
		"warehouse":
			_box(node, Vector3(22.2, 6.5, 9.15), Vector3(0.0, 3.25, 0.0))
			for x in [-6.55, -1.25]:
				_post(node, 0.1, 1.1, Vector3(x, 0.55, 4.95))
		"drum":
			_post(node, 0.3, 0.88, Vector3(0.0, 0.44, 0.0))
		"tyre":
			_post(node, 0.42, 0.22, Vector3(0.0, 0.11, 0.0))
		"bollard":
			_post(node, 0.09, 0.96, Vector3(0.0, 0.48, 0.0))
		"lamp_post":
			_post(node, 0.13, 5.0, Vector3(0.0, 2.5, 0.0))
		"pole":
			_post(node, 0.16, 9.0, Vector3(0.0, 4.5, 0.0))


func _body(parent: Node3D, shape: Shape3D, centre: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = centre
	body.add_child(collider)
	parent.add_child(body)


func _box(parent: Node3D, size: Vector3, centre: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(parent, shape, centre)


func _post(parent: Node3D, radius: float, height: float, centre: Vector3) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_body(parent, shape, centre)


func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(220.0, 220.0)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = Materials.ground()
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(node)
	_box(self, Vector3(220.0, 1.0, 220.0), Vector3(0.0, -0.5, 0.0))


func _boundary() -> void:
	for i in 10:
		place("wall", Vector3(-18.0 + 4.0 * i, 0.0, -24.0))
	for i in 12:
		var z := -22.0 + 4.0 * i
		place("wall", Vector3(-20.0, 0.0, z), 90.0)
		place("wall", Vector3(20.0, 0.0, z), -90.0)
	for x: float in [5.4, 9.4, 13.4, 17.8]:
		place("wall", Vector3(x, 0.0, 24.0), 180.0)
		place("wall", Vector3(-x, 0.0, 24.0), 180.0)
	place("gate", Vector3(0.0, 0.0, 24.0))


func _warehouse() -> void:
	var building := place("warehouse", Vector3(-4.0, 0.0, -18.7), 0.0, Color(0.09, 0.17, 0.2))
	_light(building, Vector3(3.37, 2.65, 4.85), Color(1.0, 0.7, 0.4), 2.2, 7.0, false)
	for x: float in [-11.2, 4.6, 6.6]:
		place("bollard", Vector3(x, 0.0, -13.1))


func _containers() -> void:
	place("container", Vector3(13.6, 0.0, -2.0), 90.0, RED)
	place("container", Vector3(13.5, 2.6, -2.5), 93.5, TEAL)
	place("container", Vector3(14.0, 0.0, 5.7), 87.0, OCHRE)
	place("container", Vector3(-14.8, 0.0, 2.6), 62.0, BLUE)
	place("container", Vector3(-17.0, 0.0, -7.8), 90.0, SAGE)
	place("container", Vector3(-16.9, 2.6, -7.5), 88.0, RED)
	place("container", Vector3(13.8, 0.0, -17.5), 12.0, GREY)


func _clutter() -> void:
	# drums by the personnel door
	for spot: Array in [[0.9, -13.4, SAGE], [1.6, -13.5, BLUE], [1.25, -12.8, SAGE], [10.8, -7.4, RED],
			[11.5, -7.9, OCHRE], [-12.2, 7.4, BLUE]]:
		place("drum", Vector3(spot[0], 0.0, spot[1]), _rng.randf_range(0.0, 360.0), spot[2])
	place("drum", Vector3(10.2, 0.29, -8.6), 25.0, OCHRE, Vector2(0.0, 90.0))
	for i in 5:
		place("pallet", Vector3(-9.4 + _rng.randf_range(-0.05, 0.05), 0.145 * i, -12.9), _rng.randf_range(-6.0, 6.0))
	for i in 2:
		place("pallet", Vector3(-7.9, 0.145 * i, -13.0), 84.0 + i * 7.0)
	place("pallet", Vector3(10.9, 0.0, 9.9), 31.0)
	place("crate", Vector3(10.9, 0.0, 1.2), 8.0)
	place("crate", Vector3(11.1, 0.0, 2.45), -13.0)
	place("crate", Vector3(11.0, 0.9, 1.65), 27.0)
	place("crate", Vector3(-11.6, 0.0, -12.4), 3.0)
	place("barrier", Vector3(-5.4, 0.0, 19.4), 2.0)
	place("barrier", Vector3(-3.1, 0.0, 19.6), 7.0)
	place("barrier", Vector3(5.2, 0.0, 20.4), -9.0)
	place("barrier", Vector3(-8.6, 0.0, 4.6), 74.0)
	place("barrier", Vector3(-9.4, 0.0, 6.8), 66.0)
	place("skip", Vector3(10.2, 0.0, -12.0), 78.0, Color(0.38, 0.27, 0.03))
	for i in 4:
		place("tyre", Vector3(-11.3 + _rng.randf_range(-0.08, 0.08), 0.21 * i, 10.2), _rng.randf_range(0.0, 90.0))
	place("tyre", Vector3(-10.3, 0.0, 10.9), 40.0)
	place("tyre", Vector3(-11.9, 0.0, 11.4), 10.0)
	place("pipes", Vector3(-18.4, 0.0, 13.0), 90.0)
	place("spool", Vector3(7.8, 0.0, 10.6), 34.0)
	place("spool", Vector3(-17.6, 0.0, -17.0), 80.0)
	for spot: Array in [[8.9, -10.1, 20.0], [-6.4, -12.6, 75.0], [12.4, 12.6, 130.0], [-13.0, 15.5, 40.0]]:
		place("plank", Vector3(spot[0], 0.0, spot[1]), spot[2])


func _light(parent: Node3D, at: Vector3, colour: Color, energy: float, reach: float, shadows: bool) -> void:
	var lamp := SpotLight3D.new()
	lamp.position = at
	lamp.rotation_degrees.x = -90.0
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.light_volumetric_fog_energy = 2.2
	lamp.spot_range = reach
	lamp.spot_angle = 64.0
	lamp.spot_angle_attenuation = 0.8
	lamp.shadow_enabled = shadows
	lamp.light_size = 0.12
	parent.add_child(lamp)


func _lamps() -> void:
	for spot: Array in [[-9.5, 8.5, 0.0, true], [10.6, 13.4, 180.0, false], [9.2, -9.6, 145.0, true],
			[-18.6, -2.0, 0.0, false]]:
		var post := place("lamp_post", Vector3(spot[0], 0.0, spot[1]), spot[2])
		_light(post, Vector3(0.97, 5.0, 0.0), Color(1.0, 0.68, 0.36), 5.0, 11.0, spot[3])


func _distance() -> void:
	place("skyline", Vector3(4.0, 0.0, -78.0))
	place("skyline", Vector3(-82.0, 0.0, -8.0), 90.0)
	place("skyline", Vector3(84.0, 0.0, 6.0), -90.0)
	place("skyline", Vector3(-6.0, 0.0, 86.0), 180.0)
	place("crane", Vector3(30.0, 0.0, -52.0), 200.0)
	place("crane", Vector3(-52.0, 0.0, -34.0), -38.0)
	var tops: Array[Vector3] = []
	for x: float in [-38.0, -19.0, 0.0, 19.0, 38.0]:
		var z := -29.5 + absf(x) * 0.02
		place("pole", Vector3(x, 0.0, z), 90.0)
		tops.append(Vector3(x, 8.9, z))
	for i in tops.size() - 1:
		for offset: Vector2 in [Vector2(-0.77, 0.0), Vector2(-0.43, 0.0), Vector2(0.43, 0.0), Vector2(0.77, 0.0),
				Vector2(-0.57, -0.5), Vector2(0.57, -0.5)]:
			var side := Vector3(0.0, offset.y, offset.x)
			_cable(tops[i] + side, tops[i + 1] + side, 0.35 + _rng.randf() * 0.12)


## A sagging wire between two points, built as a thin three-sided tube.
func _cable(from: Vector3, to: Vector3, sag: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 18
	var rings: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		var centre := from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		var ring: Array[Vector3] = []
		for k in 3:
			var a := k * TAU / 3.0
			ring.append(centre + Vector3(0.0, cos(a), sin(a)) * 0.014)
		rings.append(ring)
	for i in steps:
		for k in 3:
			var n := (k + 1) % 3
			for v: Vector3 in [rings[i][k], rings[i + 1][k], rings[i + 1][n], rings[i][k], rings[i + 1][n], rings[i][n]]:
				tool.add_vertex(v)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = Materials.named("dark")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _scatter(prop: String, transforms: Array[Transform3D], shadows: bool) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh_of(prop)
	many.instance_count = transforms.size()
	for i in transforms.size():
		many.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	add_child(node)


## A point close to the foot of a wall or building, where weeds and rubble collect.
func _edge_point(spread: float) -> Vector3:
	var off := absf(_rng.randfn(0.0, spread))
	match _rng.randi() % 5:
		0:
			return Vector3(-19.72 + off, 0.0, _rng.randf_range(-23.5, 23.5))
		1:
			return Vector3(19.72 - off, 0.0, _rng.randf_range(-23.5, 23.5))
		2:
			return Vector3(_rng.randf_range(-19.5, 19.5), 0.0, 23.72 - off)
		3:
			var x := _rng.randf_range(-15.0, 7.0)
			if (x > -10.4 and x < -5.4) or (x > -1.3 and x < 0.2):
				x = 5.0 + _rng.randf() * 2.0  # keep the doorways clear
			return Vector3(x, 0.0, -14.08 + off)
		_:
			return Vector3(_rng.randf_range(7.6, 19.5), 0.0, -23.72 + off)


func _ground_cover() -> void:
	var weeds: Array[Transform3D] = []
	while weeds.size() < 900:
		var centre := _edge_point(0.22)
		for i in _rng.randi_range(1, 5):
			var at := centre + Vector3(_rng.randfn(0.0, 0.18), 0.0, _rng.randfn(0.0, 0.18))
			var s := _rng.randf_range(0.35, 1.25)
			weeds.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), at))
	_scatter("weed", weeds, false)
	var stones: Array[Transform3D] = []
	for i in 1100:
		var at := _edge_point(0.7) if i < 750 else Vector3(_rng.randf_range(-19.0, 19.0), 0.0, _rng.randf_range(-13.5, 23.0))
		var s := _rng.randf_range(0.008, 0.045) if _rng.randf() < 0.95 else _rng.randf_range(0.06, 0.13)
		var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3)))
		stones.append(Transform3D(basis.scaled(Vector3.ONE * s), at + Vector3(0.0, s * 0.25, 0.0)))
	_scatter("rubble", stones, true)
