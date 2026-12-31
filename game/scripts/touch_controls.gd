class_name TouchControls
extends CanvasLayer
## Playing on a phone: a stick under the left thumb, a drag anywhere on the right to look, and round buttons that press
## the same actions as the keyboard, so the rest of the game does not know the difference.

const STICK := 130.0  ## how far the thumb moves the stick to its limit
const LOOK := 0.0042  ## radians per unit dragged

var player: Player
var rig: CameraRig
var trip: Trip

var _pad := Pad.new()
var _fingers := {}  ## finger index -> "stick", "look" or a button's name
var _stick_from := Vector2.ZERO
var _stick := Vector2.ZERO
var _buttons := {}  ## name -> {at, radius, label, actions}
var _running := false


static func wanted() -> bool:
	return OS.has_feature("mobile") or OS.get_environment("HOLLOWPINE_TOUCH") != ""


func _ready() -> void:
	_pad.controls = self
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)


## The buttons that make sense right now, placed from the bottom right corner (the top ones from the top right).
func _layout() -> Dictionary:
	var size := _pad.size
	var corner := func(x: float, y: float) -> Vector2: return size - Vector2(x, y)
	var out := {}
	var add := func(name: String, at: Vector2, radius: float, label: String, actions: Array) -> void:
		out[name] = {"at": at, "radius": radius, "label": label, "actions": actions}
	if trip and trip.driving:
		add.call("gas", corner.call(170.0, 260.0), 110.0, "GO", ["move_forward"])
		add.call("brake", corner.call(420.0, 160.0), 90.0, "BRAKE", ["move_back"])
		add.call("hand", corner.call(170.0, 500.0), 70.0, "STOP", ["dodge"])
		add.call("use", Vector2(size.x - 130.0, 130.0), 70.0, "OUT", ["interact"])
		return out
	var armed := player.gun != null and player.gun.in_hand()
	add.call("hit", corner.call(170.0, 230.0), 105.0, "FIRE" if armed else "PUNCH", ["attack_light", "fire"])
	add.call("guard", corner.call(390.0, 130.0), 80.0, "AIM" if armed else "BLOCK", ["guard"])
	add.call("dodge", corner.call(400.0, 330.0), 72.0, "DODGE", ["dodge"])
	add.call("gun", corner.call(130.0, 650.0), 62.0, "GUN", ["draw_weapon"])
	if armed:
		add.call("reload", corner.call(290.0, 560.0), 62.0, "RELOAD", ["reload"])
	else:
		add.call("heavy", corner.call(150.0, 450.0), 76.0, "HARD", ["attack_heavy"])
		add.call("kick", corner.call(330.0, 480.0), 76.0, "KICK", ["kick"])
	add.call("run", Vector2(330.0, size.y - 420.0), 62.0, "RUN", [])
	add.call("again", Vector2(size.x - 100.0, 100.0), 45.0, "NEW", ["restart"])
	if trip and player.global_position.distance_to(trip.car.global_position) < Trip.REACH:
		add.call("use", corner.call(600.0, 230.0), 85.0, "GET IN", ["interact"])
	return out


func _send(action: String, strength: float) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = strength > 0.0
	event.strength = strength
	Input.parse_input_event(event)


func _move(to: Vector2) -> void:
	_stick = to.limit_length(1.0)
	_send("move_right", maxf(_stick.x, 0.0))
	_send("move_left", maxf(-_stick.x, 0.0))
	if not (trip and trip.driving):  # in the car the GO and BRAKE buttons do this
		_send("move_back", maxf(_stick.y, 0.0))
		_send("move_forward", maxf(-_stick.y, 0.0))


func _press(name: String, down: bool) -> void:
	if name == "run":
		if down:
			_running = not _running
			_send("sprint", 1.0 if _running else 0.0)
		return
	for action: String in _buttons.get(name, {}).get("actions", []):
		_send(action, 1.0 if down else 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var what := ""
			for name: String in _buttons:
				if event.position.distance_to(_buttons[name].at) < _buttons[name].radius * 1.15:
					what = name
					break
			if what == "":
				what = "stick" if event.position.x < _pad.size.x * 0.4 and not _fingers.values().has("stick") else "look"
			_fingers[event.index] = what
			if what == "stick":
				_stick_from = event.position
			elif what != "look":
				_press(what, true)
		else:
			var was: String = _fingers.get(event.index, "")
			_fingers.erase(event.index)
			if was == "stick":
				_move(Vector2.ZERO)
			elif was != "" and was != "look":
				_press(was, false)
	elif event is InputEventScreenDrag:
		match _fingers.get(event.index, ""):
			"stick":
				_move((event.position - _stick_from) / STICK)
			"look":
				if trip and trip.driving:
					trip.turn_view(event.relative.x * LOOK)
				else:
					rig.look(event.relative.x * LOOK, event.relative.y * LOOK)


func _process(_delta: float) -> void:
	var next := _layout()
	# a button that has gone (got into the car, put the gun away) must not stay held down
	for index: int in _fingers.keys():
		var name: String = _fingers[index]
		if name != "" and name != "stick" and name != "look" and name != "run" and not next.has(name):
			_press(name, false)
			_fingers[index] = ""
	_buttons = next
	_pad.queue_redraw()


class Pad extends Control:
	var controls: TouchControls

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for name: String in controls._buttons:
			var b: Dictionary = controls._buttons[name]
			var held: bool = controls._fingers.values().has(name) or (name == "run" and controls._running)
			draw_circle(b.at, b.radius, Color(1, 1, 1, 0.28 if held else 0.1))
			draw_arc(b.at, b.radius, 0.0, TAU, 48, Color(1, 1, 1, 0.45), 3.0, true)
			var width := font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
			draw_string(font, b.at + Vector2(-width / 2.0, 11.0), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1, 0.85))
		var held_stick: bool = controls._fingers.values().has("stick")
		var home: Vector2 = controls._stick_from if held_stick else Vector2(230.0, size.y - 220.0)
		draw_arc(home, TouchControls.STICK, 0.0, TAU, 64, Color(1, 1, 1, 0.35), 3.0, true)
		draw_circle(home + controls._stick * TouchControls.STICK, 55.0, Color(1, 1, 1, 0.3))
