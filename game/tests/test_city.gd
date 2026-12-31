extends SceneTree
## The drive without a screen: the town is built, the man gets into his car, drives, stops, gets out, and reaching the
## yard moves the objective on.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_city.gd

var _failures := 0


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_AREA", "city")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


func _run() -> void:
	var game: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _seconds(2.0)
	var trip: Trip = game.trip
	var car := trip.car
	_check(car.global_position.y < 0.5 and car.global_position.y > -0.3, "the car stands on its wheels (%.2f)" % car.global_position.y)
	_check(car.global_transform.basis.y.y > 0.99, "and level")
	_check(trip.player.global_position.distance_to(car.global_position) < Trip.REACH, "the man starts beside it")
	trip.get_in()
	_check(trip.driving and not trip.player.visible, "he gets in")
	var from := car.global_position
	trip.player.command = {"move": Vector2.ZERO}  # the test drives, not the keyboard
	car.throttle = 1.0
	await _seconds(4.0)
	_check(from.z - car.global_position.z > 20.0, "the throttle takes it north (%.0f m in 4 s)" % (from.z - car.global_position.z))
	_check(absf(car.global_position.x - from.x) < 3.0, "in a straight line (drifted %.1f m)" % absf(car.global_position.x - from.x))
	_check(not trip.get_out(), "he cannot step out of a moving car")
	car.steer = 1.0
	var heading := car.global_transform.basis.z
	await _seconds(0.8)
	_check(car.global_transform.basis.z.x < heading.x - 0.15, "steering left turns it west")
	car.steer = 0.0
	car.throttle = 0.0
	car.handbrake = true
	await _seconds(4.0)
	_check(car.linear_velocity.length() < 1.0, "the handbrake stops it (%.1f m/s)" % car.linear_velocity.length())
	_check(trip.get_out() and trip.player.visible, "and he gets out")
	await _seconds(0.5)
	_check(trip.player.global_position.distance_to(car.global_position) < 2.5, "beside the car")
	trip.player.teleport(Vector3(0.0, 0.2, 34.0), PI)
	await _seconds(0.3)
	_check(trip.stage == "enter", "at the gate the objective changes")
	trip.player.command = {"dir": Vector3(0.0, 0.0, -1.0)}
	await _seconds(5.0)
	_check(trip.player.global_position.z < 22.0, "he walks in through the open gate (z %.1f)" % trip.player.global_position.z)
	_check(trip.stage == "search", "and the search begins")
	print("TESTS OK" if _failures == 0 else "TESTS FAILED: %d" % _failures)
	quit(0 if _failures == 0 else 1)
