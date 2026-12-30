class_name HeroSelect
extends CanvasLayer
## The first screen: each character stands turning on his own card. Click one, press its number, or move with the
## arrows and press Enter.

signal picked(id: String)

var _turning: Array[Node3D] = []
var _heroes: Array[Dictionary] = []


func _ready() -> void:
	layer = 20
	_heroes = Heroes.available()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var back := ColorRect.new()
	back.color = Color(0.025, 0.03, 0.04)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_theme_constant_override("separation", 28)
	back.add_child(page)
	var title := Label.new()
	title.text = "CHOOSE YOUR CHARACTER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	page.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 48)
	page.add_child(row)
	for i in _heroes.size():
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 10)
		row.add_child(card)
		card.add_child(_stage(_heroes[i].model))
		var button := Button.new()
		button.text = "%d   %s  -  %s" % [i + 1, _heroes[i].name, _heroes[i].about]
		button.custom_minimum_size = Vector2(440, 64)
		button.add_theme_font_size_override("font_size", 26)
		button.pressed.connect(_pick.bind(i))
		card.add_child(button)
		if i == 0:
			button.grab_focus.call_deferred()


func _stage(model: String) -> Control:
	var frame := SubViewportContainer.new()
	var view := SubViewport.new()
	view.size = Vector2i(440, 660)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	frame.add_child(view)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.07, 0.085, 0.11)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.6, 0.7)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	view.add_child(world)
	for light: Array in [[Vector3(-30, -35, 0), Color(1.0, 0.93, 0.84), 1.1], [Vector3(-25, 150, 0), Color(0.6, 0.75, 1.0), 1.3]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_color = light[1]
		sun.light_energy = light[2]
		view.add_child(sun)
	var man := (load(model) as PackedScene).instantiate() as Node3D
	view.add_child(man)
	Heroes.shade(man, model)
	var players := man.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var animation := players[0] as AnimationPlayer
		if animation.has_animation("idle"):
			animation.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			animation.play("idle")
	_turning.append(man)
	var camera := Camera3D.new()
	camera.fov = 30.0
	camera.position = Vector3(0.0, 0.98, 4.1)
	view.add_child(camera)
	return frame


func _process(_delta: float) -> void:
	var sway := sin(Time.get_ticks_msec() / 1600.0) * 0.55
	for man in _turning:
		man.rotation.y = sway


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode >= KEY_1 and key.keycode < KEY_1 + _heroes.size():
		_pick(key.keycode - KEY_1)


func _pick(index: int) -> void:
	picked.emit(_heroes[index].id)
	queue_free()
