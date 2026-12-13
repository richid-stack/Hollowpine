extends SceneTree
## Debug aid (not a test): how deep the skin of each finger and of each palm sits inside the pistol, and how far from it
## the finger lies when it is not touching, for the level aim, a high aim and a low aim. Copy it into game/tests/ and run:
##   godot --headless --fixed-fps 60 --path game -s res://tests/probe_fingers.gd
## The pistol's own triangles are the solid (GripSolid); the hands' skin points are the character's real skin.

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


const FINGERS := ["Index", "Middle", "Ring", "Pinky", "Thumb"]

var _solid: GripSolid
var _skin: Dictionary
var _probe: Probe


## Runs as the last modifier on the skeleton, so the bones are as they are drawn.
class Probe extends SkeletonModifier3D:
	var owner_script: Object
	var report := {}
	func _process_modification() -> void:
		report = owner_script.measure(get_skeleton())


## Per hand: "palm" and each finger give [how deep the skin is in the gun (mm), how far from it the nearest skin lies (mm)].
func measure(skeleton: Skeleton3D) -> Dictionary:
	var gun: Node3D = _player.gun.model
	var to_gun := gun.global_transform.affine_inverse() * skeleton.global_transform
	var out := {}
	for side: String in ["Right", "Left"]:
		var groups := {"palm": [side + "Hand"]}
		for finger: String in FINGERS:
			groups[finger] = ["%sHand%s1" % [side, finger], "%sHand%s2" % [side, finger], "%sHand%s3" % [side, finger]]
		for group: String in groups:
			var deepest := 0.0
			var nearest := 1.0
			for bone_name: String in groups[group]:
				var xf: Transform3D = to_gun * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name))
				for p: Vector3 in _skin.get(bone_name, PackedVector3Array()):
					var d := _solid.at(xf * p)
					deepest = minf(deepest, d)
					nearest = minf(nearest, d)
			out["%s %s" % [side, group]] = [-deepest * 1000.0, maxf(nearest, 0.0) * 1000.0]
	return out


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
	_solid = GripSolid.from_triangles(GripSolid.gun_triangles(_player.gun.model), 0.0025, 0.04)
	_skin = GripSolid.hand_points(_player.get_node("Model"))
	_probe = Probe.new()
	_probe.owner_script = self
	_player.skeleton().add_child(_probe)
	for deg in [0, 40, -40]:
		var eye := _player.bone_point("Head")
		var point := eye + Vector3(0.0, sin(deg_to_rad(deg)), -cos(deg_to_rad(deg))) * 6.0
		_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO}
		await _seconds(1.0)
		var worst := 0.0
		var line := ""
		for key: String in _probe.report:
			worst = maxf(worst, _probe.report[key][0])
		print("FINGERS aim %+d deg: deepest skin %.1f mm" % [deg, worst])
		for side: String in ["Right", "Left"]:
			line = "    %-5s" % side
			for group: String in ["palm"] + FINGERS:
				var r: Array = _probe.report["%s %s" % [side, group]]
				line += "  %s %.1f in / %.1f off" % [group, r[0], r[1]]
			print(line)
	quit()
