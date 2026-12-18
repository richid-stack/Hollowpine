extends SceneTree
## Walks the chapter 1 night yard without a screen: the gate to the lane is walkable, the lane is clear and as wide
## as planned, and the opponent waits in the dark until the player comes close.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_area.gd

var _failures := 0
var _checks := 0
var _game: Node
var _player: Player
var _enemy: Enemy
var _rig: CameraRig
var _yard: Yard
var _peak_y := 0.0  ## the highest the player's feet got during the last walk


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	OS.set_environment("HOLLOWPINE_AREA", "night")
	seed(20261205)
	_run()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


## Walks towards a point until close to it or out of time. Returns true if it got there.
func _walk_to(goal: Vector3, limit := 12.0) -> bool:
	var waited := 0.0
	_peak_y = 0.0
	while waited < limit:
		_peak_y = maxf(_peak_y, _player.global_position.y)
		var to := goal - _player.global_position
		to.y = 0.0
		if to.length() < 0.5:
			_player.command = {"move": Vector2.ZERO}
			return true
		_player.command = {"dir": to.normalized(), "walk": false}
		await physics_frame
		waited += 1.0 / 60.0
	_player.command = {"move": Vector2.ZERO}
	return false


## How far a ray from `from` along `dir` goes before it hits something, up to 30 m.
func _distance_to_wall(from: Vector3, dir: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 30.0)
	query.exclude = [_player.get_rid(), _enemy.get_rid()]
	var hit := _rig.get_world_3d().direct_space_state.intersect_ray(query)
	return from.distance_to(hit.position) if not hit.is_empty() else 30.0


func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await _seconds(1.0)
	_player = _game.player
	_enemy = _game.encounter.enemy
	_rig = _game.rig
	_yard = _game.yard

	_check(_game.area == "night" and _yard.area == "night", "the night yard is the one that was built")
	await _check_scene()
	_check(_player.global_position.distance_to(_yard.spawn) < 0.3 and _player.is_on_floor(),
		"the player starts at the gate, on the ground")

	# the lane: 3.4 m between container faces (crates are stacked at its far end), and nothing in the way down the middle
	var widths: Array[float] = []
	for z: float in [4.5, 1.5, -1.5, -4.5, -7.5]:
		var middle := Vector3(Yard.LANE_X, 1.2, z)
		widths.append(_distance_to_wall(middle, Vector3.LEFT) + _distance_to_wall(middle, Vector3.RIGHT))
	var narrowest: float = widths.min()
	var widest: float = widths.max()
	_check(narrowest > 3.2 and widest < 3.8, "the lane is about 3.4 m wide along its length (%.2f to %.2f m)" % [narrowest, widest])
	var lane_ball := SphereShape3D.new()
	lane_ball.radius = 0.45
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = lane_ball
	sweep.transform = Transform3D(Basis.IDENTITY, Vector3(Yard.LANE_X, 0.9, 5.0))
	sweep.motion = Vector3(0.0, 0.0, -14.0)
	sweep.exclude = [_player.get_rid(), _enemy.get_rid()]
	var free_run: float = _rig.get_world_3d().direct_space_state.cast_motion(sweep)[0]
	_check(free_run > 0.99, "nothing blocks the middle of the lane for 14 m (free %.0f%%)" % (free_run * 100.0))

	# the opponent waits in the dark while the player is far away
	await _seconds(2.0)
	_check(not _enemy.thinking and _enemy.global_position.distance_to(_yard.enemy_at) < 0.1,
		"the opponent stands still at the dark end of the lane while the player is far off")

	# standing still makes no footsteps; the night yard has its own sound node
	Sfx.history.clear()
	await _seconds(1.0)
	_check(_steps_heard() == 0, "no footsteps are heard while the player stands still")
	var area_sound: AreaAudio = _game.encounter.find_children("*", "AreaAudio", false, false)[0]
	var recorded := 0
	for bed: String in AreaAudio.BEDS:
		if Sfx.has(bed):
			recorded += 1
	_check(area_sound != null and area_sound.beds_playing == recorded,
		"the night yard plays every bed of sound it has a recording for (%d of %d)" % [area_sound.beds_playing, AreaAudio.BEDS.size()])

	var endless := true
	for voice: Node in area_sound.get_children():
		var ogg := (voice as AudioStreamPlayer).stream as AudioStreamOggVorbis
		endless = endless and ogg != null and ogg.loop and (voice as AudioStreamPlayer).playing
	_check(endless, "the beds are playing and loop without an end")

	# walk from the gate, past the cleaned patch, to the mouth of the lane
	var at_patch := await _walk_to(Vector3(-2.5, 0.0, 8.0))
	_check(at_patch, "the player can walk from the gate to the cleaned patch")
	var at_mouth := await _walk_to(Vector3(Yard.LANE_X, 0.0, 9.0))
	_check(at_mouth, "and across the yard to the floodlit mast in front of the lane")
	var steps := _steps_heard()
	_check(steps >= 12 and steps <= 80, "walking about 25 m made footsteps, one per stride (%d heard)" % steps)
	_check(_enemy.global_position.distance_to(_yard.enemy_at) < 0.1 and not _enemy.thinking,
		"the opponent has not moved yet (the player is still %.1f m away)" % _player.global_position.distance_to(_enemy.global_position))
	var in_lane := await _walk_to(Vector3(Yard.LANE_X, 0.0, 1.0))
	_check(in_lane, "and up into the lane")
	_check(_camera_is_free(), "the camera is not inside a container in the lane")

	# the ambush: he starts walking once the player is within 11 m
	await _seconds(1.5)
	_check(_enemy.thinking, "the opponent wakes when the player is close")
	_check(_enemy.global_position.distance_to(_yard.enemy_at) > 0.5, "and walks out of the dark towards the player")
	_check(_enemy.global_position.x > Yard.LANE_X - 2.0 and _enemy.global_position.x < Yard.LANE_X + 2.0,
		"he stays in the lane")

	await _steps_and_walls()

	print("%d checks, %d failed" % [_checks, _failures])
	print("TESTS OK" if _failures == 0 else "TESTS FAILED")
	quit(0 if _failures == 0 else 1)


## A low edge is stepped onto, not walked into like a wall: the flat pallet that lies in the lane and a single pallet
## in the open can be crossed, a stack of four (0.58 m) cannot, and the container beside the lane cannot be climbed.
func _steps_and_walls() -> void:
	_enemy.process_mode = Node.PROCESS_MODE_DISABLED  # asleep, and out of the way
	_enemy.global_position = Vector3(-14.0, 0.0, 14.0)
	_yard.place("pallet", Vector3(-6.0, 0.0, 4.0), 0.0)
	for i in 4:
		_yard.place("pallet", Vector3(-9.0, 0.145 * i, 4.0), 0.0)
	await _seconds(0.3)

	_player.teleport(Vector3(Yard.LANE_X - 0.4, 0.0, 1.5), PI)
	await _seconds(0.4)
	var over_lane := await _walk_to(Vector3(Yard.LANE_X - 0.4, 0.0, -3.5))
	_check(over_lane, "the player walks over the flat pallet lying in the lane instead of stopping at it")
	_check(_peak_y > 0.1 and _peak_y < 0.25, "and is lifted by about the height of the pallet while on it (%.2f m)" % _peak_y)
	await _seconds(0.5)
	_check(_player.global_position.y < 0.02 and _player.is_on_floor(), "and stands on the ground again on the far side (%.3f m)" % _player.global_position.y)

	_player.teleport(Vector3(-6.0, 0.0, 6.0), PI)
	await _seconds(0.4)
	var over_open := await _walk_to(Vector3(-6.0, 0.0, 2.0))
	_check(over_open and _peak_y > 0.1, "a single pallet in the open is crossed too (reached it: %s, peak %.2f m)" % [over_open, _peak_y])

	_player.teleport(Vector3(-9.0, 0.0, 6.0), PI)
	await _seconds(0.4)
	var through_stack := await _walk_to(Vector3(-9.0, 0.0, 2.0), 5.0)
	_check(not through_stack and _player.global_position.z > 3.0 and _peak_y < 0.05,
		"a stack of four pallets (0.58 m) is a wall: the player stops at it (z %.2f, peak %.2f m)" % [_player.global_position.z, _peak_y])

	_player.teleport(Vector3(Yard.LANE_X - 0.6, 0.0, -4.0), -PI / 2.0)
	await _seconds(0.4)
	var through_container := await _walk_to(Vector3(Yard.LANE_X - 6.0, 0.0, -4.0), 5.0)
	_check(not through_container and _peak_y < 0.05 and _player.global_position.y < 0.05,
		"the container beside the lane cannot be climbed (x %.2f, peak %.2f m)" % [_player.global_position.x, _peak_y])


## The yard's props come from its scene file (scenes/yard_night.tscn) and stand exactly where the code that used to place them put
## them: same kinds, same colours, same spots, and the same solid shape on each.
func _check_scene() -> void:
	var layout := _yard.get_node_or_null("Layout")
	_check(layout != null, "the night yard's props come from scenes/yard_night.tscn")
	var from_scene := _props_of(_yard)
	_check(from_scene.size() > 100, "the scene holds the yard's props (%d)" % from_scene.size())
	var solid := 0
	for prop in from_scene:
		if prop.has_node("Solid"):
			solid += 1
	_check(solid > 80, "and the props that block the way have their solid shape (%d)" % solid)
	var code := Yard.new("night")
	Yard.from_code = true
	root.add_child(code)
	await physics_frame
	Yard.from_code = false
	var from_code := _props_of(code)
	var same := from_code.size() == from_scene.size()
	var worst := 0.0
	if same:
		var a := _keys(from_scene)
		var b := _keys(from_code)
		for i in a.size():
			if a[i].kind != b[i].kind or a[i].tint != b[i].tint:
				same = false
			worst = maxf(worst, (a[i].at as Vector3).distance_to(b[i].at))
			worst = maxf(worst, absf(a[i].yaw - b[i].yaw) * 0.01)
	_check(same and worst < 0.001, "every prop is where the code put it (%d props, largest difference %.5f)" % [from_code.size(), worst])
	code.free()


func _props_of(yard: Node) -> Array[Prop]:
	var found: Array[Prop] = []
	for node in yard.find_children("*", "Prop", true, false):
		found.append(node as Prop)
	return found


## The props as comparable records, in a fixed order (kind, then spot).
func _keys(props: Array[Prop]) -> Array:
	var keys: Array = []
	for prop in props:
		keys.append({"kind": prop.kind, "tint": prop.tint, "at": prop.global_position, "yaw": prop.global_rotation.y})
	keys.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if x.kind != y.kind:
			return x.kind < y.kind
		if not is_equal_approx(x.at.x, y.at.x):
			return x.at.x < y.at.x
		if not is_equal_approx(x.at.z, y.at.z):
			return x.at.z < y.at.z
		return x.at.y < y.at.y)
	return keys


## How many footsteps are in the recent sound history (the history keeps the last 64 events of any kind).
func _steps_heard() -> int:
	var count := 0
	for event in Sfx.history:
		if event.begins_with("step_"):
			count += 1
	return count


func _camera_is_free() -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, _rig.camera.global_position)
	query.exclude = [_player.get_rid(), _enemy.get_rid()]
	return _rig.get_world_3d().direct_space_state.intersect_shape(query).is_empty()
