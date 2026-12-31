class_name Controls
## Keyboard, mouse and controller bindings, defined in code so they are easy to review.

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_CTRL, KEY_ALT],
	"swap_shoulder": [KEY_Q],
	"attack_heavy": [KEY_E],
	"kick": [KEY_F],
	"dodge": [KEY_SPACE],
	"restart": [KEY_BACKSPACE],
	"draw_weapon": [KEY_1],
	"reload": [KEY_R],
	"torch": [KEY_T],
	"interact": [KEY_G],
	"pause": [KEY_ESCAPE],
	"fullscreen": [KEY_F11],
	"stats": [KEY_F3],
}
const MOUSE := {
	"attack_light": [MOUSE_BUTTON_LEFT],
	"fire": [MOUSE_BUTTON_LEFT],
	"guard": [MOUSE_BUTTON_RIGHT],
}
const BUTTONS := {
	"sprint": [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER],
	"swap_shoulder": [JOY_BUTTON_RIGHT_STICK],
	"attack_light": [JOY_BUTTON_X],
	"attack_heavy": [JOY_BUTTON_Y],
	"kick": [JOY_BUTTON_B],
	"dodge": [JOY_BUTTON_A],
	"restart": [JOY_BUTTON_BACK],
	"draw_weapon": [JOY_BUTTON_DPAD_UP],
	"reload": [JOY_BUTTON_X],
	"torch": [JOY_BUTTON_DPAD_RIGHT],
	"interact": [JOY_BUTTON_DPAD_LEFT],
	"pause": [JOY_BUTTON_START],
}
const AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"guard": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"fire": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}


static func setup() -> void:
	for action: String in KEYS:
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			_bind(action, event)
	for action: String in MOUSE:
		if TouchControls.wanted():
			# a finger on the screen also counts as a mouse click: it must not throw a punch
			if not InputMap.has_action(action):
				InputMap.add_action(action, 0.2)
			continue
		for button: MouseButton in MOUSE[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			_bind(action, event)
	for action: String in BUTTONS:
		for button: JoyButton in BUTTONS[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			_bind(action, event)
	for action: String in AXES:
		var event := InputEventJoypadMotion.new()
		event.axis = AXES[action][0]
		event.axis_value = AXES[action][1]
		_bind(action, event)


static func _bind(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_add_event(action, event)


## What the player is asking the character to do this moment.
static func read_movement() -> Dictionary:
	return {
		"move": Input.get_vector("move_left", "move_right", "move_back", "move_forward", 0.2),
		"sprint": Input.is_action_pressed("sprint"),
		"walk": Input.is_action_pressed("walk"),
	}


## Movement plus the fight: guard held, and a strike or dodge pressed this moment. With a gun in the hand the same
## buttons mean something else (guard is aim, the left button is the trigger); the fighter decides which, from `trigger`,
## `trigger_pressed`, `draw`, `reload` and `torch`.
static func read_fight() -> Dictionary:
	var wanted := read_movement()
	wanted["guard"] = Input.is_action_pressed("guard")
	if Input.is_action_just_pressed("attack_heavy"):
		wanted["attack"] = "heavy"
	elif Input.is_action_just_pressed("kick"):
		wanted["attack"] = "kick"
	elif Input.is_action_just_pressed("attack_light"):
		wanted["attack"] = "light"
	if Input.is_action_just_pressed("dodge"):
		wanted["dodge"] = true
	wanted["trigger"] = Input.is_action_pressed("fire")
	for press: String in ["fire", "draw_weapon", "reload", "torch"]:
		if Input.is_action_just_pressed(press):
			wanted[{"fire": "trigger_pressed", "draw_weapon": "draw"}.get(press, press)] = true
	return wanted
