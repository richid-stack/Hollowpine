class_name Director
extends Node
## Drives the character and camera by itself, to record the preview video and still pictures.
## Output folder: HOLLOWPINE_OUT.

var main: Node
var mode := "stills"

## The video tour. Each step lasts `seconds`; the camera eases towards the given angles.
## stick is the movement input; angles are in degrees (yaw 0 looks north, positive turns left).
const TOUR: Array[Dictionary] = [
	{"seconds": 3.4, "stick": 0.0, "yaw": -14.0, "pitch": -5.0, "distance": 2.8},
	{"seconds": 2.8, "stick": 1.0, "walk": true, "yaw": -4.0, "pitch": -7.0, "distance": 2.8},
	{"seconds": 2.6, "stick": 1.0, "yaw": -34.0, "pitch": -9.0, "distance": 3.0},
	{"seconds": 1.2, "stick": 1.0, "yaw": 48.0, "pitch": -9.0, "distance": 3.0},
	{"seconds": 2.4, "stick": 1.0, "sprint": true, "yaw": 84.0, "pitch": -8.0, "distance": 3.1},
	{"seconds": 1.4, "stick": 0.0, "yaw": 20.0, "pitch": -7.0, "distance": 2.8},
	{"seconds": 3.0, "stick": 0.0, "yaw": -78.0, "pitch": -2.0, "distance": 2.1, "shoulder": 0.28},
]

var _step := 0
var _clock := 0.0
var _out := ""
var _bot_guard_until := 0.0
var _bot_next := 1.0
var _bot_moves: Array[String] = ["light", "light", "light", "heavy", "light", "kick", "light", "light", "heavy"]
var _bot_index := 0
var _over_at := -1.0
var _walk_stop := 0  ## which stop of WALK_IN he is heading for
var _walk_wait := 0.0
var _enemy_set := false
var _finishing := false


func _ready() -> void:
	_out = OS.get_environment("HOLLOWPINE_OUT")
	if _out == "":
		_out = ProjectSettings.globalize_path("user://captures")
	DirAccess.make_dir_recursive_absolute(_out)
	if mode == "movie":
		_start_movie()
	elif mode == "fight" or mode == "areawalk":
		_start_fight()
	elif mode == "gunplay":
		_start_fight()
	elif mode == "fightstills":
		set_physics_process(false)
		_fight_stills()
	elif mode == "fightgun":
		set_physics_process(false)
		_gun_stills()
	elif mode == "city":
		set_physics_process(false)
		_city_stills()
	elif mode == "areastills":
		set_physics_process(false)
		_take_shots(_area_shots())
	else:
		set_physics_process(false)
		_stills()


func _start_movie() -> void:
	var rig: CameraRig = main.rig
	main.player.command = {"move": Vector2.ZERO}
	# Open on the character's face, then sweep round behind him.
	rig.yaw = deg_to_rad(150.0)
	rig.pitch = deg_to_rad(-3.0)
	rig.distance = 2.2
	rig.shoulder = 0.25
	rig.snap()


func _physics_process(delta: float) -> void:
	if mode == "fight" or mode == "areawalk":
		_fight_bot(delta)
		return
	if mode == "gunplay":
		_gun_bot(delta)
		return
	if mode != "movie":
		return
	var step := TOUR[_step]
	var player: Player = main.player
	var rig: CameraRig = main.rig
	player.command = {"move": Vector2(0.0, step.stick), "walk": step.get("walk", false),
		"sprint": step.get("sprint", false)}
	var ease := 1.0 - exp(-1.7 * delta)
	rig.yaw = lerp_angle(rig.yaw, deg_to_rad(step.yaw), ease)
	rig.pitch = lerpf(rig.pitch, deg_to_rad(step.pitch), ease)
	rig.distance = lerpf(rig.distance, step.distance, ease)
	rig.shoulder = lerpf(rig.shoulder, step.get("shoulder", CameraRig.SHOULDER), ease)
	_clock += delta
	if _clock >= step.seconds:
		_clock = 0.0
		_step += 1
		print("TOUR step %d done at %s" % [_step, player.global_position.snapped(Vector3.ONE * 0.1)])
		if _step == TOUR.size():
			print("TOUR OK")
			get_tree().quit()
			set_physics_process(false)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("STILL ", path)


## Poses the character and camera for each picture, lets the lighting settle, then saves it.
func _stills() -> void:
	var shots: Array[Dictionary] = [
		{"name": "1_behind", "at": Vector3(0.6, 0.02, 8.0), "face": PI, "yaw": -8.0, "pitch": -6.0},
		{"name": "2_front", "at": Vector3(-1.0, 0.02, 3.0), "face": deg_to_rad(-100.0), "yaw": -82.0, "pitch": -4.0,
			"distance": 3.0, "shoulder": 0.25},
		{"name": "3_yard", "at": Vector3(0.5, 0.02, 2.0), "face": deg_to_rad(150.0),
			"eye": Vector3(15.5, 6.2, 17.0), "target": Vector3(-5.0, 1.0, -7.0), "fov": 62.0},
		{"name": "4_sprint", "at": Vector3(8.0, 0.02, -6.0), "face": deg_to_rad(-90.0), "run": 1.5,
			"yaw": 90.0, "eye": Vector3(-4.5, 1.1, -3.2), "target": Vector3(0.6, 1.0, -6.0), "fov": 42.0},
		{"name": "5_face", "at": Vector3(-2.0, 0.02, 4.0), "face": deg_to_rad(-95.0), "head": true},
	]
	_take_shots(shots)


## Poses the character and camera for each shot in turn and saves a picture. A shot has "name", "at" and "face" for
## the player, then either "yaw"/"pitch"/"distance"/"shoulder" for the game's camera or "eye"/"target"/"fov" for a
## free camera. HOLLOWPINE_ONLY=a1,a3 keeps only the shots with one of those texts in their name.
func _take_shots(shots: Array[Dictionary]) -> void:
	var player: Player = main.player
	var rig: CameraRig = main.rig
	var settle := int(OS.get_environment("HOLLOWPINE_SETTLE")) if OS.get_environment("HOLLOWPINE_SETTLE") != "" else 30
	var only := OS.get_environment("HOLLOWPINE_ONLY")
	var free := Camera3D.new()
	add_child(free)
	var wanted: Array = Array(only.split(",", false))
	for shot in shots:
		if not wanted.is_empty() and not wanted.any(func(text: String) -> bool: return text in String(shot.name)):
			continue
		player.command = {"move": Vector2.ZERO}
		player.teleport(shot.at, shot.face)
		rig.yaw = deg_to_rad(shot.get("yaw", 0.0))
		rig.pitch = deg_to_rad(shot.get("pitch", -5.0))
		rig.distance = shot.get("distance", CameraRig.DISTANCE)
		rig.shoulder = shot.get("shoulder", CameraRig.SHOULDER)
		await get_tree().physics_frame
		rig.snap()
		if shot.has("eye"):
			free.fov = shot.fov
			free.look_at_from_position(shot.eye, shot.target)
			free.make_current()
		elif shot.has("head"):
			var head: Vector3 = shot.at + Vector3(0.0, 1.68, 0.0)
			var ahead := Vector3(sin(shot.face), 0.0, cos(shot.face))
			free.fov = 32.0
			free.look_at_from_position(head + ahead.rotated(Vector3.UP, 0.45) * 1.05, head + Vector3(0.0, -0.03, 0.0))
			free.make_current()
		else:
			rig.camera.make_current()
		await _frames(settle)
		if shot.has("run"):
			# Run into the frame; physics steps are counted so the distance is the same on any machine.
			player.command = {"move": Vector2(0.0, 1.0), "sprint": true}
			for i in int(shot.run * Engine.physics_ticks_per_second):
				await get_tree().physics_frame
		await _save(shot.name)
	print("STILLS OK")
	get_tree().quit()


## The chapter 1 yard from the gate to the end of the lane.
func _area_shots() -> Array[Dictionary]:
	return [
		{"name": "a0_sky", "at": Vector3(0.0, 0.02, 19.0), "face": PI, "eye": Vector3(4.0, 1.7, 17.0),
			"target": Vector3(-3.0, 14.0, 4.0), "fov": 80.0},
		{"name": "a1_gate", "at": Vector3(0.0, 0.02, 20.5), "face": PI, "yaw": -6.0, "pitch": -5.0},
		{"name": "a2_patch", "at": Vector3(-1.4, 0.02, 11.0), "face": deg_to_rad(110.0), "yaw": 70.0, "pitch": -9.0,
			"distance": 3.2},
		{"name": "a3_patch_close", "at": Vector3(-5.5, 0.02, 7.0), "face": deg_to_rad(40.0),
			"eye": Vector3(-1.9, 1.5, 11.0), "target": Vector3(-5.6, 0.1, 6.8), "fov": 52.0},
		{"name": "a4_mast", "at": Vector3(8.5, 0.02, 14.0), "face": deg_to_rad(-60.0), "yaw": -66.0, "pitch": -6.0},
		{"name": "a5_lane", "at": Vector3(13.0, 0.02, 8.0), "face": PI, "yaw": 0.0, "pitch": -4.0},
		{"name": "a6_lane_inside", "at": Vector3(13.0, 0.02, 0.5), "face": PI, "yaw": 0.0, "pitch": -4.0},
		{"name": "a7_yard", "at": Vector3(0.5, 0.02, 15.0), "face": PI,
			"eye": Vector3(-14.0, 7.5, 21.0), "target": Vector3(8.0, 1.5, -2.0), "fov": 66.0},
		{"name": "a8_dark_end", "at": Vector3(13.0, 0.02, -3.0), "face": PI, "yaw": 0.0, "pitch": -3.0},
		{"name": "a9_hut", "at": Vector3(0.0, 0.02, 12.0), "face": PI,
			"eye": Vector3(-0.5, 1.7, 15.5), "target": Vector3(-6.5, 1.0, 22.0), "fov": 64.0},
		{"name": "a10_west", "at": Vector3(0.0, 0.02, 12.0), "face": PI,
			"eye": Vector3(-8.5, 1.7, 11.5), "target": Vector3(-18.5, 0.9, 8.0), "fov": 70.0},
		{"name": "a11_east", "at": Vector3(0.0, 0.02, 12.0), "face": PI,
			"eye": Vector3(11.0, 1.7, 10.0), "target": Vector3(18.5, 0.8, 9.0), "fov": 70.0},
	]


# ------------------------------------------------------------------------------------------ the fight
## The player's side of a recorded bout, played by a simple bot that moves in, guards when the opponent swings,
## and throws combinations. The opponent is the real one, thinking for himself; the camera is the game's own.
func _start_fight() -> void:
	seed(11)
	main.player.command = {"move": Vector2.ZERO}


## The recorded walk-in at the night yard, as a player might make it: from the gate to the cleaned patch (a stop to look
## at it), across the yard to the floodlit mast and up the lane (a stop to let the man come out of the dark). Each stop is
## x, z, seconds to stand there, whether to walk (not jog) to it, and the way the camera looks while he stands (degrees;
## 0 is north, positive turns left; null leaves it to follow his path).
const WALK_IN: Array = [
	[-1.4, 11.0, 3.2, true, 74.0],
	[13.0, 9.0, 0.0, false, null],
	[13.0, 2.0, 2.4, true, null],
]


## One step of the walk-in: the stick towards the next stop, and the camera swung round behind him (or onto the patch).
func _walk_in(delta: float) -> Dictionary:
	var player: Player = main.player
	var rig: CameraRig = main.rig
	var stop: Array = WALK_IN[_walk_stop]
	var goal := Vector3(stop[0], 0.0, stop[1])
	var to := goal - player.global_position
	to.y = 0.0
	var look_at_stop: Variant = stop[4]
	if to.length() > 0.45:
		var dir := to.normalized()
		var want := atan2(-dir.x, -dir.z)
		rig.yaw = wrapf(lerp_angle(rig.yaw, want, 1.0 - exp(-2.2 * delta)), -PI, PI)
		return {"dir": dir, "walk": stop[3]}
	# arrived: stand a while, looking where the stop says
	_walk_wait += delta
	if look_at_stop != null:
		var drift := deg_to_rad(float(look_at_stop)) + deg_to_rad(9.0) * _walk_wait  # a slow drift so that the picture is alive
		rig.yaw = wrapf(lerp_angle(rig.yaw, drift, 1.0 - exp(-1.6 * delta)), -PI, PI)
	if _walk_wait >= float(stop[2]):
		print("WALK stop %d left at %.1f s, the man is %.1f m away" % [_walk_stop + 1, _clock, player.global_position.distance_to(main.encounter.enemy.global_position)])
		_walk_stop += 1
		_walk_wait = 0.0
	return {"move": Vector2.ZERO}


func _fight_bot(delta: float) -> void:
	_clock += delta
	var player: Player = main.player
	var enemy: Enemy = main.encounter.enemy
	# HOLLOWPINE_FIGHT_ENEMY_HEALTH=35 starts him hurt, so a short recording reaches the knockout
	if not _enemy_set and _clock > 0.5:
		_enemy_set = true
		if OS.get_environment("HOLLOWPINE_FIGHT_ENEMY_HEALTH") != "":
			enemy.health = float(OS.get_environment("HOLLOWPINE_FIGHT_ENEMY_HEALTH"))
	# HOLLOWPINE_FIGHT_FINISH=14: from that second the opponent is spent. He stops fighting back and is nearly beaten,
	# so the clip always ends with the knockout, the fall and the sounds that go with them.
	var finish := float(OS.get_environment("HOLLOWPINE_FIGHT_FINISH")) if OS.get_environment("HOLLOWPINE_FIGHT_FINISH") != "" else -1.0
	if finish > 0.0 and not _finishing and _clock > finish:
		_finishing = true
		enemy.thinking = false
		enemy.command = {"move": Vector2.ZERO}
		enemy.health = minf(enemy.health, 15.0)
	# the bout is over when someone is dead or the game itself has called it (a knockdown ends the fight, whatever health is left)
	if not enemy.is_alive() or not player.is_alive() or main.encounter.state != "fighting":
		if _over_at < 0.0:
			_over_at = _clock
		player.command = {"move": Vector2.ZERO}
		# the recording stops a few seconds after the knockout, or at the time limit
		if _clock > _over_at + 4.0 or _clock > float(OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") if OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") != "" else "40"):
			print("FIGHT OVER player %.0f enemy %.0f" % [player.health, enemy.health])
			print("FIGHT OK")
			get_tree().quit()
			set_physics_process(false)
		return
	var to := enemy.global_position - player.global_position
	to.y = 0.0
	var gap := to.length()
	var command := {}
	if _clock < 1.2:
		command["move"] = Vector2.ZERO
	elif mode == "areawalk" and _walk_stop < WALK_IN.size():
		command = _walk_in(delta)
	elif gap > 1.1:
		command["dir"] = to.normalized() * (1.0 if gap > 3.0 else 0.55)
	else:
		if enemy.mode == Fighter.Mode.ACTION and enemy.action_time < 0.3 and _clock > _bot_guard_until + 0.3:
			_bot_guard_until = _clock + 0.65
		command["guard"] = _clock < _bot_guard_until
		if _clock >= _bot_next and not command["guard"]:
			command["attack"] = _bot_moves[_bot_index % _bot_moves.size()]
			_bot_index += 1
			_bot_next = _clock + 0.35 + randf() * 0.35
	player.command = command
	if _clock > float(OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") if OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") != "" else "40"):
		print("FIGHT TIME UP player %.0f enemy %.0f" % [player.health, enemy.health])
		print("FIGHT OK")
		get_tree().quit()
		set_physics_process(false)


## The recorded gunfight: the player's side is played by a bot that waits for the man to come out of the dark, draws, aims
## at his chest (every third shot at the head), fires one aimed shot at a time, reloads when the magazine is nearly empty,
## and puts the gun away when the man is down. The man is the real one, thinking for himself (he comes at the player with
## his fists; HOLLOWPINE_ENEMY_LOADOUT=vest gives him armour, so that it takes more shots and the reload is seen).
var _gun_phase := "wait"
var _gun_next := 0.0
var _gun_shots := 0


func _gun_bot(delta: float) -> void:
	_clock += delta
	var player: Player = main.player
	var enemy: Enemy = main.encounter.enemy
	var rig: CameraRig = main.rig
	var gun := player.gun
	var limit := float(OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") if OS.get_environment("HOLLOWPINE_FIGHT_SECONDS") != "" else "40")
	var to := enemy.global_position - player.global_position
	to.y = 0.0
	var gap := to.length()
	# the camera stays behind the player's shoulder and turns to the man
	rig.yaw = wrapf(lerp_angle(rig.yaw, atan2(-to.x, -to.z), 1.0 - exp(-3.0 * delta)), -PI, PI)
	rig.pitch = lerpf(rig.pitch, deg_to_rad(-4.0), 1.0 - exp(-2.0 * delta))
	var command := {}
	var over: bool = not enemy.is_alive() or not player.is_alive() or main.encounter.state != "fighting"
	if over and _over_at < 0.0:
		_over_at = _clock
		_gun_phase = "away"
		print("GUNPLAY the man is down after %d shots at %.1f s, %d rounds left in the gun" % [_gun_shots, _clock, gun.magazine])
	if _clock < 1.0:
		command["move"] = Vector2.ZERO
	elif _gun_phase == "wait":
		# stand and look at him until he is close enough to be a danger
		command["move"] = Vector2.ZERO
		if gap < 9.0 or _clock > 5.0:
			command["draw"] = true
			_gun_phase = "draw"
	elif _gun_phase == "draw":
		command["move"] = Vector2.ZERO
		command["guard"] = true
		command["aim_at"] = enemy.bone_point("Spine2")
		if gun.ready_amount > 0.95:
			_gun_phase = "shoot"
			_gun_next = _clock + 0.35
	elif _gun_phase == "shoot":
		var head: bool = _gun_shots % 3 == 2
		command["guard"] = true
		command["aim_at"] = enemy.bone_point("Head" if head else "Spine2")
		if gap < 2.2:  # he is on top of us: step back while shooting
			command["dir"] = -to.normalized() * 0.6
		if gun.is_empty() or (gun.magazine <= 2 and gap > 3.0 and gun.reserve > 0):
			command["reload"] = true
			_gun_phase = "reload"
		elif _clock >= _gun_next and gun.can_fire():
			command["trigger_pressed"] = true
			_gun_shots += 1
			_gun_next = _clock + 0.42 + randf() * 0.2
	elif _gun_phase == "reload":
		command["guard"] = false
		command["aim_at"] = enemy.bone_point("Spine2")
		if gun.state == Firearm.State.READY:
			_gun_phase = "shoot"
			_gun_next = _clock + 0.3
	elif _gun_phase == "away":
		command["move"] = Vector2.ZERO
		if gun.in_hand() and _clock > _over_at + 2.0 and not _finishing:
			command["draw"] = true  # the same key puts it back in the holster
			_finishing = true
	player.command = command
	var done: bool = _over_at >= 0.0 and _clock > _over_at + 5.0
	if done or _clock > limit:
		print("GUNPLAY OVER after %d shots, player %.0f enemy %.0f, %s" % [_gun_shots, player.health, enemy.health, "finished" if done else "time up"])
		print("FIGHT OK")
		get_tree().quit()
		set_physics_process(false)


## Every move as a strip of pictures taken from the side, then a few moments through the game's own camera.
func _fight_stills() -> void:
	var player: Player = main.player
	var enemy: Enemy = main.encounter.enemy
	var rig: CameraRig = main.rig
	var only := OS.get_environment("HOLLOWPINE_ONLY")
	enemy.thinking = false
	for f: Fighter in [player, enemy]:
		f.swung.connect(func(who: Fighter, move: String) -> void: print("STILLS swing %s by %s, %.2f m apart, floor %s/%s" % [move, "player" if who == player else "enemy", who.global_position.distance_to(who.target.global_position), who.is_on_floor(), who.target.is_on_floor()]))
		f.struck.connect(func(who: Fighter, _by: Fighter, hit: Dictionary) -> void: print("STILLS hit %s on %s: %s, %.1f damage" % [hit.move, "player" if who == player else "enemy", hit.region, hit.damage_done]))
		f.blocked.connect(func(who: Fighter, _by: Fighter, hit: Dictionary) -> void: print("STILLS blocked %s" % hit.move))
		f.fell.connect(func(who: Fighter) -> void: print("STILLS fell %s" % ("player" if who == player else "enemy")))
	var free := Camera3D.new()
	add_child(free)
	await _frames(int(OS.get_environment("HOLLOWPINE_SETTLE")) if OS.get_environment("HOLLOWPINE_SETTLE") != "" else 20)
	var strips: Array[Dictionary] = [
		{"name": "jab", "move": "jab", "frames": 8, "gap": 1.0},
		{"name": "cross", "move": "cross", "frames": 8, "gap": 1.0},
		{"name": "straight", "move": "straight", "frames": 8, "gap": 1.0},
		{"name": "heavy", "move": "heavy", "frames": 8, "gap": 1.0},
		{"name": "kick", "move": "kick", "frames": 8, "gap": 1.1},
		{"name": "knockout", "move": "heavy", "frames": 12, "gap": 1.0, "weak": true, "every": 8},
	]
	for strip: Dictionary in strips:
		if only != "" and not (strip.name in only.split(",")):
			continue
		await _stage(strip.gap)
		free.fov = 36.0
		free.look_at_from_position(Vector3(3.3, 1.2, 8.5), Vector3(0.0, 1.0, 8.5))
		free.make_current()
		if strip.get("weak", false):
			enemy.health = 10.0
		player.command = {"attack": strip.move}
		for i in int(strip.frames):
			await _frames(int(strip.get("every", 4)))
			await _save("%s_%02d" % [strip.name, i])
	# any recorded move on its own, from the side, as evenly spaced pictures of its whole length:
	# HOLLOWPINE_CLIPS=name,name (names from the character's "combat" list); HOLLOWPINE_CLIP_PICTURES sets how many
	for label in OS.get_environment("HOLLOWPINE_CLIPS").split(",", false):
		if not player._moves.has(label):
			print("STILLS no such move: %s" % label)
			continue
		await _stage(8.0)
		free.fov = 36.0
		free.look_at_from_position(Vector3(3.6, 1.1, 9.0), Vector3(0.0, 0.95, 9.0))
		free.make_current()
		player.set_physics_process(false)  # the fighter stands still while the recording plays on his body
		var span := float(player._moves[label].seconds)
		var count := int(OS.get_environment("HOLLOWPINE_CLIP_PICTURES")) if OS.get_environment("HOLLOWPINE_CLIP_PICTURES") != "" else 12
		player._playback.start(label, true)
		for i in count:
			# the animation is moved on directly, so a long recording does not mean waiting for every frame to be drawn
			player._tree.advance(maxf(0.0, span / count - 2.0 / 30.0))
			await _frames(2)
			await _save("clip_%s_%02d" % [label, i])
		player.set_physics_process(true)
	# the hands, close up: loose, in a guard, and at the end of a jab
	if "fists" in only.split(",") or "fistjab" in only.split(","):
		free.fov = 32.0
		var jab_only := "fistjab" in only.split(",")
		if not jab_only:
			await _stage(6.0)
			free.make_current()
			await _frames(6)
			var hand := player.strike_point("RightHand")
			free.look_at_from_position(hand + Vector3(0.0, 0.1, -0.7), hand)
			await _save("fists_relaxed_front")
			free.look_at_from_position(hand + Vector3(0.7, 0.1, 0.0), hand)
			await _save("fists_relaxed_side")
			await _stage(1.0)
			free.make_current()
			player.command = {"guard": true}
			await _frames(20)
			var mid := (player.strike_point("RightHand") + player.strike_point("LeftHand")) * 0.5
			free.fov = 40.0
			free.look_at_from_position(mid + Vector3(0.0, 0.1, -0.9), mid)
			await _save("fists_guard_front")
			free.look_at_from_position(mid + Vector3(0.9, 0.1, 0.0), mid)
			await _save("fists_guard_side")
		await _stage(1.0)
		free.make_current()
		free.fov = 32.0
		enemy.command = {"guard": true}
		player.command = {"attack": "jab"}
		for i in 6:
			await _frames(3)
			var fist := player.strike_point("LeftHand")
			free.look_at_from_position(fist + Vector3(-0.8, 0.1, 0.1), fist)
			await _save("fists_jab_%d" % i)
	# the same moments through the game's own camera
	var things := only.split(",")
	if only == "" or "game" in things:
		await _stage(1.0)
		rig.camera.make_current()
		player.command = {"guard": true}
		enemy.command = {"guard": true}
		await _frames(30)
		await _save("game_guard")
		enemy.command = {"move": Vector2.ZERO}
		player.command = {"attack": "light"}
		await _frames(6)
		await _save("game_jab")
		await _frames(14)
		player.command = {"attack": "light"}
		await _frames(7)
		await _save("game_cross")
		await _frames(30)
	if only == "" or "game" in things or "gameko" in things:
		await _stage(1.0)
		rig.camera.make_current()
		enemy.health = 9.0
		player.command = {"attack": "heavy"}
		await _frames(24)
		await _save("game_ko_start")
		await _frames(30)
		await _save("game_ko_falling")
		await _frames(60)
		await _save("game_ko_down")
	print("STILLS OK")
	get_tree().quit()


## The pistol, picture by picture: holstered, drawn, raised, fired, hit, reloaded, holstered again. The player's side is
## +X (he faces north, -Z), so a camera at +X sees the gun side. HOLLOWPINE_ONLY=aim,fire keeps only some of the groups
## (holster, low, aim, hands, pitch, walk, fire, hit, reload, away).
func _gun_stills() -> void:
	var player: Player = main.player
	var enemy: Enemy = main.encounter.enemy
	var rig: CameraRig = main.rig
	var only := OS.get_environment("HOLLOWPINE_ONLY").split(",", false)
	var want := func(group: String) -> bool: return only.is_empty() or group in only
	enemy.thinking = false
	var gun := player.gun
	gun.fired.connect(func(shot: Dictionary) -> void: print("STILLS shot %s, %s, %.1f degrees" % [shot.surface, shot.result.get("zone", shot.result.kind), shot.spread]))
	var free := Camera3D.new()
	add_child(free)
	free.fov = 34.0
	await _frames(int(OS.get_environment("HOLLOWPINE_SETTLE")) if OS.get_environment("HOLLOWPINE_SETTLE") != "" else 20)
	await _stage(7.0)
	var chest := enemy.bone_point("Spine2")
	var me := player.global_position
	var side := Vector3(2.5, 1.3, me.z)
	var front := Vector3(1.7, 1.4, me.z - 2.2)
	var back := Vector3(-1.5, 1.75, me.z + 1.6)
	free.make_current()
	free.look_at_from_position(side, me + Vector3(0.0, 1.1, 0.0))
	await _frames(3)  # the first picture came out of the old camera without this
	if want.call("holster"):
		await _save("gun_1_holstered")
		free.look_at_from_position(Vector3(1.3, 1.5, me.z - 2.0), me + Vector3(0.0, 1.15, 0.0))
		await _frames(2)  # a picture taken at once can still show the old camera
		await _save("gun_1_gear_front")
		free.look_at_from_position(Vector3(-1.2, 1.5, me.z + 2.1), me + Vector3(0.0, 1.15, 0.0))
		await _frames(2)  # a picture taken at once can still show the old camera
		await _save("gun_1_gear_back")
		free.look_at_from_position(side, me + Vector3(0.0, 1.0, 0.0))
	if want.call("gear"):
		Loadout.apply(player, "heavy")
		await _frames(6)
		free.look_at_from_position(Vector3(1.4, 1.5, me.z - 1.9), me + Vector3(0.0, 1.2, 0.0))
		await _frames(2)  # a picture taken at once can still show the old camera
		await _save("gun_8_heavy_front")
		free.look_at_from_position(Vector3(-1.3, 1.6, me.z + 1.7), me + Vector3(0.0, 1.2, 0.0))
		await _frames(2)  # a picture taken at once can still show the old camera
		await _save("gun_8_heavy_back")
		free.look_at_from_position(side, me + Vector3(0.0, 1.0, 0.0))
	player.command = {"draw": true}
	await _frames(24)
	if want.call("low"):
		await _save("gun_2_low_side")
		free.look_at_from_position(front, me + Vector3(0.0, 1.1, 0.0))
		await _save("gun_2_low_front")
	player.command = {"guard": true, "aim_at": chest}
	await _frames(24)
	if want.call("aim"):
		free.look_at_from_position(side, me + Vector3(0.0, 1.35, -0.3))
		await _save("gun_3_aim_side")
		free.look_at_from_position(front, me + Vector3(0.0, 1.3, -0.2))
		await _save("gun_3_aim_front")
		free.look_at_from_position(back, me + Vector3(0.0, 1.35, -1.5))
		await _save("gun_3_aim_back")
		rig.camera.make_current()
		await _frames(12)
		await _save("gun_3_aim_game")
	if want.call("hands"):
		# close-ups of both hands on the gun from every side, to see whether fingers meet the gun or go through it
		var at := gun.model.global_position
		var basis := gun.model.global_transform.basis
		var views := {
			"fr_up": Vector3(0.42, 0.3, -0.42), "fl_up": Vector3(-0.42, 0.3, -0.42),
			"br_up": Vector3(0.42, 0.3, 0.5), "bl_up": Vector3(-0.42, 0.3, 0.5),
			"right": Vector3(0.5, 0.04, 0.1), "left": Vector3(-0.5, 0.04, 0.1),
		}
		free.fov = 24.0
		var hands_only := OS.get_environment("HANDS_VIEWS")  # e.g. "right,left" to draw just those
		for view: String in views:
			if hands_only != "" and not hands_only.split(",").has(view):
				continue
			free.look_at_from_position(at + basis * (views[view] as Vector3), at + basis * Vector3(0.0, 0.0, 0.0), basis.y)
			await _frames(2)
			await _save("gun_h_" + view)
		free.fov = 34.0
	if want.call("pitch"):
		# the aim well above and well below level, where the recorded aim-up and aim-down clips take over
		for entry: Array in [["up", Vector3(0.0, me.y + 8.5, me.z - 5.0)], ["down", Vector3(0.0, 0.0, me.z - 1.8)]]:
			player.command = {"guard": true, "aim_at": entry[1]}
			await _frames(30)
			free.make_current()
			free.look_at_from_position(side, me + Vector3(0.0, 1.35, -0.3))
			await _frames(2)
			await _save("gun_3_%s_side" % entry[0])
			free.look_at_from_position(front, me + Vector3(0.0, 1.3, -0.2))
			await _frames(2)
			await _save("gun_3_%s_front" % entry[0])
		player.command = {"guard": true, "aim_at": chest}
		await _frames(20)
	if want.call("walk"):
		# moving with the gun up: the upper body is the recorded hold, the legs keep walking
		for entry: Array in [["forward", Vector2(0.0, -1.0)], ["strafe", Vector2(1.0, 0.0)]]:
			player.command = {"guard": true, "aim_at": chest, "move": entry[1]}
			await _frames(22)
			free.make_current()
			var now := player.global_position
			free.look_at_from_position(now + Vector3(2.5, 1.3, 0.0), now + Vector3(0.0, 1.2, -0.3))
			await _frames(2)
			await _save("gun_9_walk_%s_side" % entry[0])
			free.look_at_from_position(now + Vector3(1.7, 1.4, -2.2), now + Vector3(0.0, 1.2, -0.2))
			await _frames(2)
			await _save("gun_9_walk_%s_front" % entry[0])
		player.command = {"guard": true, "aim_at": chest}
		await _frames(10)
	if want.call("fire"):
		rig.camera.make_current()
		player.command = {"guard": true, "aim_at": chest, "trigger_pressed": true}
		await _frames(1)
		await _save("gun_4_fire_game")
		await _frames(20)
		free.make_current()
		free.look_at_from_position(side, me + Vector3(0.0, 1.35, -0.3))
		player.command = {"guard": true, "aim_at": enemy.bone_point("Spine2"), "trigger_pressed": true}
		await _frames(1)
		await _save("gun_4_fire_side")
	if want.call("hit"):
		await _frames(18)
		free.make_current()
		player.command = {"guard": true, "aim_at": enemy.bone_point("Spine2"), "trigger_pressed": true}
		var foe := enemy.global_position
		free.look_at_from_position(foe + Vector3(1.4, 1.5, 1.6), enemy.bone_point("Spine2"))
		await _frames(3)
		await _save("gun_5_hit_a")
		await _frames(6)
		await _save("gun_5_hit_b")
	if want.call("reload"):
		await _frames(30)
		free.make_current()
		free.look_at_from_position(side, me + Vector3(0.0, 1.2, -0.2))
		player.command = {"guard": false, "aim_at": enemy.bone_point("Spine2"), "reload": true}
		for i in 4:
			await _frames(8 if i > 0 else 10)
			await _save("gun_6_reload_%d" % i)
	if want.call("away"):
		await _frames(70)
		player.command = {"draw": true}
		await _frames(7)
		free.look_at_from_position(side, me + Vector3(0.0, 1.0, 0.0))
		await _save("gun_7_holstering")
	print("STILLS OK")
	get_tree().quit()


func _stage(gap: float) -> void:
	var player: Player = main.player
	var enemy: Enemy = main.encounter.enemy
	var rig: CameraRig = main.rig
	main.encounter.restart()  # state back to "fighting" and the "he's down" text away
	player.command = {"move": Vector2.ZERO}
	enemy.command = {"move": Vector2.ZERO}
	player.teleport(Vector3(0.0, 0.02, 9.0), PI)
	enemy.teleport(Vector3(0.0, 0.02, 9.0 - gap), 0.0)
	rig.yaw = 0.0
	rig.pitch = -0.09
	await get_tree().physics_frame
	rig.snap()
	await _frames(int(OS.get_environment("HOLLOWPINE_SETTLE")) if OS.get_environment("HOLLOWPINE_SETTLE") != "" else 24)


## Pictures of the town: the man beside his car, then the drive seen from behind the car and along the streets.
func _city_stills() -> void:
	var trip: Trip = main.trip
	var car := trip.car
	var only := OS.get_environment("HOLLOWPINE_ONLY")
	for i in 40:
		await get_tree().physics_frame
	await _city_shot("c1_start", only, Vector3.ZERO, Vector3.ZERO, 60.0)
	var camera := Camera3D.new()
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	var at := car.global_position
	await _city_shot("c2_car", only, at + Vector3(3.6, 1.5, -4.6), at + Vector3(0.0, 0.7, 0.0), 45.0, camera)
	await _city_shot("c3_street", only, Vector3(1.5, 2.0, 175.0), Vector3(-1.0, 3.0, 110.0), 62.0, camera)
	await _city_shot("c4_junction", only, Vector3(-2.0, 7.0, 150.0), Vector3(12.0, 1.0, 122.0), 62.0, camera)
	await _city_shot("c5_shops", only, Vector3(-86.0, 1.8, 215.0), Vector3(-98.0, 2.8, 196.0), 60.0, camera)
	await _city_shot("c6_gate", only, Vector3(3.0, 2.4, 52.0), Vector3(0.0, 2.0, 20.0), 60.0, camera)
	car.global_position = Vector3(2.4, 0.1, 190.0)
	car.reset_physics_interpolation()
	camera.queue_free()
	trip.get_in()
	for i in 60:
		await get_tree().physics_frame
	await _city_shot("c7_drive", only, Vector3.ZERO, Vector3.ZERO, 68.0)
	print("STILLS OK")
	get_tree().quit()


func _city_shot(label: String, only: String, from: Vector3, to: Vector3, fov: float, camera: Camera3D = null) -> void:
	if only != "" and not label.begins_with(only):
		return
	if camera:
		camera.fov = fov
		camera.look_at_from_position(from, to)
	for i in int(OS.get_environment("HOLLOWPINE_SETTLE") if OS.get_environment("HOLLOWPINE_SETTLE") != "" else "12"):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(label + ".png"))
	print("SHOT ", label)
