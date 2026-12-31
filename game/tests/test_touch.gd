extends SceneTree
## Phone controls without a phone: fingers on the screen walk the man, get him into the car and drive it.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_touch.gd

var controls: TouchControls
var _failures := 0


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_TOUCH", "1")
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


func _touch(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	controls._input(event)


func _drag(index: int, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	controls._input(event)


func _run() -> void:
	var game: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _seconds(2.0)
	for child in game.get_children():
		if child is TouchControls:
			controls = child
	_check(controls != null, "the buttons are on the screen")
	if controls == null:
		quit(1)
		return
	var trip: Trip = game.trip
	var man := trip.player
	var from := man.global_position
	_touch(0, Vector2(250.0, 700.0), true)
	_drag(0, Vector2(250.0, 540.0))
	await _seconds(1.0)
	_check(man.global_position.distance_to(from) > 1.0, "the left stick walks him (%.1f m)" % man.global_position.distance_to(from))
	_touch(0, Vector2(250.0, 540.0), false)
	await _seconds(1.0)
	_check(man.speed < 0.3, "and lifting the thumb stops him")
	man.teleport(trip.car.global_position + Vector3(2.0, 0.0, 0.0), 0.0)
	await _seconds(0.5)
	_check(controls._buttons.has("use"), "beside the car there is a GET IN button")
	if controls._buttons.has("use"):
		_touch(1, controls._buttons["use"].at, true)
		await _seconds(0.3)
		_touch(1, Vector2.ZERO, false)
		await _seconds(0.3)
	_check(trip.driving, "it gets him in")
	if trip.driving:
		var start := trip.car.global_position
		_touch(2, controls._buttons["gas"].at, true)
		await _seconds(3.0)
		_check(start.distance_to(trip.car.global_position) > 8.0, "holding GO drives (%.0f m)" % start.distance_to(trip.car.global_position))
		_touch(2, Vector2.ZERO, false)
		await _seconds(0.2)
		_check(absf(trip.car.throttle) < 0.05, "letting go lifts off")
	print("TESTS OK" if _failures == 0 else "TESTS FAILED: %d" % _failures)
	quit(0 if _failures == 0 else 1)
