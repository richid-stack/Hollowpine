extends SceneTree
## Plays fights without a screen: every strike, the guard, the dodge, the knockdown, the opponent's own decisions.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_fight.gd

var _failures := 0
var _checks := 0
var _game: Node
var _player: Player
var _enemy: Enemy
var _rig: CameraRig
var _encounter: Encounter
var _blows: Array[Dictionary] = []
var _blocks: Array[Dictionary] = []
var _swings: Array[String] = []
var _falls := 0


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	seed(20261203)  # the opponent's choices are random; the same fight every run keeps the test from flickering
	_run()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


## Both men on their feet, `gap` metres apart on the yard's open ground, facing each other, the enemy standing still.
func _face_off(gap: float) -> void:
	Engine.time_scale = 1.0
	_enemy.thinking = false
	_enemy.command = {"move": Vector2.ZERO}
	_player.command = {"move": Vector2.ZERO}
	_player.recover_fully()
	_enemy.recover_fully()
	_player.teleport(Vector3(0.0, 0.02, 9.0), PI)
	_enemy.teleport(Vector3(0.0, 0.02, 9.0 - gap), 0.0)
	_rig.yaw = 0.0
	_blows.clear()
	_blocks.clear()
	_swings.clear()
	await physics_frame
	_rig.snap()
	await _seconds(0.4)


func _strike(who: Fighter, move: String, wait := 1.4) -> void:
	who.command = {"attack": move}
	await _seconds(wait)


func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await physics_frame
	_game.encounter.enemy.thinking = false  # he stands still until a test lets him think
	await _seconds(1.0)
	_player = _game.player
	_rig = _game.rig
	_encounter = _game.encounter
	_check(_encounter != null, "the fight is set up")
	_enemy = _encounter.enemy
	for f: Fighter in [_player, _enemy]:
		f.struck.connect(func(victim: Fighter, attacker: Fighter, hit: Dictionary) -> void: _blows.append(hit))
		f.blocked.connect(func(victim: Fighter, attacker: Fighter, hit: Dictionary) -> void: _blocks.append(hit))
		f.swung.connect(func(attacker: Fighter, move: String) -> void: _swings.append(move))
		f.fell.connect(func(_who: Fighter) -> void: _falls += 1)

	_check(_player.is_alive() and _enemy.is_alive(), "both men start alive")
	var heard := 0
	for event: String in ["swing", "hit_light", "hit_heavy", "hit_face", "hit_kick", "block", "fall"]:
		if Sfx.has(event):
			heard += 1
		Sfx.play(event, _player.global_position)  # must never fail, with or without sound files
	print("    %d of 7 fight sounds have recordings in this build" % heard)
	Sfx.history.clear()  # from here on, only what the fight itself asks for
	var gap := _player.global_position.distance_to(_enemy.global_position)
	_check(absf(gap - 7.5) < 0.6, "the opponent starts about seven and a half metres away (%.1f m)" % gap)
	await _face_off(1.0)

	# --- each strike connects, at the right height, for the damage the table promises
	for move: String in ["jab", "cross", "straight", "heavy", "kick"]:
		await _face_off(0.95)
		await _strike(_player, move)
		var landed := _blows.size() == 1
		_check(landed, "%s lands on a man a metre away (%d blows)" % [move, _blows.size()])
		if landed:
			var hit := _blows[0]
			var expected: float = Fighter.MOVES[move].damage
			var done: float = hit.damage_done
			_check(done >= expected * 0.65 and done <= expected * 1.6,
				"%s does %.1f damage (table says %.0f)" % [move, done, expected])
			_check(_enemy.health < _enemy.max_health, "%s takes health off (%.1f of %.0f left)" % [move, _enemy.health, _enemy.max_health])
			print("    %s hit the %s, direction %s, stun %.2f" % [move, hit.region, hit.direction, hit.stun])
		_check(_swings.size() >= 1 and _swings[0] == move, "%s is announced as it is thrown" % move)
		# thrown from a metre away, the fist or foot gets all the way to his body (the hand bone is a hand's length behind the
		# knuckles) and not through it or short of it; the fighter steps in or back to find his distance
		await _seconds(0.4)
		_check(_player.closest_approach >= 0.12 and _player.closest_approach <= 0.5, "%s reaches his body and stops there, %.2f m from his middle" % [move, _player.closest_approach])

	_check(Sfx.history.has("swing"), "a thrown punch is heard")
	_check(Sfx.history.has("hit_face") or Sfx.history.has("hit_light") or Sfx.history.has("hit_heavy"), "a landed blow is heard")
	_check(Sfx.history.has("hit_kick"), "a kick sounds like a kick")
	_check(Sfx.history.has("cloth"), "a swing rustles the sleeve")
	_check(Sfx.limited(), "the main output has a limiter, so layered sounds cannot clip")
	_check(Sfx.history.has("grunt_hit"), "a man who is struck grunts")

	# --- hands: fists when there is a fight to be had, loose when there is not
	await _face_off(0.95)
	_check(_player.fist_closed("Left") > 0.9 and _player.fist_closed("Right") > 0.9, "with an opponent close both hands are fists")
	await _face_off(7.0)
	_check(_player.fist_closed("Left") < 0.1 and _player.fist_closed("Right") < 0.1, "with nobody near the hands hang loose")
	_player.command = {"guard": true}
	await _seconds(0.4)
	_check(_player.fist_closed("Left") > 0.9, "a raised guard is made with fists")
	_player.command = {"move": Vector2.ZERO}

	# --- out of range a strike hits nothing, and costs stamina
	await _face_off(3.0)
	var stamina_before := _player.stamina
	await _strike(_player, "cross")
	_check(_blows.is_empty(), "a punch three metres short hits nothing")
	_check(_player.stamina < stamina_before - 5.0, "throwing a punch costs stamina (%.0f to %.0f)" % [stamina_before, _player.stamina])

	# --- a worn-out man is heard breathing hard, in his own voice; a fresh one is not heard at all
	Sfx.history.clear()
	await _seconds(1.5)
	_check(not Sfx.history.has("breath_player") and not Sfx.history.has("breath_enemy"), "men with wind left in them are not heard breathing")
	_enemy.stamina = _enemy.max_stamina
	_player.stamina = 4.0
	Sfx.history.clear()
	await _seconds(1.6)
	_check(Sfx.history.has("breath_player") and not Sfx.history.has("breath_enemy"), "the player, out of breath, is heard breathing hard (and only him)")
	_player.stamina = _player.max_stamina
	_enemy.stamina = 4.0
	Sfx.history.clear()
	await _seconds(1.6)
	_check(Sfx.history.has("breath_enemy") and not Sfx.history.has("breath_player"), "the opponent, out of breath, is heard in his own voice")
	_enemy.stamina = _enemy.max_stamina

	# --- aim assist: a punch thrown while not quite facing him turns the body to him
	await _face_off(1.0)
	_player.teleport(Vector3(0.0, 0.02, 9.0), PI - 0.6)  # 35 degrees off
	await physics_frame
	await _strike(_player, "jab", 1.0)
	_check(_blows.size() == 1, "a jab thrown 35 degrees off still finds him (%d blows)" % _blows.size())

	# --- a combination: tapping the punch button three times plays jab, cross, straight in order
	await _face_off(0.95)
	_player.command = {"attack": "light"}
	await _seconds(0.45)
	_player.command = {"attack": "light"}
	await _seconds(0.45)
	_player.command = {"attack": "light"}
	await _seconds(2.0)
	print("    swings: %s" % [_swings])
	_check(_swings.size() >= 3 and _swings.slice(0, 3) == ["jab", "cross", "straight"], "tapping three times throws jab, cross, straight")

	# --- hits flinch the body, and it settles again
	await _face_off(0.95)
	var reaction: Reaction = _enemy.find_children("*", "Reaction", true, false)[0]
	_player.command = {"attack": "heavy"}
	var most := 0.0
	for i in 90:  # a second and a half: the swing, the blow, and the flinch
		await physics_frame
		most = maxf(most, reaction.head_lean())
	_check(most > 0.04, "a heavy punch knocks the head off its pose (%.2f rad)" % most)
	await _seconds(2.0)
	_check(reaction.head_lean() < 0.03, "and it settles again (%.3f rad)" % reaction.head_lean())

	# --- a staggered man can not act, then can
	await _face_off(0.95)
	_player.command = {"attack": "heavy"}
	var staggered := false
	var flinched := false
	for i in 90:
		await physics_frame
		staggered = staggered or _enemy.mode == Fighter.Mode.REACT or _enemy.mode == Fighter.Mode.DOWN
		flinched = flinched or String(_enemy._playback.get_current_node()).begins_with("hit_")
	_check(staggered, "a heavy punch staggers him")
	if _enemy._moves.has("hit_body_heavy_1"):  # only a character that has recorded reactions
		_check(flinched, "and he flinches with a recorded reaction")
	await _seconds(1.5)
	_check(_enemy.mode == Fighter.Mode.FREE, "he recovers")

	# --- the shove carries him back
	await _face_off(0.95)
	var before := _enemy.global_position
	await _strike(_player, "heavy", 1.6)
	var shoved := before.distance_to(_enemy.global_position)
	_check(shoved > 0.35 and shoved < 2.0, "a heavy punch pushes him back %.2f m" % shoved)

	# --- guard: the same punch does a fraction of the damage, and costs the guard stamina
	await _face_off(0.95)
	_enemy.command = {"guard": true}
	await _seconds(0.5)
	var stamina_guard := _enemy.stamina
	await _strike(_player, "cross", 1.2)
	_check(_blocks.size() == 1 and _blows.is_empty(), "a raised guard blocks the punch (%d blocks, %d blows)" % [_blocks.size(), _blows.size()])
	_check(_enemy.health > _enemy.max_health - 3.0, "and takes almost no damage (%.1f lost)" % (_enemy.max_health - _enemy.health))
	_check(_enemy.stamina < stamina_guard, "blocking costs stamina (%.0f to %.0f)" % [stamina_guard, _enemy.stamina])

	# --- a guard cannot hold for ever: heavy blows break it
	await _face_off(0.95)
	_enemy.command = {"guard": true}
	await _seconds(0.5)
	for i in 8:
		_player.teleport(Vector3(0.0, 0.02, 9.0), PI)  # the shove carries him away, so step back in
		_enemy.teleport(Vector3(0.0, 0.02, 8.05), 0.0)
		await _strike(_player, "heavy", 1.0)
		if _enemy.exhausted > 0.0:
			break
	_check(_enemy.exhausted > 0.0, "heavy blows on a guard wear it out and break it")

	# --- dodging: he steps out of the way and the punch finds nothing
	await _face_off(0.95)
	_enemy.command = {"dodge": true, "dir": Vector3(1.0, 0.0, 0.0)}
	await _seconds(0.06)
	var before_dodge := _enemy.global_position
	_player.command = {"attack": "straight"}
	await _seconds(1.2)
	_check(_blows.is_empty(), "a punch thrown at a man who steps aside misses (%d blows)" % _blows.size())
	_check(before_dodge.distance_to(_enemy.global_position) > 0.5, "the dodge moves him %.2f m" % before_dodge.distance_to(_enemy.global_position))

	# --- a knockout
	await _face_off(0.95)
	_enemy.health = 12.0
	_falls = 0
	await _strike(_player, "heavy", 2.5)
	_check(_enemy.mode == Fighter.Mode.DOWN, "a heavy punch on a hurt man knocks him down")
	_check(_falls >= 1, "the fall is announced")
	_check(_encounter.state == "won", "the fight is won")
	await _seconds(2.0)
	_check(Sfx.history.has("fall"), "and the body is heard hitting the ground")
	_check(_enemy.collision_layer == 0, "a man on the floor can be walked over")
	var hits_before := _blows.size()
	_player.command = {"attack": "jab"}
	await _seconds(1.0)
	_check(_blows.size() == hits_before, "nobody hits a man who is already down")

	# --- restart
	_encounter.restart()
	await _seconds(0.5)
	_check(_enemy.is_alive() and _enemy.mode == Fighter.Mode.FREE and _enemy.collision_layer == 1, "R puts him back on his feet")
	_check(_encounter.state == "fighting", "and the fight starts again")
	_check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally again")

	# --- he fights back: left to think for himself against a man who stands still
	await _face_off(7.5)
	_enemy.command = {}
	_enemy.thinking = true
	_player.command = {"move": Vector2.ZERO}
	var closest := 99.0
	for i in 56:
		await _seconds(0.25)
		closest = minf(closest, _player.global_position.distance_to(_enemy.global_position))
	_check(closest < 1.5, "he walks up to the player (came within %.1f m)" % closest)
	_check(_player.health < _player.max_health, "and hits him (%.0f of %.0f health left)" % [_player.health, _player.max_health])
	_check(_swings.size() >= 2, "he throws strikes of his own (%d)" % _swings.size())

	# --- a guarded player takes a small fraction of the damage
	await _face_off(7.5)
	_enemy.command = {}
	_enemy.thinking = true
	_player.command = {"guard": true}
	var lost := 0.0
	await _seconds(14.0)
	lost = _player.max_health - _player.health
	_check(lost < 18.0, "a player who keeps his guard up loses little health (%.0f)" % lost)

	print("%d checks, %d failed" % [_checks, _failures])
	print("TESTS OK" if _failures == 0 else "TESTS FAILED")
	quit(1 if _failures > 0 else 0)
