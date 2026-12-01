class_name Director
extends Node
## Drives the character and camera by itself, to record the preview video and still pictures.
## Output folder: HOLLOWPINE_OUT.

var main: Node
var mode := "stills"

## The video tour. Each step lasts `seconds`; the camera eases towards the given angles.
## stick is the movement input; angles are in degrees (yaw 0 looks north, positive turns left).
const TOUR: Array[Dictionary] = [
	{"seconds": 3.4, "stick": 0.0, "yaw": -14.0, "pitch": -5.0, "distance": 2.8},
	{"seconds": 2.8, "stick": 1.0, "walk": true, "yaw": -4.0, "pitch": -7.0, "distance": 2.8},
	{"seconds": 2.6, "stick": 1.0, "yaw": -34.0, "pitch": -9.0, "distance": 3.0},
	{"seconds": 1.2, "stick": 1.0, "yaw": 48.0, "pitch": -9.0, "distance": 3.0},
	{"seconds": 2.4, "stick": 1.0, "sprint": true, "yaw": 84.0, "pitch": -8.0, "distance": 3.1},
	{"seconds": 1.4, "stick": 0.0, "yaw": 20.0, "pitch": -7.0, "distance": 2.8},
	{"seconds": 3.0, "stick": 0.0, "yaw": -78.0, "pitch": -2.0, "distance": 2.1, "shoulder": 0.28},
]

var _step := 0
var _clock := 0.0
var _out := ""


func _ready() -> void:
	_out = OS.get_environment("HOLLOWPINE_OUT")
	if _out == "":
		_out = ProjectSettings.globalize_path("user://captures")
	DirAccess.make_dir_recursive_absolute(_out)
	if mode == "movie":
		_start_movie()
	else:
		set_physics_process(false)
		_stills()


func _start_movie() -> void:
	var rig: CameraRig = main.rig
	main.player.command = {"move": Vector2.ZERO}
	# Open on the character's face, then sweep round behind him.
	rig.yaw = deg_to_rad(150.0)
	rig.pitch = deg_to_rad(-3.0)
	rig.distance = 2.2
	rig.shoulder = 0.25
	rig.snap()


func _physics_process(delta: float) -> void:
	if mode != "movie":
		return
	var step := TOUR[_step]
	var player: Player = main.player
	var rig: CameraRig = main.rig
	player.command = {"move": Vector2(0.0, step.stick), "walk": step.get("walk", false),
		"sprint": step.get("sprint", false)}
	var ease := 1.0 - exp(-1.7 * delta)
	rig.yaw = lerp_angle(rig.yaw, deg_to_rad(step.yaw), ease)
	rig.pitch = lerpf(rig.pitch, deg_to_rad(step.pitch), ease)
	rig.distance = lerpf(rig.distance, step.distance, ease)
	rig.shoulder = lerpf(rig.shoulder, step.get("shoulder", CameraRig.SHOULDER), ease)
	_clock += delta
	if _clock >= step.seconds:
		_clock = 0.0
		_step += 1
		print("TOUR step %d done at %s" % [_step, player.global_position.snapped(Vector3.ONE * 0.1)])
		if _step == TOUR.size():
			print("TOUR OK")
			get_tree().quit()
			set_physics_process(false)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("STILL ", path)


## Poses the character and camera for each picture, lets the lighting settle, then saves it.
func _stills() -> void:
	var player: Player = main.player
	var rig: CameraRig = main.rig
	var settle := int(OS.get_environment("HOLLOWPINE_SETTLE")) if OS.get_environment("HOLLOWPINE_SETTLE") != "" else 30
	var only := OS.get_environment("HOLLOWPINE_ONLY")
	var free := Camera3D.new()
	add_child(free)
	var shots: Array[Dictionary] = [
		{"name": "1_behind", "at": Vector3(0.6, 0.02, 8.0), "face": PI, "yaw": -8.0, "pitch": -6.0},
		{"name": "2_front", "at": Vector3(-1.0, 0.02, 3.0), "face": deg_to_rad(-100.0), "yaw": -82.0, "pitch": -4.0,
			"distance": 3.0, "shoulder": 0.25},
		{"name": "3_yard", "at": Vector3(0.5, 0.02, 2.0), "face": deg_to_rad(150.0),
			"eye": Vector3(15.5, 6.2, 17.0), "target": Vector3(-5.0, 1.0, -7.0), "fov": 62.0},
		{"name": "4_sprint", "at": Vector3(8.0, 0.02, -6.0), "face": deg_to_rad(-90.0), "run": 1.5,
			"yaw": 90.0, "eye": Vector3(-4.5, 1.1, -3.2), "target": Vector3(0.6, 1.0, -6.0), "fov": 42.0},
		{"name": "5_face", "at": Vector3(-2.0, 0.02, 4.0), "face": deg_to_rad(-95.0), "head": true},
	]
	for shot in shots:
		if only != "" and not only in shot.name:
			continue
		player.command = {"move": Vector2.ZERO}
		player.teleport(shot.at, shot.face)
		rig.yaw = deg_to_rad(shot.get("yaw", 0.0))
		rig.pitch = deg_to_rad(shot.get("pitch", -5.0))
		rig.distance = shot.get("distance", CameraRig.DISTANCE)
		rig.shoulder = shot.get("shoulder", CameraRig.SHOULDER)
		await get_tree().physics_frame
		rig.snap()
		if shot.has("eye"):
			free.fov = shot.fov
			free.look_at_from_position(shot.eye, shot.target)
			free.make_current()
		elif shot.has("head"):
			var head: Vector3 = shot.at + Vector3(0.0, 1.68, 0.0)
			var ahead := Vector3(sin(shot.face), 0.0, cos(shot.face))
			free.fov = 32.0
			free.look_at_from_position(head + ahead.rotated(Vector3.UP, 0.45) * 1.05, head + Vector3(0.0, -0.03, 0.0))
			free.make_current()
		else:
			rig.camera.make_current()
		await _frames(settle)
		if shot.has("run"):
			# Run into the frame; physics steps are counted so the distance is the same on any machine.
			player.command = {"move": Vector2(0.0, 1.0), "sprint": true}
			for i in int(shot.run * Engine.physics_ticks_per_second):
				await get_tree().physics_frame
		await _save(shot.name)
	print("STILLS OK")
	get_tree().quit()
