class_name Brain
extends RefCounted
## What an enemy fighter decides, many times a second. It sees the opponent as a person would: how far away,
## what they are doing, whether they are tired. It does not read the keyboard and it does not cheat: it has to
## walk up, it has the same stamina, and it can be hit while it swings.
##
## A decision is the same kind of dictionary the keyboard produces (see Fighter._intent).

var fighter: Fighter
## 0 hangs back and mostly defends; 1 never stops attacking.
var aggression := 0.6
## 0 never sees a blow coming; 1 answers almost every one. Real reactions take about a fifth of a second.
var skill := 0.5
## Strikes land from about a metre; closer than that the bodies touch.
var strike_range := 1.15

var _clock := 0.0
var _plan := "approach"
var _plan_until := 0.0
var _cooldown := 0.6
var _burst := 0  ## strikes still to throw after the first, in a combination
var _opening := ""  ## the strike that starts the plan, asked for once
var _guard_until := 0.0
var _react_at := 0.0
var _react_kind := ""
var _side := 1.0
# --- what he knows of the other man (he does not see through walls)
var sees := false  ## the line from his eyes to the other man is clear
var last_seen := Vector3.ZERO  ## where he last saw him, or heard him fire
var _seen_for := 0.0  ## how long he has had him in sight
var _pressed_until := 0.0  ## he has just been hit or shot at: he wants something solid in the way
var _cover: Variant = null  ## the spot he is making for, or sheltering at
var _cover_until := 0.0
var _no_cover_until := 0.0
var _heard: Firearm  ## the other man's gun, whose shots he listens to
# --- with a gun
var _shot_wait := 1.0  ## seconds until the next shot may go
var _burst_left := 0  ## shots still to fire in this burst
var _settle := 0.0  ## how long the gun has been up and on the target
var _wobble := Vector3.ZERO  ## how far his aim is off the spot he means to hit, in metres
var _wobble_goal := Vector3.ZERO
var _wobble_age := 0.0
var _turn_side_at := 0.0


## The opponent has started a strike. Decide, after a human delay, whether to guard it, step out of it or ignore it.
func on_swing(attacker: Fighter, _move: String) -> void:
	if attacker != fighter.target or not fighter.is_alive():
		return
	var close := fighter.global_position.distance_to(attacker.global_position) < strike_range + 0.6
	if not close or randf() > 0.25 + 0.7 * skill:
		return
	_react_at = _clock + lerpf(0.30, 0.12, skill) + randf() * 0.05
	_react_kind = "dodge" if (fighter.stamina > 25.0 and randf() < 0.2 * skill + 0.08) else "guard"


## Something hit the enemy: whatever it was planning is forgotten, and it hesitates for a moment.
func on_struck(victim: Fighter, _attacker: Fighter, _hit: Dictionary) -> void:
	if victim == fighter:
		_plan_until = 0.0
		_burst = 0
		_opening = ""
		_react_kind = ""
		_cooldown = maxf(_cooldown, lerpf(0.9, 0.3, aggression))
		_shot_wait = maxf(_shot_wait, lerpf(1.0, 0.4, aggression))  # a man who has been hit needs a moment to find his aim again
		_settle = 0.0
		_burst_left = 0
		_pressed_until = _clock + 2.0
		if is_instance_valid(_attacker):
			last_seen = _attacker.global_position


## A shot from the other man gives away where he is, and makes him want cover.
func _on_foe_shot(_shot: Dictionary) -> void:
	var foe := fighter.target
	if not is_instance_valid(foe) or not fighter.is_alive():
		return
	last_seen = foe.global_position
	if randf() < 0.25 + 0.4 * (1.0 - aggression):
		_pressed_until = _clock + 1.5


# ------------------------------------------------------------------------------------------ eyes and feet
## True when nothing solid stands between the two points (the two men themselves do not count).
func _clear(from: Vector3, to: Vector3) -> bool:
	var exclude: Array[RID] = [fighter.get_rid()]
	if is_instance_valid(fighter.target):
		exclude.append(fighter.target.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, fighter.collision_mask, exclude)
	return fighter.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Could a man standing at `spot` see the other man's chest or head?
func _sight_from(spot: Vector3, foe: Fighter) -> bool:
	var eye := spot + Vector3.UP * 1.62
	return _clear(eye, foe.global_position + Vector3.UP * 1.3) or _clear(eye, foe.global_position + Vector3.UP * 1.65)


## Can he walk straight from where he is to `spot`?
func _path_clear(spot: Vector3) -> bool:
	var here := fighter.global_position
	for height: float in [0.45, 1.2]:
		if not _clear(here + Vector3.UP * height, spot + Vector3.UP * height):
			return false
	return true


## Goes round what is in the way instead of walking into it: the direction nearest to the wanted one that is open.
func _steer(dir: Vector3) -> Vector3:
	if dir.length() < 0.1:
		return dir
	var from := fighter.global_position + Vector3.UP * 0.45
	var ahead := dir.normalized() * 1.0
	for degrees: float in [0.0, 35.0, -35.0, 70.0, -70.0, 115.0, -115.0]:
		var turned := ahead.rotated(Vector3.UP, deg_to_rad(degrees) * _side)
		if _clear(from, from + turned):
			return turned.normalized() * dir.length()
	return Vector3.ZERO


## Looks around for a spot, a short run away, that the other man cannot see into. null when there is none.
func _find_cover(foe: Fighter) -> Variant:
	var here := fighter.global_position
	var eye := foe.global_position + Vector3.UP * 1.65
	var best: Variant = null
	var best_cost := 1e9
	for radius: float in [1.5, 3.0, 4.5, 6.0]:
		for step in 16:
			var spot := here + Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, TAU * step / 16.0)
			var away := spot.distance_to(foe.global_position)
			if away < 4.0 or away > 14.0:
				continue
			var cost := radius + absf(away - 8.0) * 0.4
			if cost >= best_cost or not _path_clear(spot):
				continue
			if _clear(eye, spot + Vector3.UP * 1.5) or _clear(eye, spot + Vector3.UP * 1.0):
				continue  # still in his sight
			best = spot
			best_cost = cost
	return best


func _look(delta: float, foe: Fighter) -> void:
	if foe.gun != null and foe.gun != _heard:
		_heard = foe.gun
		_heard.fired.connect(_on_foe_shot)
	sees = _sight_from(fighter.global_position, foe)
	if sees:
		last_seen = foe.global_position
		_seen_for += delta
	else:
		_seen_for = 0.0


func decide(delta: float) -> Dictionary:
	_clock += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	var out := {}
	var foe := fighter.target
	if not is_instance_valid(foe) or not foe.is_alive() or not fighter.is_alive():
		return out
	_look(delta, foe)
	# he goes by where he believes the man is
	var to := (foe.global_position if sees else last_seen) - fighter.global_position
	to.y = 0.0
	var distance := to.length()
	var toward := to / maxf(distance, 0.001)
	var around := toward.cross(Vector3.UP) * _side
	var gun := fighter.gun
	if gun != null:
		if gun.magazine + gun.reserve > 0:
			var shooting := _decide_gun(delta, foe, distance, toward, around)
			if shooting.has("dir"):
				shooting["dir"] = _steer(shooting["dir"])
			return shooting
		if gun.state == Firearm.State.READY:
			out["draw"] = true  # nothing left to shoot: the gun goes away and he fights with his fists
			return out
	if _react_kind != "" and _clock >= _react_at:
		if _react_kind == "guard":
			_guard_until = _clock + 0.6
		else:
			out["dodge"] = true
			out["dir"] = (-toward + around * 0.6).normalized()
		_react_kind = ""
	if _clock >= _plan_until:
		_choose(distance, foe)
	var guard := _clock < _guard_until
	if not sees and distance < 1.5:
		_side = -_side if randf() < delta else _side
	match _plan:
		"approach":
			out["dir"] = toward * (1.0 if distance > 3.2 else 0.55)
		"circle":
			guard = true
			out["dir"] = around * 0.8 + toward * 0.15
		"hold":
			guard = true
		"back":
			guard = true
			out["dir"] = -toward * 0.8
	if out.has("dir"):
		out["dir"] = _steer(out["dir"])
	out["guard"] = guard and _plan != "strike"
	if _opening != "":
		out["attack"] = _opening
		_opening = ""
	elif _plan == "strike" and _burst > 0 and fighter.mode == Fighter.Mode.ACTION \
			and not fighter.has_queued() and fighter.action_time > 0.1:
		# a combination is asked for one strike ahead, and the fighter plays them back to back
		out["attack"] = "light"
		_burst -= 1
	return out


func _choose(distance: float, foe: Fighter) -> void:
	_burst = 0
	if fighter.stamina < 16.0:
		_plan = "back" if distance < 1.6 else "hold"
		_plan_until = _clock + 0.8
	elif distance > 2.4:
		_plan = "approach"
		_plan_until = _clock + 0.3
	elif distance > strike_range + 0.15:
		if randf() < 0.65:
			_plan = "approach"
			_plan_until = _clock + 0.2
		else:
			_side = -_side if randf() < 0.4 else _side
			_plan = "circle"
			_plan_until = _clock + 0.35
	elif _cooldown <= 0.0 and sees and randf() < 0.35 + 0.65 * aggression and foe.mode != Fighter.Mode.DOWN:
		_plan = "strike"
		_plan_until = _clock + 0.9
		var r := randf()
		if foe.guard_amount > 0.5:
			r = 0.58 + randf() * 0.42  # jabs are wasted on a raised guard: something heavy, or a kick
		if r < 0.58:
			_burst = 1 + int(randf() * 2.0)  # a one-two, sometimes a one-two-three
			_opening = "light"
		elif r < 0.82:
			_opening = "heavy"
		else:
			_opening = "kick"
		_cooldown = lerpf(1.3, 0.55, aggression) + randf() * 0.4
	else:
		_side = -_side if randf() < 0.5 else _side
		_plan = "circle" if randf() < 0.6 else "hold"
		_plan_until = _clock + 0.35 + randf() * 0.4


## A man with a gun and rounds in it fights like someone who does not want to be shot. He needs a moment to react when
## he first sees the other man, keeps four to ten metres away and moves across the line of fire. When he is hit, shot at
## or has to reload, he makes for something solid, waits behind it, and steps out again to shoot. When the other man is
## out of sight he does not shoot at walls: he goes to where he last saw or heard him, coming round from one side. He
## aims at the chest (never quite steadily), lets the gun settle, fires one to three single shots and rests. He does not
## shoot a man who is down, and like the player he cannot fire while staggering.
func _decide_gun(delta: float, foe: Fighter, distance: float, toward: Vector3, around: Vector3) -> Dictionary:
	var gun := fighter.gun
	var out := {}
	if gun.state == Firearm.State.HOLSTERED:
		if fighter.mode == Fighter.Mode.FREE:
			out["draw"] = true
		return out
	if gun.state == Firearm.State.HOLSTERING:
		return out
	_shot_wait = maxf(0.0, _shot_wait - delta)
	var reloading := gun.state == Firearm.State.RELOADING
	var low := gun.magazine <= 3 and gun.reserve > 0
	# --- cover
	var wants_cover := _clock < _pressed_until or reloading or (low and _burst_left <= 0) \
		or fighter.health < fighter.max_health * 0.35
	if _cover == null and wants_cover and sees and _clock >= _no_cover_until:
		_cover = _find_cover(foe)
		_no_cover_until = _clock + 1.0  # looking is not free, and the answer does not change from one moment to the next
		if _cover != null:
			_cover_until = _clock + 4.0 + randf()
	if _cover != null and _clock >= _cover_until:
		_cover = null  # waited long enough (or never got there): out again
		_no_cover_until = _clock + 2.0 + 2.0 * aggression
		_pressed_until = 0.0
	var running := false
	if _cover != null:
		var way: Vector3 = (_cover as Vector3) - fighter.global_position
		way.y = 0.0
		if way.length() > 0.35:
			out["dir"] = way.normalized()
			running = way.length() > 2.0 and not reloading
			out["sprint"] = running
		elif not wants_cover:
			_cover_until = minf(_cover_until, _clock + lerpf(1.6, 0.5, aggression))  # ready again: a short wait, then out
	elif not sees:
		# to where he was last seen, from one side, so as not to walk straight into the gun
		if distance > 1.0:
			out["dir"] = (toward * 0.6 + around * (0.6 if distance > 3.0 else 0.2)).normalized() * 0.8
		else:
			out["dir"] = around * 0.6
	elif distance < 3.5:
		out["dir"] = -toward * 0.8 + around * 0.3
	elif distance > 10.0:
		out["dir"] = toward * 0.7
	else:
		if _clock >= _turn_side_at:
			_side = -_side
			_turn_side_at = _clock + 1.2 + randf() * 1.8
		out["dir"] = around * 0.45
	# --- the aim: the middle of the chest, wandering a little; with no sight of him, the spot where he was
	_wobble_age -= delta
	var size := lerpf(0.55, 0.12, skill)
	if _wobble_age <= 0.0:
		_wobble_age = 0.35 + randf() * 0.3
		_wobble_goal = Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6), randf_range(-1.0, 1.0)) * size
	_wobble = _wobble.move_toward(_wobble_goal, delta * size * 2.0)
	out["guard"] = not running
	if not running:
		out["aim_at"] = (foe.bone_point("Spine2") + _wobble) if sees else last_seen + Vector3.UP * 1.3
	var up := gun.state == Firearm.State.READY and fighter.mode == Fighter.Mode.FREE and gun.aim_amount > 0.8
	_settle = _settle + delta if up and sees else 0.0
	if gun.state != Firearm.State.READY or fighter.mode != Fighter.Mode.FREE:
		return out
	# a nearly empty magazine is changed between bursts
	if _burst_left <= 0 and low:
		out["reload"] = true
		_shot_wait = maxf(_shot_wait, 0.4)
		return out
	var reacted := _seen_for > lerpf(0.7, 0.25, skill)
	if up and reacted and _settle > lerpf(0.9, 0.45, skill) and _shot_wait <= 0.0 and foe.mode != Fighter.Mode.DOWN \
			and gun.magazine > 0:
		out["trigger_pressed"] = true
		if _burst_left <= 0:
			_burst_left = 1 + int(randf() * 2.5)  # one, two or three
		_burst_left -= 1
		if _burst_left > 0:
			_shot_wait = lerpf(0.6, 0.3, aggression) + randf() * 0.15
		else:
			_shot_wait = lerpf(1.8, 0.8, aggression) + randf() * 0.6
	return out
