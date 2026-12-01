class_name CameraRig
extends Node3D
## Over-the-shoulder camera that follows the character and never passes through walls.

const PIVOT_HEIGHT := 1.45
const SHOULDER := 0.55
const DISTANCE := 2.8
const BODY := 0.17  ## radius of the camera's own collision ball
const MOUSE := 0.0023

var target: Player
var camera := Camera3D.new()
var yaw := 0.0  ## 0 looks north (-Z); positive turns left
var pitch := -0.09
var side := 1.0  ## 1 over the right shoulder, -1 over the left
var distance := DISTANCE
var shoulder := SHOULDER
var current := DISTANCE  ## how far back the camera actually is after avoiding walls

var _side := 1.0
var _focus := Vector3.ZERO
var _ball := SphereShape3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = 60.0
	camera.near = 0.06
	camera.far = 700.0
	add_child(camera)
	camera.make_current()
	_ball.radius = BODY
	snap()


## Jumps straight to the target without the usual smoothing.
func snap() -> void:
	_focus = target.global_position + Vector3(0.0, PIVOT_HEIGHT, 0.0)
	_side = side
	current = distance
	_follow(0.0)


func look(turn: float, tilt: float) -> void:
	yaw = wrapf(yaw - turn, -PI, PI)
	pitch = clampf(pitch - tilt, -1.1, 0.7)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative.x * MOUSE, event.relative.y * MOUSE)
	elif event.is_action_pressed("swap_shoulder"):
		side = -side


func _process(delta: float) -> void:
	if target.accepts_input and target.command.is_empty():
		var stick := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
		look(stick.x * absf(stick.x) * 3.2 * delta, stick.y * absf(stick.y) * 2.2 * delta)
	_follow(delta)


func _follow(delta: float) -> void:
	var feet := target.get_global_transform_interpolated().origin
	var goal := feet + Vector3(0.0, PIVOT_HEIGHT, 0.0)
	var quick := 1.0 - exp(-18.0 * delta)
	var calm := 1.0 - exp(-9.0 * delta)
	_focus = Vector3(lerpf(_focus.x, goal.x, quick), lerpf(_focus.y, goal.y, calm), lerpf(_focus.z, goal.z, quick))
	_side = lerpf(_side, side, 1.0 - exp(-8.0 * delta))
	var turn := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var offset := turn.x * shoulder * _side
	var over := _focus + offset * _clear(_focus, offset)
	var back := turn.z * distance
	var allowed := distance * _clear(over, back)
	# Pull in at once when something is in the way; drift back out gently.
	current = allowed if allowed < current else lerpf(current, allowed, 1.0 - exp(-3.5 * delta))
	camera.global_transform = Transform3D(turn, over + turn.z * current)
	var rush := smoothstep(Player.JOG, Player.SPRINT, target.speed)
	camera.fov = lerpf(camera.fov, 60.0 + 9.0 * rush, 1.0 - exp(-5.0 * delta))
	target.set_body_hidden(current < 0.5)


## The fraction of a motion the camera ball can travel before touching something.
func _clear(from: Vector3, motion: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = motion
	query.exclude = [target.get_rid()]
	return get_world_3d().direct_space_state.cast_motion(query)[0]
