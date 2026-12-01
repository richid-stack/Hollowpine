extends Node3D
## Starts the game: puts the sky, the yard, the character and the camera together.
##
## Environment variables used by the build scripts:
##   HOLLOWPINE_CAPTURE=movie|stills   play a scripted tour and save pictures
##   HOLLOWPINE_TEST=1                 no menu or mouse capture, for automated tests

const SETTINGS := "user://settings.cfg"

var atmosphere: Atmosphere
var yard: Yard
var player: Player
var rig: CameraRig
var quality := "high"


func _ready() -> void:
	Controls.setup()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	yard = Yard.new()
	add_child(yard)
	player = Player.new()
	player.position = Yard.SPAWN
	add_child(player)
	rig = CameraRig.new()
	rig.target = player
	add_child(rig)
	player.camera = rig
	var film := _film_layer()

	var capture := OS.get_environment("HOLLOWPINE_CAPTURE")
	var automated := capture != "" or OS.get_environment("HOLLOWPINE_TEST") != ""
	var settings := ConfigFile.new()
	if not automated and settings.load(SETTINGS) == OK:
		quality = settings.get_value("graphics", "quality", quality)
	if OS.get_environment("HOLLOWPINE_QUALITY") != "":
		quality = OS.get_environment("HOLLOWPINE_QUALITY")
	atmosphere.apply_quality(quality, get_viewport())

	if capture != "":
		player.accepts_input = false
		var director := Director.new()
		director.main = self
		director.mode = capture
		add_child(director)
	elif not automated:
		var hud := Hud.new()
		hud.main = self
		hud.layer = film.layer + 1
		add_child(hud)
		if not OS.has_feature("editor"):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_quality(level: String) -> void:
	quality = level
	atmosphere.apply_quality(level, get_viewport())
	var settings := ConfigFile.new()
	settings.set_value("graphics", "quality", level)
	settings.save(SETTINGS)


func _film_layer() -> CanvasLayer:
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/film.gdshader")
	shade.material = material
	var layer := CanvasLayer.new()
	layer.add_child(shade)
	add_child(layer)
	return layer
