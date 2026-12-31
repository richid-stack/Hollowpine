class_name LegTurn
extends SkeletonModifier3D
## A man who steps sideways or on a slant turns his hips and legs the way he is going and keeps his chest on whoever he
## is facing. The recordings only walk straight ahead, so without this a sidestep slides the feet across the ground.
## This turns the hips by `angle` (radians, about the upright) and turns the spine back by the same amount.

var angle := 0.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or absf(angle) < 0.01:
		return
	var hips := skeleton.find_bone("Hips")
	_turn(skeleton, hips, angle)
	for name: String in ["Spine", "Spine1"]:
		_turn(skeleton, skeleton.find_bone(name), -angle * 0.5)


func _turn(skeleton: Skeleton3D, bone: int, by: float) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, by) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
