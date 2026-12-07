class_name AimPose
extends SkeletonModifier3D
## Holds the gun. Recorded motion knows nothing about guns, so this puts the gun where it belongs for what the man is
## doing (in the holster, low at his hip, raised at the eye, down by the belt for a reload) and then reaches his hands to
## the gun's grips, shoulder to elbow to wrist, like a real arm. The spine leans and turns to follow the aim, and the
## head looks where the gun points.
##
## It runs last on the skeleton, after the recorded motion, the hit reactions and the fists. All the numbers here are in
## the skeleton's own space: +Z is the way the body faces, +Y up, and the man's right is -X.

## Where the gun sits when it is low and carried, the holster, and raised (offsets from hips or shoulders).
const LOW_AT := Vector3(-0.2, 0.09, 0.3)
const HOLSTER_AT := Vector3(-0.19, -0.03, 0.0)
const RAISED_AHEAD := 0.47  ## metres from the shoulders to the middle of the grip with the gun up
const RAISED_RIGHT := 0.055
const BELT_POUCH := Vector3(0.17, 0.02, 0.11)  ## from the hips: where the spare magazine comes from
## How much of the aim's turn and tilt each bone of the spine and head takes.
const TILT := {"Spine": 0.12, "Spine1": 0.18, "Spine2": 0.22, "Neck": 0.14, "Head": 0.2}
const TURN := {"Spine": 0.1, "Spine1": 0.2, "Spine2": 0.25, "Neck": 0.1, "Head": 0.15}

var fighter: Fighter

var _prepared := false
var _arm := {}  ## "Left"/"Right" -> {"l1", "l2", "palm" (wrist to palm centre at rest), "a0", "n0", "rest" (hand rest basis)}
var _dir := Vector3(0.0, 0.0, 1.0)  ## the smoothed aim, in skeleton space
var _raise := 0.0  ## how far the gun is lifted to the aim (0 carried low, 1 up at the eye)
var _right_w := 0.0
var _left_w := 0.0
var _reload := 0.0  ## how far the gun is brought to the chest for a reload


## 0 to 1: how much the other hand is on the gun (for closing its fingers).
func left_hand_on_gun() -> float:
	return _left_w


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
	# --- the body follows the aim
	if _raise > 0.001 and not down:
		_lean_to_aim(skeleton, _raise)
	# --- the gun
	var placed := _gun_transform(skeleton, gun, down)
	gun.transform = placed
	_place_torch(skeleton, gun, placed)
	if down or (_right_w <= 0.001 and _left_w <= 0.001):
		return
	# --- the hands
	var right_grip := placed * gun.marker("GripR")
	var left_grip := placed * gun.marker("GripL")
	if _right_w > 0.001:
		_reach(skeleton, "Right", right_grip, _right_w, Vector3(-0.55, -1.0, -0.35))
	if _left_w > 0.001:
		var target := left_grip
		if _reload > 0.01:
			target.origin = _reload_hand(skeleton, gun, placed, left_grip.origin)
		_reach(skeleton, "Left", target, _left_w, Vector3(0.55, -1.0, -0.35))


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
func _lean_to_aim(skeleton: Skeleton3D, weight: float) -> void:
	var yaw := atan2(_dir.x, _dir.z)
	var pitch := asin(clampf(_dir.y, -1.0, 1.0))
	for label: String in TILT:
		var bone := skeleton.find_bone(label)
		if bone < 0:
			continue
		var turn := Quaternion(Vector3.UP, yaw * float(TURN[label]) * weight)
		var tilt := Quaternion(Vector3.RIGHT, -pitch * float(TILT[label]) * weight)
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		var offset := turn * tilt
		var pose := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * offset * parent_basis * pose).normalized())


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
