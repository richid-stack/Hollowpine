class_name Fighter
extends CharacterBody3D
## A person who can walk, run, guard, strike and be struck. The player and every enemy are fighters; they differ
## only in where their decisions come from (see Player and Enemy).
##
## How a fight works, in plain words:
## * A strike is a piece of real motion capture. Its hand or foot is only dangerous for a fraction of a second,
##   the "hit window", and only if it actually reaches the other person's body at that moment.
## * A person who is guarding takes a fraction of the damage and loses stamina instead. A guard raised just
##   before the blow lands is a parry: the attacker is thrown off balance.
## * Blows make the body answer: a freeze of a few hundredths of a second, a push, a flinch in the head and spine.
## * Health is small. A few clean hits end a fight, for the player and the enemy alike.

signal struck(victim: Fighter, attacker: Fighter, hit: Dictionary)
signal blocked(victim: Fighter, attacker: Fighter, hit: Dictionary)
signal swung(attacker: Fighter, move: String)
signal fell(fighter: Fighter)
signal stepped(fighter: Fighter, speed: float)  ## a foot came down while moving

enum Mode { FREE, ACTION, REACT, DOWN }

const WALK := 1.45  ## metres per second
const JOG := 3.4
const SPRINT := 5.4
const SPEED_UP := 4.5  ## metres per second, per second
const SLOW_DOWN := 8.0
const MODEL := "res://assets/character/hero.glb"
const MODEL_INFO := "res://assets/character/hero.json"
var model_path := MODEL  ## the player may be another character (Heroes); set before entering the tree
const GAITS: Array[String] = ["walk", "jog", "sprint"]
const LOWER_BODY := ["Hips", "UpLeg", "Leg", "Foot", "ToeBase"]
## The recorded pistol clips (cut onto the character by tools/character/ual_clips.py). With all of them present the
## arms hold the gun from real motion; without them AimPose works the pose out by calculation, as it always did.
const GUN_CLIPS := ["pistol_idle", "pistol_aim", "pistol_aim_up", "pistol_aim_down", "pistol_shoot", "pistol_reload"]
## How steeply the recorded aim-up and aim-down clips point the barrel (degrees from level, measured on the character).
const GUN_CLIP_PITCH := 80.0
const MOVE_GRAPH := "parameters/machine/move/"
const FLOOR_FRICTION := 5.0

## What each strike does. The recorded motion decides how it looks; these numbers decide what it costs and does.
## speed: playback rate (the recordings are slow shadow-boxing); push: metres the victim is shoved;
## stun: seconds the victim cannot act; chain: the strike that follows when attack is pressed again.
const MOVES := {
	"jab": {"damage": 6.0, "stamina": 6.0, "speed": 1.5, "push": 0.3, "stun": 0.24, "chain": "cross", "label": "light", "range": 1.05},
	"cross": {"damage": 10.0, "stamina": 9.0, "speed": 1.3, "push": 0.5, "stun": 0.34, "chain": "straight", "label": "light", "range": 1.05},
	"straight": {"damage": 12.0, "stamina": 11.0, "speed": 1.45, "push": 0.65, "stun": 0.46, "chain": "", "label": "heavy", "range": 1.0},
	"heavy": {"damage": 19.0, "stamina": 18.0, "speed": 1.3, "push": 1.1, "stun": 0.75, "chain": "", "label": "heavy", "range": 0.9, "radius": 0.62},
	"kick": {"damage": 15.0, "stamina": 14.0, "speed": 1.15, "push": 1.5, "stun": 0.75, "chain": "", "label": "heavy", "range": 1.2, "radius": 0.55},
}
## "range" is the distance between the two men at which the move lands comfortably; from further away than that the
## fighter steps in a little as he throws it (up to LUNGE metres), as the fighters in every good brawler do.
## "radius" overrides HIT_RADIUS for wide swings.
const LUNGE := 0.45
## Too close for a move to land with the arm in front of him, a fighter steps back as he throws it (up to this many metres),
## the way a boxer slips out to get his punching distance, so the fist stops at the body instead of going into it.
const RETREAT := 0.5
## A button pressed during another move or a stagger is remembered this long (seconds).
const QUEUE_TIME := 0.6
## When a move says how far its fist or foot gets from where the fighter started ("reach_world"), the comfortable gap is
## that plus this: the hand ends up this far from the middle of the body it hits. The hand's bone sits a hand's length
## behind the knuckles and a chest is about 0.18 m deep on each side of its middle, so 0.22 puts the knuckles on the chest.
## (0.35 left the fist a hand's width short of the body; the owner saw it in the first fight video.)
const RANGE_MARGIN := 0.22
## How fast a recorded flinch (a hit reaction) is played; the strongest part of one is in its first half second.
const FLINCH_RATE := 1.25
## How near a fist or foot must get to the middle of a body to hit it: the body's own radius, the thickness of the
## limb, and a little for the loose, human way the recorded motion aims.
const HIT_RADIUS := 0.5
## A fist or foot is still travelling when its recorded hit window closes, so the check stays open this much longer (seconds).
## Whatever is within reach of it then is hit; nothing is hit that the fist never gets near.
const HIT_GRACE := 0.16
## Within this many metres of an opponent the hands are kept in fists.
const FIST_RANGE := 3.5
const HEAD_HEIGHT := 1.42
const BODY_HEIGHT := 0.8
const CHAIN_WINDOW := 0.35  ## seconds after a strike in which the next one continues the combination

## Every fighter in the scene, so that a bullet can find the bodies it passes through (see Ballistics).
static var roster: Array[Fighter] = []

## The part of the body a bullet hit, as the melee code names it ("head", "body", "legs", "arms").
const ZONE_REGION := {"head": "head", "neck": "head", "chest": "body", "abdomen": "body", "pelvis": "body",
	"arm": "arms", "leg": "legs"}
## The parts of a body that a bullet can hit, as capsules along the skeleton: zone, first bone, second bone, radius.
const BODY_PARTS := [
	["neck", "Neck", "Head", 0.055],
	["chest", "Spine1", "Spine2", 0.19],
	["abdomen", "Hips", "Spine1", 0.165],
	["arm", "LeftArm", "LeftForeArm", 0.05], ["arm", "LeftForeArm", "LeftHand", 0.042],
	["arm", "RightArm", "RightForeArm", 0.05], ["arm", "RightForeArm", "RightHand", 0.042],
	["leg", "LeftUpLeg", "LeftLeg", 0.095], ["leg", "LeftLeg", "LeftFoot", 0.06], ["leg", "LeftFoot", "LeftToeBase", 0.05],
	["leg", "RightUpLeg", "RightLeg", 0.095], ["leg", "RightLeg", "RightFoot", 0.06], ["leg", "RightFoot", "RightToeBase", 0.05],
]

var camera: CameraRig
## The firearm this man carries, if any (see equip_gun), and what he wears and carries besides.
var gun: Firearm
var gear := Gear.new()
## Set by tests and the preview recorder to drive the character instead of the keyboard.
var command: Dictionary = {}
var accepts_input := true
var heading := PI  ## the way the character faces, radians; PI is north (-Z)
var speed := 0.0
var move_amount := 0.0  ## 0 standing, 1 moving: how much of the movement animation is showing
var anim_speed := 0.0
var animations: AnimationPlayer
var target: Fighter  ## the person this one is fighting

var mode := Mode.FREE
var health := 100.0
var max_health := 100.0
var stamina := 100.0
var max_stamina := 100.0
var guard_amount := 0.0  ## 0 hands down, 1 full guard
var gun_layer := 0.0  ## 0 to 1: how much the recorded pistol hold is in charge of the arms (0 when the gun is low or away)
var gun_pitch := 0.0  ## where the aim sits between the recorded aim-down clip (-1), the level hold (0) and aim-up (+1)
var gun_clips := false  ## the character has the recorded pistol clips and the animation tree has a layer for them
var guarding := false
var guard_time := 0.0  ## seconds since the guard went up
var exhausted := 0.0  ## seconds left in which the fighter cannot guard or strike
var damage_taken_scale := 1.0
var action := ""  ## the strike or reaction being played
var action_time := 0.0
var combo := ""  ## the strike that comes next if attack is pressed in time
var last_hit: Dictionary = {}

var _model: Node3D
var _skeleton: Skeleton3D
var _planted: Array[bool] = [true, true]  ## left and right foot: flat on the ground (so the next one down is a step)
var _collider: CollisionShape3D
var _tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _gait: Dictionary
var _moves: Dictionary
var _rate := 1.0  ## playback rate of the strike being thrown
var closest_approach := 9.0  ## how near the last strike's fist or foot got to the middle of the opponent, in metres (for tests)
var _closest := 9.0
var _stance_turn := 0.0  ## degrees the guard stance is turned from facing the opponent (from the recorded guard)
var _flinches := 0  ## how many recorded flinches have been played, so that the variants take turns
var _aim := 0.0  ## radians to the left of the body's forward that the striking limb points at full stretch
var _turn := 0.0
var _origin := Vector3.ZERO  ## where the current strike started
var _heading0 := 0.0
var _hit_done := false
var _hit_at := 0.0  ## when in the move the blow landed
var _lunge := 0.0  ## the extra step forward this strike takes towards a man a little out of range
var _queued := ""  ## strike requested while another is playing, kept for a moment
var _queued_age := 0.0
var _stun := 0.0
var _push := Vector3.ZERO  ## a shove that carries the body along, metres per second, dying away on its own
var _move_dir := Vector3.ZERO  ## the way the body travels; differs from the way it faces while guarding
var _backwards := false
var _leg_turn: LegTurn
var _before_speed := 0.0
var _since_action := 10.0
var _reaction: Reaction
var _fists: FistPose
var _dodge_time := 0.0
var _since_hurt := 10.0
var _aim_at: Variant = null  ## a world point given by a test, the recorder or the enemy's brain; null means "where the camera looks"
var _aim_pose: AimPose
var _grip: Grip  ## how the hands lie on the gun in hand (null without a worked-out grip)
var _torch: Torch
var _worn: Array[Node3D] = []  ## the visible parts of the gear (see GearModel)
var _bones := {}  ## bone name -> index, looked up once
static var _freeze_serial := 0
## True while game/tools/bake_scenes.gd writes the character scene files: only what belongs in the file is built.
static var baking := false


func _ready() -> void:
	roster.append(self)
	floor_snap_length = 0.3
	# The body is a scene (scenes/fighter.tscn, with Player and Enemy built on it). Whatever the scene does not have,
	# for instance a bare Fighter made in code by a test, is made here, so both ways give the same man.
	_collider = get_node_or_null("Collider") as CollisionShape3D
	if _collider == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.3
		capsule.height = 1.8
		_collider = CollisionShape3D.new()
		_collider.name = "Collider"
		_collider.shape = capsule
		_collider.position.y = 0.9
		add_child(_collider)
	_move_dir = Vector3(sin(heading), 0.0, cos(heading))
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(model_path.get_basename() + ".json" if model_path != MODEL else MODEL_INFO))
	_gait = info.animations
	_moves = info.get("combat", {})
	_stance_turn = float(_moves.get("guard", {}).get("aim", 0.0))
	_model = get_node_or_null("Model") as Node3D
	if _model != null and model_path != MODEL:  # the scene holds the built-in man; another was chosen
		remove_child(_model)
		_model.free()
		_model = null
	if _model == null:
		_model = (load(model_path) as PackedScene).instantiate()
		_model.name = "Model"
		add_child(_model)
	_model.rotation.y = heading
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	if not baking:
		_dress()
		Heroes.shade(_model, model_path)
	_reaction = _modifier("Reaction", Reaction) as Reaction
	_fists = _modifier("FistPose", FistPose) as FistPose
	_aim_pose = _modifier("AimPose", AimPose) as AimPose  # last, so it has the final say over arms and spine
	_aim_pose.fighter = self
	_leg_turn = _modifier("LegTurn", LegTurn) as LegTurn
	_skeleton.move_child(_leg_turn, _reaction.get_index())  # before the others: they work on the turned body
	_build_animation_tree()
	if baking:
		set_physics_process(false)  # the scene is only being written down, not played
		return
	gear.changed.connect(_wear_gear)
	_wear_gear()


## The modifier of this name on the skeleton: the one the scene has, or else a new one added after the others.
func _modifier(label: String, kind: GDScript) -> SkeletonModifier3D:
	var found := _skeleton.get_node_or_null(label) as SkeletonModifier3D
	if found == null:
		found = kind.new()
		found.name = label
		_skeleton.add_child(found)
	return found


func _exit_tree() -> void:
	roster.erase(self)


## Shows what the man is wearing: armour, helmet, belt and holster on the body, and the torch (a light on the pistol's rail
## while he has the gun out, in the hand otherwise).
func _wear_gear() -> void:
	for node: Node3D in _worn:
		if is_instance_valid(node):
			node.queue_free()
	_worn = GearModel.build(_skeleton, gear)
	if gear.has("torch") and _torch == null:
		_torch = Torch.new()
		_skeleton.add_child(_torch)
	elif not gear.has("torch") and _torch != null:
		_torch.queue_free()
		_torch = null
	if _torch != null and gun != null:
		_torch.lens = gun.mount_light()


func torch() -> Torch:
	return _torch


## Puts a firearm in this man's holster (it starts holstered, with a full magazine and the gun's own spare rounds).
func equip_gun(weapon: String) -> Firearm:
	if gun != null:
		gun.queue_free()
	gun = Firearm.new()
	gun.weapon_name = weapon
	gun.shooter = self
	_skeleton.add_child(gun)  # in the skeleton's space, so the gun is placed with the same numbers as the bones
	gun.reload_started.connect(_on_reload_started)
	gun.state_changed.connect(_on_gun_state)
	if _torch != null:
		_torch.lens = gun.mount_light()
	_grip = Grip.load_for(weapon, model_path)
	_aim_pose.set_grip(_grip)
	return gun


## A shot pushes the man who fired it back a little (the spine answers, as it does to a blow).
func kick_back(strength: float) -> void:
	_reaction.hit("chest", Vector3(0.0, 0.0, -1.0), strength)


## The skeleton, for the parts that pose the body (the gun and the arms).
func skeleton() -> Skeleton3D:
	return _skeleton


## A bone's index in the skeleton, looked up once.
func bone(name: String) -> int:
	if not _bones.has(name):
		_bones[name] = _skeleton.find_bone(name)
	return _bones[name]


## Where a bone is in the world right now.
func bone_point(name: String) -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone(name)).origin


## The capsules a bullet can hit, in the world, as they are this moment: {"zone", "a", "b", "r"}.
func body_volumes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var head := bone_point("Head")
	var up := (head - bone_point("Neck")).normalized()
	out.append({"zone": "head", "a": head + up * 0.025, "b": head + up * 0.125, "r": 0.09})
	for part: Array in BODY_PARTS:
		out.append({"zone": part[0], "a": bone_point(part[1]), "b": bone_point(part[2]), "r": part[3]})
	var hips := bone_point("Hips")
	out.append({"zone": "pelvis", "a": hips + Vector3(0.0, -0.07, 0.0), "b": hips + Vector3(0.0, -0.07, 0.0), "r": 0.15})
	return out


## Where a ray meets this body: {"distance", "point", "normal", "zone", "height_fraction"}, or {} if it passes by or
## the body is further away than `reach`.
func trace_body(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	if _skeleton == null or not is_inside_tree():
		return {}
	var best := {}
	var nearest := reach
	for volume: Dictionary in body_volumes():
		var t := Ballistics.ray_capsule(from, dir, volume.a, volume.b, volume.r)
		if t < 0.0 or t > nearest:
			continue
		nearest = t
		var point := from + dir * t
		var axis: Vector3 = volume.b - volume.a
		var along := 0.0
		if axis.length_squared() > 0.000001:
			along = clampf((point - volume.a).dot(axis) / axis.length_squared(), 0.0, 1.0)
		var closest: Vector3 = (volume.a as Vector3).lerp(volume.b, along)
		var span: float = axis.length() + 2.0 * float(volume.r)
		var height := clampf(((point - volume.a).dot(axis.normalized() if axis.length() > 0.0 else Vector3.UP) + float(volume.r)) / span, 0.0, 1.0)
		best = {"distance": t, "point": point, "normal": (point - closest).normalized(), "zone": volume.zone, "height_fraction": height}
	return best


## The world point this man is aiming at: one given to him (tests, the recorder, an enemy's brain), or else the spot in
## the middle of the camera's picture, or else straight ahead.
func aim_point() -> Vector3:
	if _aim_at != null:
		return _aim_at
	if camera != null:
		return camera.aim_point()
	return bone_point("Head") + Vector3(sin(heading), 0.0, cos(heading)) * 30.0


## The unit vector from the middle of the shoulders to the aim point.
func aim_direction() -> Vector3:
	var shoulders := (bone_point("LeftArm") + bone_point("RightArm")) * 0.5
	var way := aim_point() - shoulders
	if way.length() < 1.0:  # a wall an arm's length away: the camera's own direction is the steadier guide
		return camera.view_direction() if camera != null else Vector3(sin(heading), 0.0, cos(heading))
	return way.normalized()


## Moves the character somewhere at once, standing still.
func teleport(to: Vector3, facing: float) -> void:
	global_position = to
	heading = facing
	speed = 0.0
	anim_speed = 0.0
	velocity = Vector3.ZERO
	_push = Vector3.ZERO
	_move_dir = Vector3(sin(heading), 0.0, cos(heading))
	_model.rotation = Vector3(0.0, heading, 0.0)
	reset_physics_interpolation()


## Puts a fighter back on its feet with full health and stamina, as at the start of a fight.
func recover_fully() -> void:
	health = max_health
	stamina = max_stamina
	exhausted = 0.0
	mode = Mode.FREE
	action = ""
	_queued = ""
	combo = ""
	_stun = 0.0
	_push = Vector3.ZERO
	_dodge_time = 0.0
	guard_amount = 0.0
	collision_layer = 1
	if gun != null:
		gun.refill()
	for item: String in gear.items.keys():
		gear.equip(item)  # fresh armour
	_enter("move")


## Hides the body when the camera is pushed so close that it would block the view.
func set_body_hidden(hidden: bool) -> void:
	_model.visible = not hidden


## True while a strike has been asked for and is waiting its turn.
func has_queued() -> bool:
	return not _queued.is_empty()


func is_alive() -> bool:
	return health > 0.0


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


# ------------------------------------------------------------------------------------------ animation tree
## Walking and standing, with a boxer's guard that can be raised over the top; every strike and fall is a state
## that the machine can switch to, with a short blend so nothing snaps.
func _build_animation_tree() -> void:
	animations = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_tree = _model.get_node_or_null("AnimationTree") as AnimationTree
	if _tree == null:
		_tree = AnimationTree.new()
		_tree.name = "AnimationTree"
		_model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animations)
	if baking:
		return  # the strikes in the tree come from the character's data file (hero.json), so the tree is made when it starts
	var machine := AnimationNodeStateMachine.new()
	machine.add_node("move", _movement_graph(), Vector2(0, 0))
	for label: String in _moves:
		if label == "guard":
			continue
		var clip: Animation = animations.get_animation(label)
		clip.loop_mode = Animation.LOOP_NONE
		var graph := AnimationNodeBlendTree.new()
		var play := AnimationNodeAnimation.new()
		play.animation = label
		graph.add_node("clip", play)
		graph.add_node("scale", AnimationNodeTimeScale.new())
		graph.connect_node("scale", 0, "clip")
		graph.connect_node("output", 0, "scale")
		machine.add_node(label, graph, Vector2(240, 80 * machine.get_node_list().size()))
	var start := AnimationNodeStateMachineTransition.new()
	start.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	machine.add_transition("Start", "move", start)
	var names: Array[StringName] = []
	for n in machine.get_node_list():
		if n != &"Start" and n != &"End":
			names.append(n)
	for a in names:
		for b in names:
			if a == b:
				continue
			var t := AnimationNodeStateMachineTransition.new()
			t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			t.xfade_time = 0.2 if b == &"move" else 0.07
			machine.add_transition(a, b, t)
	var root := AnimationNodeBlendTree.new()
	root.add_node("machine", machine)
	root.add_node("world", AnimationNodeTimeScale.new())
	root.connect_node("world", 0, "machine")
	root.connect_node("output", 0, "world")
	_tree.tree_root = root
	_tree.active = true
	_playback = _tree.get("parameters/machine/playback")


func _movement_graph() -> AnimationNodeBlendTree:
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
	var tail := "move"  # the node the layers are stacked on; the last one is the graph's output
	# the guard: hands, arms, shoulders and spine from the boxing stance over the walk (upper), and the whole
	# stance when standing still (full)
	if animations.has_animation("guard"):
		animations.get_animation("guard").loop_mode = Animation.LOOP_LINEAR
		# one blend node's output cannot feed two inputs, so the stance is played by two nodes
		var guard := AnimationNodeAnimation.new()
		guard.animation = "guard"
		var guard_again := AnimationNodeAnimation.new()
		guard_again.animation = "guard"
		var upper := AnimationNodeBlend2.new()
		_filter_upper_body(upper)
		var full := AnimationNodeBlend2.new()
		graph.add_node("guard", guard)
		graph.add_node("guard_again", guard_again)
		graph.add_node("upper", upper)
		graph.add_node("stance", full)
		graph.connect_node("upper", 0, "move")
		graph.connect_node("upper", 1, "guard")
		graph.connect_node("stance", 0, "upper")
		graph.connect_node("stance", 1, "guard_again")
		tail = "stance"
	# the gun: the recorded pistol hold over whatever the body is doing (see _add_gun_layer)
	gun_clips = GUN_CLIPS.all(func(label: String) -> bool: return animations.has_animation(label))
	if gun_clips:
		tail = _add_gun_layer(graph, tail)
	graph.connect_node("output", 0, tail)
	return graph


## Makes a blend or one-shot node touch only the upper body (spine, arms, hands, neck, head), leaving hips and legs to
## whatever is underneath. The tracks to list are taken from the walk, which has one for every bone.
func _filter_upper_body(node: AnimationNode) -> void:
	node.filter_enabled = true
	var tracks: Animation = animations.get_animation("walk")
	for i in tracks.get_track_count():
		var path := tracks.track_get_path(i)
		var bone := String(path.get_concatenated_subnames())
		var lower := false
		for part in LOWER_BODY:
			if bone == part or bone.ends_with(part):
				lower = true
		if not lower:
			node.set_filter_path(path, true)


## The recorded pistol hold, in layers over `base` (the walk, jog or boxing stance):
##   hold_up    the upper body only, so he can walk with the gun up (weight = gun_layer)
##   hold_full  the whole body, for when he stands still: the pistol stance with its own feet (weight = gun_layer * not moving)
##   reload_shot  the reload clip over the upper body, slowed or quickened to last as long as the reload does
## The hold itself is a line from "aim down" (-1) through "level" (0) to "aim up" (+1); the fighter sets where on it.
## A recorded shot clip exists too, but it would drag the aim back to level at every shot, so the kick of a shot is
## put on the arms by AimPose instead.
func _add_gun_layer(graph: AnimationNodeBlendTree, base: String) -> String:
	for label: String in ["pistol_idle", "pistol_aim", "pistol_aim_up", "pistol_aim_down"]:
		animations.get_animation(label).loop_mode = Animation.LOOP_LINEAR
	animations.get_animation("pistol_reload").loop_mode = Animation.LOOP_NONE
	# one node's output cannot feed two inputs, so the hold is made twice
	for label: String in ["hold_up", "hold_full"]:
		var line := AnimationNodeBlendSpace1D.new()
		line.min_space = -1.0
		line.max_space = 1.0
		line.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_INDEPENDENT
		for entry: Array in [["pistol_aim_down", -1.0], ["pistol_idle", 0.0], ["pistol_aim_up", 1.0]]:
			var clip := AnimationNodeAnimation.new()
			clip.animation = entry[0]
			line.add_blend_point(clip, float(entry[1]), -1, entry[0])
		graph.add_node(label, line)
	var over := AnimationNodeBlend2.new()
	_filter_upper_body(over)
	graph.add_node("gun_upper", over)
	graph.add_node("gun_full", AnimationNodeBlend2.new())
	graph.connect_node("gun_upper", 0, base)
	graph.connect_node("gun_upper", 1, "hold_up")
	graph.connect_node("gun_full", 0, "gun_upper")
	graph.connect_node("gun_full", 1, "hold_full")
	var reload_clip := AnimationNodeAnimation.new()
	reload_clip.animation = "pistol_reload"
	graph.add_node("reload_clip", reload_clip)
	graph.add_node("reload_scale", AnimationNodeTimeScale.new())
	graph.connect_node("reload_scale", 0, "reload_clip")
	var reload := AnimationNodeOneShot.new()
	_filter_upper_body(reload)
	reload.fadein_time = 0.12
	reload.fadeout_time = 0.2
	graph.add_node("reload_shot", reload)
	graph.connect_node("reload_shot", 0, "gun_full")
	graph.connect_node("reload_shot", 1, "reload_scale")
	return "reload_shot"


## Goes to a state of the animation machine, restarting it if it is already the current one.
func _enter(state: String) -> void:
	if String(_playback.get_current_node()) == state:
		_playback.start(state, true)
	else:
		_playback.travel(state)


# ------------------------------------------------------------------------------------------ decisions
## What this fighter wants to do this moment. Player and Enemy replace it.
## Keys: move (Vector2, relative to the camera), dir (Vector3 in the world, wins over move), walk, sprint,
## guard (held), attack (a strike name, once), dodge (once).
## With a gun: draw (once: draws or holsters), guard (held: aims), trigger (held), trigger_pressed (once), reload (once),
## torch (once: light on or off), aim_at (a world point to aim at, instead of where the camera looks).
func _intent() -> Dictionary:
	var wanted := command.duplicate()
	# strikes, dodges and the gun's buttons are single presses: once read they are cleared
	if command.has("attack"):
		command["attack"] = ""
	if command.has("dodge"):
		command["dodge"] = false
	for press: String in ["draw", "reload", "torch", "trigger_pressed"]:
		if command.has(press):
			command[press] = false
	return wanted


## Remembers a requested strike for a moment, so a press during another move or a stagger is not lost.
func _ask(wish: String) -> void:
	_queued = wish
	_queued_age = 0.0


## "light" continues the combination if there is one running, otherwise starts it.
func _resolve(wish: String) -> String:
	if wish == "light":
		return combo if combo != "" else "jab"
	return wish


# ------------------------------------------------------------------------------------------ the main loop
func _physics_process(delta: float) -> void:
	var wanted := _intent()
	_since_action += delta
	_since_hurt += delta
	_queued_age += delta
	if _queued_age > QUEUE_TIME:
		_queued = ""
	_aim_at = wanted.get("aim_at", null)
	if wanted.get("torch", false) and _torch != null:
		_torch.on = not _torch.on
		Sfx.play("torch_click", global_position)
	if gun != null:
		gun.update(delta, wanted)
		if gun.in_hand() and wanted.get("attack", "") in ["light", "heavy"]:
			wanted["attack"] = ""  # with a gun in the hand the left button is the trigger, not a punch
	var wish: String = wanted.get("attack", "")
	if wish != "" and mode != Mode.FREE:
		_ask(wish)
	_stamina(delta)
	match mode:
		Mode.FREE:
			_free(delta, wanted)
		Mode.ACTION:
			_acting(delta)
		Mode.REACT:
			_reacting(delta)
		Mode.DOWN:
			_down(delta)
	# a shove carries the body along whatever it is doing, and dies away by friction
	velocity.x += _push.x
	velocity.z += _push.z
	_push = _push.move_toward(Vector3.ZERO, (3.2 if mode == Mode.DOWN else FLOOR_FRICTION) * delta)
	_step_up(delta)
	velocity.y = 0.0 if (is_on_floor() or _climb_hold > 0.0) else velocity.y - 9.81 * delta
	floor_snap_length = 0.0 if _climb_hold > 0.0 else 0.3
	move_and_slide()
	_finish_move(delta)
	_set_fists()
	_listen_for_steps()


## Hands are fists whenever there is fighting to do: striking, being struck, guarding, or with an opponent close
## by. Otherwise they hang loose, slightly curled.
func _set_fists() -> void:
	var close := is_instance_valid(target) and target.is_alive() \
			and global_position.distance_to(target.global_position) < FIST_RANGE
	var closed := 1.0 if (mode == Mode.ACTION or mode == Mode.REACT or guarding or (close and mode == Mode.FREE)) else 0.0
	_fists.want["Left"] = closed
	_fists.want["Right"] = closed
	if gun != null and gun.in_hand():
		# a hand on a gun is wrapped round it, not clenched; the other hand takes hold when both are needed
		_fists.want["Right"] = 0.8 * gun.ready_amount
		_fists.want["Left"] = maxf(closed * 0.6, 0.8 * _aim_pose.left_hand_on_gun())
	_fists.recorded = gun_layer  # the recorded pistol hold has its own fingers round the grip
	if _grip != null and gun != null:
		# with the gun's grip worked out, the fingers close on the gun itself, none of them inside it
		_fists.grip_bends["Right"] = _grip.right_fingers
		_fists.grip_bends["Left"] = _grip.left_fingers
		_fists.grip_weight["Right"] = gun.ready_amount if gun.in_hand() else 0.0
		_fists.grip_weight["Left"] = _aim_pose.left_hand_held()
	else:
		_fists.grip_weight["Right"] = 0.0
		_fists.grip_weight["Left"] = 0.0


## How much heavy kit slows a run: 1 for a man with nothing on, down to 0.93 for one in plates.
func burden() -> float:
	return 1.0 - clampf(gear.weight() * 0.0085, 0.0, 0.1)


## How closed a hand is, 0 to 1 (for tests). `side` is "Left" or "Right".
func fist_closed(side: String) -> float:
	return _fists.closed(side)


func _stamina(delta: float) -> void:
	exhausted = maxf(0.0, exhausted - delta)
	if mode == Mode.FREE and _since_action > 0.9 and not guarding:
		stamina = minf(max_stamina, stamina + 16.0 * delta)
	elif mode == Mode.FREE and _since_action > 0.9:
		stamina = minf(max_stamina, stamina + 5.0 * delta)


func _free(delta: float, wanted: Dictionary) -> void:
	var armed := gun != null and gun.in_hand()
	guarding = wanted.get("guard", false) and exhausted <= 0.0 and not armed  # with a gun, the same button aims
	if guarding:
		guard_time += delta
	else:
		guard_time = 0.0
	guard_amount = move_toward(guard_amount, 1.0 if guarding else 0.0, 7.0 * delta)
	if _since_action > CHAIN_WINDOW:
		combo = ""
	var wish: String = wanted.get("attack", "")
	if wish == "" and not _queued.is_empty():
		wish = _queued
		_queued = ""
	wish = _resolve(wish)
	if wish != "" and _can_strike(wish):
		_begin_strike(wish)
		return
	if wanted.get("dodge", false) and stamina >= 10.0 and exhausted <= 0.0:
		_begin_dodge(wanted)
		return
	var stick: Vector2 = wanted.get("move", Vector2.ZERO)
	var push := minf(stick.length(), 1.0)
	var direction := Vector3.ZERO
	if wanted.has("dir"):
		direction = wanted["dir"]
		push = minf(direction.length(), 1.0)
		direction = direction.normalized() if push > 0.0 else direction
	elif push > 0.1:
		var view := camera.yaw if camera else 0.0
		direction = Basis(Vector3.UP, view) * Vector3(stick.x, 0.0, -stick.y)
	# a man with his gun up (aiming, or just fired) faces where it points and shuffles in any direction
	var gun_up := armed and gun.state == Firearm.State.READY and (gun.aiming or gun.since_shot < 0.8)
	var locked := (guarding and is_instance_valid(target) and target.is_alive()) or gun_up
	var goal := 0.0
	var turn := 0.0
	if locked:
		# in guard a fighter keeps facing the opponent and shuffles in any direction; the body is turned by the stance
		# (hips angled away, fists, shoulders and head on the opponent) as a boxer stands
		var to := target.global_position - global_position if not gun_up else aim_direction()
		var stance := 0.0 if gun_up else deg_to_rad(_stance_turn)
		var quickness := 16.0 if gun_up else 8.0
		var off := wrapf(atan2(to.x, to.z) - stance - heading, -PI, PI)
		turn = clampf(off * quickness, -quickness * 0.9, quickness * 0.9)
		if absf(turn * delta) > absf(off):
			turn = off / delta
		heading = wrapf(heading + turn * delta, -PI, PI)
		if push > 0.1:
			goal = WALK * 0.95 * clampf(push, 0.4, 1.0)
			if gun_up:
				goal = (WALK * 1.1 if gun.aiming else JOG * 0.6) * clampf(push, 0.4, 1.0)
			_move_dir = direction
	elif push > 0.1:
		goal = JOG
		if wanted.get("sprint", false):
			goal = SPRINT
		elif wanted.get("walk", false) or push < 0.6:
			goal = WALK
		if guarding:
			goal = minf(goal, WALK * 1.15)
		if goal > WALK * 1.1:
			goal *= burden()  # heavy armour slows a run, not a walk
		# Turn towards where the player points; quicker when slow, wider arcs at speed.
		var off := wrapf(atan2(direction.x, direction.z) - heading, -PI, PI)
		var limit := lerpf(11.0, 4.0, clampf(speed / SPRINT, 0.0, 1.0))
		turn = clampf(off * 9.0, -limit, limit)
		if absf(turn * delta) > absf(off):
			turn = off / delta
		heading = wrapf(heading + turn * delta, -PI, PI)
		goal *= clampf(1.0 - (absf(off) - 0.6) / 2.2, 0.15, 1.0)
	if not locked:
		_move_dir = Vector3(sin(heading), 0.0, cos(heading))
	_before_speed = speed
	speed = move_toward(speed, goal, (SPEED_UP if goal > speed else SLOW_DOWN) * delta)
	velocity.x = _move_dir.x * speed
	velocity.z = _move_dir.z * speed
	_turn = lerpf(_turn, turn, 1.0 - exp(-10.0 * delta))


func _can_strike(move: String) -> bool:
	if not _moves.has(move) or not MOVES.has(move):
		return false
	return exhausted <= 0.0 and stamina >= 1.0


func _begin_strike(move: String) -> void:
	var spec: Dictionary = MOVES[move]
	var info: Dictionary = _moves[move]
	stamina = maxf(0.0, stamina - float(spec.stamina))
	if stamina <= 0.0:
		exhausted = 1.4  # out of breath: no guard and no strikes for a moment
	mode = Mode.ACTION
	action = move
	action_time = 0.0
	_hit_done = false
	_hit_at = 0.0
	_lunge = 0.0
	_aim = 0.0
	_closest = 9.0
	_queued = ""
	guarding = false
	guard_amount = 0.0
	_origin = global_position
	var yaw_at_hit := deg_to_rad(_yaw_at(info, (info.hit[0] + info.hit[1]) * 0.5))
	_heading0 = heading
	if is_instance_valid(target) and target.is_alive():
		var to := target.global_position - global_position
		if to.length() < 3.2:
			# turn so that the fist or foot, at its furthest, points at the opponent (or, for older data, so that the
			# move's own pivot faces him at the moment of impact)
			_aim = deg_to_rad(float(info.aim)) if info.has("aim") else yaw_at_hit
			_heading0 = wrapf(atan2(to.x, to.z) - _aim, -PI, PI)
			var comfortable := float(info.reach_world) + RANGE_MARGIN if info.has("reach_world") else float(spec.range)
			_lunge = clampf(to.length() - comfortable, -RETREAT if info.has("reach_world") else 0.0, LUNGE)
	heading = _heading0
	speed = 0.0
	anim_speed = 0.0
	_rate = float(info.get("speed", spec.speed))  # a recording may carry its own pace (real-speed Mixamo punches need no speeding up)
	_tree.set("parameters/machine/%s/scale/scale" % move, _rate)
	_enter(move)
	swung.emit(self, move)


func _yaw_at(info: Dictionary, t: float) -> float:
	var yaw: Array = info.yaw
	var f := clampf(t * 30.0, 0.0, float(yaw.size() - 1))
	var i := int(f)
	var j := mini(i + 1, yaw.size() - 1)
	return lerpf(float(yaw[i]), float(yaw[j]), f - i)


func _root_at(info: Dictionary, t: float) -> Vector2:
	var root: Array = info.root
	var f := clampf(t * 30.0, 0.0, float(root.size() - 1))
	var i := int(f)
	var j := mini(i + 1, root.size() - 1)
	var a: Array = root[i]
	var b: Array = root[j]
	return Vector2(lerpf(float(a[0]), float(b[0]), f - i), lerpf(float(a[1]), float(b[1]), f - i))


func _acting(delta: float) -> void:
	var info: Dictionary = _moves[action]
	var spec: Dictionary = MOVES[action]
	action_time += delta * _rate
	var t := action_time
	# The recorded body travel and turn become movement, so feet stay planted and walls still stop the fighter.
	var local := _root_at(info, t)
	var closing := _lunge * smoothstep(0.0, float(info.hit[0]) + 0.15, t)
	local += Vector2(sin(_aim), cos(_aim)) * closing if info.has("aim") else Vector2(0.0, closing)
	var wanted_at := _origin + Basis(Vector3.UP, _heading0) * Vector3(local.x, 0.0, local.y)
	var step := wanted_at - global_position
	velocity.x = step.x / delta
	velocity.z = step.z / delta
	heading = wrapf(_heading0 + deg_to_rad(_yaw_at(info, t)), -PI, PI)
	if is_instance_valid(target):
		var dp := strike_point(info.limb)
		_closest = minf(_closest, Vector2(dp.x - target.global_position.x, dp.z - target.global_position.z).length())
	var hit_from: float = info.hit[0]
	var hit_to: float = info.hit[1]
	if not _hit_done and t >= hit_from and t <= hit_to + HIT_GRACE:
		_try_hit(info, spec)
	var seconds: float = info.seconds
	if t >= seconds * 0.92:
		_end_action()
	elif not _queued.is_empty() and _hit_done and t > _hit_at + 0.1:
		_end_action()  # the next strike cancels the recovery of one that connected


func _end_action() -> void:
	var finished := action
	closest_approach = _closest
	_closest = 9.0
	action = ""
	_since_action = 0.0
	mode = Mode.FREE
	combo = String(MOVES[finished].chain)
	var next := _resolve(_queued)
	_queued = ""
	if next != "" and _can_strike(next):
		_begin_strike(next)
	else:
		_enter("move")


## Where the striking limb is right now, in the world.
func strike_point(limb: String) -> Vector3:
	var bone := _skeleton.find_bone(limb)
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _try_hit(info: Dictionary, spec: Dictionary) -> void:
	if not is_instance_valid(target) or not target.is_alive() or target.mode == Mode.DOWN:
		return
	var point := strike_point(info.limb)
	var feet := target.global_position
	var across := Vector2(point.x - feet.x, point.z - feet.z).length()
	var height := point.y - feet.y
	if across > float(spec.get("radius", HIT_RADIUS)) or height < 0.05 or height > 1.95:
		return
	_hit_done = true
	_hit_at = action_time
	var region := "head" if height > HEAD_HEIGHT else ("body" if height > BODY_HEIGHT else "legs")
	var away := (target.global_position - global_position)
	away.y = 0.0
	away = away.normalized()
	var hit := {"move": action, "damage": spec.damage, "push": spec.push, "stun": spec.stun,
		"region": region, "point": point, "direction": away, "heavy": spec.label == "heavy", "attacker": self}
	target.receive(self, hit)


# ------------------------------------------------------------------------------------------ being hit
## Resolves a blow against this fighter: dodged, guarded, parried, or landed.
func receive(attacker: Fighter, hit: Dictionary) -> void:
	if mode == Mode.DOWN or not is_alive():
		return
	var ranged: bool = hit.get("ranged", false)
	if _dodge_time > 0.0 and not ranged:
		return  # the blow found nobody there (a bullet has already left the barrel, so it does not wait for a dodge)
	var to_attacker := attacker.global_position - global_position
	to_attacker.y = 0.0
	var front := Vector3(sin(heading), 0.0, cos(heading))
	var facing_blow := front.dot(to_attacker.normalized()) > 0.25
	var guarded := not ranged and guard_amount > 0.55 and facing_blow and mode == Mode.FREE and exhausted <= 0.0
	hit = hit.duplicate()
	hit["victim"] = self
	hit["guarded"] = guarded
	hit["parried"] = guarded and guard_time < 0.22
	hit["knockdown"] = false
	last_hit = hit
	_since_hurt = 0.0
	var local_dir: Vector3 = Basis(Vector3.UP, -heading) * hit.direction  # the blow's push, in the body's own directions
	if guarded:
		var cost := float(hit.damage) * (1.4 if hit.heavy else 0.9)  # heavy blows are meant to break a guard
		stamina = maxf(0.0, stamina - cost)
		hit["damage_done"] = float(hit.damage) * 0.08 * damage_taken_scale
		health = maxf(1.0, health - float(hit.damage_done))
		if hit.parried:
			stamina = minf(max_stamina, stamina + 10.0)
			attacker.get_thrown_off(0.8, -hit.direction, 0.7)
			_reaction.hit("chest", local_dir, 0.6)
		else:
			_shove(hit.direction, float(hit.push) * 0.5)
			_reaction.hit("chest", local_dir, 1.4 if hit.heavy else 0.9)
		if stamina <= 0.0:
			exhausted = 2.0  # the guard is broken
			guard_amount = 0.0
		_freeze(0.045 if not hit.heavy else 0.07)
		blocked.emit(self, attacker, hit)
		return
	# a punch is scaled by where it landed here; a bullet already was by the gun (its zone table)
	var scale := 1.0 if ranged else (1.5 if hit.region == "head" else (0.7 if hit.region == "legs" else 1.0))
	var worn := gear.protect(hit, float(hit.damage) * damage_taken_scale * scale)
	hit["armour"] = worn.item  # the piece of armour that took part of the blow ("" for none)
	hit["absorbed"] = worn.absorbed
	hit["damage_done"] = worn.damage
	health = maxf(0.0, health - float(hit.damage_done))
	if gun != null:
		gun.on_hit(float(hit.damage_done))
	if not ranged or hit.region == "head" or health <= 0.0:
		_freeze(0.06 + float(hit.damage) * 0.0035 if not ranged else 0.05)
	var power := 2.0 + float(hit.damage) * 0.2
	if ranged:
		power = 1.6 + float(hit.damage) * 0.12
	_reaction.hit("head" if hit.region == "head" else "chest", local_dir, power)
	if hit.region == "legs":
		_reaction.hit("hips", local_dir, power * 0.8)
	if health <= 0.0 or (hit.heavy and health < 22.0):
		hit["knockdown"] = true
		_knock_down(hit)
	else:
		_stagger(float(hit.stun) * (0.7 if worn.item != "" else 1.0), hit.direction, float(hit.push))
		_flinch(hit)
	struck.emit(self, attacker, hit)


## Interrupts what the fighter was doing and leaves it unable to act for a moment; it is shoved `metres` along `direction`.
func _stagger(seconds: float, direction: Vector3, metres: float) -> void:
	if mode == Mode.ACTION:
		action = ""
	mode = Mode.REACT
	_stun = seconds
	_shove(direction, metres)
	guard_amount = 0.0
	if String(_playback.get_current_node()) != "move":
		_enter("move")


## Plays a recorded reaction to the blow, if the character has any ("hit_head_light_1", "hit_body_heavy_2" and so on):
## one for the part that was hit and how hard, with the variants taking turns so two blows in a row do not look alike.
func _flinch(hit: Dictionary) -> void:
	var prefix := "hit_%s_%s_" % ["head" if hit.region == "head" else "body", "heavy" if hit.heavy else "light"]
	var options: Array[String] = []
	for label: String in _moves:
		if label.begins_with(prefix):
			options.append(label)
	if options.is_empty():
		return
	options.sort()
	var label := options[_flinches % options.size()]
	_flinches += 1
	_tree.set("parameters/machine/%s/scale/scale" % label, FLINCH_RATE)
	_enter(label)


## A shove that carries the body about `metres` before friction stops it.
func _shove(direction: Vector3, metres: float) -> void:
	_push = direction * sqrt(2.0 * FLOOR_FRICTION * maxf(metres, 0.0))


func get_thrown_off(seconds: float, direction: Vector3, metres: float) -> void:
	_stagger(seconds, direction, metres)
	_reaction.hit("chest", Basis(Vector3.UP, -heading) * direction, 2.2)


func _knock_down(hit: Dictionary) -> void:
	mode = Mode.DOWN
	action = "knockdown"
	action_time = 0.0
	_queued = ""
	guarding = false
	# the recorded fall goes straight back from the blow
	heading = atan2(-hit.direction.x, -hit.direction.z)
	_shove(hit.direction, 0.4 + float(hit.damage) * 0.05)
	_enter("knockdown")
	_tree.set("parameters/machine/knockdown/scale/scale", 1.15)
	fell.emit(self)


func _reacting(delta: float) -> void:
	_stun -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	guard_amount = move_toward(guard_amount, 0.0, 4.0 * delta)
	speed = move_toward(speed, 0.0, SLOW_DOWN * delta)
	if _stun <= 0.0:
		mode = Mode.FREE
		_since_action = 0.5
		if String(_playback.get_current_node()).begins_with("hit_"):
			_enter("move")  # the flinch is over: back to standing


func _down(delta: float) -> void:
	action_time += delta * 1.15
	velocity.x = 0.0
	velocity.z = 0.0
	speed = 0.0
	guard_amount = 0.0
	if action_time > 1.2:
		collision_layer = 0  # others walk through a body on the floor


# ------------------------------------------------------------------------------------------ dodging
func _begin_dodge(wanted: Dictionary) -> void:
	stamina -= 10.0
	_since_action = 0.0
	var direction := Vector3(sin(heading), 0.0, cos(heading)) * -1.0  # a step back by default
	if wanted.has("dir") and (wanted["dir"] as Vector3).length() > 0.1:
		direction = (wanted["dir"] as Vector3).normalized()
	else:
		var stick: Vector2 = wanted.get("move", Vector2.ZERO)
		if stick.length() > 0.3:
			var view := camera.yaw if camera else 0.0
			direction = Basis(Vector3.UP, view) * Vector3(stick.x, 0.0, -stick.y)
			direction = direction.normalized()
	_dodge_time = 0.26
	_shove(direction, 1.1)
	mode = Mode.REACT
	_stun = 0.3
	guard_amount = 0.3


# ------------------------------------------------------------------------------------------ feel
## A freeze of a few hundredths of a second: the single biggest part of a punch feeling like it connected.
func _freeze(seconds: float) -> void:
	slow_motion(0.04, seconds)


## Slows the whole game to `scale` for `seconds` of real time. A very short, very strong one is the frozen instant
## of a hit; a longer, gentler one is the slow motion of a knockout. A newer one replaces an older one.
func slow_motion(scale: float, seconds: float) -> void:
	_freeze_serial += 1
	var mine := _freeze_serial
	Engine.time_scale = scale
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func() -> void:
		if mine == _freeze_serial:
			Engine.time_scale = 1.0)


# ------------------------------------------------------------------------------------------ pose and animation
## An ankle is 8 to 11 cm up with the foot flat and rises above 20 cm in a stride (measured on walk, jog and sprint).
## A step is the foot coming back down below 14 cm; the gap between the two heights stops a foot that hovers from
## counting twice.
const STEP_DOWN := 0.14
const STEP_UP := 0.2
const FOOT_BONES: Array[String] = ["LeftFoot", "RightFoot"]


func _listen_for_steps() -> void:
	if mode == Mode.DOWN or _skeleton == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	for i in 2:
		var height := strike_point(FOOT_BONES[i]).y - global_position.y
		if _planted[i]:
			if height > STEP_UP:
				_planted[i] = false
		elif height < STEP_DOWN:
			_planted[i] = true
			if speed > 0.6:
				stepped.emit(self, speed)


const CLIMB_HEIGHT := 0.3  ## the tallest edge a body steps onto without a thought (a pallet, a kerb); anything taller is a wall
const CLIMB_HOLD := 0.8  ## the longest a body is carried over a step before gravity takes it again, seconds

var _climb_hold := 0.0  ## while above zero the body is carried over a step: no gravity until it stands on the top


## A capsule stops dead at anything taller than its rounded foot, a flat pallet included. When a low edge is in the way
## and its top is flat and has headroom, the body is lifted onto it, so that it walks over it the way a person does.
func _step_up(delta: float) -> void:
	if _climb_hold > 0.0:
		_climb_hold -= delta
		var landed := KinematicCollision3D.new()
		if test_move(global_transform, Vector3(0.0, -0.03, 0.0), landed) and landed.get_normal().y > 0.9:
			_climb_hold = 0.0  # standing flat on the top
	if not is_on_floor() or mode == Mode.DOWN:
		return
	var reach := Vector3(velocity.x, 0.0, velocity.z) * delta
	if reach.length() < 0.004 or not test_move(global_transform, reach):
		return
	var dir := reach.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var space := get_world_3d().direct_space_state
	var top := -1.0
	for lateral: float in [-0.2, 0.0, 0.2]:
		var at := global_position + dir * 0.38 + side * lateral
		var query := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, CLIMB_HEIGHT + 0.6, 0.0), at - Vector3(0.0, 0.05, 0.0))
		query.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty() and float(hit.normal.y) > 0.9:
			top = maxf(top, float(hit.position.y) - global_position.y)
	if top < 0.03 or top > CLIMB_HEIGHT:
		return  # level ground or a wall, not a step
	var lift := Vector3(0.0, top + 0.005, 0.0)
	if test_move(global_transform, lift) or test_move(global_transform.translated(lift), reach):
		return  # no headroom, or the top is still walled off at that height
	global_position += lift
	_climb_hold = CLIMB_HOLD


func _finish_move(delta: float) -> void:
	var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if is_on_wall() and mode == Mode.FREE:
		speed = minf(speed, real + 0.6)  # a wall takes the momentum away
	_dodge_time = maxf(0.0, _dodge_time - delta)
	_lean(delta, (speed - _before_speed) / maxf(delta, 0.0001))
	_animate(delta, real)


## Banks into turns and tips slightly with acceleration, as a real body does.
func _lean(delta: float, acceleration: float) -> void:
	var bank := clampf(-_turn * speed * 0.013, -0.16, 0.16)
	var tip := clampf(acceleration * 0.009, -0.07, 0.05)
	if mode != Mode.FREE:
		bank = 0.0
		tip = 0.0
	var k := 1.0 - exp(-8.0 * delta)
	var face := lerp_angle(_model.rotation.y, heading, 1.0 - exp(-32.0 * delta)) if mode != Mode.FREE else heading
	_model.rotation = Vector3(lerpf(_model.rotation.x, tip, k), face, lerpf(_model.rotation.z, bank, k))


## How much the recorded pistol hold is in charge of the arms, and where on its aim-down / level / aim-up line the aim is.
## The hold is in charge whenever the gun is up at the eye (aiming, or for a moment after a shot) or being reloaded; with
## the gun carried low or in the holster the arms are left to the calculated pose (see AimPose).
func _steer_gun_layer(delta: float) -> void:
	var goal := 0.0
	if gun != null and gun.model != null and gun.ready_amount > 0.99:
		if gun.state == Firearm.State.RELOADING:
			goal = 1.0
		elif gun.state == Firearm.State.READY:
			goal = maxf(gun.aim_amount, 1.0 if gun.since_shot < 0.8 else 0.0)
	gun_layer = move_toward(gun_layer, goal, 9.0 * delta)
	if gun_layer < 0.001:
		return
	var pitch := rad_to_deg(asin(clampf(aim_direction().y, -1.0, 1.0)))
	gun_pitch = lerpf(gun_pitch, clampf(pitch / GUN_CLIP_PITCH, -1.0, 1.0), 1.0 - exp(-18.0 * delta))


## The gun began a reload: the recorded reload plays over the upper body for as long as the reload takes.
func _on_reload_started() -> void:
	if not gun_clips or _tree == null:
		return
	var length := animations.get_animation("pistol_reload").length
	_tree.set(MOVE_GRAPH + "reload_scale/scale", length / maxf(gun.reload_time(), 0.1))
	_tree.set(MOVE_GRAPH + "reload_shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## The gun left the reload without finishing it (holstered in the middle of it): the recorded reload stops.
func _on_gun_state(state: int) -> void:
	if gun_clips and _tree != null and state != Firearm.State.RELOADING and state != Firearm.State.READY:
		_tree.set(MOVE_GRAPH + "reload_shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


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
	var base := "parameters/machine/move/"
	_tree.set(base + "gaits/blend_position", blend)
	# Each gait is stored one second long, so the rate is simply strides per second.
	var pace := clampf(anim_speed / step, 0.55, 2.1)
	# Moving other than straight ahead: the hips and legs turn the way he goes (see LegTurn), and past a sideways step
	# the walk plays in reverse with the legs turned the opposite way, which reads as stepping backwards.
	var moving := get_real_velocity() * Vector3(1.0, 0.0, 1.0)
	var turn := 0.0
	if moving.length() > 0.25 and mode == Mode.FREE:
		var off := angle_difference(heading, atan2(moving.x, moving.z))
		if absf(off) > deg_to_rad(105.0 if not _backwards else 85.0):
			_backwards = true
			off = angle_difference(0.0, off - PI)
		else:
			_backwards = false
		turn = clampf(off, -deg_to_rad(70.0), deg_to_rad(70.0))
	elif ground_speed < 0.1:
		_backwards = false
	_leg_turn.angle = lerp_angle(_leg_turn.angle, turn * move_amount, 1.0 - exp(-10.0 * delta))
	_tree.set(base + "pace/scale", -pace if _backwards else pace)
	_tree.set(base + "move/blend_amount", move_amount)
	if _tree.get(base + "upper/blend_amount") != null:
		_tree.set(base + "upper/blend_amount", guard_amount)
		_tree.set(base + "stance/blend_amount", guard_amount * (1.0 - move_amount))
	if gun_clips:
		_steer_gun_layer(delta)
		_tree.set(base + "gun_upper/blend_amount", gun_layer)
		_tree.set(base + "gun_full/blend_amount", gun_layer * (1.0 - move_amount))
		_tree.set(base + "hold_up/blend_position", gun_pitch)
		_tree.set(base + "hold_full/blend_position", gun_pitch)
