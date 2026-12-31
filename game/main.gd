extends Node3D
## Starts the game: puts the sky, the yard, the character and the camera together.
##
## Environment variables used by the build scripts:
##   HOLLOWPINE_CAPTURE=movie|stills   play a scripted tour and save pictures
##   HOLLOWPINE_TEST=1                 no menu or mouse capture, for automated tests
##   HOLLOWPINE_FIGHT=1|0              force the yard fight on or off (on in normal play, off in tests and tours)
##   HOLLOWPINE_AREA=city|night|dusk   city is normal play: drive through town to chapter 1's container yard. night is
##                                     the yard alone; dusk is the open test yard (tests, tours and the recorded fight)
##   HOLLOWPINE_LOADOUT=none|light|full|heavy   what the player carries (full in normal play, none in tests and tours)
##   HOLLOWPINE_ENEMY_LOADOUT=none|vest|armed   what the opponent carries (none unless asked)

const SETTINGS := "user://settings.cfg"

var atmosphere: Atmosphere
var yard: Yard
var player: Player
var rig: CameraRig
var encounter: Encounter
var fight_hud: FightHud
var quality := "high"
var area := "night"
var trip: Trip


func _ready() -> void:
	Controls.setup()
	var capture := OS.get_environment("HOLLOWPINE_CAPTURE")
	var automated := capture != "" or OS.get_environment("HOLLOWPINE_TEST") != ""
	if OS.get_environment("HOLLOWPINE_HERO") != "":
		Heroes.chosen = OS.get_environment("HOLLOWPINE_HERO")
	elif not automated and Heroes.chosen == "" and Heroes.available().size() > 1:
		var select := HeroSelect.new()
		add_child(select)
		Heroes.chosen = await select.picked
	area = OS.get_environment("HOLLOWPINE_AREA")
	if area == "":
		area = "city" if not automated or capture == "city" else ("night" if capture.begins_with("area") or capture == "gunplay" else "dusk")
	atmosphere = Atmosphere.new()
	atmosphere.night = area != "dusk"
	add_child(atmosphere)
	yard = Yard.new("night" if area != "dusk" else "test")
	yard.in_town = area == "city"
	add_child(yard)
	player = Player.make()
	player.position = yard.spawn
	player.model_path = Heroes.model_of(Heroes.chosen)
	add_child(player)
	rig = CameraRig.new()
	rig.target = player
	add_child(rig)
	player.camera = rig
	var film := _film_layer()
	if area == "city":
		var city := City.new()
		add_child(city)
		trip = Trip.new()
		trip.city = city
		trip.player = player
		trip.rig = rig
		add_child(trip)
		player.teleport(city.start + Vector3(2.4, -0.4, -1.0), PI)
		rig.snap()

	var settings := ConfigFile.new()
	if not automated:
		quality = _default_quality()  # the first time, a level that suits the graphics chip
		if settings.load(SETTINGS) == OK:
			quality = settings.get_value("graphics", "quality", quality)
	if OS.get_environment("HOLLOWPINE_QUALITY") != "":
		quality = OS.get_environment("HOLLOWPINE_QUALITY")
	atmosphere.apply_quality(quality, get_viewport())
	Torch.shadows = quality != "lowest"

	var fight := OS.get_environment("HOLLOWPINE_FIGHT")
	if fight == "1" or (fight == "" and (not automated or capture == "city" or capture.begins_with("fight") or capture.begins_with("area") or capture == "gunplay")):
		encounter = Encounter.new()
		encounter.player = player
		encounter.rig = rig
		encounter.yard = yard
		add_child(encounter)
		fight_hud = FightHud.new()
		fight_hud.player = player
		fight_hud.enemy = encounter.enemy
		fight_hud.rig = rig
		fight_hud.layer = film.layer + 1
		add_child(fight_hud)
		encounter.hud = fight_hud
		if trip:
			trip.fight_hud = fight_hud

	var loadout := OS.get_environment("HOLLOWPINE_LOADOUT")
	if loadout == "":
		loadout = "none" if automated else "full"
	if loadout != "none" and player.model_path != Fighter.MODEL:
		loadout = "ready"  # their clothes and kit are part of the model; the built-in man's fitted gear would not fit
	Loadout.apply(player, loadout)
	if encounter != null:
		Loadout.apply(encounter.enemy, OS.get_environment("HOLLOWPINE_ENEMY_LOADOUT") if OS.get_environment("HOLLOWPINE_ENEMY_LOADOUT") != "" else "none")
	if area != "dusk":
		_fill_light(player)
		if encounter != null:
			_fill_light(encounter.enemy)

	if TouchControls.wanted():
		var touch := TouchControls.new()
		touch.player = player
		touch.rig = rig
		touch.trip = trip
		touch.layer = film.layer + 2
		add_child(touch)

	if capture != "":
		player.accepts_input = false
		var director := Director.new()
		director.main = self
		director.mode = capture
		add_child(director)
	elif TouchControls.wanted():
		pass  # the keyboard menu and its hints are of no use on a phone
	elif not automated:
		var hud := Hud.new()
		hud.main = self
		hud.layer = film.layer + 1
		add_child(hud)
		if not OS.has_feature("editor"):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A soft cool light that rides along with a fighter, so that at night he is never a black cut-out. Games do this
## too: moonlight alone would not show a face.
func _fill_light(fighter: Node3D) -> void:
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 2.3, 0.0)
	fill.light_color = Color(0.62, 0.74, 1.0)
	fill.light_energy = 0.9
	fill.omni_range = 5.0
	fill.omni_attenuation = 1.6
	fill.shadow_enabled = false
	fill.light_specular = 0.25
	fighter.add_child(fill)


## An integrated chip starts on "low" and a computer with no graphics chip on "lowest"; anything else on "high".
## The menu changes it, and a level chosen there is remembered.
func _default_quality() -> String:
	if OS.has_feature("mobile"):
		return "lowest"
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return "low"
		RenderingDevice.DEVICE_TYPE_CPU:
			return "lowest"
	return "high"


func set_quality(level: String) -> void:
	quality = level
	atmosphere.apply_quality(level, get_viewport())
	Torch.shadows = level != "lowest"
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
