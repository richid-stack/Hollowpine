class_name FightAudio
extends Node
## Chooses the sound for everything that happens in a fight: the whoosh of a swing, the kind of blow that lands
## (a fist to the face is not a fist to the ribs, a kick is not a punch), a guard taking a hit, a body hitting the ground.

var _fighters: Array[Fighter] = []


func watch(fighter: Fighter) -> void:
	_fighters.append(fighter)
	fighter.swung.connect(_on_swung)
	fighter.struck.connect(_on_struck)
	fighter.blocked.connect(_on_blocked)
	fighter.fell.connect(_on_fell)
	fighter.stepped.connect(_on_stepped)


## A foot comes down on wet concrete; now and then it is in a puddle. Faster means harder.
func _on_stepped(who: Fighter, speed: float) -> void:
	var event := "step_puddle" if randf() < 0.3 else "step_concrete"
	Sfx.play(event, who.global_position, clampf(remap(speed, 1.2, 5.4, -8.0, 0.0), -8.0, 0.0), randf_range(0.93, 1.06))


func _on_swung(attacker: Fighter, move: String) -> void:
	var heavy: bool = Fighter.MOVES[move].label == "heavy"
	Sfx.play("swing", attacker.global_position + Vector3(0.0, 1.2, 0.0), 0.0 if heavy else -2.0, 0.85 if move == "kick" else (0.95 if heavy else 1.1))


func _on_struck(victim: Fighter, _attacker: Fighter, hit: Dictionary) -> void:
	var at := victim.global_position + Vector3(0.0, 1.2 if hit.region != "legs" else 0.5, 0.0)
	var heavy: bool = hit.heavy
	var event := "hit_light"
	if hit.move == "kick":
		event = "hit_kick"
	elif hit.region == "head":
		event = "hit_face"
	elif hit.region == "body" and not heavy and randf() < 0.5:
		event = "hit_body"
	elif heavy:
		event = "hit_heavy"
	Sfx.play(event, at)
	if hit.knockdown:
		# the end of the blow carries weight beyond the blow itself
		Sfx.play("hit_heavy", at, -4.0, 0.8)


func _on_blocked(victim: Fighter, _attacker: Fighter, hit: Dictionary) -> void:
	var at := victim.global_position + Vector3(0.0, 1.3, 0.0)
	Sfx.play("block", at, 1.0 if hit.heavy else -2.0, 0.9 if hit.heavy else 1.05)
	if hit.parried:
		Sfx.play("hit_light", at, -8.0, 1.2)


func _on_fell(who: Fighter) -> void:
	# The body is heard when it lands, not when the blow does. The fall plays in slow motion first, so ask the body
	# itself: wait until the head has come down to about knee height (with a time limit in case it never does).
	var started := Time.get_ticks_msec()
	while is_instance_valid(who) and who.strike_point("Head").y - who.global_position.y > 0.6:
		if Time.get_ticks_msec() - started > 5000:
			break
		await who.get_tree().process_frame
	if is_instance_valid(who):
		Sfx.play("fall", who.global_position + Vector3(0.0, 0.2, 0.0))
