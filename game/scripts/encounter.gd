class_name Encounter
extends Node
## The first fight: one man against one man in the yard. It puts the opponent in place, points the camera at the
## two of them, passes what happens (blows, blocks, a fall) to the camera and the HUD, and says who won.
## R starts it again.

var yard: Yard  ## says where the two men start
var player: Player
var enemy: Enemy
var rig: CameraRig
var hud: FightHud
var state := "fighting"  ## "fighting", "won" or "lost"
var rounds := 0
## In the night yard the opponent waits in the dark at the end of the lane and starts walking when the player comes close.
var waiting := false

const WAKE_DISTANCE := 11.0

var _since_end := 0.0


func _ready() -> void:
	enemy = Enemy.make()
	if ResourceLoader.exists(Heroes.FOE) and OS.get_environment("HOLLOWPINE_FOE") != "builtin":
		enemy.model_path = Heroes.FOE
	enemy.heading = 0.0  # facing south, towards the player
	enemy.position = yard.enemy_at
	get_parent().add_child(enemy)
	enemy.target = player
	player.target = enemy
	rig.opponent = enemy
	player.swung.connect(enemy.brain.on_swing)
	if yard.area == "night":
		wait_in_ambush()
	add_child(Sfx.new())
	if yard.area == "night":
		var night_sound := AreaAudio.new()
		night_sound.player = player
		add_child(night_sound)
	var sound := FightAudio.new()
	add_child(sound)
	for f: Fighter in [player, enemy]:
		sound.watch(f)
		f.struck.connect(_on_struck)
		f.blocked.connect(_on_blocked)
		f.fell.connect(_on_fell)


func wait_in_ambush() -> void:
	waiting = true
	enemy.thinking = false


func _process(delta: float) -> void:
	if waiting and player.global_position.distance_to(enemy.global_position) < WAKE_DISTANCE:
		waiting = false
		enemy.thinking = true
	if state != "fighting":
		_since_end += delta / maxf(Engine.time_scale, 0.001)
	# Backspace restarts at any time; R (which reloads while the fight is on) starts it again once it is over
	if Input.is_action_just_pressed("restart") or (state != "fighting" and Input.is_action_just_pressed("reload")):
		restart()


## Everyone back on their feet at the starting marks.
func restart() -> void:
	rounds += 1
	state = "fighting"
	_since_end = 0.0
	Engine.time_scale = 1.0
	player.recover_fully()
	enemy.recover_fully()
	player.teleport(yard.spawn, PI)
	enemy.teleport(yard.enemy_at, 0.0)
	if yard.area == "night":
		wait_in_ambush()
	rig.yaw = 0.0
	rig.snap()
	if hud:
		hud.clear()


func _on_struck(victim: Fighter, _attacker: Fighter, hit: Dictionary) -> void:
	var weight := 0.7 + float(hit.damage) / 9.0
	rig.kick(weight * (1.4 if victim == player else 1.0))


func _on_blocked(_victim: Fighter, _attacker: Fighter, hit: Dictionary) -> void:
	rig.kick(0.5 + (0.4 if hit.heavy else 0.0))


func _on_fell(who: Fighter) -> void:
	if state != "fighting":
		return
	state = "lost" if who == player else "won"
	_since_end = 0.0
	# the blow lands, time holds for an instant, then the fall plays slowly
	rig.kick(3.0)
	await get_tree().create_timer(0.14, true, false, true).timeout
	who.slow_motion(0.3, 1.1)
	await get_tree().create_timer(1.3, true, false, true).timeout
	if hud and state != "fighting":
		if state == "won":
			hud.say("HE'S DOWN", "R to fight again")
		else:
			hud.say("YOU'RE DOWN", "R to try again")
