class_name CameraRig
extends Node3D
## Over-the-shoulder camera that follows the character and never passes through walls.

const PIVOT_HEIGHT := 1.45
const SHOULDER := 0.55
const DISTANCE := 2.8
const BODY := 0.17  ## radius of the camera's own collision ball
const MOUSE := 0.0023
## In a fight the camera stands this many radians off the line between the two men (on the side of the shoulder it
## looks over), so the player's own back never hides the opponent.
const COMBAT_ANGLE := 0.5

var target: Fighter
var camera := Camera3D.new()
var yaw := 0.0  ## 0 looks north (-Z); positive turns left
var pitch := -0.09
var side := 1.0  ## 1 over the right shoulder, -1 over the left
var distance := DISTANCE
var shoulder := SHOULDER
var current := DISTANCE  ## how far back the camera actually is after avoiding walls
var opponent: Fighter  ## when set and close, the camera frames both fighters
var combat := 0.0  ## 0 exploring, 1 in a fight: closer, with the opponent kept in view

var _side := 1.0
var _focus := Vector3.ZERO
var _ball := SphereShape3D.new()
var _since_look := 10.0
var _clock := 0.0
var _shake := 0.0  ## metres of shake, dying away
var _fov_kick := 0.0  ## degrees of zoom punch, dying away
var _fov := 60.0
var _recoil_pitch := 0.0  ## radians the view has climbed from a shot and is settling back from
var _recoil_yaw := 0.0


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
	if is_instance_valid(opponent) and combat > 0.35:
		yaw = _fight_yaw(target.global_position, opponent.global_position)
	_follow(0.0)


func look(turn: float, tilt: float) -> void:
	if absf(turn) + absf(tilt) > 0.0006:
		_since_look = 0.0
	yaw = wrapf(yaw - turn, -PI, PI)
	pitch = clampf(pitch - tilt, -1.1, 0.7)


## A blow lands somewhere in view: the picture shakes and punches in for a moment. `strength` is about 1 for a
## jab and 3 for a hard hit.
func kick(strength: float) -> void:
	_shake = maxf(_shake, minf(strength, 4.0) * 0.012)
	_fov_kick = maxf(_fov_kick, minf(strength, 4.0) * 1.1)


## A shot kicks the view up and a little sideways. Half of the climb stays (the player pulls the aim back down, as with
## a real pistol); the other half is a quick kick that settles by itself.
func recoil(pitch_degrees: float, yaw_degrees: float) -> void:
	var p := deg_to_rad(pitch_degrees)
	var y := deg_to_rad(yaw_degrees)
	pitch = clampf(pitch + p * 0.5, -1.1, 0.7)
	yaw = wrapf(yaw - y * 0.5, -PI, PI)
	_recoil_pitch += p * 0.5
	_recoil_yaw -= y * 0.5
	kick(0.45)


## The way the camera looks, as a unit vector in the world.
func view_direction() -> Vector3:
	return -camera.global_transform.basis.z


## The spot in the middle of the picture: the first wall or body the view runs into (or a far point in open air).
## This is where a gun aimed from this camera sends its rounds.
func aim_point() -> Vector3:
	var origin := camera.global_position
	var dir := view_direction()
	var found := Ballistics.trace(get_world_3d().direct_space_state, origin, dir, 160.0, [target])
	return found.point


func _aim_strength() -> float:
	return target.gun.aim_amount if target.gun != null and target.gun.in_hand() else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var slow := lerpf(1.0, 0.65, _aim_strength())  # a steadier, slower hand when aiming
		look(event.relative.x * MOUSE * slow, event.relative.y * MOUSE * slow)
	elif event.is_action_pressed("swap_shoulder"):
		side = -side


func _process(delta: float) -> void:
	if target.accepts_input and target.command.is_empty():
		var stick := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
		look(stick.x * absf(stick.x) * 3.2 * delta, stick.y * absf(stick.y) * 2.2 * delta)
	_follow(delta)


func _follow(delta: float) -> void:
	_clock += delta
	_since_look += delta
	var feet := target.get_global_transform_interpolated().origin
	var foe := feet
	var gap := 99.0
	if is_instance_valid(opponent):
		foe = opponent.get_global_transform_interpolated().origin
		gap = Vector2(foe.x - feet.x, foe.z - feet.z).length()
	combat = lerpf(combat, smoothstep(10.0, 5.0, gap), 1.0 - exp(-3.0 * delta)) if delta > 0.0 else combat
	var armed := target.gun != null and target.gun.in_hand()
	var aim := _aim_strength()
	if delta > 0.0 and combat > 0.35 and _since_look > 0.8 and not armed:
		# Ease the view round towards the opponent unless the player is steering it.
		yaw = wrapf(lerp_angle(yaw, _fight_yaw(feet, foe), 1.0 - exp(-1.5 * combat * delta)), -PI, PI)
	var goal := feet + Vector3(0.0, PIVOT_HEIGHT, 0.0)
	goal += Vector3(foe.x - feet.x, 0.0, foe.z - feet.z) * 0.26 * combat * (0.0 if armed else 1.0)
	var quick := 1.0 - exp(-18.0 * delta)
	var calm := 1.0 - exp(-9.0 * delta)
	_focus = Vector3(lerpf(_focus.x, goal.x, quick), lerpf(_focus.y, goal.y, calm), lerpf(_focus.z, goal.z, quick))
	_side = lerpf(_side, side, 1.0 - exp(-8.0 * delta))
	_recoil_pitch *= exp(-7.0 * delta)
	_recoil_yaw *= exp(-7.0 * delta)
	var turn := Basis.from_euler(Vector3(pitch + _recoil_pitch, yaw + _recoil_yaw, 0.0))
	var offset := turn.x * lerpf(shoulder, shoulder * 1.2, combat) * _side * (1.0 + 0.22 * aim)
	var over := _focus + offset * _clear(_focus, offset)
	var wanted := lerpf(distance, minf(distance, 2.35), combat)
	wanted = lerpf(wanted, 1.85, aim)  # aiming brings the camera in close behind the shoulder
	var back := turn.z * wanted
	var allowed := wanted * _clear(over, back)
	# Pull in at once when something is in the way; drift back out gently.
	current = allowed if allowed < current else lerpf(current, allowed, 1.0 - exp(-3.5 * delta))
	var place := Transform3D(turn, over + turn.z * current)
	if _shake > 0.0005:
		var wobble := Vector3(sin(_clock * 71.0), sin(_clock * 93.0 + 1.3), sin(_clock * 57.0 + 2.1)) * _shake
		place.origin += turn * wobble
		place.basis = place.basis * Basis.from_euler(Vector3(0.0, 0.0, wobble.x * 0.35))
	_shake = _shake * exp(-9.0 * delta)
	_fov_kick = _fov_kick * exp(-10.0 * delta)
	camera.global_transform = place
	var rush := smoothstep(Fighter.JOG, Fighter.SPRINT, target.speed)
	_fov = lerpf(_fov, lerpf(60.0 + 9.0 * rush, 46.0, aim), 1.0 - exp(-7.0 * delta))
	camera.fov = _fov - _fov_kick
	target.set_body_hidden(current < 0.5)


## The view direction that puts the camera behind the player and a little to the side of the line to the opponent.
func _fight_yaw(feet: Vector3, foe: Vector3) -> float:
	return atan2(feet.x - foe.x, feet.z - foe.z) + COMBAT_ANGLE * side


## The fraction of a motion the camera ball can travel before touching something.
func _clear(from: Vector3, motion: Vector3) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = motion
	query.exclude = [target.get_rid()]
	if is_instance_valid(opponent):
		query.exclude.append(opponent.get_rid())
	return get_world_3d().direct_space_state.cast_motion(query)[0]
