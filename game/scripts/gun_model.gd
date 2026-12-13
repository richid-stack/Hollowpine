class_name GunModel
extends RefCounted
## What a gun looks like. If the build has a real model for the gun (res://assets/weapons/<name>.glb, made by the private
## build from a licensed library) that is used; otherwise a plain stand-in is built from boxes, so the game and its tests
## run anywhere and the owner can see the shape and the size of it.
##
## Every model has the same markers (empty points), so the rest of the game does not care which model it got:
##   Muzzle  where rounds leave, pointing along -Z      GripR  the middle of the shooting hand's palm
##   GripL   the middle of the other hand's palm        Eject  where the empty case leaves, +X is out
##   MagWell the bottom of the magazine well            Torch  where a light mounts, pointing along -Z
## The grips also say how the hand lies: its -Z is the way the fingers point, its +Y is the way the palm faces.
## The model is drawn with its muzzle towards -Z and its top towards +Y, the middle of the grip at the origin.

const FOLDER := "res://assets/weapons/"
## True if this build has a real model for the gun (and not only the stand-in).
static func has_real_model(weapon: String) -> bool:
	return ResourceLoader.exists(FOLDER + weapon + ".glb")


## The stand-in pistol as a scene: open it in the Godot editor to see the shape, the markers and the size.
const STAND_IN := "res://scenes/pistol.tscn"


static func build(weapon: String, stand_in_only := false) -> Node3D:
	var root: Node3D
	var path := FOLDER + weapon + ".glb"
	if ResourceLoader.exists(path) and not stand_in_only:
		root = (load(path) as PackedScene).instantiate() as Node3D
	elif ResourceLoader.exists(STAND_IN):
		root = (load(STAND_IN) as PackedScene).instantiate() as Node3D
	else:
		root = stand_in()
	root.name = "Model"
	_add_missing_markers(root, weapon)
	for part: Node in root.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	return root


## The standard markers of a nine-millimetre pistol, for models that arrive without some of them.
static func _add_missing_markers(root: Node3D, _weapon: String) -> void:
	var points := {
		"Muzzle": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.062, -0.143)),
		"Eject": Transform3D(Basis.IDENTITY, Vector3(0.015, 0.07, -0.015)),
		"MagWell": Transform3D(Basis.IDENTITY, Vector3(0.0, -0.062, 0.028)),
		"Torch": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, -0.095)),
		# the shooting hand lies up the back of the grip, fingers pointing up and a little forward, palm facing forward
		"GripR": _hand(Vector3(0.0, 0.0, 0.036), Vector3(0.0, 0.95, -0.3), Vector3(0.0, 0.0, -1.0)),
		# the supporting hand lies along the left of the frame, fingers pointing forward, palm facing the gun
		"GripL": _hand(Vector3(-0.036, -0.004, 0.0), Vector3(0.12, 0.2, -0.97), Vector3(1.0, 0.0, 0.0)),
	}
	for label: String in points:
		if root.get_node_or_null(label) == null:
			var node := Marker3D.new()
			node.name = label
			node.transform = points[label]
			root.add_child(node)


## A hand's frame: -Z is the way the fingers point, +Y is the way the palm faces.
static func _hand(at: Vector3, fingers: Vector3, palm: Vector3) -> Transform3D:
	var z := -fingers.normalized()
	var y := (palm - z * palm.dot(z)).normalized()
	var x := y.cross(z)
	return Transform3D(Basis(x, y, z), at)


## The stand-in pistol made in code, with its markers. game/tools/bake_scenes.gd writes it out as scenes/pistol.tscn.
static func stand_in() -> Node3D:
	var root := _pistol()
	root.name = "Pistol"
	_add_missing_markers(root, "pistol")
	return root


static func _pistol() -> Node3D:
	var root := Node3D.new()
	var steel := _material(Color(0.07, 0.075, 0.08), 0.9, 0.36)
	var polymer := _material(Color(0.035, 0.035, 0.04), 0.0, 0.62)
	var bright := _material(Color(0.85, 0.85, 0.8), 0.0, 0.5)
	# slide with an ejection port, a rear and a front sight
	_box(root, Vector3(0.027, 0.032, 0.186), Vector3(0.0, 0.062, -0.047), steel)
	_box(root, Vector3(0.0035, 0.014, 0.04), Vector3(0.0138, 0.07, -0.03), polymer)
	_box(root, Vector3(0.014, 0.008, 0.01), Vector3(0.0, 0.082, 0.04), polymer)
	_box(root, Vector3(0.0045, 0.009, 0.006), Vector3(0.0, 0.082, -0.134), polymer)
	_box(root, Vector3(0.0025, 0.0025, 0.001), Vector3(0.0, 0.083, -0.1372), bright)
	for i in 5:  # grip serrations at the back of the slide
		_box(root, Vector3(0.0285, 0.026, 0.0016), Vector3(0.0, 0.062, 0.012 + 0.0045 * i), polymer)
	# the frame under the slide, with a dust cover, rail and trigger guard
	_box(root, Vector3(0.025, 0.024, 0.17), Vector3(0.0, 0.034, -0.04), polymer)
	_box(root, Vector3(0.022, 0.007, 0.034), Vector3(0.0, 0.0175, -0.088), polymer)
	_box(root, Vector3(0.0075, 0.005, 0.056), Vector3(0.0, 0.0085, -0.058), polymer)
	_box(root, Vector3(0.0075, 0.026, 0.005), Vector3(0.0, 0.021, -0.0855), polymer)
	_box(root, Vector3(0.006, 0.02, 0.007), Vector3(0.0, 0.027, -0.047), steel, Vector3(18.0, 0.0, 0.0))
	# the grip, leaning back at the bottom, with a magazine floor plate and a finger-groove front
	_box(root, Vector3(0.031, 0.108, 0.052), Vector3(0.0, -0.01, 0.014), polymer, Vector3(-17.0, 0.0, 0.0))
	_box(root, Vector3(0.0325, 0.013, 0.058), Vector3(0.0, -0.067, 0.031), polymer, Vector3(-17.0, 0.0, 0.0))
	_box(root, Vector3(0.027, 0.014, 0.044), Vector3(0.0, 0.013, -0.01), polymer)
	# the hole at the front of the slide
	var bore := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.0048
	tube.bottom_radius = 0.0048
	tube.height = 0.003
	tube.radial_segments = 14
	bore.mesh = tube
	bore.material_override = _material(Color(0.0, 0.0, 0.0), 0.0, 0.9)
	bore.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	bore.position = Vector3(0.0, 0.062, -0.1405)
	root.add_child(bore)
	return root


## A small torch clipped under the barrel, if the model has not got one yet. Returns its glass, which glows when lit.
static func mount_light(root: Node3D) -> MeshInstance3D:
	var existing := root.get_node_or_null("RailLight")
	if existing != null:
		return existing.get_node("Lens") as MeshInstance3D
	var mount := root.get_node("Torch") as Node3D
	var body := Node3D.new()
	body.name = "RailLight"
	body.position = mount.position + Vector3(0.0, -0.004, 0.0)
	root.add_child(body)
	var case := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.0145
	tube.bottom_radius = 0.0145
	tube.height = 0.062
	tube.radial_segments = 16
	case.mesh = tube
	case.material_override = _material(Color(0.04, 0.04, 0.045), 0.7, 0.5)
	case.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	body.add_child(case)
	var glass := MeshInstance3D.new()
	glass.name = "Lens"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.0125
	disc.bottom_radius = 0.0125
	disc.height = 0.002
	disc.radial_segments = 16
	glass.mesh = disc
	var shine := _material(Color(0.8, 0.8, 0.75), 0.0, 0.1)
	shine.emission_enabled = true
	shine.emission = Color(1.0, 0.95, 0.8)
	shine.emission_energy_multiplier = 0.0
	glass.material_override = shine
	glass.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	glass.position = Vector3(0.0, 0.0, -0.032)
	body.add_child(glass)
	return glass


static func _material(colour: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = metal
	m.roughness = rough
	return m


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, turn := Vector3.ZERO) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation_degrees = turn
	parent.add_child(part)
