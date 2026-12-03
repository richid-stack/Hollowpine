class_name Reaction
extends SkeletonModifier3D
## Makes a body answer a blow. The recorded animation does not know it was hit, so this adds the flinch on top:
## the spine, neck and head are knocked off their pose in the direction of the blow and spring back, overshooting
## a little, the way a real body does. It lives on the skeleton and runs after the animation each frame.
##
## Everything is in the body's own directions: x is to the character's left, z is the way it faces.

## Which bones answer, and how much of the flinch each one takes.
const BONES := {
	"Hips": 0.45,
	"Spine": 0.25,
	"Spine1": 0.35,
	"Spine2": 0.4,
	"Neck": 0.45,
	"Head": 1.0,
}
## How hard each region of the body is knocked, per bone group. "chest" moves the spine most; "head" the head most.
const REGIONS := {
	"head": {"Hips": 0.0, "Spine": 0.2, "Spine1": 0.3, "Spine2": 0.5, "Neck": 1.0, "Head": 1.6},
	"chest": {"Hips": 0.2, "Spine": 0.8, "Spine1": 1.0, "Spine2": 1.0, "Neck": 0.5, "Head": 0.7},
	"hips": {"Hips": 1.0, "Spine": 0.6, "Spine1": 0.4, "Spine2": 0.3, "Neck": 0.2, "Head": 0.3},
}
const STIFFNESS := 520.0  ## how hard the body pulls back to its pose (higher: quicker, tighter)
const DAMPING := 15.0  ## how quickly the wobble dies out
const LIMIT := 0.75  ## radians: the most any bone is bent
const IMPULSE := 2.3  ## radians per second of knock per unit of strength

var _lean := {}  ## bone name -> Vector2 (x: lean to the character's left, y: lean forward), radians
var _speed := {}  ## the same, as a rate
var _twist := {}  ## bone name -> turn about the vertical, radians
var _twist_speed := {}
var _indices := {}


func _ready() -> void:
	for name: String in BONES:
		_lean[name] = Vector2.ZERO
		_speed[name] = Vector2.ZERO
		_twist[name] = 0.0
		_twist_speed[name] = 0.0


## A blow lands. `region` is "head", "chest" or "hips"; `direction` is the way the blow pushes, in the body's own
## directions (the victim facing the attacker is pushed towards -z); `strength` is about 2 for a light blow, 5 for a hard one.
func hit(region: String, direction: Vector3, strength: float) -> void:
	var push := Vector2(direction.x, direction.z)
	if push.length() < 0.001:
		return
	push = push.normalized()
	var weights: Dictionary = REGIONS.get(region, REGIONS["chest"])
	for name: String in BONES:
		var w: float = float(weights[name]) * float(BONES[name])
		# the top of the body moves the way the blow pushes
		_speed[name] += push * strength * IMPULSE * w
		# an off-centre blow turns the head and shoulders away from it
		_twist_speed[name] += -push.x * strength * IMPULSE * 0.6 * w


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var delta := get_process_delta_time()
	if delta <= 0.0:
		return
	_step(delta)
	if _indices.is_empty():
		for name: String in BONES:
			_indices[name] = skeleton.find_bone(name)
	for name: String in BONES:
		var bone: int = _indices[name]
		if bone < 0:
			continue
		var lean: Vector2 = _lean[name]
		var twist: float = _twist[name]
		if lean.length_squared() < 0.000001 and absf(twist) < 0.001:
			continue
		# a lean towards direction d is a turn about (up x d); the bone's own turn is worked out in its parent's frame
		var along := Vector3(lean.x, 0.0, lean.y)
		var turn := Vector3.UP.cross(along)
		var offset := Quaternion.IDENTITY
		if turn.length() > 0.0001:
			offset = Quaternion(turn.normalized(), turn.length())
		offset = Quaternion(Vector3.UP, twist) * offset
		var parent := skeleton.get_bone_parent(bone)
		var parent_turn := Quaternion.IDENTITY
		if parent >= 0:
			parent_turn = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
		var pose := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, (parent_turn.inverse() * offset * parent_turn * pose).normalized())


func _step(delta: float) -> void:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		left -= h
		for name: String in BONES:
			var lean: Vector2 = _lean[name]
			var rate: Vector2 = _speed[name]
			rate += (-STIFFNESS * lean - DAMPING * rate) * h
			lean += rate * h
			if lean.length() > LIMIT:
				lean = lean.normalized() * LIMIT
			_lean[name] = lean
			_speed[name] = rate
			var twist: float = _twist[name]
			var turn_rate: float = _twist_speed[name]
			turn_rate += (-STIFFNESS * twist - DAMPING * turn_rate) * h
			twist = clampf(twist + turn_rate * h, -LIMIT, LIMIT)
			_twist[name] = twist
			_twist_speed[name] = turn_rate


## How far the head is knocked off its pose right now, in radians (for tests).
func head_lean() -> float:
	return (_lean["Head"] as Vector2).length() + absf(_twist["Head"])
