extends SceneTree
## Plays the game without a screen and checks movement, animation, collisions and the camera.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_movement.gd

var _failures := 0
var _checks := 0
var _game: Node
var _player: Player
var _rig: CameraRig


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	_run()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


func _drive(stick: Vector2, duration: float, extra := {}) -> void:
	var command := {"move": stick}
	command.merge(extra)
	_player.command = command
	await _seconds(duration)


func _stand(at: Vector3, facing: float, view := 0.0) -> void:
	_player.command = {"move": Vector2.ZERO}
	_player.teleport(at, facing)
	_rig.yaw = view
	await physics_frame
	_rig.snap()
	await _seconds(0.5)


## True if the camera is inside nothing solid.
func _camera_is_free() -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, _rig.camera.global_position)
	query.exclude = [_player.get_rid()]
	return _rig.get_world_3d().direct_space_state.intersect_shape(query).is_empty()


func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await _seconds(1.0)
	_player = _game.player
	_rig = _game.rig

	_check(_player.is_on_floor() and absf(_player.global_position.y) < 0.05, "the character stands on the ground")
	for label: String in ["idle", "walk", "jog", "sprint"]:
		_check(_player.animations.has_animation(label)
			and _player.animations.get_animation(label).loop_mode == Animation.LOOP_LINEAR, "looping animation: " + label)
	var skeleton: Skeleton3D = _player.find_children("*", "Skeleton3D", true, false)[0]
	var foot := skeleton.find_bone("LeftFoot")
	var head := skeleton.find_bone("Head")
	var head_height := (skeleton.global_transform * skeleton.get_bone_global_pose(head)).origin.y
	_check(head_height > 1.4 and head_height < 1.9, "standing head height %.2f m is human" % head_height)

	for gait: Array in [["walk", Fighter.WALK, {"walk": true}], ["jog", Fighter.JOG, {}],
			["sprint", Fighter.SPRINT, {"sprint": true}]]:
		await _stand(Vector3(0.0, 0.02, 15.0), PI)
		await _drive(Vector2(0.0, 1.0), 1.6, gait[2])
		var from := _player.global_position
		var lows := 10.0
		var highs := -10.0
		for i in 60:
			await physics_frame
			var y := (skeleton.global_transform * skeleton.get_bone_global_pose(foot)).origin.y
			lows = minf(lows, y)
			highs = maxf(highs, y)
		var covered := from.distance_to(_player.global_position)
		_check(absf(covered - gait[1]) < 0.15, "%s covers %.2f m in a second (target %.2f)" % [gait[0], covered, gait[1]])
		_check(_player.global_position.z < from.z, gait[0] + " goes where the camera points")
		_check(_player.move_amount > 0.99, gait[0] + " shows the movement animation")
		_check(highs - lows > 0.08, "%s lifts the feet (%.2f m)" % [gait[0], highs - lows])
		_check(lows > -0.02 and lows < 0.2, "%s keeps the feet on the floor (lowest ankle %.2f m)" % [gait[0], lows])

	await _drive(Vector2.ZERO, 1.2)
	_check(_player.speed < 0.01 and _player.move_amount < 0.02, "stops and returns to standing")

	await _stand(Vector3(0.0, 0.02, 8.0), PI)
	await _drive(Vector2(0.0, -1.0), 1.5)
	_check(_player.global_position.z > 9.0 and absf(angle_difference(_player.heading, 0.0)) < 0.1,
		"turns round to move back towards the camera")

	await _stand(Vector3(8.0, 0.02, -3.5), deg_to_rad(90.0), deg_to_rad(-90.0))
	await _drive(Vector2(0.0, 1.0), 2.5)
	var east := _player.global_position.x
	_check(east > 11.0 and east < 12.2, "a container blocks the way (stopped at x %.2f)" % east)
	_check(_player.move_amount < 0.35, "legs stop when pushing against a wall (%.2f)" % _player.move_amount)

	# Back against the west wall: the camera has to come close instead of going through it.
	await _stand(Vector3(-19.0, 0.02, 18.0), deg_to_rad(90.0), deg_to_rad(-90.0))
	await _seconds(0.5)
	_check(_rig.current < 1.0, "camera moves in near a wall (%.2f m)" % _rig.current)
	_check(_camera_is_free(), "camera stays out of the wall")
	var clipped := 0
	await _stand(Vector3(-6.0, 0.02, -11.0), PI)
	for i in 240:
		_rig.yaw = wrapf(_rig.yaw + TAU / 240.0, -PI, PI)
		await physics_frame
		await process_frame
		if not _camera_is_free():
			clipped += 1
	_check(clipped == 0, "camera circles beside the warehouse without clipping (%d bad frames)" % clipped)

	print("%d checks, %d failed" % [_checks, _failures])
	print("TESTS OK" if _failures == 0 else "TESTS FAILED")
	quit(1 if _failures else 0)
