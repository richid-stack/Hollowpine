class_name FightAudio
extends Node
## Chooses the sound for everything that happens in a fight: the whoosh of a swing, the kind of blow that lands
## (a fist to the face is not a fist to the ribs, a kick is not a punch), a guard taking a hit, a body hitting the ground.

## Under this share of stamina a man is heard breathing hard; the lower it gets, the louder and the quicker.
const BREATHLESS := 0.4

var _fighters: Array[Fighter] = []
var _breath_in := {}  ## fighter -> seconds until his next breath is heard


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


## Tired men breathe hard, each in his own voice. Nothing is heard from a man with wind left in him.
func _process(delta: float) -> void:
	for who in _fighters:
		if not is_instance_valid(who) or not who.is_alive() or who.mode == Fighter.Mode.DOWN:
			continue
		var tired := 1.0 if who.exhausted > 0.0 else 1.0 - clampf(who.stamina / who.max_stamina / BREATHLESS, 0.0, 1.0)
		if tired <= 0.0:
			_breath_in[who] = 0.4  # as soon as he tires, his breathing is heard within half a second
			continue
		_breath_in[who] = float(_breath_in.get(who, 0.4)) - delta
		if _breath_in[who] <= 0.0:
			Sfx.play("breath_enemy" if who is Enemy else "breath_player", who.strike_point("Head"), lerpf(-9.0, 0.0, tired))
			_breath_in[who] = lerpf(1.1, 0.5, tired) * randf_range(0.85, 1.15)


## The sound a man makes when the air is knocked out of him, or when he puts his weight behind a blow. His voice follows
## the blow by a moment; the opponent's is lower.
func _grunt(who: Fighter, volume_db: float, delay := 0.07) -> void:
	if delay > 0.0:
		await who.get_tree().create_timer(delay).timeout
	if is_instance_valid(who):
		Sfx.play("grunt_hit", who.strike_point("Head"), volume_db, (0.88 if who is Enemy else 1.0) * randf_range(0.95, 1.08))


func _on_swung(attacker: Fighter, move: String) -> void:
	var heavy: bool = Fighter.MOVES[move].label == "heavy"
	var at := attacker.global_position + Vector3(0.0, 1.2, 0.0)
	Sfx.play("swing", at, 0.0 if heavy else -2.0, 0.85 if move == "kick" else (0.95 if heavy else 1.1))
	Sfx.play("cloth", at, 0.0 if heavy else -3.0, randf_range(0.95, 1.1))  # the sleeve or the trouser leg goes with the limb
	if heavy and randf() < 0.5:
		_grunt(attacker, -9.0, 0.0)  # the breath he puts into it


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
	if heavy or hit.knockdown or hit.region == "head" or hit.move == "kick" or randf() < 0.5:
		_grunt(victim, -2.0 if heavy or hit.knockdown else -5.0)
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
