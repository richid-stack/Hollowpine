class_name FistPose
extends SkeletonModifier3D
## Closes the hands. The recorded motion carries no finger movement at all, so without this every punch is thrown
## with a flat open hand. Each finger is bent about its own knuckle line, and how far depends on how closed that
## hand should be: 0 is a loose, slightly curled hand, 1 is a clenched fist with the thumb across the fingers.
##
## It lives on the skeleton and runs after the animation each frame, like Reaction. The directions of the bends are
## worked out once from the resting shape of the hands, so it does not care which way the model's bones are turned.

## How curled a hand is when nobody is making a fist (people's hands are never quite flat).
const RELAXED := 0.3
## How much of the turn that brings a finger alongside the middle finger is made when the hand holds a gun.
const ADDUCT := 0.85
## Seconds a hand takes to go from open to closed and back.
const CLOSE_TIME := 0.07

## Degrees each joint bends in a full fist: knuckle, middle joint, fingertip joint.
const FINGERS := {
	"Index": [80.0, 100.0, 65.0],
	"Middle": [85.0, 105.0, 65.0],
	"Ring": [90.0, 105.0, 65.0],
	"Pinky": [95.0, 105.0, 65.0],
}
## The thumb folds across the palm: base, middle, tip.
const THUMB := [28.0, 36.0, 28.0]

## How closed each hand wants to be, 0 to 1. Set by whoever owns the body.
var want := {"Left": 0.0, "Right": 0.0}
## 0 to 1: how much the fingers come from recorded motion that already has them (the pistol hold). At 1 nothing is added.
var recorded := 0.0
## How much each hand takes the bends worked out for the gun it holds (see Grip), 0 to 1, and the 15 bends in degrees.
## They are laid over whatever the recording does with the fingers, so that no finger is inside the gun.
var grip_weight := {"Left": 0.0, "Right": 0.0}
var grip_bends := {"Left": PackedFloat32Array(), "Right": PackedFloat32Array()}

var _amount := {"Left": RELAXED, "Right": RELAXED}
var _chains := {}  ## "Left"/"Right" -> Array of {bone, axis, degrees}
var _ready_up := false


## How closed a hand is right now, 0 (loose) to 1 (fist). For tests.
func closed(side: String) -> float:
	return clampf((float(_amount[side]) - RELAXED) / (1.0 - RELAXED), 0.0, 1.0)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if not _ready_up:
		_prepare(skeleton)
	var delta := get_process_delta_time()
	for side: String in ["Left", "Right"]:
		var goal := lerpf(RELAXED, 1.0, clampf(float(want[side]), 0.0, 1.0))
		_amount[side] = move_toward(float(_amount[side]), goal, delta / CLOSE_TIME * (1.0 - RELAXED))
		var amount: float = _amount[side]
		var hold: float = grip_weight[side]
		var bends: PackedFloat32Array = grip_bends[side]
		var number := 0
		for link: Dictionary in _chains.get(side, []):
			var q := skeleton.get_bone_pose_rotation(link.bone)
			var turn := Quaternion(link.axis, deg_to_rad(float(link.degrees)) * amount * (1.0 - recorded))
			q = (turn * q).normalized()
			if hold > 0.001 and number < bends.size():
				var holding: Quaternion = (Quaternion(link.axis, deg_to_rad(bends[number])) * (link.adduct as Quaternion) * (link.rest as Quaternion)).normalized()
				q = q.slerp(holding, hold)
			skeleton.set_bone_pose_rotation(link.bone, q)
			number += 1


## Works out, for every finger joint, the axis it bends about (in its parent's frame) from the resting shape.
func _prepare(skeleton: Skeleton3D) -> void:
	_ready_up = true
	for side: String in ["Left", "Right"]:
		var hand := skeleton.find_bone(side + "Hand")
		if hand < 0:
			continue
		var joints := {}  ## finger -> [bone, bone, bone] and their resting positions
		var found := true
		for finger: String in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			var bones: Array[int] = []
			for j in [1, 2, 3]:
				var b := skeleton.find_bone("%sHand%s%d" % [side, finger, j])
				if b < 0:
					found = false
				bones.append(b)
			joints[finger] = bones
		if not found:
			continue
		var rest := func(b: int) -> Vector3: return skeleton.get_bone_global_rest(b).origin
		# across the knuckles, from the little finger to the index finger
		var across: Vector3 = (rest.call(joints["Index"][0]) as Vector3) - (rest.call(joints["Pinky"][0]) as Vector3)
		across = across.normalized()
		# fingers already curl a little towards the palm at rest; that tells which way round the bend goes
		var natural := Vector3.ZERO
		for finger: String in FINGERS:
			var p: Array = [rest.call(joints[finger][0]), rest.call(joints[finger][1]), rest.call(joints[finger][2])]
			natural += ((p[1] - p[0]) as Vector3).normalized().cross(((p[2] - p[1]) as Vector3).normalized())
		var handed := 1.0 if natural.dot(across) >= 0.0 else -1.0
		var chain: Array[Dictionary] = []
		var palm_sum := Vector3.ZERO
		var directions := {}  ## finger -> the way its first bone points at rest
		for finger: String in FINGERS:
			var bones: Array = joints[finger]
			var angles: Array = FINGERS[finger]
			var p: Array = [rest.call(bones[0]), rest.call(bones[1]), rest.call(bones[2])]
			for j in 3:
				var along: Vector3 = ((p[j + 1] - p[j]) as Vector3) if j < 2 else ((p[2] - p[1]) as Vector3)
				along = along.normalized()
				var axis: Vector3 = (across - along * across.dot(along)).normalized() * handed
				if j == 0:
					palm_sum += axis.cross(along)
					directions[finger] = along
				chain.append(_link(skeleton, bones[j], axis, angles[j]))
		# the thumb bends towards the palm, about the line that is across both its own direction and the palm's
		var palm := palm_sum.normalized()
		# a hand at rest has its fingers fanned out; round a grip they lie together: each finger's knuckle can turn it
		# towards the middle finger, about the palm's normal (used by the gun grip, see Grip)
		var flat := func(v: Vector3) -> Vector3: return (v - palm * palm.dot(v)).normalized()
		var middle_way: Vector3 = flat.call(directions["Middle"])
		for link: Dictionary in chain:
			for finger: String in ["Index", "Ring", "Pinky"]:
				if link.bone == joints[finger][0]:
					var f: Vector3 = flat.call(directions[finger])
					var angle := atan2(palm.dot(f.cross(middle_way)), f.dot(middle_way))
					var parent := skeleton.get_bone_parent(link.bone)
					var parent_basis := skeleton.get_bone_global_rest(parent).basis if parent >= 0 else Basis.IDENTITY
					link["adduct"] = Quaternion((parent_basis.inverse() * palm).normalized(), angle * ADDUCT)
		var tp: Array = [rest.call(joints["Thumb"][0]), rest.call(joints["Thumb"][1]), rest.call(joints["Thumb"][2])]
		for j in 3:
			var along: Vector3 = ((tp[j + 1] - tp[j]) as Vector3) if j < 2 else ((tp[2] - tp[1]) as Vector3)
			var axis := along.normalized().cross(palm).normalized()
			chain.append(_link(skeleton, joints["Thumb"][j], axis, THUMB[j]))
		_chains[side] = chain


## One joint: `axis` is given in the skeleton's frame at rest; the bone turns in its parent's frame.
func _link(skeleton: Skeleton3D, bone: int, axis: Vector3, degrees: float) -> Dictionary:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_rest(parent).basis if parent >= 0 else Basis.IDENTITY
	return {"bone": bone, "axis": (parent_basis.inverse() * axis).normalized(), "degrees": degrees,
		"rest": skeleton.get_bone_rest(bone).basis.get_rotation_quaternion(), "adduct": Quaternion.IDENTITY}
