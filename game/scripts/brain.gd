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


func decide(delta: float) -> Dictionary:
	_clock += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	var out := {}
	var foe := fighter.target
	if not is_instance_valid(foe) or not foe.is_alive() or not fighter.is_alive():
		return out
	var to := foe.global_position - fighter.global_position
	to.y = 0.0
	var distance := to.length()
	var toward := to / maxf(distance, 0.001)
	var around := toward.cross(Vector3.UP) * _side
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
	elif _cooldown <= 0.0 and randf() < 0.35 + 0.65 * aggression and foe.mode != Fighter.Mode.DOWN:
		_plan = "strike"
		_plan_until = _clock + 0.9
		var r := randf()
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
