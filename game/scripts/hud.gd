class_name Hud
extends CanvasLayer
## On-screen controls hint, pause menu, graphics setting and frame counter.

const LEVELS: Array[String] = ["high", "medium", "low", "lowest"]

var main: Node
var _hint := Label.new()
var _fps := Label.new()
var _menu := PanelContainer.new()
var _quality := Button.new()
var _resume := Button.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hint.text = "WASD move    Shift sprint    Ctrl walk    Mouse look    Q swap shoulder    Esc menu\nLeft click punch (tap again to chain)    E heavy    F kick    Right click hold to guard    Space dodge    Backspace restart\n1 draw or holster the pistol    Right click aim    Left click fire    R reload    T torch"
	_style(_hint, 22)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_hint)
	var fade := create_tween()
	fade.tween_interval(18.0)
	fade.tween_property(_hint, "modulate:a", 0.0, 1.5)
	_style(_fps, 20)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.visible = false
	add_child(_fps)
	_build_menu()


func _style(label: Label, size: int) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", 6)


func _build_menu() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 14)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style(title, 34)
	box.add_child(title)
	_resume.text = "Resume"
	_resume.pressed.connect(func() -> void: _pause(false))
	_quality.pressed.connect(_next_quality)
	var screen := Button.new()
	screen.text = "Full screen on / off   (F11)"
	screen.pressed.connect(_toggle_fullscreen)
	var quit := Button.new()
	quit.text = "Quit game"
	quit.pressed.connect(func() -> void: get_tree().quit())
	for button: Button in [_resume, _quality, screen, quit]:
		button.add_theme_font_size_override("font_size", 24)
		button.custom_minimum_size = Vector2(0, 54)
		box.add_child(button)
	var margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 28)
	margin.add_child(box)
	_menu.add_child(margin)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu.visible = false
	add_child(_menu)
	_show_quality()


func _show_quality() -> void:
	_quality.text = "Graphics: %s" % main.quality.capitalize()


func _next_quality() -> void:
	main.set_quality(LEVELS[(LEVELS.find(main.quality) + 1) % LEVELS.size()])
	_show_quality()


func _pause(paused: bool) -> void:
	get_tree().paused = paused
	_menu.visible = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if paused:
		_resume.grab_focus()


func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_pause(not get_tree().paused)
	elif event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
	elif event.is_action_pressed("stats"):
		_fps.visible = not _fps.visible
	elif event is InputEventMouseButton and event.pressed and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if _fps.visible:
		_fps.text = "%d frames per second\n%s" % [Engine.get_frames_per_second(), RenderingServer.get_video_adapter_name()]


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() and not get_tree().paused:
		_pause(true)
