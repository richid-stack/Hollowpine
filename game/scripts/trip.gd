class_name Trip
extends Node
## The drive to the job: get in the car, drive across town to the yard, get out and go in. It moves the man in and out
## of the car, holds the driving camera and says on screen what to do next.

const REACH := 3.2  ## how near the car he must be to get in

var player: Player
var rig: CameraRig
var city: City
var fight_hud: CanvasLayer  ## the fight bars, out of the way while he drives
var car: Car
var driving := false
var stage := "drive"  ## "drive", "enter" (arrived, get out and walk in), "search"

var _camera := Camera3D.new()
var _look := 0.0  ## the mouse has turned the driving camera this far from straight behind
var _since_look := 10.0
var _label := Label.new()
var _marker := Label.new()


func _ready() -> void:
	car = Car.new()
	car.position = city.start
	car.rotation.y = PI  # facing north
	get_parent().add_child.call_deferred(car)
	_camera.fov = 68.0
	_camera.far = 900.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	for label: Label in [_label, _marker]:
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		layer.add_child(label)
	_label.position = Vector2(32.0, 28.0)


func get_in() -> void:
	if driving:
		return
	driving = true
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.collision_layer = 0
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	car.set_lamps(true)
	if fight_hud:
		fight_hud.visible = false
	_look = 0.0
	_camera.global_position = car.global_position - car.global_transform.basis.z * 6.5 + Vector3.UP * 2.3
	_camera.make_current()


## Steps out on the driver's side (the other one if something is in the way). False while the car still rolls.
func get_out() -> bool:
	if not driving or car.linear_velocity.length() > 2.0:
		return false
	driving = false
	car.throttle = 0.0
	car.steer = 0.0
	car.handbrake = true
	var side := car.global_transform.basis.x
	var spot := car.global_position + side * 1.7
	var query := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP, spot + Vector3.UP, 1, [car.get_rid()])
	if not car.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		spot = car.global_position - side * 1.7
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.collision_layer = 1
	player.teleport(Vector3(spot.x, 0.16, spot.z), atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z))
	rig.process_mode = Node.PROCESS_MODE_INHERIT
	rig.yaw = wrapf(player.heading + PI, -PI, PI)
	rig.snap()
	rig.camera.make_current()
	if fight_hud:
		fight_hud.visible = true
	return true


func _unhandled_input(event: InputEvent) -> void:
	if driving and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turn_view(event.relative.x * CameraRig.MOUSE)


## Swings the driving camera round the car.
func turn_view(turn: float) -> void:
	_look = wrapf(_look - turn, -PI, PI)
	_since_look = 0.0


func _physics_process(_delta: float) -> void:
	if car == null or not car.is_inside_tree():
		return
	var near := not driving and player.global_position.distance_to(car.global_position) < REACH
	if player.accepts_input and Input.is_action_just_pressed("interact"):
		if driving:
			get_out()
		elif near:
			get_in()
	if driving and player.accepts_input and player.command.is_empty():
		car.throttle = Input.get_axis("move_back", "move_forward")
		car.steer = Input.get_axis("move_right", "move_left")
		car.handbrake = Input.is_action_pressed("dodge")
	var here := car.global_position if driving else player.global_position
	var away := Vector2(here.x - city.destination.x, here.z - city.destination.z).length()
	if stage == "drive" and away < 16.0:
		stage = "enter"
	if stage == "enter" and not driving and player.global_position.z < 22.0 and absf(player.global_position.x) < 20.0:
		stage = "search"
	var line := ""
	match stage:
		"drive": line = "Drive to the container yard at the port  -  %d m" % int(away)
		"enter": line = "Stop, get out and go in through the gate"
		"search": line = "Search the yard"
	if driving:
		line += "\n%d km/h" % int(absf(car.forward_speed()) * 3.6)
		if not TouchControls.wanted():
			line += "    W/S drive and brake, A/D steer, Space handbrake, G get out"
	elif near and not TouchControls.wanted():
		line += "\nG  get in the car"
	_label.text = line


func _process(delta: float) -> void:
	if car == null or not car.is_inside_tree():
		return
	if driving:
		_since_look += delta
		if _since_look > 1.5:
			_look = lerp_angle(_look, 0.0, 1.0 - exp(-2.5 * delta))
		var at := car.get_global_transform_interpolated()
		var back := -at.basis.z
		back.y = 0.0
		back = back.normalized().rotated(Vector3.UP, _look)
		var focus := at.origin + Vector3.UP * 1.5
		var want := focus + back * 6.4 + Vector3.UP * 1.0
		var query := PhysicsRayQueryParameters3D.create(focus, want, 1, [car.get_rid()])
		var hit := car.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			want = focus.lerp(hit.position, 0.9)
		_camera.global_position = _camera.global_position.lerp(want, 1.0 - exp(-9.0 * delta))
		_camera.look_at(focus + at.basis.z * 2.0)
	# a mark on the screen over the place to go, held at the edge when it is out of view
	var camera := get_viewport().get_camera_3d()
	_marker.visible = stage != "search" and camera != null
	if _marker.visible:
		var target := city.destination + Vector3.UP * 3.0
		var size := get_viewport().get_visible_rect().size
		var spot := camera.unproject_position(target)
		if camera.is_position_behind(target):
			spot = Vector2(size.x - spot.x, size.y)
		spot = spot.clamp(Vector2(40.0, 120.0), size - Vector2(90.0, 60.0))
		_marker.position = spot
		_marker.text = "▼ Yard"
