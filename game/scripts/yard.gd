class_name Yard
extends Node3D
## Lays out the test area: a walled industrial yard with a warehouse, containers and clutter.
## The play area runs from x -20 to 20 and z -24 (north) to 24 (south).

const SCENE := "res://scenes/yard_%s.tscn"  ## where the props stand: the scene to open and rearrange in the Godot editor
const SPAWN := Vector3(0.0, 0.02, 12.0)

const RED := Color(0.27, 0.055, 0.035)
const TEAL := Color(0.035, 0.15, 0.17)
const OCHRE := Color(0.42, 0.22, 0.03)
const BLUE := Color(0.045, 0.085, 0.2)
const SAGE := Color(0.13, 0.19, 0.13)
const GREY := Color(0.24, 0.24, 0.23)

const TYRE_STEP := 0.165  ## how high one tyre of a stack is

const LANE_X := 13.0  ## the night yard's container lane runs north-south along this line
const LANE_HALF := 1.7  ## half the width between the two walls of containers

## "test" is the open yard the automatic tests and tours use; "night" is chapter 1: the gate, the cleaned patch
## where Danny died, and the lane between the stacks where Joe is ambushed.
static var from_code := false  ## true while the scene is being (re)made from the code below (`bash tools/bake_yard.sh`)

var area := "test"
var in_town := false  ## the yard stands in the city: the ground reaches further and the gate is open
var spawn := SPAWN  ## where the player starts (and starts again)
var enemy_at := Vector3(0.0, 0.02, 4.5)  ## where the opponent stands at the start of the fight
var _skip_props := false  ## while true the layout code below places nothing: the scene already has the props
var _rng := RandomNumberGenerator.new()


func _init(layout := "test") -> void:
	area = layout
	if area == "night":
		spawn = Vector3(0.0, 0.02, 19.0)
		enemy_at = Vector3(LANE_X, 0.02, -8.6)


func _ready() -> void:
	_rng.seed = 77
	var scene_path := SCENE % area
	if not from_code and ResourceLoader.exists(scene_path):
		_skip_props = true
	_ground()
	if _skip_props:
		add_child((load(scene_path) as PackedScene).instantiate())
	# What follows is the code that laid the yard out before it was a scene. With the scene present it places no props (so the
	# scene decides where they stand) but still runs, so the ground cover, the wires and the tape come out as they always did.
	_boundary()
	_warehouse()
	if area == "night":
		_night()
	else:
		_containers()
		_clutter()
		_lamps()
	_distance()
	_ground_cover()
	_skip_props = false
	if in_town:
		_open_to_town()


## In the city the gate stands open, and the flat pictures of a town that stood to the south, east and west give way
## to the real streets.
func _open_to_town() -> void:
	for node: Node in find_children("*", "Node3D", true, false):
		var prop := node as Prop
		if prop == null:
			continue
		var at := prop.global_position
		if prop.kind == "gate" or (prop.kind.begins_with("skyline") and at.z > -60.0):
			prop.get_parent().remove_child(prop)
			prop.queue_free()


func mesh_of(prop: String) -> Mesh:
	return Prop.mesh_of(prop)


## Puts one prop in the yard. rot is in degrees; solid props block the player.
func place(prop: String, at: Vector3, yaw := 0.0, tint := Color(0, 0, 0, 0), tilt := Vector2.ZERO) -> Prop:
	if _skip_props:
		return null
	var node := Prop.new()
	node.kind = prop
	node.tint = tint
	node.position = at
	node.rotation_degrees = Vector3(tilt.x, yaw, tilt.y)
	add_child(node)
	return node


## A drum. The tint says which one: red and ochre are the red steel barrel, blue the blue steel one, sage the plastic one.
## (Where the real models are not downloaded, all three are the plain drum in that colour.)
func _drum(at: Vector3, yaw: float, tint: Color, tilt := Vector2.ZERO) -> Prop:
	var kind := "drum"
	if tint == BLUE:
		kind = "drum_blue"
	elif tint == SAGE:
		kind = "drum_poly"
	return place(kind, at, yaw, tint, tilt)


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


func _ground() -> void:
	var plane := PlaneMesh.new()
	var reach := 800.0 if in_town else 220.0
	plane.size = Vector2(reach, reach)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = Materials.ground()
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(node)
	_box(self, Vector3(reach, 1.0, reach), Vector3(0.0, -0.5, 0.0))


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
		_drum(Vector3(spot[0], 0.0, spot[1]), _rng.randf_range(0.0, 360.0), spot[2])
	_drum(Vector3(10.2, 0.29, -8.6), 25.0, OCHRE, Vector2(0.0, 90.0))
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
		place("tyre", Vector3(-11.3 + _rng.randf_range(-0.08, 0.08), TYRE_STEP * i, 10.2), _rng.randf_range(0.0, 90.0))
	place("tyre", Vector3(-10.3, 0.0, 10.9), 40.0)
	place("tyre", Vector3(-11.9, 0.0, 11.4), 10.0)
	place("pipes", Vector3(-18.4, 0.0, 13.0), 90.0)
	place("spool", Vector3(7.8, 0.0, 10.6), 34.0)
	place("spool", Vector3(-17.6, 0.0, -17.0), 80.0)
	for spot: Array in [[8.9, -10.1, 20.0], [-6.4, -12.6, 75.0], [12.4, 12.6, 130.0], [-13.0, 15.5, 40.0]]:
		place("plank", Vector3(spot[0], 0.0, spot[1]), spot[2])


func _light(parent: Node3D, at: Vector3, colour: Color, energy: float, reach: float, shadows: bool) -> void:
	if _skip_props:
		return  # the lights of props are part of the scene too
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


## A spot that looks along the +X of its parent, tipped down by `pitch` degrees (a floodlight on a mast).
func _flood(parent: Node3D, at: Vector3, colour: Color, energy: float, reach: float, pitch: float, angle: float,
		shadows: bool, beam := 3.0) -> SpotLight3D:
	if _skip_props:
		return null
	var lamp := SpotLight3D.new()
	lamp.position = at
	lamp.rotation_degrees = Vector3(-pitch, -90.0, 0.0)
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.light_volumetric_fog_energy = beam
	lamp.spot_range = reach
	lamp.spot_angle = angle
	lamp.spot_angle_attenuation = 0.9
	lamp.shadow_enabled = shadows
	lamp.light_size = 0.35
	parent.add_child(lamp)
	return lamp


func _lamps() -> void:
	for spot: Array in [[-9.5, 8.5, 0.0, true], [10.6, 13.4, 180.0, false], [9.2, -9.6, 145.0, true],
			[-18.6, -2.0, 0.0, false]]:
		var post := place("lamp_post", Vector3(spot[0], 0.0, spot[1]), spot[2])
		_light(post, Vector3(0.97, 5.0, 0.0), Color(1.0, 0.68, 0.36), 5.0, 11.0, spot[3])


func _distance() -> void:
	var town := "skyline_night" if area == "night" else "skyline"  # the night one has a third of its windows lit
	place(town, Vector3(4.0, 0.0, -78.0))
	place(town, Vector3(-82.0, 0.0, -8.0), 90.0)
	place(town, Vector3(84.0, 0.0, 6.0), -90.0)
	place(town, Vector3(-6.0, 0.0, 86.0), 180.0)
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


## A sagging wire between two points. It is drawn as a line, which is always one pixel wide: a real 3 cm wire is much thinner
## than a pixel at that distance, and a thin tube of triangles then breaks up into flickering dashes.
func _cable(from: Vector3, to: Vector3, sag: float) -> void:
	var points := PackedVector3Array()
	var steps := 20
	for i in steps + 1:
		var t := float(i) / steps
		points.append(from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	var vertices := PackedVector3Array()
	for i in steps:
		vertices.append(points[i])
		vertices.append(points[i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var wire := ArrayMesh.new()
	wire.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = wire
	node.material_override = Materials.named("cable")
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


# ---------------------------------------------------------------------------------------------------------------
# Chapter 1 at night: the gate, the cleaned patch where Danny died, and the lane between the container stacks.
# Walking order: gate (south) -> cleaned patch -> floodlit mast -> the lane -> the dark end of the lane (north).

func _night() -> void:
	_lane()
	_gatehouse()
	_cleaned_patch()
	_night_clutter()
	_night_details()
	_night_lights()


## Two walls of containers, 6 m long each, two high (three in places), 3.4 m apart. The lane is 18 m long.
func _lane() -> void:
	var tints: Array[Color] = [RED, TEAL, OCHRE, BLUE, SAGE, GREY, RED, TEAL]
	var centres: Array[float] = [3.05, -3.01, -9.07]
	for side: int in [-1, 1]:
		var x := LANE_X + side * (LANE_HALF + 1.22)
		for i in centres.size():
			var turn := 90.0 if (i + side) % 2 == 0 else -90.0
			var wobble := _rng.randf_range(-0.6, 0.6)
			place("container", Vector3(x + _rng.randf_range(-0.03, 0.03), 0.0, centres[i]), turn + wobble,
					tints[_rng.randi() % tints.size()])
			var upstairs := (side < 0 and i < 2) or (side > 0 and i > 0)
			if upstairs:
				place("container", Vector3(x + _rng.randf_range(-0.05, 0.05), 2.6, centres[i] + _rng.randf_range(-0.2, 0.2)),
						turn + _rng.randf_range(-1.2, 1.2), tints[_rng.randi() % tints.size()])
	# a third level over the middle of the east wall, so the lane has a high shoulder
	place("container", Vector3(LANE_X + LANE_HALF + 1.22, 5.2, -3.1), 90.0 + 0.7, tints[_rng.randi() % tints.size()])
	# more stacks behind, so the yard looks full and the lane is not a stage set
	place("container", Vector3(LANE_X + 6.4, 0.0, 1.0), 88.0, tints[_rng.randi() % tints.size()])
	place("container", Vector3(LANE_X + 6.2, 0.0, -6.5), 92.0, tints[_rng.randi() % tints.size()])
	place("container", Vector3(LANE_X + 6.3, 2.6, -6.2), 90.0, tints[_rng.randi() % tints.size()])
	place("container", Vector3(7.0, 0.0, 12.2), 4.0, tints[_rng.randi() % tints.size()])
	place("container", Vector3(-16.6, 0.0, 14.5), 90.0, tints[_rng.randi() % tints.size()])
	place("container", Vector3(-16.2, 2.6, 14.2), 88.0, tints[_rng.randi() % tints.size()])


func _gatehouse() -> void:
	var hut := place("hut", Vector3(-6.3, 0.0, 21.2), 0.0, Color(0.1, 0.19, 0.22))
	_light(hut, Vector3(1.55, 2.3, 0.0), Color(1.0, 0.72, 0.42), 1.8, 7.0, false)
	for z: float in [17.4, 18.6]:
		place("bollard", Vector3(-3.6, 0.0, z))
	place("barrier", Vector3(-2.4, 0.0, 15.3), 82.0)
	place("barrier", Vector3(3.0, 0.0, 14.6), 96.0)


## Where Danny was found. The police have been and gone; someone else has been through since and scrubbed the
## ground. The patch is pale and dry where everything around it is wet. Four bollards carry torn police tape.
func _cleaned_patch() -> void:
	var at := Vector3(-5.5, 0.0, 7.0)
	_scrub_decal(at, Vector2(3.1, 2.2), 14.0)
	var corners: Array[Vector3] = [Vector3(-2.2, 0.0, -1.7), Vector3(2.2, 0.0, -1.7), Vector3(2.2, 0.0, 1.7), Vector3(-2.2, 0.0, 1.7)]
	var turn := Basis(Vector3.UP, deg_to_rad(14.0))
	var posts: Array[Vector3] = []
	for c in corners:
		var spot := at + turn * c
		posts.append(spot)
		place("bollard", spot, _rng.randf_range(0.0, 360.0))
	# tape on three sides, sagging; the fourth side has been pulled down and lies in the wet
	for i in 3:
		_ribbon(posts[i] + Vector3(0.0, 0.84, 0.0), posts[i + 1] + Vector3(0.0, 0.84, 0.0), 0.16)
		_ribbon(posts[i] + Vector3(0.0, 0.62, 0.0), posts[i + 1] + Vector3(0.0, 0.66, 0.0), 0.11)
	_ribbon(posts[3] + Vector3(0.0, 0.84, 0.0), posts[3] + turn * Vector3(1.4, 0.015, 0.5), 0.0, true)
	place("marker", at + turn * Vector3(-0.6, 0.0, 0.2), 20.0)
	place("marker", at + turn * Vector3(0.7, 0.0, -0.3), 75.0)
	place("marker", at + turn * Vector3(0.1, 0.0, 0.9), 160.0)


func _night_clutter() -> void:
	for spot: Array in [[-2.0, 0.5, SAGE], [-1.3, 0.9, BLUE], [9.7, 6.9, RED], [10.6, 7.3, OCHRE], [-12.3, 3.2, BLUE]]:
		_drum(Vector3(spot[0], 0.0, spot[1]), _rng.randf_range(0.0, 360.0), spot[2])
	for i in 4:
		place("pallet", Vector3(16.9 + _rng.randf_range(-0.05, 0.05), 0.145 * i, 8.6), _rng.randf_range(-5.0, 5.0))
	place("crate", Vector3(LANE_X - 1.1, 0.0, -10.6), 14.0)
	place("crate", Vector3(LANE_X + 1.0, 0.0, -10.9), -9.0)
	place("crate", Vector3(LANE_X - 1.2, 0.9, -10.7), 31.0)
	place("barrier", Vector3(LANE_X + 2.0, 0.0, 7.3), 100.0)
	place("pallet", Vector3(LANE_X - 0.4, 0.0, -1.2), 22.0)
	place("spool", Vector3(2.6, 0.0, -2.8), 51.0)
	place("skip", Vector3(-12.0, 0.0, -2.0), 92.0, Color(0.38, 0.27, 0.03))
	for i in 4:
		place("tyre", Vector3(-11.8 + _rng.randf_range(-0.08, 0.08), TYRE_STEP * i, 11.4), _rng.randf_range(0.0, 90.0))
	for spot: Array in [[LANE_X - 0.6, -5.0, 40.0], [LANE_X + 0.9, 2.2, 110.0], [3.0, 12.0, 70.0], [-8.0, 13.6, 10.0]]:
		place("plank", Vector3(spot[0], 0.0, spot[1]), spot[2])


## The everyday things a working yard has lying about, so it is a place and not a stage set.
func _night_details() -> void:
	# round the gate hut: the site's fuse cabinet, a generator with its gas bottle, a condenser unit, a camera on the roof corner
	place("utility_box", Vector3(-9.6, 0.0, 19.0), 0.0)
	place("generator", Vector3(-3.8, 0.0, 22.5), -20.0)
	place("gas_tank", Vector3(-3.0, 0.0, 22.8), 0.0)
	place("aircon", Vector3(-8.05, 0.0, 21.2), -90.0)
	place("camera", Vector3(-4.85, 2.8, 19.6), 0.0)
	place("hydrant", Vector3(8.2, 0.0, 22.7), 190.0)
	place("bin", Vector3(-18.9, 0.0, 19.6), 90.0)
	# manhole covers in the road, wheel rims by the tyres, a crate and a box by the pallets, a ladder leaning on the lane wall
	place("manhole", Vector3(-1.6, -0.03, 10.6), 12.0)
	place("manhole", Vector3(5.4, -0.03, 3.2), 0.0)
	place("rim", Vector3(-10.6, 0.0, 12.5), 20.0)
	place("rim", Vector3(-12.9, 0.0, 10.3), -35.0)
	place("plastic_crate", Vector3(16.9, 0.58, 8.6), 30.0)
	place("cardboard_box", Vector3(15.7, 0.0, 8.2), 25.0)
	place("ladder", Vector3(LANE_X - 1.2, 0.0, 4.2), 90.0, Color(0, 0, 0, 0), Vector2(-12.0, 0.0))
	# along the west wall: a car under a tarpaulin that nobody has moved in years, a rack, the bin's rubbish
	place("car", Vector3(-17.4, 0.0, 3.4), 92.0)
	place("rack", Vector3(-19.45, 0.0, 8.2), 90.0)
	place("plastic_crate", Vector3(-18.6, 0.0, 9.3), 15.0)
	place("plastic_crate", Vector3(-18.7, 0.0, 9.3), -20.0)
	place("trash_bag", Vector3(-18.3, 0.0, 18.5), 40.0)
	place("trash_bag", Vector3(-18.0, 0.0, 19.1), -70.0)
	# against the east wall: ammunition crates, cement bags, a hand truck
	place("ammo_crate", Vector3(18.5, 0.0, 4.6), 90.0)
	place("ammo_crate", Vector3(18.55, 0.465, 4.55), 84.0)
	for i in 3:
		place("cement_bag", Vector3(18.4, 0.18 * i, 12.4), 70.0 * i + 15.0)
	place("hand_truck", Vector3(18.9, 0.0, 15.2), 90.0)
	place("jerrycan", Vector3(-2.5, 0.0, 22.4), 30.0)
	place("propane", Vector3(-8.9, 0.0, 22.9), 0.0)
	# where the ground was scrubbed: the cleaners' sign
	place("wet_sign", Vector3(-3.1, 0.0, 5.4), 25.0)


func _night_lights() -> void:
	if not Engine.is_editor_hint():
		add_child(HeroRim.new())
	# sodium lamp posts: warm pools on the ground, shadows on the ones that matter
	for spot: Array in [[-9.5, 9.5, 0.0, true], [6.0, 18.0, 180.0, false], [-14.5, -3.0, 0.0, false],
			[3.4, -10.6, 90.0, true]]:
		var post := place("lamp_post", Vector3(spot[0], 0.0, spot[1]), spot[2])
		_light(post, Vector3(0.97, 5.0, 0.0), Color(1.0, 0.64, 0.3), 14.0, 14.0, spot[3])
	# the floodlight mast in front of the lane: cold white, looking up the lane to the north
	var mast := place("mast", Vector3(LANE_X, 0.0, 12.0), 90.0)
	_flood(mast, Vector3(0.7, 11.5, 0.0), Color(0.84, 0.91, 1.0), 120.0, 34.0, 11.0, 34.0, true, 4.0)
	_flood(mast, Vector3(0.7, 11.3, 0.0), Color(0.84, 0.91, 1.0), 40.0, 22.0, 30.0, 70.0, false, 2.0)
	# a second mast by the warehouse, aimed back across the yard
	var north := place("mast", Vector3(-1.0, 0.0, -11.2), -150.0)
	_flood(north, Vector3(0.7, 11.5, 0.0), Color(0.84, 0.91, 1.0), 70.0, 30.0, 18.0, 46.0, false, 3.0)


## A strip of tape (or any flat ribbon) hanging between two points. `lying` lays it on the ground in a wavy line.
func _ribbon(from: Vector3, to: Vector3, sag: float, lying := false) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 16
	var width := 0.075
	var along := 0.0
	var last := from
	for i in steps + 1:
		var t := float(i) / steps
		var centre := from.lerp(to, t)
		if lying:
			var eased := t * t * (3.0 - 2.0 * t)
			centre = from.lerp(to, eased)
			centre.y = lerpf(from.y, to.y, minf(t * 1.6, 1.0))
			centre += Vector3(0.0, 0.0, sin(t * 9.0) * 0.07 * t)
		else:
			centre += Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		along += centre.distance_to(last) if i > 0 else 0.0
		last = centre
		var heading := (to - from).normalized()
		var side := heading.cross(Vector3.UP).normalized() if absf(heading.y) < 0.9 else Vector3.RIGHT
		# the tape hangs loosely: it turns a little along its length
		var twist := sin(t * 4.0 + from.x) * 0.22
		var edge := (side * cos(twist) + Vector3.UP * sin(twist)) * width * 0.5
		for flip: float in [-1.0, 1.0]:
			tool.set_uv(Vector2(along / 1.1, 0.5 + flip * 0.5))
			tool.add_vertex(centre + edge * flip)
	for i in steps:
		var a := i * 2
		for k: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			tool.add_index(k)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _tape_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


var _tape: StandardMaterial3D


func _tape_material() -> StandardMaterial3D:
	if _tape == null:
		# yellow tape with black chevron blocks, a thin black line along each edge
		var image := Image.create(160, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 160:
				var block := fposmod(float(x) + float(y) * 1.1, 40.0) < 11.0 and x % 160 < 150
				var edge := y < 1 or y > 14
				var yellow := Color(0.8, 0.58, 0.02).darkened(0.08 * float((x / 7 + y / 5) % 2))
				image.set_pixel(x, y, Color(0.014, 0.013, 0.011) if (block or edge) else yellow)
		image.generate_mipmaps()
		_tape = StandardMaterial3D.new()
		_tape.albedo_texture = ImageTexture.create_from_image(image)
		_tape.roughness = 0.55
		_tape.cull_mode = BaseMaterial3D.CULL_DISABLED
		_tape.texture_repeat = true
	return _tape


## The scrubbed patch as a decal laid on the ground: pale where it was cleaned, with bristle streaks, a ragged
## edge, a darker run-off where the dirty water was pushed away, and dry where the rest of the yard is wet.
func _scrub_decal(at: Vector3, size: Vector2, yaw: float) -> void:
	var w := 320
	var h := int(round(w * size.y / size.x))
	var big := FastNoiseLite.new()
	big.seed = 11
	big.frequency = 0.012
	var ragged := FastNoiseLite.new()
	ragged.seed = 23
	ragged.frequency = 0.05
	var bristles := FastNoiseLite.new()
	bristles.seed = 31
	bristles.frequency = 0.9
	var albedo := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var orm := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / (w - 1)
			var v := float(y) / (h - 1)
			var edge := minf(minf(u, 1.0 - u) * size.x, minf(v, 1.0 - v) * size.y)  # metres from the nearest edge
			var rough := ragged.get_noise_2d(x * 1.0, y * 1.0) * 0.28 + big.get_noise_2d(x * 2.0, y * 2.0) * 0.1
			var mask := smoothstep(0.0, 0.3, edge + rough)
			# brush strokes: noise stretched across the scrub direction
			var streak := bristles.get_noise_2d(x * 0.12, y * 2.6) * 0.5 + 0.5
			var swirl := big.get_noise_2d(x * 3.0, y * 3.0) * 0.5 + 0.5
			var pale := 0.33 + 0.26 * streak + 0.1 * swirl
			var tone := Color(pale * 1.02, pale * 0.99, pale * 0.93)
			# the dirty water was pushed towards the bottom edge, leaving a dark rim there
			var run := smoothstep(0.78, 1.0, v) * (0.5 + 0.5 * big.get_noise_2d(x * 1.5, 9.0))
			tone = tone.lerp(Color(0.04, 0.04, 0.04), run * 0.8)
			albedo.set_pixel(x, y, Color(tone.r, tone.g, tone.b, mask * 0.93))
			var rough_value := lerpf(0.88, 0.45, run)
			orm.set_pixel(x, y, Color(1.0, rough_value, 0.0, mask))
	albedo.generate_mipmaps()
	orm.generate_mipmaps()
	var decal := Decal.new()
	decal.size = Vector3(size.x, 0.5, size.y)
	decal.position = at + Vector3(0.0, 0.1, 0.0)
	decal.rotation_degrees.y = yaw
	decal.texture_albedo = ImageTexture.create_from_image(albedo)
	decal.texture_orm = ImageTexture.create_from_image(orm)
	decal.upper_fade = 0.2
	decal.lower_fade = 0.2
	add_child(decal)
