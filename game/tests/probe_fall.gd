extends SceneTree
## When, in game time after the "fell" signal, does the knocked-down man's body reach the floor? Prints heights.
## Used to time the thud of the fall sound (debug aid, not part of the test suite).
var fell_tick := -1
var tick := 0

func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	_run()

func _run() -> void:
	var game := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await physics_frame
	var enemy: Enemy = game.encounter.enemy
	var player: Player = game.player
	enemy.thinking = false
	for i in 60:
		await physics_frame
	enemy.command = {"move": Vector2.ZERO}
	player.command = {"move": Vector2.ZERO}
	player.teleport(Vector3(0.0, 0.02, 9.0), PI)
	enemy.teleport(Vector3(0.0, 0.02, 8.05), 0.0)
	await physics_frame
	for i in 30:
		await physics_frame
	enemy.health = 9.0
	var skel: Skeleton3D = enemy.find_children("*", "Skeleton3D", true, false)[0]
	var hips := skel.find_bone("Hips")
	var head := skel.find_bone("Head")
	enemy.fell.connect(func(_who: Fighter) -> void: fell_tick = tick)
	player.command = {"attack": "heavy"}
	for i in 600:
		await physics_frame
		tick += 1
		if fell_tick >= 0 and (tick - fell_tick) % 3 == 0 and tick - fell_tick < 210:
			var h := (skel.global_transform * skel.get_bone_global_pose(hips)).origin.y
			var hd := (skel.global_transform * skel.get_bone_global_pose(head)).origin.y
			print("FALL t=%.2f s  hips %.2f  head %.2f  mode %d  scale %.2f" % [float(tick - fell_tick) / 60.0, h, hd, enemy.mode, Engine.time_scale])
	quit()
