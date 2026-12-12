class_name Enemy
extends Fighter
## An opponent: a Fighter whose decisions come from a Brain instead of a keyboard. It has the same body, the same
## strikes, the same stamina and the same ways of being hurt as the player, so nothing it does is a trick.

const SCENE := "res://scenes/enemy.tscn"

var brain := Brain.new()
## False leaves it standing still (for tests and for looking at it).
var thinking := true


## A new opponent: from its scene, or, if the scene files have not been written, put together in code.
static func make() -> Enemy:
	if ResourceLoader.exists(SCENE):
		return (load(SCENE) as PackedScene).instantiate() as Enemy
	return Enemy.new()


func _ready() -> void:
	max_health = 85.0
	health = max_health
	super._ready()
	brain.fighter = self
	struck.connect(brain.on_struck)
	_recolour()


func _intent() -> Dictionary:
	if not command.is_empty():
		return super._intent()
	if not thinking or mode == Mode.DOWN:
		return {}
	return brain.decide(get_physics_process_delta_time())


## Until there is a second character model he wears different clothes, so the two men can be told apart.
func _recolour() -> void:
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var m := part.get_surface_override_material(i) as BaseMaterial3D
			if m == null:
				continue
			# tint what is already there, so the cloth and skin keep their texture and shading
			match m.resource_name:
				"clothes":
					m.albedo_color = m.albedo_color * Color(0.9, 1.15, 0.8)
				"trousers":
					m.albedo_color = m.albedo_color * Color(1.3, 1.2, 1.1)
				"skin":
					m.albedo_color = m.albedo_color * Color(1.45, 1.3, 1.22)
