class_name Grip
extends RefCounted
## How the two hands lie on a gun and how far each finger joint is bent, as worked out once per gun model by
## game/tools/grip_fit.gd (see there). A real model's file is written next to it (res://assets/weapons/<name>.grip.json);
## the stand-in pistol's is kept in the repository (res://data/grip_<name>.json). With neither, the game holds the gun as before.
##
## The numbers: for each hand, "hand_in_gun" is the hand bone's frame in the gun's own space (12 numbers: the three axes,
## then the origin) and "fingers" is the 15 bends in degrees, in the order FistPose bends them.

const PATHS := ["res://assets/weapons/%s.grip.json", "res://data/grip_%s.json"]

var right_hand := Transform3D.IDENTITY
var left_hand := Transform3D.IDENTITY
var right_fingers := PackedFloat32Array()
var left_fingers := PackedFloat32Array()


## The grip for a weapon, or null if none has been worked out.
static func load_for(weapon: String, model_path := "") -> Grip:
	var paths: Array[String] = []
	if model_path != "":  # a fit made for this character's own hands (tools/build_heroes.sh writes it)
		paths.append("%s/%s.grip.json" % [model_path.get_base_dir(), weapon])
	for pattern: String in PATHS:
		if pattern.begins_with("res://data") and GunModel.has_real_model(weapon):
			continue  # the stand-in's grip does not fit a real model
		paths.append(pattern % weapon)
	for path: String in paths:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and parsed.has("right") and parsed.has("left"):
			var grip := Grip.new()
			grip.right_hand = _transform(parsed.right.hand_in_gun)
			grip.left_hand = _transform(parsed.left.hand_in_gun)
			grip.right_fingers = PackedFloat32Array(parsed.right.fingers)
			grip.left_fingers = PackedFloat32Array(parsed.left.fingers)
			return grip
	return null


static func _transform(v: Array) -> Transform3D:
	return Transform3D(
		Basis(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3(v[6], v[7], v[8])).orthonormalized(),
		Vector3(v[9], v[10], v[11]))
