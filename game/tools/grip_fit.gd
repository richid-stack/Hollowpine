extends SceneTree
## Fits both hands to a pistol, once per gun model, and writes what the game needs to hold it without a finger going
## through it: where each hand lies on the gun, and how far each finger joint is bent.
##
##   godot --headless --path game -s res://tools/grip_fit.gd
##
## Environment: GRIP_MODEL (another character .glb; give GRIP_OUT too), GRIP_WEAPON (default "pistol"), GRIP_OUT (default res://assets/weapons/<weapon>.grip.json),
## GRIP_QUICK=1 (fewer search rounds, to try things out), GRIP_STAND_IN=1 (fit the plain stand-in pistol that public builds
## use, and write res://data/grip_<weapon>.json, which is kept in the repository).
##
## How it works, in plain words:
##  1. The gun's triangles become a solid: a grid of distances to its surface, negative inside (class GripSolid).
##  2. The character's own skin (not a rough tube) is used for the hands: every skin point that follows a hand or finger
##     bone is kept, so "touching" means the real skin touches.
##  3. For a hand placed on the gun, each finger takes the bend of its joints (out of all it can make) that puts as much
##     of its skin as possible on the gun's surface (or on the other hand's fingers) with none of it inside.
##  4. The hand's own place on the gun is searched: it should stay close to where the recorded motion puts it, rest its
##     palm on the grip, and let the fingers wrap, with no skin inside the gun.
## The game then plays back the result (see AimPose and FistPose).

const MODEL := "res://assets/character/hero.glb"
const STEP := 0.0025  ## the solid's grid, in metres
const PAD := 0.04
const SIDES := ["Right", "Left"]
const FINGER_NAMES := ["Index", "Middle", "Ring", "Pinky", "Thumb"]
## How far each joint may bend at most on this grip (degrees): the shooting hand's index finger only goes as far as the
## trigger (it is held to it by the fit, see _trigger), the others wrap round the grip as far as it lets them.
const LIMITS := {
	"Index": [45.0, 75.0, 45.0],
	"Middle": [90.0, 105.0, 65.0],
	"Ring": [90.0, 105.0, 65.0],
	"Pinky": [95.0, 105.0, 65.0],
	"Thumb": [28.0, 36.0, 28.0],
}
const TOLERANCE_MM := 0.4  ## skin may sink this far into the gun (the grid is not finer than this)

var _skeleton: Skeleton3D
var _model: Node
var _stand_in := false
var _chains := {}  ## side -> the 15 links FistPose bends (bone, axis in the parent's frame, degrees)
var _points := {}  ## bone name -> skin points in that bone's own frame
var _rest_local := {}  ## bone index -> the bone's resting transform in its parent
var _solid: GripSolid
var _trigger := Vector3.ZERO  ## the front of the trigger, in the gun's space: where the shooting hand's index finger rests
var _checks := 0


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var weapon := OS.get_environment("GRIP_WEAPON") if OS.get_environment("GRIP_WEAPON") != "" else "pistol"
	var quick := OS.get_environment("GRIP_QUICK") == "1"
	_stand_in = OS.get_environment("GRIP_STAND_IN") == "1"
	_load_character()
	_solid = _build_solid(weapon)
	print("GRIP solid: %d x %d x %d cells in %.1f s" % [_solid.nx, _solid.ny, _solid.nz, (Time.get_ticks_msec() - started) / 1000.0])
	print("GRIP the middle of the grip is %.1f mm inside the surface" % (-_solid.at(Vector3.ZERO) * 1000.0))
	_trigger = _find_trigger()
	print("GRIP the trigger is at (%.1f, %.1f, %.1f) mm" % [_trigger.x * 1000.0, _trigger.y * 1000.0, _trigger.z * 1000.0])
	var prior: Dictionary = await _recorded_hands()
	var result := {"weapon": weapon}
	# the shooting hand first, then the other one, which may lie over its fingers
	for side: String in SIDES:
		var start: Transform3D = prior[side]
		var weight := 1.0
		if side == "Left":
			# the supporting hand starts as the mirror image of the shooting hand, which is how two hands hold a pistol
			start = _mirrored(_transform_from(result["right"].hand_in_gun))
			start.origin += Vector3(0.0, -0.012, -0.010)  # a little lower and forward: the palm on the left of the grip, the fingers round its front
			weight = 0.25
		var fit := _fit_hand(side, start, quick, weight)
		result[side.to_lower()] = fit
		if side == "Right":
			_solid.capsules = _finger_capsules("Right", fit) + _palm_capsules("Right", fit)
	var path := OS.get_environment("GRIP_OUT")
	if path == "":
		path = ("res://data/grip_%s.json" if _stand_in else "res://assets/weapons/%s.grip.json") % weapon
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("GRIP written to %s after %.0f s" % [path, (Time.get_ticks_msec() - started) / 1000.0])
	quit()


# ------------------------------------------------------------------------------------------------ the character
## GRIP_MODEL picks another character (the ready-made ones have different hands, so each needs its own fit).
func _model_path() -> String:
	var other := OS.get_environment("GRIP_MODEL")
	return other if other != "" else MODEL


func _load_character() -> void:
	var model := (load(_model_path()) as PackedScene).instantiate()
	_model = model
	root.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var fists := FistPose.new()
	_skeleton.add_child(fists)
	fists._prepare(_skeleton)
	for side: String in SIDES:
		_chains[side] = fists._chains[side]
		for link: Dictionary in _chains[side]:
			_rest_local[link.bone] = _skeleton.get_bone_rest(link.bone)
	_points = GripSolid.hand_points(model)
	var total := 0
	for key: String in _points:
		total += (_points[key] as PackedVector3Array).size()
	print("GRIP skin: %d points on the hands (%d on the right palm)" % [total, (_points["RightHand"] as PackedVector3Array).size()])


## The gun's own shape (and the rail light, if the model mounts one) as a solid.
func _build_solid(weapon: String) -> GripSolid:
	var gun := GunModel.build(weapon, _stand_in)
	GunModel.mount_light(gun)  # the man carries a torch on the rail: hands keep clear of it too
	return GripSolid.from_triangles(GripSolid.gun_triangles(gun), STEP, PAD)


## Where the recorded pistol motion has each hand, in the gun's own space (the gun being held as AimPose holds it).
func _recorded_hands() -> Dictionary:  # waits for frames, so the animation is applied
	var player := _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var out := {}
	var sum := {"Right": [], "Left": []}
	for t in [0.2, 0.5, 0.8]:
		player.play("pistol_aim")
		player.seek(player.get_animation("pistol_aim").length * t, true)
		await process_frame
		await process_frame
		var gun_in_hand := Transform3D(AimPose.GUN_IN_HAND.basis.orthonormalized(), AimPose.GUN_IN_HAND.origin)
		var gun := _skeleton.get_bone_global_pose(_skeleton.find_bone("RightHand")) * gun_in_hand
		for side: String in SIDES:
			sum[side].append(gun.affine_inverse() * _skeleton.get_bone_global_pose(_skeleton.find_bone(side + "Hand")))
	for side: String in SIDES:
		var first: Transform3D = sum[side][0]
		var origin := Vector3.ZERO
		for xf: Transform3D in sum[side]:
			origin += xf.origin / 3.0
		out[side] = Transform3D(first.basis.orthonormalized(), origin)
	return out


## Where the trigger is: the thin blade that hangs inside the trigger guard, ahead of the grip. It is found as the solid
## in the open space of the guard (low down, between the grip and the front of the guard); its middle is where the fingertip rests.
func _find_trigger() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for xi in range(-3, 4):
		for y_mm in range(14, 35):
			for z_mm in range(-58, -33):
				var p := Vector3(xi * 0.001, y_mm * 0.001, z_mm * 0.001)
				if _solid.at(p) < 0.0015:
					sum += p
					count += 1
	if count < 20:
		return Vector3(0.0, 0.024, -0.043)
	return sum / count


# ------------------------------------------------------------------------------------------------ the hand
## A joint's resting transform with its bend applied: the bend turns the bone about `axis` in its parent's frame.
func _bent(link: Dictionary, degrees: float) -> Transform3D:
	var rest: Transform3D = _rest_local[link.bone]
	var turn := Quaternion(link.axis, deg_to_rad(degrees))
	return Transform3D(Basis(turn * (link.adduct as Quaternion) * rest.basis.get_rotation_quaternion()), rest.origin)


## The transform from a finger bone's own frame to the hand's frame, for a bend of each joint in `angles` (3, degrees).
func _chain_frames(side: String, finger: int, angles: Array) -> Array[Transform3D]:
	var links: Array = _chains[side]
	var frames: Array[Transform3D] = []
	var at := Transform3D.IDENTITY
	for j in 3:
		at = at * _bent(links[finger * 3 + j], float(angles[j]))
		frames.append(at)
	return frames


func _bone_name(side: String, finger: int, joint: int) -> String:
	return "%sHand%s%d" % [side, FINGER_NAMES[finger], joint + 1]


## How far a set of skin points sinks into the solid, in millimetres (0 when none does), and the closest one.
func _depth(points: PackedVector3Array, xf: Transform3D) -> float:
	var worst := 0.0
	for p in points:
		var d := _solid.at(xf * p)
		if d < worst:
			worst = d
	return -worst * 1000.0


func _closest(points: PackedVector3Array, xf: Transform3D) -> float:
	var best := 1.0
	for p in points:
		best = minf(best, _solid.at(xf * p))
	return best * 1000.0


## How far, in millimetres, the fingertip's skin is from the front of the trigger (the shooting hand's index finger).
func _trigger_gap(side: String, hand_in_gun: Transform3D, bend: Array, full := false) -> float:
	var frames := _chain_frames(side, 0, bend)
	var xf: Transform3D = hand_in_gun * frames[2]
	var best := 99.0
	for p: Vector3 in _cloud(_bone_name(side, 0, 2), full):
		best = minf(best, (xf * p).distance_to(_trigger) * 1000.0)
	return best


## The bend of every finger joint (degrees, 15 numbers in the order FistPose bends them) for a hand lying at
## `hand_in_gun`: each finger takes the pose, among those it can make, with none of its skin in the gun (or the other
## hand) and as much of it as possible on the surface. `levels` sets how finely the bends are tried.
func _close(side: String, hand_in_gun: Transform3D, levels := 4, full := false) -> Array:
	var angles: Array = []
	for finger in 5:
		angles.append_array(_pose_finger(side, hand_in_gun, finger, levels, full))
	return angles


## How much each joint of a finger wants to touch the gun (the first two bones carry the grip; the thumb and the
## trigger finger only lie on it).
func _contact_weights(side: String, finger: int) -> Array:
	if finger == 4:
		return [0.3, 0.3, 0.1]
	if finger == 0 and side == "Right":
		return [0.0, 0.0, 0.0]  # the trigger finger is held to the trigger instead, not to the frame
	return [1.0, 1.0, 0.4]


func _pose_finger(side: String, hand_in_gun: Transform3D, finger: int, levels: int, full: bool) -> Array:
	var limit: Array = LIMITS[FINGER_NAMES[finger]]
	if side == "Left" and finger == 0:
		limit = LIMITS["Middle"]  # the supporting hand's index finger wraps round like the others
	var weights := _contact_weights(side, finger)
	var on_trigger := finger == 0 and side == "Right"
	var best: Array = [0.0, 0.0, 0.0]
	var best_cost := 1e18
	var clouds: Array = []
	for j in 3:
		clouds.append(_cloud(_bone_name(side, finger, j), full))
	for a in levels + 1:
		for b in levels + 1:
			for c in levels + 1:
				var bend := [float(limit[0]) * a / levels, float(limit[1]) * b / levels, float(limit[2]) * c / levels]
				var frames := _chain_frames(side, finger, bend)
				var depth := 0.0
				var cost := 0.0
				for j in 3:
					var xf: Transform3D = hand_in_gun * frames[j]
					var nearest := 99.0
					for p: Vector3 in clouds[j]:
						nearest = minf(nearest, _solid.at(xf * p) * 1000.0)
					depth = maxf(depth, -nearest)
					var gap := minf(maxf(nearest, 0.0), 25.0)
					cost += float(weights[j]) * gap * gap
				if depth > TOLERANCE_MM:
					cost += 400.0 + 60.0 * depth
				# between equally good poses, the more closed one (a hand holding a gun grips it)...
				cost -= 0.01 * (bend[0] + bend[1] + bend[2])
				# ...and the more natural one: the joints of a curling finger move together (the tip joint follows the middle
				# one, the knuckle follows the two)
				if finger < 4:
					var tip_off: float = float(bend[2]) - 0.62 * float(bend[1])
					var knuckle_off: float = float(bend[0]) - 0.78 * float(bend[1])
					cost += 0.004 * (tip_off * tip_off + knuckle_off * knuckle_off)
				if cost < best_cost:
					best_cost = cost
					best = bend
	return best


## Every few skin points of a bone (all of them when `full`): the search does not need them all.
func _cloud(bone_name: String, full: bool) -> PackedVector3Array:
	var all: PackedVector3Array = _points.get(bone_name, PackedVector3Array())
	if full or all.size() <= 40:
		return all
	var out := PackedVector3Array()
	var stride := ceili(all.size() / 40.0)
	for i in range(0, all.size(), stride):
		out.append(all[i])
	return out


## Where each finger bone lies once the hand is on the gun with these bends: the finger as capsules (for the other hand to
## avoid), from joint to joint, as thick as the skin around it.
func _finger_capsules(side: String, fit: Dictionary) -> Array:
	var hand_in_gun := _transform_from(fit.hand_in_gun)
	var capsules: Array = []
	var angles: Array = fit.fingers
	for finger in 5:
		var frames := _chain_frames(side, finger, [angles[finger * 3], angles[finger * 3 + 1], angles[finger * 3 + 2]])
		var joints: Array[Vector3] = []
		for j in 3:
			joints.append((hand_in_gun * frames[j]).origin)
		var tip: Vector3 = joints[2] + (joints[2] - joints[1]) * 0.8
		joints.append(tip)
		for j in 3:
			var xf: Transform3D = hand_in_gun * frames[j]
			var radius := 0.0
			var pts: PackedVector3Array = _points.get(_bone_name(side, finger, j), PackedVector3Array())
			for p in pts:
				var q := xf * p
				var ab := joints[j + 1] - joints[j]
				var t := clampf((q - joints[j]).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
				radius += q.distance_to(joints[j] + ab * t)
			radius /= maxf(pts.size(), 1)
			capsules.append([joints[j], joints[j + 1], radius * 0.95])
	return capsules


## The same hand placement on the other side of the gun: reflected across the gun's middle plane. The left hand bone's axes are
## the right one's reflected with one axis turned round, which is found by comparing the two at rest.
func _mirrored(right_in_gun: Transform3D) -> Transform3D:
	var reflect := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))
	var rest_r := _skeleton.get_bone_global_rest(_skeleton.find_bone("RightHand")).basis.orthonormalized()
	var rest_l := _skeleton.get_bone_global_rest(_skeleton.find_bone("LeftHand")).basis.orthonormalized()
	var best := Basis.IDENTITY
	var best_error := 1e9
	for flip in [Basis.from_scale(Vector3(-1, 1, 1)), Basis.from_scale(Vector3(1, -1, 1)), Basis.from_scale(Vector3(1, 1, -1))]:
		var candidate: Basis = reflect * rest_r * flip
		var error := (rest_l.inverse() * candidate).get_rotation_quaternion().get_angle()
		if error < best_error:
			best_error = error
			best = flip
	print("GRIP the left hand bone is the right one's mirror image to within %.1f deg" % rad_to_deg(best_error))
	return Transform3D((reflect * right_in_gun.basis * best).orthonormalized(), reflect * right_in_gun.origin)


## The palm and the back of the hand as capsules (for the other hand to avoid): from the wrist to the middle of the knuckles.
func _palm_capsules(side: String, fit: Dictionary) -> Array:
	var hand_in_gun := _transform_from(fit.hand_in_gun)
	var pts: PackedVector3Array = _points[side + "Hand"]
	var centre := Vector3.ZERO
	for p in pts:
		centre += p / pts.size()
	var a := hand_in_gun.origin
	var b := hand_in_gun * centre
	var radius := 0.0
	for p in pts:
		var q := hand_in_gun * p
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		radius += q.distance_to(a + ab * t)
	return [[a, b, radius / pts.size() * 0.9]]


func _transform_from(values: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(values[0], values[1], values[2]), Vector3(values[3], values[4], values[5]), Vector3(values[6], values[7], values[8])), Vector3(values[9], values[10], values[11]))


func _transform_to(xf: Transform3D) -> Array:
	var b := xf.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, xf.origin.x, xf.origin.y, xf.origin.z]


# ------------------------------------------------------------------------------------------------ the search
## A score for a hand lying at `hand_in_gun` (lower is better), with the finger bends that go with it.
func _score(side: String, hand_in_gun: Transform3D, prior: Transform3D, prior_weight := 1.0) -> Dictionary:
	var angles := _close(side, hand_in_gun)
	var palm: PackedVector3Array = _points[side + "Hand"]
	var cost := 0.0
	# nothing of the hand may be inside the gun (the fingers are closed to avoid it; the palm and any finger that
	# could not avoid it are what is left)
	var deepest := _depth(palm, hand_in_gun)
	for finger in 5:
		var frames := _chain_frames(side, finger, [angles[finger * 3], angles[finger * 3 + 1], angles[finger * 3 + 2]])
		for j in 3:
			deepest = maxf(deepest, _depth(_points.get(_bone_name(side, finger, j), PackedVector3Array()), hand_in_gun * frames[j]))
	cost += deepest * deepest * 40.0
	# the palm rests on the grip, on the side of it that is this hand's own (a right hand lies on the grip's right side)
	var near: Array = []  # [distance (mm), how far to the right of the gun's middle (mm)]
	for p in palm:
		var q := hand_in_gun * p
		near.append(Vector2(_solid.at(q) * 1000.0, q.x * 1000.0))
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var touching: Array = []
	for item: Vector2 in near:
		if item.x < 3.0 or touching.size() < 24:
			touching.append(item)
	var pad := 0.0
	var lean := 0.0
	for item: Vector2 in touching:
		pad += item.x / touching.size()
		lean += item.y / touching.size()
	cost += 6.0 * maxf(pad - 1.5, 0.0) * maxf(pad - 1.5, 0.0)
	var side_sign := 1.0 if side == "Right" else -1.0
	var short := maxf(0.0, 9.0 - lean * side_sign)
	cost += 1.5 * short * short
	# the fingers that wrap come to rest on the gun: the skin of the first two bones of each touches it
	var wrapped := 0.0
	for finger in ([0, 1, 2, 3] if side == "Left" else [1, 2, 3]):
		var frames := _chain_frames(side, finger, [angles[finger * 3], angles[finger * 3 + 1], angles[finger * 3 + 2]])
		var gap := 99.0
		for j in 2:
			gap = minf(gap, _closest(_points.get(_bone_name(side, finger, j), PackedVector3Array()), hand_in_gun * frames[j]))
		wrapped += gap
		cost += 4.0 * maxf(gap - 1.0, 0.0) * maxf(gap - 1.0, 0.0)
	# a hand that holds a gun grips it: the three fingers that wrap close their first two joints well round the grip
	for finger in ([0, 1, 2, 3] if side == "Left" else [1, 2, 3]):
		var closed: float = (float(angles[finger * 3]) + float(angles[finger * 3 + 1])) * 0.5
		cost += 0.05 * maxf(70.0 - closed, 0.0) * maxf(70.0 - closed, 0.0)
	# the shooting hand's index fingertip rests on the trigger
	var trigger_gap := 0.0
	if side == "Right":
		trigger_gap = _trigger_gap(side, hand_in_gun, [angles[0], angles[1], angles[2]])
		cost += 4.0 * trigger_gap * trigger_gap
	# the thumb lies along the frame, touching it
	var thumb_frames := _chain_frames(side, 4, [angles[12], angles[13], angles[14]])
	var thumb_gap := 99.0
	for j in 3:
		thumb_gap = minf(thumb_gap, _closest(_points.get(_bone_name(side, 4, j), PackedVector3Array()), hand_in_gun * thumb_frames[j]))
	cost += 3.0 * maxf(thumb_gap - 1.0, 0.0) * maxf(thumb_gap - 1.0, 0.0)
	# ...and points forward, along the slide, as a thumb does on a pistol (not up into the air)
	var thumb_from: Vector3 = (hand_in_gun * thumb_frames[0]).origin
	var thumb_to: Vector3 = (hand_in_gun * thumb_frames[2]).origin
	var thumb_forward := -(thumb_to - thumb_from).normalized().z
	cost += 800.0 * maxf(0.8 - thumb_forward, 0.0) * maxf(0.8 - thumb_forward, 0.0)
	# the hand stays near where the recorded motion has it
	var shift := (hand_in_gun.origin - prior.origin).length() * 1000.0
	var turn := rad_to_deg((prior.basis.inverse() * hand_in_gun.basis).get_rotation_quaternion().get_angle())
	cost += prior_weight * (0.03 * shift * shift + 0.07 * turn * turn)
	return {"cost": cost, "angles": angles, "deepest": deepest, "pad": pad, "wrapped": wrapped / 3.0, "thumb": thumb_gap, "thumb_forward": thumb_forward, "trigger": trigger_gap, "lean": lean * side_sign, "shift": shift, "turn": turn}


## An evolution search from `start`: small random moves of the hand's place, kept when they score better.
func _search(side: String, start: Transform3D, prior: Transform3D, prior_weight: float, rounds: int, sigma_t: float, sigma_r: float) -> Array:
	var best := start
	var best_score := _score(side, best, prior, prior_weight)
	for round in rounds:
		var improved := false
		for child in 10:
			var t := Vector3(randfn(0.0, sigma_t), randfn(0.0, sigma_t), randfn(0.0, sigma_t))
			var r := Vector3(randfn(0.0, sigma_r), randfn(0.0, sigma_r), randfn(0.0, sigma_r))
			var turn_basis := Basis(Quaternion(r.normalized(), r.length())) if r.length() > 1e-6 else Basis.IDENTITY
			var candidate := Transform3D(turn_basis * best.basis, best.origin + t)
			var score := _score(side, candidate, prior, prior_weight)
			if score.cost < best_score.cost:
				best = candidate
				best_score = score
				improved = true
		if not improved:
			sigma_t *= 0.8
			sigma_r *= 0.8
	return [best, best_score]


func _fit_hand(side: String, prior: Transform3D, quick: bool, prior_weight := 1.0) -> Dictionary:
	var first := _score(side, prior, prior, prior_weight)
	print("GRIP %s hand, as recorded: cost %.0f, deepest %.1f mm, palm %.1f mm from the grip, fingers %.1f mm from it, thumb %.1f mm" % [side, first.cost, first.deepest, first.pad, first.wrapped, first.thumb])
	seed(20261213)
	# several starting places (the one given and a few near it), a short search from each, then the best goes on
	var starts: Array[Transform3D] = [prior]
	for k in (1 if quick else 5):
		var t := Vector3(randfn(0.0, 0.010), randfn(0.0, 0.010), randfn(0.0, 0.010))
		var r := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0))
		var turn_basis := Basis(Quaternion(r.normalized(), deg_to_rad(14.0)))
		starts.append(Transform3D(turn_basis * prior.basis, prior.origin + t))
	var best := prior
	var best_score := {"cost": 1e18}
	for start: Transform3D in starts:
		var found := _search(side, start, prior, prior_weight, 4 if quick else 14, 0.008, deg_to_rad(8.0))
		print("GRIP %s start: cost %.0f" % [side, found[1].cost])
		if found[1].cost < best_score.cost:
			best = found[0]
			best_score = found[1]
	var longer := _search(side, best, prior, prior_weight, 6 if quick else 30, 0.004, deg_to_rad(4.0))
	if longer[1].cost < best_score.cost:
		best = longer[0]
		best_score = longer[1]
	print("GRIP %s hand: cost %.0f, deepest %.1f mm, palm %.1f mm, fingers %.1f mm, thumb %.1f mm, fingertip %.1f mm off the trigger, thumb points %.2f forward, palm %.1f mm to its own side, moved %.1f mm and turned %.1f deg" % [side, best_score.cost, best_score.deepest, best_score.pad, best_score.wrapped, best_score.thumb, best_score.trigger, best_score.thumb_forward, best_score.lean, best_score.shift, best_score.turn])
	var final := _close(side, best, 8, true)
	print("GRIP %s hand, final bends: %s" % [side, final.map(func(x: float) -> int: return roundi(x))])
	return {"hand_in_gun": _transform_to(best), "fingers": final}
