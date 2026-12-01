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
	"pause": [KEY_ESCAPE],
	"fullscreen": [KEY_F11],
	"stats": [KEY_F3],
}
const BUTTONS := {
	"sprint": [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER],
	"swap_shoulder": [JOY_BUTTON_RIGHT_STICK],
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
}


static func setup() -> void:
	for action: String in KEYS:
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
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
