extends SceneTree
## Measures how the pistol sits in the right hand during the recorded pistol clips, in the character's own space (debug
## aid for AimPose's GUN_IN_HAND; not part of the test suite).
##
## Run:  godot --headless --path game -s res://../tools/view/grip_probe.gd   (or copy it under game/tests/ first)
## It prints, for each clip and a few moments of it: how high the forearm points, where the palms are, and how far each
## palm is from the gun's two grip markers if the gun is held by the numbers in AimPose.

const MODEL := "res://assets/character/hero.glb"
const CLIPS := ["pistol_idle", "pistol_aim", "pistol_aim_up", "pistol_aim_down", "pistol_shoot", "pistol_reload"]
## palm centre = wrist + this fraction of the way to the middle finger's knuckle
const PALM := 0.55
## where the palm sits in the gun's own space (x right, y top, z back; the gun's muzzle is -Z)
## The gun in the hand, from the neutral aim clip (see _describe: it is measured, then fixed for every clip).
const GUN_IN_HAND := Transform3D(Basis(Vector3(0.9972, -0.0294, -0.0690), Vector3(0.0712, 0.0795, 0.9943), Vector3(-0.0237, -0.9964, 0.0814)), Vector3(0.0069, 0.0770, -0.0279))
const PALM_IN_GUN := Vector3(0.0, 0.03, 0.016)


func _initialize() -> void:
	var model := (load(MODEL) as PackedScene).instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var gun_left := Vector3(-0.036, -0.004, 0.0)  ## GripL of the stand-in gun
	for clip: String in CLIPS:
		if not player.has_animation(clip):
			print("%s: missing" % clip)
			continue
		var length := player.get_animation(clip).length
		for k in 3:
			var t := length * (0.2 + 0.3 * k)
			player.play(clip)
			player.seek(t, true)
			await process_frame
			print(_describe(skeleton, clip, t, gun_left))
	quit()


func _describe(skeleton: Skeleton3D, clip: String, t: float, gun_left: Vector3) -> String:
	var hand := _pose(skeleton, "RightHand")
	var fore := _pose(skeleton, "RightForeArm")
	var bore := (hand.origin - fore.origin).normalized()
	var elevation := rad_to_deg(asin(bore.y))
	var palm_r := hand.origin + PALM * (_pose(skeleton, "RightHandMiddle1").origin - hand.origin)
	var lhand := _pose(skeleton, "LeftHand")
	var palm_l := lhand.origin + PALM * (_pose(skeleton, "LeftHandMiddle1").origin - lhand.origin)
	# the gun: muzzle along the forearm, top up, palm where PALM_IN_GUN says
	var z := -bore
	var y := (Vector3.UP - z * Vector3.UP.dot(z)).normalized()
	var x := y.cross(z)
	var basis := Basis(x, y, z)
	var origin := palm_r - basis * PALM_IN_GUN
	var gun := Transform3D(basis, origin)
	var left_at := gun * gun_left
	var head := _pose(skeleton, "Head").origin
	var rel := hand.affine_inverse() * gun
	var fixed := hand * GUN_IN_HAND
	var fixed_bore: Vector3 = fixed.basis * Vector3(0.0, 0.0, -1.0)
	var fixed_top: Vector3 = fixed.basis * Vector3(0.0, 1.0, 0.0)
	var fixed_side: Vector3 = fixed.basis * Vector3(1.0, 0.0, 0.0)
	print("   fixed offset: bore elevation %+5.1f, bore yaw %+5.1f, top-up %.2f, side-level %+.2f, muzzle %.2f m ahead of the head, %+.2f up" % [
		rad_to_deg(asin(fixed_bore.y)), rad_to_deg(atan2(fixed_bore.x, fixed_bore.z)), fixed_top.y, fixed_side.y,
		(fixed * Vector3(0.0, 0.062, -0.143)).z - _pose(skeleton, "Head").origin.z, (fixed * Vector3(0.0, 0.062, -0.143)).y - _pose(skeleton, "Head").origin.y])
	print("   GUN_IN_HAND x %s y %s z %s o %s" % [_v(rel.basis.x), _v(rel.basis.y), _v(rel.basis.z), _v(rel.origin)])
	return "%-16s t=%.2f  forearm %+5.1f deg | right palm from head fwd %.2f up %+.2f right %+.2f | left palm to GripL %.1f cm (fwd %+.1f up %+.1f side %+.1f)" % [
		clip, t, elevation, palm_r.z - head.z, palm_r.y - head.y, -(palm_r.x - head.x),
		palm_l.distance_to(left_at) * 100.0,
		(palm_l - left_at).dot(-z) * 100.0, (palm_l - left_at).dot(y) * 100.0, (palm_l - left_at).dot(x) * 100.0]


func _pose(skeleton: Skeleton3D, bone: String) -> Transform3D:
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone))


func _v(v: Vector3) -> String:
	return "(%.4f, %.4f, %.4f)" % [v.x, v.y, v.z]
