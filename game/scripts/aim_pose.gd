class_name AimPose
extends SkeletonModifier3D
## Holds the gun. Recorded motion knows nothing about guns, so this puts the gun where it belongs for what the man is
## doing (in the holster, low at his hip, raised at the eye, down by the belt for a reload) and then reaches his hands to
## the gun's grips, shoulder to elbow to wrist, like a real arm. The spine leans and turns to follow the aim, and the
## head looks where the gun points.
##
## When the character has the recorded pistol clips (Fighter.gun_clips) the arms of a raised gun come from real motion
## and the gun is simply held by the right hand. What is left for this script is small: it turns the spine a little so that
## the barrel points exactly at the aim, nudges the other hand onto its grip, and kicks the arms back for a shot. The
## calculated pose below is used for everything the clips do not cover (holster, draw, carried low) and as a fallback.
##
## It runs last on the skeleton, after the recorded motion, the hit reactions and the fists. All the numbers here are in
## the skeleton's own space: +Z is the way the body faces, +Y up, and the man's right is -X.

## Where the gun sits when it is low and carried, the holster, and raised (offsets from hips or shoulders).
const LOW_AT := Vector3(-0.2, 0.09, 0.3)
const HOLSTER_AT := Vector3(-0.205, -0.03, 0.0)
const RAISED_AHEAD := 0.47  ## metres from the shoulders to the middle of the grip with the gun up
const RAISED_RIGHT := 0.055
const BELT_POUCH := Vector3(0.17, 0.02, 0.11)  ## from the hips: where the spare magazine comes from
## How much of the aim's turn and tilt each bone of the spine and head takes.
const TILT := {"Spine": 0.12, "Spine1": 0.18, "Spine2": 0.22, "Neck": 0.14, "Head": 0.2}
const TURN := {"Spine": 0.1, "Spine1": 0.2, "Spine2": 0.25, "Neck": 0.1, "Head": 0.15}

## Where the gun sits in the right hand while the recorded pistol clips play: the gun's frame in the hand bone's frame
## (gun level, barrel along the forearm, the palm on the grip). Measured on the character from the level aim clip by
## tools/view/grip_probe.gd, which prints it again if the character or the clips change.
const GUN_IN_HAND := Transform3D(
	Basis(Vector3(0.9972, -0.0294, -0.0690), Vector3(0.0712, 0.0795, 0.9943), Vector3(-0.0237, -0.9964, 0.0814)),
	Vector3(0.0069, 0.0770, -0.0279))
## How the turn that points the barrel at the aim is shared among the spine bones (the shares add up to one).
const FIX_SHARE := {"Spine": 0.2, "Spine1": 0.35, "Spine2": 0.45}
## The recorded aim-up and aim-down clips lean the whole body back or bow it. A man holding a pistol steeply up or down
## mostly swings his arms: this much (0 to 1) of that lean is taken out of the spine, and the arms do the rest.
const RELIEF := 0.7
## Of the turn that raises or lowers the barrel to the aim, this share is made at the shoulders (the arms swing) and the
## rest in the spine. Turning to the side is always made in the spine.
const ARM_SHARE := 0.75
## The shooting stance (see `_extend`): how straight the arms are (1 would lock the elbows), how far below the head
## bone the middle of the grip sits (this puts the sights on the eye's line), and how far the gun sits to the right.
const STRAIGHT := 0.955
const GRIP_BELOW_HEAD := 0.005
const STANCE_RIGHT := 0.025
## The kick of a shot on the arms, in radians at full recoil: shoulders, then wrists. Together they flip the muzzle up.
const KICK_ARM := 0.035
const KICK_WRIST := 0.06
## How far from the wrist to the middle of the palm, as a fraction of the way to the knuckle of the middle finger.
const PALM := 0.55

var fighter: Fighter

var _prepared := false
var _arm := {}  ## "Left"/"Right" -> {"l1", "l2", "palm" (wrist to palm centre at rest), "a0", "n0", "rest" (hand rest basis)}
var _dir := Vector3(0.0, 0.0, 1.0)  ## the smoothed aim, in skeleton space
var _raise := 0.0  ## how far the gun is lifted to the aim (0 carried low, 1 up at the eye)
var _right_w := 0.0
var _left_w := 0.0
var _reload := 0.0  ## how far the gun is brought to the chest for a reload
var _gun_in_hand := Transform3D(GUN_IN_HAND.basis.orthonormalized(), GUN_IN_HAND.origin)
var _left_in_gun: Variant = null  ## where the other hand lies on the gun (a Transform3D), once the gun's grip is known
var _right_in_gun: Variant = null  ## the same for the shooting hand
var _fix := Quaternion.IDENTITY  ## the turn that points the barrel at the aim, smoothed so that a shot's kick still shows
var _clip := 0.0  ## how much the recorded pistol hold is in charge (the fighter's gun_layer, 0 without clips)
## How far the spine is bowed or leant, in degrees (hips against upper chest), as the pose code left it this frame. The
## skeleton reads back the plain recorded pose from outside, so tests and probes read this instead.
var spine_bow := 0.0
var _spine_level: Dictionary = {}  ## the spine's turns in the level hold (the first frame of pistol_idle), by bone name


## 0 to 1: how much the other hand is on the gun (for closing its fingers).
func left_hand_on_gun() -> float:
	return _left_w


## 0 to 1: how much the other hand is held to the gun's grip (not during the reload, when it fetches the magazine).
func left_hand_held() -> float:
	return _left_w * (1.0 - _reload)


## The gun's grip, as worked out by tools/grip_fit.gd: the shooting hand takes its place on the gun, and the other
## hand is put on the gun in the same way.
func set_grip(grip: Grip) -> void:
	if grip == null:
		return
	_gun_in_hand = grip.right_hand.affine_inverse()
	_right_in_gun = grip.right_hand
	_left_in_gun = grip.left_hand


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if fighter == null or skeleton == null:
		return
	var gun := fighter.gun
	var torch := fighter.torch()
	if gun == null or gun.model == null:
		if torch != null:  # no gun, but a torch in the hand
			var wanted_dir := (skeleton.global_transform.basis.inverse() * fighter.aim_direction()).normalized()
			_dir = _dir.slerp(wanted_dir, 1.0 - exp(-14.0 * get_process_delta_time())).normalized() if _dir.dot(wanted_dir) > -0.99 else wanted_dir
			_place_torch(skeleton, null, Transform3D.IDENTITY)
		return
	if not _prepared:
		_prepare(skeleton)
	var delta := get_process_delta_time()
	var down := fighter.mode == Fighter.Mode.DOWN
	var flinching := fighter.mode == Fighter.Mode.REACT
	# --- what is wanted
	var up_goal := 0.0
	if gun.state == Firearm.State.READY or gun.state == Firearm.State.RELOADING:
		up_goal = maxf(gun.aim_amount, 1.0 if gun.since_shot < 0.8 else 0.0)
	_raise = move_toward(_raise, up_goal, delta * 7.0)
	var reload_goal := 0.0
	if gun.state == Firearm.State.RELOADING:
		var p := gun.reload_progress()
		reload_goal = smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.86, 1.0, p))
	_reload = move_toward(_reload, reload_goal, delta * 6.0)
	var in_hand := gun.ready_amount > 0.001 and not down
	var right_goal := smoothstep(0.0, 0.3, gun.ready_amount) if in_hand else 0.0
	var left_goal := maxf(gun.aim_amount, _reload) if in_hand and gun.ready_amount > 0.99 else 0.0
	if flinching:
		right_goal *= 0.55
		left_goal *= 0.3
	_right_w = move_toward(_right_w, right_goal, delta * 5.0)
	_left_w = move_toward(_left_w, left_goal, delta * 6.0)
	# --- the aim, in skeleton space, steadied
	var wanted := (skeleton.global_transform.basis.inverse() * fighter.aim_direction()).normalized()
	_dir = _dir.slerp(wanted, 1.0 - exp(-22.0 * delta)).normalized() if _dir.dot(wanted) > -0.99 else wanted
	_clip = fighter.gun_layer if fighter.gun_clips and not down else 0.0
	# --- the body follows the aim (the spine only as far as the recorded hold does not already do it)
	if _raise > 0.001 and not down:
		_lean_to_aim(skeleton, _raise, 1.0 - _clip)
	# --- the recorded hold: the barrel is turned exactly onto the aim, the shot kicks the arms back
	var held := Transform3D.IDENTITY
	if _clip > 0.001:
		_relieve_spine(skeleton)
		_point_the_barrel(skeleton, gun, delta)
		_kick(skeleton, gun.recoil_pose * _clip)
		held = skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")) * _gun_in_hand
	# --- the gun
	var placed := _gun_transform(skeleton, gun, down)
	if _clip > 0.001:
		placed = placed.interpolate_with(held, _clip)
	var stance := smoothstep(0.0, 1.0, _raise) * _clip * (1.0 - _reload)
	if stance > 0.001 and not down:
		placed = _extend(skeleton, gun, placed, stance)
	gun.transform = placed
	_place_torch(skeleton, gun, placed)
	if _clip > 0.001 and _left_w > 0.001:
		# the other hand is where the recording put it, a few centimetres off the grip: it is brought the rest of the way
		# (not during the reload, when the recording sends it for the magazine)
		if _left_in_gun != null:
			_place_hand(skeleton, "Left", placed * (_left_in_gun as Transform3D), _clip * (1.0 - _reload))
		else:
			_snap_hand(skeleton, "Left", placed * gun.marker("GripL").origin, _clip * (1.0 - _reload))
	spine_bow = rad_to_deg((skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).basis * Vector3.UP).angle_to(
		skeleton.get_bone_global_pose(skeleton.find_bone("Spine2")).basis * Vector3.UP))
	if down or (_right_w <= 0.001 and _left_w <= 0.001):
		return
	# --- the hands, by calculation, for whatever part of the pose the recorded hold does not cover
	var by_calculation := 1.0 - _clip
	var right_grip := placed * gun.marker("GripR")
	var left_grip := placed * gun.marker("GripL")
	if _right_in_gun != null:  # the hands lie on the gun as its worked-out grip says (the fingers are bent to match)
		right_grip = _palm_frame("Right", placed * (_right_in_gun as Transform3D))
		left_grip = _palm_frame("Left", placed * (_left_in_gun as Transform3D))
	if _right_w * by_calculation > 0.001:
		_reach(skeleton, "Right", right_grip, _right_w * by_calculation, Vector3(-0.55, -1.0, -0.35))
	if _left_w * by_calculation > 0.001:
		var target := left_grip
		if _reload > 0.01:
			target.origin = _reload_hand(skeleton, gun, placed, left_grip.origin)
		_reach(skeleton, "Left", target, _left_w * by_calculation, Vector3(0.55, -1.0, -0.35))


## The recorded pistol clips keep the elbows folded and the gun at the chest. A trained shooter pushes it out at the end
## of almost straight arms, up on the line of his eyes. The gun is moved there and both arms follow it; the hands keep
## the hold on the gun (and on each other) that the recording gives them. Returns where the gun now is.
func _extend(skeleton: Skeleton3D, gun: Firearm, placed: Transform3D, weight: float) -> Transform3D:
	if not (_arm.has("Right") and _arm.has("Left")):
		return placed
	var right_hand := skeleton.get_bone_global_pose(skeleton.find_bone("RightHand"))
	var left_hand := skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand"))
	var right_rel := placed.affine_inverse() * right_hand  # each hand in the gun's own frame
	var left_rel := placed.affine_inverse() * left_hand
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var right := skeleton.get_bone_global_pose(skeleton.find_bone("RightArm")).origin
	var left := skeleton.get_bone_global_pose(skeleton.find_bone("LeftArm")).origin
	var middle := (right + left) * 0.5
	var to_right := _dir.cross(Vector3.UP)
	to_right = to_right.normalized() if to_right.length() > 0.01 else Vector3(-1.0, 0.0, 0.0)
	var basis := Basis.looking_at(_dir, Vector3.UP).rotated(to_right, 0.11 * gun.recoil_pose)
	# start level with the shoulders' middle, at the height of the eyes, then slide out as far as both arms allow
	var start := middle + to_right * STANCE_RIGHT + Vector3.UP * (head.y - GRIP_BELOW_HEAD - middle.y)
	var reach := 10.0
	for side: Array in [["Right", right, right_rel], ["Left", left, left_rel]]:
		var info: Dictionary = _arm[side[0]]
		var wrist := Transform3D(basis, start) * (side[2] as Transform3D).origin - (side[1] as Vector3)
		var b := wrist.dot(_dir)
		var r := (float(info.l1) + float(info.l2)) * STRAIGHT
		reach = minf(reach, -b + sqrt(maxf(b * b - wrist.length_squared() + r * r, 0.0)))
	var kick := float(gun.spec.recoil.kick) * gun.recoil_pose
	var target := Transform3D(basis, start + _dir * (maxf(reach, 0.25) - kick))
	var moved := placed.interpolate_with(target, weight)
	_reach(skeleton, "Right", _palm_frame("Right", moved * right_rel), weight, Vector3(-0.6, -1.0, 0.0))
	_reach(skeleton, "Left", _palm_frame("Left", moved * left_rel), weight, Vector3(0.6, -1.0, 0.0))
	return moved


## The torch sits on the gun's rail while the gun is up, and is otherwise held at the chest, pointing where the man looks.
func _place_torch(skeleton: Skeleton3D, gun: Firearm, placed: Transform3D) -> void:
	var torch := fighter.torch()
	if torch == null:
		return
	if gun != null and gun.model != null and gun.ready_amount > 0.99 and fighter.mode != Fighter.Mode.DOWN and _raise > 0.25:
		torch.transform = placed * gun.marker("Torch")
		return
	var shoulders := (skeleton.get_bone_global_pose(skeleton.find_bone("LeftArm")).origin + skeleton.get_bone_global_pose(skeleton.find_bone("RightArm")).origin) * 0.5
	var held := shoulders + Vector3(0.16, -0.12, 0.26)
	torch.transform = Transform3D(Basis.looking_at(_dir, Vector3.UP), held)


## Where the gun is and which way it points.
func _gun_transform(skeleton: Skeleton3D, gun: Firearm, down: bool) -> Transform3D:
	var hips := skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
	var left := skeleton.get_bone_global_pose(skeleton.find_bone("LeftArm")).origin
	var right := skeleton.get_bone_global_pose(skeleton.find_bone("RightArm")).origin
	var shoulders := (left + right) * 0.5
	if down:
		var hand := skeleton.get_bone_global_pose(skeleton.find_bone("RightHand"))
		return Transform3D(hand.basis, hand.origin)
	# in the holster: muzzle down, top of the slide facing forward
	var holster_pos := hips + HOLSTER_AT
	var holster_basis := Basis.looking_at(Vector3(0.0, -1.0, 0.1).normalized(), Vector3(0.0, 0.0, 1.0))
	# carried low: forward and down
	var low_dir := (Vector3(0.0, 0.0, 1.0) + Vector3(0.0, -0.45, 0.0)).normalized()
	var low_pos := hips + LOW_AT
	# raised: pointing at the aim, in front of the shoulders and a little to the right
	var to_right := _dir.cross(Vector3.UP)
	to_right = to_right.normalized() if to_right.length() > 0.01 else Vector3(-1.0, 0.0, 0.0)
	var raised_pos := shoulders + _dir * RAISED_AHEAD + to_right * RAISED_RIGHT + Vector3(0.0, -0.035, 0.0)
	var lift := smoothstep(0.0, 1.0, _raise)
	var dir := low_dir.slerp(_dir, lift).normalized()
	var pos := low_pos.lerp(raised_pos, lift)
	var roll := 0.0
	# a reload brings the gun in to the chest and cants it
	if _reload > 0.001:
		var chest_pos := shoulders + Vector3(_dir.x, 0.0, _dir.z).normalized() * 0.34 + to_right * 0.03 + Vector3(0.0, -0.2, 0.0)
		var chest_dir := (Vector3(_dir.x, 0.0, _dir.z).normalized() + Vector3(0.0, 0.42, 0.0)).normalized()
		var k := smoothstep(0.0, 1.0, _reload)
		pos = pos.lerp(chest_pos, k)
		dir = dir.slerp(chest_dir, k).normalized()
		roll = deg_to_rad(18.0) * k
	var basis := Basis.looking_at(dir, Vector3.UP)
	if roll != 0.0:
		basis = basis.rotated(dir, -roll)
	# the kick of a shot: back along the barrel and the muzzle up
	var kick := gun.recoil_pose
	if kick > 0.001:
		pos -= dir * float(gun.spec.recoil.kick) * kick
		basis = basis.rotated(basis.x, 0.11 * kick)
	# drawing and holstering: the gun travels from the holster to where it is carried, in an arc
	var drawn := gun.ready_amount
	if drawn < 1.0:
		var arc := Vector3(0.0, 0.07, 0.04) * sin(drawn * PI)
		var carried := Transform3D(basis, pos)
		var base := Transform3D(holster_basis, holster_pos)
		var mid := Transform3D(base.basis.slerp(carried.basis, drawn), base.origin.lerp(carried.origin, drawn) + arc)
		return mid
	return Transform3D(basis, pos)


## Where the left hand is during a reload: down at the gun's magazine, to the pouch on the belt, and back with a new one.
func _reload_hand(skeleton: Skeleton3D, gun: Firearm, placed: Transform3D, grip: Vector3) -> Vector3:
	var p := gun.reload_progress()
	var well := placed * gun.marker("MagWell")
	var hips := skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
	var pouch := hips + BELT_POUCH
	if p < 0.3:
		return grip.lerp(well.origin, smoothstep(0.0, 0.3, p))
	elif p < 0.58:
		return well.origin.lerp(pouch, smoothstep(0.3, 0.58, p))
	elif p < 0.78:
		return pouch.lerp(well.origin, smoothstep(0.58, 0.78, p))
	return well.origin.lerp(grip, smoothstep(0.78, 1.0, p))


## The spine and head turn and tilt to point along the aim.
func _lean_to_aim(skeleton: Skeleton3D, weight: float, spine_share := 1.0) -> void:
	var yaw := atan2(_dir.x, _dir.z)
	var pitch := asin(clampf(_dir.y, -1.0, 1.0))
	for label: String in TILT:
		var bone := skeleton.find_bone(label)
		if bone < 0:
			continue
		var share := spine_share if FIX_SHARE.has(label) else 1.0  # the neck and head always look where the gun points
		var turn := Quaternion(Vector3.UP, yaw * float(TURN[label]) * weight * share)
		var tilt := Quaternion(Vector3.RIGHT, -pitch * float(TILT[label]) * weight * share)
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		var offset := turn * tilt
		var pose := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * offset * parent_basis * pose).normalized())


# ------------------------------------------------------------------------------------------ the recorded hold
## Turns the spine so that the barrel, as the right hand now holds the gun, points at what the man aims at: the spot he
## aims at, seen from the muzzle (or the aim's own direction when that is very close). The recording is a man aiming
## level or steeply up or down; this takes up the rest. The turn follows with a short lag, so the kick of a shot is not
## wiped away at once, and it is not made during a reload, when the gun is brought in to the chest.
func _point_the_barrel(skeleton: Skeleton3D, gun: Firearm, delta: float) -> void:
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("RightHand"))
	var held := hand * _gun_in_hand
	var bore := (held.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var muzzle: Vector3 = held * gun.marker("Muzzle").origin
	var way := skeleton.global_transform.affine_inverse() * fighter.aim_point() - muzzle
	var want := way.normalized() if way.length() > 1.5 else _dir
	var needed := Quaternion(bore, want) if bore.dot(want) > -0.99 else Quaternion.IDENTITY
	_fix = _fix.slerp(needed, 1.0 - exp(-12.0 * delta)).normalized()
	var amount := Quaternion.IDENTITY.slerp(_fix, _clip * (1.0 - _reload))
	# first the turn to the side, in the spine...
	var turned: Vector3 = amount * bore
	var side := 0.0
	if absf(bore.y) < 0.97 and absf(turned.y) < 0.97:
		side = wrapf(atan2(turned.x, turned.z) - atan2(bore.x, bore.z), -PI, PI)
	var yaw := Quaternion(Vector3.UP, side)
	for label: String in FIX_SHARE:
		_turn_in_space(skeleton, label, Quaternion.IDENTITY.slerp(yaw, float(FIX_SHARE[label])))
	# ...then the raising or lowering: the arms swing at the shoulders, and the spine takes up what they should not
	var rest := amount * yaw.inverse()
	for label: String in ["RightArm", "LeftArm"]:
		_turn_in_space(skeleton, label, Quaternion.IDENTITY.slerp(rest, ARM_SHARE))
	var spine_part := Quaternion.IDENTITY.slerp(rest, 1.0 - ARM_SHARE)
	for label: String in FIX_SHARE:
		_turn_in_space(skeleton, label, Quaternion.IDENTITY.slerp(spine_part, float(FIX_SHARE[label])))


## Takes part of the lean or bow of the recorded aim-up and aim-down clips out of the spine (see RELIEF), by turning each
## spine bone back towards how it is in the level hold.
func _relieve_spine(skeleton: Skeleton3D) -> void:
	if _spine_level.is_empty():
		var clip: Animation = fighter.animations.get_animation("pistol_idle")
		for i in clip.get_track_count():
			if clip.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var label := String(clip.track_get_path(i).get_concatenated_subnames())
			if FIX_SHARE.has(label):
				_spine_level[label] = clip.rotation_track_interpolate(i, 0.0)
		if _spine_level.is_empty():
			_spine_level["none"] = Quaternion.IDENTITY  # no spine tracks: nothing to do, and do not look again
	for label: String in _spine_level:
		var bone := skeleton.find_bone(label)
		if bone < 0:
			continue
		var now := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, now.slerp(_spine_level[label], RELIEF * _clip).normalized())


## A turn of the whole gun-holding body by the kick of a shot: the muzzle flips up, the shoulders and wrists give.
func _kick(skeleton: Skeleton3D, kick: float) -> void:
	if kick < 0.001:
		return
	for label: String in ["RightArm", "LeftArm"]:
		_turn_in_space(skeleton, label, Quaternion(Vector3.RIGHT, -KICK_ARM * kick))
	for label: String in ["RightHand", "LeftHand"]:
		_turn_in_space(skeleton, label, Quaternion(Vector3.RIGHT, -KICK_WRIST * kick))


## Turns a bone, and everything below it, by `turn` in the skeleton's space (about the bone's own joint).
func _turn_in_space(skeleton: Skeleton3D, label: String, turn: Quaternion) -> void:
	var bone := skeleton.find_bone(label)
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var pose := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * turn * parent_basis * pose).normalized())


## Brings the palm of a hand that is already nearly in place the rest of the way to `palm`, by a two-bone solution that
## keeps the elbow where it is bent now (so the arm does not swing about) and the hand's own turn as the recording has it.
func _snap_hand(skeleton: Skeleton3D, side: String, palm: Vector3, weight: float) -> void:
	if not _arm.has(side) or weight < 0.001:
		return
	var info: Dictionary = _arm[side]
	var upper := skeleton.find_bone(side + "Arm")
	var fore := skeleton.find_bone(side + "ForeArm")
	var hand := skeleton.find_bone(side + "Hand")
	var middle := skeleton.find_bone(side + "HandMiddle1")
	var hand_pose := skeleton.get_bone_global_pose(hand)
	var palm_now := hand_pose.origin + PALM * (skeleton.get_bone_global_pose(middle).origin - hand_pose.origin)
	var shift := palm - palm_now
	if shift.length() > 0.15:
		shift = shift.normalized() * 0.15
	var wrist := hand_pose.origin + shift
	var p0 := skeleton.get_bone_global_pose(upper).origin
	var elbow_now := skeleton.get_bone_global_pose(fore).origin
	var l1: float = info.l1
	var l2: float = info.l2
	var to := wrist - p0
	var d := clampf(to.length(), 0.08, (l1 + l2) * 0.998)
	var u := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (elbow_now - p0) - u * (elbow_now - p0).dot(u)
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.DOWN
	var hand_before := hand_pose.basis
	_aim_bone(skeleton, upper, fore, p0 + u * a + bend * h, weight)
	_aim_bone(skeleton, fore, hand, p0 + u * d, weight)
	var fore_basis := skeleton.get_bone_global_pose(fore).basis
	var local := (fore_basis.inverse() * hand_before).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(hand, skeleton.get_bone_pose_rotation(hand).slerp(local, weight))


## Puts a hand where `target` says (the hand bone's frame in the skeleton's space): the arm reaches for it as `_snap_hand`
## does, and the hand takes the turn. Half of a turn about the forearm is given to the forearm, so that the skin of the
## wrist is not wrung like a cloth.
func _place_hand(skeleton: Skeleton3D, side: String, target: Transform3D, weight: float) -> void:
	if not _arm.has(side) or weight < 0.001:
		return
	var info: Dictionary = _arm[side]
	var upper := skeleton.find_bone(side + "Arm")
	var fore := skeleton.find_bone(side + "ForeArm")
	var hand := skeleton.find_bone(side + "Hand")
	var hand_now := skeleton.get_bone_global_pose(hand).origin
	var shift := target.origin - hand_now
	if shift.length() > 0.15:
		shift = shift.normalized() * 0.15
	var wrist := hand_now + shift
	var p0 := skeleton.get_bone_global_pose(upper).origin
	var elbow_now := skeleton.get_bone_global_pose(fore).origin
	var l1: float = info.l1
	var l2: float = info.l2
	var to := wrist - p0
	var d := clampf(to.length(), 0.08, (l1 + l2) * 0.998)
	var u := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (elbow_now - p0) - u * (elbow_now - p0).dot(u)
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.DOWN
	_aim_bone(skeleton, upper, fore, p0 + u * a + bend * h, weight)
	_aim_bone(skeleton, fore, hand, p0 + u * d, weight)
	# the hand's turn: first the share the forearm takes (about its own length), then the hand takes the rest
	var fore_now := skeleton.get_bone_global_pose(fore).basis
	var hand_now_basis := fore_now * Basis(skeleton.get_bone_pose_rotation(hand))
	var wanted := target.basis.orthonormalized()
	var roll := (wanted * hand_now_basis.inverse()).get_rotation_quaternion()
	var forearm_axis := (skeleton.get_bone_global_pose(hand).origin - skeleton.get_bone_global_pose(fore).origin).normalized()
	var along := roll.get_axis().dot(forearm_axis) * roll.get_angle()  # the part of the turn that is a twist of the forearm
	_turn_in_space(skeleton, side + "ForeArm", Quaternion(forearm_axis, along * 0.5 * weight))
	var fore_basis := skeleton.get_bone_global_pose(fore).basis
	var local := (fore_basis.inverse() * wanted).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(hand, skeleton.get_bone_pose_rotation(hand).slerp(local, weight))


# ------------------------------------------------------------------------------------------ the arms
## Measures each arm and hand in the resting pose, once: bone lengths, which way the fingers point, which way the palm faces.
func _prepare(skeleton: Skeleton3D) -> void:
	_prepared = true
	for side: String in ["Left", "Right"]:
		var upper := skeleton.find_bone(side + "Arm")
		var fore := skeleton.find_bone(side + "ForeArm")
		var hand := skeleton.find_bone(side + "Hand")
		var middle := skeleton.find_bone(side + "HandMiddle1")
		if upper < 0 or fore < 0 or hand < 0 or middle < 0:
			continue
		var rest := func(b: int) -> Transform3D: return skeleton.get_bone_global_rest(b)
		var p_upper: Vector3 = rest.call(upper).origin
		var p_fore: Vector3 = rest.call(fore).origin
		var p_hand: Vector3 = rest.call(hand).origin
		var along: Vector3 = (rest.call(middle).origin as Vector3) - p_hand
		var a0 := along.normalized()
		# the palm faces the way the fingers curl: fingers at rest are already a little curled towards it
		var curl := Vector3.ZERO
		for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
			var b1 := skeleton.find_bone("%sHand%s1" % [side, finger])
			var b2 := skeleton.find_bone("%sHand%s2" % [side, finger])
			var b3 := skeleton.find_bone("%sHand%s3" % [side, finger])
			if b1 < 0 or b2 < 0 or b3 < 0:
				continue
			var q1: Vector3 = rest.call(b1).origin
			var q2: Vector3 = rest.call(b2).origin
			var q3: Vector3 = rest.call(b3).origin
			curl += (q3 - q2).normalized() - (q2 - q1).normalized()
		var n0 := (curl - a0 * curl.dot(a0)).normalized()
		_arm[side] = {"l1": p_upper.distance_to(p_fore), "l2": p_fore.distance_to(p_hand), "palm": along * 0.55,
			"a0": a0, "n0": n0, "rest": (rest.call(hand) as Transform3D).basis}


## A basis whose x is the finger direction and y the palm direction.
func _frame(fingers: Vector3, palm: Vector3) -> Basis:
	var x := fingers.normalized()
	var y := (palm - x * palm.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## The grip frame that `_reach` wants (fingers along -Z, palm facing +Y, origin in the middle of the palm) for a hand bone
## that is to lie at `hand` (the bone's own frame, in the skeleton's space).
func _palm_frame(side: String, hand: Transform3D) -> Transform3D:
	if not _arm.has(side):
		return hand
	var info: Dictionary = _arm[side]
	var rest: Basis = info.rest
	var fingers := (hand.basis * (rest.inverse() * (info.a0 as Vector3))).normalized()
	var palm_normal := hand.basis * (rest.inverse() * (info.n0 as Vector3))
	var middle := hand.origin + hand.basis * (rest.inverse() * (info.palm as Vector3))
	var z := -fingers
	var y := (palm_normal - z * palm_normal.dot(z)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), middle)


## Brings a hand to a grip: the palm's middle on the grip's origin, the fingers and palm lying as the grip says.
func _reach(skeleton: Skeleton3D, side: String, grip: Transform3D, weight: float, pole: Vector3) -> void:
	if not _arm.has(side):
		return
	var info: Dictionary = _arm[side]
	var upper := skeleton.find_bone(side + "Arm")
	var fore := skeleton.find_bone(side + "ForeArm")
	var hand := skeleton.find_bone(side + "Hand")
	# the hand's turn that lays its fingers and palm as the grip says (the grip's -Z is the fingers, +Y the palm)
	var want := _frame(grip.basis * Vector3(0.0, 0.0, -1.0), grip.basis * Vector3(0.0, 1.0, 0.0))
	var have := _frame(info.a0, info.n0)
	var turn := want * have.inverse()
	var hand_basis: Basis = turn * (info.rest as Basis)
	var wrist := grip.origin - turn * (info.palm as Vector3)
	# two-bone solution: the elbow sits where the two bone lengths allow, bent towards the pole
	var p0 := skeleton.get_bone_global_pose(upper).origin
	var l1: float = info.l1
	var l2: float = info.l2
	var to := wrist - p0
	var d := clampf(to.length(), 0.08, (l1 + l2) * 0.998)
	var u := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := pole - u * pole.dot(u)
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.DOWN
	var elbow := p0 + u * a + bend * h
	_aim_bone(skeleton, upper, fore, elbow, weight)
	_aim_bone(skeleton, fore, hand, p0 + u * d, weight)
	# the hand's turn is shared with the forearm, so that the wrist does not wring like a cloth
	var fore_global := skeleton.get_bone_global_pose(fore).basis
	var relative := (fore_global.inverse() * hand_basis).get_rotation_quaternion()
	var axis_local := (fore_global.inverse() * (skeleton.get_bone_global_pose(hand).origin - skeleton.get_bone_global_pose(fore).origin)).normalized()
	var projected := axis_local * Vector3(relative.x, relative.y, relative.z).dot(axis_local)
	var twist := Quaternion(projected.x, projected.y, projected.z, relative.w)
	twist = twist.normalized() if twist.length() > 0.0001 else Quaternion.IDENTITY
	var half := Quaternion.IDENTITY.slerp(twist, 0.55)
	var fore_pose := skeleton.get_bone_pose_rotation(fore)
	skeleton.set_bone_pose_rotation(fore, fore_pose.slerp((fore_pose * half).normalized(), weight))
	var fore_basis := skeleton.get_bone_global_pose(fore).basis
	var hand_local := (fore_basis.inverse() * hand_basis).get_rotation_quaternion()
	var hand_pose := skeleton.get_bone_pose_rotation(hand)
	skeleton.set_bone_pose_rotation(hand, hand_pose.slerp(hand_local, weight))


## Turns `bone` so that the line from it to `child` points at `target`, blended by `weight`.
func _aim_bone(skeleton: Skeleton3D, bone: int, child: int, target: Vector3, weight: float) -> void:
	var here := skeleton.get_bone_global_pose(bone)
	var from := (skeleton.get_bone_global_pose(child).origin - here.origin).normalized()
	var to := (target - here.origin).normalized()
	if from.dot(to) < -0.9999 or from.length() < 0.5:
		return
	var turned := Basis(Quaternion(from, to)) * here.basis
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var local := (parent_basis.inverse() * turned).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(local, weight))
