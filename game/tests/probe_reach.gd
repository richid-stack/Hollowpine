extends SceneTree
## Which gaps does each strike land from? Prints a table (debug aid, not part of the test suite).
var _game: Node
var _hits := 0
var _region := ""

func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	_run()

func _seconds(t: float) -> void:
	for i in int(t * 60.0):
		await physics_frame

func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await physics_frame
	var enemy: Enemy = _game.encounter.enemy
	var player: Player = _game.player
	enemy.thinking = false
	await _seconds(1.0)
	for f: Fighter in [player, enemy]:
		f.struck.connect(func(_v: Fighter, _a: Fighter, h: Dictionary) -> void:
			_hits += 1
			_region = h.region)
	for move: String in ["jab", "cross", "straight", "heavy", "kick"]:
		var row := move + ":"
		for gap: float in [0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.5]:
			Engine.time_scale = 1.0
			player.recover_fully()
			enemy.recover_fully()
			enemy.command = {"move": Vector2.ZERO}
			player.command = {"move": Vector2.ZERO}
			player.teleport(Vector3(0.0, 0.02, 9.0), PI)
			enemy.teleport(Vector3(0.0, 0.02, 9.0 - gap), 0.0)
			_game.rig.yaw = 0.0
			await physics_frame
			await _seconds(0.4)
			_hits = 0
			player.command = {"attack": move}
			await _seconds(1.4)
			row += "  %.1f=%s" % [gap, ("HIT-" + _region.substr(0, 2)) if _hits > 0 else "miss"]
		print(row)
	quit()
