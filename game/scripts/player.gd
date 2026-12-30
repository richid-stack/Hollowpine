class_name Player
extends Fighter
## The character the player controls. Everything about moving and fighting is in Fighter; this only says where
## the decisions come from: the keyboard, mouse or controller, or a test script through `command`.

const SCENE := "res://scenes/player.tscn"


func _enter_tree() -> void:
	add_to_group("player")  # the night yard's edge light looks for him


## A new player: from its scene (open scenes/player.tscn in the Godot editor to see the nodes), or, if the scene files
## have not been written (see game/tools/bake_scenes.gd), put together in code.
static func make() -> Player:
	if ResourceLoader.exists(SCENE):
		return (load(SCENE) as PackedScene).instantiate() as Player
	return Player.new()


func _intent() -> Dictionary:
	if not command.is_empty():
		return super._intent()
	if not accepts_input:
		return {}
	return Controls.read_fight()
