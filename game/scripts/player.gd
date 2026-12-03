class_name Player
extends Fighter
## The character the player controls. Everything about moving and fighting is in Fighter; this only says where
## the decisions come from: the keyboard, mouse or controller, or a test script through `command`.


func _intent() -> Dictionary:
	if not command.is_empty():
		return super._intent()
	if not accepts_input:
		return {}
	return Controls.read_fight()
