class_name Player
extends CharacterBody3D
## The character the player controls: movement with weight, and animation matched to ground speed.

const WALK := 1.45  ## metres per second
const JOG := 3.4
const SPRINT := 5.4
const SPEED_UP := 4.5  ## metres per second, per second
const SLOW_DOWN := 8.0
const MODEL := "res://assets/character/hero.glb"
const MODEL_INFO := "res://assets/character/hero.json"
const GAITS: Array[String] = ["walk", "jog", "sprint"]

var camera: CameraRig
## Set by tests and the preview recorder to drive the character instead of the keyboard.
var command: Dictionary = {}
var accepts_input := true
var heading := PI  ## the way the character faces, radians; PI is north (-Z)
var speed := 0.0
var move_amount := 0.0  ## 0 standing, 1 moving: how much of the movement animation is showing
var anim_speed := 0.0
var animations: AnimationPlayer

var _model: Node3D
var _tree: AnimationTree
var _gait: Dictionary
var _turn := 0.0


func _ready() -> void:
	floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.9
	add_child(collider)
	_gait = JSON.parse_string(FileAccess.get_file_as_string(MODEL_INFO)).animations
	_model = (load(MODEL) as PackedScene).instantiate()
	add_child(_model)
	_model.rotation.y = heading
	_dress()
	_build_animation_tree()


## Moves the character somewhere at once, standing still.
func teleport(to: Vector3, facing: float) -> void:
	global_position = to
	heading = facing
	speed = 0.0
	anim_speed = 0.0
	velocity = Vector3.ZERO
	_model.rotation = Vector3(0.0, heading, 0.0)
	reset_physics_interpolation()


## Hides the body when the camera is pushed so close that it would block the view.
func set_body_hidden(hidden: bool) -> void:
	_model.visible = not hidden


## Gives skin, eyes, hair and cloth the surface behaviour the file format cannot carry.
func _dress() -> void:
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var m := source.duplicate() as BaseMaterial3D
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var label := source.resource_name
			if label.begins_with("hair_"):  # the stubble layers of the cropped haircut
				label = "hair"
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			match label:
				"skin":
					m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					m.roughness = 0.57
					m.metallic = 0.0
					m.metallic_specular = 0.38
					m.subsurf_scatter_enabled = true
					m.subsurf_scatter_strength = 0.16
					m.subsurf_scatter_skin_mode = true
					m.rim_enabled = true
					m.rim = 0.06
				"eyes":
					m.roughness = 0.08
					m.metallic_specular = 0.6
				"hair", "eyebrows", "eyelashes":
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					if source.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
						m.alpha_scissor_threshold = 0.4
					m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
					m.roughness = 0.72
					m.metallic = 0.0
					m.metallic_specular = 0.25
				"clothes", "trousers":
					m.roughness = 0.86
					m.metallic = 0.0
				"shoes":
					m.roughness = 0.58
					m.metallic = 0.0
			part.set_surface_override_material(i, m)


func _build_animation_tree() -> void:
	animations = _model.find_children("*", "AnimationPlayer", true, false)[0]
	var graph := AnimationNodeBlendTree.new()
	var gaits := AnimationNodeBlendSpace1D.new()
	gaits.min_space = 0.0
	gaits.max_space = 10.0
	gaits.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_INDEPENDENT  # keeps the feet in step
	for label in GAITS:
		animations.get_animation(label).loop_mode = Animation.LOOP_LINEAR
		var node := AnimationNodeAnimation.new()
		node.animation = label
		gaits.add_blend_point(node, float(_gait[label].speed), -1, label)
	animations.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	var idle := AnimationNodeAnimation.new()
	idle.animation = "idle"
	graph.add_node("gaits", gaits)
	graph.add_node("pace", AnimationNodeTimeScale.new())
	graph.add_node("idle", idle)
	graph.add_node("move", AnimationNodeBlend2.new())
	graph.connect_node("pace", 0, "gaits")
	graph.connect_node("move", 0, "idle")
	graph.connect_node("move", 1, "pace")
	graph.connect_node("output", 0, "move")
	_tree = AnimationTree.new()
	_tree.tree_root = graph
	_model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animations)
	_tree.active = true


func _physics_process(delta: float) -> void:
	var wanted := command
	if wanted.is_empty() and accepts_input:
		wanted = Controls.read_movement()
	var stick: Vector2 = wanted.get("move", Vector2.ZERO)
	var push := minf(stick.length(), 1.0)
	var goal := 0.0
	var turn := 0.0
	if push > 0.1:
		var view := camera.yaw if camera else 0.0
		var direction := Basis(Vector3.UP, view) * Vector3(stick.x, 0.0, -stick.y)
		goal = JOG
		if wanted.get("sprint", false):
			goal = SPRINT
		elif wanted.get("walk", false) or push < 0.6:
			goal = WALK
		# Turn towards where the player points; quicker when slow, wider arcs at speed.
		var off := wrapf(atan2(direction.x, direction.z) - heading, -PI, PI)
		var limit := lerpf(11.0, 4.0, clampf(speed / SPRINT, 0.0, 1.0))
		turn = clampf(off * 9.0, -limit, limit)
		if absf(turn * delta) > absf(off):
			turn = off / delta
		heading = wrapf(heading + turn * delta, -PI, PI)
		goal *= clampf(1.0 - (absf(off) - 0.6) / 2.2, 0.15, 1.0)
	var before := speed
	speed = move_toward(speed, goal, (SPEED_UP if goal > speed else SLOW_DOWN) * delta)
	var forward := Vector3(sin(heading), 0.0, cos(heading))
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.81 * delta
	move_and_slide()
	var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if is_on_wall():
		speed = minf(speed, real + 0.6)  # a wall takes the momentum away
	_turn = lerpf(_turn, turn, 1.0 - exp(-10.0 * delta))
	_lean(delta, (speed - before) / delta)
	_animate(delta, real)


## Banks into turns and tips slightly with acceleration, as a real body does.
func _lean(delta: float, acceleration: float) -> void:
	var bank := clampf(-_turn * speed * 0.013, -0.16, 0.16)
	var tip := clampf(acceleration * 0.009, -0.07, 0.05)
	var k := 1.0 - exp(-8.0 * delta)
	_model.rotation = Vector3(lerpf(_model.rotation.x, tip, k), heading, lerpf(_model.rotation.z, bank, k))


## Chooses the mix of walk, jog and sprint, and plays it at the rate that keeps the feet planted.
func _animate(delta: float, ground_speed: float) -> void:
	anim_speed = lerpf(anim_speed, ground_speed, 1.0 - exp(-14.0 * delta))
	var natural: Array[float] = []
	var stride: Array[float] = []
	for label in GAITS:
		natural.append(float(_gait[label].speed))
		stride.append(float(_gait[label].speed) * float(_gait[label].seconds))
	var blend := natural[0]
	var step := stride[0]
	if anim_speed > JOG:
		var t := clampf(inverse_lerp(JOG, SPRINT, anim_speed), 0.0, 1.0)
		blend = lerpf(natural[1], natural[2], t)
		step = lerpf(stride[1], stride[2], t)
	elif anim_speed > WALK:
		var t := inverse_lerp(WALK, JOG, anim_speed)
		blend = lerpf(natural[0], natural[1], t)
		step = lerpf(stride[0], stride[1], t)
	move_amount = smoothstep(0.04, 0.8, anim_speed)
	_tree.set("parameters/gaits/blend_position", blend)
	# Each gait is stored one second long, so the rate is simply strides per second.
	_tree.set("parameters/pace/scale", clampf(anim_speed / step, 0.55, 2.1))
	_tree.set("parameters/move/blend_amount", move_amount)
