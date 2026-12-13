extends SceneTree
## Debug aid (not a test): how the barrel and the body behave with the aim at different heights, from steeply down to
## steeply up. Copy it into game/tests/ and run: godot --headless --fixed-fps 60 --path game -s res://tests/probe_pitch.gd

var _failures := 0
var _checks := 0
var _game: Node
var _player: Player
var _enemy: Enemy
var _rig: CameraRig
var _shots: Array[Dictionary] = []
var _falls := 0


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	OS.set_environment("HOLLOWPINE_LOADOUT", "light")
	seed(20261206)
	_run()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


## Both men on their feet `gap` metres apart on open ground, the player facing the enemy, who stands still and bare.
func _stage(gap: float) -> void:
	Engine.time_scale = 1.0
	_enemy.thinking = false
	_enemy.command = {"move": Vector2.ZERO}
	_player.command = {"move": Vector2.ZERO}
	_player.recover_fully()
	_enemy.recover_fully()
	for item: String in _enemy.gear.items.keys():
		_enemy.gear.remove(item)
	for item: String in _player.gear.items.keys():
		_player.gear.remove(item)
	_player.teleport(Vector3(0.0, 0.02, 9.0), PI)
	_enemy.teleport(Vector3(0.0, 0.02, 9.0 - gap), 0.0)
	_rig.yaw = 0.0
	_shots.clear()
	await physics_frame
	_rig.snap()
	await _seconds(0.4)


## Raises the gun on `point` and fires once, as a steady aimed shot. Returns the shot's record.
func _aimed_shot(point: Vector3) -> Dictionary:
	_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO}
	await _seconds(0.5)
	_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO, "trigger_pressed": true}
	await _seconds(0.25)
	return _shots.back() if not _shots.is_empty() else {}


func _chest(who: Fighter) -> Vector3:
	return who.bone_point("Spine1")


func _head(who: Fighter) -> Vector3:
	return who.bone_point("Head") + Vector3(0.0, 0.07, 0.0)


func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await physics_frame
	_game.encounter.enemy.thinking = false
	await _seconds(1.0)
	_player = _game.player
	_rig = _game.rig
	_enemy = _game.encounter.enemy
	await _stage(8.0)
	_player.command = {"draw": true}
	await _seconds(1.2)
	var ap = _player.find_child("AimPose", true, false)
	for deg in [-60, -45, -30, -15, 0, 15, 30, 45, 60, 75]:
		var eye := _player.bone_point("Head")
		var point := eye + Vector3(0.0, sin(deg_to_rad(deg)), -cos(deg_to_rad(deg))) * 6.0
		_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO}
		await _seconds(0.9)
		var bore: Vector3 = _player.gun.model.global_transform.basis * Vector3(0, 0, -1)
		print("PITCH aim %+4d deg  blend %+.2f  bore %+5.1f deg  spine bend %.1f deg" % [deg, _player.gun_pitch, rad_to_deg(asin(bore.normalized().y)), ap.spine_bow])
	quit()

